class_name Icons
extends RefCounted
## Vector icons drawn in code (no image files). Call these from a CanvasItem's _draw().

const FUR := Color("c98a4b")
const FUR_DARK := Color("7a4a24")
const MUZZLE := Color("f3dcc0")
const NOSE := Color("2b1d14")
const OUTLINE := Color("4a3426")


static func ellipse(center: Vector2, radii: Vector2, angle := 0.0, segments := 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in segments:
		var t := TAU * k / segments
		pts.append(center + Vector2(cos(t) * radii.x, sin(t) * radii.y).rotated(angle))
	return pts


## Draws an icon by name: "back", "gear", "flame", "bone", "bulb", "undo", "dog", "paw".
static func draw(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color, bg := Color.WHITE) -> void:
	match kind:
		"back": draw_back(ci, c, s, col)
		"gear": draw_gear(ci, c, s, col, bg)
		"flame": draw_flame(ci, c, s)
		"bone": draw_bone(ci, c, s, col)
		"bulb": draw_bulb(ci, c, s)
		"undo": draw_undo(ci, c, s, col)
		"dog": draw_dog(ci, c, s)
		"paw": draw_paw(ci, c, s, col)
		"clock": draw_clock(ci, c, s, col)
		"calendar": draw_calendar(ci, c, s)


static func draw_clock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var u := s / 100.0
	ci.draw_arc(c, 36 * u, 0, TAU, 32, col, 9 * u, true)
	ci.draw_line(c, c + Vector2(0, -22) * u, col, 8 * u)
	ci.draw_line(c, c + Vector2(16, 6) * u, col, 8 * u)
	ci.draw_circle(c, 6 * u, col)


static func draw_calendar(ci: CanvasItem, c: Vector2, s: float) -> void:
	var u := s / 100.0
	var body := Rect2(c + Vector2(-38, -30) * u, Vector2(76, 70) * u)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.border_color = Color("6b4434")
	sb.set_border_width_all(int(maxf(2.0, 6 * u)))
	sb.set_corner_radius_all(int(12 * u))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, body)
	ci.draw_rect(Rect2(body.position + Vector2(3, 3) * u, Vector2(70, 18) * u), Color("e07b39"))
	for x in [-20.0, 20.0]:
		ci.draw_line(c + Vector2(x, -42) * u, c + Vector2(x, -24) * u, Color("6b4434"), 8 * u)
	for row in 2:
		for col in 3:
			ci.draw_circle(c + Vector2(-20 + col * 20, 4 + row * 18) * u, 5 * u, Color("a07d6c"))


## Dog face; `s` is the overall size. `alpha` fades it.
static func draw_dog(ci: CanvasItem, c: Vector2, s: float, alpha := 1.0) -> void:
	var u := s / 100.0
	var a := func(col: Color) -> Color: return Color(col, col.a * alpha)
	ci.draw_colored_polygon(ellipse(c + Vector2(-30, -6) * u, Vector2(14, 28) * u, 0.45), a.call(FUR_DARK))
	ci.draw_colored_polygon(ellipse(c + Vector2(30, -6) * u, Vector2(14, 28) * u, -0.45), a.call(FUR_DARK))
	ci.draw_colored_polygon(ellipse(c + Vector2(0, 2) * u, Vector2(30, 31) * u), a.call(FUR))
	ci.draw_colored_polygon(ellipse(c + Vector2(12, -6) * u, Vector2(10, 9) * u, 0.3), a.call(FUR_DARK))
	ci.draw_colored_polygon(ellipse(c + Vector2(0, 16) * u, Vector2(18, 13) * u), a.call(MUZZLE))
	var ink: Color = a.call(NOSE)
	for side in [-1.0, 1.0]:
		var e: Vector2 = c + Vector2(12 * side, -5) * u
		ci.draw_circle(e, 5 * u, ink)
		ci.draw_circle(e + Vector2(-1.5, -1.8) * u, 1.8 * u, a.call(Color.WHITE))
	ci.draw_colored_polygon(ellipse(c + Vector2(0, 9) * u, Vector2(7, 5) * u), ink)
	ci.draw_circle(c + Vector2(-2, 7.5) * u, 1.5 * u, a.call(Color(1, 1, 1, 0.6)))
	var lw := maxf(1.0, 1.6 * u)
	ci.draw_arc(c + Vector2(-5, 16) * u, 5 * u, 0.2, PI - 0.2, 10, ink, lw)
	ci.draw_arc(c + Vector2(5, 16) * u, 5 * u, 0.2, PI - 0.2, 10, ink, lw)
	ci.draw_colored_polygon(ellipse(c + Vector2(0, 24) * u, Vector2(5, 6) * u), a.call(Color("ef7a8a")))
	ci.draw_polyline(ellipse(c + Vector2(0, 2) * u, Vector2(30, 31) * u) + PackedVector2Array([c + Vector2(30, 2) * u]),
			a.call(Color(OUTLINE, 0.55)), maxf(1.0, 1.5 * u), true)


