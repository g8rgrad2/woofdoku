class_name UIWidgets
extends RefCounted
## Small custom controls: a round icon button (with optional count badge) and an icon view.


## A white circular button showing a drawn icon, with an optional red count badge.
class RoundButton extends Button:
	var kind := "back"
	var badge := -1:
		set(v):
			badge = v
			queue_redraw()
	var icon_color := Color("8a5a44")

	func _init(icon_kind := "back", diameter := 64.0) -> void:
		kind = icon_kind
		custom_minimum_size = Vector2(diameter, diameter)
		flat = true
		focus_mode = Control.FOCUS_NONE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 3.0
		var down := get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
		var alpha := 0.45 if disabled else 1.0
		draw_circle(c + Vector2(0, 3), r, Color(0.35, 0.2, 0.1, 0.12 * alpha))
		draw_circle(c + (Vector2(0, 2) if down else Vector2.ZERO), r, Color(1, 1, 1, alpha).darkened(0.06 if down else 0.0))
		var ic := Color(icon_color, alpha)
		Icons.draw(self, kind, c + (Vector2(0, 2) if down else Vector2.ZERO), r * 1.05, ic, Color.WHITE)
		if badge >= 0:
			var bc := c + Vector2(r * 0.74, -r * 0.74)
			var br := maxf(11.0, r * 0.3)
			draw_circle(bc, br, Color("e53935") if badge > 0 else Color("b8aaa0"))
			var font := get_theme_default_font()
			var fs := int(br * 1.15)
			draw_string(font, bc + Vector2(-br, fs * 0.36), str(badge), HORIZONTAL_ALIGNMENT_CENTER,
					br * 2.0, fs, Color.WHITE)


## Shows a drawn icon at the control's size.
class IconView extends Control:
	var kind := "dog"
	var color := Color("8a5a44")
	var faded := false:
		set(v):
			faded = v
			queue_redraw()

	func _init(icon_kind := "dog", px := 32.0, col := Color("8a5a44")) -> void:
		kind = icon_kind
		color = col
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y)
		var col := Color(color, 0.25) if faded else color
		Icons.draw(self, kind, c, s, col, Color.WHITE)
