extends SceneTree
## Project save/load test: godot --headless -s res://tests/project_test.gd
## Builds a character with armour, saves it, changes everything, opens the
## project again and checks it all came back. Also checks a project whose
## armour files have gone or moved, and files that aren't projects.
## Exits non-zero on failure.

const Samples := preload("res://tools/make_sample_armour.gd")

var _failures := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("ok   ", msg)


func _initialize() -> void:
	var dir := OS.get_user_data_dir().path_join("project_test")
	DirAccess.make_dir_recursive_absolute(dir.path_join("parts"))
	Samples.write_all(dir.path_join("parts"))

	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ch: Character = main.get_node("Character")
	var layer: ArmourLayer = ch.get_node("Armour")
	var menu: ProjectMenu = main.get_node("ProjectMenu")
	var bar: Control = main.get_node("UI/TopBar")
	var texts := []
	for b in bar.find_children("*", "Button", true, false):
		texts.append(b.text)
	_check("Save Project" in texts and "Load Project" in texts, "top bar has Save Project and Load Project")

	if not layer.has_body():
		print("skip armour part (no MPFB body in assets/characters)")
		_check_character_only(dir, ch, menu)
		_finish()
		return
	await _check_round_trip(dir, main, ch, layer, menu)
	await _check_missing_files(dir, ch, layer, menu)
	_check_bad_files(dir, ch, layer, menu)
	_finish()


func _finish() -> void:
	print("\n%d failure(s)" % _failures)
	quit(1 if _failures > 0 else 0)


## Only the female MPFB body may be present, so armour tests use it and the
## reset switches to the other body.
var _sex := BodyMeasurements.Sex.FEMALE


func _set_character(ch: Character) -> void:
	ch.measurements.set_sex(_sex)
	ch.measurements.set_cm("height", 185.0)
	ch.measurements.set_cm("waist", 88.0)
	ch.appearance.set_value("skin_tone", "Olive")
	ch.appearance.set_value("hair_style", "Bob")
	ch.appearance.set_value("hair_color", "Auburn")
	ch.appearance.set_value("underwear_color", "Navy")
	ch.appearance.set_makeup("lips", Color(0.9, 0.1, 0.3), 0.6)


func _check_character(ch: Character) -> void:
	var m := ch.measurements
	var a := ch.appearance
	_check(m.sex == _sex, "body (sex) restored")
	_check(is_equal_approx(m.get_cm("height"), 185.0) and is_equal_approx(m.get_cm("waist"), 88.0),
			"measurements restored")
	_check(a.skin_tone == "Olive" and a.underwear_color == "Navy", "skin and underwear restored")
	_check(a.hair_style == "Bob" and a.hair_color == "Auburn", "hair restored")
	_check(a.makeup.lips.color.is_equal_approx(Color(0.9, 0.1, 0.3))
			and is_equal_approx(a.makeup.lips.amount, 0.6), "makeup restored")
	_check(ch._loaded_sex == _sex and ch._loaded_hair == "Bob",
			"character shows the restored body and hair")


func _reset_character(ch: Character) -> void:
	ch.measurements.set_sex(1 - _sex)
	ch.appearance.apply_dict(Appearance.new().to_dict())


func _check_character_only(dir: String, ch: Character, menu: ProjectMenu) -> void:
	_sex = BodyMeasurements.Sex.MALE
	_set_character(ch)
	var path := dir.path_join("character_only.armourforge")
	_check(menu.save_to(path), "saves a project")
	_reset_character(ch)
	_check(menu.open_from(path), "opens it again")
	_check_character(ch)


