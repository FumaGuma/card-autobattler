class_name UnitShape
extends RefCounted
## Shape = role: circle melee, triangle ranged, diamond hunter or assassin, square tank, hexagon heavy, pentagon support.


static func draw(canvas: CanvasItem, shape: String, center: Vector2, r: float, facing: int, fill: Color, outline: Color) -> void:
	if shape == "circle":
		canvas.draw_circle(center, r, fill, true, -1.0, true)
		canvas.draw_circle(center, r, outline, false, 2.0, true)
		return
	var points := polygon(shape, center, r, facing)
	canvas.draw_colored_polygon(points, fill)
	var loop := points.duplicate()
	loop.append(points[0])
	canvas.draw_polyline(loop, outline, 2.0, true)


## Unit icon centered on the token, with a soft drop shadow. Mirrored when the unit faces left.
static func draw_icon(canvas: CanvasItem, icon: Texture2D, center: Vector2, r: float, facing: int, color: Color) -> void:
	var half := r * 0.78
	var rect := Rect2(-half, -half, half * 2.0, half * 2.0)
	var shadow := Color(0, 0, 0, 0.45 * color.a)
	canvas.draw_set_transform(center + Vector2(1.0, 1.5), 0.0, Vector2(float(facing), 1.0))
	canvas.draw_texture_rect(icon, rect, false, shadow)
	canvas.draw_set_transform(center, 0.0, Vector2(float(facing), 1.0))
	canvas.draw_texture_rect(icon, rect, false, color)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Icon if the unit has one, otherwise its letter glyph.
static func draw_emblem(canvas: CanvasItem, def: Dictionary, center: Vector2, r: float, facing: int, color: Color) -> void:
	var icon := IconLibrary.get_icon(def.get("icon", ""))
	if icon:
		draw_icon(canvas, icon, center, r, facing, color)
	else:
		draw_glyph(canvas, def.get("glyph", ""), center, r, color)


static func draw_glyph(canvas: CanvasItem, glyph: String, center: Vector2, r: float, color: Color) -> void:
	var font_size := int(r * 1.1)
	canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-r, font_size * 0.36), glyph, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, font_size, color)


static func polygon(shape: String, center: Vector2, r: float, facing: int) -> PackedVector2Array:
	var sides := 4
	var rotation_offset := 0.0
	var stretch := Vector2.ONE
	match shape:
		"triangle":
			sides = 3
			rotation_offset = 0.0 if facing > 0 else PI
			r *= 1.25
		"square":
			rotation_offset = PI / 4.0
			r *= 1.2
		"diamond":
			stretch = Vector2(0.85, 1.2)
		"hexagon":
			sides = 6
			r *= 1.05
		"pentagon":
			sides = 5
			rotation_offset = -PI / 2.0
			r *= 1.1
	var points := PackedVector2Array()
	for i in sides:
		var angle := rotation_offset + TAU * i / sides
		points.append(center + Vector2(cos(angle), sin(angle)) * r * stretch)
	return points
