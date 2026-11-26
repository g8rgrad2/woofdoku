class_name LogicSolver
extends RefCounted
## Solves a Woofdoku puzzle the way a person would: only with deductions, never by
## guessing. A puzzle counts as "fair" when this solver can finish it.
##
## Deductions used (repeated until stuck):
##  1. Singles - a row, column or yard with only one possible spot gets a dog.
##  2. Groups  - if k yards fit entirely inside k rows (or columns), no other yard
##               can use those rows; the same for rows/columns vs yards and rows vs
##               columns. (k = 1 is the classic "this yard is all in one row".)
##  3. Blockers - a spot is ruled out if a dog there would leave some other row,
##               column or yard with nowhere to go.
##
## Units are numbered: 0..n-1 rows, n..2n-1 columns, 2n..3n-1 yards.
## Candidates are kept as one column bitmask per row.


class State:
	var n: int
	var reg: PackedInt32Array
	var unit: PackedInt32Array  # unit[u * n + row] = column mask of unit u's cells in that row
	var cand: PackedInt32Array
	var cols: Array[int] = []
	var done: Array[bool] = []
	var placed := 0
	var broken := false


## Returns {"solved": bool, "placed": int, "cols": Array[int]}.
static func solve(n: int, regions: Array, givens: Array, solution: Array) -> Dictionary:
	var s := _new_state(n, regions)
	for r in givens:
		_place(s, r, solution[r])
	var guard := 0
	while s.placed < n and not s.broken and guard < 2000:
		guard += 1
		if _singles(s):
			continue
		if s.broken:
			break
		if _groups(s):
			continue
		if s.broken:
			break
		if _blockers(s):
			continue
		break
	return {"solved": s.placed == n and not s.broken, "placed": s.placed, "cols": s.cols}


## Finds the next step a person could take from the current board.
## `dog_cells` are cells holding (correct) dogs; `paw_cells` are cells already marked.
## Returns {} if no step is found, otherwise one of:
##   {"kind": "dog",  "cell": i, "unit": "row" | "column" | "yard"}  - only one spot left there
##   {"kind": "paws", "cells": [i, ...], "rule": "groups" | "blockers"} - squares that can't have dogs
static func next_hint(n: int, regions: Array, dog_cells: Array, paw_cells: Dictionary) -> Dictionary:
	var s := _new_state(n, regions)
	for i in dog_cells:
		_place(s, int(i) / n, int(i) % n)
	for guard in 500:
		if s.placed >= n or s.broken:
			break
		var single := _find_single(s)
		if not single.is_empty():
			return {"kind": "dog", "cell": single[0], "unit": single[1]}
		var before := s.cand.duplicate()
		var rule := ""
		if _groups(s):
			rule = "groups"
		elif not s.broken and _blockers(s):
			rule = "blockers"
		else:
			break
		var fresh: Array[int] = []
		for r in n:
			var gone := before[r] & ~s.cand[r]
			while gone:
				var c := _lowest_bit(gone)
				gone &= gone - 1
				if not paw_cells.has(r * n + c):
					fresh.append(r * n + c)
		if not fresh.is_empty():
			return {"kind": "paws", "cells": fresh, "rule": rule}
	return {}


## Like _singles, but only reports the spot: [cell, unit name], or [] if none.
static func _find_single(s: State) -> Array:
	var n := s.n
	for u in 3 * n:
		if s.done[u]:
			continue
		var k := 0
		var fr := -1
		var fbits := 0
		for rr in n:
			var m := s.cand[rr] & s.unit[u * n + rr]
			if m:
				k += _popcount(m)
				fr = rr
				fbits = m
				if k > 1:
					break
		if k == 1:
			var unit_name := "row" if u < n else ("column" if u < 2 * n else "yard")
			return [fr * n + _lowest_bit(fbits), unit_name]
	return []


## Finds the fewest starting dogs (rows from `solution`) so the puzzle can be solved
## by logic alone. Returns the list of rows, or null if more than `max_givens` needed.
static func find_givens(n: int, regions: Array, solution: Array, max_givens: int):
	var givens: Array[int] = []
	while true:
		var res := solve(n, regions, givens, solution)
		if res["solved"]:
			return givens
		if givens.size() >= max_givens:
			return null
		# Try each row the solver couldn't fill; keep the one that unlocks the most.
		var stuck_cols: Array = res["cols"]
		var best_row := -1
		var best_score := -1
		for r in n:
			if stuck_cols[r] != -1:
				continue
			var trial: Array[int] = givens.duplicate()
			trial.append(r)
			var t := solve(n, regions, trial, solution)
			var score: int = (1000 if t["solved"] else 0) + t["placed"]
			if score > best_score:
				best_score = score
				best_row = r
		if best_row == -1:
			return null
		givens.append(best_row)
	return null


# --- State -------------------------------------------------------------------------------

