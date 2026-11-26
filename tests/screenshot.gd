extends SceneTree
## Opens the game and saves screenshots: menu, level select, a correct-dog pop,
## a light-bulb hint, the win card with level-up rewards, and the "out of bones" card.
## Uses a throwaway save file, so real progress is never touched.
## Run: godot --path . --script res://tests/screenshot.gd

func _init() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(2)  # let _ready() run before driving the UI
	main.save_path = "user://screenshot_test.cfg"
	main.save = ConfigFile.new()
	for lv in range(1, 23):
		main.save.set_value("level_times", str(lv), 30.0 + lv)
	main.save.set_value("progress", "highest", 22)
	main.save.set_value("settings", "auto_paws", true)
	main.board.auto_paws = true
	main.show_menu()
	await _frames(5)
	_shot("menu")

	main.show_level_select()
	await _frames(8)
	_shot("levels")

	# Level 23: place two dogs, then catch the third one mid-"pop".
	main.start_level(23)
	await _frames(10)
	main._update_item_badges()
	var board = main.board
	var n: int = board.n
	var todo: Array = []
	for r in n:
		var i: int = r * n + board.solution[r]
		if board.cells[i] == 0:
			todo.append(i)
	board._try_dog(todo[0])
	board._try_dog(todo[1])
	board._after_change(todo[1])
	await create_timer(1.0).timeout
	board._try_dog(todo[2])
	board._after_change(todo[2])
	await create_timer(0.16).timeout
	await _frames(1)
	_shot("pop")

	# Light-bulb hint.
	await create_timer(1.0).timeout
	main._on_hint()
	await create_timer(0.35).timeout
	await _frames(1)
	_shot("hint")

	# Finish the level to show the win card with rewards.
	for k in range(3, todo.size()):
		board._try_dog(todo[k])
	board._after_change(todo[-1])
	await create_timer(2.4).timeout
	await _frames(2)
	_shot("won")

	# Level 24: run out of bones.
	main.start_level(24)
	await _frames(10)
	n = board.n
	for k in 3:
		var r := k + 1
		board._try_dog(r * n + (board.solution[r] + 3) % n)
	await create_timer(2.5).timeout
	await _frames(3)
	_shot("lost")

	# Daily: finish it (with a 2-day streak already going) to show the streak rewards.
	main.save.set_value("daily", "last", Daily.shift(Daily.today(), -1))
	main.save.set_value("daily", "streak", 1)
	main.save.set_value("daily", "best", 1)
	main.show_menu()
	await _frames(5)
	_shot("menu")
	main.start_daily()
	while board.n == 0:
		await process_frame
	await _frames(3)
	n = board.n
	var dtodo: Array = []
	for r in n:
		var i: int = r * n + board.solution[r]
		if board.cells[i] == 0:
			dtodo.append(i)
	for k in dtodo.size():
		board._try_dog(dtodo[k])
	board._after_change(dtodo[-1])
	await create_timer(2.4).timeout
	await _frames(2)
	_shot("daily_won")
	main.show_menu()
	await _frames(5)
	_shot("menu_done")
	quit()


func _frames(k: int) -> void:
	for i in k:
		await process_frame
	await RenderingServer.frame_post_draw


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://tests/shot_%s.png" % name))
	print("saved ", name)
