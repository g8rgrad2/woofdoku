extends SceneTree
## Screenshots level 4 at whatever window size Godot was started with (--resolution WxH).
## Run: godot --path . --resolution 450x1004 --script res://tests/layout_shot.gd -- name
func _init() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	main.save_path = "user://screenshot_test.cfg"
	main.start_level(4)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var name: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "layout"
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/shot_%s.png" % name))
	print("saved ", name, " ", root.get_texture().get_size())
	quit()
