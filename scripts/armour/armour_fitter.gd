class_name ArmourFitter
extends RefCounted
## Works out how far an armour piece sits from the skin, and finds the scale
## and position that fit it with a chosen air gap.
##
## Both the body region and the armour are binned into cells around the slot:
## slices along the limb and sectors around it ("cyl"), or directions from the
## centre of a head or joint ("sphere"). Per cell the body keeps its outermost
## skin point and the armour its innermost surface point. The gap in a cell is
## the difference, so a negative gap means the armour cuts into the body.
## Only cells the armour actually covers count, so open-backed plates and
## helmets with a face opening work.
##
## Encasing pieces get the smallest scale where every covered cell has at
## least the air gap (the position is nudged around to find the snuggest
## spot). Plates are scaled to the width of the body part and pushed out
## along their facing direction until the closest point has the air gap.

const SECTORS := 36
const ELEV_BINS := 18
const SLICE := 0.015  # metres per slice along a limb
const SEARCH_SAMPLES := 1500

var proj := "cyl"
var gap := 0.003

var _body_r := PackedFloat32Array()  # outermost skin radius per cell, -1 empty
var _y0 := 0.0
var _slices := 1
var _cells := 0


## Region points are in the slot frame (see BodyProbe.region).
func set_body(region_points: PackedVector3Array, projection: String) -> void:
	proj = projection
	var ymin := INF
	var ymax := -INF
	for p in region_points:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	_y0 = ymin
	_slices = clampi(ceili((ymax - ymin) / SLICE), 1, 80)
	_cells = (_slices if proj == "cyl" else ELEV_BINS) * SECTORS
	_body_r = PackedFloat32Array()
	_body_r.resize(_cells)
	_body_r.fill(-1.0)
	for p in region_points:
		var c := _cell(p)
		if c >= 0:
			_body_r[c] = maxf(_body_r[c], _radius(p))


func _radius(p: Vector3) -> float:
	return Vector2(p.x, p.z).length() if proj == "cyl" else p.length()


func _cell(p: Vector3) -> int:
	var s := int((atan2(p.x, p.z) + PI) / TAU * SECTORS) % SECTORS
	if proj == "cyl":
		var yi := int(floorf((p.y - _y0) / SLICE))
		if yi < 0 or yi >= _slices:
			return -1
		return yi * SECTORS + s
	var r := p.length()
	if r < 1e-6:
		return -1
	var e := clampi(int((asin(clampf(p.y / r, -1.0, 1.0)) + PI / 2.0) / PI * ELEV_BINS), 0,
			ELEV_BINS - 1)
	return e * SECTORS + s


## Gap statistics for armour points (piece mesh space, pivot at origin)
## placed with rotation `rot`, per-axis `scale` and `offset` in the slot frame.
## Returns {min, mean, std, covered} in metres; covered = cells counted.
func clearance(points: PackedVector3Array, rot: Basis, scale: Vector3, offset: Vector3) -> Dictionary:
	var arm := PackedFloat32Array()
	arm.resize(_cells)
	arm.fill(INF)
	var b := rot * Basis.from_scale(scale)
	for p in points:
		var q := b * p + offset
		var c := _cell(q)
		if c >= 0:
			var r := _radius(q)
			if r < arm[c]:
				arm[c] = r
	var n := 0
	var lo := INF
	var sum := 0.0
	var sum2 := 0.0
	for c in _cells:
		if _body_r[c] < 0.0 or arm[c] == INF:
			continue
		var g := arm[c] - _body_r[c]
		n += 1
		lo = minf(lo, g)
		sum += g
		sum2 += g * g
	if n == 0:
		return {"min": INF, "mean": INF, "std": INF, "covered": 0}
	var mean := sum / n
	return {"min": lo, "mean": mean, "std": sqrt(maxf(sum2 / n - mean * mean, 0.0)),
			"covered": n}


