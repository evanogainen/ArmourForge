extends Control
## The armour panel on the right, driven by the list of imported pieces: each
## row shows the piece's name and scale with its body part underneath, an eye
## to show or hide it, and a right-click menu to delete it. Below the list are
## the selected piece's settings and the fit settings, all in sections that
## fold away. Importing lives in the "Add Armour" dialog (open_add_dialog) and
## the scale report in the "Scale Report" dialog (open_report_dialog), both
## opened from the top bar. "Realign..." opens the Realign dialog
## (realign_dialog.gd) for the selected piece.

signal focus_requested(y: float, distance: float)
signal selection_changed(piece: ArmourPiece)

const GAP_PRESETS := ["Tight (3 mm)", "Loose (10 mm)", "Custom"]
const SIDE_IDS := ["front", "back", "outer", "top", "shoulder"]
const SIDE_LABELS := ["Front", "Back", "Outer side", "Top", "Shoulder (outer, up)"]
const MENU_DELETE := 0
const MENU_REALIGN := 1
## Hover help for each row; replaces the paragraph that sat under the list.
const ROW_TIP := "Click to select. Right-click for more.\nIn the view: drag the part to slide it, " \
		+ "an arrow to move along that axis, a ring to turn it (Ctrl for 15° steps), " \
		+ "or the white box to scale."

var layer: ArmourLayer

var _slot_ids: Array = []
var _updating := false
var _import_slot: OptionButton
var _import_type: OptionButton
var _import_side: OptionButton
var _import_units: OptionButton
var _import_up: OptionButton
var _import_fit: CheckBox
var _file_dialog: FileDialog
var _save_dialog: FileDialog
var _status: Label
var _dialog: Control
var _dialog_status: Label
var _report_dialog: Control
var _report_status: Label
var _gap_preset: OptionButton
var _gap_custom: SpinBox
var _fit_mode: OptionButton
var _fit_refit: CheckBox
var _rows_box: VBoxContainer
var _rows := {}   # ArmourPiece -> {row, name, scale, slot, eye}
var _empty_label: Label
var _menu: PopupMenu
var _menu_piece: ArmourPiece
var _detail_section: CollapsibleSection
var _detail: VBoxContainer
var _sel_slot: OptionButton
var _sel_type: OptionButton
var _sel_side: OptionButton
var _sel_units: OptionButton
var _sel_up: OptionButton
var _pos: Array[SpinBox] = []
var _rot: Array[SpinBox] = []
var _scale_uniform: SpinBox
var _scale_slider: HSlider   # logarithmic, same value as _scale_uniform
var _scale_axes: Array[SpinBox] = []
var _fit_info: Label
var _report: Label
var _report_scroll: ScrollContainer
var _selected: ArmourPiece
var _realign: ArmourRealignDialog


func setup(l: ArmourLayer) -> void:
	layer = l
	_slot_ids = layer.slots.keys()
	layer.pieces_changed.connect(_rebuild_list)
	layer.piece_updated.connect(_on_piece_updated)
	_build()
	_build_dialog()
	_build_report_dialog()
	_realign = ArmourRealignDialog.new()
	_realign.saved.connect(_on_realign_saved)
	add_child(_realign)
	_rebuild_list()


