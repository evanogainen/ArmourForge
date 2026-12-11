class_name BodySolver
extends RefCounted
## Turns body measurements into blend-shape weights for the MakeHuman/MPFB
## bodies.
##
## Each measurement drives a set of shape keys that grow it and a set that
## shrink it. Keys also nudge other measurements a little (the waist keys
## move the bust, the inseam keys lengthen the body); calibration.json
## records those side effects and the solver corrects for them. How many centimetres each weight gives was measured on the
## exported meshes by tools/blender/calibrate.py and stored in
## res://assets/characters/calibration.json: per sex, the base measurements
## and, per measurement, samples of [weight, cm] from -1 (shrink keys at
## full) to +1 (grow keys at full). The solver inverts those samples by
## linear interpolation, so non-linear keys come out exact too.
##
## Height is a uniform scale of the whole body. Because the inseam keys also
## lengthen the legs (and so the body), the scale and the inseam weight are
## solved together so that both come out exact.

const CALIBRATION_PATH := "res://assets/characters/calibration.json"

## Used only if calibration.json is missing: measurement id ->
## [increase key, decrease key, cm change at weight 1.0] (rough guesses).
const FALLBACK := {
	"neck": ["measure-neck-circ-incr", "measure-neck-circ-decr", 8.0],
	"shoulder_width": ["measure-shoulder-dist-incr", "measure-shoulder-dist-decr", 8.0],
	"chest": ["measure-bust-circ-incr", "measure-bust-circ-decr", 20.0],
	"underbust": ["measure-underbust-circ-incr", "measure-underbust-circ-decr", 18.0],
	"waist": ["measure-waist-circ-incr", "measure-waist-circ-decr", 25.0],
	"hips": ["measure-hips-circ-incr", "measure-hips-circ-decr", 22.0],
	"upper_arm": ["measure-upperarm-circ-incr", "measure-upperarm-circ-decr", 8.0],
	"forearm": ["forearm-circ-incr", "forearm-circ-decr", 6.0],
	"wrist": ["measure-wrist-circ-incr", "measure-wrist-circ-decr", 5.0],
	"thigh": ["measure-thigh-circ-incr", "measure-thigh-circ-decr", 14.0],
	"calf": ["measure-calf-circ-incr", "measure-calf-circ-decr", 9.0],
	"ankle": ["measure-ankle-circ-incr", "measure-ankle-circ-decr", 5.0],
	"inseam": ["measure-upperleg-height-incr", "measure-upperleg-height-decr", 10.0],
}

static var _calibration: Dictionary = {}
static var _loaded := false


## The calibration for one sex ({"base": ..., "measurements": ...}), or {}.
static func calibration(sex: BodyMeasurements.Sex) -> Dictionary:
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(CALIBRATION_PATH):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(CALIBRATION_PATH))
			if parsed is Dictionary:
				_calibration = parsed
				for sex_key in ["female", "male"]:
					var cal: Dictionary = _calibration.get(sex_key, {})
					var group_of := {}
					for g in cal.get("groups", []):
						for id in g.ids:
							group_of[id] = g
					cal["_group_of"] = group_of
	var key := "male" if sex == BodyMeasurements.Sex.MALE else "female"
	return _calibration.get(key, {})


## Returns {shape key name: weight} (grow keys may go a little past 1.0).
static func solve(m: BodyMeasurements) -> Dictionary:
	var cal := calibration(m.sex)
	if cal.is_empty():
		return _solve_fallback(m)
	var w := _solve_weights(m, cal)
	var weights := {}
	for id in cal.measurements:
		var entry: Dictionary = cal.measurements[id]
		for key in entry.incr:
			weights[key] = maxf(w[id], 0.0)
		for key in entry.decr:
			weights[key] = maxf(-w[id], 0.0)
	return weights


## The uniform scale that makes the body exactly the requested height.
static func height_scale(m: BodyMeasurements) -> float:
	var cal := calibration(m.sex)
	if cal.is_empty():
		return m.ratio("height")
	return _solve_weights(m, cal)["_scale"]


## What the body will measure (in cm, at its final size), according to the
## calibration. Used by the tests.
static func predicted_cm(m: BodyMeasurements, id: String) -> float:
	var cal := calibration(m.sex)
	var w := _solve_weights(m, cal)
	return w["_scale"] * _unscaled_cm(cal, w, id)


## Measurement `id` of the unscaled body with weights `w` applied: its own
## keys' curve (or its group's grid) plus the side effects of the other keys.
static func _unscaled_cm(cal: Dictionary, w: Dictionary, id: String) -> float:
	var g: Dictionary = cal._group_of.get(id, {})
	if not g.is_empty():
		var cms := _grid_value(g, _group_weights(g, w))
		return cms[g.ids.find(id)] + _side_effects(cal, w, id, g.ids)
	var cm: float = cal.base[id]
	if cal.measurements.has(id):
		cm = _sample(cal.measurements[id].samples, w[id])
	return cm + _side_effects(cal, w, id, [id])


