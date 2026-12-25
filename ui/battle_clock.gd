extends Control
## The time left in a battle, on a leather plate with a brass rim. A cord of light around the rim burns down with it,
## and the last seconds pulse in red.

const FONT_SIZE := 27
const HURRY := 20.0
const CORNER := 9.0

var _left := 0.0
var _total := 1.0
var _shown := -1


func _init() -> void:
	custom_minimum_size = Vector2(112, 36)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_time(left: float, total: float) -> void:
	_left = left
	_total = total
	# The cord moves in steps too small to see, so redraw a few times a second and not in every frame.
	var step := int(left * (30.0 if left < HURRY else 8.0))
	if step != _shown:
		_shown = step
		queue_redraw()


func _draw() -> void:
	var hurry := _left < HURRY
	var beat := pow(1.0 - fposmod(-_left, 1.0), 3.0) if hurry and _left > 0.0 else 0.0
	var plate := Rect2(Vector2.ZERO, size)
	var style := UiKit.panel_style(Palette.LEATHER.lerp(Palette.WAX, 0.35 + 0.5 * beat if hurry else 0.0), Palette.BRASS.darkened(0.45), 3, int(CORNER))
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	style.anti_aliasing = true
	draw_style_box(style, plate)
	var around := _outline(plate.grow(-1.5), CORNER - 1.5)
	var share := clampf(_left / _total, 0.0, 1.0)
	var cord := _part(around, share)
	if cord.size() > 1:
		draw_polyline(cord, Palette.HURT_FLASH if hurry else Palette.ELITE.darkened(0.1), 2.2, true)
		draw_circle(cord[-1], 4.5, Color(1.0, 0.7, 0.3, 0.35), true, -1.0, true)
		draw_circle(cord[-1], 2.4, Color(1.0, 0.95, 0.75), true, -1.0, true)
	for x: float in [9.0, size.x - 9.0]:
		draw_circle(Vector2(x, size.y * 0.5 + 0.7), 2.4, Color(0, 0, 0, 0.5), true, -1.0, true)
		draw_circle(Vector2(x, size.y * 0.5), 2.2, Palette.BRASS, true, -1.0, true)
	var font := UiKit.heading_digits
	var seconds := ceili(_left)
	var text := "%d:%02d" % [seconds / 60, seconds % 60]
	var at := Vector2(0, size.y * 0.5 + (font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5)
	draw_string_outline(font, at + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, 4, Color(0, 0, 0, 0.55))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, Palette.CREAM)


## Clockwise around a rounded box, from the middle of its upper edge.
func _outline(box: Rect2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2(box.get_center().x, box.position.y)])
	var corners := [Vector2(box.end.x - r, box.position.y + r), box.end - Vector2(r, r), Vector2(box.position.x + r, box.end.y - r), box.position + Vector2(r, r)]
	for i in 4:
		for j in 6:
			points.append(corners[i] + Vector2.from_angle(-PI * 0.5 + PI * 0.5 * (i + j / 5.0)) * r)
	points.append(points[0])
	return points


## The first `share` of a line.
func _part(line: PackedVector2Array, share: float) -> PackedVector2Array:
	var total := 0.0
	for i in range(1, line.size()):
		total += line[i - 1].distance_to(line[i])
	var left := total * share
	var out := PackedVector2Array([line[0]])
	for i in range(1, line.size()):
		var length := line[i - 1].distance_to(line[i])
		if length >= left:
			out.append(line[i - 1].lerp(line[i], left / maxf(length, 0.001)))
			break
		left -= length
		out.append(line[i])
	return out