func _build() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.custom_minimum_size.x = 360
	panel.offset_left = -360
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # never off the right edge
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "Armour"
	title.theme_type_variation = "PanelTitle"
	box.add_child(title)

	# --- Pieces ---
	var pieces := CollapsibleSection.add_to(box, "Pieces").content
	_empty_label = _small_label("No armour yet. Use Add Armour in the top bar to import parts.")
	pieces.add_child(_empty_label)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 2)
	pieces.add_child(_rows_box)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	pieces.add_child(_status)

	_menu = PopupMenu.new()
	_menu.add_item("Realign...", MENU_REALIGN)
	_menu.add_item("Delete", MENU_DELETE)
	_menu.id_pressed.connect(_on_menu_id)
	add_child(_menu)

	# --- Selected piece ---
	_detail_section = CollapsibleSection.add_to(box, "Selected piece")
	_detail = _detail_section.content
	_sel_slot = _option_row(_detail, "Body part", _slot_labels(), 0)
	_sel_slot.item_selected.connect(func(i: int) -> void:
		if _selected and not _updating:
			_selected.slot_id = _slot_ids[i]
			_selected.rotation_deg = Vector3.ZERO
			layer.snap(_selected)
			_rebuild_list())
	_sel_type = _option_row(_detail, "Type", ArmourSlots.FIT_LABELS, 0)
	_sel_type.item_selected.connect(func(i: int) -> void:
		if _selected and not _updating:
			_selected.fit_type = i
			_sel_side.disabled = i != 0
			layer.snap(_selected))
	_sel_side = _option_row(_detail, "Plate faces", SIDE_LABELS, 0)
	_sel_side.item_selected.connect(func(i: int) -> void:
		if _selected and not _updating:
			_selected.side = SIDE_IDS[i]
			layer.snap(_selected))
	_sel_units = _option_row(_detail, "File units", ArmourMeshImporter.UNIT_LABELS, 0)
	_sel_up = _option_row(_detail, "Up axis", ["Z up (3D print)", "Y up"], 0)
	var reload := func(_i: int) -> void:
		if _selected and not _updating:
			var err := layer.reload_piece(_selected, _sel_units.selected, _sel_up.selected)
			show_status(err)
			_sync_detail()
	_sel_units.item_selected.connect(reload)
	_sel_up.item_selected.connect(reload)

	var pos_l := _small_label("Position (mm)")
	pos_l.tooltip_text = "X across, Y along the part, Z forward"
	pos_l.mouse_filter = Control.MOUSE_FILTER_PASS
	_detail.add_child(pos_l)
	_pos = _vector_row(_detail, -500.0, 500.0, 1.0, "mm", _on_position_changed)
	_detail.add_child(_small_label("Rotation (degrees)"))
	_rot = _vector_row(_detail, -180.0, 180.0, 1.0, "°", _on_rotation_changed)
	var lo := ArmourPiece.MIN_SCALE * 100.0
	var hi := ArmourPiece.MAX_SCALE * 100.0
	_scale_uniform = _spin(lo, hi, 0.1, "%")
	_scale_uniform.tooltip_text = "Type any value from %.0f%% to %.0f%%" % [lo, hi]
	_scale_uniform.value_changed.connect(_on_uniform_scale_changed)
	_row(_detail, "Scale", _scale_uniform)
	# Logarithmic, so 10-400% keeps most of its travel and the far end still
	# reaches 99999%.
	_scale_slider = HSlider.new()
	_scale_slider.min_value = lo
	_scale_slider.max_value = hi
	_scale_slider.step = 0.1
	_scale_slider.exp_edit = true
	_scale_slider.value = 100.0
	_scale_slider.tooltip_text = "Drag to scale (logarithmic, %.0f%% to %.0f%%)" % [lo, hi]
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.value_changed.connect(_on_scale_slider_changed)
	_detail.add_child(_scale_slider)
	_detail.add_child(_small_label("Scale per file axis X / Y / Z (%)"))
	_scale_axes = _vector_row(_detail, lo, hi, 0.1, "%", _on_axis_scale_changed)
	for sb in _scale_axes:
		sb.suffix = ""  # the label says %, and 99999.0 only fits without it

	var realign := Button.new()
	realign.text = "Realign..."
	realign.tooltip_text = "Turn the part so it lines up with the limb. Used for snapping and auto-fit."
	realign.pressed.connect(open_realign_dialog)
	_detail.add_child(realign)
	var buttons := GridContainer.new()
	buttons.columns = 2
	_detail.add_child(buttons)
	for b in [["Snap to body", _on_snap], ["Auto-fit", _on_auto_fit],
			["Mirror to other side", _on_mirror], ["Export scaled STL...", _on_export_stl],
			["Look at it", _on_focus], ["Delete", _on_remove]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(b[1])
		buttons.add_child(btn)
	_fit_info = Label.new()
	_fit_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_fit_info)

	# --- Fit settings ---
	var fit := CollapsibleSection.add_to(box, "Fit").content
	_gap_preset = _option_row(fit, "Air gap", GAP_PRESETS, 0)
	_gap_custom = SpinBox.new()
	_gap_custom.min_value = 0.0
	_gap_custom.max_value = 100.0
	_gap_custom.step = 0.5
	_gap_custom.suffix = "mm"
	_gap_custom.value = ArmourLayer.GAP_TIGHT_MM
	_gap_custom.editable = false
	_row(fit, "Gap (mm)", _gap_custom)
	_gap_preset.item_selected.connect(_on_gap_preset)
	_gap_custom.value_changed.connect(func(v: float) -> void: layer.set_gap_mm(v))
	var mode := _option_row(fit, "Scaling", ["Keep proportions", "Stretch to fit (per axis)"], 0)
	mode.item_selected.connect(func(i: int) -> void: layer.stretch = i == 1)
	_fit_mode = mode
	var refit := CheckBox.new()
	_fit_refit = refit
	refit.text = "Refit when the body changes"
	refit.toggled.connect(func(on: bool) -> void: layer.refit_on_change = on)
	fit.add_child(refit)
	var fit_all := Button.new()
	fit_all.text = "Auto-fit all pieces"
	fit_all.pressed.connect(func() -> void:
		for p in layer.pieces():
			layer.auto_fit(p)
		_sync_detail())
	fit.add_child(fit_all)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.filters = PackedStringArray(["*.stl, *.obj, *.3mf ; Armour models"])
	_file_dialog.use_native_dialog = true
	var samples := bundled_samples_dir()
	if samples != "":
		_file_dialog.current_dir = samples
	_file_dialog.files_selected.connect(_on_files_selected)
	add_child(_file_dialog)
	_save_dialog = FileDialog.new()
	_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.use_native_dialog = true
	add_child(_save_dialog)