## The dog's outline (ears + head) in one flat colour, for drop shadows.
static func draw_dog_shadow(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var u := s / 100.0
	ci.draw_colored_polygon(ellipse(c + Vector2(-30, -6) * u, Vector2(15, 29) * u, 0.45), col)
	ci.draw_colored_polygon(ellipse(c + Vector2(30, -6) * u, Vector2(15, 29) * u, -0.45), col)
	ci.draw_colored_polygon(ellipse(c + Vector2(0, 2) * u, Vector2(31, 32) * u), col)


static func draw_paw(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	if col.a <= 0.01:
		return
	var u := s / 100.0
	ci.draw_colored_polygon(ellipse(c + Vector2(0, 18) * u, Vector2(26, 22) * u), col)
	ci.draw_colored_polygon(ellipse(c + Vector2(-32, -8) * u, Vector2(11, 14) * u, -0.3), col)
	ci.draw_colored_polygon(ellipse(c + Vector2(-12, -28) * u, Vector2(11, 14) * u, -0.1), col)
	ci.draw_colored_polygon(ellipse(c + Vector2(12, -28) * u, Vector2(11, 14) * u, 0.1), col)
	ci.draw_colored_polygon(ellipse(c + Vector2(32, -8) * u, Vector2(11, 14) * u, 0.3), col)


static func draw_bone(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var u := s / 100.0
	ci.draw_rect(Rect2(c + Vector2(-28, -9) * u, Vector2(56, 18) * u), col)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			ci.draw_circle(c + Vector2(30 * sx, 10 * sy) * u, 13 * u, col)


static func draw_flame(ci: CanvasItem, c: Vector2, s: float) -> void:
	var u := s / 100.0
	var outer := Color("e8553d")
	var inner := Color("f7a23b")
	ci.draw_circle(c + Vector2(0, 14) * u, 26 * u, outer)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-25, 8) * u, c + Vector2(-8, -30) * u, c + Vector2(4, -44) * u,
		c + Vector2(10, -22) * u, c + Vector2(25, 8) * u]), outer)
	ci.draw_circle(c + Vector2(0, 22) * u, 13 * u, inner)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-12, 18) * u, c + Vector2(2, -8) * u, c + Vector2(12, 18) * u]), inner)


static func draw_back(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var u := s / 100.0
	var w := 9 * u
	var tip := c + Vector2(-26, 0) * u
	var pts := [c + Vector2(26, 0) * u, c + Vector2(-4, -26) * u, c + Vector2(-4, 26) * u]
	ci.draw_line(tip, pts[0], col, w)
	ci.draw_line(tip, pts[1], col, w)
	ci.draw_line(tip, pts[2], col, w)
	ci.draw_circle(tip, w * 0.5, col)
	for p in pts:
		ci.draw_circle(p, w * 0.5, col)


static func draw_gear(ci: CanvasItem, c: Vector2, s: float, col: Color, bg: Color) -> void:
	var u := s / 100.0
	for k in 8:
		var a := TAU * k / 8.0
		var d := Vector2.RIGHT.rotated(a)
		var p := d.orthogonal()
		var base := c + d * 22 * u
		var top := c + d * 36 * u
		ci.draw_colored_polygon(PackedVector2Array([
			base - p * 9 * u, top - p * 7 * u, top + p * 7 * u, base + p * 9 * u]), col)
	ci.draw_circle(c, 27 * u, col)
	ci.draw_circle(c, 11 * u, bg)


static func draw_bulb(ci: CanvasItem, c: Vector2, s: float) -> void:
	var u := s / 100.0
	var glass := Color("f9c74f")
	ci.draw_circle(c + Vector2(0, -10) * u, 27 * u, glass)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-17, 8) * u, c + Vector2(17, 8) * u, c + Vector2(12, 24) * u, c + Vector2(-12, 24) * u]), glass)
	var metal := Color("9aa3ad")
	ci.draw_rect(Rect2(c + Vector2(-12, 24) * u, Vector2(24, 7) * u), metal)
	ci.draw_rect(Rect2(c + Vector2(-11, 33) * u, Vector2(22, 6) * u), metal.darkened(0.15))
	ci.draw_circle(c + Vector2(0, 42) * u, 5 * u, metal.darkened(0.3))
	ci.draw_circle(c + Vector2(-9, -18) * u, 6 * u, Color(1, 1, 1, 0.7))


static func draw_undo(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var u := s / 100.0
	var r := 26 * u
	ci.draw_arc(c + Vector2(0, 4) * u, r, PI, TAU + 0.9, 24, col, 10 * u)
	var p := c + Vector2(-r, 4 * u)
	ci.draw_colored_polygon(PackedVector2Array([
		p + Vector2(-15, -4) * u, p + Vector2(15, -4) * u, p + Vector2(0, 16) * u]), col)
