class_name ProjectFile
extends RefCounted
## Saving and opening ArmourForge projects (*.armourforge).
##
## A project holds the character (body, measurements, skin, hair, makeup),
## the fit settings and every armour piece with its body part, type, side,
## placement, scale, visibility and saved orientation.
##
## Each piece's mesh is stored in the project as well as the path of the file
## it came from, so a project opens the same on another computer or after the
## armour files have moved. The original file is only needed to read it again
## with other units or up axis. When it is not at its saved path, a file with
## the same name in the same place relative to the project is used instead
## (for a folder that was moved or copied as a whole).
##
## The file is a Godot Variant dictionary (no objects) compressed with zstd.

const EXTENSION := "armourforge"
const FORMAT := "ArmourForge project"
const VERSION := 1


## Writes the project. Returns "" or an error message.
static func save(path: String, character: Character, layer: ArmourLayer) -> String:
	var pieces := []
	for p in layer.pieces():
		var d := p.to_dict()
		d["relative_path"] = _relative(p.source_path, path.get_base_dir())
		pieces.append(d)
	var data := {
		"format": FORMAT,
		"version": VERSION,
		"app_version": ProjectSettings.get_setting("application/config/version", ""),
		"body": character.measurements.to_dict(),
		"appearance": character.appearance.to_dict(),
		"fit": layer.settings_to_dict(),
		"pieces": pieces,
	}
	var tmp := path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return "Could not write %s (%s)." % [path.get_file(), error_string(FileAccess.get_open_error())]
	f.store_var(data)
	f.close()
	# Write to a temporary file first, so a failed save never leaves half a
	# project in place of a good one.
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		DirAccess.remove_absolute(tmp)
		return "Could not write %s (%s)." % [path.get_file(), error_string(err)]
	return ""


## Reads a project file without changing anything. Returns {ok, error, data}.
static func read(path: String) -> Dictionary:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {"ok": false, "error": "Could not open %s." % path.get_file(), "data": {}}
	var data: Variant = f.get_var(false)
	f.close()
	if not data is Dictionary or data.get("format") != FORMAT:
		return {"ok": false, "error": "%s is not an ArmourForge project." % path.get_file(), "data": {}}
	if int(data.get("version", 0)) > VERSION:
		return {"ok": false, "error": "%s was saved by a newer ArmourForge." % path.get_file(), "data": {}}
	return {"ok": true, "error": "", "data": data}


## Opens a project, replacing the character and all armour. Nothing changes
## if the file can't be read. Returns {ok, error, warnings: PackedStringArray,
## missing: PackedStringArray (original files not found)}.
static func open(path: String, character: Character, layer: ArmourLayer) -> Dictionary:
	var result := read(path)
	var out := {"ok": result.ok, "error": result.error,
			"warnings": PackedStringArray(), "missing": PackedStringArray()}
	if not result.ok:
		return out
	var data: Dictionary = result.data
	layer.clear_pieces()
	character.measurements.apply_dict(_dict(data, "body"))
	character.appearance.apply_dict(_dict(data, "appearance"))
	layer.apply_settings(_dict(data, "fit"))
	var pieces: Variant = data.get("pieces", [])
	if not pieces is Array:
		pieces = []
	for d in pieces:
		if d is Dictionary:
			var found := _find_source(str(d.get("source_path", "")),
					str(d.get("relative_path", "")), path.get_base_dir())
			if found == "":
				out.missing.append(str(d.get("source_path", "")))
			else:
				d["source_path"] = found
	out.warnings = layer.restore_pieces(pieces)
	return out


static func _dict(data: Dictionary, key: String) -> Dictionary:
	var v: Variant = data.get(key)
	return v if v is Dictionary else {}


## Where the original file is now: its saved path, or the same place
## relative to the project. "" if neither exists.
static func _find_source(abs_path: String, rel_path: String, project_dir: String) -> String:
	if abs_path != "" and FileAccess.file_exists(abs_path):
		return abs_path
	if rel_path != "":
		var p := project_dir.path_join(rel_path).simplify_path()
		if FileAccess.file_exists(p):
			return p
	return ""


static func _relative(file: String, dir: String) -> String:
	if file == "" or dir == "":
		return ""
	var a := file.replace("\\", "/").simplify_path().split("/")
	var b := dir.replace("\\", "/").simplify_path().split("/")
	if a.size() == 0 or b.size() == 0 or a[0].to_lower() != b[0].to_lower():
		return ""  # different drive
	var i := 0
	while i < mini(a.size() - 1, b.size()) and a[i] == b[i]:
		i += 1
	var parts := PackedStringArray()
	for _k in range(i, b.size()):
		parts.append("..")
	parts.append_array(a.slice(i))
	return "/".join(parts)
