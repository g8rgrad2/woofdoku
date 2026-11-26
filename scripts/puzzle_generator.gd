class_name PuzzleGenerator
extends RefCounted
## Generates Woofdoku puzzles: an n x n grid split into n connected "yards".
## The puzzle has exactly one solution where every row, column and yard holds
## one dog, and no two dogs touch (including diagonally).
## Pass a seeded RandomNumberGenerator to get the same puzzle every time.

const DIRS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIGITS := "0123456789abcdefghijklmnopqrstuvwxyz"


## Most starting dogs a puzzle may hand out before we try a different puzzle.
const MAX_GIVENS := 3


## Returns {"regions": Array[int] (size n*n, yard id per cell),
##          "solution": Array[int] (dog column for each row),
##          "givens": Array[int] (rows whose dog is placed at the start)}
## Every puzzle can be finished by logic alone (no guessing) from its givens.
static func generate(n: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	for attempt in 500:
		var sol := _random_solution(n, rng)
		if sol.is_empty():
			continue
		var regions := _grow_regions(n, sol, rng)
		if not _make_unique(n, regions, sol, rng):
			continue
		var givens = LogicSolver.find_givens(n, regions, sol, MAX_GIVENS)
		if givens != null:
			return {"regions": regions, "solution": sol, "givens": givens}
	push_error("Failed to generate a %dx%d puzzle" % [n, n])
	return {}


## Finds up to `limit` solutions for the given yard layout.
static func find_solutions(n: int, regions: Array, limit: int) -> Array:
	var out: Array = []
	var reg := PackedInt32Array(regions)
	# regmask[g * n + r] = bitmask of the columns in row r that belong to yard g.
	var regmask := PackedInt32Array()
	regmask.resize(n * n)
	regmask.fill(0)
	for i in n * n:
		regmask[reg[i] * n + i / n] |= 1 << (i % n)
	var cand := PackedInt32Array()
	cand.resize(n)
	cand.fill((1 << n) - 1)
	var cols: Array[int] = []
	cols.resize(n)
	cols.fill(-1)
	var s := {"n": n, "reg": reg, "regmask": regmask, "cols": cols, "out": out, "limit": limit}
	_solve(s, cand, 0, 0, 0, 0)
	return out


## Constraint search: candidates are kept as one column bitmask per row. At each
## step it branches on the row or yard with the fewest remaining spots, and gives
## up early when any row, column or yard has no spot left.
static func _solve(s: Dictionary, cand: PackedInt32Array, row_done: int, reg_done: int,
		col_done: int, depth: int) -> void:
	var n: int = s["n"]
	var out: Array = s["out"]
	if depth == n:
		out.append((s["cols"] as Array[int]).duplicate())
		return
	var regmask: PackedInt32Array = s["regmask"]
	var best := 1 << 30
	var best_row := -1
	var best_reg := -1
	var col_union := 0
	for r in n:
		if row_done & (1 << r):
			continue
		var k := _popcount(cand[r])
		if k == 0:
			return
		col_union |= cand[r]
		if k < best:
			best = k
			best_row = r
	var free_cols := ((1 << n) - 1) & ~col_done
	if (col_union & free_cols) != free_cols:
		return
	for g in n:
		if reg_done & (1 << g):
			continue
		var k := 0
		for r in n:
			if not (row_done & (1 << r)):
				k += _popcount(cand[r] & regmask[g * n + r])
		if k == 0:
			return
		if k < best:
			best = k
			best_reg = g
	if best_reg >= 0:
		for r in n:
			if row_done & (1 << r):
				continue
			var bits := cand[r] & regmask[best_reg * n + r]
			while bits:
				var c := _lowest_bit(bits)
				bits &= bits - 1
				_place(s, cand, row_done, reg_done, col_done, depth, r, c)
				if out.size() >= s["limit"]:
					return
	else:
		var bits := cand[best_row]
		while bits:
			var c := _lowest_bit(bits)
			bits &= bits - 1
			_place(s, cand, row_done, reg_done, col_done, depth, best_row, c)
			if out.size() >= s["limit"]:
				return


static func _place(s: Dictionary, cand: PackedInt32Array, row_done: int, reg_done: int,
		col_done: int, depth: int, r: int, c: int) -> void:
	var n: int = s["n"]
	var regmask: PackedInt32Array = s["regmask"]
	var g: int = (s["reg"] as PackedInt32Array)[r * n + c]
	var cbit := 1 << c
	var nc := cand.duplicate()
	for rr in n:
		nc[rr] &= ~(regmask[g * n + rr] | cbit)
	var near := cbit | (cbit << 1) | (cbit >> 1)
	if r > 0:
		nc[r - 1] &= ~near
	if r < n - 1:
		nc[r + 1] &= ~near
	nc[r] = 0
	var cols: Array[int] = s["cols"]
	cols[r] = c
	_solve(s, nc, row_done | (1 << r), reg_done | (1 << g), col_done | cbit, depth + 1)
	cols[r] = -1


static func _popcount(x: int) -> int:
	var k := 0
	while x:
		x &= x - 1
		k += 1
	return k


static func _lowest_bit(x: int) -> int:
	var i := 0
	while not (x & 1):
		x >>= 1
		i += 1
	return i


# --- Random valid dog placement ------------------------------------------------

static func _random_solution(n: int, rng: RandomNumberGenerator) -> Array[int]:
	var cols: Array[int] = []
	cols.resize(n)
	var used: Array[bool] = []
	used.resize(n)
	used.fill(false)
	if _place_row(0, n, cols, used, rng):
		return cols
	return [] as Array[int]


static func _place_row(r: int, n: int, cols: Array[int], used: Array[bool], rng: RandomNumberGenerator) -> bool:
	if r == n:
		return true
	var order: Array = range(n)
	_shuffle(order, rng)
	for c in order:
		if used[c]:
			continue
		if r > 0 and absi(cols[r - 1] - c) <= 1:
			continue
		cols[r] = c
		used[c] = true
		if _place_row(r + 1, n, cols, used, rng):
			return true
		used[c] = false
	return false


# --- Yard growth -----------------------------------------------------------------

static func _grow_regions(n: int, sol: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var regions: Array[int] = []
	regions.resize(n * n)
	regions.fill(-1)
	for r in n:
		regions[r * n + sol[r]] = r
	var remaining := n * n - n
	while remaining > 0:
		var frontier: Array[int] = []
		for i in n * n:
			if regions[i] != -1:
				continue
			for nb in _neighbors(n, i):
				if regions[nb] != -1:
					frontier.append(i)
					break
		var cell: int = frontier[rng.randi() % frontier.size()]
		var options: Array[int] = []
		for nb in _neighbors(n, cell):
			if regions[nb] != -1:
				options.append(regions[nb])
		regions[cell] = options[rng.randi() % options.size()]
		remaining -= 1
	return regions


## Repeatedly breaks alternative solutions by moving one of their dog cells
## into a neighbouring yard, until only the intended solution remains.
static func _make_unique(n: int, regions: Array[int], sol: Array[int], rng: RandomNumberGenerator) -> bool:
	for iter in 60:
		var sols := find_solutions(n, regions, 2)
		if sols.size() == 1:
			return true
		if sols.is_empty():
			return false
		var alt: Array = sols[0] if sols[0] != sol else sols[1]
		var rows: Array = range(n)
		_shuffle(rows, rng)
		var moved := false
		for r in rows:
			var c: int = alt[r]
			if c == sol[r]:
				continue
			var idx: int = r * n + c
			var a: int = regions[idx]
			var targets: Array[int] = []
			for nb in _neighbors(n, idx):
				if regions[nb] != a and not targets.has(regions[nb]):
					targets.append(regions[nb])
			if targets.is_empty() or not _connected_without(n, regions, a, idx):
				continue
			regions[idx] = targets[rng.randi() % targets.size()]
			moved = true
			break
		if not moved:
			return false
	return false


static func _connected_without(n: int, regions: Array[int], a: int, removed: int) -> bool:
	var cells: Array[int] = []
	for i in n * n:
		if regions[i] == a and i != removed:
			cells.append(i)
	if cells.is_empty():
		return false
	var seen := {cells[0]: true}
	var stack: Array[int] = [cells[0]]
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		for nb in _neighbors(n, cur):
			if nb != removed and regions[nb] == a and not seen.has(nb):
				seen[nb] = true
				stack.append(nb)
	return seen.size() == cells.size()


static func _neighbors(n: int, i: int) -> Array[int]:
	var out: Array[int] = []
	var r := i / n
	var c := i % n
	for d in DIRS4:
		var nr := r + d.y
		var nc := c + d.x
		if nr >= 0 and nr < n and nc >= 0 and nc < n:
			out.append(nr * n + nc)
	return out


## Deterministic Fisher-Yates shuffle (Array.shuffle() uses the global RNG).
static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# --- Encoding & symmetry ---------------------------------------------------------------

## Encodes a yard layout as one character per cell.
static func encode_regions(regions: Array) -> String:
	var s := ""
	for g in regions:
		s += DIGITS[int(g)]
	return s


static func decode_regions(s: String) -> Array[int]:
	var out: Array[int] = []
	for i in s.length():
		out.append(DIGITS.find(s[i]))
	return out


## A key that is identical for layouts that match after rotating, mirroring
## or renaming yards. Used to make sure no two levels are the same puzzle.
static func canonical_key(n: int, regions: Array) -> String:
	var best := ""
	for t in 8:
		var remap := {}
		var s := ""
		for r in n:
			for c in n:
				var rr := r
				var cc := c
				if t & 1:
					cc = n - 1 - cc
				if t & 2:
					rr = n - 1 - rr
				if t & 4:
					var tmp := rr
					rr = cc
					cc = tmp
				var g: int = regions[rr * n + cc]
				if not remap.has(g):
					remap[g] = remap.size()
				s += DIGITS[remap[g]]
		if best == "" or s < best:
			best = s
	return best
