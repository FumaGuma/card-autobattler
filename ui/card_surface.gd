extends Control
## Makes a card look like the paper of the map: grain, worn edges, gold leaf on the border of better cards and
## candlelight under the mouse. Add it to the card last, so that it lies over everything on it.

const SHADER := preload("res://ui/card_surface.gdshader")
const LEAVES := {"rare": Color(1.0, 0.76, 0.26, 1.0), "uncommon": Color(0.52, 0.72, 0.92, 0.6)}

var _style: StyleBoxFlat
var _paint := ShaderMaterial.new()
var _lit := 0.0


## `style` is the card's own panel style, `leaf` the color of its border's gold leaf, clear for none.
func setup(style: StyleBoxFlat, leaf := Color.TRANSPARENT) -> Control:
	_style = style
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint.shader = SHADER
	_paint.set_shader_parameter("leaf", leaf)
	_paint.set_shader_parameter("border", float(style.border_width_left))
	_paint.set_shader_parameter("radius", float(style.corner_radius_top_left))
	_paint.set_shader_parameter("seed", randf() * 10.0)
	material = _paint
	resized.connect(_fit)
	return self


## The card lays this out inside its border, but it covers the border too.
func _cover() -> Rect2:
	var from := Vector2(_style.content_margin_left, _style.content_margin_top)
	return Rect2(-from, size + from + Vector2(_style.content_margin_right, _style.content_margin_bottom))


func _fit() -> void:
	_paint.set_shader_parameter("size", _cover().size)
	queue_redraw()


func _process(delta: float) -> void:
	var cover := _cover()
	var mouse := get_local_mouse_position()
	var over := cover.has_point(mouse) and is_visible_in_tree()
	if not over and _lit <= 0.0:
		return
	_lit = move_toward(_lit, 1.0 if over else 0.0, delta * 6.0)
	_paint.set_shader_parameter("lit", _lit)
	if over:
		_paint.set_shader_parameter("light", (mouse - cover.position) / cover.size)


func _draw() -> void:
	draw_texture_rect(preload("res://ui/white.tres"), _cover(), false)
