class_name BodyMeasurements
extends Resource
## Body measurements in centimetres. All UI input is converted to cm before
## it reaches this resource, so the solver only ever deals with one unit.

enum Sex { FEMALE, MALE }

signal measurements_changed

const CM_PER_INCH := 2.54

## Field id -> [label, min_cm, max_cm]. Order is the order shown in the UI.
const FIELDS := {
	"height": ["Height", 140.0, 210.0],
	"neck": ["Neck", 28.0, 50.0],
	"shoulder_width": ["Shoulder width", 32.0, 55.0],
	"chest": ["Chest / bust", 70.0, 140.0],
	"underbust": ["Underbust", 60.0, 120.0],
	"waist": ["Waist", 55.0, 130.0],
	"hips": ["Hips", 70.0, 140.0],
	"upper_arm": ["Upper arm", 20.0, 45.0],
	"thigh": ["Thigh", 40.0, 80.0],
	"inseam": ["Inseam", 60.0, 95.0],
}

## Rough adult medians, used as the starting point for each sex.
const DEFAULTS := {
	Sex.FEMALE: {
		"height": 163.0, "neck": 33.0, "shoulder_width": 37.0, "chest": 92.0,
		"underbust": 76.0, "waist": 76.0, "hips": 100.0, "upper_arm": 29.0,
		"thigh": 56.0, "inseam": 75.0,
	},
	Sex.MALE: {
		"height": 176.0, "neck": 39.0, "shoulder_width": 43.0, "chest": 100.0,
		"underbust": 90.0, "waist": 88.0, "hips": 100.0, "upper_arm": 32.0,
		"thigh": 56.0, "inseam": 81.0,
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
