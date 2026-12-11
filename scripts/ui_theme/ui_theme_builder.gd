class_name UiThemeBuilder
## Turns a UiThemeSpec into a Godot Theme for the whole app, plus a small
## sub-theme for section panels whose background needs different text colours.
##
## Type variations the UI code can use (Control.theme_type_variation):
##   PanelTitle     Label: big heading at the top of a side panel
##   SectionHeader  Label: header above a group of controls
##   HintLabel      Label: small help text
##   SectionPanel   PanelContainer: the box around a group of controls
##   TopBar         PanelContainer: the bar along the top
##   AccentButton   Button: highlighted call to action


static func build(s: UiThemeSpec) -> Theme:
	var t := Theme.new()
	if s.body_font:
		t.default_font = s.body_font
	t.default_font_size = s.body_size
	var heading_font: Font = s.heading_font if s.heading_font else s.body_font

	# --- Panels ---
	var panel := _box(s, s.panel_bg, s.panel_border, s.panel_border_width, 12)
	panel.shadow_size = s.shadow_size
	panel.shadow_color = s.shadow_color
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	t.set_type_variation("TopBar", "PanelContainer")
	var bar := StyleBoxFlat.new()
	bar.bg_color = s.top_bar_bg
	bar.border_color = s.top_bar_border
	bar.border_width_bottom = s.panel_border_width
	bar.content_margin_left = 16
	bar.content_margin_right = 16
	bar.content_margin_top = 6
	bar.content_margin_bottom = 6
	bar.shadow_size = s.shadow_size
	bar.shadow_color = s.shadow_color
	t.set_stylebox("panel", "TopBar", bar)

	t.set_type_variation("SectionPanel", "PanelContainer")
	var sec := _box(s, s.section_bg, s.section_border, s.border_width, 10)
	sec.shadow_size = 0
	t.set_stylebox("panel", "SectionPanel", sec)

	# --- Labels ---
	t.set_color("font_color", "Label", s.text)
	t.set_type_variation("PanelTitle", "Label")
	t.set_font("font", "PanelTitle", heading_font)
	t.set_font_size("font_size", "PanelTitle", s.title_size)
	t.set_color("font_color", "PanelTitle", s.heading)

	t.set_type_variation("SectionHeader", "Label")
	t.set_font("font", "SectionHeader", heading_font)
	t.set_font_size("font_size", "SectionHeader", s.section_size)
	t.set_color("font_color", "SectionHeader", s.heading)
	var head := StyleBoxFlat.new()
	head.bg_color = s.section_header_bg
	head.border_color = s.section_header_border
	head.border_width_bottom = maxi(1, s.border_width)
	if s.section_header_bg.a > 0.0:
		head.border_width_top = s.border_width
		head.border_width_left = s.border_width
		head.border_width_right = s.border_width
		_corners(s, head)
	head.content_margin_left = 10
	head.content_margin_right = 10
	head.content_margin_top = 4
	head.content_margin_bottom = 4
	t.set_stylebox("normal", "SectionHeader", head)

	t.set_type_variation("HintLabel", "Label")
	t.set_font_size("font_size", "HintLabel", s.hint_size)
	t.set_color("font_color", "HintLabel", s.text_dim)

	# --- Buttons ---
	for type in ["Button", "OptionButton", "MenuButton", "ColorPickerButton"]:
		_button_styles(t, type, s, s.button_bg, s.button_hover, s.button_pressed, s.button_border, s.text)
	t.set_type_variation("AccentButton", "Button")
	_button_styles(t, "AccentButton", s, s.cta_bg, s.cta_hover, s.cta_bg.darkened(0.2), s.cta_border, s.cta_text)
	# Toggle buttons (the theme switch) show their "on" state in the accent.
	var on := _box(s, s.accent, s.accent, s.border_width, 8)
	on.content_margin_top = 4
	on.content_margin_bottom = 4
	t.set_stylebox("pressed", "Button", on)
	t.set_stylebox("hover_pressed", "Button", on)
	t.set_color("font_pressed_color", "Button", s.accent_text)
	t.set_color("font_hover_pressed_color", "Button", s.accent_text)

	for type in ["CheckBox", "CheckButton"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var e := StyleBoxEmpty.new()
			e.content_margin_left = 2
			e.content_margin_top = 2
			e.content_margin_bottom = 2
			t.set_stylebox(st, type, e)
		t.set_color("font_color", type, s.text)
		t.set_color("font_hover_color", type, s.text.lightened(0.15))
		t.set_color("font_pressed_color", type, s.text)
		t.set_color("font_hover_pressed_color", type, s.text.lightened(0.15))
		t.set_color("font_focus_color", type, s.text)
		t.set_color("font_disabled_color", type, s.text_disabled)
	t.set_icon("checked", "CheckBox", _check_icon(s.accent, Color(s.panel_bg.darkened(0.4), 1.0), true))
	t.set_icon("unchecked", "CheckBox", _check_icon(s.accent, Color(s.panel_bg.darkened(0.4), 1.0), false))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(s.text_disabled, Color(s.panel_bg.darkened(0.4), 1.0), true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(s.text_disabled, Color(s.panel_bg.darkened(0.4), 1.0), false))

	# --- Text fields and spin boxes ---
	var field := _box(s, s.field_bg, s.field_border, s.border_width, 8)
	field.content_margin_top = 3
	field.content_margin_bottom = 3
	var field_focus := field.duplicate()
	field_focus.border_color = s.accent
	var field_ro := field.duplicate()
	field_ro.bg_color = Color(s.field_bg, s.field_bg.a * 0.55)
	field_ro.border_color = Color(s.field_border, 0.5)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", field_ro)
	t.set_color("font_color", "LineEdit", s.field_text)
	t.set_color("font_uneditable_color", "LineEdit", Color(s.field_text, 0.6))
	t.set_color("caret_color", "LineEdit", s.field_text)
	t.set_color("selection_color", "LineEdit", Color(s.accent, 0.4))
	t.set_color("font_placeholder_color", "LineEdit", Color(s.field_text, 0.5))
	# The spin box arrows sit on the field, so tint them like its text.
	t.set_color("up_icon_modulate", "SpinBox", s.field_text)
	t.set_color("up_hover_icon_modulate", "SpinBox", s.accent)
	t.set_color("up_pressed_icon_modulate", "SpinBox", s.accent)
	t.set_color("down_icon_modulate", "SpinBox", s.field_text)
	t.set_color("down_hover_icon_modulate", "SpinBox", s.accent)
	t.set_color("down_pressed_icon_modulate", "SpinBox", s.accent)

	# --- Lists and menus ---
	var list := _box(s, s.field_bg if s.section_text == null else s.panel_bg.darkened(0.25),
			s.field_border, s.border_width, 6)
	t.set_stylebox("panel", "ItemList", list)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	var sel := _box(s, Color(s.accent, 0.25), s.accent, s.border_width, 4)
	t.set_stylebox("selected", "ItemList", sel)
	t.set_stylebox("selected_focus", "ItemList", sel)
	t.set_stylebox("hovered", "ItemList", _box(s, Color(s.accent, 0.1), Color(0, 0, 0, 0), 0, 4))
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_color", "ItemList", s.text)
	t.set_color("font_selected_color", "ItemList", s.heading)
	t.set_color("font_hovered_color", "ItemList", s.text.lightened(0.2))
	t.set_color("guide_color", "ItemList", Color(s.text, 0.08))

	var menu := _box(s, s.panel_bg.darkened(0.2), s.panel_border, s.border_width, 6)
	menu.bg_color.a = 1.0
	t.set_stylebox("panel", "PopupMenu", menu)
	t.set_stylebox("hover", "PopupMenu", _box(s, Color(s.accent, 0.3), Color(0, 0, 0, 0), 0, 6))
	t.set_color("font_color", "PopupMenu", s.text)
	t.set_color("font_hover_color", "PopupMenu", s.heading)
	t.set_color("font_disabled_color", "PopupMenu", s.text_disabled)
	t.set_stylebox("panel", "TooltipPanel", menu)
	t.set_color("font_color", "TooltipLabel", s.text)

	# --- Sliders, separators, scroll bars ---
	var track := StyleBoxFlat.new()
	track.bg_color = s.field_bg
	track.border_color = s.field_border
	track.set_border_width_all(1)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var fill := track.duplicate()
	fill.bg_color = s.accent.darkened(0.15)
	fill.border_color = s.accent
	t.set_stylebox("grabber_area", "HSlider", fill)
	var fill_hi := fill.duplicate()
	fill_hi.bg_color = s.accent
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_hi)
	t.set_icon("grabber", "HSlider", _knob(s.accent, s.field_bg))
	t.set_icon("grabber_highlight", "HSlider", _knob(s.accent.lightened(0.3), s.field_bg))

	var line := StyleBoxLine.new()
	line.color = Color(s.panel_border, 0.7)
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	var vline := line.duplicate()
	vline.vertical = true
	t.set_stylebox("separator", "VSeparator", vline)

	var scroll := StyleBoxFlat.new()
	scroll.bg_color = Color(0, 0, 0, 0.15)
	scroll.content_margin_left = 4
	scroll.content_margin_right = 4
	t.set_stylebox("scroll", "VScrollBar", scroll)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = s.panel_border if st == "grabber" else s.accent
		g.set_corner_radius_all(3)
		t.set_stylebox(st, "VScrollBar", g)
	return t


