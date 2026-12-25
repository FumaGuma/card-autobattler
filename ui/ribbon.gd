extends Control
## A title on a cloth ribbon with folded tails. The cloth is painted by a shader, on a sheet behind the text.

const SHADER := preload("res://ui/ribbon.gdshader")
const TAIL := 46.0
## Room around the ribbon for its shadow and the waving tails.
const MARGIN := 24.0

var _text := ""
var _font_size := 40
var _color := Palette.WAX
var _cloth := ColorRect.new()
var _paint := ShaderMaterial.new()


func _init() -> void:
	_paint.shader = SHADER
	_paint.set_shader_parameter("margin", MARGIN)
	_paint.set_shader_parameter("tail", TAIL)
	_cloth.material = _paint
	_cloth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cloth.show_behind_parent = true
	add_child(_cloth)
	resized.connect(_fit)


func setup(text: String, font_size := 40, color := Palette.WAX) -> Control:
	_text = text
	_font_size = font_size
	_color = color
	var width := UiKit.heading_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	custom_minimum_size = Vector2(width + font_size * 2.0 + TAIL * 2.0, font_size * 1.5 + 10.0)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint.set_shader_parameter("cloth", color)
	_fit()
	return self


func _fit() -> void:
	_cloth.position = Vector2.ONE * -MARGIN
	_cloth.size = size + Vector2.ONE * MARGIN * 2.0
	_paint.set_shader_parameter("size", size)
	queue_redraw()


func _draw() -> void:
	var font := UiKit.heading_font
	var h := size.y - 10.0
	var at := Vector2(0, (h + font.get_ascent(_font_size) - font.get_descent(_font_size)) * 0.5 - 1.0)
	# Raised like embroidery: a dark seam around the letters, and a shadow below them.
	var seam := _color.darkened(0.65)
	draw_string_outline(font, at + Vector2(0, _font_size * 0.06), _text, HORIZONTAL_ALIGNMENT_CENTER, size.x, _font_size, int(_font_size * 0.16), Color(0, 0, 0, 0.35))
	draw_string_outline(font, at, _text, HORIZONTAL_ALIGNMENT_CENTER, size.x, _font_size, int(_font_size * 0.12), seam)
	draw_string(font, at + Vector2(0, _font_size * 0.035), _text, HORIZONTAL_ALIGNMENT_CENTER, size.x, _font_size, Palette.BRASS.lightened(0.1))
	draw_string(font, at, _text, HORIZONTAL_ALIGNMENT_CENTER, size.x, _font_size, Palette.CREAM)
