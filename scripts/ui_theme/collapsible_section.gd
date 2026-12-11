class_name CollapsibleSection
extends VBoxContainer
## A section header that folds its group of controls away when clicked.
## Header and box use the theme's SectionHeader and SectionPanel styles, so
## they follow every UI theme. Put the section's rows into `content`.

signal toggled(collapsed: bool)

var header: Label
var panel: PanelContainer
var content: VBoxContainer
var collapsed := false: set = set_collapsed


## Adds a section with the given title to box and returns it.
static func add_to(box: Container, title: String, start_collapsed := false) -> CollapsibleSection:
	var s := CollapsibleSection.new()
	s.name = title.validate_node_name()
	box.add_child(s)
	s._build(title)
	s.collapsed = start_collapsed
	return s


func _build(title: String) -> void:
	add_theme_constant_override("separation", 0)
	header = Label.new()
	header.text = title
	header.theme_type_variation = "SectionHeader"
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	header.tooltip_text = "Click to show or hide"
	header.gui_input.connect(_on_header_input)
	header.draw.connect(_draw_arrow)
	add_child(header)
	# A little space between header and box without moving the header.
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gap)
	panel = PanelContainer.new()
	panel.theme_type_variation = "SectionPanel"
	panel.add_to_group(ThemeManager.SECTION_GROUP)
	add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	panel.add_child(content)


func set_collapsed(on: bool) -> void:
	collapsed = on
	if panel == null:
		return
	panel.visible = not on
	get_child(1).visible = not on
	header.queue_redraw()
	toggled.emit(on)


func _on_header_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		collapsed = not collapsed
		header.accept_event()


## A small triangle at the right end of the header: down when open, right
## when folded. Drawn in the header's text colour so it suits every theme.
func _draw_arrow() -> void:
	var c := header.get_theme_color("font_color")
	var h := header.size.y
	var mid := Vector2(header.size.x - 16.0, h * 0.5)
	var r := clampf(h * 0.18, 3.5, 6.0)
	var pts: PackedVector2Array
	if collapsed:
		pts = [mid + Vector2(-r * 0.6, -r), mid + Vector2(r * 0.8, 0), mid + Vector2(-r * 0.6, r)]
	else:
		pts = [mid + Vector2(-r, -r * 0.6), mid + Vector2(r, -r * 0.6), mid + Vector2(0, r * 0.8)]
	header.draw_colored_polygon(pts, c)
