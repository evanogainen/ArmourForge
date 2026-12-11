extends PanelContainer
## The bar along the top: app name, action buttons and a status message on
## the left, theme switch on the right.

const HEIGHT := 48

var _buttons := {}
var _actions: HBoxContainer
var _status: Label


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
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	row.add_child(_actions)
	_status = Label.new()
	_status.theme_type_variation = "HintLabel"
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.clip_text = true
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(_status)  # expands, pushing the theme switch to the right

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


## Adds a highlighted button after the app name, such as "Add Armour".
func add_action(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "AccentButton"
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_pressed)
	if _actions.get_child_count() == 0:
		# Some room between the app name and the first action.
		var pad := Control.new()
		pad.custom_minimum_size.x = 18
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_actions.add_child(pad)
	_actions.add_child(b)
	return b


## A short message next to the action buttons, such as "Saved knight.armourforge".
## The full text shows as a tooltip when it doesn't fit.
func set_status(text: String) -> void:
	_status.text = ("   " + text) if text != "" else ""
	_status.tooltip_text = text


func _on_theme_changed(spec: UiThemeSpec) -> void:
	for id in _buttons:
		_buttons[id].set_pressed_no_signal(id == spec.id)
