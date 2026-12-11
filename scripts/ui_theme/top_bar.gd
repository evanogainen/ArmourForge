extends PanelContainer
## The bar along the top: app name on the left, theme switch on the right.

const HEIGHT := 48

var _buttons := {}


func setup(themes: ThemeManager) -> void:
	theme_type_variation = "TopBar"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	custom_minimum_size.y = HEIGHT
	offset_bottom = HEIGHT
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)

	var title := Label.new()
	title.text = "ArmourForge"
	title.theme_type_variation = "PanelTitle"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)

	var label := Label.new()
	label.text = "Theme"
	label.theme_type_variation = "HintLabel"
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var group := ButtonGroup.new()
	for id in UiThemes.ids():
		var b := Button.new()
		b.text = UiThemes.make(id).display_name
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.x = 84
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void: themes.set_theme(id))
		row.add_child(b)
		_buttons[id] = b
	themes.theme_changed.connect(_on_theme_changed)
	if themes.current:
		_on_theme_changed(themes.current)


func _on_theme_changed(spec: UiThemeSpec) -> void:
	for id in _buttons:
		_buttons[id].set_pressed_no_signal(id == spec.id)
