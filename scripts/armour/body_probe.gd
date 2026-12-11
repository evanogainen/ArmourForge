class_name BodyProbe
extends RefCounted
## Reads the character's body mesh as it currently looks (shape keys applied)
## and cuts out the region of the body that an armour slot covers.
##
## The body is in its rest pose, so the mesh-space vertices with shape keys
## blended in are where the skin is. Bones are only used to pick regions and
## directions, because shape keys move the skin but not the skeleton.

## Meshes that count as "the body" for fitting: the skin and the underwear,
## which is always worn and sits a little off the skin.
const SURFACE_NAMES := ["body", "human", "underwear", "bra", "brief"]

var skeleton: Skeleton3D
var body: MeshInstance3D

## Per mesh: {mesh: MeshInstance3D, base, shapes: Array[PackedVector3Array]}
var _parts: Array[Dictionary] = []
var _dominant_bone := PackedStringArray()  # strongest bone per vertex, all parts
var _cache_key := ""
var _world := PackedVector3Array()
var _world_normals := PackedVector3Array()
var _world_indices := PackedInt32Array()


## Returns false if the body has no skinned mesh (for example the placeholder
## mannequin).
func setup(body_root: Node) -> bool:
	var skels := body_root.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return false
	skeleton = skels[0]
	body = null
	_parts.clear()
	_dominant_bone = PackedStringArray()
	for mi in body_root.find_children("*", "MeshInstance3D", true, false):
		var lname: String = mi.name.to_lower()
		if not SURFACE_NAMES.any(func(n: String) -> bool: return n in lname):
			continue
		if not mi.mesh is ArrayMesh or (mi as MeshInstance3D).skin == null:
			continue
		if body == null and ("body" in lname or "human" in lname):
			body = mi
		var mesh := mi.mesh as ArrayMesh
		var arrays := mesh.surface_get_arrays(0)
		var part := {"mesh": mi, "base": arrays[Mesh.ARRAY_VERTEX], "shapes": [],
				"indices": arrays[Mesh.ARRAY_INDEX]}
		# Godot returns blend shapes as absolute positions (glTF imports use
		# normalized mode), so the offset is shape - base.
		for shape in mesh.surface_get_blend_shape_arrays(0):
			part.shapes.append(shape[Mesh.ARRAY_VERTEX])
		_dominant_bone.append_array(_dominant_bones(mi, arrays))
		_parts.append(part)
	_cache_key = ""
	return body != null


func _dominant_bones(mi: MeshInstance3D, arrays: Array) -> PackedStringArray:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var n: int = arrays[Mesh.ARRAY_VERTEX].size()
	var per := bones.size() / maxi(n, 1)
	var skin := mi.skin
	var names := PackedStringArray()
	names.resize(n)
	for i in n:
		var best := 0
		for k in range(1, per):
			if weights[i * per + k] > weights[i * per + best]:
				best = k
		var b := bones[i * per + best]
		var name := ""
		if b < skin.get_bind_count():
			name = skin.get_bind_name(b)
			if name == "":
				name = skeleton.get_bone_name(skin.get_bind_bone(b))
		names[i] = name
	return names


## Skin and underwear vertices in world space with the current shape keys.
func world_vertices() -> PackedVector3Array:
	_update_world()
	return _world


## Outward normals for world_vertices(), from the shaped mesh (vertices
## split at UV seams share one normal).
func world_normals() -> PackedVector3Array:
	_update_world()
	return _world_normals


## Triangles of world_vertices() (three indices each, front faces clockwise).
func world_indices() -> PackedInt32Array:
	_update_world()
	return _world_indices


## Key that changes whenever world_vertices() would.
func surface_key() -> String:
	_update_world()
	return _cache_key


