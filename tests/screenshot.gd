extends SceneTree
## Renders the creator to a PNG: godot --rendering-driver opengl3 -s res://tests/screenshot.gd -- out.png [male] [theme=scifi|fantasy] [face] [hair=Style] [wrist=cm] [calf=cm] ...

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://screenshot.png"
	root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	for arg in args:
		if arg.begins_with("theme="):
			main.get_node("ThemeManager").set_theme(arg.trim_prefix("theme="), false)
	if "male" in args:
		main.get_node("Character").measurements.set_sex(BodyMeasurements.Sex.MALE)
	var ch: Character = main.get_node("Character")
	for arg in args:
		if "=" not in arg:
			continue
		var kv: PackedStringArray = arg.split("=", true, 1)
		if kv[0] == "hair":
			ch.appearance.set_value("hair_style", kv[1].replace("_", " "))
		elif kv[0] == "haircolor":
			ch.appearance.set_value("hair_color", kv[1].replace("_", " "))
		elif BodyMeasurements.FIELDS.has(kv[0]):
			ch.measurements.set_cm(kv[0], kv[1].to_float())
	if "face" in args:
		var a: Appearance = main.get_node("Character").appearance
		a.set_makeup("lips", Color(0.7, 0.1, 0.2), 0.9)
		a.set_makeup("eyeshadow", Color(0.4, 0.3, 0.6), 0.7)
		a.set_makeup("blush", Color(0.9, 0.4, 0.4), 0.5)
		a.set_makeup("eyeliner", Color(0.05, 0.04, 0.04), 0.9)
		# Eye level is about 93% of standing height.
		var eyes: float = ch.measurements.get_cm("height") / 100.0 * 0.93
		main.get_node("Camera3D").focus(eyes, 0.45)
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out)
	quit()