func _check_round_trip(dir: String, main: Node3D, ch: Character, layer: ArmourLayer,
		menu: ProjectMenu) -> void:
	_set_character(ch)
	await process_frame
	layer.refresh()
	layer.set_gap_mm(6.5)
	layer.stretch = true
	var vam: ArmourPiece = layer.import_piece(dir.path_join("parts/vambrace.stl"), "forearm_l",
			ArmourSlots.FitType.ENCASING, "outer")
	var plate: ArmourPiece = layer.import_piece(dir.path_join("parts/chest_plate.3mf"), "chest",
			ArmourSlots.FitType.PLATE, "front")
	var helm: ArmourPiece = layer.import_piece(dir.path_join("parts/helmet.obj"), "helmet",
			ArmourSlots.FitType.ENCASING, "front")
	layer.set_orientation(vam, Basis(Vector3.BACK, PI / 2.0), false)
	vam.offset += Vector3(0.004, -0.01, 0.002)
	vam.rotation_deg = Vector3(3, -7, 11)
	vam.scale_factors *= Vector3(1.05, 0.97, 1.0)
	layer.placement_edited(vam)
	var mirror := layer.mirror_piece(vam)
	helm.visible = false
	helm.scale_factors = Vector3(999.99, 500.0, 999.99)  # 99999% saves and loads
	layer.placement_edited(helm)
	var before := {}
	for p in layer.pieces():
		before[p.display_name() + p.slot_id] = [p.global_transform, p.triangles.size(), p.to_dict()]

	var path := dir.path_join("knight.armourforge")
	_check(menu.save_to(path), "saves a project")
	_check(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"),
			"project file written (no temp file left)")
	_check(menu.current_path == path, "project becomes the open project")
	print("     project size %d bytes" % FileAccess.get_file_as_bytes(path).size())

	# Change everything, then open the project again.
	_reset_character(ch)
	layer.set_gap_mm(3.0)
	layer.stretch = false
	layer.remove_piece(plate)
	vam.offset = Vector3.ZERO
	layer.placement_edited(vam)
	layer.import_piece(dir.path_join("parts/greave_ascii.stl"), "shin_l", ArmourSlots.FitType.ENCASING, "front")
	var ui = main.get_node("UI/ArmourUI")
	ui.open_add_dialog()
	await process_frame
	ui.open_report_dialog()
	await process_frame

	_check(menu.open_from(path), "opens the project")
	await process_frame
	_check(not ui.is_add_dialog_open() and not ui.is_report_dialog_open(),
			"opening a project closes the Add Armour and Scale Report dialogs")
	_check_character(ch)
	_check(is_equal_approx(layer.gap_mm, 6.5) and layer.stretch, "fit settings restored")
	_check(ui._gap_custom.value == 6.5 and ui._gap_preset.selected == 2 and ui._fit_mode.selected == 1,
			"fit panel shows the restored settings")
	var after := layer.pieces()
	_check(after.size() == before.size(), "same number of pieces (%d)" % after.size())
	var all_match := true
	for p in after:
		var key := p.display_name() + p.slot_id
		if not before.has(key):
			all_match = false
			printerr("     unexpected piece ", key)
			continue
		var old: Array = before[key]
		var d: Dictionary = old[2]
		var same: bool = p.global_transform.is_equal_approx(old[0]) and p.triangles.size() == old[1] \
				and p.offset.is_equal_approx(d.offset) and p.rotation_deg.is_equal_approx(d.rotation_deg) \
				and p.scale_factors.is_equal_approx(d.scale_factors) \
				and p.orientation.is_equal_approx(d.orientation) and p.slot_id == d.slot_id \
				and p.fit_type == d.fit_type and p.side == d.side and p.visible == d.visible \
				and p.mirrored == d.mirrored and p.source_path == d.source_path
		if not same:
			all_match = false
			printerr("     differs: ", key)
	_check(all_match, "every piece back with its position, rotation, scale, part, type, side, visibility and orientation")
	var by_slot := {}
	for p in after:
		by_slot[p.slot_id] = p
	_check(by_slot.has("forearm_l") and by_slot.forearm_l.has_orientation(), "saved orientation restored")
	_check(by_slot.has("helmet") and not by_slot.helmet.visible, "hidden piece stays hidden")
	_check(by_slot.has("chest") and by_slot.chest.fit_type == ArmourSlots.FitType.PLATE, "plate keeps its type")
	_check(ui._rows.size() == after.size(), "pieces list shows the restored pieces")
	_check(by_slot.chest.clearance.get("covered", 0) > 0, "restored pieces are measured against the body")
	_check(bar_status(main).contains("knight"), "top bar says the project was opened")
	for p in layer.pieces():
		layer.remove_piece(p)
	await process_frame


