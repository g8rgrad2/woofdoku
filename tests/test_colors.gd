extends SceneTree
## Checks yard colours across all shipped levels:
##  - a yard's colour must not reveal which row its dog is in
##  - colours are the same every time a level is loaded
##  - neighbouring yards rarely get look-alike colours
## Run: godot --headless --path . --script res://tests/test_colors.gd

const LevelsScript = preload("res://scripts/levels.gd")


func _init() -> void:
	var fails := 0
	var board := Board.new()
	root.add_child(board)
	var count := LevelsScript.built_count()
	var row_hits := 0     # dog in row r sits in a yard with colour #r (the old leak)
	var dogs := 0
	var row0_colors := {}  # which colour the row-0 dog's yard gets, per level
	var clash_levels := 0
	for level in range(1, count + 1):
		var d: Dictionary = LevelsScript.get_built(level)
		var n: int = d["n"]
		board.setup(n, d["regions"], d["solution"], d["givens"])
		var first: Array = board.color_of.duplicate()
		board.setup(n, d["regions"], d["solution"], d["givens"])
		if board.color_of != first:
			print("FAIL level %d: colours change between loads" % level)
			fails += 1
		for r in n:
			var g: int = d["regions"][r * n + d["solution"][r]]
			dogs += 1
			if board.color_of[g] == r:
				row_hits += 1
		var c0: int = board.color_of[d["regions"][d["solution"][0]]]
		row0_colors[c0] = row0_colors.get(c0, 0) + 1
		# Any neighbouring pair of yards with look-alike colours?
		var clash := false
		for i in n * n:
			if i % n < n - 1 and d["regions"][i] != d["regions"][i + 1]:
				clash = clash or _dist(board.yard_color(d["regions"][i]), board.yard_color(d["regions"][i + 1])) < LOOKALIKE
			if i / n < n - 1 and d["regions"][i] != d["regions"][i + n]:
				clash = clash or _dist(board.yard_color(d["regions"][i]), board.yard_color(d["regions"][i + n])) < LOOKALIKE
		if clash:
			clash_levels += 1
	var rate := float(row_hits) / dogs
	print("colour matches dog's row: %.1f%% of dogs (was 100%%; chance is ~9%%)" % (rate * 100.0))
	print("colour of the top-row dog's yard across levels: %s" % row0_colors)
	print("levels with any look-alike neighbouring yards: %d of %d" % [clash_levels, count])
	if rate > 0.2:
		print("FAIL: colours still predict rows")
		fails += 1
	if clash_levels > 0:
		print("FAIL: some levels have look-alike neighbouring yards")
		fails += 1
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


const LOOKALIKE := 0.42  # weighted RGB distance below which two yard colours look alike


static func _dist(a: Color, b: Color) -> float:
	return sqrt(2.0 * pow(a.r - b.r, 2) + 4.0 * pow(a.g - b.g, 2) + 3.0 * pow(a.b - b.b, 2))
