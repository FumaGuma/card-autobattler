extends ColorRect
## Gives each battle its own weather and light: a tint over the map, burns, frost or moss creeping in from its edges,
## mist, and small things drifting through the air. All of it lies under the units, so the battle stays readable.

const SHADER := preload("res://view/mood.gdshader")
const SCREEN := Vector2(1280, 720)
## Above the map and its marks, below the rings and units.
const LAYER := -8

## By the battle's name in `units.json`. A battle that isn't listed is fought in plain candlelight.
## "drift" is what floats by: ember, snow, rain, leaf, spore or glint, and "count" how many.
const MOODS := {
	"Orc Scouts": {"tint": Color(0.85, 0.5, 0.15, 0.07), "drift": "leaf", "count": 24},
	"Wolf Hunt": {"tint": Color(0.10, 0.20, 0.42, 0.34), "creep": 25.3, "creep_color": Color(0.80, 0.88, 0.96, 0.62), "rim_color": Color(0.95, 0.98, 1.0, 0.6), "drift": "snow", "count": 80},
	"Goblin Raid": {"tint": Color(0.20, 0.34, 0.12, 0.14), "drift": "leaf", "count": 30},
	"Powder Rats": {"tint": Color(0.16, 0.12, 0.10, 0.22), "creep": 14.3, "creep_color": Color(0.07, 0.05, 0.04, 0.6), "drift": "ember", "count": 14},
	"Orc Warband": {"tint": Color(0.50, 0.22, 0.10, 0.14), "mist_color": Color(0.66, 0.50, 0.32, 0.26)},
	"The Iron Line": {"tint": Color(0.14, 0.19, 0.27, 0.36), "drift": "rain", "count": 70},
	"Cutpurse Gang": {"tint": Color(0.07, 0.07, 0.22, 0.42), "mist_color": Color(0.35, 0.36, 0.52, 0.18)},
	"Troll Hunters": {"tint": Color(0.12, 0.26, 0.18, 0.28), "mist_color": Color(0.62, 0.72, 0.60, 0.30), "creep": 22.0, "creep_color": Color(0.17, 0.25, 0.11, 0.6)},
	"The Siege Line": {"tint": Color(0.20, 0.14, 0.11, 0.26), "mist_color": Color(0.16, 0.13, 0.12, 0.30), "drift": "ember", "count": 18},
	"Hex Coven": {"tint": Color(0.10, 0.28, 0.14, 0.30), "mist_color": Color(0.42, 0.74, 0.34, 0.20), "creep": 23.1, "creep_color": Color(0.10, 0.20, 0.09, 0.66), "rim_color": Color(0.52, 0.86, 0.32, 0.4), "rim_pulse": 1.0, "drift": "spore", "count": 26},
	"War Camp": {"tint": Color(0.40, 0.17, 0.06, 0.20), "drift": "ember", "count": 30},
	"The Restless Barrow": {"tint": Color(0.09, 0.20, 0.24, 0.36), "mist_color": Color(0.58, 0.72, 0.72, 0.34)},
	"War Drums": {"tint": Color(0.42, 0.08, 0.05, 0.24), "mist_color": Color(0.45, 0.22, 0.14, 0.22), "drift": "ember", "count": 12},
	"The Toll Takers": {"tint": Color(0.14, 0.24, 0.22, 0.26), "mist_color": Color(0.60, 0.70, 0.68, 0.26), "drift": "leaf", "count": 16},
	"Wagon Ambush": {"tint": Color(0.22, 0.20, 0.08, 0.22), "drift": "ember", "count": 16},
	"The Opened Barrow": {"tint": Color(0.09, 0.17, 0.24, 0.38), "mist_color": Color(0.58, 0.70, 0.74, 0.30), "drift": "rain", "count": 60},
	"The Warlord": {"tint": Color(0.46, 0.09, 0.04, 0.28), "creep": 16.5, "creep_color": Color(0.20, 0.03, 0.02, 0.6), "drift": "ember", "count": 34},
	"The Barrow King": {"tint": Color(0.05, 0.18, 0.24, 0.44), "mist_color": Color(0.55, 0.80, 0.76, 0.36), "creep": 34.1, "creep_color": Color(0.66, 0.84, 0.86, 0.50), "rim_color": Color(0.85, 1.0, 0.98, 0.6), "drift": "spore", "count": 18},
	"Ashwing": {"tint": Color(0.36, 0.13, 0.04, 0.24), "creep": 40.7, "creep_color": Color(0.05, 0.03, 0.025, 0.92), "rim_color": Color(1.0, 0.45, 0.10, 0.95), "rim_pulse": 1.0, "drift": "ember", "count": 46},
	"The Mirror Queen": {"tint": Color(0.22, 0.16, 0.42, 0.32), "creep": 31.9, "creep_color": Color(0.62, 0.60, 0.84, 0.48), "rim_color": Color(0.96, 0.94, 1.0, 0.75), "drift": "glint", "count": 26},
}
## Speed in pixels per second, and how far things sway to the side.
const DRIFTS := {
	"ember": {"speed": Vector2(12, -42), "sway": 16.0, "color": Color(1.0, 0.55, 0.18)},
	"snow": {"speed": Vector2(-22, 46), "sway": 14.0, "color": Color(0.93, 0.96, 1.0)},
	"rain": {"speed": Vector2(-150, 620), "sway": 0.0, "color": Color(0.70, 0.80, 0.92)},
	"leaf": {"speed": Vector2(-46, 20), "sway": 26.0, "color": Color(0.62, 0.33, 0.12)},
	"spore": {"speed": Vector2(7, -13), "sway": 20.0, "color": Color(0.70, 0.95, 0.55)},
	"glint": {"speed": Vector2(0, 0), "sway": 0.0, "color": Color(0.97, 0.95, 1.0)},
}

