class_name BodySolver
extends RefCounted
## Turns body measurements into blend-shape weights for a MakeHuman/MPFB
## export.
##
## Each measurement drives a pair of shape keys (one that grows it and one
## that shrinks it) from MakeHuman's "measure" modifiers. CALIBRATION holds how
## many centimetres a weight of 1.0 adds or removes on the default body. These
## numbers are placeholders until tools/calibrate_body.gd measures the real
## exported mesh. Height is applied as a uniform scale, not a shape key.

## measurement id -> [increase key, decrease key, cm change at weight 1.0]
const CALIBRATION := {
	"neck": ["measure-neck-circ-incr", "measure-neck-circ-decr", 8.0],
	"shoulder_width": ["measure-shoulder-dist-incr", "measure-shoulder-dist-decr", 8.0],
	"chest": ["measure-bust-circ-incr", "measure-bust-circ-decr", 20.0],
	"underbust": ["measure-underbust-circ-incr", "measure-underbust-circ-decr", 18.0],
	"waist": ["measure-waist-circ-incr", "measure-waist-circ-decr", 25.0],
	"hips": ["measure-hips-circ-incr", "measure-hips-circ-decr", 22.0],
	"upper_arm": ["measure-upperarm-circ-incr", "measure-upperarm-circ-decr", 8.0],
	"thigh": ["measure-thigh-circ-incr", "measure-thigh-circ-decr", 14.0],
	"inseam": ["measure-upperleg-height-incr", "measure-upperleg-height-decr", 10.0],
}


## Returns {shape key name: weight 0..1}.
static func solve(m: BodyMeasurements) -> Dictionary:
	var weights := {}
	for id in CALIBRATION:
		var entry: Array = CALIBRATION[id]
		# Circumferences and lengths scale with height, so compare against the
		# default proportion at the current height.
		var expected := float(BodyMeasurements.DEFAULTS[m.sex][id]) * m.ratio("height")
		var delta_cm := m.get_cm(id) - expected
		var w := clampf(absf(delta_cm) / float(entry[2]), 0.0, 1.0)
		weights[entry[0]] = w if delta_cm > 0.0 else 0.0
		weights[entry[1]] = w if delta_cm < 0.0 else 0.0
	return weights


static func height_scale(m: BodyMeasurements) -> float:
	return m.ratio("height")
