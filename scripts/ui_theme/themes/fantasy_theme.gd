extends UiThemeSpec
## Forge and parchment: dark wood and iron panels with bronze trim,
## parchment behind the sliders, an orange call-to-action and a firelit
## flagstone floor.


func _init() -> void:
	id = "fantasy"
	display_name = "Fantasy"

	body_font = font("res://assets/fonts/ebgaramond/EBGaramond.ttf", 500)
	heading_font = font("res://assets/fonts/cinzel/Cinzel.ttf", 700)
	body_size = 17
	title_size = 22
	section_size = 17
	hint_size = 14

	text = Color("eadfca")
	text_dim = Color("a8987c")
	text_disabled = Color("6b5f4c")
	heading = Color("e8c784")
	accent = Color("e0a446")
	accent_text = Color("241406")

	panel_bg = Color(0.11, 0.08, 0.055, 0.95)
	panel_border = Color("8a6a3a")
	top_bar_bg = Color(0.09, 0.065, 0.045, 0.97)
	top_bar_border = Color("a07a40")

	field_bg = Color("e6d4ae")
	field_border = Color("6e5330")
	field_text = Color("2a1a0c")

	button_bg = Color("3a2c20")
	button_hover = Color("4d3a28")
	button_pressed = Color("2a1f16")
	button_border = Color("9c7a45")

	cta_bg = Color("b8561a")
	cta_hover = Color("d16a24")
	cta_border = Color("f0b35a")
	cta_text = Color("fff3df")

	section_header_bg = Color("2e2218")
	section_header_border = Color("a07a40")
	section_bg = Color("dcc79c")
	section_border = Color("8a6a3a")
	section_text = Color("3a2512")

	corner_radius = 4
	corner_detail = 4
	border_width = 2
	panel_border_width = 3
	shadow_size = 6
	shadow_color = Color(0, 0, 0, 0.55)
	hud_brackets = false

	sky_top = Color("0b0604")
	sky_horizon = Color("4a2410")
	ground_bottom = Color("080504")
	ground_horizon = Color("2a160b")
	ambient_energy = 0.5
	glow_intensity = 0.4
	key_light = Color("fff0dc")
	key_energy = 1.3
	fill_light = Color("ff9a4a")
	fill_energy = 0.9
	rim_light = Color("ffb060")
	rim_energy = 1.2
	floor_pattern = 1
	floor_color = Color("3a3430")
	floor_line = Color("120d0a")
	floor_line_glow = 0.0
	floor_edge = Color("1c120b")
