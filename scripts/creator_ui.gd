extends Control
## The character creator side panel. Built in code so each measurement or
## option added to the data resources shows up without editing scenes.

signal focus_requested(y: float, distance: float)

var measurements: BodyMeasurements
var appearance: Appearance

var _use_inches := false
var _spinboxes := {}
var _updating := false
var _sex_option: OptionButton


func setup(m: BodyMeasurements, a: Appearance) -> void:
	measurements = m
	appearance = a
	_build()
	measurements.measurements_changed.connect(_on_measurements_changed)


func _build() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.custom_minimum_size.x = 360
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "ArmourForge"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	# --- Body ---
	_section(box, "Body")
	var sex_opt := _option_row(box, "Sex", ["Female", "Male"], measurements.sex)
	_sex_option = sex_opt
	sex_opt.item_selected.connect(func(i: int) -> void:
		measurements.set_sex(i)
		_sync_spinboxes())
	var unit_opt := _option_row(box, "Units", ["cm", "inches"], 0)
	unit_opt.item_selected.connect(func(i: int) -> void:
		_use_inches = i == 1
		_sync_spinboxes())
	for id in BodyMeasurements.FIELDS:
		var sb := SpinBox.new()
		sb.step = 0.1
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.value_changed.connect(_on_measurement_changed.bind(id))
		_row(box, BodyMeasurements.FIELDS[id][0], sb)
		_spinboxes[id] = sb
	var reset := Button.new()
	reset.text = "Reset to average"
	reset.pressed.connect(func() -> void:
		measurements.reset_to_defaults()
		_sync_spinboxes())
	box.add_child(reset)
	_sync_spinboxes()

	# --- Skin & underwear ---
	_section(box, "Skin")
	_dict_option(box, "Skin tone", Appearance.SKIN_TONES, "skin_tone")
	_dict_option(box, "Underwear", Appearance.UNDERWEAR_COLORS, "underwear_color")

	# --- Hair ---
	_section(box, "Hair")
	_dict_option(box, "Style", Appearance.HAIR_STYLES, "hair_style")
	_dict_option(box, "Colour", Appearance.HAIR_COLORS, "hair_color")

	# --- Makeup ---
	_section(box, "Makeup")
	for id in Appearance.MAKEUP_LAYERS:
		var picker := ColorPickerButton.new()
		picker.color = appearance.makeup[id].color
		picker.custom_minimum_size = Vector2(40, 0)
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = 0.01
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := HBoxContainer.new()
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(picker)
		h.add_child(slider)
		_row(box, Appearance.MAKEUP_LAYERS[id][0], h)
		var apply := func(_v = null) -> void:
			appearance.set_makeup(id, picker.color, slider.value)
			focus_requested.emit(1.55, 0.9)
		picker.color_changed.connect(apply)
		slider.value_changed.connect(apply)

	_section(box, "View")
	var views := HBoxContainer.new()
	for v in [["Full body", 0.95, 3.2], ["Face", 1.55, 0.9]]:
		var b := Button.new()
		b.text = v[0]
		b.pressed.connect(func() -> void: focus_requested.emit(v[1], v[2]))
		views.add_child(b)
	box.add_child(views)


func _section(box: VBoxContainer, text: String) -> void:
	box.add_child(HSeparator.new())
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	box.add_child(l)


func _row(box: VBoxContainer, label: String, control: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 120
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	box.add_child(h)


func _option_row(box: VBoxContainer, label: String, items: Array, selected: int) -> OptionButton:
	var opt := OptionButton.new()
	for it in items:
		opt.add_item(it)
	opt.select(selected)
	_row(box, label, opt)
	return opt


func _dict_option(box: VBoxContainer, label: String, choices: Dictionary, prop: String) -> void:
	var keys := choices.keys()
	var opt := _option_row(box, label, keys, keys.find(appearance.get(prop)))
	opt.item_selected.connect(func(i: int) -> void: appearance.set_value(prop, keys[i]))


## Shows changes made outside the panel (scripts, loading a character).
func _on_measurements_changed() -> void:
	if not _updating:
		_sync_spinboxes()


func _sync_spinboxes() -> void:
	_updating = true
	if _sex_option:
		_sex_option.selected = measurements.sex
	var f := 1.0 / BodyMeasurements.CM_PER_INCH if _use_inches else 1.0
	for id in _spinboxes:
		var sb: SpinBox = _spinboxes[id]
		sb.suffix = "in" if _use_inches else "cm"
		sb.min_value = BodyMeasurements.FIELDS[id][1] * f
		sb.max_value = BodyMeasurements.FIELDS[id][2] * f
		sb.value = measurements.get_cm(id) * f
	_updating = false


func _on_measurement_changed(value: float, id: String) -> void:
	if _updating:
		return
	var cm := value * BodyMeasurements.CM_PER_INCH if _use_inches else value
	measurements.set_cm(id, cm)