## A sub-theme for SectionPanel nodes when their background is light enough
## that the app's text colour would be hard to read on it. Null if not needed.
static func build_section(s: UiThemeSpec) -> Theme:
	if s.section_text == null:
		return null
	var c: Color = s.section_text
	var t := Theme.new()
	t.set_color("font_color", "Label", c)
	t.set_color("font_color", "HintLabel", c.lerp(s.section_bg, 0.35))
	for type in ["CheckBox", "CheckButton"]:
		t.set_color("font_color", type, c)
		t.set_color("font_hover_color", type, c.darkened(0.3))
		t.set_color("font_pressed_color", type, c)
		t.set_color("font_hover_pressed_color", type, c.darkened(0.3))
		t.set_color("font_focus_color", type, c)
		# The default check icons are white; darken them to show on parchment.
		t.set_color("checkbox_checked_color", type, c)
		t.set_color("checkbox_unchecked_color", type, c)
	var line := StyleBoxLine.new()
	line.color = Color(c, 0.35)
	t.set_stylebox("separator", "HSeparator", line)
	return t


static func _box(s: UiThemeSpec, bg: Color, border: Color, border_w: int, margin: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	_corners(s, b)
	b.content_margin_left = margin
	b.content_margin_right = margin
	b.content_margin_top = margin * 0.6
	b.content_margin_bottom = margin * 0.6
	b.anti_aliasing = s.corner_detail > 1
	return b


static func _corners(s: UiThemeSpec, b: StyleBoxFlat) -> void:
	var r := s.corner_radius
	b.corner_radius_top_left = r if s.corners[0] else 0
	b.corner_radius_top_right = r if s.corners[1] else 0
	b.corner_radius_bottom_right = r if s.corners[2] else 0
	b.corner_radius_bottom_left = r if s.corners[3] else 0
	b.corner_detail = s.corner_detail


static func _button_styles(t: Theme, type: String, s: UiThemeSpec, bg: Color, hover: Color,
		pressed: Color, border: Color, text: Color) -> void:
	var n := _box(s, bg, border, s.border_width, 8)
	n.content_margin_top = 4
	n.content_margin_bottom = 4
	n.shadow_size = mini(s.shadow_size, 3)
	n.shadow_color = s.shadow_color
	var h := n.duplicate()
	h.bg_color = hover
	h.border_color = border.lightened(0.2)
	var p := n.duplicate()
	p.bg_color = pressed
	p.shadow_size = 0
	var d := n.duplicate()
	d.bg_color = Color(bg, bg.a * 0.5)
	d.border_color = Color(border, 0.4)
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = s.accent
	f.set_border_width_all(1)
	_corners(s, f)
	t.set_stylebox("normal", type, n)
	t.set_stylebox("hover", type, h)
	t.set_stylebox("pressed", type, p)
	t.set_stylebox("hover_pressed", type, h)
	t.set_stylebox("disabled", type, d)
	t.set_stylebox("focus", type, f)
	t.set_color("font_color", type, text)
	t.set_color("font_hover_color", type, text.lightened(0.15))
	t.set_color("font_pressed_color", type, text)
	t.set_color("font_hover_pressed_color", type, text.lightened(0.15))
	t.set_color("font_focus_color", type, text)
	t.set_color("font_disabled_color", type, s.text_disabled)
	t.set_color("icon_normal_color", type, text)


## A round slider knob with a dark centre.
static func _knob(c: Color, inner: Color) -> Texture2D:
	var size := 18
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var mid := (size - 1) / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x - mid, y - mid).length()
			var a := clampf(mid + 0.5 - d, 0.0, 1.0)
			var col := c if d > 3.2 else inner.lerp(c, clampf(d - 2.2, 0.0, 1.0))
			img.set_pixel(x, y, Color(col, a))
	return ImageTexture.create_from_image(img)


## A square check box: a border in colour c on a dark fill, filled in when on.
static func _check_icon(c: Color, fill: Color, on: bool) -> Texture2D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(1, 1, 14, 14), c)
	img.fill_rect(Rect2i(3, 3, 10, 10), fill)
	if on:
		img.fill_rect(Rect2i(5, 5, 6, 6), c)
	return ImageTexture.create_from_image(img)
