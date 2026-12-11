class_name Character
extends Node3D
## Shows the character and keeps it in sync with the measurements and
## appearance resources.
##
## If res://assets/characters/<sex>.glb exists (exported from MPFB, see
## docs/asset-pipeline.md) it is used. Otherwise a simple placeholder mannequin
## stands in, so the app runs before the real assets are in place.
##
## Underwear is part of the character in both cases and there is no option to
## remove it.

const SKIN_SHADER := preload("res://shaders/skin.gdshader")
const HAIR_SHADER := preload("res://shaders/hair.gdshader")
const CHARACTER_PATHS := {
	BodyMeasurements.Sex.FEMALE: "res://assets/characters/female.glb",
	BodyMeasurements.Sex.MALE: "res://assets/characters/male.glb",
}
const MAKEUP_MASK_PATH := "res://assets/makeup/%s_mask.png"

var measurements: BodyMeasurements
var appearance: Appearance

var _body_root: Node3D
var _skin_material: ShaderMaterial
var _underwear_material: StandardMaterial3D
var _hair_material: StandardMaterial3D
var _hair_root: Node3D
var _loaded_sex := -1
var _loaded_hair := ""
var _placeholder: PlaceholderBody
var _hair_shader_materials: Array[ShaderMaterial] = []


func setup(m: BodyMeasurements, a: Appearance) -> void:
	measurements = m
	appearance = a
	_skin_material = ShaderMaterial.new()
	_skin_material.shader = SKIN_SHADER
	for id in Appearance.MAKEUP_LAYERS:
		var path := MAKEUP_MASK_PATH % id
		if ResourceLoader.exists(path):
			_skin_material.set_shader_parameter("%s_mask" % id, load(path))
	_underwear_material = StandardMaterial3D.new()
	_underwear_material.roughness = 0.8
	_hair_material = StandardMaterial3D.new()
	_hair_material.roughness = 0.45
	_hair_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	measurements.measurements_changed.connect(_refresh)
	appearance.appearance_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if measurements.sex != _loaded_sex:
		_load_body()
	_apply_shape()
	_apply_appearance()


func _load_body() -> void:
	if _body_root:
		_body_root.queue_free()
	_placeholder = null
	_loaded_hair = ""
	_loaded_sex = measurements.sex
	var path: String = CHARACTER_PATHS[measurements.sex]
	if ResourceLoader.exists(path):
		_body_root = (load(path) as PackedScene).instantiate()
		_assign_materials(_body_root)
	else:
		_placeholder = PlaceholderBody.new()
		_placeholder.build(measurements.sex == BodyMeasurements.Sex.FEMALE,
				_skin_material, _underwear_material)
		_body_root = _placeholder
	add_child(_body_root)
	_hair_root = Node3D.new()
	_body_root.add_child(_hair_root)


## Meshes from MPFB are matched by name: anything containing "underwear"
## gets the underwear material, the body mesh gets the skin shader.
func _assign_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var lname := mi.name.to_lower()
		if "underwear" in lname or "bra" in lname or "brief" in lname:
			mi.material_override = _underwear_material
		elif "body" in lname or "human" in lname:
			var original := mi.get_active_material(0) as StandardMaterial3D
			if original and original.albedo_texture:
				_skin_material.set_shader_parameter("albedo_tex", original.albedo_texture)
			if original and original.normal_texture:
				_skin_material.set_shader_parameter("normal_tex", original.normal_texture)
				_skin_material.set_shader_parameter("use_normal_tex", true)
			mi.material_override = _skin_material
	for child in node.get_children():
		_assign_materials(child)


func _apply_shape() -> void:
	var s := BodySolver.height_scale(measurements)
	_body_root.scale = Vector3.ONE * s
	if _placeholder:
		_placeholder.apply_measurements(measurements)
		return
	var weights := BodySolver.solve(measurements)
	for mi in _meshes_with_blend_shapes(_body_root):
		for key in weights:
			var idx := mi.find_blend_shape_by_name(key)
			if idx >= 0:
				mi.set_blend_shape_value(idx, weights[key])


func _meshes_with_blend_shapes(node: Node, out: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh \
			and (node as MeshInstance3D).mesh.get_blend_shape_count() > 0:
		out.append(node)
	for child in node.get_children():
		_meshes_with_blend_shapes(child, out)
	return out


func _apply_appearance() -> void:
	_skin_material.set_shader_parameter("skin_tone", Appearance.SKIN_TONES[appearance.skin_tone])
	for id in appearance.makeup:
		var layer: Dictionary = appearance.makeup[id]
		_skin_material.set_shader_parameter("%s_color" % id, layer.color)
		_skin_material.set_shader_parameter("%s_amount" % id, layer.amount)
	_underwear_material.albedo_color = Appearance.UNDERWEAR_COLORS[appearance.underwear_color]
	_apply_hair_color()
	if _placeholder:
		_placeholder.apply_makeup(appearance)
	if appearance.hair_style != _loaded_hair:
		_load_hair()


func _load_hair() -> void:
	_loaded_hair = appearance.hair_style
	for child in _hair_root.get_children():
		child.queue_free()
	_hair_shader_materials.clear()
	var style: Dictionary = Appearance.HAIR_STYLES[appearance.hair_style]
	var path := Appearance.hair_path(appearance.hair_style, measurements.sex)
	if _placeholder:
		_placeholder.build_hair(style.placeholder, _hair_root, _hair_material)
	elif path != "" and ResourceLoader.exists(path):
		var hair := (load(path) as PackedScene).instantiate()
		_use_hair_shader(hair)
		_hair_root.add_child(hair)
	_apply_hair_color()


## Keeps each hair mesh's own strand texture (its alpha cuts out the strands)
## and only tints it, through the hair shader.
func _use_hair_shader(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var original := mi.get_active_material(i) as BaseMaterial3D
			var mat := ShaderMaterial.new()
			mat.shader = HAIR_SHADER
			if original and original.albedo_texture:
				var tex := original.albedo_texture
				mat.set_shader_parameter("strand_tex", tex)
				mat.set_shader_parameter("strand_mean", _mean_brightness(tex))
			mi.set_surface_override_material(i, mat)
			_hair_shader_materials.append(mat)
	for child in node.get_children():
		_use_hair_shader(child)


func _mean_brightness(tex: Texture2D) -> float:
	var img := tex.get_image()
	if img == null:
		return 0.35
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	img.resize(32, 32)
	var total := 0.0
	var weight := 0.0
	for y in 32:
		for x in 32:
			var c := img.get_pixel(x, y)
			total += c.get_luminance() * c.a
			weight += c.a
	return total / weight if weight > 0.0 else 0.35


func _apply_hair_color() -> void:
	var color: Color = Appearance.HAIR_COLORS[appearance.hair_color]
	_hair_material.albedo_color = color
	for mat in _hair_shader_materials:
		mat.set_shader_parameter("hair_color", color)


func _set_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_set_material_recursive(child, mat)
