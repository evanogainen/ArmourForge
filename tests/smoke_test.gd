extends SceneTree
## Headless smoke test: godot --headless -s res://tests/smoke_test.gd
## Loads the main scene, changes measurements and appearance, and checks the
## character responds. Exits non-zero on failure.

var _failures := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("ok   ", msg)


func _initialize() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ch: Character = main.get_node("Character")
	var m := ch.measurements
	var a := ch.appearance

	_check(m.sex == BodyMeasurements.Sex.FEMALE, "starts female")
	_check(absf(ch._body_root.scale.x - 1.0) < 0.002, "default height has scale 1")

	m.set_cm("height", 181.0)
	_check(ch._body_root.scale.x > 1.1, "taller height scales body up")
	m.set_cm("height", 500.0)
	_check(is_equal_approx(m.get_cm("height"), 210.0), "height is clamped to range")

	m.reset_to_defaults()
	await process_frame
	if ch._placeholder:
		await _check_placeholder(ch, m, a)
	else:
		await _check_mpfb_body(ch, m, a)

	print("\n%d failure(s)" % _failures)
	quit(1 if _failures > 0 else 0)


## The procedural stand-in body, used when assets/characters/*.glb are missing.
func _check_placeholder(ch: Character, m: BodyMeasurements, a: Appearance) -> void:
	var waist_before: float = ch._placeholder._parts["waist"].scale.x
	m.set_cm("waist", 95.0)
	_check(ch._placeholder._parts["waist"].scale.x > waist_before, "larger waist widens body")

	var w := BodySolver.solve(m)
	_check(w["measure-waist-circ-incr"] > 0.0 and w["measure-waist-circ-decr"] == 0.0,
			"solver drives waist-increase shape key")

	_check(ch._placeholder._parts.has("briefs") and ch._placeholder._parts.has("bra"),
			"female body has underwear")
	m.set_sex(BodyMeasurements.Sex.MALE)
	await process_frame
	_check(ch._placeholder != null and ch._placeholder._parts.has("briefs"),
			"male body has underwear")

	for style in Appearance.HAIR_STYLES:
		a.set_value("hair_style", style)
	await process_frame
	_check(ch._hair_root.get_child_count() > 0, "hair style builds hair")

	a.set_makeup("lips", Color.RED, 1.0)
	var lips_mat: StandardMaterial3D = ch._placeholder._face["lips"].material_override
	_check(lips_mat.albedo_color.is_equal_approx(Color.RED), "lipstick colours the lips")


## The MPFB bodies exported by tools/blender/export_bodies.py.
func _check_mpfb_body(ch: Character, m: BodyMeasurements, a: Appearance) -> void:
	var body := _find_mesh(ch._body_root, "body")
	_check(body != null, "female MPFB body mesh loaded")
	if body == null:
		return
	var idx := body.find_blend_shape_by_name("measure-waist-circ-incr")
	_check(idx >= 0, "body has measurement shape keys")
	var missing := []
	for key in BodySolver.solve(m):
		if body.find_blend_shape_by_name(key) < 0:
			missing.append(key)
	_check(missing.is_empty(), "body has every shape key the solver drives %s" % [missing])
	m.set_cm("calf", 40.0)
	var cidx := body.find_blend_shape_by_name("measure-calf-circ-incr")
	_check(cidx >= 0 and body.get_blend_shape_value(cidx) > 0.0, "larger calf drives calf shape key")
	m.reset_to_defaults()
	m.set_cm("waist", 95.0)
	_check(idx >= 0 and body.get_blend_shape_value(idx) > 0.0, "larger waist drives waist shape key")
	var briefs := _find_mesh(ch._body_root, "brief")
	_check(briefs != null and _find_mesh(ch._body_root, "bra") != null, "female body has underwear")
	if briefs:
		var bidx := briefs.find_blend_shape_by_name("measure-waist-circ-incr")
		_check(bidx >= 0 and is_equal_approx(briefs.get_blend_shape_value(bidx),
				body.get_blend_shape_value(idx)), "underwear follows the waist shape key")
		_check(briefs.material_override == ch._underwear_material, "underwear gets underwear material")
	_check(body.material_override == ch._skin_material, "body gets skin shader")

	m.set_sex(BodyMeasurements.Sex.MALE)
	await process_frame
	_check(_find_mesh(ch._body_root, "body") != null, "male MPFB body mesh loaded")
	_check(_find_mesh(ch._body_root, "brief") != null, "male body has underwear")
	_check(_find_mesh(ch._body_root, "bra") == null, "male body has no bra")

	# Hair: each style has a fit per body, assets/hair/<style>_<sex>.gltf.
	var exported_hair := 0
	for sex in [BodyMeasurements.Sex.FEMALE, BodyMeasurements.Sex.MALE]:
		for style in Appearance.HAIR_STYLES:
			var path := Appearance.hair_path(style, sex)
			if path != "" and ResourceLoader.exists(path):
				exported_hair += 1
	_check(exported_hair == 2 * (Appearance.HAIR_STYLES.size() - 1), "every hair style exported for both bodies")
	a.set_value("hair_style", "Long")
	await process_frame
	var hair := _find_any_mesh(ch._hair_root)
	_check(hair != null, "hair style builds hair")
	if hair:
		var mat := hair.get_surface_override_material(0) as ShaderMaterial
		_check(mat != null and mat.get_shader_parameter("strand_tex") is Texture2D,
				"hair keeps its strand texture")
		a.set_value("hair_color", Appearance.HAIR_COLORS.keys()[1])
		_check(Color(mat.get_shader_parameter("hair_color")).is_equal_approx(
				Appearance.HAIR_COLORS[Appearance.HAIR_COLORS.keys()[1]]), "hair colour tints the hair")
	m.set_sex(BodyMeasurements.Sex.FEMALE)
	await process_frame
	_check(_find_any_mesh(ch._hair_root) != null, "hair reloads for the other body")

	await _check_calibration(ch, m)

	a.set_makeup("lips", Color.RED, 1.0)
	_check(Color(ch._skin_material.get_shader_parameter("lips_color")).is_equal_approx(Color.RED),
			"lipstick colours the lips")
	_check_makeup(ch)


