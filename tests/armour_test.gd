extends SceneTree
## Armour import and fit test: godot --headless -s res://tests/armour_test.gd
## Writes sample pieces in every format, imports them onto the MPFB body,
## auto-fits them and checks the air gap. Exits non-zero on failure.

const Samples := preload("res://tools/make_sample_armour.gd")

var _failures := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("ok   ", msg)


func _initialize() -> void:
	var dir := OS.get_user_data_dir().path_join("armour_test")
	Samples.write_all(dir)
	_check_importers(dir)

	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ch: Character = main.get_node("Character")
	var layer: ArmourLayer = ch.get_node("Armour")
	if not layer.has_body():
		print("skip armour fitting (no MPFB body in assets/characters)")
		quit(_failures)
		return
	await _check_fitting(dir, ch, layer)
	await _check_gizmo(main, layer)
	await _check_realign(dir, main, layer)
	await _check_panel(main, layer)
	await _check_collision(main, layer)
	await _check_large_scale(main, layer)
	print("\n%d failure(s)" % _failures)
	quit(1 if _failures > 0 else 0)


func _check_importers(dir: String) -> void:
	var expected := Samples.vambrace().size()
	var bin := ArmourMeshImporter.load_file(dir.path_join("vambrace.stl"))
	_check(bin.ok and bin.triangles.size() == expected, "binary STL loads every triangle")
	var ascii := ArmourMeshImporter.load_file(dir.path_join("greave_ascii.stl"))
	_check(ascii.ok and ascii.triangles.size() == Samples.greave().size(), "ASCII STL loads")
	var obj := ArmourMeshImporter.load_file(dir.path_join("helmet.obj"))
	_check(obj.ok and obj.triangles.size() == Samples.helmet().size(), "OBJ loads")
	_check(obj.up == ArmourMeshImporter.UpAxis.Y_UP, "OBJ defaults to Y up")
	var tmf := ArmourMeshImporter.load_file(dir.path_join("chest_plate.3mf"))
	_check(tmf.ok and tmf.triangles.size() == Samples.chest_plate().size(), "3MF loads")
	_check(tmf.ok and tmf.units == ArmourMeshImporter.Units.MILLIMETRES, "3MF reads its unit")
	var raw := Samples.chest_plate()
	_check(tmf.ok and tmf.triangles[0].is_equal_approx(raw[0] + Vector3(0, 0, 50)),
			"3MF build transform is applied")
	_check(ArmourMeshImporter.guess_units(bin.triangles) == ArmourMeshImporter.Units.MILLIMETRES,
			"mm file is detected as mm")
	var metres := PackedVector3Array()
	for v in bin.triangles:
		metres.append(v / 1000.0)
	_check(ArmourMeshImporter.guess_units(metres) == ArmourMeshImporter.Units.METRES,
			"metre file is detected as metres")
	var bad := ArmourMeshImporter.load_file(dir.path_join("missing.stl"))
	_check(not bad.ok, "missing file reports an error")


func _gap_ok(p: ArmourPiece, gap_mm: float, slack_mm: float) -> bool:
	var c := p.clearance
	if c.get("covered", 0) == 0:
		return false
	var lo: float = c.min * 1000.0
	print("     %s on %s: scale %s, closest gap %.2f mm, mean %.2f mm, cells %d" % [
			p.display_name(), p.slot_id, p.file_scale(), lo, c.mean * 1000.0, c.covered])
	return lo >= gap_mm - 0.5 and lo <= gap_mm + slack_mm


