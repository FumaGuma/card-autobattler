extends ColorRect
## One painted effect: an explosion, a magic wave, a ward around a unit, or a ripple through the paper.
## Its owner moves `age` along, or leaves it for a ward, which stays for as long as it is needed.

enum Kind { WAVE, WARD, BOOM }

const SHADER := preload("res://view/burst.gdshader")
const RIPPLE := preload("res://view/ripple.gdshader")
const REACH := 1.5

var age := 0.0
var time := 1.0
var _paint := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = _paint


func setup(kind: Kind, at: Vector2, radius: float, tint := Color.WHITE, seconds := 1.0) -> ColorRect:
	_paint.shader = SHADER
	_paint.set_shader_parameter("kind", kind)
	_paint.set_shader_parameter("tint", tint)
	_paint.set_shader_parameter("reach", REACH)
	_paint.set_shader_parameter("seed", randf() * 20.0)
	time = seconds
	_cover(at, radius, radius * REACH)
	return self


func setup_ripple(at: Vector2, radius: float, strength: float) -> ColorRect:
	_paint.shader = RIPPLE
	_paint.set_shader_parameter("strength", strength)
	time = 0.7
	_cover(at, radius, radius)
	return self


func _cover(at: Vector2, radius: float, half: float) -> void:
	_paint.set_shader_parameter("radius", radius)
	size = Vector2.ONE * half * 2.0
	position = at - size * 0.5


## Returns false once it is over.
func advance(delta: float) -> bool:
	age += delta
	_paint.set_shader_parameter("age", minf(1.0, age / time))
	return age < time
