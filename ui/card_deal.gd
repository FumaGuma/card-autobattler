extends Control
## Puts life into a pick: the offers are dealt face down and flipped over, rare ones gleam, and the one that is picked
## gets a wax seal and flies off to where it is kept. A click while the cards are being dealt shows them all at once.

## The seal is on and the card is gone.
signal done(id: String)

const FLIGHT := 0.26
const STAGGER := 0.11
const FLIP := 0.13
const STAMP := 0.13
const SHOW_SEAL := 0.3
const LEAVE := 0.24
const SPARK_GRAVITY := 260.0
## Where the cards come from, above the table's right edge.
const DEALER := Vector2(1180, -190)

var _cards: Array[Control] = []
## The color each card gleams in. Clear for none.
var _gleams: Array[Color] = []
var _age := 0.0
var _dealt := false
var _busy := false
var _sparks: Array[Dictionary] = []


## The cards must already be on the screen. Add this after them, so that it draws on top.
func setup(cards: Array[Control], gleams: Array[Color]) -> Control:
	_cards = cards
	_gleams = gleams
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 5
	for card in _cards:
		card.modulate.a = 0.0
	return self


func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press and press.pressed and not _dealt:
		_age = INF
		accept_event()


func _process(delta: float) -> void:
	_age += delta
	if not _dealt:
		_deal()
	for spark in _sparks:
		spark["age"] += delta
		spark["velocity"].y += SPARK_GRAVITY * delta
		spark["pos"] += spark["velocity"] * delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["age"] < s["life"])
	queue_redraw()


func _flip_start(i: int) -> float:
	return FLIGHT + STAGGER * i


func _deal() -> void:
	var all_open := true
	for i in _cards.size():
		var card := _cards[i]
		var open := clampf((_age - _flip_start(i) - FLIP) / FLIP, 0.0, 1.0)
		if open <= 0.0:
			all_open = false
			continue
		if card.modulate.a == 0.0:
			card.modulate.a = 1.0
			_reveal(card, _gleams[i])
		card.pivot_offset = card.size * 0.5
		card.scale = Vector2(maxf(0.02, sin(open * PI * 0.5)), 1.0)
		all_open = all_open and open >= 1.0
	if all_open:
		_dealt = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE


func _reveal(card: Control, gleam: Color) -> void:
	if gleam.a <= 0.0:
		return
	card.add_child(Gleam.new().setup(gleam))
	var rect := card.get_global_rect()
	for i in 26:
		var out := Vector2.from_angle(TAU * i / 26.0)
		_spark(rect.get_center() + out * rect.size * 0.5, out * randf_range(50, 170), randf_range(0.4, 0.8), randf_range(1.5, 3.2), gleam)


func _spark(at: Vector2, velocity: Vector2, life: float, radius: float, color: Color) -> void:
	_sparks.append({"pos": at, "velocity": velocity, "age": 0.0, "life": life, "radius": radius, "color": color})


