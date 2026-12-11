class_name UiThemeSpec
extends RefCounted
## Everything one UI theme can change: fonts, colours, panel shapes and the
## 3D backdrop behind the character. A theme is a script in themes/ that
## extends this and sets the values it wants in _init(); UiThemeBuilder turns
## it into a Godot Theme. To add a theme, copy one of the files in themes/ and
## add it to UiThemes.ALL.

var id := ""
var display_name := ""

# --- Fonts (null = Godot's default font) ---
var body_font: Font
var heading_font: Font
var body_size := 16
var title_size := 24      ## App name in the top bar and panel titles.
var section_size := 17    ## Section headers ("Body", "Hair", "Fit", ...).
var hint_size := 13       ## Small help text.

# --- Colours ---
var text := Color(0.9, 0.92, 0.94)
var text_dim := Color(0.6, 0.65, 0.7)
var text_disabled := Color(0.45, 0.47, 0.5)
var heading := Color(1, 1, 1)        ## Panel titles and section headers.
var accent := Color(0.3, 0.8, 0.9)   ## Focus, selection, slider fill, active toggle.
var accent_text := Color(0.05, 0.05, 0.05)  ## Text on an accent-filled control.

var panel_bg := Color(0.1, 0.1, 0.12, 0.92)
var panel_border := Color(0.3, 0.3, 0.35)
var top_bar_bg := Color(0.08, 0.08, 0.1, 0.96)
var top_bar_border := Color(0.3, 0.3, 0.35)

var field_bg := Color(0.05, 0.05, 0.06)      ## Text fields and spin boxes.
var field_border := Color(0.25, 0.25, 0.3)
var field_text := Color(0.9, 0.92, 0.94)

var button_bg := Color(0.16, 0.17, 0.2)
var button_hover := Color(0.22, 0.24, 0.28)
var button_pressed := Color(0.1, 0.1, 0.12)
var button_border := Color(0.35, 0.36, 0.4)

## Highlighted call-to-action buttons (theme_type_variation "AccentButton").
var cta_bg := Color(0.3, 0.8, 0.9)
var cta_hover := Color(0.4, 0.9, 1.0)
var cta_border := Color(0.5, 0.95, 1.0)
var cta_text := Color(0.02, 0.05, 0.06)

## Section header bar ("SectionHeader"). Transparent = plain text.
var section_header_bg := Color(0, 0, 0, 0)
var section_header_border := Color(0.3, 0.8, 0.9)

## Panel behind each group of controls ("SectionPanel").
var section_bg := Color(1, 1, 1, 0.03)
var section_border := Color(1, 1, 1, 0.08)
## Text colour inside section panels. Set it when section_bg is light (for
## example parchment) so labels stay readable; leave it null otherwise.
var section_text: Variant = null

# --- Shapes ---
var corner_radius := 4
## 1 cuts corners straight (chamfers) instead of rounding them.
var corner_detail := 8
## Corners that get the radius: [top_left, top_right, bottom_right, bottom_left].
var corners := [true, true, true, true]
var border_width := 1
var panel_border_width := 1
var shadow_size := 0
var shadow_color := Color(0, 0, 0, 0.5)

# --- Overlays ---
## Draws HUD corner brackets around the character view.
var hud_brackets := false

# --- 3D backdrop ---
var sky_top := Color(0.32, 0.34, 0.38)
var sky_horizon := Color(0.55, 0.56, 0.58)
var ground_bottom := Color(0.12, 0.12, 0.13)
var ground_horizon := Color(0.4, 0.4, 0.42)
var ambient_energy := 0.6
var glow_intensity := 0.3
var key_light := Color(1, 1, 1)
var key_energy := 1.4
var fill_light := Color(1, 1, 1)
var fill_energy := 0.6
var rim_light := Color(1, 1, 1)
var rim_energy := 0.9
## Floor: 0 = neon grid with rings, 1 = flagstones with a carved ring.
var floor_pattern := 0
var floor_color := Color(0.22, 0.22, 0.24)
var floor_line := Color(0.5, 0.5, 0.5)
var floor_line_glow := 0.0   ## Emission strength of the floor lines.
var floor_edge := Color(0.12, 0.12, 0.13)  ## Colour the floor fades to.


## Loads a font file, optionally at another weight for variable fonts.
static func font(path: String, weight := 0) -> Font:
	var f: Font = load(path)
	if f == null or weight <= 0:
		return f
	var v := FontVariation.new()
	v.base_font = f
	var ts := TextServerManager.get_primary_interface()
	v.variation_opentype = {ts.name_to_tag("wght"): weight}
	return v
