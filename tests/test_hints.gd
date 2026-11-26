extends SceneTree
## Plays levels using only light-bulb hints and checks that:
##  - every hint is correct (dog hints point at real answers; marked squares never hide a dog)
##  - following hints alone always finishes the puzzle.
## Run: godot --headless --path . --script res://tests/test_hints.gd

const LevelsScript = preload("res://scripts/levels.gd")
const Logic = preload("res://scripts/logic_solver.gd")


func _init() -> void:
	var fails := 0
	var total_hints := 0
	var levels := [1, 2, 5, 10]
	for lv in range(15, 301, 15):
		levels.append(lv)
	for level in levels:
		var d: Dictionary = LevelsScript.get_built(level)
		var n: int = d["n"]
		var sol: Array = d["solution"]
		var dogs: Array = []
		for r in d["givens"]:
			dogs.append(int(r) * n + sol[int(r)])
		var paws := {}
		var steps := 0
		while dogs.size() < n and steps < 500:
			steps += 1
			var h: Dictionary = Logic.next_hint(n, d["regions"], dogs, paws)
			if h.is_empty():
				print("FAIL level %d: hints ran out with %d/%d dogs" % [level, dogs.size(), n])
				fails += 1
				break
			if h["kind"] == "dog":
				var i: int = h["cell"]
				if sol[i / n] != i % n:
					print("FAIL level %d: dog hint on a wrong square" % level)
					fails += 1
					break
				dogs.append(i)
			else:
				for i in h["cells"]:
					if sol[int(i) / n] == int(i) % n:
						print("FAIL level %d: hint marked a square that has a dog" % level)
						fails += 1
					paws[int(i)] = true
		total_hints += steps
	print("levels checked: %d, hints used in total: %d" % [levels.size(), total_hints])
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
