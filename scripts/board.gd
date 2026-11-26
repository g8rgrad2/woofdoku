class_name Board
extends Control
## The interactive Woofdoku grid.
## Single tap: toggle a paw mark (a note that no dog goes there).
## Double tap: place a dog (or remove one you placed).
## Drag from a tap to paint (or erase) paw marks. Right-click (desktop) toggles a dog.
## Putting a dog in the wrong spot is a mistake; MAX_MISTAKES mistakes loses the puzzle.

signal board_changed
signal solved
signal mistake_made(count: int, cell: int)
## A correct dog landed on `cell`; `by_player` is false for revealed dogs.
signal dog_found(cell: int, by_player: bool)
signal failed

enum { EMPTY, PAW, DOG }

const MAX_MISTAKES := 3
const DOUBLE_TAP_MS := 330
const YARD_COLORS: Array[Color] = [
	Color("b8784e"), Color("8ccf7e"), Color("45a7cf"), Color("de7aa3"), Color("f1a14f"),
	Color("9585de"), Color("e9c75a"), Color("2f9a68"), Color("e9706a"), Color("74d0c6"),
	Color("8e3b6e"),
]
const CARD := Color.WHITE
const WRONG := Color(0.85, 0.12, 0.12)
const FLASH_TIME := 0.9
const POP_TIME := 0.75   # correct-dog celebration length
const GLOW_TIME := 2.6   # hint highlight length
const GOLD := Color("ffc93c")
const FLOAT_TIME := 1.1  # how long "+100" score texts float

var n := 0
var regions: Array[int] = []
var solution: Array[int] = []
var cells: Array[int] = []
var givens: Dictionary = {}
var hinted: Dictionary = {}
var auto_paws := true
var locked := false
var mistakes := 0

var _undo: Array = []
var _drag_active := false
var _drag_value := PAW
var _drag_start := -1
var _last_tap_cell := -1
var _last_tap_ms := 0
var _last_tap_prev := EMPTY
var _celebrate_t := -1.0
var _flash: Dictionary = {}  # cell -> seconds left of the "wrong spot" flash
var _pop: Dictionary = {}    # cell -> seconds since a correct dog landed
var _glow: Dictionary = {}   # cell -> seconds left of a hint highlight
var _floaters: Array = []    # floating score texts: [cell, text, colour, age]
var _tile := StyleBoxFlat.new()
var color_of: Array[int] = []  # yard id -> index into YARD_COLORS
var _card := StyleBoxFlat.new()


func setup(size_n: int, regions_in: Array, solution_in: Array, givens_in: Array = []) -> void:
	n = size_n
	regions.assign(regions_in)
	solution.assign(solution_in)
	cells.resize(n * n)
	cells.fill(EMPTY)
	givens.clear()
	for r in givens_in:
		var i: int = int(r) * n + solution[int(r)]
		givens[i] = true
		cells[i] = DOG
	hinted.clear()
	_flash.clear()
	_pop.clear()
	_glow.clear()
	_floaters.clear()
	_undo.clear()
	_last_tap_cell = -1
	locked = false
	mistakes = 0
	_celebrate_t = -1.0
	_assign_colors()
	queue_redraw()
	board_changed.emit()


## Yard ids come from the generator and match the row of each yard's dog, so using
## them directly as colour indexes would give the answer away. Instead each puzzle
## gets its own colour order, chosen so neighbouring yards look clearly different.
## The order is seeded from the layout, so a level looks the same for everyone.
func _assign_colors() -> void:
	var count := YARD_COLORS.size()
	color_of.clear()
	if n == 0:
		return
	var pairs := {}
	for i in n * n:
		var a := regions[i]
		if i % n < n - 1 and regions[i + 1] != a:
			pairs[mini(a, regions[i + 1]) * 64 + maxi(a, regions[i + 1])] = true
		if i / n < n - 1 and regions[i + n] != a:
			pairs[mini(a, regions[i + n]) * 64 + maxi(a, regions[i + n])] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = _layout_seed()
	var best_score := INF
	for attempt in 400:
		var perm: Array = range(count)
		PuzzleGenerator._shuffle(perm, rng)
		var score := 0.0
		for key in pairs:
			score += color_clash(YARD_COLORS[perm[key / 64]], YARD_COLORS[perm[key % 64]])
		if score < best_score:
			best_score = score
			color_of.assign(perm)
			if score == 0.0:
				break


