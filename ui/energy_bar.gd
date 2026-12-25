extends Control
## Energy meter drawn as one rounded pip per point; the pip being charged fills left to right.
## A pip lights up as it fills. Spending flashes the used pips and sends their energy flying to the card it paid for.

const GAP := 3.0
const RADIUS := 4
const SPEND_TIME := 0.5
const FILL_TIME := 0.35
const MOTE_TIME := 0.35
const MOTES_PER_PIP := 4

var speed := 1.0
var _value := 0.0
var _max_value := 10.0
var _spent_from := 0.0
var _spent_to := 0.0
var _spend_age := SPEND_TIME
## The pip that filled last, and how long ago.
var _filled := 0
var _fill_age := FILL_TIME
## {"from": Vector2, "to": Vector2, "bend": Vector2, "age": float}. Age starts below zero as a delay.
var _motes: Array[Dictionary] = []
var _frame := UiKit.panel_style(Palette.LEATHER.darkened(0.35), Palette.BRASS.darkened(0.2), 1, 6)
var _empty := _pip_style(Palette.BAR_BG, Color(Palette.ENERGY, 0.3))
var _charging := _pip_style(Color(Palette.ENERGY.darkened(0.35), 0.9))
var _full := _pip_style(Palette.ENERGY, Palette.ENERGY.lightened(0.35))


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 2
	_full.shadow_color = Color(Palette.ENERGY, 0.3)
	_full.shadow_size = 3


func set_energy(value: float, max_value: float) -> void:
	if value == _value and max_value == _max_value:
		return
	if floori(value) > floori(_value):
		_filled = floori(value) - 1
		_fill_age = 0.0
	_value = value
	_max_value = max_value
	queue_redraw()


## Call after set_energy, which already holds what is left. `target` is a global position.
func spend(amount: float, target: Vector2) -> void:
	var spent_to := minf(_max_value, _value + amount)
	# Two cards played back to back flash as one longer stretch of pips.
	_spent_to = maxf(spent_to, _spent_to) if _spend_age < 0.2 else spent_to
	_spent_from = _value
	_spend_age = 0.0
	var local_target := target - global_position
	for i in _spent_pips():
		var center := _pip_rect(i).get_center()
		for j in MOTES_PER_PIP:
			_motes.append({
				"from": center + Vector2(randf_range(-10, 10), randf_range(-5, 5)),
				"to": local_target + Vector2(randf_range(-30, 30), randf_range(-8, 8)),
				"bend": Vector2(randf_range(-25, 25), randf_range(-26, -8)),
				"age": -randf_range(0.0, 0.12),
			})
	queue_redraw()


## Pips the last payment came from, leaving out ones it barely touched.
func _spent_pips() -> Array:
	return range(floori(_spent_from + 0.15), ceili(_spent_to - 0.15))


func _process(delta: float) -> void:
	if _spend_age >= SPEND_TIME and _fill_age >= FILL_TIME and _motes.is_empty():
		return
	delta *= speed
	_spend_age += delta
	_fill_age += delta
	for mote in _motes:
		mote["age"] += delta
	_motes = _motes.filter(func(m: Dictionary) -> bool: return m["age"] < MOTE_TIME)
	queue_redraw()


func _pip_rect(index: int) -> Rect2:
	var count := maxi(1, ceili(_max_value))
	var pip_width := (size.x - GAP * (count - 1)) / count
	return Rect2(index * (pip_width + GAP), 0, pip_width, size.y)


func _draw() -> void:
	draw_style_box(_frame, Rect2(Vector2.ZERO, size).grow(4.0))
	var count := maxi(1, ceili(_max_value))
	for i in count:
		var rect := _pip_rect(i)
		var fill := clampf(_value - i, 0.0, 1.0)
		if fill >= 1.0:
			draw_style_box(_full, rect)
			continue
		draw_style_box(_empty, rect)
		var inner := rect.grow(-1)
		inner.size.x *= fill
		if inner.size.x >= 1.0:
			draw_style_box(_charging, inner)
	if _fill_age < FILL_TIME and _filled < floori(_value):
		var left := 1.0 - _fill_age / FILL_TIME
		draw_style_box(_pip_style(Color(1, 1, 1, 0.85 * left)), _pip_rect(_filled).grow(2.5 * left))
	_draw_spend()


func _draw_spend() -> void:
	var t := _spend_age / SPEND_TIME
	if t < 1.0:
		var flash := _pip_style(Color(Color.WHITE.lerp(Palette.ENERGY, t), (1.0 - t) * 0.95))
		for i in _spent_pips():
			var rect := _pip_rect(i)
			var start := clampf(_spent_from - i, 0.0, 1.0)
			var end := clampf(_spent_to - i, 0.0, 1.0)
			rect.position.x += rect.size.x * start
			rect.size.x *= end - start
			draw_style_box(flash, rect.grow(2.0 * sin(PI * minf(1.0, t * 2.0))))
	for mote in _motes:
		if mote["age"] < 0.0:
			continue
		var s := ease(mote["age"] / MOTE_TIME, 1.8)
		var at: Vector2 = mote["from"].lerp(mote["to"], s) + mote["bend"] * sin(PI * s)
		draw_circle(at, 6.0, Color(Palette.ENERGY, 0.35), true, -1.0, true)
		draw_circle(at, 2.8, Palette.ENERGY.lightened(0.55), true, -1.0, true)


static func _pip_style(bg: Color, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(RADIUS)
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(1)
	return style