## In an exported build, the sample armour folder shipped next to the app
## (samples/armour beside the .exe or Linux binary, or beside the .app on
## macOS), or "" when running from the editor or when it isn't there.
static func bundled_samples_dir() -> String:
	if not OS.has_feature("template"):
		return ""
	var dir := OS.get_executable_path().get_base_dir()
	# macOS: ArmourForge.app/Contents/MacOS/ArmourForge
	for base in [dir, dir.path_join("../../..").simplify_path()]:
		var p: String = base.path_join("samples/armour")
		if DirAccess.dir_exists_absolute(p):
			return p
	return ""


# --- Dialogs ------------------------------------------------------------------

## A modal box over the view with a title and a Close button; returns the box
## to fill. Built from themed controls (not a separate window) so it follows
## the theme. Clicking the dimmed backdrop closes it too.
func _make_modal(node_name: String, title_text: String, width: float, on_close: Callable) -> Array:
	var root := Control.new()
	root.name = node_name
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			on_close.call())
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var win := PanelContainer.new()
	win.custom_minimum_size.x = width
	center.add_child(win)
	# Narrower than its usual width only when the window is too small for it.
	root.resized.connect(func() -> void:
		win.custom_minimum_size.x = minf(width, maxf(root.size.x - 32.0, 280.0)))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	win.add_child(box)

	var title_row := HBoxContainer.new()
	var title := Label.new()
	title.text = title_text
	title.theme_type_variation = "PanelTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var close := Button.new()
	close.text = "Close"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(on_close)
	title_row.add_child(close)
	box.add_child(title_row)
	return [root, box]


# --- Add Armour dialog --------------------------------------------------------

## Import settings and the button that picks the files.
func _build_dialog() -> void:
	var parts := _make_modal("AddArmourDialog", "Add Armour", 520, close_add_dialog)
	_dialog = parts[0]
	var imp: VBoxContainer = parts[1]
	imp.add_child(_small_label("Import a part (STL, OBJ, 3MF)"))
	_import_slot = _option_row(imp, "Body part", _slot_labels(), 0)
	_import_type = _option_row(imp, "Type", ArmourSlots.FIT_LABELS, 0)
	_import_side = _option_row(imp, "Plate faces", SIDE_LABELS, 0)
	_import_units = _option_row(imp, "File units", ArmourMeshImporter.UNIT_LABELS, 0)
	_import_up = _option_row(imp, "Up axis", ["Auto", "Z up (3D print)", "Y up"], 0)
	_import_slot.item_selected.connect(func(_i: int) -> void: _apply_slot_defaults())
	_import_type.item_selected.connect(func(i: int) -> void: _import_side.disabled = i != 0)
	_apply_slot_defaults()
	_import_fit = CheckBox.new()
	_import_fit.text = "Auto-fit on import"
	_import_fit.button_pressed = true
	imp.add_child(_import_fit)
	var import_btn := Button.new()
	import_btn.text = "Choose armour files..."
	import_btn.theme_type_variation = "AccentButton"
	import_btn.pressed.connect(func() -> void: _file_dialog.popup_centered_ratio(0.7))
	imp.add_child(import_btn)
	_dialog_status = Label.new()
	_dialog_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	imp.add_child(_dialog_status)


## Opens the Add Armour dialog, or closes it if it is already open.
func open_add_dialog() -> void:
	if _dialog.visible:
		close_add_dialog()
		return
	close_report_dialog()
	_dialog_status.text = ""
	_dialog.visible = true