## How alike two colours look (0 = clearly different). Weighted RGB distance,
## which roughly follows how sensitive eyes are to red, green and blue.
static func color_clash(a: Color, b: Color) -> float:
	var d := sqrt(2.0 * pow(a.r - b.r, 2) + 4.0 * pow(a.g - b.g, 2) + 3.0 * pow(a.b - b.b, 2))
	return pow(maxf(0.0, 0.6 - d), 2)  # only near-matches count, closest ones count most


## Stable number from the yard layout (same on every device and Godot version).
func _layout_seed() -> int:
	var h := 1469598103
	for g in regions:
		h = (h * 31 + g + 1) % 2147483647
	return h + n


func yard_color(g: int) -> Color:
	if g < color_of.size():
		return YARD_COLORS[color_of[g]]
	return YARD_COLORS[g % YARD_COLORS.size()]


func dog_count() -> int:
	return cells.count(DOG)


func can_undo() -> bool:
	return not _undo.is_empty() and not locked


func undo() -> void:
	if not can_undo():
		return
	cells.assign(_undo.pop_back())
	_last_tap_cell = -1
	Haptics.tap()
	Sfx.play("untap")
	queue_redraw()
	board_changed.emit()


func clear_board() -> void:
	if locked or n == 0:
		return
	_push_undo()
	for i in n * n:
		if not givens.has(i):
			cells[i] = EMPTY
	hinted.clear()
	queue_redraw()
	board_changed.emit()


## Reveals one correct dog. Returns true if it did.
func reveal_dog() -> bool:
	if locked or n == 0:
		return false
	var rows: Array = range(n)
	rows.shuffle()
	for r in rows:
		var i: int = r * n + solution[r]
		if cells[i] != DOG:
			_push_undo()
			cells[i] = DOG
			hinted[i] = true
			_pop[i] = 0.0
			dog_found.emit(i, false)
			Haptics.dog()
			Sfx.play("dog")
			queue_redraw()
			board_changed.emit()
			_check_win()
			return true
	return false


func dog_cells() -> Array:
	var out := []
	for i in n * n:
		if cells[i] == DOG:
			out.append(i)
	return out


func paw_cells() -> Dictionary:
	var out := {}
	for i in n * n:
		if cells[i] == PAW:
			out[i] = true
	return out


## Shows a hint from LogicSolver.next_hint: glows the cell where a dog must go,
## or marks (and glows) squares that can't have a dog.
func apply_hint(h: Dictionary) -> void:
	if h.is_empty() or locked:
		return
	if h["kind"] == "dog":
		_glow[int(h["cell"])] = GLOW_TIME
	else:
		_push_undo()
		for i in h["cells"]:
			cells[int(i)] = PAW
			_glow[int(i)] = GLOW_TIME
		board_changed.emit()
	Haptics.tap()
	Sfx.play("hint")
	queue_redraw()


func _process(delta: float) -> void:
	var redraw := false
	if _celebrate_t >= 0.0:
		_celebrate_t += delta
		redraw = true
		if _celebrate_t > 4.0:
			_celebrate_t = -1.0
	if not _flash.is_empty():
		for i in _flash.keys():
			_flash[i] -= delta
			if _flash[i] <= 0.0:
				_flash.erase(i)
		redraw = true
	if not _pop.is_empty():
		for i in _pop.keys():
			_pop[i] += delta
			if _pop[i] >= POP_TIME:
				_pop.erase(i)
		redraw = true
	if not _glow.is_empty():
		for i in _glow.keys():
			_glow[i] -= delta
			if _glow[i] <= 0.0:
				_glow.erase(i)
		redraw = true
	if not _floaters.is_empty():
		for f in _floaters:
			f[3] += delta
		_floaters = _floaters.filter(func(f): return f[3] < FLOAT_TIME)
		redraw = true
	if redraw:
		queue_redraw()