func bar_status(main: Node3D) -> String:
	return main.get_node("UI/TopBar")._status.text


## Armour files that were deleted or moved along with the project.
func _check_missing_files(dir: String, ch: Character, layer: ArmourLayer, menu: ProjectMenu) -> void:
	var work := dir.path_join("work")
	DirAccess.make_dir_recursive_absolute(work.path_join("stl"))
	var src := work.path_join("stl/vambrace.stl")
	DirAccess.copy_absolute(dir.path_join("parts/vambrace.stl"), src)
	var p: ArmourPiece = layer.import_piece(src, "forearm_l", ArmourSlots.FitType.ENCASING, "outer")
	var tf := p.global_transform
	var path := work.path_join("gone.armourforge")
	menu.save_to(path)
	DirAccess.remove_absolute(src)
	var res := ProjectFile.open(path, ch, layer)
	_check(res.ok and res.missing.size() == 1, "missing original file is reported")
	var q: ArmourPiece = layer.pieces()[0] if layer.pieces().size() == 1 else null
	_check(q != null and q.global_transform.is_equal_approx(tf) and q.triangles.size() > 0,
			"piece still opens from the mesh saved in the project")
	if q:
		var err := layer.reload_piece(q, ArmourMeshImporter.Units.CENTIMETRES, q.up_axis)
		_check(err.contains("Can't find"), "changing units without the original says why it can't")
		var copy := layer.mirror_piece(q)
		_check(copy != null and copy.triangles.size() == q.triangles.size(), "mirroring works without the original")

	# The project and its armour folder moved together to another place.
	DirAccess.copy_absolute(dir.path_join("parts/vambrace.stl"), src)
	for x in layer.pieces():
		layer.remove_piece(x)
	layer.import_piece(src, "forearm_l", ArmourSlots.FitType.ENCASING, "outer")
	menu.save_to(path)
	var moved := dir.path_join("moved")
	DirAccess.make_dir_recursive_absolute(moved.path_join("stl"))
	DirAccess.copy_absolute(path, moved.path_join("gone.armourforge"))
	DirAccess.rename_absolute(src, moved.path_join("stl/vambrace.stl"))
	res = ProjectFile.open(moved.path_join("gone.armourforge"), ch, layer)
	_check(res.ok and res.missing.is_empty(), "files moved with the project are found next to it")
	_check(layer.pieces().size() == 1 and layer.pieces()[0].source_path == moved.path_join("stl/vambrace.stl"),
			"piece points at the moved file")
	for x in layer.pieces():
		layer.remove_piece(x)
	await process_frame


func _check_bad_files(dir: String, ch: Character, layer: ArmourLayer, menu: ProjectMenu) -> void:
	var p: ArmourPiece = layer.import_piece(dir.path_join("parts/vambrace.stl"), "forearm_l",
			ArmourSlots.FitType.ENCASING, "outer")
	var not_project := dir.path_join("parts/vambrace.stl")
	_check(not menu.open_from(not_project), "an armour file is not opened as a project")
	_check(layer.pieces().size() == 1 and is_instance_valid(p), "a failed open leaves everything as it was")
	_check(not menu.open_from(dir.path_join("nothing_here.armourforge")), "a missing project reports an error")
	var noext := dir.path_join("no_extension")
	_check(menu.save_to(noext) and FileAccess.file_exists(noext + ".armourforge"),
			"saving adds the .armourforge extension")
