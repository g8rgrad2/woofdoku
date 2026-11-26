extends SceneTree
## Checks tap controls: single tap = paw mark, double tap = dog, wrong dog = mistake,
## double tap on a dog removes it, and drag paints paw marks.
## Run: godot --headless --path . --script res://tests/test_input.gd

var fails := 0


func _init() -> void:
	var board := Board.new()
	root.add_child(board)
	board.size = Vector2(600, 600)
	# 5x5 with yards = rows; solution columns 0,2,4,1,3
	var regions := []
	for r in 5:
		for c in 5:
			regions.append(r)
	board.setup(5, regions, [0, 2, 4, 1, 3], [])
	var right := 0 * 5 + 0
	var wrong := 0 * 5 + 1
	var plain := 2 * 5 + 2

	_tap(board, plain)
	_check(board.cells[plain] == Board.PAW, "single tap marks a paw")
	await create_timer(0.5).timeout
	_tap(board, plain)
	_check(board.cells[plain] == Board.EMPTY, "second single tap (slow) clears the paw")

	await create_timer(0.5).timeout
	_tap(board, right)
	_tap(board, right)
	_check(board.cells[right] == Board.DOG, "double tap on a correct spot places a dog")
	_check(board.mistakes == 0, "no mistake for a correct dog")

	await create_timer(0.5).timeout
	_tap(board, wrong)
	_tap(board, wrong)
	_check(board.cells[wrong] == Board.PAW, "double tap on a wrong spot leaves a paw mark")
	_check(board.mistakes == 1, "wrong dog counts one mistake")

	await create_timer(0.5).timeout
	_tap(board, right)
	_check(board.cells[right] == Board.DOG, "single tap leaves a dog alone")
	_tap(board, right)
	_check(board.cells[right] == Board.EMPTY, "double tap removes a dog")

	board.undo()
	_check(board.cells[right] == Board.DOG, "undo brings the dog back")

	# Drag: press on (4,0), move across row 4.
	await create_timer(0.5).timeout
	var start := 4 * 5 + 0
	_press(board, start, true)
	for c in range(1, 4):
		_move(board, 4 * 5 + c)
	_press(board, 4 * 5 + 3, false)
	var painted := true
	for c in range(0, 4):
		painted = painted and board.cells[4 * 5 + c] == Board.PAW
	_check(painted, "drag paints paw marks")

	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _pos(board: Board, i: int) -> Vector2:
	var cs := board._cell_size()
	return board._origin() + Vector2(i % 5 + 0.5, i / 5 + 0.5) * cs


func _press(board: Board, i: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = _pos(board, i)
	board._gui_input(e)


func _move(board: Board, i: int) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = _pos(board, i)
	board._gui_input(e)


func _tap(board: Board, i: int) -> void:
	_press(board, i, true)
	_press(board, i, false)


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1