## Seals the card, clears the others away and sends the picked one to `home`.
func pick(card: Control, id: String, home: Vector2) -> void:
	if _busy or not _dealt:
		return
	_busy = true
	# Nothing else can be pressed from here on.
	mouse_filter = Control.MOUSE_FILTER_STOP
	var seal := Seal.new()
	card.add_child(seal)
	card.pivot_offset = card.size * 0.5
	var others := create_tween().set_parallel()
	others.tween_interval(0.01)
	for other in _cards:
		if other != card:
			others.tween_property(other, "modulate:a", 0.0, 0.22)
			others.tween_property(other, "position:y", other.position.y + 26.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var tween := create_tween()
	tween.tween_interval(STAMP)
	tween.tween_callback(_land_seal.bind(seal))
	tween.tween_property(card, "scale", Vector2(0.96, 0.96), 0.05)
	tween.tween_property(card, "scale", Vector2.ONE, 0.1)
	tween.tween_interval(SHOW_SEAL)
	tween.tween_property(card, "global_position", home - card.size * 0.5, LEAVE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(card, "scale", Vector2.ONE * 0.12, LEAVE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(card, "rotation", 0.35, LEAVE)
	tween.tween_callback(func() -> void: done.emit(id))


func _land_seal(seal: Seal) -> void:
	for i in 16:
		_spark(seal.global_spot(), Vector2.from_angle(randf() * TAU) * randf_range(70, 210), randf_range(0.25, 0.5), randf_range(1.5, 3.5), Palette.WAX.lightened(0.15))


func _draw() -> void:
	if not _dealt:
		for i in _cards.size():
			_draw_back(i)
	for spark in _sparks:
		var left: float = 1.0 - spark["age"] / spark["life"]
		draw_circle(spark["pos"], spark["radius"] * left, Color(spark["color"], left), true, -1.0, true)


## A card seen from behind, in flight or halfway through its flip.
func _draw_back(i: int) -> void:
	var age := _age - STAGGER * i
	var turned := (_age - _flip_start(i)) / FLIP
	if age <= 0.0 or turned >= 1.0:
		return
	var rect := _cards[i].get_global_rect()
	# Its scale is still being animated, so the size comes from the card itself.
	var full := _cards[i].size
	var center := _cards[i].global_position + full * 0.5 if _cards[i].scale == Vector2.ONE else rect.get_center()
	var fly := ease(clampf(age / FLIGHT, 0.0, 1.0), 0.45)
	var narrow := cos(clampf(turned, 0.0, 1.0) * PI * 0.5)
	draw_set_transform(DEALER.lerp(center, fly), (1.0 - fly) * 1.9, Vector2(maxf(0.02, narrow), 1.0))
	var half := full * 0.5
	var back := UiKit.panel_style(Palette.LEATHER, Palette.BRASS.darkened(0.25), 3, 9)
	back.shadow_color = Color(0, 0, 0, 0.4)
	back.shadow_size = int(lerpf(16.0, 5.0, fly))
	draw_style_box(back, Rect2(-half, full))
	var frame := UiKit.panel_style(Color(0, 0, 0, 0.0), Color(Palette.BRASS, 0.55), 1, 5)
	draw_style_box(frame, Rect2(-half + Vector2(12, 12), full - Vector2(24, 24)))
	var brass := Palette.BRASS.darkened(0.1)
	draw_arc(Vector2.ZERO, 46.0, 0.0, TAU, 48, brass, 2.0, true)
	# The compass rose from the map.
	for k in 8:
		var ray := Vector2.from_angle(TAU * k / 8.0)
		var reach := 62.0 if k % 2 == 0 else 34.0
		draw_colored_polygon(PackedVector2Array([ray * reach, ray.rotated(0.7) * 11.0, Vector2.ZERO, ray.rotated(-0.7) * 11.0]), brass)
	draw_set_transform(Vector2.ZERO)


## A band of light that sweeps over a card every few seconds.
class Gleam:
	extends Control

	const SWEEP := 0.75
	const PAUSE := 2.6
	const WIDTH := 54.0
	const SLANT := 70.0

	var _color := Color.WHITE
	var _time := 0.0

	func setup(color: Color) -> Control:
		_color = color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		return self

	func _process(delta: float) -> void:
		_time = fmod(_time + delta, SWEEP + PAUSE)
		if _time < SWEEP + 0.1:
			queue_redraw()

	func _draw() -> void:
		if _time >= SWEEP:
			return
		var x := lerpf(-WIDTH - SLANT, size.x + WIDTH + SLANT, _time / SWEEP)
		var clear := Color(_color, 0.0)
		var bright := Color(_color.lightened(0.35), 0.5)
		for side: float in [-1.0, 1.0]:
			draw_primitive(
				PackedVector2Array([Vector2(x + SLANT * 0.5, 0), Vector2(x + SLANT * 0.5 + side * WIDTH, 0), Vector2(x - SLANT * 0.5 + side * WIDTH, size.y), Vector2(x - SLANT * 0.5, size.y)]),
				PackedColorArray([bright, clear, clear, bright]), PackedVector2Array())


## The wax seal, pressed onto the lower edge of a card. It belongs to the card and so moves with it.
class Seal:
	extends Control

	const RADIUS := 34.0

	var _age := 0.0
	var _shape := PackedVector2Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in 40:
			var angle := TAU * i / 40.0
			_shape.append(Vector2.from_angle(angle) * (1.0 + 0.045 * sin(angle * 5.0) + 0.035 * sin(angle * 8.0 + 1.0)))

	func _process(delta: float) -> void:
		_age += delta
		queue_redraw()

	func _spot() -> Vector2:
		return Vector2(size.x * 0.5, size.y - 24.0)

	func global_spot() -> Vector2:
		return get_global_transform() * _spot()

	func _draw() -> void:
		var press := minf(1.0, _age / STAMP)
		var solid := press
		var radius := RADIUS * lerpf(2.4, 1.0, press * press)
		var at := _spot()
		var turn := -0.2
		draw_set_transform(at + Vector2(2, 5), turn, Vector2.ONE * radius)
		draw_colored_polygon(_shape, Color(0, 0, 0, 0.35 * solid))
		draw_set_transform(at, turn, Vector2.ONE * radius)
		draw_colored_polygon(_shape, Color(Palette.WAX.darkened(0.12), solid))
		draw_set_transform(at, turn)
		draw_circle(Vector2(-0.03, -0.04) * radius, radius * 0.82, Color(Palette.WAX.lightened(0.08), solid), true, -1.0, true)
		draw_circle(Vector2.ZERO, radius * 0.7, Color(Palette.WAX.darkened(0.18), solid), true, -1.0, true)
		var star := PackedVector2Array()
		for k in 10:
			star.append(Vector2.from_angle(-PI * 0.5 + TAU * k / 10.0) * radius * (0.52 if k % 2 == 0 else 0.23))
		var shadow := PackedVector2Array()
		for point in star:
			shadow.append(point + Vector2(0, radius * 0.06))
		draw_colored_polygon(shadow, Color(Palette.WAX.darkened(0.5), solid))
		draw_colored_polygon(star, Color(Palette.WAX.lightened(0.22), solid))
		draw_set_transform(Vector2.ZERO)
