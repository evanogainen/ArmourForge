extends SceneTree
## Headless theme test: godot --headless -s res://tests/theme_test.gd
## Builds every theme, switches between them in the main scene and checks the
## choice is saved and loaded again. Exits non-zero on failure.

var _failures := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("ok   ", msg)


func _initialize() -> void:
	for id in UiThemes.ids():
		var spec := UiThemes.make(id)
		_check(spec.id == id, "%s: spec id matches its registry key" % id)
		_check(spec.display_name != "", "%s: has a display name" % id)
		_check(spec.body_font != null and spec.heading_font != null, "%s: fonts load" % id)
		var t := UiThemeBuilder.build(spec)
		_check(t.has_stylebox("panel", "SectionPanel"), "%s: builds SectionPanel" % id)
		_check(t.has_stylebox("normal", "AccentButton"), "%s: builds AccentButton" % id)
	_check(UiThemes.make("no-such-theme").id == UiThemes.DEFAULT, "unknown id falls back to default")

	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tm: ThemeManager = main.get_node("ThemeManager")
	tm.settings_path = "user://theme_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tm.settings_path))
	_check(tm.load_saved() == UiThemes.DEFAULT, "no settings file gives the default theme")
	_check(main.has_node("UI/TopBar"), "top bar is added")
	var bar_buttons := 0
	for n in main.get_node("UI/TopBar").find_children("*", "Button", true, false):
		if n.toggle_mode:
			bar_buttons += 1
	_check(bar_buttons == UiThemes.ids().size(), "top bar has one button per theme")

	for id in UiThemes.ids():
		tm.set_theme(id)
		await process_frame
		_check(tm.current.id == id, "%s: becomes current" % id)
		_check(root.theme != null and root.theme.has_stylebox("panel", "TopBar"), "%s: applied to window" % id)
		_check(tm.load_saved() == id, "%s: is saved" % id)
		var floor_mat = main.get_node("Floor").get_surface_override_material(0)
		_check(floor_mat is ShaderMaterial and floor_mat.get_shader_parameter("pattern") == tm.current.floor_pattern,
				"%s: floor backdrop follows the theme" % id)
		var sections := main.get_tree().get_nodes_in_group(ThemeManager.SECTION_GROUP)
		_check(sections.size() > 0, "%s: section panels are themed" % id)
		_check((sections[0].theme != null) == (tm.current.section_text != null),
				"%s: section sub-theme only when needed" % id)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(tm.settings_path))
	print("\n%d failure(s)" % _failures)
	quit(1 if _failures > 0 else 0)
