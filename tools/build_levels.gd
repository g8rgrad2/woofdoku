extends SceneTree
## Builds res://data/levels.json with the fixed levels 1-300.
## Every level has exactly one solution, and no two levels are the same puzzle
## (even after rotating, mirroring or recolouring).
## Run: godot --headless --path . --script res://tools/build_levels.gd

const Gen = preload("res://scripts/puzzle_generator.gd")
const LevelsScript = preload("res://scripts/levels.gd")
const Logic = preload("res://scripts/logic_solver.gd")


func _init() -> void:
	var taken := {}
	var levels: Array = []
	var t_start := Time.get_ticks_msec()
	for level in range(1, LevelsScript.BUILT_COUNT + 1):
		var d: Dictionary = LevelsScript.generate_level(level, taken)
		if d.is_empty():
			push_error("Could not build level %d" % level)
			quit(1)
			return
		var n: int = d["n"]
		if Gen.find_solutions(n, d["regions"], 2).size() != 1 or not Logic.solve(n, d["regions"], d["givens"], d["solution"])["solved"]:
			push_error("Level %d is not uniquely solvable by logic" % level)
			quit(1)
			return
		taken[d["key"]] = true
		levels.append({
			"n": n,
			"r": Gen.encode_regions(d["regions"]),
			"s": Gen.encode_regions(d["solution"]),
			"g": Gen.encode_regions(d["givens"]),
		})
		if level % 25 == 0:
			print("built level %d (%dx%d) - %ds elapsed" % [level, n, n, (Time.get_ticks_msec() - t_start) / 1000])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data"))
	var f := FileAccess.open(LevelsScript.DATA_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "levels": levels}))
	f.close()
	print("DONE: wrote %d levels" % levels.size())
	quit(0)
