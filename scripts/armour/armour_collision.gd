class_name ArmourCollision
extends RefCounted
## Tells whether an armour piece cuts into the body, sits closer to it than
## the air gap, or is clear, by checking points on the piece against the whole
## skin and underwear surface (the same surface auto-fit reads, BodyProbe).
##
## Body vertices go into a grid of CELL-sized boxes. For each armour point
## the nearest body vertex in the surrounding boxes is found, and the signed
## distance is taken to that vertex's tangent plane (along its outward
## normal), so a point below the skin is negative. That estimate is quick
## but drifts where the body curves and vertices are far apart, so the
## closest few points are then measured exactly against the triangles around
## their nearest vertex. Points with no body vertex within about CELL are
## clear.

enum State { CLEAR, NEAR, COLLIDING, NONE }

const CELL := 0.02            # metres; also how far the search reaches
const TOLERANCE := 0.0005     # same slack auto-fit allows on the gap
const DRAG_SAMPLES := 1500    # points used while the piece is being dragged
const BAND := 0.015           # plane estimates below gap + BAND get measured exactly
const SLACK := 0.001

## Exact measurements made by the last closest() call (for tests).
var exact_count := 0

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _origin := Vector3.ZERO
var _dims := Vector3i.ONE
var _start := PackedInt32Array()  # per cell: first index into _items (CSR)
var _items := PackedInt32Array()  # vertex indices sorted by cell
var _tris := PackedInt32Array()       # body triangles, 3 indices each
var _ring_start := PackedInt32Array() # per vertex: first index into _ring (CSR)
var _ring := PackedInt32Array()       # triangles touching each vertex (seams welded)
var _weld := PackedInt32Array()       # vertex -> first vertex at the same position


## Builds the grid from world-space vertices, outward normals and triangles.
func build(verts: PackedVector3Array, normals: PackedVector3Array,
		tris: PackedInt32Array) -> void:
	_verts = verts
	_normals = normals
	_tris = tris
	_build_rings()
	if verts.is_empty():
		_start = PackedInt32Array()
		_items = PackedInt32Array()
		return
	var aabb := AABB(verts[0], Vector3.ZERO)
	for v in verts:
		aabb = aabb.expand(v)
	_origin = aabb.position - Vector3.ONE * CELL
	var span := aabb.size + Vector3.ONE * CELL * 2.0
	_dims = Vector3i(ceili(span.x / CELL), ceili(span.y / CELL), ceili(span.z / CELL)).maxi(1)
	var n_cells := _dims.x * _dims.y * _dims.z
	var cell_of := PackedInt32Array()
	cell_of.resize(verts.size())
	var counts := PackedInt32Array()
	counts.resize(n_cells + 1)
	for i in verts.size():
		var c := _cell_index(verts[i])
		cell_of[i] = c
		counts[c + 1] += 1
	for c in n_cells:
		counts[c + 1] += counts[c]
	_start = counts.duplicate()
	_items.resize(verts.size())
	for i in verts.size():
		var c := cell_of[i]
		_items[counts[c]] = i
		counts[c] += 1


## For each vertex, the triangles that touch it or a copy of it at the same
## position (meshes split vertices along UV seams).
func _build_rings() -> void:
	var weld := PackedInt32Array()
	weld.resize(_verts.size())
	var first := {}
	for i in _verts.size():
		var k := _verts[i].snappedf(1e-5)
		if not first.has(k):
			first[k] = i
		weld[i] = first[k]
	var counts := PackedInt32Array()
	counts.resize(_verts.size() + 1)
	for t in _tris.size():
		counts[weld[_tris[t]] + 1] += 1
	for i in _verts.size():
		counts[i + 1] += counts[i]
	_ring_start = counts.duplicate()
	_ring.resize(_tris.size())
	for t in _tris.size():
		var w := weld[_tris[t]]
		_ring[counts[w]] = t / 3
		counts[w] += 1
	_weld = weld


func is_ready() -> bool:
	return not _start.is_empty()


func _cell_index(p: Vector3) -> int:
	var q := ((p - _origin) / CELL).floor()
	var x := clampi(int(q.x), 0, _dims.x - 1)
	var y := clampi(int(q.y), 0, _dims.y - 1)
	var z := clampi(int(q.z), 0, _dims.z - 1)
	return (z * _dims.y + y) * _dims.x + x