## Encasing fit. Returns {scale, offset, ok}.
func fit_encasing(points: PackedVector3Array, rot: Basis, stretch: bool, extent: float) -> Dictionary:
	var few := _subsample(points, SEARCH_SAMPLES)
	var offset := Vector3.ZERO
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK]
	if proj == "sphere":
		axes.append(Vector3.UP)
	var best := _min_uniform(few, rot, Vector3.ONE, offset)
	var step := extent * 0.15
	var tries := 0
	while step > 0.001 and tries < 60:
		var moved := false
		for a in axes:
			for sgn in [1.0, -1.0]:
				tries += 1
				var o: Vector3 = offset + a * step * sgn
				if o.length() > extent * 0.4:
					continue
				var s := _min_uniform(few, rot, Vector3.ONE, o)
				if s < best - 1e-4:
					best = s
					offset = o
					moved = true
		if not moved:
			step *= 0.5
	var scale := Vector3.ONE * _min_uniform(points, rot, Vector3.ONE, offset)
	if stretch:
		# Shrink each axis on its own while the gap holds. Along a limb the
		# length is left alone, since the gap does not depend on it.
		# The file axis that runs along the limb is the one the rotation
		# (saved orientation included) turns closest to the slot's up.
		var stretch_axes := [0, 1, 2]
		if proj == "cyl":
			var along := (rot.transposed() * Vector3.UP).abs()
			stretch_axes.erase(0 if along.x >= maxf(along.y, along.z)
					else (1 if along.y >= along.z else 2))
		for _pass in 2:
			for i in stretch_axes:
				var lo := scale[i] * 0.5
				var hi := scale[i]
				for _k in 14:
					var mid := (lo + hi) * 0.5
					var trial := scale
					trial[i] = mid
					if clearance(few, rot, trial, offset).min >= gap:
						hi = mid
					else:
						lo = mid
				scale[i] = hi
		# Settle with every sample, growing all axes together if needed.
		var k := _min_uniform(points, rot, scale, offset, 0.9, 1.2)
		scale *= k
	var c := clearance(points, rot, scale, offset)
	return {"scale": scale, "offset": offset, "ok": c.covered > 0 and c.min >= gap - 0.0005}


## Smallest factor k (times `aspect`) where the gap holds everywhere. When
## the gap doesn't hold at `hi` (a tiny file), the search widens upwards, up
## to the largest scale a piece may have (ArmourPiece.MAX_SCALE).
func _min_uniform(points: PackedVector3Array, rot: Basis, aspect: Vector3, offset: Vector3,
		lo := 0.2, hi := 5.0) -> float:
	var top := ArmourPiece.MAX_SCALE / maxf(aspect[aspect.max_axis_index()], 1e-6)
	var c := clearance(points, rot, aspect * hi, offset)
	while c.covered > 0 and c.min < gap and hi < top:
		var wider := minf(hi * 4.0, top)
		var cw := clearance(points, rot, aspect * wider, offset)
		if cw.covered == 0:
			break  # grown past the body part; keep the last size that covered it
		lo = hi
		hi = wider
		c = cw
	if c.covered == 0 or c.min < gap:
		return hi
	for _i in 18:
		var mid := sqrt(lo * hi)
		c = clearance(points, rot, aspect * mid, offset)
		if c.covered > 0 and c.min >= gap:
			hi = mid
		else:
			lo = mid
	return hi


## Plate fit along `normal` (slot frame). Returns {scale, offset, ok}.
## The plate is scaled so it is as wide as the body part (across the plate,
## at right angles to its facing and to the limb), then pushed out until the
## closest point has the air gap. With keep_scale > 0 the scale is fixed and
## only the position is found.
func fit_plate(points: PackedVector3Array, rot: Basis, normal: Vector3,
		body_points: PackedVector3Array, keep_scale := 0.0) -> Dictionary:
	if proj == "cyl":
		normal.y = 0.0
	normal = normal.normalized()
	var scale := keep_scale
	if keep_scale <= 0.0:
		var across := normal.cross(Vector3.UP)
		if across.length() < 0.3:
			across = Vector3.RIGHT
		across = across.normalized()
		var body_w := _extent_along(body_points, Basis.IDENTITY, across)
		var plate_w := _extent_along(points, rot, across)
		scale = clampf((body_w + 2.0 * gap) / maxf(plate_w, 1e-6),
				ArmourPiece.MIN_SCALE, ArmourPiece.MAX_SCALE)
	var extent := _extent_along(body_points, Basis.IDENTITY, normal) + 0.1
	var dist := _push_out(points, rot, scale, normal, extent)
	var offset := normal * dist
	var c := clearance(points, rot, Vector3.ONE * scale, offset)
	return {"scale": Vector3.ONE * scale, "offset": offset,
			"ok": c.covered > 0 and c.min >= gap - 0.0005}


static func _extent_along(points: PackedVector3Array, rot: Basis, axis: Vector3) -> float:
	var lo := INF
	var hi := -INF
	for p in points:
		var d := (rot * p).dot(axis)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	return hi - lo


## Distance along `normal` where the closest covered cell has the air gap.
func _push_out(points: PackedVector3Array, rot: Basis, s: float, normal: Vector3,
		extent: float) -> float:
	var lo := -extent * 0.5
	var hi := extent * 1.5
	for _i in 22:
		var mid := (lo + hi) * 0.5
		var c := clearance(points, rot, Vector3.ONE * s, normal * mid)
		if c.covered > 0 and c.min >= gap:
			hi = mid
		else:
			lo = mid
	return hi


static func _subsample(points: PackedVector3Array, n: int) -> PackedVector3Array:
	if points.size() <= n:
		return points
	var out := PackedVector3Array()
	var stride := float(points.size()) / n
	for i in n:
		out.append(points[int(i * stride)])
	return out
