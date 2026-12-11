extends SceneTree
## Renders the collision colours: one piece cut into the body (red), one
## inside the air gap (amber), the rest fitted normally:
## godot --rendering-driver opengl3 -s res://tests/collision_screenshot.gd -- out.png [theme=scifi|fantasy] [zoom]
const Samples := preload("res://tools/make_sample_armour.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := OS.get_user_data_dir().path_join("armour_samples")
	Samples.write_all(dir)
	root.size = Vector2i(1600, 900)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	for arg in args:
		if arg.begins_with("theme="):
			main.get_node("ThemeManager").set_theme(arg.trim_prefix("theme="), false)
	var ch: Character = main.get_node("Character")
	var layer: ArmourLayer = ch.get_node("Armour")
	layer.import_piece(dir + "/chest_plate.3mf", "chest", ArmourSlots.FitType.PLATE, "front")
	var v: ArmourPiece = layer.import_piece(dir + "/vambrace.stl", "forearm_l", ArmourSlots.FitType.ENCASING, "outer")
	var near := layer.mirror_piece(v)
	var g: ArmourPiece = layer.import_piece(dir + "/greave_ascii.stl", "shin_l", ArmourSlots.FitType.ENCASING, "front")
	layer.mirror_piece(g)
	var p: ArmourPiece = layer.import_piece(dir + "/pauldron.stl", "pauldron_l", ArmourSlots.FitType.PLATE, "shoulder")
	var red := layer.mirror_piece(p)
	# Push the right pauldron into the shoulder, and squeeze the right
	# vambrace until it is inside the 3 mm gap without touching.
	red.offset -= layer.facing_vector(red) * 0.02
	layer.placement_edited(red)
	var s := near.scale_factors
	for i in 40:
		near.scale_factors = s * (1.0 - i * 0.002)
		layer.placement_edited(near)
		layer._finish_checks()
		if near.collision_state == ArmourCollision.State.NEAR:
			break
	layer._finish_checks()
	main.get_node("UI/ArmourUI").select(near)
	if "zoom" in args:
		var cam: Camera3D = main.get_node("Camera3D")
		cam.set("_distance", 1.5)
		cam.set("_target_y", 1.15)
		cam.call("_update")
	for i in 10:
		await process_frame
	for piece in layer.pieces():
		print("%s: %s (%.1f mm)" % [piece.display_name(), layer.FIT_STATE_LABELS[piece.collision_state],
				piece.body_distance * 1000.0])
	root.get_texture().get_image().save_png(args[0])
	quit()