static func _new_state(n: int, regions: Array) -> State:
	var s := State.new()
	s.n = n
	s.reg = PackedInt32Array(regions)
	var full := (1 << n) - 1
	s.unit.resize(3 * n * n)
	s.unit.fill(0)
	for r in n:
		s.unit[r * n + r] = full
	for c in n:
		for rr in n:
			s.unit[(n + c) * n + rr] = 1 << c
	for i in n * n:
		s.unit[(2 * n + s.reg[i]) * n + i / n] |= 1 << (i % n)
	s.cand.resize(n)
	s.cand.fill(full)
	s.cols.resize(n)
	s.cols.fill(-1)
	s.done.resize(3 * n)
	s.done.fill(false)
	return s


static func _place(s: State, r: int, c: int) -> void:
	if s.cols[r] != -1:
		return
	var n := s.n
	var g: int = s.reg[r * n + c]
	var cbit := 1 << c
	var ybase := (2 * n + g) * n
	for rr in n:
		s.cand[rr] &= ~(s.unit[ybase + rr] | cbit)
	var near := cbit | (cbit << 1) | (cbit >> 1)
	if r > 0:
		s.cand[r - 1] &= ~near
	if r < n - 1:
		s.cand[r + 1] &= ~near
	s.cand[r] = 0
	s.cols[r] = c
	s.done[r] = true
	s.done[n + c] = true
	s.done[2 * n + g] = true
	s.placed += 1


# --- Rule 1: singles -------------------------------------------------------------------------

static func _singles(s: State) -> bool:
	var n := s.n
	for u in 3 * n:
		if s.done[u]:
			continue
		var k := 0
		var fr := -1
		var fbits := 0
		for rr in n:
			var m := s.cand[rr] & s.unit[u * n + rr]
			if m:
				k += _popcount(m)
				fr = rr
				fbits = m
				if k > 1:
					break
		if k == 0:
			s.broken = true
			return false
		if k == 1:
			_place(s, fr, _lowest_bit(fbits))
			return true
	return false


# --- Rule 2: groups (k units confined to k other units) ---------------------------------------

static func _groups(s: State) -> bool:
	var n := s.n
	var changed := false
	for a_type in 3:
		for b_type in 3:
			if a_type == b_type:
				continue
			# Open units of type A, and which open B units their candidates touch.
			var a_units: Array[int] = []
			var masks: Array[int] = []
			for a in n:
				var au := a_type * n + a
				if s.done[au]:
					continue
				var bm := 0
				for b in n:
					var bu := b_type * n + b
					if s.done[bu]:
						continue
					for rr in n:
						if s.cand[rr] & s.unit[au * n + rr] & s.unit[bu * n + rr]:
							bm |= 1 << b
							break
				a_units.append(au)
				masks.append(bm)
			var m := a_units.size()
			if m <= 1:
				continue
			var total := 1 << m
			var unions := PackedInt32Array()
			unions.resize(total)
			var sizes := PackedInt32Array()
			sizes.resize(total)
			unions[0] = 0
			sizes[0] = 0
			for sub in range(1, total):
				var low := sub & -sub
				var idx := _lowest_bit(low)
				unions[sub] = unions[sub ^ low] | masks[idx]
				sizes[sub] = sizes[sub ^ low] + 1
				var k := sizes[sub]
				var uc := _popcount(unions[sub])
				if uc < k:
					s.broken = true
					return false
				if uc != k or k == m:
					continue
				# These k A-units own the k B-units: clear other cells from those B-units.
				for rr in n:
					var keep := 0
					var bits := sub
					while bits:
						var ai := _lowest_bit(bits)
						bits &= bits - 1
						keep |= s.unit[a_units[ai] * n + rr]
					var area := 0
					var bb := unions[sub]
					while bb:
						var b := _lowest_bit(bb)
						bb &= bb - 1
						area |= s.unit[(b_type * n + b) * n + rr]
					var elim := s.cand[rr] & area & ~keep
					if elim:
						s.cand[rr] &= ~elim
						changed = true
	return changed


# --- Rule 3: blockers (a dog here would leave another unit empty) ------------------------------

static func _blockers(s: State) -> bool:
	var n := s.n
	var full := (1 << n) - 1
	var changed := false
	var att := PackedInt32Array()
	att.resize(n)
	for r in n:
		var bits := s.cand[r]
		while bits:
			var c := _lowest_bit(bits)
			bits &= bits - 1
			var g: int = s.reg[r * n + c]
			var cbit := 1 << c
			var near := cbit | (cbit << 1) | (cbit >> 1)
			var ybase := (2 * n + g) * n
			for rr in n:
				var a := cbit | s.unit[ybase + rr]
				if rr == r:
					a = full
				elif rr == r - 1 or rr == r + 1:
					a |= near
				att[rr] = a
			for u in 3 * n:
				if s.done[u] or u == r or u == n + c or u == 2 * n + g:
					continue
				var all_hit := true
				var any := false
				for rr in n:
					var m := s.cand[rr] & s.unit[u * n + rr]
					if m:
						any = true
						if m & ~att[rr]:
							all_hit = false
							break
				if any and all_hit:
					s.cand[r] &= ~cbit
					changed = true
					break
	return changed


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
