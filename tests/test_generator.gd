extends SceneTree
## Headless check: generate puzzles of every size and verify each has exactly one solution.
## Run: godot --headless --path . --script res://tests/test_generator.gd

const Gen = preload("res://scripts/puzzle_generator.gd")

func _init() -> void:
	var failures := 0
	for n in range(5, 10):
		var worst := 0
		for k in 5:
			var t0 := Time.get_ticks_msec()
			var d: Dictionary = Gen.generate(n)
			var ms := Time.get_ticks_msec() - t0
			worst = maxi(worst, ms)
			if d.is_empty():
				failures += 1
				print("FAIL n=%d: no puzzle" % n)
				continue
			var regions: Array = d["regions"]
			var sols := Gen.find_solutions(n, regions, 3)
			var ok: bool = sols.size() == 1 and sols[0] == d["solution"]
			# every yard id 0..n-1 present
			for g in n:
				if not regions.has(g):
					ok = false
			if not ok:
				failures += 1
				print("FAIL n=%d: %d solutions" % [n, sols.size()])
		print("n=%d ok, worst %d ms" % [n, worst])
	print("FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)
