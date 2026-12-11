class_name ThemeManager
extends Node
## Applies the chosen UI theme to the whole window and the 3D backdrop, and
## remembers the choice between sessions in user://settings.cfg.

signal theme_changed(spec: UiThemeSpec)

## Nodes in this group (SectionPanel boxes) get the theme's section sub-theme.
const SECTION_GROUP := "ui_theme_section"
const FLOOR_SHADER := preload("res://shaders/backdrop_floor.gdshader")

var settings_path := "user://settings.cfg"
var current: UiThemeSpec

var _scene: Node
var _floor_mat: ShaderMaterial


## scene: the main scene, for its UI layers, WorldEnvironment, lights and
## Floor. Call it after the UI is built.
func setup(scene: Node) -> void:
	_scene = scene
	set_theme(load_saved(), false)


func load_saved() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return UiThemes.DEFAULT
	var id: String = cfg.get_value("ui", "theme", UiThemes.DEFAULT)
	return id if UiThemes.ALL.has(id) else UiThemes.DEFAULT


func set_theme(id: String, save := true) -> void:
	current = UiThemes.make(id)
	var theme := UiThemeBuilder.build(current)
	get_tree().root.theme = theme
	# Themes do not pass through CanvasLayers, so give one to each UI root.
	if _scene:
		for layer in _scene.find_children("*", "CanvasLayer", true, false):
			for c in layer.get_children():
				if c is Control:
					c.theme = theme
	var section := UiThemeBuilder.build_section(current)
	for n in get_tree().get_nodes_in_group(SECTION_GROUP):
		(n as Control).theme = section
	_apply_backdrop(current)
	if save:
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("ui", "theme", current.id)
		cfg.save(settings_path)
	theme_changed.emit(current)


## For panels built after the theme was applied.
func style_section(panel: Control) -> void:
	panel.add_to_group(SECTION_GROUP)
	if current:
		panel.theme = UiThemeBuilder.build_section(current)


func _apply_backdrop(s: UiThemeSpec) -> void:
	if _scene == null:
		return
	var we := _scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		var env := we.environment
		env.ambient_light_energy = s.ambient_energy
		env.glow_intensity = s.glow_intensity
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var sky: ProceduralSkyMaterial = env.sky.sky_material
			sky.sky_top_color = s.sky_top
			sky.sky_horizon_color = s.sky_horizon
			sky.ground_bottom_color = s.ground_bottom
			sky.ground_horizon_color = s.ground_horizon
	for l in [["KeyLight", s.key_light, s.key_energy], ["FillLight", s.fill_light, s.fill_energy],
			["RimLight", s.rim_light, s.rim_energy]]:
		var light := _scene.get_node_or_null(l[0]) as Light3D
		if light:
			light.light_color = l[1]
			light.light_energy = l[2]
	var floor_node := _scene.get_node_or_null("Floor") as MeshInstance3D
	if floor_node:
		if _floor_mat == null:
			_floor_mat = ShaderMaterial.new()
			_floor_mat.shader = FLOOR_SHADER
			# Widen the floor so it fades into the backdrop instead of ending.
			floor_node.scale = Vector3(5.0, 1.0, 5.0)
			floor_node.set_surface_override_material(0, _floor_mat)
		_floor_mat.set_shader_parameter("pattern", s.floor_pattern)
		_floor_mat.set_shader_parameter("base_color", s.floor_color)
		_floor_mat.set_shader_parameter("line_color", s.floor_line)
		_floor_mat.set_shader_parameter("edge_color", s.floor_edge)
		_floor_mat.set_shader_parameter("line_glow", s.floor_line_glow)
