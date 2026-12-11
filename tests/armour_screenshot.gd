extends SceneTree
## Renders the creator wearing the sample armour:
## godot --rendering-driver opengl3 -s res://tests/armour_screenshot.gd -- out.png [side] [male] [theme=scifi|fantasy] [dialog] [report] [realign] [project] [scale=<percent>]
##     [size=WxH] [ui=<auto scale, as on a high-DPI screen>] [uisize=<UI size choice>]
const Samples := preload("res://tools/make_sample_armour.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := OS.get_user_data_dir().path_join("armour_samples")
	Samples.write_all(dir)
	root.size = Vector2i(1600, 900)
	for arg in args:
		if arg.begins_with("size="):
			var wh: PackedStringArray = arg.trim_prefix("size=").split("x")
			root.size = Vector2i(wh[0].to_int(), wh[1].to_int())
			DisplayServer.window_set_size(root.size)
			for i in 3:
				await process_frame
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	for arg in args:
		if arg.begins_with("theme="):
			main.get_node("ThemeManager").set_theme(arg.trim_prefix("theme="), false)
	var scaler: UiScale = main.get_node("UiScale")
	for arg in args:
		if arg.begins_with("ui="):
			scaler.auto_scale = arg.trim_prefix("ui=").to_float()
			scaler.apply()
		elif arg.begins_with("uisize="):
			scaler.set_user_scale(arg.trim_prefix("uisize=").to_float(), false)
	var ch: Character = main.get_node("Character")
	if "male" in args:
		ch.measurements.set_sex(BodyMeasurements.Sex.MALE)
		await process_frame
	var layer: ArmourLayer = ch.get_node("Armour")
	layer.import_piece(dir + "/helmet.obj", "helmet", ArmourSlots.FitType.ENCASING, "front")
	layer.import_piece(dir + "/chest_plate.3mf", "chest", ArmourSlots.FitType.PLATE, "front")
	var v: ArmourPiece = layer.import_piece(dir + "/vambrace.stl", "forearm_l", ArmourSlots.FitType.ENCASING, "outer")
	layer.mirror_piece(v)
	var g: ArmourPiece = layer.import_piece(dir + "/greave_ascii.stl", "shin_l", ArmourSlots.FitType.ENCASING, "front")
	layer.mirror_piece(g)
	var p: ArmourPiece = layer.import_piece(dir + "/pauldron.stl", "pauldron_l", ArmourSlots.FitType.PLATE, "shoulder")
	layer.mirror_piece(p)
	layer.import_piece(dir + "/vambrace.stl", "upper_arm_r", ArmourSlots.FitType.ENCASING, "outer")
	var cam: Camera3D = main.get_node("Camera3D")
	if "side" in args:
		cam.set("_yaw", 1.0)
		cam.call("_update")
	if "project" in args:  # save and reopen, so the top bar shows the project
		var menu: ProjectMenu = main.get_node("ProjectMenu")
		var path := dir.path_join("sample_knight.armourforge")
		menu.save_to(path)
		menu.open_from(path)
	for arg in args:  # select the last piece and type a scale into its box
		if arg.begins_with("scale="):
			var ui = main.get_node("UI/ArmourUI")
			ui.select(layer.pieces()[-1])
			ui._scale_uniform.value = arg.trim_prefix("scale=").to_float()
	if "dialog" in args:
		main.get_node("UI/ArmourUI").open_add_dialog()
	if "report" in args:
		main.get_node("UI/ArmourUI").open_report_dialog()
	if "realign" in args:
		main.get_node("UI/ArmourUI").select(layer.pieces()[0])
		main.get_node("UI/ArmourUI").open_realign_dialog()
	for i in 10:
		await process_frame
	for arg in args:  # scroll the panel down to the scale boxes
		if arg.begins_with("scale="):
			var ui = main.get_node("UI/ArmourUI")
			for sc in ui.find_children("*", "ScrollContainer", true, false):
				sc.ensure_control_visible(ui._scale_axes[0])
			for i in 3:
				await process_frame
	root.get_texture().get_image().save_png(args[0])
	quit()