func close_add_dialog() -> void:
	_dialog.visible = false


func is_add_dialog_open() -> bool:
	return _dialog.visible


# --- Scale Report dialog ------------------------------------------------------

## Scale, gap, orientation and fit check for every piece, with CSV export.
func _build_report_dialog() -> void:
	var parts := _make_modal("ScaleReportDialog", "Scale Report", 620, close_report_dialog)
	_report_dialog = parts[0]
	var box: VBoxContainer = parts[1]
	var rep_scroll := ScrollContainer.new()
	rep_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rep_scroll.custom_minimum_size.y = 260
	box.add_child(rep_scroll)
	_report_scroll = rep_scroll
	_report_dialog.resized.connect(_fit_report)
	_report = Label.new()
	_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_report.theme_type_variation = "HintLabel"
	rep_scroll.add_child(_report)
	_report.resized.connect(_fit_report)  # its line count changes with its width
	var rep_buttons := HBoxContainer.new()
	var copy := Button.new()
	copy.text = "Copy as CSV"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(layer.report_csv())
		_report_status.text = "Report copied to the clipboard.")
	rep_buttons.add_child(copy)
	var save := Button.new()
	save.text = "Save CSV..."
	save.pressed.connect(_on_save_csv)
	rep_buttons.add_child(save)
	_report_status = Label.new()
	_report_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_report_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_report_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_report_status.theme_type_variation = "HintLabel"
	rep_buttons.add_child(_report_status)
	box.add_child(rep_buttons)


## Opens the Scale Report dialog, or closes it if it is already open.
func open_report_dialog() -> void:
	if _report_dialog.visible:
		close_report_dialog()
		return
	close_add_dialog()
	_report_status.text = ""
	_update_report()
	_report_dialog.visible = true
	_fit_report.call_deferred()


func close_report_dialog() -> void:
	_report_dialog.visible = false


func is_report_dialog_open() -> bool:
	return _report_dialog.visible


# --- Realign dialog ---------------------------------------------------------

## Opens the Realign dialog for the selected piece.
func open_realign_dialog() -> void:
	if _selected == null:
		return
	close_add_dialog()
	close_report_dialog()
	var slot: Dictionary = layer.slots[_selected.slot_id]
	var facing := layer.facing_vector(_selected)
	var label := "Outside" if _selected.fit_type == ArmourSlots.FitType.PLATE else "Front"
	_realign.open(_selected, facing, label, slot.axis == "segment")


func is_realign_dialog_open() -> bool:
	return _realign.is_open()


func _on_realign_saved(p: ArmourPiece, b: Basis, refit: bool) -> void:
	if not is_instance_valid(p):
		return
	layer.set_orientation(p, b, refit)
	show_status("Saved the orientation for %s." % p.display_name())
	if p == _selected:
		_sync_detail()


## Theme colours for the parts of the UI drawn in 3D (the Realign view).
func apply_theme_spec(spec: UiThemeSpec) -> void:
	_realign.apply_theme_spec(spec)


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _dialog and _dialog.visible:
		close_add_dialog()
		get_viewport().set_input_as_handled()
	elif _report_dialog and _report_dialog.visible:
		close_report_dialog()
		get_viewport().set_input_as_handled()


# --- Import -----------------------------------------------------------------

func _slot_labels() -> Array:
	return _slot_ids.map(func(id: String) -> String: return layer.slots[id].label)


func _apply_slot_defaults() -> void:
	var slot: Dictionary = layer.slots[_slot_ids[_import_slot.selected]]
	_import_type.select(slot.type)
	_import_side.select(SIDE_IDS.find(slot.side))
	_import_side.disabled = slot.type != ArmourSlots.FitType.PLATE


func _on_files_selected(paths: PackedStringArray) -> void:
	var errors := PackedStringArray()
	var last: ArmourPiece
	for path in paths:
		var up := _import_up.selected - 1  # -1 = format default
		var result: Variant = layer.import_piece(path, _slot_ids[_import_slot.selected],
				_import_type.selected, SIDE_IDS[_import_side.selected],
				_import_units.selected, up, _import_fit.button_pressed)
		if result is String:
			errors.append("%s: %s" % [path.get_file(), result])
		else:
			last = result
	if errors.size() > 0:
		_dialog_status.text = "\n".join(errors)
	else:
		show_status("Imported %d part(s)." % paths.size())
		close_add_dialog()
	if last:
		_select(last)


