class_name PlaceholderBody
extends Node3D
## A primitive-shape mannequin used until the MPFB character is exported.
## It responds to the same measurements so the UI can be developed and
## tested without the real assets. Built at the default height for its sex;
## the parent applies height as a uniform scale.

var _female := true
var _h := 1.7
var _parts := {}
var _skin: Material
var _face := {}


func build(female: bool, skin: Material, underwear: Material) -> void:
	_female = female
	_skin = skin
	var sex := BodyMeasurements.Sex.FEMALE if female else BodyMeasurements.Sex.MALE
	_h = BodyMeasurements.DEFAULTS[sex].height / 100.0
	for part in ["leg_l", "leg_r", "hips", "waist", "chest", "shoulders",
			"arm_l", "arm_r", "neck", "head"]:
		_parts[part] = _add_mesh(part, SphereMesh.new() if part in ["hips", "waist", "chest", "head"] \
				else CapsuleMesh.new(), skin)
	_parts["briefs"] = _add_mesh("underwear_briefs", SphereMesh.new(), underwear)
	if female:
		_parts["bra"] = _add_mesh("underwear_bra", SphereMesh.new(), underwear)
	_build_face()


func _add_mesh(n: String, mesh: PrimitiveMesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	if mesh is SphereMesh:
		# Unit sphere so node scale equals the ellipsoid radii.
		mesh.radius = 1.0
		mesh.height = 2.0
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi


func _build_face() -> void:
	for n in ["lips", "eye_l", "eye_r", "cheek_l", "cheek_r"]:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var mi := _add_mesh(n, SphereMesh.new(), mat)
		_face[n] = mi


## Circumference in cm -> ellipse radii (x, z) in metres. Body cross-sections
## are roughly 1.35 times wider than deep.
func _radii(circ_cm: float) -> Vector2:
	var r := circ_cm / 100.0 / TAU
	return Vector2(r * 1.15, r * 0.85)


func _set_ellipsoid(part: String, centre_y: float, circ_cm: float, half_height: float) -> void:
	var mi: MeshInstance3D = _parts[part]
	var r := _radii(circ_cm)
	var sm := mi.mesh as SphereMesh
	sm.radius = 1.0
	sm.height = 2.0
	mi.scale = Vector3(r.x, half_height, r.y)
	mi.position = Vector3(0, centre_y, 0)


func _set_capsule(part: String, from: Vector3, to: Vector3, radius: float) -> void:
	var mi: MeshInstance3D = _parts[part]
	var cm := mi.mesh as CapsuleMesh
	cm.radius = radius
	cm.height = maxf(from.distance_to(to), radius * 2.0)
	mi.position = (from + to) / 2.0
	var dir := (to - from).normalized()
	mi.basis = Basis(Quaternion(Vector3.UP, dir)) if not dir.is_equal_approx(Vector3.UP) \
			and not dir.is_equal_approx(Vector3.DOWN) else Basis()


func apply_measurements(m: BodyMeasurements) -> void:
	# Values relative to the current height, since the parent scales by height.
	var k := 1.0 / m.ratio("height")
	var v := func(id: String) -> float: return m.get_cm(id) * k

	var inseam: float = v.call("inseam") / 100.0
	var thigh_r: float = v.call("thigh") / 100.0 / TAU
	var hip_w: float = _radii(v.call("hips")).x
	for side in [-1, 1]:
		var x: float = side * (hip_w - thigh_r) * 0.9
		_set_capsule("leg_l" if side < 0 else "leg_r",
				Vector3(x * 0.8, 0.02, 0), Vector3(x, inseam + 0.04, 0), thigh_r * 0.85)

	var waist_y := inseam + 0.13 * _h
	var chest_y := 0.72 * _h
	_set_ellipsoid("hips", inseam + 0.05, v.call("hips"), 0.11)
	_set_ellipsoid("waist", waist_y, v.call("waist"), 0.14)
	_set_ellipsoid("chest", chest_y, v.call("chest"), 0.15)

	var shoulder_half: float = v.call("shoulder_width") / 200.0
	var shoulder_y := 0.81 * _h
	var arm_r: float = v.call("upper_arm") / 100.0 / TAU
	_set_capsule("shoulders", Vector3(-shoulder_half, shoulder_y, 0),
			Vector3(shoulder_half, shoulder_y, 0), arm_r * 1.3)
	for side in [-1, 1]:
		var top := Vector3(side * shoulder_half, shoulder_y, 0)
		var bottom := Vector3(side * (shoulder_half + 0.06), inseam + 0.02, 0)
		_set_capsule("arm_l" if side < 0 else "arm_r", top, bottom, arm_r)

	var neck_r: float = v.call("neck") / 100.0 / TAU
	_set_capsule("neck", Vector3(0, shoulder_y - 0.02, 0), Vector3(0, 0.88 * _h, 0), neck_r)
	var head: MeshInstance3D = _parts["head"]
	head.scale = Vector3(0.078, 0.11, 0.095)
	head.position = Vector3(0, 0.935 * _h, 0.01)

	# Underwear always sits just outside the skin it covers.
	var briefs: MeshInstance3D = _parts["briefs"]
	briefs.scale = _parts["hips"].scale * Vector3(1.04, 1.0, 1.06)
	briefs.position = _parts["hips"].position - Vector3(0, 0.01, 0)
	if _female:
		var bra: MeshInstance3D = _parts["bra"]
		bra.scale = _parts["chest"].scale * Vector3(1.03, 0.45, 1.07)
		bra.position = _parts["chest"].position + Vector3(0, -0.01, 0)

	var hp := head.position
	_place_face("lips", hp + Vector3(0, -0.06, 0.085), Vector3(0.022, 0.008, 0.01))
	_place_face("eye_l", hp + Vector3(-0.032, 0.015, 0.08), Vector3(0.018, 0.009, 0.01))
	_place_face("eye_r", hp + Vector3(0.032, 0.015, 0.08), Vector3(0.018, 0.009, 0.01))
	_place_face("cheek_l", hp + Vector3(-0.045, -0.025, 0.07), Vector3(0.02, 0.015, 0.01))
	_place_face("cheek_r", hp + Vector3(0.045, -0.025, 0.07), Vector3(0.02, 0.015, 0.01))


func _place_face(n: String, pos: Vector3, s: Vector3) -> void:
	var mi: MeshInstance3D = _face[n]
	(mi.mesh as SphereMesh).radius = 1.0
	(mi.mesh as SphereMesh).height = 2.0
	mi.scale = s
	mi.position = pos


func apply_makeup(a: Appearance) -> void:
	var skin_col: Color = Appearance.SKIN_TONES[a.skin_tone]
	var map := {"lips": "lips", "eye_l": "eyeshadow", "eye_r": "eyeshadow",
			"cheek_l": "blush", "cheek_r": "blush"}
	for n in map:
		var layer: Dictionary = a.makeup[map[n]]
		var mat := (_face[n] as MeshInstance3D).material_override as StandardMaterial3D
		var base := skin_col.darkened(0.15) if n == "lips" else skin_col
		mat.albedo_color = base.lerp(layer.color, layer.amount)
		mat.albedo_color.a = 1.0 if n == "lips" else maxf(layer.amount, 0.0) * 0.8
	var liner: float = a.makeup.eyeliner.amount
	for n in ["eye_l", "eye_r"]:
		var mat := (_face[n] as MeshInstance3D).material_override as StandardMaterial3D
		mat.rim_enabled = liner > 0.0
		mat.rim = liner
		mat.rim_tint = 0.0


func build_hair(kind: String, root: Node3D, mat: Material) -> void:
	var head: MeshInstance3D = _parts["head"]
	var hp := head.position
	var hs := head.scale
	var add := func(scale: Vector3, offset: Vector3) -> void:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		mi.mesh = sm
		mi.material_override = mat
		mi.scale = scale
		mi.position = hp + offset
		root.add_child(mi)
	# Hair caps sit behind and above the face so it stays visible.
	match kind:
		"buzz":
			add.call(hs * Vector3(1.03, 0.95, 0.98), Vector3(0, 0.012, -0.008))
		"short":
			add.call(hs * Vector3(1.08, 0.92, 1.0), Vector3(0, 0.03, -0.02))
		"bob":
			add.call(hs * Vector3(1.12, 0.92, 1.0), Vector3(0, 0.03, -0.02))
			add.call(hs * Vector3(1.14, 0.75, 0.8), Vector3(0, -0.03, -0.035))
		"long":
			add.call(hs * Vector3(1.1, 0.92, 1.0), Vector3(0, 0.03, -0.02))
			add.call(Vector3(0.085, 0.2, 0.04), Vector3(0, -0.13, -0.065))
		"ponytail":
			add.call(hs * Vector3(1.06, 0.92, 1.0), Vector3(0, 0.03, -0.02))
			add.call(Vector3(0.03, 0.13, 0.03), Vector3(0, -0.05, -0.12))
		"bun":
			add.call(hs * Vector3(1.06, 0.92, 1.0), Vector3(0, 0.03, -0.02))
			add.call(Vector3(0.045, 0.045, 0.045), Vector3(0, 0.07, -0.1))
