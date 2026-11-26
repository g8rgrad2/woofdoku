extends SceneTree
## Tests score rules, daily-puzzle dates/sizes/determinism, streak rules, and the
## score + daily streak wiring inside the real game (using a throwaway save file).
## Run: godot --headless --path . --script res://tests/test_daily_score.gd

const Logic = preload("res://scripts/logic_solver.gd")

var fails := 0


func _init() -> void:
	# --- Score rules ---
	_eq(Scoring.dog_points(1), 100, "first dog = 100")
	_eq(Scoring.dog_points(2), 125, "second in a row = 125")
	_eq(Scoring.dog_points(5), 200, "combo bonus reaches +100")
	_eq(Scoring.dog_points(12), 200, "combo bonus capped at +100")
	var b := Scoring.breakdown(8, 1000, 100.0, 0, 0)
	_eq(b["finish"], 400, "finish bonus 50 per row")
	_eq(b["speed"], (192 - 100) * 4, "speed bonus vs par 192s")
	_eq(b["flawless"], 320, "perfect bonus when no mistakes/help")
	_eq(b["total"], 1000 + 400 + 368 + 320, "total adds up")
	_eq(Scoring.breakdown(8, 0, 999.0, 1, 0)["speed"], 0, "no speed bonus when slow")
	_eq(Scoring.breakdown(8, 0, 10.0, 1, 0)["flawless"], 0, "no perfect bonus after a mistake")
	_eq(Scoring.fmt(12345), "12,345", "number formatting")
	_eq(Scoring.fmt(999), "999", "small number formatting")

	# --- Dates ---
	_eq(Daily.shift("2026-03-01", -1), "2026-02-28", "day before 1 March")
	_eq(Daily.shift("2027-01-01", -1), "2026-12-31", "day before new year")
	_eq(Daily.weekday("2026-11-17"), 2, "17 Nov 2026 is a Tuesday")
	_eq(Daily.size_for("2026-11-16"), 6, "Monday is 6x6")
	_eq(Daily.size_for("2026-11-22"), 10, "Sunday is 10x10")
	_eq(Daily.pretty("2026-11-17"), "Tue, Nov 17", "pretty date")
	_eq(Daily.fmt_countdown(3725), "01:02:05", "countdown format")
	var left := Daily.seconds_until_midnight()
	_ok(left > 0 and left <= 86400, "seconds until midnight in range (%d)" % left)

	# --- Daily puzzle is fixed per date and fair ---
	var d1 := Daily.generate("2026-11-17")
	var d2 := Daily.generate("2026-11-17")
	var d3 := Daily.generate("2026-11-18")
	_ok(d1["regions"] == d2["regions"], "same date gives the same puzzle")
	_ok(d1["regions"] != d3["regions"], "next date gives a different puzzle")
	_eq(PuzzleGenerator.find_solutions(d1["n"], d1["regions"], 2).size(), 1, "daily has one solution")
	_ok(Logic.solve(d1["n"], d1["regions"], d1["givens"], d1["solution"])["solved"], "daily solvable by logic")

	# --- Streak rules ---
	var s := {}
	s = Daily.record_completion(s, "2026-11-10")
	_eq(s["streak"], 1, "first daily starts a streak")
	s = Daily.record_completion(s, "2026-11-11")
	_eq(s["streak"], 2, "next day grows the streak")
	s = Daily.record_completion(s, "2026-11-11")
	_eq(s["streak"], 2, "replaying the same day changes nothing")
	s = Daily.record_completion(s, "2026-11-13")
	_eq(s["streak"], 1, "missing a day restarts at 1")
	_eq(s["best"], 2, "best streak remembered")
	_eq(Daily.current_streak({"last": "2026-11-16", "streak": 4}, "2026-11-17"), 4, "streak alive if last was yesterday")
	_eq(Daily.current_streak({"last": "2026-11-15", "streak": 4}, "2026-11-17"), 0, "streak shown as 0 after a missed day")

	# --- In the real game ---
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	main.save_path = "user://daily_test.cfg"
	main.save = ConfigFile.new()
	main.start_daily()
	while main.board.n == 0:
		await process_frame
	var board = main.board
	var n: int = board.n
	_eq(main.mode, 2, "daily mode")
	_eq(n, Daily.size_for(Daily.today()), "daily size matches today")
	var todo: Array = []
	for r in n:
		var i: int = r * n + board.solution[r]
		if board.cells[i] != 2:
			todo.append(i)
	board._try_dog(todo[0])
	_eq(main.score, 100, "first correct dog scores 100")
	board._try_dog(todo[1])
	_eq(main.score, 225, "second correct dog in a row scores 125")
	var wrong: int = todo[2] + (1 if todo[2] % n < n - 1 else -1)
	board._try_dog(wrong)
	_eq(main.score, 175, "mistake costs 50")
	for k in range(2, todo.size()):
		board._try_dog(todo[k])
	board._after_change(todo[-1])
	await process_frame
	_eq(int(main.save.get_value("daily", "streak", 0)), 1, "finishing the daily starts a streak")
	_eq(str(main.save.get_value("daily", "last", "")), Daily.today(), "streak dated today")
	_ok(main.save.has_section_key("daily_scores", Daily.today()), "daily score saved")
	_eq(int(main.save.get_value("inventory", "hints", 0)), main.START_HINTS + 1, "daily earns +1 hint")
	_ok(main.score > 175, "end bonuses added (final %d)" % main.score)

	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _eq(got, want, what: String) -> void:
	_ok(got == want, "%s (got %s)" % [what, str(got)] if got != want else what)


func _ok(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		fails += 1
