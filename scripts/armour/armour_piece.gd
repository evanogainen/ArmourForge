class_name ArmourPiece
extends MeshInstance3D
## One imported armour part, attached to a slot on the body.
##
## Placement is stored relative to the slot's frame (see BodyProbe.region), so
## the piece follows the body when measurements change:
##   global = slot frame * (rotation * orientation, offset) * scale
## `orientation` is set in the Realign dialog: it turns the file so the limb
## runs along +Y through its middle and the front of the body is +Z. Snapping,
## auto-fit and the gizmo all work on top of it, and `rotation_deg` is a
## further tweak on the body.
## `scale_factors` is the scale applied to the file at its real size, so it is
## the number to scale the print by. It is in Godot axes; use
## `file_scale()` for the file's own X/Y/Z.

signal changed

const CREASE_ANGLE := 40.0
const SAMPLE_COUNT := 6000

var source_path := ""
var units: ArmourMeshImporter.Units = ArmourMeshImporter.Units.AUTO
var resolved_units: ArmourMeshImporter.Units = ArmourMeshImporter.Units.MILLIMETRES
var up_axis: ArmourMeshImporter.UpAxis = ArmourMeshImporter.UpAxis.Z_UP
var mirrored := false

var slot_id := ""
var fit_type: ArmourSlots.FitType = ArmourSlots.FitType.ENCASING
var side := "front"

## Limits for scale_factors on every axis (10% to 99999%), shared by the
## scale boxes and slider, the 3D scale handle and auto-fit.
const MIN_SCALE := 0.1
const MAX_SCALE := 999.99

var scale_factors := Vector3.ONE
var offset := Vector3.ZERO        # metres, slot frame
var rotation_deg := Vector3.ZERO  # slot frame
var orientation := Basis.IDENTITY # from the Realign dialog, see above
var frame := Transform3D.IDENTITY

## Last measured gap: {min, mean, std, covered} in metres.
var clearance := {}
## Closest distance to the skin or underwear anywhere on the body (metres,
## negative when it cuts in; INF when not near the body or not checked) and
## the colour state from it, see ArmourCollision.
var body_distance := INF
var collision_state: ArmourCollision.State = ArmourCollision.State.NONE

var triangles := PackedVector3Array()  # metres, Godot axes, centred on pivot
var samples := PackedVector3Array()    # points on the surface for fitting
var size_m := Vector3.ZERO             # unscaled bounding box size

var _material := StandardMaterial3D.new()


func _init() -> void:
	_material.albedo_color = METAL_COLOUR
	_material.metallic = 0.85
	_material.roughness = 0.35
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _material


## Loads the file. Returns "" on success or an error message.
func load_from(path: String, unit_choice := ArmourMeshImporter.Units.AUTO,
		up_choice := -1, mirror := false) -> String:
	var data := ArmourMeshImporter.load_file(path)
	if not data.ok:
		return data.error
	source_path = path
	mirrored = mirror
	units = unit_choice
	if unit_choice == ArmourMeshImporter.Units.AUTO:
		resolved_units = data.units if data.units != ArmourMeshImporter.Units.AUTO \
				else ArmourMeshImporter.guess_units(data.triangles)
	else:
		resolved_units = unit_choice
	up_axis = data.up if up_choice < 0 else up_choice
	name = path.get_file().get_basename().validate_node_name()
	set_triangles(ArmourMeshImporter.to_godot(data.triangles, resolved_units, up_axis))
	return ""


## Takes triangles in metres and Godot axes; centres them and builds the mesh.
func set_triangles(tris: PackedVector3Array) -> void:
	if mirrored:
		tris = flip_x(tris)
	var aabb := AABB(tris[0], Vector3.ZERO)
	for v in tris:
		aabb = aabb.expand(v)
	var centre := aabb.get_center()
	for i in tris.size():
		tris[i] -= centre
	_use_triangles(tris, aabb.size)


func _use_triangles(tris: PackedVector3Array, size: Vector3) -> void:
	triangles = tris
	size_m = size
	mesh = _build_mesh(tris)
	samples = _sample_surface(tris)


## The mirror image of a triangle list across X, faces still pointing out.
static func flip_x(tris: PackedVector3Array) -> PackedVector3Array:
	var out := tris.duplicate()
	for i in out.size():
		out[i].x = -out[i].x
	for i in range(0, out.size(), 3):
		var t := out[i + 1]
		out[i + 1] = out[i + 2]
		out[i + 2] = t
	return out


