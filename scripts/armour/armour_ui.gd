extends Control
## The armour panel on the right: import STL/OBJ/3MF parts onto body slots,
## nudge them, auto-fit them with an air gap and report the scale factors.

signal focus_requested(y: float, distance: float)
signal selection_changed(piece: ArmourPiece)

const GAP_PRESETS := ["Tight (3 mm)", "Loose (10 mm)", "Custom"]
const SIDE_IDS := ["front", "back", "outer", "top", "shoulder"]
const SIDE_LABELS := ["Front", "Back", "Outer side", "Top", "Shoulder (outer, up)"]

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
var _gap_preset: OptionButton
var _gap_custom: SpinBox
var _list: ItemList
var _detail: VBoxContainer
var _sel_slot: OptionButton
var _sel_type: OptionButton
var _sel_side: OptionButton
var _sel_units: OptionButton
var _sel_up: OptionButton
var _pos: Array[SpinBox] = []
var _rot: Array[SpinBox] = []
var _scale_uniform: SpinBox
var _scale_axes: Array[SpinBox] = []
var _fit_info: Label
var _report: Label
var _selected: ArmourPiece


func setup(l: ArmourLayer) -> void:
	layer = l
	_slot_ids = layer.slots.keys()
	layer.pieces_changed.connect(_rebuild_list)
	layer.piece_updated.connect(_on_piece_updated)
	_build()
	_rebuild_list()


