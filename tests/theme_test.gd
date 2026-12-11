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
		if n.toggle_mode and n.button_group != null:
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
	await _check_ui_scale(main)
	print("\n%d failure(s)" % _failures)
	quit(1 if _failures > 0 else 0)


func _check_ui_scale(main: Node3D) -> void:
	var scaler: UiScale = main.get_node("UiScale")
	_check(not scaler.manage_window, "UI scale leaves the window alone in tests")
	_check(main.has_node("UI/TopBar") and main.get_node("UI/TopBar").find_child("UiSize", true, false) != null,
			"top bar has the UI size picker")
	root.size = Vector2i(1600, 900)
	scaler.auto_scale = 1.0
	scaler.set_user_scale(1.0, false)
	_check(is_equal_approx(root.content_scale_factor, 1.0), "1600x900 at 100% draws the UI at 1x")
	scaler.auto_scale = 2.0
	root.size = Vector2i(3840, 2160)
	scaler.apply()
	_check(is_equal_approx(root.content_scale_factor, 2.0), "a 4K screen doubles the UI")
	root.size = Vector2i(2400, 1300)
	scaler.set_user_scale(1.25, false)
	_check(is_equal_approx(root.content_scale_factor, 2.03), "in a smaller window a bigger UI size is capped so the layout fits (got %.2f)" % root.content_scale_factor)
	scaler.step(-1)
	_check(is_equal_approx(scaler.user_scale, 1.1), "Ctrl - steps the UI size down")
	scaler.auto_scale = 1.0
	scaler.set_user_scale(1.0, false)
	root.size = Vector2i(900, 520)
	scaler.apply()
	_check(root.content_scale_factor < 1.0 and root.content_scale_factor >= UiScale.MIN_FACTOR,
			"a small window shrinks the UI a little, not below %.0f%%" % (UiScale.MIN_FACTOR * 100))
	root.size = Vector2i(1600, 900)
	scaler.apply()
