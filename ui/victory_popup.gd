extends Control
## The word "Victory" after a won battle: a shield over crossed swords and laurels drops in, the ribbon
## opens under it and gold flies out. Closes itself; it has no button.

signal closed

const Ribbon := preload("res://ui/ribbon.gd")
## Seconds on screen, including the fade at the end.
const SHOW_TIME := 1.9
const FADE_TIME := 0.2
## When the shield lands: the ring, the gold and the ribbon start here.
const LAND_TIME := 0.22
const EMBLEM_OFFSET := Vector2(0, -78)
const RIBBON_OFFSET := Vector2(0, 62)
const RAYS := 14
const SPARKS := 70
const GRAVITY := 620.0
const GOLD := Palette.ELITE

var _time := 0.0
var _sparks: Array[Dictionary] = []
var _glow: GradientTexture2D
var _ribbon: Control
## Drawn above the ribbon; this control itself is below it.
var _front: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient := Gradient.new()
	gradient.set_color(0, Color(GOLD, 0.55))
	gradient.set_color(1, Color(GOLD, 0.0))
	_glow = GradientTexture2D.new()
	_glow.gradient = gradient
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)

	_ribbon = Ribbon.new().setup("Victory", 76)
	add_child(_ribbon)
	_ribbon.size = _ribbon.custom_minimum_size
	_ribbon.pivot_offset = _ribbon.size * 0.5
	_ribbon.visible = false
	_front = Control.new()
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	add_child(_front)

	for i in SPARKS:
		var direction := Vector2.from_angle(randf_range(-PI, 0.0))
		_sparks.append({
			"start": Vector2(randf_range(-150, 150), 20),
			"velocity": Vector2(direction.x * randf_range(120, 560), direction.y * randf_range(180, 560)),
			"radius": randf_range(2.5, 6.5),
			"spin": randf_range(6.0, 16.0),
			"life": randf_range(0.8, 1.5),
			"color": [GOLD, Palette.BRASS.lightened(0.2), Palette.CREAM][i % 3],
		})
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	modulate.a = clampf(_time / 0.12, 0.0, 1.0) * clampf((SHOW_TIME - _time) / FADE_TIME, 0.0, 1.0)
	var opened := _ease_back((_time - LAND_TIME) / 0.35)
	_ribbon.visible = _time > LAND_TIME
	_ribbon.position = size * 0.5 + RIBBON_OFFSET - _ribbon.size * 0.5
	_ribbon.scale = Vector2(maxf(0.05, opened), lerpf(0.8, 1.0, clampf(opened, 0.0, 1.0)))
	queue_redraw()
	_front.queue_redraw()
	if _time >= SHOW_TIME:
		set_process(false)
		closed.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.01, 0.6))
	var center := size * 0.5 + Vector2(0, -20)
	var grow := clampf((_time - LAND_TIME) / 0.4, 0.0, 1.0)
	grow = 1.0 - pow(1.0 - grow, 3.0)
	if grow <= 0.0:
		return
	var reach := 430.0 * grow
	draw_texture_rect(_glow, Rect2(center - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), false)
	for i in RAYS:
		var angle := TAU * i / RAYS + _time * 0.25
		var length := reach * (1.0 if i % 2 == 0 else 0.75)
		draw_polygon(
			PackedVector2Array([center, center + Vector2.from_angle(angle - 0.09) * length, center + Vector2.from_angle(angle + 0.09) * length]),
			PackedColorArray([Color(GOLD, 0.4), Color(GOLD, 0.0), Color(GOLD, 0.0)]))
	var ring := (_time - LAND_TIME) / 0.5
	if ring < 1.0:
		draw_arc(center, 60.0 + 420.0 * sqrt(ring), 0, TAU, 96, Color(Palette.CREAM, 0.6 * (1.0 - ring)), 8.0 * (1.0 - ring) + 1.0, true)


func _draw_front() -> void:
	_draw_emblem()
	var age := _time - LAND_TIME
	if age <= 0.0:
		return
	for spark in _sparks:
		var fade := 1.0 - age / float(spark["life"])
		if fade <= 0.0:
			continue
		var at: Vector2 = size * 0.5 + spark["start"] + spark["velocity"] * age + Vector2(0, 0.5 * GRAVITY * age * age)
		# Flat coins turning over in the air.
		var radius: float = spark["radius"]
		var turn := absf(cos(age * float(spark["spin"])))
		_front.draw_set_transform(at, 0.0, Vector2(1.0, maxf(0.2, turn)))
		_front.draw_circle(Vector2.ZERO, radius, Color(spark["color"], minf(1.0, fade * 2.0)), true, -1.0, true)
	_front.draw_set_transform(Vector2.ZERO)


## Falls in from close to the viewer, and squashes a little as it lands.
func _draw_emblem() -> void:
	var fall := clampf(_time / LAND_TIME, 0.0, 1.0)
	var zoom := lerpf(2.4, 1.0, fall * fall)
	var since := _time - LAND_TIME
	if since > 0.0:
		zoom -= 0.12 * exp(-since * 9.0) * cos(since * 26.0)
	var at := size * 0.5 + EMBLEM_OFFSET
	var spread := clampf(since / 0.35, 0.0, 1.0)
	spread = 1.0 - pow(1.0 - spread, 3.0)
	for side: float in [-1.0, 1.0]:
		if spread > 0.0:
			_draw_laurel(at, side, spread)
	for side: float in [-1.0, 1.0]:
		_front.draw_set_transform(at, side * 0.85, Vector2.ONE * zoom)
		_draw_sword()
	_front.draw_set_transform(at, 0.0, Vector2.ONE * zoom)
	_draw_shield()
	_front.draw_set_transform(Vector2.ZERO)