# --- Selection and editing --------------------------------------------------

func _rebuild_list() -> void:
	var pieces := layer.pieces()
	for c in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	_rows.clear()
	for p in pieces:
		_add_row(p)
	_empty_label.visible = pieces.is_empty()
	if _selected and not is_instance_valid(_selected):
		_selected = null
	if _selected == null or not _selected in pieces:
		_selected = pieces[-1] if pieces.size() > 0 else null
	_detail_section.visible = _selected != null
	for p in pieces:
		p.set_selected(p == _selected)
	_refresh_rows()
	selection_changed.emit(_selected)
	_sync_detail()
	_update_report()


## One row in the pieces list: eye toggle, then name and scale over the body
## part in a smaller font.
func _add_row(p: ArmourPiece) -> void:
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 6
	pad.content_margin_right = 8
	pad.content_margin_top = 4
	pad.content_margin_bottom = 4
	row.add_theme_stylebox_override("panel", pad)
	row.draw.connect(_draw_row_back.bind(row, p))
	row.mouse_entered.connect(row.queue_redraw)
	row.mouse_exited.connect(row.queue_redraw)
	row.gui_input.connect(_on_row_input.bind(p))
	_rows_box.add_child(row)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(h)
	var eye := Control.new()
	eye.custom_minimum_size = Vector2(24, 24)
	eye.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eye.mouse_filter = Control.MOUSE_FILTER_STOP
	eye.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	eye.tooltip_text = "Show or hide this piece"
	eye.draw.connect(_draw_eye.bind(eye, p))
	eye.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			set_piece_visible(p, not p.visible)
			eye.accept_event())
	h.add_child(eye)

	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(text)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(top)
	var dot := Control.new()
	dot.custom_minimum_size = Vector2(12, 12)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.draw.connect(_draw_state_dot.bind(dot, p))
	top.add_child(dot)
	var name_l := Label.new()
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(name_l)
	var scale_l := Label.new()
	top.add_child(scale_l)
	var slot_l := Label.new()
	slot_l.theme_type_variation = "HintLabel"
	text.add_child(slot_l)
	_rows[p] = {"row": row, "name": name_l, "scale": scale_l, "slot": slot_l, "eye": eye,
			"dot": dot}
	_update_row(p)


func _update_row(p: ArmourPiece) -> void:
	if not _rows.has(p):
		return
	var r: Dictionary = _rows[p]
	r.name.text = p.display_name()
	r.name.tooltip_text = p.source_path
	r.scale.text = scale_text(p)
	r.slot.text = layer.slots[p.slot_id].label
	# The red / amber dot is the only collision cue in the list; the distance
	# is in the row's tooltip and in the Selected piece info.
	var warning := collision_text(p, layer.gap_mm)
	r.dot.visible = warning != ""
	r.row.tooltip_text = ROW_TIP if warning == "" else warning[0].to_upper() + warning.substr(1) + "\n\n" + ROW_TIP
	r.row.modulate.a = 1.0 if p.visible else 0.55
	r.row.queue_redraw()
	r.eye.queue_redraw()
	r.dot.queue_redraw()


## Short warning for the pieces list and report; "" when the piece is clear.
static func collision_text(p: ArmourPiece, gap_mm: float) -> String:
	match p.collision_state:
		ArmourCollision.State.COLLIDING:
			return "cuts in %.1f mm" % (-p.body_distance * 1000.0)
		ArmourCollision.State.NEAR:
			return "%.1f mm, inside %s mm gap" % [maxf(p.body_distance * 1000.0, 0.0),
					String.num(gap_mm, 1)]
	return ""


## Red or amber dot with a dark ring, so it reads on light and dark panels.
func _draw_state_dot(dot: Control, p: ArmourPiece) -> void:
	var c := ArmourPiece.COLLIDING_COLOUR if p.collision_state == ArmourCollision.State.COLLIDING \
			else ArmourPiece.NEAR_COLOUR
	var mid := dot.size * 0.5
	dot.draw_circle(mid, 5.5, Color(0, 0, 0, 0.6))
	dot.draw_circle(mid, 4.3, c)


func _refresh_rows() -> void:
	for p in _rows:
		_update_row(p)


## The piece's scale as shown in the list: one number when it is scaled the
## same on every axis, otherwise X / Y / Z in the file's axes.
static func scale_text(p: ArmourPiece) -> String:
	var fs := p.file_scale() * 100.0
	if is_equal_approx(fs.x, fs.y) and is_equal_approx(fs.y, fs.z):
		return "%.1f%%" % fs.x
	return "%.0f / %.0f / %.0f%%" % [fs.x, fs.y, fs.z]