func _build() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.custom_minimum_size.x = 360
	panel.offset_left = -360
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "Armour"
	title.theme_type_variation = "PanelTitle"
	box.add_child(title)

	# --- Import ---
	_section(box, "Import a part (STL, OBJ, 3MF)")
	_import_slot = _option_row(box, "Body part", _slot_labels(), 0)
	_import_type = _option_row(box, "Type", ArmourSlots.FIT_LABELS, 0)
	_import_side = _option_row(box, "Plate faces", SIDE_LABELS, 0)
	_import_units = _option_row(box, "File units", ArmourMeshImporter.UNIT_LABELS, 0)
	_import_up = _option_row(box, "Up axis", ["Auto", "Z up (3D print)", "Y up"], 0)
	_import_slot.item_selected.connect(func(_i: int) -> void: _apply_slot_defaults())
	_import_type.item_selected.connect(func(i: int) -> void: _import_side.disabled = i != 0)
	_apply_slot_defaults()
	_import_fit = CheckBox.new()
	_import_fit.text = "Auto-fit on import"
	_import_fit.button_pressed = true
	box.add_child(_import_fit)
	var import_btn := Button.new()
	import_btn.text = "Import armour file..."
	import_btn.theme_type_variation = "AccentButton"
	import_btn.pressed.connect(func() -> void: _file_dialog.popup_centered_ratio(0.7))
	box.add_child(import_btn)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_file_dialog.filters = PackedStringArray(["*.stl, *.obj, *.3mf ; Armour models"])
	_file_dialog.use_native_dialog = true
	_file_dialog.files_selected.connect(_on_files_selected)
	add_child(_file_dialog)
	_save_dialog = FileDialog.new()
	_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.use_native_dialog = true
	add_child(_save_dialog)

	# --- Fit settings ---
	_section(box, "Fit")
	_gap_preset = _option_row(box, "Air gap", GAP_PRESETS, 0)
	_gap_custom = SpinBox.new()
	_gap_custom.min_value = 0.0
	_gap_custom.max_value = 100.0
	_gap_custom.step = 0.5
	_gap_custom.suffix = "mm"
	_gap_custom.value = ArmourLayer.GAP_TIGHT_MM
	_gap_custom.editable = false
	_row(box, "Gap (mm)", _gap_custom)
	_gap_preset.item_selected.connect(_on_gap_preset)
	_gap_custom.value_changed.connect(func(v: float) -> void: layer.set_gap_mm(v))
	var mode := _option_row(box, "Scaling", ["Keep proportions", "Stretch to fit (per axis)"], 0)
	mode.item_selected.connect(func(i: int) -> void: layer.stretch = i == 1)
	var refit := CheckBox.new()
	refit.text = "Refit when the body changes"
	refit.toggled.connect(func(on: bool) -> void: layer.refit_on_change = on)
	box.add_child(refit)
	var fit_all := Button.new()
	fit_all.text = "Auto-fit all pieces"
	fit_all.pressed.connect(func() -> void:
		for p in layer.pieces():
			layer.auto_fit(p)
		_sync_detail())
	box.add_child(fit_all)

	# --- Pieces ---
	_section(box, "Pieces")
	box.add_child(_small_label("Click a part in the view to select it. Drag the part to slide it, "
			+ "drag an arrow to move along that axis, or drag the white box to scale."))
	_list = ItemList.new()
	_list.custom_minimum_size.y = 110
	_list.item_selected.connect(func(i: int) -> void: _select(layer.pieces()[i]))
	box.add_child(_list)

	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	box.add_child(_detail)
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
			_status.text = err
			_sync_detail()
	_sel_units.item_selected.connect(reload)
	_sel_up.item_selected.connect(reload)

	_detail.add_child(_small_label("Position (mm): X across, Y along the part, Z forward"))
	_pos = _vector_row(_detail, -500.0, 500.0, 1.0, "mm", _on_position_changed)
	_detail.add_child(_small_label("Rotation (degrees)"))
	_rot = _vector_row(_detail, -180.0, 180.0, 1.0, "°", _on_rotation_changed)
	_scale_uniform = _spin(10.0, 400.0, 0.1, "%")
	_scale_uniform.value_changed.connect(_on_uniform_scale_changed)
	_row(_detail, "Scale", _scale_uniform)
	_detail.add_child(_small_label("Scale per file axis X / Y / Z (%)"))
	_scale_axes = _vector_row(_detail, 10.0, 400.0, 0.1, "%", _on_axis_scale_changed)

	var buttons := GridContainer.new()
	buttons.columns = 2
	_detail.add_child(buttons)
	for b in [["Snap to body", _on_snap], ["Auto-fit", _on_auto_fit],
			["Mirror to other side", _on_mirror], ["Export scaled STL...", _on_export_stl],
			["Look at it", _on_focus], ["Remove", _on_remove]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(b[1])
		buttons.add_child(btn)
	_fit_info = Label.new()
	_fit_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_fit_info)

	# --- Report ---
	_section(box, "Scale report")
	_report = Label.new()
	_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_report.add_theme_font_size_override("font_size", 13)
	box.add_child(_report)
	var rep_buttons := HBoxContainer.new()
	var copy := Button.new()
	copy.text = "Copy as CSV"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(layer.report_csv())
		_status.text = "Report copied to the clipboard.")
	rep_buttons.add_child(copy)
	var save := Button.new()
	save.text = "Save CSV..."
	save.pressed.connect(_on_save_csv)
	rep_buttons.add_child(save)
	box.add_child(rep_buttons)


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
	_status.text = "\n".join(errors) if errors.size() > 0 else "Imported %d part(s)." % paths.size()
	if last:
		_select(last)


# --- Selection and editing --------------------------------------------------

func _rebuild_list() -> void:
	var pieces := layer.pieces()
	_list.clear()
	for p in pieces:
		_list.add_item("%s  ->  %s" % [p.display_name(), layer.slots[p.slot_id].label])
	if _selected and not is_instance_valid(_selected):
		_selected = null
	if _selected == null or not _selected in pieces:
		_selected = pieces[-1] if pieces.size() > 0 else null
	if _selected:
		_list.select(pieces.find(_selected))
	_detail.visible = _selected != null
	for p in pieces:
		p.set_selected(p == _selected)
	selection_changed.emit(_selected)
	_sync_detail()
	_update_report()


func select(p: ArmourPiece) -> void:
	_select(p)


func _select(p: ArmourPiece) -> void:
	_selected = p
	_rebuild_list()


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
	_updating = false
	_update_fit_info()


func _on_piece_updated(p: ArmourPiece) -> void:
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


func _on_uniform_scale_changed(v: float) -> void:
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
		_selected.rotation_deg = Vector3.ZERO
		layer.snap(_selected)