## Points up, centered on the shield.
func _draw_sword() -> void:
	var blade := PackedVector2Array([Vector2(-6, 60), Vector2(-6, -98), Vector2(0, -114), Vector2(6, -98), Vector2(6, 60)])
	_front.draw_colored_polygon(blade, Palette.STEEL)
	_front.draw_colored_polygon(PackedVector2Array([Vector2(0, 60), Vector2(0, -114), Vector2(6, -98), Vector2(6, 60)]), Palette.STEEL.darkened(0.28))
	blade.append(blade[0])
	_front.draw_polyline(blade, Palette.INK, 2.0, true)
	_front.draw_rect(Rect2(-4, 66, 8, 24), Palette.LEATHER)
	_front.draw_rect(Rect2(-20, 58, 40, 9), Palette.INK)
	_front.draw_rect(Rect2(-18, 60, 36, 5), Palette.BRASS.lightened(0.15))
	_front.draw_circle(Vector2(0, 93), 7.5, Palette.INK, true, -1.0, true)
	_front.draw_circle(Vector2(0, 93), 5.5, Palette.BRASS.lightened(0.15), true, -1.0, true)


func _draw_shield() -> void:
	var blue: Color = Palette.SIDE[0]
	_front.draw_colored_polygon(_shield_points(66), Palette.INK)
	_front.draw_colored_polygon(_shield_points(63), Palette.BRASS.lightened(0.2))
	_front.draw_colored_polygon(_shield_points(54), blue.darkened(0.45))
	# The left half catches the light.
	var half := PackedVector2Array()
	for point in _shield_points(54):
		half.append(Vector2(minf(point.x, 0.0), point.y))
	_front.draw_colored_polygon(_without_repeats(half), blue.darkened(0.22))
	var star := PackedVector2Array()
	for i in 10:
		star.append(Vector2(0, -6) + Vector2.from_angle(TAU * i / 10.0 - PI * 0.5) * (30.0 if i % 2 == 0 else 12.5))
	_front.draw_colored_polygon(star, GOLD)
	star.append(star[0])
	_front.draw_polyline(star, Palette.CREAM, 1.5, true)


## Heater shield: a flat top with sides that curve to a point.
func _shield_points(r: float) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2(-r * 0.86, -r * 0.9), Vector2(r * 0.86, -r * 0.9)])
	for i in 13:
		var t := i / 12.0
		points.append(Vector2(r * 0.86 * cos(t * PI * 0.5), lerpf(-r * 0.1, r * 1.12, sin(t * PI * 0.5))))
	for i in range(11, -1, -1):
		var t := i / 12.0
		points.append(Vector2(-r * 0.86 * cos(t * PI * 0.5), lerpf(-r * 0.1, r * 1.12, sin(t * PI * 0.5))))
	return points


func _without_repeats(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in points:
		# Points moved onto the middle line would lie on top of its two ends.
		if point.x < -0.01 or out.is_empty() or point.y <= -48.0 or point.y >= 60.0:
			if out.is_empty() or not out[-1].is_equal_approx(point):
				out.append(point)
	return out


## One branch from under the shield up around its side; `spread` grows it from the bottom.
func _draw_laurel(at: Vector2, side: float, spread: float) -> void:
	_front.draw_set_transform(at)
	var stem := PackedVector2Array()
	var leaves := 9
	for i in leaves + 1:
		var t := spread * i / leaves
		var angle := lerpf(PI * 0.22, -PI * 0.32, t)
		var out := Vector2(cos(angle) * side, sin(angle))
		var point := out * 118.0
		stem.append(point)
		if i == 0:
			continue
		var along := Vector2(sin(angle) * side, -cos(angle))
		var length := 30.0 * spread * lerpf(1.0, 0.7, t)
		for lean: float in [-0.6, 0.6]:
			_draw_leaf(point, along.rotated(lean), length, Palette.BRASS.lightened(0.28 if lean * side > 0.0 else 0.08))
	_front.draw_polyline(stem, Palette.BRASS.darkened(0.3), 3.0, true)


func _draw_leaf(from: Vector2, direction: Vector2, length: float, color: Color) -> void:
	var wide := direction.orthogonal() * length * 0.2
	var leaf := PackedVector2Array([from, from + direction * length * 0.35 + wide, from + direction * length * 0.7 + wide * 0.7,
		from + direction * length, from + direction * length * 0.7 - wide * 0.7, from + direction * length * 0.35 - wide])
	_front.draw_colored_polygon(leaf, color)
	leaf.append(leaf[0])
	_front.draw_polyline(leaf, Palette.INK_SOFT, 1.2, true)


## 0 to 1 with a small overshoot.
func _ease_back(t: float) -> float:
	t = clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * t * t * t + 1.7 * t * t