func set_piece_visible(p: ArmourPiece, on: bool) -> void:
	p.visible = on
	_update_row(p)


## Selected and hover backgrounds come from the theme's list styles.
func _draw_row_back(row: PanelContainer, p: ArmourPiece) -> void:
	var sb: StyleBox
	if p == _selected:
		sb = row.get_theme_stylebox("selected", "ItemList")
	elif Rect2(Vector2.ZERO, row.size).has_point(row.get_local_mouse_position()):
		sb = row.get_theme_stylebox("hovered", "ItemList")
	if sb:
		row.draw_style_box(sb, Rect2(Vector2.ZERO, row.size))


## An eye in the text colour; dimmed and struck through when hidden.
func _draw_eye(eye: Control, p: ArmourPiece) -> void:
	var c := eye.get_theme_color("font_color", "Label")
	if not p.visible:
		c.a *= 0.5
	var mid := eye.size * 0.5
	var w := 9.0
	var h := 5.5
	var pts := PackedVector2Array()
	for i in 17:
		var x := -w + 2.0 * w * i / 16.0
		pts.append(mid + Vector2(x, -h * (1.0 - (x / w) * (x / w))))
	for i in range(15, 0, -1):
		var x := -w + 2.0 * w * i / 16.0
		pts.append(mid + Vector2(x, h * (1.0 - (x / w) * (x / w))))
	pts.append(pts[0])
	eye.draw_polyline(pts, c, 1.5, true)
	eye.draw_circle(mid, 2.6, c)
	if not p.visible:
		eye.draw_line(mid + Vector2(-8, 7), mid + Vector2(8, -7), c, 1.8, true)


func _on_row_input(event: InputEvent, p: ArmourPiece) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		_select(p)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_select(p)
		_menu_piece = p
		var pos := get_viewport().get_mouse_position()
		if not get_viewport().gui_embed_subwindows:
			pos += Vector2(get_window().position)
		_menu.popup(Rect2i(Vector2i(pos), Vector2i.ZERO))
	else:
		return
	accept_event()


func _on_menu_id(id: int) -> void:
	if id == MENU_DELETE and is_instance_valid(_menu_piece):
		delete_piece(_menu_piece)
	elif id == MENU_REALIGN and is_instance_valid(_menu_piece):
		_select(_menu_piece)
		open_realign_dialog()
	_menu_piece = null


func delete_piece(p: ArmourPiece) -> void:
	if p == _selected:
		_selected = null
	layer.remove_piece(p)


func select(p: ArmourPiece) -> void:
	_select(p)


func _select(p: ArmourPiece) -> void:
	if p == _selected:
		return
	_selected = p
	_detail_section.visible = _selected != null
	for piece in layer.pieces():
		piece.set_selected(piece == _selected)
	_refresh_rows()
	selection_changed.emit(_selected)
	_sync_detail()


func _sync_detail() -> void:
	if _selected == null:
		return
	_updating = true
	var p := _selected
	_sel_slot.select(_slot_ids.find(p.slot_id))
	_sel_type.select(p.fit_type)
	_sel_side.select(SIDE_IDS.find(p.side))
	_sel_side.disabled = p.fit_type != ArmourSlots.FitType.PLATE
	_sel_units.select(p.units)
	_sel_up.select(p.up_axis)
	for i in 3:
		_pos[i].value = p.offset[i] * 1000.0
		_rot[i].value = p.rotation_deg[i]
	var fs := p.file_scale()
	for i in 3:
		_scale_axes[i].value = fs[i] * 100.0
	_scale_uniform.value = (fs.x + fs.y + fs.z) / 3.0 * 100.0
	_scale_slider.value = _scale_uniform.value
	_updating = false
	_update_fit_info()


func _on_piece_updated(p: ArmourPiece) -> void:
	_update_row(p)
	if p == _selected:
		_sync_detail()
	_update_report()


func _on_position_changed(_v: float) -> void:
	if _selected and not _updating:
		_selected.offset = Vector3(_pos[0].value, _pos[1].value, _pos[2].value) / 1000.0
		layer.placement_edited(_selected)


func _on_rotation_changed(_v: float) -> void:
	if _selected and not _updating:
		_selected.rotation_deg = Vector3(_rot[0].value, _rot[1].value, _rot[2].value)
		layer.placement_edited(_selected)