func _on_auto_fit() -> void:
	if _selected:
		var ok := layer.auto_fit(_selected)
		_status.text = "" if ok else "Could not find a fit with that gap. Check the body part, type and rotation."


func _on_mirror() -> void:
	if _selected:
		var copy := layer.mirror_piece(_selected)
		_status.text = "" if copy else "This body part has no opposite side."
		if copy:
			_select(copy)


func _on_remove() -> void:
	if _selected:
		var p := _selected
		_selected = null
		layer.remove_piece(p)


func _on_focus() -> void:
	if _selected:
		var y := _selected.global_position.y
		focus_requested.emit(y, clampf(_selected.size_m.length() * 3.0, 0.9, 3.2))


func _on_export_stl() -> void:
	if _selected == null:
		return
	var p := _selected
	_save_dialog.filters = PackedStringArray(["*.stl ; STL"])
	_save_dialog.current_file = "%s_scaled.stl" % p.source_path.get_file().get_basename()
	_reconnect_save(func(path: String) -> void:
		var err := p.export_scaled_stl(path)
		_status.text = "Saved %s" % path.get_file() if err == OK else "Could not save (%s)" % error_string(err))
	_save_dialog.popup_centered_ratio(0.7)


func _on_save_csv() -> void:
	_save_dialog.filters = PackedStringArray(["*.csv ; CSV"])
	_save_dialog.current_file = "armour_scale_report.csv"
	_reconnect_save(func(path: String) -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(layer.report_csv())
			_status.text = "Saved %s" % path.get_file()
		else:
			_status.text = "Could not save the report.")
	_save_dialog.popup_centered_ratio(0.7)


func _reconnect_save(cb: Callable) -> void:
	for c in _save_dialog.file_selected.get_connections():
		_save_dialog.file_selected.disconnect(c.callable)
	_save_dialog.file_selected.connect(cb)


func _on_gap_preset(i: int) -> void:
	_gap_custom.editable = i == 2
	if i == 0:
		_gap_custom.value = ArmourLayer.GAP_TIGHT_MM
	elif i == 1:
		_gap_custom.value = ArmourLayer.GAP_LOOSE_MM
	layer.set_gap_mm(_gap_custom.value)


# --- Info -------------------------------------------------------------------

func _update_fit_info() -> void:
	if _selected == null:
		return
	var p := _selected
	var fs := p.file_scale() * 100.0
	var sz := p.file_size_mm()
	var text := "Scale: X %.1f%%  Y %.1f%%  Z %.1f%%\nSize: %.0f x %.0f x %.0f mm" % [
			fs.x, fs.y, fs.z, sz.x, sz.y, sz.z]
	var c := p.clearance
	if c.get("covered", 0) > 0:
		text += "\nGap to skin: closest %.1f mm, average %.1f mm" % [c.min * 1000.0, c.mean * 1000.0]
		if c.min < 0.0:
			text += "\nWarning: cuts into the body by %.1f mm" % (-c.min * 1000.0)
	else:
		text += "\nNot over this body part. Try Snap to body."
	_fit_info.text = text


func _update_report() -> void:
	var rows := layer.report()
	if rows.is_empty():
		_report.text = "No armour imported yet."
		return
	var lines := PackedStringArray()
	for r in rows:
		var scale_text: String
		if r.uniform:
			scale_text = "%.1f%%" % r.scale_x
		else:
			scale_text = "X %.1f%% Y %.1f%% Z %.1f%%" % [r.scale_x, r.scale_y, r.scale_z]
		var gap_text := "no overlap with body" if is_nan(r.min_gap_mm) else \
				("gap %.1f mm" % r.min_gap_mm if not r.intersects else "INTERSECTS %.1f mm" % -r.min_gap_mm)
		lines.append("%s (%s): %s, %s" % [r.piece, r.slot, scale_text, gap_text])
	_report.text = "\n".join(lines)


# --- Widgets ----------------------------------------------------------------

func _section(box: VBoxContainer, text: String) -> void:
	box.add_child(HSeparator.new())
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "SectionHeader"
	box.add_child(l)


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
	return sb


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