## This piece's triangles as the un-mirrored file gives them (centred).
func unmirrored_triangles() -> PackedVector3Array:
	return flip_x(triangles) if mirrored else triangles


# --- Saving in a project ----------------------------------------------------

## Everything needed to rebuild the piece, including its triangles, so a
## project opens even when the original file has moved or gone.
func to_dict() -> Dictionary:
	return {
		"name": String(name), "source_path": source_path,
		"units": units, "resolved_units": resolved_units, "up_axis": up_axis,
		"mirrored": mirrored, "slot_id": slot_id, "fit_type": fit_type, "side": side,
		"scale_factors": scale_factors, "offset": offset, "rotation_deg": rotation_deg,
		"orientation": orientation, "frame": frame, "visible": visible,
		"triangles": triangles,
	}


## Rebuilds a piece from to_dict(). Returns "" or an error message.
func restore(d: Dictionary) -> String:
	var tris: Variant = d.get("triangles")
	if not tris is PackedVector3Array or tris.size() < 3 or tris.size() % 3 != 0:
		return "no mesh data"
	source_path = str(d.get("source_path", ""))
	units = clampi(int(d.get("units", 0)), 0, ArmourMeshImporter.Units.size() - 1)
	resolved_units = clampi(int(d.get("resolved_units", 1)), 0, ArmourMeshImporter.Units.size() - 1)
	up_axis = clampi(int(d.get("up_axis", 0)), 0, ArmourMeshImporter.UpAxis.size() - 1)
	mirrored = bool(d.get("mirrored", false))
	slot_id = str(d.get("slot_id", ""))
	fit_type = clampi(int(d.get("fit_type", 0)), 0, ArmourSlots.FitType.size() - 1)
	side = str(d.get("side", "front"))
	scale_factors = _field(d, "scale_factors", Vector3.ONE)
	offset = _field(d, "offset", Vector3.ZERO)
	rotation_deg = _field(d, "rotation_deg", Vector3.ZERO)
	orientation = _field(d, "orientation", Basis.IDENTITY)
	frame = _field(d, "frame", Transform3D.IDENTITY)
	visible = bool(d.get("visible", true))
	var n := str(d.get("name", "")).validate_node_name()
	name = n if n != "" else source_path.get_file().get_basename().validate_node_name()
	var aabb := AABB(tris[0], Vector3.ZERO)
	for v in tris:
		aabb = aabb.expand(v)
	_use_triangles(tris, aabb.size)
	return ""


static func _field(d: Dictionary, key: String, fallback: Variant) -> Variant:
	var v: Variant = d.get(key)
	return v if typeof(v) == typeof(fallback) else fallback


func display_name() -> String:
	return ("%s (mirrored)" % source_path.get_file()) if mirrored else source_path.get_file()


func apply_placement() -> void:
	transform = frame * Transform3D(placement_basis(), offset) \
			* Transform3D(Basis.from_scale(scale_factors), Vector3.ZERO)
	changed.emit()


func rotation_basis() -> Basis:
	return Basis.from_euler(rotation_deg * (PI / 180.0))


## Rotation from the file to the slot frame: the saved orientation, then the
## hand-set rotation. Use this for fitting and measuring.
func placement_basis() -> Basis:
	return rotation_basis() * orientation


func has_orientation() -> bool:
	return not orientation.is_equal_approx(Basis.IDENTITY)


## The saved orientation as X / Y / Z degrees (Godot's YXZ Euler order).
func orientation_deg() -> Vector3:
	return orientation.get_euler() * (180.0 / PI) + Vector3.ZERO  # no "-0.0"


## The same orientation for the mirror image of this file.
static func mirror_basis(b: Basis) -> Basis:
	var m := Basis.from_scale(Vector3(-1, 1, 1))
	return m * b * m


## Scale in the file's own axes, as a slicer would show it.
func file_scale() -> Vector3:
	return ArmourMeshImporter.scale_in_file_axes(scale_factors, up_axis)


## Scaled size in mm, in the file's own axes.
func file_size_mm() -> Vector3:
	return ArmourMeshImporter.scale_in_file_axes(size_m * scale_factors, up_axis) * 1000.0


const METAL_COLOUR := Color(0.72, 0.74, 0.78)
const COLLIDING_COLOUR := Color(0.85, 0.02, 0.02)
const NEAR_COLOUR := Color(1.0, 0.75, 0.0)

