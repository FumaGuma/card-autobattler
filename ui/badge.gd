extends Control
## Small drawn markers: the energy gem on a card, the wax seal with a card count, the run's heart.

var _kind := "gem"
var _text := ""


func setup(kind: String, text: String, diameter := 28.0) -> Control:
	_kind = kind
	_text = text
	custom_minimum_size = Vector2(diameter, diameter)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	return self


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	match _kind:
		"gem":
			var points := PackedVector2Array()
			for i in 6:
				points.append(c + Vector2.from_angle(TAU * i / 6.0 - PI * 0.5) * r)
			draw_colored_polygon(points, Palette.ENERGY.darkened(0.45))
			draw_colored_polygon(PackedVector2Array([points[0], points[1], c, points[5]]), Palette.ENERGY.darkened(0.25))
			points.append(points[0])
			draw_polyline(points, Palette.ENERGY.lightened(0.3), 1.6, true)
		"seal":
			for i in 9:
				draw_circle(c + Vector2.from_angle(TAU * i / 9.0) * r * 0.78, r * 0.26, Palette.WAX.darkened(0.15), true, -1.0, true)
			draw_circle(c, r * 0.86, Palette.WAX, true, -1.0, true)
			draw_arc(c, r * 0.66, 0, TAU, 24, Palette.WAX.darkened(0.35), 1.3, true)
		"heart":
			var color := Palette.HP.darkened(0.1)
			for x: float in [-0.42, 0.42]:
				draw_circle(c + Vector2(x, -0.28) * r, r * 0.5, color, true, -1.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.88, -0.10) * r, c + Vector2(0, -0.45) * r, c + Vector2(0.88, -0.10) * r, c + Vector2(0, 0.92) * r]), color)
			draw_circle(c + Vector2(-0.48, -0.38) * r, r * 0.15, Color(1, 1, 1, 0.5), true, -1.0, true)
	if _text.is_empty():
		return
	var font := UiKit.heading_font
	var font_size := int(r * (1.35 if _text.length() < 2 else 1.1))
	var baseline := c.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, Vector2(0, baseline), _text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Palette.CREAM)
