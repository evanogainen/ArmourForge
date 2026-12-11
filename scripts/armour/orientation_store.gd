class_name ArmourOrientationStore
extends RefCounted
## Remembers the orientation saved in the Realign dialog for each armour file,
## so importing the same file again (in this or a later session) starts from
## it. Stored in user://armour_orientations.cfg by file path and up axis,
## always for the un-mirrored file.

static var path := "user://armour_orientations.cfg"


static func _key(piece: ArmourPiece) -> String:
	return "%s_%d" % [piece.source_path.md5_text(), piece.up_axis]


## The remembered orientation for this piece's file, or identity.
static func lookup(piece: ArmourPiece) -> Basis:
	var cfg := ConfigFile.new()
	if piece.source_path == "" or cfg.load(path) != OK:
		return Basis.IDENTITY
	var b: Variant = cfg.get_value("orientations", _key(piece), null)
	if not b is Basis:
		return Basis.IDENTITY
	return ArmourPiece.mirror_basis(b) if piece.mirrored else b


static func remember(piece: ArmourPiece) -> void:
	if piece.source_path == "":
		return
	var cfg := ConfigFile.new()
	cfg.load(path)
	var b := ArmourPiece.mirror_basis(piece.orientation) if piece.mirrored else piece.orientation
	cfg.set_value("orientations", _key(piece), b)
	cfg.set_value("files", _key(piece), piece.source_path)
	cfg.save(path)
