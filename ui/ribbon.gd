extends Control
## A title on a cloth ribbon with folded tails.

const TAIL := 46.0
const FOLD := 18.0

var _text := ""
var _font_size := 40
var _color := Palette.WAX


func setup(text: String, font_size := 40, color := Palette.WAX) -> Control:
	_text = text
	_font_size = font_size
	_color = color
	var width := UiKit.heading_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	custom_minimum_size = Vector2(width + font_size * 2.0 + TAIL * 2.0, font_size * 1.5 + 10.0)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()
	return self


func _draw() -> void:
	var h := size.y - 10.0
	var band := Rect2(TAIL, 0, size.x - TAIL * 2.0, h)
	draw_rect(Rect2(band.position + Vector2(4, 8), band.size), Color(0, 0, 0, 0.3))
	for dir: float in [-1.0, 1.0]:
		var inner := band.position.x + FOLD if dir < 0.0 else band.end.x - FOLD
		var outer := inner + dir * (TAIL + FOLD)
		draw_colored_polygon(PackedVector2Array([
			Vector2(inner, 10), Vector2(outer, 10), Vector2(outer - dir * 16.0, 10 + h * 0.5), Vector2(outer, 10 + h), Vector2(inner, 10 + h),
		]), _color.darkened(0.25))
		draw_colored_polygon(PackedVector2Array([Vector2(inner, h), Vector2(inner - dir * -FOLD, h), Vector2(inner, h + 10)]), _color.darkened(0.6))
	draw_rect(band, _color)
	for y: float in [5.0, h - 6.5]:
		draw_rect(Rect2(band.position.x, y, band.size.x, 1.5), Color(Palette.BRASS, 0.8))
	var font := UiKit.heading_font
	var baseline := (h + font.get_ascent(_font_size) - font.get_descent(_font_size)) * 0.5
	draw_string(font, Vector2(band.position.x + 1, baseline + 2), _text, HORIZONTAL_ALIGNMENT_CENTER, band.size.x, _font_size, Color(0, 0, 0, 0.45))
	draw_string(font, Vector2(band.position.x, baseline), _text, HORIZONTAL_ALIGNMENT_CENTER, band.size.x, _font_size, Palette.CREAM)
