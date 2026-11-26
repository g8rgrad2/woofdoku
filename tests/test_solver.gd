extends SceneTree
## Cross-checks the fast solver against a simple brute-force solver on random
## (usually multi-solution) yard layouts, then times generation for large grids.
## Run: godot --headless --path . --script res://tests/test_solver.gd

const Gen = preload("res://scripts/puzzle_generator.gd")


func _init() -> void:
	var fails := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for trial in 300:
		var n := rng.randi_range(4, 8)
		var sol := Gen._random_solution(n, rng)
		var regions := Gen._grow_regions(n, sol, rng)
		var fast := Gen.find_solutions(n, regions, 100000)
		var slow: Array = []
		_brute(0, n, regions, [], slow)
		fast.sort()
		slow.sort()
		if fast != slow:
			fails += 1
			print("MISMATCH n=%d fast=%d slow=%d" % [n, fast.size(), slow.size()])
	print("solver cross-check done, mismatches: %d" % fails)
	for n in [10, 11]:
		var total := 0
		var worst := 0
		for k in 6:
			var r2 := RandomNumberGenerator.new()
			r2.seed = 1000 + k
			var t0 := Time.get_ticks_msec()
			var d: Dictionary = Gen.generate(n, r2)
			var ms := Time.get_ticks_msec() - t0
			total += ms
			worst = maxi(worst, ms)
			if d.is_empty() or Gen.find_solutions(n, d["regions"], 2).size() != 1:
				fails += 1
				print("FAIL generate n=%d" % n)
		print("n=%d avg %d ms, worst %d ms" % [n, total / 6, worst])
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _brute(r: int, n: int, regions: Array, cols: Array, out: Array) -> void:
	if r == n:
		out.append(cols.duplicate())
		return
	for c in n:
		if cols.has(c):
			continue
		if r > 0 and absi(cols[r - 1] - c) <= 1:
			continue
		var g: int = regions[r * n + c]
		var clash := false
		for rr in r:
			if regions[rr * n + cols[rr]] == g:
				clash = true
		if clash:
			continue
		cols.append(c)
		_brute(r + 1, n, regions, cols, out)
		cols.pop_back()
