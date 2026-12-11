extends SceneTree
## Writes the shape-key weights BodySolver picks for a few bodies, so that
## tools/blender/calibrate.py --verify can measure the real meshes with them:
##   godot --headless -s res://tests/dump_solver.gd -- out.json
##   blender -b --factory-startup --python tools/blender/calibrate.py -- --verify out.json

const CASES := [
	["female waist 80", BodyMeasurements.Sex.FEMALE, {"waist": 80.0}],
	["male waist 80", BodyMeasurements.Sex.MALE, {"waist": 80.0}],
	["female mixed", BodyMeasurements.Sex.FEMALE,
		{"height": 170.0, "inseam": 78.0, "waist": 72.0, "hips": 102.0, "chest": 92.0,
		"wrist": 15.0, "forearm": 24.0, "calf": 38.0, "ankle": 21.0}],
	["male mixed", BodyMeasurements.Sex.MALE,
		{"height": 185.0, "inseam": 86.0, "waist": 86.0, "chest": 104.0, "neck": 40.0,
		"wrist": 17.5, "forearm": 29.0, "calf": 40.0, "ankle": 24.0, "upper_arm": 35.0}],
]


func _initialize() -> void:
	var out := []
	for c in CASES:
		var m := BodyMeasurements.new()
		m.set_sex(c[1])
		for id in c[2]:
			m.set_cm(id, c[2][id])
		var s := BodySolver.height_scale(m)
		out.append({"name": c[0], "sex": "male" if c[1] == BodyMeasurements.Sex.MALE else "female",
				"scale": s, "weights": BodySolver.solve(m), "check": c[2],
				"predicted": _predicted(m, c[2])})
	var args := OS.get_cmdline_user_args()
	var f := FileAccess.open(args[0] if args.size() > 0 else "user://solver.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	quit()


func _predicted(m: BodyMeasurements, ids: Dictionary) -> Dictionary:
	var out := {}
	for id in ids:
		out[id] = BodySolver.predicted_cm(m, id)
	return out
