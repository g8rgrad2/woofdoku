extends SceneTree
## Verifies the shipped level file and endless-level determinism.
## Run: godot --headless --path . --script res://tests/test_levels.gd

const Gen = preload("res://scripts/puzzle_generator.gd")
const LevelsScript = preload("res://scripts/levels.gd")
const Logic = preload("res://scripts/logic_solver.gd")


func _init() -> void:
	var fails := 0
	LevelsScript.load_built()
	var count := LevelsScript.built_count()
	if count != 300:
		print("FAIL: expected 300 built levels, got %d" % count)
		fails += 1
	var keys := {}
	var sizes := {}
	var givens_hist := {}
	for level in range(1, count + 1):
		var d: Dictionary = LevelsScript.get_built(level)
		var n: int = d["n"]
		sizes[n] = sizes.get(n, 0) + 1
		if n != LevelsScript.size_for(level):
			print("FAIL: level %d is %dx%d, expected %d" % [level, n, n, LevelsScript.size_for(level)])
			fails += 1
		var sols := Gen.find_solutions(n, d["regions"], 2)
		if sols.size() != 1 or sols[0] != d["solution"]:
			print("FAIL: level %d does not have exactly one (matching) solution" % level)
			fails += 1
		var g: Array = d["givens"]
		givens_hist[g.size()] = givens_hist.get(g.size(), 0) + 1
		if not Logic.solve(n, d["regions"], g, d["solution"])["solved"]:
			print("FAIL: level %d needs guessing" % level)
			fails += 1
		var key := Gen.canonical_key(n, d["regions"])
		if keys.has(key):
			print("FAIL: level %d duplicates level %d" % [level, keys[key]])
			fails += 1
		keys[key] = level
	print("sizes: ", sizes)
	print("starting dogs per level (count: levels): ", givens_hist)

	# Endless levels: same result every time, and different from shipped ones.
	var a: Dictionary = LevelsScript.generate_level(301)
	var b: Dictionary = LevelsScript.generate_level(301)
	if a["regions"] != b["regions"]:
		print("FAIL: level 301 is not deterministic")
		fails += 1
	if keys.has(a["key"]):
		print("FAIL: level 301 duplicates a shipped level")
		fails += 1
	if a["n"] != 11:
		print("FAIL: level 301 should be 11x11")
		fails += 1
	# Rebuilding a shipped level from its seed must match the file (same for all users).
	var rebuilt: Dictionary = LevelsScript.generate_level(5, {})
	if rebuilt["regions"] != LevelsScript.get_built(5)["regions"]:
		print("NOTE: level 5 in file differs from fresh seed (only expected if a dedup bump happened)")
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