func _check_fitting(dir: String, ch: Character, layer: ArmourLayer) -> void:
	for id in layer.slots:
		_check(not layer.region(id).is_empty(), "body has a region for %s" % id)

	layer.set_gap_mm(3.0)
	var t0 := Time.get_ticks_msec()
	var vam: Variant = layer.import_piece(dir.path_join("vambrace.stl"), "forearm_l",
			ArmourSlots.FitType.ENCASING, "outer")
	print("     vambrace fit took %d ms" % (Time.get_ticks_msec() - t0))
	_check(vam is ArmourPiece, "vambrace imports onto the left forearm")
	if not vam is ArmourPiece:
		return
	_check(_gap_ok(vam, 3.0, 2.0), "vambrace fits with a tight 3 mm gap")
	_check(vam.scale_factors.x < 1.0, "oversized vambrace is scaled down")
	var rows := layer.report()
	_check(rows.size() == 1 and absf(rows[0].scale_x - vam.file_scale().x * 100.0) < 0.01,
			"report gives the vambrace scale in percent")

	layer.set_gap_mm(10.0)
	layer.auto_fit(vam)
	_check(_gap_ok(vam, 10.0, 2.5), "loose 10 mm gap refits the vambrace")

	layer.set_gap_mm(6.0)
	layer.stretch = true
	layer.auto_fit(vam)
	_check(_gap_ok(vam, 6.0, 2.5), "stretch-to-fit keeps the custom 6 mm gap")
	_check(not is_equal_approx(vam.scale_factors.x, vam.scale_factors.z),
			"stretch-to-fit scales the cross-section axes separately")
	layer.stretch = false

	var copy := layer.mirror_piece(vam)
	_check(copy != null and copy.slot_id == "forearm_r", "mirror copies the vambrace to the right forearm")
	if copy:
		_check(copy.global_position.x < 0.0 and vam.global_position.x > 0.0,
				"mirrored copy sits on the other side")
		_check(copy.clearance.get("min", -1.0) > 0.0, "mirrored copy does not cut into the body")

	var greave: Variant = layer.import_piece(dir.path_join("greave_ascii.stl"), "shin_r",
			ArmourSlots.FitType.ENCASING, "front")
	_check(greave is ArmourPiece and _gap_ok(greave, 6.0, 3.0), "tapered greave fits the right shin")

	layer.set_gap_mm(3.0)
	var helm: Variant = layer.import_piece(dir.path_join("helmet.obj"), "helmet",
			ArmourSlots.FitType.ENCASING, "front")
	_check(helm is ArmourPiece and _gap_ok(helm, 3.0, 2.0), "helmet (OBJ) fits the head")

	var chest: Variant = layer.import_piece(dir.path_join("chest_plate.3mf"), "chest",
			ArmourSlots.FitType.PLATE, "front")
	_check(chest is ArmourPiece and _gap_ok(chest, 3.0, 1.0), "chest plate (3MF) sits 3 mm off the chest")
	if chest is ArmourPiece:
		_check(chest.global_position.z > ch.global_position.z, "chest plate is on the front")

	var paul: Variant = layer.import_piece(dir.path_join("pauldron.stl"), "pauldron_l",
			ArmourSlots.FitType.PLATE, "shoulder")
	_check(paul is ArmourPiece and _gap_ok(paul, 3.0, 1.0), "pauldron sits on the left shoulder")

	# Snap without fitting keeps the file's real size.
	var raw: Variant = layer.import_piece(dir.path_join("vambrace.stl"), "upper_arm_r",
			ArmourSlots.FitType.ENCASING, "outer", ArmourMeshImporter.Units.AUTO, -1, false)
	_check(raw is ArmourPiece and raw.scale_factors == Vector3.ONE, "import without auto-fit keeps 100% scale")

	# Manual nudge moves the piece and updates the gap.
	var before: float = vam.clearance.min
	vam.offset += Vector3(0.02, 0, 0)
	layer.placement_edited(vam)
	_check(vam.clearance.min < before, "nudging the vambrace sideways changes the gap")

	# Body changes move pieces with their slot.
	var helm_y: float = helm.global_position.y
	ch.measurements.set_cm("height", 185.0)
	layer.refresh()
	_check(helm.global_position.y > helm_y + 0.05, "helmet follows a taller body")
	layer.refit_on_change = true
	layer.refresh()
	_check(_gap_ok(helm, 3.0, 2.0), "refit on body change keeps the gap")

	ch.measurements.set_sex(BodyMeasurements.Sex.MALE)
	await process_frame
	layer.refresh()
	_check(_gap_ok(helm, 3.0, 2.0), "armour refits onto the male body")

	var out := OS.get_user_data_dir().path_join("armour_test/vambrace_scaled.stl")
	_check(vam.export_scaled_stl(out) == OK, "scaled STL exports")
	var back := ArmourMeshImporter.load_file(out)
	if back.ok:
		var aabb := AABB(back.triangles[0], Vector3.ZERO)
		for v in back.triangles:
			aabb = aabb.expand(v)
		_check(aabb.size.distance_to(vam.file_size_mm()) < 0.5, "exported STL has the scaled size")
	var csv := layer.report_csv()
	_check(csv.split("\n", false).size() == layer.pieces().size() + 1, "CSV report has a row per piece")
	print(csv)