var _kind := ""
var _bits: Array[Dictionary] = []
var _time := 0.0
var _air := Node2D.new()
var _from := Vector2.ZERO
var _reach := 0.0


## On the route map, `sheet` is the map's place on the screen and the mood spreads `reach` pixels from `from`.
func setup(battle_name: String, sheet := BattleSim.FIELD, from := Vector2.ZERO, reach := 0.0) -> ColorRect:
	_from = from
	_reach = reach
	var mood: Dictionary = MOODS.get(battle_name, {})
	visible = not mood.is_empty()
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = LAYER
	var grain := FastNoiseLite.new()
	grain.frequency = 0.02
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 256
	noise.height = 256
	noise.noise = grain
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("grain", noise)
	paint.set_shader_parameter("field_center", sheet.get_center())
	paint.set_shader_parameter("field_half", sheet.size * 0.5)
	paint.set_shader_parameter("seep_from", from)
	paint.set_shader_parameter("seep_reach", reach)
	for key: String in ["tint", "creep", "creep_color", "rim_color", "rim_pulse", "mist_color"]:
		if mood.has(key):
			paint.set_shader_parameter(key, mood[key])
	material = paint
	_kind = mood.get("drift", "")
	for i in int(mood.get("count", 0)):
		_bits.append({"pos": Vector2(randf() * SCREEN.x, randf() * SCREEN.y), "phase": randf() * TAU, "size": randf_range(0.6, 1.0)})
	_air.draw.connect(_draw_air)
	add_child(_air)
	return self


func _process(delta: float) -> void:
	if _bits.is_empty():
		return
	_time += delta
	var drift: Dictionary = DRIFTS[_kind]
	for bit in _bits:
		var sway := Vector2(cos(_time * 1.3 + bit["phase"]) * float(drift["sway"]), 0.0)
		var pos: Vector2 = bit["pos"] + (drift["speed"] * float(bit["size"]) + sway) * delta
		bit["pos"] = Vector2(fposmod(pos.x + 20.0, SCREEN.x + 40.0) - 20.0, fposmod(pos.y + 20.0, SCREEN.y + 40.0) - 20.0)
	_air.queue_redraw()


func _draw_air() -> void:
	if _bits.is_empty():
		return
	var color: Color = DRIFTS[_kind]["color"]
	var wind: Vector2 = DRIFTS[_kind]["speed"]
	for bit in _bits:
		var at: Vector2 = bit["pos"]
		if _reach > 0.0 and at.distance_to(_from) > _reach * 0.8:
			continue
		var big: float = bit["size"]
		var wave := 0.5 + 0.5 * sin(_time * 2.4 + bit["phase"])
		match _kind:
			"ember":
				_air.draw_circle(at, 3.6 * big, Color(color, 0.16 * wave))
				_air.draw_circle(at, 1.5 * big, Color(color.lightened(0.3 * wave), 0.35 + 0.6 * wave))
			"snow":
				_air.draw_circle(at, 2.4 * big, Color(color, 0.45 + 0.35 * big))
			"rain":
				_air.draw_line(at, at - wind.normalized() * 20.0 * big, Color(color, 0.30 * big), 1.2)
			"leaf":
				_air.draw_set_transform(at, _time * 0.8 + bit["phase"], Vector2(1.0, 0.25 + 0.75 * absf(sin(_time * 1.7 + bit["phase"]))) * big)
				_air.draw_colored_polygon(PackedVector2Array([Vector2(-7, 0), Vector2(-1, -3.6), Vector2(7, 0), Vector2(-1, 3.6)]), Color(color.lightened(0.15 * wave), 0.8))
				_air.draw_set_transform(Vector2.ZERO)
			"spore":
				_air.draw_circle(at, 5.0 * big, Color(color, 0.10 + 0.08 * wave))
				_air.draw_circle(at, 1.6 * big, Color(color, 0.35 + 0.45 * wave))
			"glint":
				var arm := 9.0 * big * pow(wave, 6.0)
				for dir: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
					var wide := dir.orthogonal() * arm * 0.13
					if arm > 1.0:
						_air.draw_colored_polygon(PackedVector2Array([at - dir * arm, at + wide, at + dir * arm, at - wide]), Color(color, 0.85))