func _on_scale_slider_changed(v: float) -> void:
	if not _updating:
		_scale_uniform.value = v  # applies it through _on_uniform_scale_changed


func _on_uniform_scale_changed(v: float) -> void:
	if not _updating:
		_updating = true
		_scale_slider.value = v
		_updating = false
	if _selected and not _updating:
		var old := _selected.scale_factors
		var avg := (old.x + old.y + old.z) / 3.0
		_selected.scale_factors = old * (v / 100.0 / avg)
		layer.placement_edited(_selected)


func _on_axis_scale_changed(_v: float) -> void:
	if _selected and not _updating:
		var fs := Vector3(_scale_axes[0].value, _scale_axes[1].value, _scale_axes[2].value) / 100.0
		_selected.scale_factors = ArmourMeshImporter.scale_in_file_axes(fs, _selected.up_axis)
		layer.placement_edited(_selected)


func _on_snap() -> void:
	if _selected:
		_selected.rotation_deg = Vector3.ZERO  # the saved orientation stays
		layer.snap(_selected)


func _on_auto_fit() -> void:
	if _selected:
		var ok := layer.auto_fit(_selected)
		show_status("" if ok else "Could not find a fit with that gap. Check the body part, type and rotation.")


func _on_mirror() -> void:
	if _selected:
		var copy := layer.mirror_piece(_selected)
		show_status("" if copy else "This body part has no opposite side.")
		if copy:
			_select(copy)


func _on_remove() -> void:
	if _selected:
		delete_piece(_selected)


func _on_focus() -> void:
	if _selected:
		var y := _selected.global_position.y
		var size := (_selected.size_m * _selected.scale_factors.abs()).length()
		focus_requested.emit(y, maxf(size * 3.0, 0.9))  # the camera makes room for big pieces


func _on_export_stl() -> void:
	if _selected == null:
		return
	var p := _selected
	_save_dialog.filters = PackedStringArray(["*.stl ; STL"])
	_save_dialog.current_file = "%s_scaled.stl" % p.source_path.get_file().get_basename()
	_reconnect_save(func(path: String) -> void:
		var err := p.export_scaled_stl(path)
		show_status("Saved %s" % path.get_file() if err == OK else "Could not save (%s)" % error_string(err)))
	_save_dialog.popup_centered_ratio(0.7)


func _on_save_csv() -> void:
	_save_dialog.filters = PackedStringArray(["*.csv ; CSV"])
	_save_dialog.current_file = "armour_scale_report.csv"
	_reconnect_save(func(path: String) -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(layer.report_csv())
			_report_status.text = "Saved %s" % path.get_file()
		else:
			_report_status.text = "Could not save the report.")
	_save_dialog.popup_centered_ratio(0.7)


func _reconnect_save(cb: Callable) -> void:
	for c in _save_dialog.file_selected.get_connections():
		_save_dialog.file_selected.disconnect(c.callable)
	_save_dialog.file_selected.connect(cb)


## Shows the layer's fit settings (after opening a project).
func sync_fit_settings() -> void:
	var preset := 2
	if is_equal_approx(layer.gap_mm, ArmourLayer.GAP_TIGHT_MM):
		preset = 0
	elif is_equal_approx(layer.gap_mm, ArmourLayer.GAP_LOOSE_MM):
		preset = 1
	_gap_preset.select(preset)
	_gap_custom.editable = preset == 2
	_gap_custom.set_value_no_signal(layer.gap_mm)
	_fit_mode.select(1 if layer.stretch else 0)
	_fit_refit.set_pressed_no_signal(layer.refit_on_change)


## Shows a message under the pieces list.
func show_status(text: String) -> void:
	_status.text = text
	_status.visible = text != ""


## Closes the Add Armour, Scale Report and Realign dialogs (before opening a project).
func close_dialogs() -> void:
	close_add_dialog()
	close_report_dialog()
	if _realign.is_open():
		_realign.close_dialog()


func _on_gap_preset(i: int) -> void:
	_gap_custom.editable = i == 2
	if i == 0:
		_gap_custom.value = ArmourLayer.GAP_TIGHT_MM
	elif i == 1:
		_gap_custom.value = ArmourLayer.GAP_LOOSE_MM
	layer.set_gap_mm(_gap_custom.value)


# --- Info -------------------------------------------------------------------

