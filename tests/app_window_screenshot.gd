extends SceneTree
## Starts the app as it runs for real (window sizing and auto UI scale from
## the screen) and saves a PNG: godot --rendering-driver opengl3 -s res://tests/app_window_screenshot.gd -- out.png
## Under Xvfb, pick the screen with xvfb-run -s "-screen 0 2560x1440x24".

func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	change_scene_to_file("res://scenes/main.tscn")
	for i in 20:
		await process_frame
	var s: UiScale = current_scene.get_node("UiScale")
	print("screen %s window %s auto %.2f effective %.2f min %s" % [DisplayServer.screen_get_size(),
			root.size, s.auto_scale, s.effective, root.min_size])
	root.get_texture().get_image().save_png(out)
	quit()
