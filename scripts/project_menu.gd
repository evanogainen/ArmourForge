class_name ProjectMenu
extends Node
## Save Project / Load Project in the top bar (see ProjectFile for what a
## project holds). Ctrl+S saves to the open project (asking for a name the
## first time) and Ctrl+O opens one. The window title shows the project name.

signal project_opened(path: String)

var character: Character
var layer: ArmourLayer
var armour_ui: Control
var bar: Control

## The project last saved or opened, or "".
var current_path := ""

var _save_dialog: FileDialog
var _open_dialog: FileDialog


func setup(c: Character, l: ArmourLayer, ui: Control, top_bar: Control) -> void:
	character = c
	layer = l
	armour_ui = ui
	bar = top_bar
	var filter := PackedStringArray(["*.%s ; ArmourForge project" % ProjectFile.EXTENSION])
	_save_dialog = _dialog(FileDialog.FILE_MODE_SAVE_FILE, filter, "Save Project")
	_save_dialog.file_selected.connect(save_to)
	_open_dialog = _dialog(FileDialog.FILE_MODE_OPEN_FILE, filter, "Load Project")
	_open_dialog.file_selected.connect(open_from)
	_update_title()


func _dialog(mode: FileDialog.FileMode, filters: PackedStringArray, title: String) -> FileDialog:
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = mode
	d.filters = filters
	d.title = title
	d.use_native_dialog = true
	add_child(d)
	return d


## Asks where to save, starting from the open project's name and folder.
func ask_save() -> void:
	if current_path != "":
		_save_dialog.current_dir = current_path.get_base_dir()
		_save_dialog.current_file = current_path.get_file()
	else:
		_save_dialog.current_file = "armour_project.%s" % ProjectFile.EXTENSION
	_save_dialog.popup_centered_ratio(0.7)


func ask_open() -> void:
	if current_path != "":
		_open_dialog.current_dir = current_path.get_base_dir()
	_open_dialog.popup_centered_ratio(0.7)


func save_to(path: String) -> bool:
	if path.get_extension().to_lower() != ProjectFile.EXTENSION:
		path += "." + ProjectFile.EXTENSION
	var err := ProjectFile.save(path, character, layer)
	if err != "":
		_status(err)
		return false
	current_path = path
	_update_title()
	_status("Saved %s" % path.get_file())
	return true


func open_from(path: String) -> bool:
	armour_ui.close_dialogs()
	var result := ProjectFile.open(path, character, layer)
	if not result.ok:
		_status(result.error)
		return false
	current_path = path
	_update_title()
	armour_ui.sync_fit_settings()
	var notes := PackedStringArray()
	var missing: PackedStringArray = result.missing
	if missing.size() > 0:
		notes.append("%d original armour file(s) not found (%s). The copies saved in the project are used; the originals are only needed to change units or up axis."
				% [missing.size(), ", ".join(Array(missing).map(func(p: String) -> String: return p.get_file()))])
	var warnings: PackedStringArray = result.warnings
	if warnings.size() > 0:
		notes.append("Could not restore: " + "; ".join(warnings))
	armour_ui.show_status("\n".join(notes))
	_status("Opened %s" % path.get_file() + (" (see notes in the armour panel)" if notes.size() > 0 else ""))
	project_opened.emit(path)
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not k.is_command_or_control_pressed():
		return
	if k.keycode == KEY_S:
		if current_path != "" and not k.shift_pressed:
			save_to(current_path)
		else:
			ask_save()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_O:
		ask_open()
		get_viewport().set_input_as_handled()


func _status(text: String) -> void:
	if bar and bar.has_method("set_status"):
		bar.set_status(text)


func _update_title() -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var app: String = ProjectSettings.get_setting("application/config/name", "ArmourForge")
	get_window().title = app if current_path == "" else "%s - %s" % [current_path.get_file().get_basename(), app]
