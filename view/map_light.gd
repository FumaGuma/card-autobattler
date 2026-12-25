extends Node2D
## Light that battle effects throw on the map: fire, lightning and magic brighten the paper around them for a moment,
## and glowing shots carry their light along. Lies under the units.

const LAYER := -7
const STRENGTH := 0.55

var _glow := GradientTexture2D.new()
## {"pos", "reach", "color", "age", "time"}
var _lights: Array[Dictionary] = []
## Lights that are only there this frame: {"pos", "reach", "color"}.
var _carried: Array[Dictionary] = []


func _ready() -> void:
	z_index = LAYER
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.45, Color(1, 1, 1, 0.35))
	_glow.gradient = fade
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 128
	_glow.height = 128
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add


func flash(at: Vector2, reach: float, color: Color, time: float) -> void:
	_lights.append({"pos": at, "reach": reach, "color": color, "age": 0.0, "time": time})


func sync(carried: Array[Dictionary], delta: float) -> void:
	for light in _lights:
		light["age"] += delta
	_lights = _lights.filter(func(l: Dictionary) -> bool: return l["age"] < l["time"])
	_carried = carried
	queue_redraw()


func _draw() -> void:
	for light in _lights:
		var left: float = 1.0 - light["age"] / light["time"]
		_draw_light(light, STRENGTH * left * left)
	for light in _carried:
		_draw_light(light, STRENGTH * 0.6)


func _draw_light(light: Dictionary, strength: float) -> void:
	var half: Vector2 = Vector2.ONE * float(light["reach"])
	draw_texture_rect(_glow, Rect2(light["pos"] - half, half * 2.0), false, Color(light["color"], strength))