# --- Geometry ----------------------------------------------------------------------

func _pad() -> float:
	return roundf(minf(size.x, size.y) * 0.025)


func _cell_size() -> float:
	return floorf((minf(size.x, size.y) - 2.0 * _pad()) / float(maxi(n, 1)))


func _origin() -> Vector2:
	# Centered horizontally, top-aligned so the board sits right under the rules.
	var s := _cell_size() * n
	return Vector2(floorf((size.x - s) * 0.5), _pad() * 0.75 + 6.0)


func _cell_at(pos: Vector2) -> int:
	if n == 0:
		return -1
	var p := (pos - _origin()) / _cell_size()
	var c := int(floor(p.x))
	var r := int(floor(p.y))
	if r < 0 or r >= n or c < 0 or c >= n:
		return -1
	return r * n + c


# --- Input -----------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if locked or n == 0:
		return
	var mb := event as InputEventMouseButton
	if mb:
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_drag_active = false
			return
		var i := _cell_at(mb.position)
		if i < 0 or givens.has(i):
			return
		accept_event()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_on_tap(i)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_push_undo()
			_toggle_dog(i)
			_after_change(i)
		return
	var mm := event as InputEventMouseMotion
	if mm and _drag_active:
		if not (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_drag_active = false
			return
		var i := _cell_at(mm.position)
		if i < 0 or i == _drag_start or givens.has(i):
			return
		_last_tap_cell = -1  # a drag is not a double tap
		var target_from := EMPTY if _drag_value == PAW else PAW
		if cells[i] == target_from:
			cells[i] = _drag_value
			Haptics.tap()
			Sfx.play("tap" if _drag_value == PAW else "untap", 0.08)
			queue_redraw()
			board_changed.emit()


func _on_tap(i: int) -> void:
	var now := Time.get_ticks_msec()
	if i == _last_tap_cell and now - _last_tap_ms <= DOUBLE_TAP_MS:
		# Double tap: undo what the first tap did, then toggle a dog.
		# (The undo snapshot from the first tap already holds the state before both taps.)
		_last_tap_cell = -1
		_drag_active = false
		cells[i] = _last_tap_prev
		_toggle_dog(i)
		_after_change(i)
		return
	_push_undo()
	_last_tap_cell = i
	_last_tap_ms = now
	_last_tap_prev = cells[i]
	match cells[i]:
		EMPTY:
			cells[i] = PAW
			_drag_value = PAW
			_drag_active = true
		PAW:
			cells[i] = EMPTY
			_drag_value = EMPTY
			_drag_active = true
		DOG:
			pass  # a single tap leaves dogs alone; double tap removes them
	_drag_start = i
	Haptics.tap()
	Sfx.play("untap" if cells[i] == EMPTY else "tap", 0.06)
	_after_change(i)


func _toggle_dog(i: int) -> void:
	if cells[i] == DOG:
		cells[i] = EMPTY
		Haptics.tap()
		Sfx.play("untap", 0.05)
	else:
		_try_dog(i)


func _after_change(i: int) -> void:
	hinted.erase(i)
	queue_redraw()
	board_changed.emit()
	_check_win()


## Puts a dog on cell i if it belongs there; otherwise counts a mistake and
## leaves a paw mark so the player remembers the spot is wrong.
func _try_dog(i: int) -> void:
	if solution[i / n] == i % n:
		cells[i] = DOG
		_pop[i] = 0.0
		dog_found.emit(i, true)
		_glow.erase(i)
		Haptics.dog()
		Sfx.play("dog", 0.03)
		return
	cells[i] = PAW
	_flash[i] = FLASH_TIME
	mistakes += 1
	Haptics.error()
	Sfx.play("wrong")
	mistake_made.emit(mistakes, i)
	if mistakes >= MAX_MISTAKES:
		locked = true
		_drag_active = false
		failed.emit()


func _push_undo() -> void:
	_undo.append(cells.duplicate())
	if _undo.size() > 200:
		_undo.pop_front()


# --- Rules -------------------------------------------------------------------------

func _blocked_cells() -> Dictionary:
	var blocked := {}
	for i in n * n:
		if cells[i] != DOG:
			continue
		var r := i / n
		var c := i % n
		for j in n * n:
			if j == i:
				continue
			var rj := j / n
			var cj := j % n
			if rj == r or cj == c or regions[j] == regions[i] \
					or (absi(rj - r) <= 1 and absi(cj - c) <= 1):
				blocked[j] = true
	return blocked


func _check_win() -> void:
	if locked:
		return
	for r in n:
		if cells[r * n + solution[r]] != DOG:
			return
	locked = true
	_drag_active = false
	_celebrate_t = 0.0
	Haptics.win()
	get_tree().create_timer(0.22).timeout.connect(func(): Sfx.play("win"))
	solved.emit()


# --- Drawing -----------------------------------------------------------------------

func _draw() -> void:
	if n == 0:
		return
	var cs := _cell_size()
	var o := _origin()
	var pad := _pad()
	var total := cs * n
	var gap := maxf(3.0, roundf(cs * 0.08))
	var blocked := _blocked_cells() if auto_paws else {}

	# White card behind the grid.
	_card.bg_color = CARD
	_card.set_corner_radius_all(int(pad * 1.4))
	_card.shadow_color = Color(0.4, 0.25, 0.15, 0.08)
	_card.shadow_size = 6
	_card.shadow_offset = Vector2(0, 2)
	_card.anti_aliasing = true
	draw_style_box(_card, Rect2(o, Vector2(total, total)).grow(pad * 0.75))

	_tile.set_corner_radius_all(maxi(3, int(cs * 0.1)))
	_tile.anti_aliasing = true
	for i in n * n:
		var r := i / n
		var c := i % n
		var rect := Rect2(o + Vector2(c, r) * cs, Vector2(cs, cs)).grow(-gap * 0.5)
		var center := rect.get_center()
		var col: Color = yard_color(regions[i])
		var flash: float = _flash.get(i, 0.0) / FLASH_TIME
		if flash > 0.0:
			col = col.lerp(WRONG, flash * 0.85)
			center.x += sin(flash * 40.0) * cs * 0.06 * flash
		var pop_t: float = _pop.get(i, -1.0)
		if pop_t >= 0.0:
			# Tile flashes brighter as the dog lands.
			col = col.lerp(Color.WHITE, 0.45 * (1.0 - pop_t / POP_TIME))
		_tile.bg_color = col
		draw_style_box(_tile, rect)
		if _glow.has(i):
			_draw_glow(rect, _glow[i])

		match cells[i]:
			DOG:
				var bounce := 0.0
				if _celebrate_t >= 0.0:
					bounce = -absf(sin(_celebrate_t * 7.0 + float(c) * 0.7)) * cs * 0.15
				var dog_scale := 1.0
				if pop_t >= 0.0:
					dog_scale = _ease_out_back(clampf(pop_t / (POP_TIME * 0.55), 0.0, 1.0))
				_draw_dog_token(center + Vector2(0, bounce), rect.size.x * dog_scale, givens.has(i))
			PAW:
				if flash > 0.0:
					Icons.draw_dog(self, center, rect.size.x * 0.8, flash)
				Icons.draw_paw(self, center, rect.size.x * 0.5, Color(1, 1, 1, 0.95 * (1.0 - flash)))
			EMPTY:
				if blocked.has(i):
					Icons.draw_paw(self, center, rect.size.x * 0.34, Color(1, 1, 1, 0.4))

	# Bursts are drawn last so they spill over neighbouring tiles.
	for i in _pop.keys():
		var center := o + (Vector2(i % n, i / n) + Vector2(0.5, 0.5)) * cs
		_draw_burst(center, cs, _pop[i] / POP_TIME, i)

	# Floating score texts rise and fade above everything else.
	var font := get_theme_default_font()
	var fsize := int(clampf(cs * 0.42, 18.0, 44.0))
	for f in _floaters:
		var t: float = f[3] / FLOAT_TIME
		var cell: int = f[0]
		var base := o + (Vector2(cell % n, cell / n) + Vector2(0.5, 0.2)) * cs
		var p := base + Vector2(0, -cs * 0.9 * (1.0 - pow(1.0 - t, 2)))
		var alpha := 1.0 - maxf(0.0, (t - 0.55) / 0.45)
		var col: Color = f[2]
		var w := cs * 2.0
		draw_string_outline(font, p + Vector2(-w * 0.5, 0), f[1], HORIZONTAL_ALIGNMENT_CENTER, w, fsize,
				int(fsize * 0.28), Color(1, 1, 1, alpha))
		draw_string(font, p + Vector2(-w * 0.5, 0), f[1], HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(col, alpha))


## Shows floating text (like "+125") rising from a cell.
func add_floater(cell: int, text: String, col: Color) -> void:
	_floaters.append([cell, text, col, 0.0])
	queue_redraw()


## Elastic "pop" curve: 0 -> overshoots slightly past 1 -> settles at 1.
static func _ease_out_back(x: float) -> float:
	var c1 := 1.9
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3) + c1 * pow(x - 1.0, 2)