## The makeup masks (assets/makeup, from tools/blender/make_makeup_masks.py)
## are loaded into the skin shader, and the shader is on the body.
func _check_makeup(ch: Character) -> void:
	var body := _find_mesh(ch._body_root, "body")
	_check(body != null and body.material_override == ch._skin_material
			and ch._skin_material.shader == Character.SKIN_SHADER, "body uses the skin and makeup shader")
	_check(ch._skin_material.get_shader_parameter("albedo_tex") is Texture2D, "skin keeps its MakeHuman texture")
	for id in Appearance.MAKEUP_LAYERS:
		var mask = ch._skin_material.get_shader_parameter("%s_mask" % id)
		var painted := 0.0
		if mask is Texture2D:
			var img: Image = mask.get_image()
			if img.is_compressed():
				img.decompress()
			img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
			for y in 1024:
				for x in 1024:
					painted = maxf(painted, img.get_pixel(x, y).r)
		_check(painted > 0.5, "%s mask is loaded and painted" % id)


## The solver uses calibration.json, measured on the meshes by
## tools/blender/calibrate.py, so requested values come out exact.
func _check_calibration(ch: Character, m: BodyMeasurements) -> void:
	_check(not BodySolver.calibration(m.sex).is_empty(), "calibration.json loaded")
	m.reset_to_defaults()
	m.set_cm("waist", 80.0)
	_check(absf(BodySolver.predicted_cm(m, "waist") - 80.0) < 0.5, "waist 80 cm comes out within 0.5 cm")
	for id in ["wrist", "forearm", "calf", "ankle"]:
		var target: float = m.get_cm(id) * 1.1
		m.set_cm(id, target)
		_check(absf(BodySolver.predicted_cm(m, id) - target) < 0.5, "%s +10%% comes out within 0.5 cm" % id)
	for sex in [BodyMeasurements.Sex.FEMALE, BodyMeasurements.Sex.MALE]:
		m.set_sex(sex)
		m.set_cm("inseam", m.get_cm("inseam") + 6.0)
		m.set_cm("height", 172.0)
		print("     predicted height %.3f, scale %.4f" % [BodySolver.predicted_cm(m, "height"), BodySolver.height_scale(m)])
		_check(absf(BodySolver.predicted_cm(m, "height") - 172.0) < 0.05,
				"height comes out exact with a longer inseam (%s)" % BodyMeasurements.Sex.keys()[sex])
		await process_frame
		_check(absf(ch._body_root.scale.x - BodySolver.height_scale(m)) < 1e-4, "body uses the solved scale")


func _find_any_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := _find_any_mesh(child)
		if found:
			return found
	return null


func _find_mesh(node: Node, part: String) -> MeshInstance3D:
	if node is MeshInstance3D and part in node.name.to_lower():
		return node
	for child in node.get_children():
		var found := _find_mesh(child, part)
		if found:
			return found
	return null
