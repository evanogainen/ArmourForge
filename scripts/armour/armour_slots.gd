class_name ArmourSlots
extends RefCounted
## The places on the body that armour can be attached to.
##
## Each slot picks a region of the body mesh by skin weights (the vertices
## whose strongest bone is in `bones`), optionally cut to a stretch of a limb
## (`t`, measured from joint `seg[0]` (0) to joint `seg[1]` (1)). Bone names are
## from MPFB's "game engine" rig. "_X" is replaced by _l or _r for paired slots.
##
## axis: "segment" means the slot's up direction runs along the limb from
## seg[1] back to seg[0] (so armour modelled upright lines up with the limb),
## "up" means world up.
## proj: how fitting measures distance from the body: "cyl" around the slot
## axis (limbs, torso) or "sphere" from the region centre (head, joints).
## side: for plates, which way the plate faces: front, back, outer, top,
## shoulder (outer and up).

enum FitType { PLATE, ENCASING }

const FIT_LABELS := ["Plate", "Encasing"]
const SIDES := {
	"front": Vector3(0, 0, 1), "back": Vector3(0, 0, -1), "outer": Vector3(1, 0, 0),
	"top": Vector3(0, 1, 0), "shoulder": Vector3(0.7, 0.7, 0),
}

const BASE := {
	"helmet": {"label": "Helmet", "bones": ["head"], "axis": "up", "proj": "sphere",
			"type": FitType.ENCASING, "side": "front"},
	"gorget": {"label": "Gorget (neck)", "bones": ["neck_01"], "axis": "up", "proj": "cyl",
			"type": FitType.ENCASING, "side": "front"},
	"cuirass": {"label": "Torso: cuirass (all round)", "bones": ["spine_02", "spine_03"],
			"axis": "up", "proj": "cyl", "type": FitType.ENCASING, "side": "front"},
	"chest": {"label": "Torso: chest plate", "bones": ["spine_02", "spine_03"], "axis": "up",
			"proj": "cyl", "type": FitType.PLATE, "side": "front"},
	"back": {"label": "Torso: back plate", "bones": ["spine_02", "spine_03"], "axis": "up",
			"proj": "cyl", "type": FitType.PLATE, "side": "back"},
	"abdomen": {"label": "Torso: abdomen", "bones": ["spine_01"], "axis": "up", "proj": "cyl",
			"type": FitType.PLATE, "side": "front"},
	"lower_back": {"label": "Torso: lower back", "bones": ["spine_01"], "axis": "up",
			"proj": "cyl", "type": FitType.PLATE, "side": "back"},
	"hips": {"label": "Torso: hips / faulds", "bones": ["pelvis"], "axis": "up", "proj": "cyl",
			"type": FitType.ENCASING, "side": "front"},
}

const PAIRED := {
	"pauldron": {"label": "Shoulder (pauldron)", "bones": ["clavicle_X", "upperarm_X"],
			"axis": "segment", "seg": ["upperarm_X", "lowerarm_X"], "t": [-1.0, 0.3],
			"proj": "sphere", "type": FitType.PLATE, "side": "shoulder"},
	"upper_arm": {"label": "Upper arm (rerebrace)", "bones": ["upperarm_X"], "axis": "segment",
			"seg": ["upperarm_X", "lowerarm_X"], "t": [0.25, 1.1], "proj": "cyl",
			"type": FitType.ENCASING, "side": "outer"},
	"elbow": {"label": "Elbow (couter)", "bones": ["upperarm_X", "lowerarm_X"],
			"axis": "segment", "seg": ["upperarm_X", "hand_X"], "t": [0.42, 0.64],
			"proj": "sphere", "type": FitType.PLATE, "side": "back"},
	"forearm": {"label": "Forearm (vambrace)", "bones": ["lowerarm_X"], "axis": "segment",
			"seg": ["lowerarm_X", "hand_X"], "proj": "cyl", "type": FitType.ENCASING,
			"side": "outer"},
	"hand": {"label": "Hand (gauntlet)", "bones": ["hand_X", "index_01_X", "index_02_X",
			"index_03_X", "middle_01_X", "middle_02_X", "middle_03_X", "pinky_01_X",
			"pinky_02_X", "pinky_03_X", "ring_01_X", "ring_02_X", "ring_03_X", "thumb_01_X",
			"thumb_02_X", "thumb_03_X"], "axis": "segment", "seg": ["hand_X", "middle_02_X"],
			"proj": "cyl", "type": FitType.ENCASING, "side": "outer"},
	"thigh": {"label": "Thigh (cuisse)", "bones": ["thigh_X"], "axis": "segment",
			"seg": ["thigh_X", "calf_X"], "t": [0.12, 1.05], "proj": "cyl",
			"type": FitType.ENCASING, "side": "front"},
	"knee": {"label": "Knee (poleyn)", "bones": ["thigh_X", "calf_X"], "axis": "segment",
			"seg": ["thigh_X", "foot_X"], "t": [0.4, 0.6], "proj": "sphere",
			"type": FitType.PLATE, "side": "front"},
	"shin": {"label": "Lower leg (greave)", "bones": ["calf_X"], "axis": "segment",
			"seg": ["calf_X", "foot_X"], "proj": "cyl", "type": FitType.ENCASING,
			"side": "front"},
	"foot": {"label": "Foot (sabaton)", "bones": ["foot_X", "ball_X"], "axis": "up",
			"proj": "sphere", "type": FitType.PLATE, "side": "top"},
}


## All slots: id -> definition, with left/right versions of paired slots.
static func all() -> Dictionary:
	var out := {}
	for id in BASE:
		out[id] = BASE[id].duplicate(true)
		out[id].mirror_of = ""
	for id in PAIRED:
		for side in [["l", "Left"], ["r", "Right"]]:
			var d: Dictionary = PAIRED[id].duplicate(true)
			d.label = "%s %s" % [side[1], d.label.substr(0, 1).to_lower() + d.label.substr(1)]
			d.bones = d.bones.map(func(b: String) -> String: return b.replace("_X", "_" + side[0]))
			if d.has("seg"):
				d.seg = d.seg.map(func(b: String) -> String: return b.replace("_X", "_" + side[0]))
			# The character faces +Z, so its left side is +X.
			d.outer_sign = 1.0 if side[0] == "l" else -1.0
			d.mirror_of = "%s_%s" % [id, "r" if side[0] == "l" else "l"]
			out["%s_%s" % [id, side[0]]] = d
	return out


static func side_vector(slot: Dictionary, side: String) -> Vector3:
	var v: Vector3 = SIDES.get(side, Vector3.FORWARD)
	v.x *= slot.get("outer_sign", 1.0)
	return v.normalized()
