extends Node2D
## The things around the battle map that move: candles that flicker and cast light, and coins and dice that jump
## when something hits the table. Everything else on the table is painted once by `battlefield.gd`.

## The coins and dice moved and need painting again.
signal changed

const INK := Color(0.2, 0.13, 0.08)
const CANDLES := [Vector2(38, 672), Vector2(1238, 668)]
## Where the flame sits, seen from the foot of its candle.
const WICK := Vector2(0, -30)
const LIGHT := Color(1.0, 0.6, 0.24)
const LIGHT_REACH := 330.0
const LIGHT_STRENGTH := 0.2
const GRAVITY := 900.0
## Upward speed of a coin after the hardest blow.
const JUMP := 270.0
const GUTTER_TIME := 0.9
## Sparks that rise from a flame, per second.
const SPARK_RATE := 0.9
const SPARK_TIME := 2.4


## A coin or die. `lift` is its height above the table.
class Piece:
	var pos: Vector2
	var is_die := false
	var angle := 0.0
	var pips := 5
	var lift := 0.0
	var speed := 0.0
	var spin := 0.0
	var turn := 0.0
	var bounces := 0


var _pieces: Array[Piece] = []
## Draws the coins and dice. They mostly lie still, so whoever owns this puts it where it is painted only on change.
var pieces := Node2D.new()
var _sparks: Array[Dictionary] = []
var _lights: Array[Sprite2D] = []
var _time := randf() * 100.0
var _gutter := 0.0
var _gutter_strength := 0.0


func _ready() -> void:
	# Above the mood of the battle, so the candles stay warm in any weather.
	z_index = -7
	pieces.draw.connect(_draw_pieces)
	var gradient := Gradient.new()
	gradient.set_color(0, LIGHT)
	gradient.set_color(1, Color(LIGHT, 0.0))
	gradient.add_point(0.4, Color(LIGHT, 0.33))
	var glow := GradientTexture2D.new()
	glow.gradient = gradient
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	glow.width = 256
	glow.height = 256
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for at: Vector2 in CANDLES:
		var light := Sprite2D.new()
		light.texture = glow
		light.material = add
		light.position = at + WICK
		add_child(light)
		_lights.append(light)
	for i in 5:
		var coin := Piece.new()
		coin.pos = Vector2(150 + i * 19 + randf_range(-4, 4), 672 + randf_range(-12, 14))
		_pieces.append(coin)
	for spot: Array in [[Vector2(985, 662), 0.3, 5], [Vector2(1022, 681), -0.5, 3]]:
		var die := Piece.new()
		die.is_die = true
		die.pos = spot[0]
		die.angle = spot[1]
		die.pips = spot[2]
		_pieces.append(die)


## Something hit the table. `strength` runs from 0 to 1.
func thump(strength: float) -> void:
	gutter(strength)
	if strength < 0.3:
		return
	for piece in _pieces:
		piece.speed = JUMP * strength * randf_range(0.6, 1.0)
		piece.spin = randf_range(-9.0, 9.0)
		piece.bounces = 1


## The flames shrink and struggle back.
func gutter(strength: float) -> void:
	_gutter_strength = maxf(strength, _gutter_strength * _gutter / GUTTER_TIME)
	_gutter = GUTTER_TIME


func _process(delta: float) -> void:
	_time += delta
	_gutter = maxf(0.0, _gutter - delta)
	var moved := false
	for piece in _pieces:
		if piece.lift > 0.0 or piece.speed > 0.0:
			_move(piece, delta)
			moved = true
	if moved:
		pieces.queue_redraw()
		changed.emit()
	for i in CANDLES.size():
		var burn := _burn(i)
		_lights[i].scale = Vector2.ONE * LIGHT_REACH / 128.0 * (0.9 + 0.1 * burn)
		_lights[i].modulate = Color(1, 1, 1, LIGHT_STRENGTH * burn)
		if randf() < SPARK_RATE * delta:
			_sparks.append({"pos": CANDLES[i] + WICK + Vector2(0, -14), "age": 0.0, "sway": randf() * TAU})
	for spark in _sparks:
		spark["age"] += delta
		spark["pos"] += Vector2(sin(_time * 2.2 + spark["sway"]) * 14.0, -34.0) * delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["age"] < SPARK_TIME)
	queue_redraw()


