extends Control
## A side's whole energy in a gem beside its bar. The gem jumps and sends out a ring whenever the number goes up.

const Badge := preload("res://ui/badge.gd")
const GEM := 33.0
const POP_TIME := 0.4
## A card is paid for the moment its cost is reached, so the full number stays this long before it drops.
const PAY_HOLD := 0.25

var speed := 1.0
var _energy := 0
var _shown := -1
var _pop := POP_TIME
var _hold := 0.0
var _gem: Badge = Badge.new().setup("gem", "", GEM)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 2
	custom_minimum_size = Vector2(GEM, 24)
	_gem.size = Vector2.ONE * GEM
	_gem.position = custom_minimum_size * 0.5 - _gem.size * 0.5
	_gem.pivot_offset = _gem.size * 0.5
	add_child(_gem)


## `paid` is what cards have cost since the last call.
func set_energy(value: float, paid: float, max_value: float) -> void:
	_energy = _whole(value)
	if paid > 0.0:
		_show(_whole(minf(value + paid, max_value)))
		_hold = PAY_HOLD
	elif _hold <= 0.0:
		_show(_energy)


## Many small steps of charging can add up to a hair less than a whole number.
func _whole(value: float) -> int:
	return floori(value + 0.001)


func _show(number: int) -> void:
	if number == _shown:
		return
	if number > _shown and _shown >= 0:
		_pop = 0.0
	_shown = number
	_gem.setup("gem", str(number), GEM)
	_gem.queue_redraw()


func _process(delta: float) -> void:
	delta *= speed
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0:
			_show(_energy)
	if _pop < POP_TIME:
		_pop = minf(POP_TIME, _pop + delta)
		var t := _pop / POP_TIME
		_gem.scale = Vector2.ONE * (1.0 + 0.4 * sin(PI * sqrt(t)) * (1.0 - t * 0.5))
		_gem.modulate = Color.WHITE.lerp(Color(1.7, 1.6, 1.8), (1.0 - t) * (1.0 - t))
		queue_redraw()


func _draw() -> void:
	var t := _pop / POP_TIME
	if t >= 1.0:
		return
	var c := size * 0.5
	var fade := 1.0 - t
	draw_circle(c, GEM * (0.5 + 0.35 * ease(t, 0.4)), Color(Palette.ENERGY, 0.35 * fade), true, -1.0, true)
	var ring := PackedVector2Array()
	for i in 7:
		ring.append(c + Vector2.from_angle(TAU * i / 6.0 - PI * 0.5) * GEM * (0.5 + 0.5 * ease(t, 0.4)))
	draw_polyline(ring, Color(Palette.ENERGY.lightened(0.5), fade), 1.0 + 2.0 * fade, true)
