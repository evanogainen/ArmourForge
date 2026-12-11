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

	print("\n%d failure(s)" % _failures)
	quit(1 if _failures > 0 else 0)