var _selected := false


func set_selected(on: bool) -> void:
	_selected = on
	_update_look()


func set_body_distance(d: float, state: ArmourCollision.State) -> void:
	body_distance = d
	if state != collision_state:
		collision_state = state
		_update_look()


## Metal normally; red or amber (lit from inside a little, so the colour
## reads under any theme's lights) when too close to the body. Selection adds
## a blue glow on plain metal and a brighter glow on a warning colour.
func _update_look() -> void:
	var warn := collision_state == ArmourCollision.State.COLLIDING \
			or collision_state == ArmourCollision.State.NEAR
	var c := METAL_COLOUR
	if collision_state == ArmourCollision.State.COLLIDING:
		c = COLLIDING_COLOUR
	elif collision_state == ArmourCollision.State.NEAR:
		c = NEAR_COLOUR
	_material.albedo_color = c
	_material.metallic = 0.4 if warn else 0.85
	_material.roughness = 0.45 if warn else 0.35
	_material.emission_enabled = warn or _selected
	if warn:
		_material.emission = c
		_material.emission_energy_multiplier = 0.55 if _selected else 0.3
	else:
		_material.emission = Color(0.25, 0.45, 0.9)
		_material.emission_energy_multiplier = 0.35


## Writes the piece as a binary STL in mm, scaled by the fit, in the file's
## original axes (placement on the body is not baked in).
func export_scaled_stl(path: String) -> Error:
	var out := PackedVector3Array()
	out.resize(triangles.size())
	for i in triangles.size():
		var v := triangles[i] * scale_factors * 1000.0
		out[i] = Vector3(v.x, -v.z, v.y) if up_axis == ArmourMeshImporter.UpAxis.Z_UP else v
	return ArmourMeshImporter.save_binary_stl(path, out)


# --- Mesh building ----------------------------------------------------------

## Smooth shading, except across edges sharper than CREASE_ANGLE.
func _build_mesh(tris: PackedVector3Array) -> ArrayMesh:
	var count := tris.size() / 3
	var face_n := PackedVector3Array()
	face_n.resize(count)
	var corners := {}  # position -> [face indices]
	for f in count:
		var a := tris[f * 3]
		face_n[f] = (tris[f * 3 + 1] - a).cross(tris[f * 3 + 2] - a).normalized()
		for k in 3:
			var key := tris[f * 3 + k].snappedf(1e-6)
			if corners.has(key):
				corners[key].append(f)
			else:
				corners[key] = [f]
	var limit := cos(deg_to_rad(CREASE_ANGLE))
	var normals := PackedVector3Array()
	normals.resize(tris.size())
	for f in count:
		var fn := face_n[f]
		for k in 3:
			var n := Vector3.ZERO
			for other in corners[tris[f * 3 + k].snappedf(1e-6)]:
				if face_n[other].dot(fn) >= limit:
					n += face_n[other]
			normals[f * 3 + k] = n.normalized() if n != Vector3.ZERO else fn
	# Godot's front faces wind clockwise, the files' anticlockwise.
	var verts := PackedVector3Array()
	verts.resize(tris.size())
	var nrm := PackedVector3Array()
	nrm.resize(tris.size())
	for f in count:
		for k in 3:
			var src: int = f * 3 + [0, 2, 1][k]
			verts[f * 3 + k] = tris[src]
			nrm[f * 3 + k] = normals[src]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = nrm
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Area-weighted random points on the surface (fixed seed so fits repeat),
## plus the corners of every triangle when there are not too many.
func _sample_surface(tris: PackedVector3Array) -> PackedVector3Array:
	var count := tris.size() / 3
	var cumulative := PackedFloat32Array()
	cumulative.resize(count)
	var total := 0.0
	for f in count:
		total += (tris[f * 3 + 1] - tris[f * 3]).cross(tris[f * 3 + 2] - tris[f * 3]).length()
		cumulative[f] = total
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var out := PackedVector3Array()
	if total <= 0.0:
		return tris
	for i in SAMPLE_COUNT:
		var f := cumulative.bsearch(rng.randf() * total)
		f = mini(f, count - 1)
		var u := rng.randf()
		var v := rng.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var a := tris[f * 3]
		out.append(a + (tris[f * 3 + 1] - a) * u + (tris[f * 3 + 2] - a) * v)
	var stride := maxi(1, tris.size() / 4000)
	for i in range(0, tris.size(), stride):
		out.append(tris[i])
	return out