## What the keys of every measurement not in `skip` add to measurement `id`.
static func _side_effects(cal: Dictionary, w: Dictionary, id: String, skip: Array) -> float:
	var total := 0.0
	for other in cal.measurements:
		if other not in skip and w[other] != 0.0:
			var effects: Dictionary = cal.measurements[other].get("effects", {})
			if effects.has(id):
				total += _sample(effects[id], w[other])
	return total


## Solves the weight of every measurement's keys, and the height scale
## (as "_scale"), so that each requested measurement comes out right after
## the keys' side effects on each other. Gauss-Seidel: each pass sets every
## weight (or group of coupled weights) given the others; the remaining side
## effects are small next to each key's own effect, so this settles quickly.
static func _solve_weights(m: BodyMeasurements, cal: Dictionary) -> Dictionary:
	var w := {}
	for id in cal.measurements:
		w[id] = 0.0
	var s: float = m.get_cm("height") / float(cal.base.height)
	for i in 60:
		var change := 0.0
		for id in cal.measurements:
			if cal._group_of.has(id):
				continue
			var target := m.get_cm(id) / s - _side_effects(cal, w, id, [id])
			var next := _invert(cal.measurements[id].samples, target)
			change = maxf(change, absf(next - w[id]))
			w[id] = next
		for g in cal.get("groups", []):
			var targets := []
			var priority := []
			for id in g.ids:
				targets.append(m.get_cm(id) / s - _side_effects(cal, w, id, g.ids))
				# When not all of them can be met, the measurements the user
				# changed win over the ones still at their defaults.
				var changed := absf(m.get_cm(id) - float(BodyMeasurements.DEFAULTS[m.sex][id])) > 0.05
				priority.append(1.0 if changed else 0.002)
			var before := _group_weights(g, w)
			var after := _solve_group(g, targets, priority, before)
			for k in g.ids.size():
				change = maxf(change, absf(after[k] - before[k]))
				w[g.ids[k]] = after[k]
		var next_s: float = m.get_cm("height") / _unscaled_cm(cal, w, "height")
		change = maxf(change, absf(next_s - s))
		s = next_s
		if change < 1e-6:
			break
	w["_scale"] = s
	return w


static func _group_weights(g: Dictionary, w: Dictionary) -> Array:
	var out := []
	for id in g.ids:
		out.append(w[id])
	return out


## The group's measurements at weights `wv`: multilinear interpolation of
## its grid (values listed with the last axis varying fastest).
static func _grid_value(g: Dictionary, wv: Array) -> Array:
	var axes: Array = g.axes
	var n := axes.size()
	var lo := []
	var frac := []
	for d in n:
		var axis: Array = axes[d]
		var x := clampf(wv[d], axis[0], axis[-1])
		var i := 0
		while i < axis.size() - 2 and x > axis[i + 1]:
			i += 1
		lo.append(i)
		frac.append(0.0 if axis.size() < 2 else (x - axis[i]) / (axis[i + 1] - axis[i]))
	var out := []
	out.resize(n)
	out.fill(0.0)
	for corner in 1 << n:
		var weight := 1.0
		var flat := 0
		for d in n:
			var up := (corner >> d) & 1
			weight *= frac[d] if up else 1.0 - frac[d]
			flat = flat * axes[d].size() + mini(lo[d] + up, axes[d].size() - 1)
		if weight == 0.0:
			continue
		var cms: Array = g.values[flat]
		for k in n:
			out[k] += weight * cms[k]
	return out


## Weighted Gauss-Newton on the group's grid: the weights whose
## measurements come closest to `targets` (exact when reachable), kept
## inside the measured range. A weight that hits the edge of the range is
## held there and the others carry on.
static func _solve_group(g: Dictionary, targets: Array, priority: Array, start: Array) -> Array:
	var n: int = g.ids.size()
	var wv := start.duplicate()
	var err := _group_error(g, targets, priority, wv)
	for it in 40:
		var f := _grid_value(g, wv)
		var jac := []   # jac[d][k] = d measurement k / d weight d
		for d in n:
			var probe := wv.duplicate()
			var h := 1e-3 if wv[d] + 1e-3 <= g.axes[d][-1] else -1e-3
			probe[d] += h
			var fp := _grid_value(g, probe)
			var col := []
			for k in n:
				col.append((fp[k] - f[k]) / h)
			jac.append(col)
		var free := []
		for d in n:
			free.append(true)
		var step := []
		for attempt in n + 1:
			step = _gauss_newton_step(jac, f, targets, priority, free)
			# Hold the weight pushing hardest against its limit, then
			# solve again for the others (one at a time: holding one changes
			# where the others want to go).
			var worst := -1
			for d in n:
				var at_lo: bool = wv[d] <= g.axes[d][0] + 1e-9 and step[d] < 0.0
				var at_hi: bool = wv[d] >= g.axes[d][-1] - 1e-9 and step[d] > 0.0
				if free[d] and (at_lo or at_hi) and (worst < 0 or absf(step[d]) > absf(step[worst])):
					worst = d
			if worst < 0:
				break
			free[worst] = false
		var scale := 1.0
		var improved := false
		for tries in 10:
			var trial := []
			for d in n:
				trial.append(clampf(wv[d] + scale * step[d], g.axes[d][0], g.axes[d][-1]))
			var trial_err := _group_error(g, targets, priority, trial)
			if trial_err < err:
				var gain := err - trial_err
				wv = trial
				err = trial_err
				improved = gain > 1e-10
				break
			scale *= 0.5
		if not improved:
			break
	return wv


