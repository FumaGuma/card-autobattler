extends Control
## A large icon printed faintly in ink at the bottom of a card, where there is no text.

const SHADER := preload("res://ui/ink_print.gdshader")

var _icon: Texture2D
var _side := 0.0


func setup(icon_name: String, side: float, ink: Color, strength := 0.3) -> Control:
	_icon = IconLibrary.get_icon(icon_name)
	_side = side
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("ink", ink)
	paint.set_shader_parameter("size", Vector2.ONE * side)
	paint.set_shader_parameter("strength", strength)
	material = paint
	resized.connect(queue_redraw)
	return self


func _draw() -> void:
	if _icon:
		draw_texture_rect(_icon, Rect2(size.x - _side * 0.98, size.y - _side * 0.96, _side, _side), false)