## Signed distance (metres) from the body to the closest of `points` after
## `xf` (piece mesh space to world); negative inside the body. INF when no
## point is near the body. `gap` only sets how wide a band is measured
## exactly; the answer does not depend on it.
func closest(points: PackedVector3Array, xf: Transform3D, gap := 0.0) -> float:
	if not is_ready():
		return INF
	var band := gap + BAND
	var cand_d := PackedFloat32Array()   # plane estimates in the band
	var cand_p := PackedVector3Array()
	var cand_v := PackedInt32Array()
	var lo := INF
	var dx := _dims.x
	var dxy := _dims.x * _dims.y
	var reach2 := CELL * CELL * 2.25
	for p in points:
		var w := xf * p
		var q := ((w - _origin) / CELL).floor()
		var cx := int(q.x)
		var cy := int(q.y)
		var cz := int(q.z)
		if cx < 0 or cy < 0 or cz < 0 or cx >= _dims.x or cy >= _dims.y or cz >= _dims.z:
			continue
		var best := -1
		var best_d2 := reach2
		for z in range(maxi(cz - 1, 0), mini(cz + 2, _dims.z)):
			for y in range(maxi(cy - 1, 0), mini(cy + 2, _dims.y)):
				var row := z * dxy + y * dx
				var a := _start[row + maxi(cx - 1, 0)]
				var b := _start[row + mini(cx + 2, _dims.x)]
				for k in range(a, b):
					var vi := _items[k]
					var d2 := w.distance_squared_to(_verts[vi])
					if d2 < best_d2:
						best_d2 = d2
						best = vi
		if best < 0:
			continue
		var d := (w - _verts[best]).dot(_normals[best])
		if d < band:
			cand_d.append(d)
			cand_p.append(w)
			cand_v.append(best)
		elif d < lo:
			lo = d
	# Measure exactly the points whose estimate could beat the best exact
	# distance so far, starting from the lowest estimate. On rounded skin the
	# plane reads low, so most points drop out; SLACK covers hollows, where
	# it reads a little high.
	if cand_d.is_empty():
		return lo
	var m := 0
	for c in cand_d.size():
		if cand_d[c] < cand_d[m]:
			m = c
	var exact := _exact_distance(cand_p[m], cand_v[m], cand_d[m])
	exact_count = 1
	for c in cand_d.size():
		if c != m and cand_d[c] < exact + SLACK:
			exact = minf(exact, _exact_distance(cand_p[c], cand_v[c], cand_d[c]))
			exact_count += 1
	return minf(lo, exact)


## Signed distance from `w` to the nearest triangle around vertex `v`.
func _exact_distance(w: Vector3, v: int, fallback: float) -> float:
	v = _weld[v]
	var r := _ring_start[v]
	var r_end := _ring_start[v + 1]
	if r_end <= r:
		return fallback
	var best_d2 := INF
	var signed := fallback
	for k in range(r, r_end):
		var t := _ring[k] * 3
		var a := _verts[_tris[t]]
		var b := _verts[_tris[t + 1]]
		var c := _verts[_tris[t + 2]]
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-14:
			continue
		n = n.normalized()
		var hit := _closest_on_triangle(w, a, b, c, n)
		var on: Vector3 = hit[0]
		var d2 := w.distance_squared_to(on)
		if d2 < best_d2:
			best_d2 = d2
			# Inside a face its normal gives the side; on an edge or corner
			# a face normal can point the wrong way, so use the vertex's.
			var side := (w - on).dot(n) if hit[1] else fallback
			signed = sqrt(d2) * (1.0 if side >= 0.0 else -1.0)
	return signed


## [closest point, whether it is inside the face (not on an edge)].
static func _closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3,
		n: Vector3) -> Array:
	var proj := p - n * (p - a).dot(n)
	var bc := Geometry3D.get_triangle_barycentric_coords(proj, a, b, c)
	if bc.x >= 0.0 and bc.y >= 0.0 and bc.z >= 0.0:
		return [proj, true]
	var best := Geometry3D.get_closest_point_to_segment(p, a, b)
	var e := Geometry3D.get_closest_point_to_segment(p, b, c)
	if p.distance_squared_to(e) < p.distance_squared_to(best):
		best = e
	e = Geometry3D.get_closest_point_to_segment(p, c, a)
	if p.distance_squared_to(e) < p.distance_squared_to(best):
		best = e
	return [best, false]


## State for a closest distance against the air gap (metres).
static func state_for(closest_m: float, gap_m: float) -> State:
	if closest_m < -TOLERANCE:
		return State.COLLIDING
	if closest_m < gap_m - TOLERANCE:
		return State.NEAR
	return State.CLEAR


static func subsample(points: PackedVector3Array, n: int) -> PackedVector3Array:
	if points.size() <= n:
		return points
	var out := PackedVector3Array()
	out.resize(n)
	var stride := float(points.size()) / n
	for i in n:
		out[i] = points[int(i * stride)]
	return out