static func _gauss_newton_step(jac: Array, f: Array, targets: Array, priority: Array, free: Array) -> Array:
	var n := f.size()
	# Normal equations (J^T P J + tiny) x = J^T P r over the free weights.
	var normal := []
	var rhs := []
	for a in n:
		var row := []
		for b in n:
			var v := 0.0
			if free[a] and free[b]:
				for k in n:
					v += jac[a][k] * priority[k] * jac[b][k]
			if a == b:
				v += 1e-6 if free[a] else 1.0
			row.append(v)
		normal.append(row)
		var r := 0.0
		if free[a]:
			for k in n:
				r += jac[a][k] * priority[k] * (targets[k] - f[k])
		rhs.append(r)
	return _linear_solve(normal, rhs)


static func _group_error(g: Dictionary, targets: Array, priority: Array, wv: Array) -> float:
	var f := _grid_value(g, wv)
	var e := 0.0
	for k in f.size():
		e += priority[k] * (f[k] - targets[k]) * (f[k] - targets[k])
	return e


## Solves sum_d jac[d][k] * x[d] = rhs[k] (jac given column by column) by
## Gaussian elimination; a singular direction gets 0.
static func _linear_solve(jac: Array, rhs: Array) -> Array:
	var n := rhs.size()
	var a := []
	for k in n:
		var row := []
		for d in n:
			row.append(jac[d][k])
		row.append(rhs[k])
		a.append(row)
	for c in n:
		var p := c
		for r in range(c + 1, n):
			if absf(a[r][c]) > absf(a[p][c]):
				p = r
		var tmp = a[c]
		a[c] = a[p]
		a[p] = tmp
		if absf(a[c][c]) < 1e-9:
			continue
		for r in range(c + 1, n):
			var f: float = a[r][c] / a[c][c]
			for k in range(c, n + 1):
				a[r][k] -= f * a[c][k]
	var x := []
	x.resize(n)
	x.fill(0.0)
	for c in range(n - 1, -1, -1):
		if absf(a[c][c]) < 1e-9:
			continue
		var acc: float = a[c][n]
		for k in range(c + 1, n):
			acc -= a[c][k] * x[k]
		x[c] = acc / a[c][c]
	return x


## Piecewise-linear value of samples [[w, cm], ...] (sorted by w) at w.
static func _sample(samples: Array, w: float) -> float:
	if w <= samples[0][0]:
		return samples[0][1]
	for i in range(1, samples.size()):
		var a: Array = samples[i - 1]
		var b: Array = samples[i]
		if w <= b[0]:
			return lerpf(a[1], b[1], (w - a[0]) / (b[0] - a[0]))
	return samples[-1][1]


## The weight in -1..1 that gives `cm`, clamped to what the keys can reach.
static func _invert(samples: Array, cm: float) -> float:
	var lo: Array = samples[0]
	var hi: Array = samples[-1]
	if cm <= lo[1]:
		return lo[0]
	if cm >= hi[1]:
		return hi[0]
	for i in range(1, samples.size()):
		var a: Array = samples[i - 1]
		var b: Array = samples[i]
		if cm <= b[1] and b[1] > a[1]:
			return lerpf(a[0], b[0], (cm - a[1]) / (b[1] - a[1]))
	return hi[0]


static func _solve_fallback(m: BodyMeasurements) -> Dictionary:
	var weights := {}
	for id in FALLBACK:
		var entry: Array = FALLBACK[id]
		var expected := float(BodyMeasurements.DEFAULTS[m.sex][id]) * m.ratio("height")
		var delta_cm := m.get_cm(id) - expected
		var w := clampf(absf(delta_cm) / float(entry[2]), 0.0, 1.0)
		weights[entry[0]] = w if delta_cm > 0.0 else 0.0
		weights[entry[1]] = w if delta_cm < 0.0 else 0.0
	return weights
