extends UiThemeSpec
## Dark sci-fi: teal/cyan neon on near-black blue panels, chamfered corners,
## HUD brackets and a glowing grid floor.


func _init() -> void:
	id = "scifi"
	display_name = "Sci-fi"

	body_font = font("res://assets/fonts/rajdhani/Rajdhani-Medium.ttf")
	heading_font = font("res://assets/fonts/orbitron/Orbitron.ttf", 700)
	body_size = 17
	title_size = 20
	section_size = 16
	hint_size = 15

	text = Color("d6e6ee")
	text_dim = Color("7f9aa8")
	text_disabled = Color("4b5f69")
	heading = Color("e8f6fb")
	accent = Color("2fd3e8")
	accent_text = Color("031216")

	panel_bg = Color(0.035, 0.07, 0.09, 0.9)
	panel_border = Color("1f5563")
	top_bar_bg = Color(0.03, 0.06, 0.08, 0.95)
	top_bar_border = Color("1f5563")

	field_bg = Color("06141a")
	field_border = Color("21505c")
	field_text = Color("e3f3f8")

	button_bg = Color("0d2a33")
	button_hover = Color("12404c")
	button_pressed = Color("08343e")
	button_border = Color("2a7383")

	cta_bg = Color("0f4f5c")
	cta_hover = Color("15687a")
	cta_border = Color("2fd3e8")
	cta_text = Color("e8fbff")

	section_header_bg = Color(0, 0, 0, 0)
	section_header_border = Color("2fd3e8")
	section_bg = Color(0.08, 0.16, 0.2, 0.45)
	section_border = Color("173e48")

	corner_radius = 10
	corner_detail = 1
	corners = [true, false, true, false]
	border_width = 1
	panel_border_width = 1
	hud_brackets = true

	sky_top = Color("02070a")
	sky_horizon = Color("0b2028")
	ground_bottom = Color("010304")
	ground_horizon = Color("0b2028")
	ambient_energy = 0.55
	glow_intensity = 0.5
	key_light = Color("f2f8ff")
	key_energy = 1.3
	fill_light = Color("9fe6f2")
	fill_energy = 0.55
	rim_light = Color("3fd8ee")
	rim_energy = 1.4
	floor_pattern = 0
	floor_color = Color("061217")
	floor_line = Color("2fd3e8")
	floor_line_glow = 1.6
	floor_edge = Color("0b2028")
