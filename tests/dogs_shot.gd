extends SceneTree
## Screenshot of level 185 (11x11, all 11 yard colours, one starting dog) with every
## dog placed, to check dogs read well on every colour.
## Run: godot --path . --script res://tests/dogs_shot.gd
func _init() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	main.save_path = "user://screenshot_test.cfg"
	main.start_level(185)
	for i in 10:
		await process_frame
	var b = main.board
	for r in b.n:
		b.cells[r * b.n + b.solution[r]] = 2
	b.queue_redraw()
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/shot_dogs.png"))
	print("saved dogs")
	quit()