func _update_world() -> void:
	var key := ""
	for part in _parts:
		var mi: MeshInstance3D = part.mesh
		var w := PackedFloat32Array()
		for i in part.shapes.size():
			w.append(mi.get_blend_shape_value(i))
		key += "%s|%s|" % [w, mi.global_transform]
	if key == _cache_key:
		return
	var out := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for part in _parts:
		var mi: MeshInstance3D = part.mesh
		var base: PackedVector3Array = part.base
		var verts := base.duplicate()
		for s in part.shapes.size():
			var w := mi.get_blend_shape_value(s)
			if absf(w) < 0.0001:
				continue
			var shape: PackedVector3Array = part.shapes[s]
			for i in verts.size():
				verts[i] += (shape[i] - base[i]) * w
		var xf := mi.global_transform
		for i in verts.size():
			verts[i] = xf * verts[i]
		normals.append_array(_normals(verts, part.indices))
		var base_index := out.size()
		for idx in part.indices:
			indices.append(idx + base_index)
		out.append_array(verts)
	_world = out
	_world_normals = normals
	_world_indices = indices
	_cache_key = key


static func _normals(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(verts.size())
	# Godot's front faces wind clockwise, so (c - a) x (b - a) points out.
	for t in range(0, indices.size() - 2, 3):
		var a := verts[indices[t]]
		var fn := (verts[indices[t + 2]] - a).cross(verts[indices[t + 1]] - a)
		n[indices[t]] += fn
		n[indices[t + 1]] += fn
		n[indices[t + 2]] += fn
	# Weld copies of a vertex split at UV seams.
	var by_pos := {}
	for i in verts.size():
		var k := verts[i].snappedf(1e-5)
		by_pos[k] = by_pos.get(k, Vector3.ZERO) + n[i]
	for i in verts.size():
		n[i] = (by_pos[verts[i].snappedf(1e-5)] as Vector3).normalized()
	return n


func bone_position(bone: String) -> Vector3:
	var i := skeleton.find_bone(bone)
	if i < 0:
		return Vector3.ZERO
	return (skeleton.global_transform * skeleton.get_bone_global_pose(i)).origin


## Returns {frame: Transform3D (world, origin at the region centre),
## points: PackedVector3Array (body points in frame space), size: Vector3}
## or an empty dictionary if the slot's bones are not on this body.
func region(slot: Dictionary) -> Dictionary:
	var verts := world_vertices()
	var bones := PackedStringArray(slot.bones)
	var seg_a := Vector3.ZERO
	var seg_b := Vector3.ZERO
	var has_seg: bool = slot.has("seg")
	if has_seg:
		seg_a = bone_position(slot.seg[0])
		seg_b = bone_position(slot.seg[1])
	var t_range: Array = slot.get("t", [-INF, INF])
	var seg_len2 := (seg_b - seg_a).length_squared()
	var picked := PackedVector3Array()
	for i in verts.size():
		if not _dominant_bone[i] in bones:
			continue
		if has_seg and seg_len2 > 0.0:
			var t := (verts[i] - seg_a).dot(seg_b - seg_a) / seg_len2
			if t < t_range[0] or t > t_range[1]:
				continue
		picked.append(verts[i])
	if picked.size() < 8:
		return {}

	# Frame: Y up the limb (or world up), Z towards the front.
	var y := Vector3.UP
	if slot.axis == "segment" and seg_len2 > 0.0:
		y = (seg_a - seg_b).normalized()
	var z := Vector3.BACK - y * Vector3.BACK.dot(y)  # Godot's BACK is +Z
	if z.length() < 0.2:
		z = Vector3.DOWN - y * Vector3.DOWN.dot(y)
	z = z.normalized()
	var x := y.cross(z).normalized()
	var basis := Basis(x, y, z)
	var inv := basis.transposed()
	var aabb := AABB(inv * picked[0], Vector3.ZERO)
	for p in picked:
		aabb = aabb.expand(inv * p)
	var frame := Transform3D(basis, basis * aabb.get_center())
	var local := PackedVector3Array()
	local.resize(picked.size())
	var finv := frame.affine_inverse()
	for i in picked.size():
		local[i] = finv * picked[i]
	return {"frame": frame, "points": local, "size": aabb.size}
