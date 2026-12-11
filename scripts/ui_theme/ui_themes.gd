class_name UiThemes
## The list of UI themes. To add one, write a script in themes/ that extends
## UiThemeSpec and add it here; it then shows up in the top-bar switch.

const DEFAULT := "scifi"
const ALL := {
	"scifi": preload("res://scripts/ui_theme/themes/scifi_theme.gd"),
	"fantasy": preload("res://scripts/ui_theme/themes/fantasy_theme.gd"),
}


static func ids() -> Array:
	return ALL.keys()


static func make(id: String) -> UiThemeSpec:
	return ALL.get(id, ALL[DEFAULT]).new()
