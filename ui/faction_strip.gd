extends Control
## The band on a card that names its faction, or both of them on a bridge card.

const Factions := preload("res://data/factions.gd")
const NEUTRAL := Color(0.45, 0.37, 0.27)

var _ids: Array = []
var _font_size := 16


func setup(def: Dictionary, font_size: int) -> Control:
	_ids = Factions.of(def)
	_font_size = font_size
	custom_minimum_size.y = font_size * 1.4
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return self


func _draw() -> void:
	if _ids.is_empty():
		_draw_part(Rect2(Vector2.ZERO, size), "Neutral", "", NEUTRAL)
	for i in _ids.size():
		var width := size.x / _ids.size()
		var faction: Dictionary = Factions.all()[_ids[i]]
		_draw_part(Rect2(width * i, 0, width, size.y), faction["name"], faction["icon"], Factions.color(_ids[i]))
	draw_line(Vector2(0, size.y), size, Color(Palette.INK, 0.5), 1.0)


func _draw_part(part: Rect2, title: String, icon_name: String, color: Color) -> void:
	draw_rect(part, color)
	var font := UiKit.heading_font
	var icon_size := _font_size * 1.05 if not icon_name.is_empty() else 0.0
	var gap := _font_size * 0.3 if icon_size > 0.0 else 0.0
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
	var x := part.get_center().x - (icon_size + gap + width) * 0.5
	if icon_size > 0.0:
		draw_texture_rect(IconLibrary.get_icon(icon_name), Rect2(x, part.get_center().y - icon_size * 0.5, icon_size, icon_size), false, Palette.CREAM)
	var baseline := part.get_center().y + (font.get_ascent(_font_size) - font.get_descent(_font_size)) * 0.5
	draw_string(font, Vector2(x + icon_size + gap, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, Palette.CREAM)
