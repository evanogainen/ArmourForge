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
	_check(is_equal_approx(ch._body_root.scale.x, 1.0), "average height has scale 1")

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

	# Hair styles come from assets/hair/<style>.glb once those are exported.
	var exported_hair := 0
	for style in Appearance.HAIR_STYLES:
		var scene: String = Appearance.HAIR_STYLES[style].scene
		if scene != "" and ResourceLoader.exists(scene):
			exported_hair += 1
			a.set_value("hair_style", style)
	if exported_hair == 0:
		print("skip hair style builds hair (no assets/hair/*.glb exported yet)")
	else:
		await process_frame
		_check(ch._hair_root.get_child_count() > 0, "hair style builds hair")

	a.set_makeup("lips", Color.RED, 1.0)
	_check(Color(ch._skin_material.get_shader_parameter("lips_color")).is_equal_approx(Color.RED),
			"lipstick colours the lips")


func _find_mesh(node: Node, part: String) -> MeshInstance3D:
	if node is MeshInstance3D and part in node.name.to_lower():
		return node
	for child in node.get_children():
		var found := _find_mesh(child, part)
		if found:
			return found
	return null