func _mouse(gizmo: ArmourGizmo, pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	gizmo._unhandled_input(e)


func _move(gizmo: ArmourGizmo, pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = pos
	gizmo._unhandled_input(e)


func _drag(gizmo: ArmourGizmo, from: Vector2, to: Vector2) -> void:
	_mouse(gizmo, from, true)
	for i in range(1, 6):
		_move(gizmo, from.lerp(to, i / 5.0))
	_mouse(gizmo, to, false)


func _check_gizmo(main: Node3D, layer: ArmourLayer) -> void:
	var gizmo: ArmourGizmo = main.get_node("ArmourGizmo")
	var ui = main.get_node("UI/ArmourUI")
	var cam: Camera3D = main.get_node("Camera3D")
	root.size = Vector2i(1600, 900)  # headless windows are tiny otherwise
	cam.focus(1.0, 3.2)
	await process_frame
	var chest: ArmourPiece
	for p in layer.pieces():
		if p.slot_id == "chest":
			chest = p
	if chest == null:
		_check(false, "chest plate present for gizmo test")
		return
	layer.refit_on_change = false
	# Click a point on the plate away from the gizmo handles.
	var aside := chest.global_position + chest.frame.basis.x * 0.12 + chest.frame.basis.y * 0.08
	var click := cam.unproject_position(aside)
	_check(gizmo.pick_piece(click) == chest, "ray pick finds the chest plate under the mouse")
	_mouse(gizmo, click, true)
	_mouse(gizmo, click, false)
	_check(ui._selected == chest and gizmo.piece == chest, "clicking the plate selects it in the panel")

	gizmo._process(0.0)
	var before := chest.offset
	_drag(gizmo, click, click + Vector2(40, 0))
	_check(chest.offset.distance_to(before) > 0.005, "dragging the plate slides it")

	gizmo._process(0.0)
	before = chest.offset
	var o := cam.unproject_position(gizmo.global_position)
	var tip := cam.unproject_position(gizmo.global_position + gizmo.axis_dir(1) * gizmo.scale.x * 0.7)
	var along := (tip - o).normalized()
	_drag(gizmo, tip, tip + along * 40.0)
	var d := chest.offset - before
	_check(d.y > 0.005 and absf(d.x) < 0.0005 and absf(d.z) < 0.0005,
			"dragging the green arrow moves only along Y (%s)" % d)

	gizmo._process(0.0)
	var s0 := chest.scale_factors
	o = cam.unproject_position(gizmo.global_position)
	_drag(gizmo, o, o + Vector2(60, 0))
	_check(chest.scale_factors.x > s0.x * 1.1, "dragging the white box scales the plate up")
	_check(chest.clearance.has("min"), "gap readout updates after a gizmo drag")

	# Rotation rings: they change the hand-set Rotation, never the saved
	# orientation, and the panel shows the same numbers.
	var saved := Basis(Vector3.UP, 0.3)
	chest.orientation = saved
	chest.rotation_deg = Vector3.ZERO
	layer.placement_edited(chest)
	gizmo._process(0.0)
	# Blue ring where it crosses the green one: the face-on ring wins.
	var cross := cam.unproject_position(gizmo.ring_point(2, 0.0))
	_check(gizmo._handle_at(cross) == gizmo.H_RING + 2, "where rings cross, the face-on one is picked")
	var start := cam.unproject_position(gizmo.ring_point(2, PI / 4.0))  # blue ring, upper right
	_check(gizmo._handle_at(start) == gizmo.H_RING + 2, "the blue ring is under the mouse")
	_drag(gizmo, start, start + Vector2(-30, -30))  # along it, anticlockwise
	var r := chest.rotation_deg
	_check(r.z > 5.0 and absf(r.x) < 0.5 and absf(r.y) < 0.5,
			"dragging the blue ring turns the plate around Z (%s)" % r)
	_check(r == r.round(), "ring turns are whole degrees (%s)" % r)
	_check(chest.orientation.is_equal_approx(saved), "ring drag keeps the saved orientation")
	_check(Vector3(ui._rot[0].value, ui._rot[1].value, ui._rot[2].value) == r,
			"panel Rotation fields follow the ring drag")
	_check(chest.basis.orthonormalized().is_equal_approx(
			(chest.frame.basis * chest.placement_basis()).orthonormalized()),
			"the plate's transform matches its rotation and orientation")

	gizmo._process(0.0)
	var before_rot := chest.rotation_deg
	var gy := cam.unproject_position(gizmo.ring_point(1, -PI / 4.0))  # green ring, front left
	_check(gizmo._handle_at(gy) == gizmo.H_RING + 1, "the green ring is under the mouse")
	_drag(gizmo, gy, gy + Vector2(40, 0))
	var q := Basis.from_euler(chest.rotation_deg * (PI / 180.0)) \
			* Basis.from_euler(before_rot * (PI / 180.0)).inverse()
	_check(absf(q.get_rotation_quaternion().get_axis().dot(Vector3.UP)) > 0.99
			and q.get_rotation_quaternion().get_angle() > deg_to_rad(5.0),
			"dragging the green ring turns the plate around Y")

	chest.rotation_deg = Vector3.ZERO
	chest.orientation = Basis.IDENTITY
	layer.placement_edited(chest)
	gizmo._process(0.0)
	_mouse(gizmo, Vector2(20, 20), true)  # empty corner
	_check(gizmo._drag == gizmo.Drag.NONE, "a press away from the armour is left for the camera")
	_mouse(gizmo, Vector2(20, 20), false)


## The right-hand panel: one row per piece, visibility toggles, delete, the
## Add Armour and Scale Report dialogs and folding sections.
func _check_panel(main: Node3D, layer: ArmourLayer) -> void:
	var ui = main.get_node("UI/ArmourUI")
	var pieces := layer.pieces()
	_check(ui._rows.size() == pieces.size(), "pieces list has a row per piece")
	var p: ArmourPiece = pieces[0]
	var r: Dictionary = ui._rows[p]
	_check(r.name.text == p.display_name() and r.slot.text.begins_with(layer.slots[p.slot_id].label),
			"row shows the piece name and its body part")
	_check(r.scale.text.ends_with("%"), "row shows the scale (%s)" % r.scale.text)
	ui.set_piece_visible(p, false)
	_check(not p.visible, "eye toggle hides the piece")
	var gizmo: ArmourGizmo = main.get_node("ArmourGizmo")
	ui.select(p)
	gizmo._process(0.0)
	_check(not gizmo.visible, "no handles on a hidden piece")
	ui.set_piece_visible(p, true)
	_check(p.visible, "eye toggle shows it again")

	var n := pieces.size()
	ui._menu_piece = p
	ui._on_menu_id(ui.MENU_DELETE)
	await process_frame
	_check(layer.pieces().size() == n - 1 and not is_instance_valid(p), "right-click Delete removes the piece")
	_check(ui._rows.size() == n - 1, "deleted piece leaves the list")

	_check(not ui.is_add_dialog_open(), "Add Armour dialog starts closed")
	var bar := main.get_node("UI/TopBar")
	var add: Button
	for b in bar.find_children("*", "Button", true, false):
		if b.text == "Add Armour":
			add = b
	_check(add != null, "top bar has an Add Armour button")
	if add:
		add.pressed.emit()
	_check(ui.is_add_dialog_open(), "Add Armour opens the dialog")
	_check(not ui.is_report_dialog_open(), "Scale Report dialog stays closed")
	_check(ui._dialog.find_children("*", "Label", true, false).all(
			func(l: Label) -> bool: return l != ui._report), "Add Armour has no scale report")

	var rep: Button
	for b in bar.find_children("*", "Button", true, false):
		if b.text == "Scale Report":
			rep = b
	_check(rep != null, "top bar has a Scale Report button")
	if rep:
		rep.pressed.emit()
	_check(ui.is_report_dialog_open() and not ui.is_add_dialog_open(),
			"Scale Report opens its own dialog and closes Add Armour")
	_check(ui._report.text.count("\n") == layer.pieces().size() - 1, "dialog shows the scale report")
	var csv_buttons: Array = ui._report_dialog.find_children("*", "Button", true, false).filter(
			func(b: Button) -> bool: return b.text in ["Copy as CSV", "Save CSV..."])
	_check(csv_buttons.size() == 2, "report dialog has the copy and save CSV buttons")
	if rep:
		rep.pressed.emit()
	_check(not ui.is_report_dialog_open(), "Scale Report button closes it again")

	var sections := main.find_children("*", "CollapsibleSection", true, false)
	_check(sections.size() >= 9, "panels use collapsible sections (%d)" % sections.size())
	var s: CollapsibleSection = sections[0]
	s.collapsed = true
	_check(not s.panel.visible, "a section folds away")
	s.collapsed = false
	_check(s.panel.visible, "and opens again")


## Realign dialog and saved orientation: a vambrace lying on its side fits
## like the upright one once its orientation is saved, and the orientation
## is mirrored and shown in the report. (Projects save it: project_test.gd.)
func _check_realign(dir: String, main: Node3D, layer: ArmourLayer) -> void:
	var path := dir.path_join("vambrace.stl")
	var upright: ArmourPiece = layer.import_piece(path, "forearm_l", ArmourSlots.FitType.ENCASING, "outer")
	_check(not upright.has_orientation(), "new file starts with no orientation")
	var good := upright.file_scale().x

	var lying: ArmourPiece = layer.import_piece(path, "forearm_l", ArmourSlots.FitType.ENCASING, "outer")
	var tilt := Basis(Vector3.BACK, PI / 2.0)  # modelled lying along X
	var tris := lying.triangles.duplicate()
	for i in tris.size():
		tris[i] = tilt * tris[i]
	lying.set_triangles(tris)
	layer.auto_fit(lying)
	print("     upright scale %.3f, lying (not realigned) %.3f" % [good, lying.file_scale().x])
	_check(absf(lying.file_scale().x - good) > 0.05, "a part lying on its side fits badly")

	var ui = main.get_node("UI/ArmourUI")
	ui.select(lying)
	ui.open_realign_dialog()
	_check(ui.is_realign_dialog_open(), "Realign opens the dialog for the selected piece")
	var dlg: ArmourRealignDialog = ui._realign
	await process_frame
	dlg.guess_from_shape()
	var along := dlg.orientation * tilt * Vector3.UP
	_check(absf(along.y) > 0.98, "Guess from shape turns the long side onto the line (%.3f)" % along.y)
	# Set it exactly, as a user would with the -90 button.
	dlg.set_orientation(tilt.inverse())
	dlg.drag_rotate(Vector2(30, 0))
	_check(not dlg.orientation.is_equal_approx(tilt.inverse()), "dragging in the view turns the part")
	dlg.set_orientation(tilt.inverse())
	_check(is_equal_approx(dlg._spins[2].value, -90.0), "rotation boxes show the angle (%.1f)" % dlg._spins[2].value)
	dlg.save_and_close()
	_check(not ui.is_realign_dialog_open(), "Save orientation closes the dialog")
	_check(lying.orientation.is_equal_approx(tilt.inverse()), "orientation is stored on the piece")
	print("     realigned scale %.3f" % lying.file_scale().x)
	_check(absf(lying.file_scale().x - good) < 0.02 and _gap_ok(lying, layer.gap_mm, 2.0),
			"auto-fit uses the saved orientation")
	var up_world := lying.global_basis.orthonormalized() * (tilt * Vector3.UP)
	var limb := upright.global_basis.orthonormalized() * Vector3.UP
	_check(absf(up_world.normalized().dot(limb.normalized())) > 0.98, "the part sits along the limb")
	lying.rotation_deg = Vector3(0, 0, 10)
	layer.snap(lying)
	ui._on_snap()
	_check(lying.orientation.is_equal_approx(tilt.inverse()) and lying.rotation_deg == Vector3.ZERO,
			"Snap to body keeps the saved orientation")

	var copy := layer.mirror_piece(lying)
	_check(copy.orientation.is_equal_approx(ArmourPiece.mirror_basis(lying.orientation)),
			"mirroring mirrors the orientation")
	var csv := layer.report_csv()
	_check(csv.contains("Realigned") and csv.contains(",yes,0.0,0.0,-90.0"), "CSV report has the orientation")
	_check(ui._report.text.contains("realigned"), "scale report shows realigned pieces")

	var again: ArmourPiece = layer.import_piece(path, "forearm_r", ArmourSlots.FitType.ENCASING, "outer")
	_check(not again.has_orientation(), "a new import starts unaligned (orientations live in projects)")
	ui.open_realign_dialog()
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	dlg._input(esc)
	_check(not ui.is_realign_dialog_open(), "Escape closes the dialog")
	for p in [upright, lying, copy, again]:
		layer.remove_piece(p)
	await process_frame


## Red / amber / normal colouring from the whole-body collision check.
func _check_collision(main: Node3D, layer: ArmourLayer) -> void:
	var ui = main.get_node("UI/ArmourUI")
	var ch: Character = main.get_node("Character")
	for p in layer.pieces():
		layer.remove_piece(p)
	await process_frame
	layer.set_gap_mm(3.0)
	var dir := OS.get_user_data_dir().path_join("armour_test")
	var v: ArmourPiece = layer.import_piece(dir + "/vambrace.stl", "forearm_l",
			ArmourSlots.FitType.ENCASING, "outer")
	await process_frame
	var S := ArmourCollision.State
	_check(v.collision_state == S.CLEAR, "auto-fitted vambrace is shown normally (closest %.1f mm)"
			% (v.body_distance * 1000.0))
	_check(v.material_override.albedo_color == ArmourPiece.METAL_COLOUR, "normal piece keeps the metal colour")
	_check(not ui._rows[v].dot.visible, "no warning dot on a clear piece")

	layer.set_gap_mm(10.0)
	_check(v.collision_state == S.NEAR, "a bigger air gap turns it amber")
	_check(v.material_override.albedo_color == ArmourPiece.NEAR_COLOUR, "amber piece is tinted amber")
	_check(ui._rows[v].dot.visible and "inside 10.0 mm gap" in ui._rows[v].row.tooltip_text,
			"pieces list shows the amber dot, distance on hover")
	_check(ui._rows[v].slot.text == layer.slots[v.slot_id].label, "row text stays just the body part")
	layer.set_gap_mm(3.0)
	_check(v.collision_state == S.CLEAR, "back to the tight gap it is normal again")

	var fitted := v.scale_factors
	var t := Time.get_ticks_usec()
	v.scale_factors = fitted * 0.85
	layer.placement_edited(v)
	var quick_ms := (Time.get_ticks_usec() - t) / 1000.0
	_check(v.collision_state == S.COLLIDING, "scaling it down into the arm turns it red")
	_check(v.material_override.albedo_color == ArmourPiece.COLLIDING_COLOUR, "red piece is tinted red")
	print("     edit with quick check took %.1f ms" % quick_ms)
	_check(v in layer._pending_full, "a full check follows a hand edit")
	layer._finish_checks()
	_check(v.collision_state == S.COLLIDING and layer._pending_full.is_empty(), "full check agrees")
	_check(ui._rows[v].dot.visible and "Cuts in" in ui._rows[v].row.tooltip_text,
			"pieces list shows the red dot, distance on hover")
	var row: Dictionary = layer.report()[0]
	_check(row.fit_state == "colliding" and row.intersects and row.closest_mm < 0.0,
			"report marks it colliding")
	_check(ui._report.text.contains("COLLIDES"), "scale report text says it collides")
	_check(layer.report_csv().contains(",colliding"), "CSV has the fit check")

	v.scale_factors = fitted
	layer.placement_edited(v)
	layer._finish_checks()
	_check(v.collision_state == S.CLEAR, "scaling back clears it")

	# Pushed sideways into the arm: moving counts, not just scaling.
	v.offset.x += 0.03
	layer.placement_edited(v)
	_check(v.collision_state == S.COLLIDING, "moving it into the arm turns it red")
	v.rotation_deg = Vector3(0, 0, 25)
	layer.placement_edited(v)
	layer._finish_checks()
	_check(v.collision_state == S.COLLIDING, "rotation is checked too")

	ui.set_piece_visible(v, false)
	_check(v.collision_state == S.NONE, "hidden pieces are not checked")
	_check(layer.report()[0].fit_state == "hidden", "report says hidden")
	ui.set_piece_visible(v, true)
	_check(v.collision_state == S.COLLIDING, "showing it checks it again")

	# Body changes: a much thicker forearm collides with the fitted piece.
	v.offset = Vector3.ZERO
	v.rotation_deg = Vector3.ZERO
	layer.auto_fit(v)
	_check(v.collision_state == S.CLEAR, "auto-fit clears the warning")
	var key: String = layer._collision_key
	ch.measurements.set_cm("forearm", 34.0)
	await process_frame
	layer.refresh()
	_check(layer._collision_key != key, "body grid rebuilt after measurements change")
	_check(v.collision_state == S.COLLIDING, "a thicker forearm turns it red (cuts in %.1f mm)"
			% (-v.body_distance * 1000.0))


## Scales up to 99999%: the boxes, slider and handle reach it, auto-fit can
## grow a tiny file, and collision, mirroring, the report and the camera cope.
func _check_large_scale(main: Node3D, layer: ArmourLayer) -> void:
	var ui = main.get_node("UI/ArmourUI")
	var gizmo: ArmourGizmo = main.get_node("ArmourGizmo")
	var cam: Camera3D = main.get_node("Camera3D")
	for p in layer.pieces():
		layer.remove_piece(p)
	await process_frame
	layer.set_gap_mm(3.0)
	var dir := OS.get_user_data_dir().path_join("armour_test")
	var v: ArmourPiece = layer.import_piece(dir + "/vambrace.stl", "forearm_l",
			ArmourSlots.FitType.ENCASING, "outer")
	await process_frame
	ui.select(v)
	var fitted := v.scale_factors

	_check(ui._scale_uniform.max_value == 99999.0 and ui._scale_axes[1].max_value == 99999.0,
			"scale boxes go up to 99999%")
	_check(ui._scale_slider.exp_edit and ui._scale_slider.max_value == 99999.0,
			"scale slider is logarithmic up to 99999%")
	_check(ui._scale_slider.get_as_ratio() > 0.25 and ui._scale_slider.get_as_ratio() < 0.35,
			"100%% sits near the low end of the slider (%.2f)" % ui._scale_slider.get_as_ratio())
	ui._scale_uniform.value = 99999.0
	await process_frame
	_check(absf(v.file_scale().x - 999.99) < 0.01 and absf(v.file_scale().z - 999.99) < 0.01,
			"typing 99999%% scales the piece to 99999%% (%s)" % v.file_scale())
	_check(is_equal_approx(ui._scale_slider.value, 99999.0), "slider follows the typed value")
	_check(ui._scale_uniform.custom_arrow_step == 100.0, "arrows step 100% at 99999%")
	_check(ui.arrow_step_pct(150.0) == 1.0 and ui.arrow_step_pct(2500.0) == 10.0,
			"arrows step 1% below 1000%, 10% above")
	_check(ui.scale_text(v) == "99999.0%", "pieces list shows 99999.0%")
	_check(layer.report()[0].scale_x > 99998.0 and ui._report.text.contains("99999.0%"),
			"scale report shows 99999%")
	_check(layer.report_csv().contains("99999"), "CSV has 99999%")
	_check(v.collision_state == ArmourCollision.State.CLEAR and v.material_override != null,
			"a huge piece around the body is checked without errors (clear)")

	ui._scale_slider.value = 400.0
	_check(absf(v.file_scale().y - 4.0) < 0.001 and is_equal_approx(ui._scale_uniform.value, 400.0),
			"dragging the slider scales the piece")
	ui._scale_axes[0].value = 50000.0
	_check(absf(v.file_scale().x - 500.0) < 0.001 and absf(v.file_scale().y - 4.0) < 0.001,
			"per-axis box takes 50000%")

	# Handle: a long drag stops at 99999%.
	v.scale_factors = Vector3.ONE * 900.0
	layer.placement_edited(v)
	ui._on_focus()
	await process_frame
	var size := (v.size_m * v.scale_factors).length()
	_check(cam.distance >= size and cam.far > cam.distance + size and cam.max_distance >= cam.distance,
			"Look at it backs the camera off far enough (%.0f m)" % cam.distance)
	gizmo._process(0.0)
	var o := cam.unproject_position(gizmo.global_position)
	_drag(gizmo, o, o + Vector2(3000, 0))
	_check(v.scale_factors.x <= ArmourPiece.MAX_SCALE + 1e-3 and v.scale_factors.x > 999.0,
			"dragging the white box stops at 99999%% (%.2f)" % v.scale_factors.x)

	var m := layer.mirror_piece(v)
	_check(m != null and m.scale_factors.is_equal_approx(v.scale_factors), "mirror keeps a 99999% scale")
	if m:
		layer.remove_piece(m)

	# Auto-fit grows a file a hundred times too small.
	var tiny := PackedVector3Array()
	for p in v.samples:
		tiny.append(p * 0.01)
	var f := layer._fitter(v.slot_id)
	var big: Dictionary = f.fit_encasing(tiny, v.placement_basis(), false, layer._extent(v.slot_id))
	print("     tiny file fits at %.0f%% (normal fit %.1f%%)" % [big.scale.x * 100.0, fitted.x * 100.0])
	_check(big.ok and big.scale.x > 50.0, "auto-fit can scale a tiny piece past 500%")

	ui._scale_uniform.value = 100.0
	ui._on_focus()
	_check(cam.max_distance == 6.0 and cam.distance < 6.0, "camera limits return to normal for a normal piece")
