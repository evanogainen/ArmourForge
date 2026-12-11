class_name BodyMeasurements
extends Resource
## Body measurements in centimetres. All UI input is converted to cm before
## it reaches this resource, so the solver only ever deals with one unit.

enum Sex { FEMALE, MALE }

signal measurements_changed

const CM_PER_INCH := 2.54

## Field id -> [label, min_cm, max_cm]. Order is the order shown in the UI.
## Shoulder width is measured across the outside of the shoulders (bideltoid).
const FIELDS := {
	"height": ["Height", 140.0, 210.0],
	"neck": ["Neck", 22.0, 50.0],
	"shoulder_width": ["Shoulder width", 36.0, 62.0],
	"chest": ["Chest / bust", 60.0, 140.0],
	"underbust": ["Underbust", 60.0, 120.0],
	"waist": ["Waist", 50.0, 130.0],
	"hips": ["Hips", 70.0, 140.0],
	"upper_arm": ["Upper arm", 20.0, 45.0],
	"forearm": ["Forearm", 16.0, 38.0],
	"wrist": ["Wrist", 9.0, 22.0],
	"thigh": ["Thigh", 40.0, 80.0],
	"calf": ["Lower leg / calf", 24.0, 50.0],
	"ankle": ["Ankle", 11.0, 30.0],
	"inseam": ["Inseam", 60.0, 95.0],
}

## The measurements of the exported MakeHuman bodies with no shape keys
## applied, as tools/blender/calibrate.py measures them. Starting here means
## the default body is the model exactly as made.
const DEFAULTS := {
	Sex.FEMALE: {
		"height": 159.1, "neck": 28.3, "shoulder_width": 45.8, "chest": 84.2,
		"underbust": 69.9, "waist": 65.2, "hips": 95.3, "upper_arm": 26.7,
		"forearm": 21.1, "wrist": 12.3, "thigh": 52.9, "calf": 34.0,
		"ankle": 17.6, "inseam": 71.9,
	},
	Sex.MALE: {
		"height": 172.9, "neck": 38.4, "shoulder_width": 52.2, "chest": 93.0,
		"underbust": 85.1, "waist": 74.6, "hips": 94.9, "upper_arm": 31.2,
		"forearm": 25.5, "wrist": 14.8, "thigh": 54.4, "calf": 36.9,
		"ankle": 21.8, "inseam": 81.1,
	},
}

@export var sex: Sex = Sex.FEMALE
@export var values: Dictionary = {}


func _init() -> void:
	reset_to_defaults()


func reset_to_defaults() -> void:
	values = DEFAULTS[sex].duplicate()
	measurements_changed.emit()


func set_sex(new_sex: Sex) -> void:
	sex = new_sex
	reset_to_defaults()


func get_cm(id: String) -> float:
	return values.get(id, DEFAULTS[sex][id])


func set_cm(id: String, cm: float) -> void:
	var limits: Array = FIELDS[id]
	values[id] = clampf(cm, limits[1], limits[2])
	measurements_changed.emit()


## Ratio of the current value to the default for this sex (1.0 = average).
func ratio(id: String) -> float:
	return get_cm(id) / DEFAULTS[sex][id]


func to_dict() -> Dictionary:
	return {"sex": Sex.keys()[sex], "measurements_cm": values.duplicate()}


## Restores what to_dict() wrote. Unknown fields are ignored and values are
## clamped to their ranges; anything missing keeps the default for the sex.
func apply_dict(d: Dictionary) -> void:
	var sex_name: String = str(d.get("sex", Sex.keys()[sex]))
	if Sex.keys().has(sex_name):
		sex = Sex.keys().find(sex_name)
	values = DEFAULTS[sex].duplicate()
	var saved: Variant = d.get("measurements_cm", {})
	if saved is Dictionary:
		for id in saved:
			if FIELDS.has(id) and (saved[id] is float or saved[id] is int):
				values[id] = clampf(saved[id], FIELDS[id][1], FIELDS[id][2])
	measurements_changed.emit()