## Gold ring and sparkles flying out from a correctly placed dog. t goes 0 -> 1.
func _draw_burst(c: Vector2, cs: float, t: float, seed_cell: int) -> void:
	var fade := 1.0 - t
	var ring_r := cs * (0.35 + 0.55 * t)
	draw_arc(c, ring_r, 0, TAU, 40, Color(GOLD, 0.85 * fade), maxf(2.0, cs * 0.07 * fade), true)
	var count := 8
	for k in count:
		var a := TAU * k / count + float(seed_cell % 7) * 0.3
		var dist := cs * (0.35 + 0.9 * t)
		var p := c + Vector2.RIGHT.rotated(a) * dist
		var sz := cs * 0.13 * (1.0 - t * t)
		var col := GOLD if k % 2 == 0 else Color.WHITE
		_draw_star(p, sz, Color(col, fade), a + t * 4.0)


func _draw_star(c: Vector2, r: float, col: Color, rot: float) -> void:
	if r <= 0.3:
		return
	var pts := PackedVector2Array()
	for k in 10:
		var rr := r if k % 2 == 0 else r * 0.45
		pts.append(c + Vector2.RIGHT.rotated(rot + TAU * k / 10.0) * rr)
	draw_colored_polygon(pts, col)


## Pulsing gold outline for hint squares.
func _draw_glow(rect: Rect2, left: float) -> void:
	var pulse := 0.5 + 0.5 * sin((GLOW_TIME - left) * 9.0)
	var alpha := clampf(left / 0.5, 0.0, 1.0)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(int(rect.size.x * 0.14))
	sb.set_border_width_all(int(maxf(3.0, rect.size.x * (0.07 + 0.04 * pulse))))
	sb.border_color = Color(GOLD, alpha)
	sb.anti_aliasing = true
	draw_style_box(sb, rect.grow(rect.size.x * 0.04))


## A dog on a white badge. Starting (given) dogs get a brown ring.
func _draw_dog_token(c: Vector2, w: float, given: bool) -> void:
	var s := w * 0.95
	# Soft dog-shaped shadow so the dog stands out on any yard colour.
	Icons.draw_dog_shadow(self, c + Vector2(0, w * 0.045), s, Color(0.15, 0.08, 0.03, 0.28))
	Icons.draw_dog(self, c, s)
	if given:
		# Starting dogs get a small white paw in the corner of their square.
		Icons.draw_paw(self, c + Vector2(w * 0.34, -w * 0.34), w * 0.2, Color(1, 1, 1, 0.95))