func _move(piece: Piece, delta: float) -> void:
	piece.speed -= GRAVITY * delta
	piece.lift += piece.speed * delta
	piece.angle += piece.spin * delta
	piece.turn += absf(piece.spin) * 1.6 * delta
	if piece.lift > 0.0:
		return
	piece.lift = 0.0
	if piece.bounces > 0:
		piece.bounces -= 1
		piece.speed = absf(piece.speed) * 0.35
		piece.spin *= 0.4
		piece.pips = randi_range(1, 5)
	else:
		piece.speed = 0.0
		piece.turn = 0.0


## How brightly a candle burns, around 1. It wavers slowly with quick flickers on top.
func _burn(candle: int) -> float:
	var t := _time + candle * 37.0
	var waver := 1.0 + 0.09 * sin(t * 2.3) + 0.06 * sin(t * 7.1 + 1.0) + 0.05 * sin(t * 13.7)
	return waver * (1.0 - 0.75 * _gutter_strength * _gutter / GUTTER_TIME)


func _draw() -> void:
	for i in CANDLES.size():
		var t := _time + i * 37.0
		var sway := sin(t * 1.9) * 1.6 + sin(t * 5.3) * 0.8
		draw_flame(self, CANDLES[i] + WICK, 0.8 * (0.35 + 0.65 * _burn(i)), sway)
	for spark in _sparks:
		var left: float = 1.0 - spark["age"] / SPARK_TIME
		draw_circle(spark["pos"], 0.8 + left, Color(1.0, 0.6 + 0.25 * left, 0.25, 0.9 * left), true, -1.0, true)


func _draw_pieces() -> void:
	for piece in _pieces:
		if piece.is_die:
			draw_die(pieces, piece.pos, piece.angle, piece.pips, piece.lift)
		else:
			draw_coin(pieces, piece.pos, piece.lift, piece.turn)


## `sway` moves the tip sideways.
static func draw_flame(canvas: CanvasItem, at: Vector2, s: float, sway := 0.0) -> void:
	for layer: Array in [[9.0, Color(1.0, 0.45, 0.12)], [6.0, Color(1.0, 0.75, 0.25)], [3.0, Color(1.0, 0.96, 0.75)]]:
		var w: float = layer[0] * s
		var color: Color = layer[1]
		canvas.draw_circle(at, w * 0.8, color, true, -1.0, true)
		canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-w * 0.76, -w * 0.2), at + Vector2(w * 0.76, -w * 0.2), at + Vector2(sway * w / 9.0, -w * 2.3)]), color)


## `turn` is how far the coin has flipped, in radians.
static func draw_coin(canvas: CanvasItem, at: Vector2, lift := 0.0, turn := 0.0) -> void:
	canvas.draw_circle(at + Vector2(1.5 + lift * 0.15, 3), 9.0, Color(0, 0, 0, 0.4 / (1.0 + lift * 0.03)), true, -1.0, true)
	canvas.draw_set_transform(at - Vector2(0, lift), 0.0, Vector2(1.0, maxf(0.2, absf(cos(turn)))))
	canvas.draw_circle(Vector2.ZERO, 9.0, Color(0.55, 0.42, 0.16), true, -1.0, true)
	canvas.draw_circle(Vector2.ZERO, 6.8, Color(0.72, 0.57, 0.24), true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)


static func draw_die(canvas: CanvasItem, at: Vector2, angle: float, pips: int, lift := 0.0) -> void:
	canvas.draw_set_transform(at + Vector2(2 + lift * 0.15, 5), angle)
	canvas.draw_rect(Rect2(-11, -11, 22, 22), Color(0, 0, 0, 0.4 / (1.0 + lift * 0.03)))
	canvas.draw_set_transform(at - Vector2(0, lift), angle)
	var bone := Color(0.74, 0.69, 0.58)
	canvas.draw_rect(Rect2(-11, -11, 22, 22), bone)
	canvas.draw_polyline(PackedVector2Array([Vector2(-11, -11), Vector2(11, -11), Vector2(11, 11), Vector2(-11, 11), Vector2(-11, -11)]), bone, 1.0, true)
	var spots := [Vector2(-5.5, -5.5), Vector2(5.5, 5.5), Vector2(5.5, -5.5), Vector2(-5.5, 5.5)]
	# Odd faces have a pip in the middle.
	if pips % 2 == 1:
		canvas.draw_circle(Vector2.ZERO, 2.2, INK, true, -1.0, true)
	for i in pips - pips % 2:
		canvas.draw_circle(spots[i], 2.2, INK, true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