## Size, gap to the skin and the collision state. Scale is already in the
## spin boxes above, so it is not repeated here.
func _update_fit_info() -> void:
	if _selected == null:
		return
	var p := _selected
	var sz := p.file_size_mm()
	var lines := ["Size: %.0f x %.0f x %.0f mm" % [sz.x, sz.y, sz.z]]
	var c := p.clearance
	if c.get("covered", 0) > 0:
		lines.append("Gap to skin: closest %.1f mm, average %.1f mm" % [c.min * 1000.0, c.mean * 1000.0])
	else:
		lines.append("Not over this body part. Try Snap to body.")
	match p.collision_state:
		ArmourCollision.State.COLLIDING:
			lines.append("Red: cuts into the body by %.1f mm" % (-p.body_distance * 1000.0))
		ArmourCollision.State.NEAR:
			lines.append("Amber: %.1f mm from the body, inside the %s mm air gap" % [
					maxf(p.body_distance * 1000.0, 0.0), String.num(layer.gap_mm, 1)])
	_fit_info.text = "\n".join(lines)


func _update_report() -> void:
	var rows := layer.report()
	if rows.is_empty():
		_report.text = "No armour imported yet."
		_fit_report.call_deferred()
		return
	var lines := PackedStringArray()
	for r in rows:
		var scale_text: String
		if r.uniform:
			scale_text = "%.1f%%" % r.scale_x
		else:
			scale_text = "X %.1f%% Y %.1f%% Z %.1f%%" % [r.scale_x, r.scale_y, r.scale_z]
		var gap_text: String
		match r.fit_state:
			"colliding":
				gap_text = "COLLIDES, cuts in %.1f mm" % -r.closest_mm
			"too close":
				gap_text = "TOO CLOSE, %.1f mm (air gap %s mm)" % [maxf(r.closest_mm, 0.0),
						String.num(layer.gap_mm, 1)]
			"hidden":
				gap_text = "hidden, not checked"
			_:
				gap_text = "clear of the body" if is_nan(r.closest_mm) \
						else "clear, closest %.1f mm" % r.closest_mm
		var line := "%s (%s): %s, %s" % [r.piece, r.slot, scale_text, gap_text]
		if r.oriented:
			line += ", realigned %.0f° / %.0f° / %.0f°" % [
					r.orientation_deg.x, r.orientation_deg.y, r.orientation_deg.z]
		lines.append(line)
	_report.text = "\n".join(lines)
	_fit_report.call_deferred()


## Grows the report list with the window (up to the length of the report),
## so a tall window shows more rows before it scrolls.
func _fit_report() -> void:
	if _report_scroll == null or not _report_dialog.visible or _report.size.x < 50.0:
		return
	var room := _report_dialog.size.y - 180.0  # title, buttons and margins
	var line := _report.get_line_height() + _report.get_theme_constant("line_spacing")
	var want := _report.get_line_count() * line + 8.0
	_report_scroll.custom_minimum_size.y = clampf(want, minf(200.0, room), maxf(room, 120.0))


# --- Widgets ----------------------------------------------------------------

func _small_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "HintLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _row(box: VBoxContainer, label: String, control: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 100
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	box.add_child(h)


func _option_row(box: VBoxContainer, label: String, items: Array, selected: int) -> OptionButton:
	var opt := OptionButton.new()
	opt.clip_text = true
	opt.fit_to_longest_item = false  # long body part names would widen the panel
	for it in items:
		opt.add_item(it)
	opt.select(selected)
	_row(box, label, opt)
	return opt


func _spin(lo: float, hi: float, step: float, suffix: String) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.suffix = suffix
	sb.custom_arrow_step = step * 10.0 if suffix == "%" else step
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if suffix == "%":
		sb.value_changed.connect(func(v: float) -> void: sb.custom_arrow_step = arrow_step_pct(v))
	return sb


## Arrow and wheel step for a percentage box: 1% below 1000%, then 10%, then
## 100% from 10000%, so large scales don't take thousands of clicks.
static func arrow_step_pct(v: float) -> float:
	return maxf(1.0, pow(10.0, floorf(log(maxf(v, 1.0)) / log(10.0)) - 2.0))


func _vector_row(box: VBoxContainer, lo: float, hi: float, step: float, suffix: String,
		cb: Callable) -> Array[SpinBox]:
	var h := HBoxContainer.new()
	var out: Array[SpinBox] = []
	for i in 3:
		var sb := _spin(lo, hi, step, suffix)
		sb.value_changed.connect(cb)
		h.add_child(sb)
		out.append(sb)
	box.add_child(h)
	return out
