extends Node2D
## The energy tower: a stone token in the style of the units, in the color of whoever holds it, with the energy gem
## that cards carry on its corner. Its ring on the map looks like the zones of units. Only reads from the sim.

const EnergyTower := preload("res://sim/energy_tower.gd")
const STONE := Color(0.50, 0.48, 0.46)
## Tokens draw larger than the space they take up, like the units.
const RADIUS := EnergyTower.SIZE * UnitView.DRAW_SCALE
## Where the energy gem sits, seen from the middle of the token.
const GEM := Vector2(0.78, -0.78) * RADIUS
const GEM_RADIUS := 8.5
const PAY_TIME := 0.5
## The tower on the token, as a share of its radius.
const EMBLEM := [
	Vector2(-0.44, 0.58), Vector2(-0.32, -0.12), Vector2(-0.46, -0.24), Vector2(-0.46, -0.62), Vector2(-0.24, -0.62),
	Vector2(-0.24, -0.44), Vector2(-0.11, -0.44), Vector2(-0.11, -0.62), Vector2(0.11, -0.62), Vector2(0.11, -0.44),
	Vector2(0.24, -0.44), Vector2(0.24, -0.62), Vector2(0.46, -0.62), Vector2(0.46, -0.24), Vector2(0.32, -0.12),
	Vector2(0.44, 0.58), Vector2(0.14, 0.58), Vector2(0.14, 0.26), Vector2(0.0, 0.14), Vector2(-0.14, 0.26), Vector2(-0.14, 0.58),
]

## Set while the tower's details are on screen.
var hovered := false
var _tower: EnergyTower
var _body := Node2D.new()
var _pay := 0.0
var _last_timer := 0.0


func setup(tower: EnergyTower) -> Node2D:
	_tower = tower
	position = tower.pos
	# Units are layered by how far down the field they stand, and so is the token.
	_body.z_index = int(position.y)
	_body.draw.connect(_draw_body)
	add_child(_body)
	return self


func sync(delta: float) -> void:
	_pay = maxf(0.0, _pay - delta)
	if _tower.owner != EnergyTower.NOBODY and _tower.energy_timer > _last_timer:
		_pay = PAY_TIME
	_last_timer = _tower.energy_timer
	queue_redraw()
	_body.queue_redraw()


## Where the token is on screen, for the mouse.
func body_rect() -> Rect2:
	return Rect2(position - Vector2.ONE * RADIUS, Vector2.ONE * RADIUS * 2.0).grow(4.0)


func _owner_color() -> Color:
	return STONE if _tower.owner == EnergyTower.NOBODY else Palette.SIDE[_tower.owner]


func _draw() -> void:
	var color := _owner_color()
	var radius := _tower.radius
	var hover := 1.0 if hovered else 0.0
	draw_circle(Vector2.ZERO, radius, Color(color, 0.06 + 0.05 * hover), true, -1.0, true)
	var line := Palette.INK_SOFT if _tower.owner == EnergyTower.NOBODY else color.darkened(0.25)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, Color(line, 0.55 + 0.4 * hover), 1.5 + hover, true)
	# The ring fills up for the side that is taking the tower.
	var share := absf(_tower.control)
	if share > 0.0 and (share < 1.0 or _tower.owner == EnergyTower.NOBODY):
		var taker: Color = Palette.SIDE[0 if _tower.control > 0.0 else 1]
		draw_arc(Vector2.ZERO, radius, -PI * 0.5, -PI * 0.5 + TAU * share, 96, Color(taker, 0.9), 4.0, true)


func _draw_body() -> void:
	var pay := _pay / PAY_TIME
	_body.draw_set_transform(Vector2(0, RADIUS * 0.9), 0.0, Vector2(1.0, 0.35))
	_body.draw_circle(Vector2.ZERO, RADIUS, Color(0, 0, 0, 0.35))
	_body.draw_set_transform(Vector2.ZERO)
	var color := _owner_color()
	var edge := _polygon(8, Vector2.ZERO, RADIUS * 1.04, PI / 8.0)
	_body.draw_colored_polygon(edge, color)
	edge.append(edge[0])
	_body.draw_polyline(edge, color.darkened(0.55), 2.0, true)
	_draw_emblem(Vector2(1.0, 1.5), Color(0, 0, 0, 0.45))
	_draw_emblem(Vector2.ZERO, Color.WHITE)
	if hovered:
		_body.draw_arc(Vector2.ZERO, RADIUS * 1.3, 0.0, TAU, 32, Palette.CREAM, 2.0, true)
	_draw_gem(pay)


func _draw_emblem(offset: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in EMBLEM:
		points.append(point * RADIUS + offset)
	_body.draw_colored_polygon(points, color)
	points.append(points[0])
	_body.draw_polyline(points, Color(color, color.a * 0.6), 0.8, true)


## The same gem as on the cards. It flares up when the tower gives energy.
func _draw_gem(pay: float) -> void:
	var r := GEM_RADIUS * (1.0 + 0.35 * pay)
	if pay > 0.0:
		_body.draw_circle(GEM, r * 1.9, Color(Palette.ENERGY, 0.35 * pay), true, -1.0, true)
	var points := _polygon(6, GEM, r, -PI * 0.5)
	_body.draw_colored_polygon(points, Palette.ENERGY.darkened(0.45 * (1.0 - pay)))
	_body.draw_colored_polygon(PackedVector2Array([points[0], points[1], GEM, points[5]]), Palette.ENERGY.darkened(0.25 * (1.0 - pay)))
	points.append(points[0])
	_body.draw_polyline(points, Palette.ENERGY.lightened(0.3), 1.6, true)


func _polygon(sides: int, center: Vector2, r: float, turn: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		points.append(center + Vector2.from_angle(turn + TAU * i / sides) * r)
	return points
