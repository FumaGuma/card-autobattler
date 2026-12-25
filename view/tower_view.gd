extends Node2D
## The energy tower: its ring on the map, colored by who holds it, and the building with a crystal floating on top.
## Only reads from the sim.

const EnergyTower := preload("res://sim/energy_tower.gd")
const STONE := Color(0.60, 0.57, 0.53)
const STONE_DARK := Color(0.40, 0.37, 0.36)
const NEUTRAL := Color(0.42, 0.24, 0.55)
const HEIGHT := 58.0
## Height of the crystal's middle above the ground.
const CRYSTAL := 78.0
const PAY_TIME := 0.5

## Set while the tower's details are on screen.
var hovered := false
var _tower: EnergyTower
var _body := Node2D.new()
var _time := 0.0
var _pay := 0.0
var _last_timer := 0.0


func setup(tower: EnergyTower) -> Node2D:
	_tower = tower
	position = tower.pos
	# Units are layered by how far down the field they stand, and so is the building.
	_body.z_index = int(position.y)
	_body.draw.connect(_draw_body)
	add_child(_body)
	return self


func sync(delta: float) -> void:
	_time += delta
	_pay = maxf(0.0, _pay - delta)
	if _tower.owner != EnergyTower.NOBODY and _tower.energy_timer > _last_timer:
		_pay = PAY_TIME
	_last_timer = _tower.energy_timer
	queue_redraw()
	_body.queue_redraw()


## Where the building is on screen, for the mouse.
func body_rect() -> Rect2:
	return Rect2(position + Vector2(-26, -CRYSTAL - 16.0), Vector2(52, CRYSTAL + 30.0))


func _owner_color() -> Color:
	return NEUTRAL if _tower.owner == EnergyTower.NOBODY else Palette.SIDE[_tower.owner]


func _draw() -> void:
	var color := _owner_color()
	var radius := _tower.radius
	draw_circle(Vector2.ZERO, radius, Color(color, 0.10 + 0.08 * _pay / PAY_TIME + (0.05 if hovered else 0.0)), true, -1.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, Color(color.darkened(0.25), 0.75), 2.0, true)
	# The band inside the ring fills up for the side that is taking the tower.
	var share := absf(_tower.control)
	if share > 0.0 and (share < 1.0 or _tower.owner == EnergyTower.NOBODY):
		var taker: Color = Palette.SIDE[0 if _tower.control > 0.0 else 1]
		draw_arc(Vector2.ZERO, radius - 6.0, -PI * 0.5, -PI * 0.5 + TAU * share, 96, Color(taker, 0.9), 6.0, true)
	for i in 8:
		var out := Vector2.from_angle(TAU * i / 8.0 + PI / 8.0)
		draw_line(out * (radius - 12.0), out * (radius - 4.0), Color(Palette.INK, 0.4), 2.0, true)


func _draw_body() -> void:
	var ink := Palette.INK
	_body.draw_set_transform(Vector2(3, 8), 0.0, Vector2(1.0, 0.4))
	_body.draw_circle(Vector2.ZERO, 32.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	_body.draw_set_transform(Vector2.ZERO)
	_block(PackedVector2Array([Vector2(-24, 14), Vector2(24, 14), Vector2(20, 2), Vector2(-20, 2)]), STONE_DARK)
	var wall := PackedVector2Array([Vector2(-17, 4), Vector2(17, 4), Vector2(12, -HEIGHT + 12.0), Vector2(-12, -HEIGHT + 12.0)])
	_block(wall, STONE)
	_body.draw_colored_polygon(PackedVector2Array([Vector2(5, 3), Vector2(16, 3), Vector2(11, -HEIGHT + 13.0), Vector2(4, -HEIGHT + 13.0)]), Color(STONE_DARK, 0.7))
	for line: Array in [[-10, -15, 3], [-20, -2, 14], [-30, -12, 2], [-8, 4, 14]]:
		_body.draw_line(Vector2(line[1], line[0]), Vector2(line[2], line[0]), Color(ink, 0.35), 1.2, true)
	_body.draw_arc(Vector2(0, -4), 5.0, PI, TAU, 12, ink, 2.0, true)
	_body.draw_rect(Rect2(-5, -4, 10, 7), ink)
	# Battlements
	var top := -HEIGHT
	_block(PackedVector2Array([Vector2(-17, top + 14), Vector2(17, top + 14), Vector2(18, top + 6), Vector2(-18, top + 6)]), STONE)
	for x: float in [-18.0, -5.0, 8.0]:
		_block(PackedVector2Array([Vector2(x, top + 7), Vector2(x + 10, top + 7), Vector2(x + 10, top), Vector2(x, top)]), STONE)
	if _tower.owner != EnergyTower.NOBODY:
		_draw_banner(_owner_color())
	_draw_crystal()


func _block(points: PackedVector2Array, color: Color) -> void:
	_body.draw_colored_polygon(points, color)
	points.append(points[0])
	_body.draw_polyline(points, Palette.INK, 1.8, true)


## The holder's colors hang from the wall.
func _draw_banner(color: Color) -> void:
	var sway := sin(_time * 2.0) * 1.2
	_block(PackedVector2Array([Vector2(-8, -42), Vector2(8, -42), Vector2(8 + sway, -17), Vector2(sway, -23), Vector2(-8 + sway, -17)]), color)


func _draw_crystal() -> void:
	var held := _tower.owner != EnergyTower.NOBODY
	var pay := _pay / PAY_TIME
	var at := Vector2(0, -CRYSTAL + sin(_time * 2.2) * 2.5)
	var glow := Palette.ENERGY
	for i in 4:
		_body.draw_circle(at, 26.0 - i * 5.0 + 10.0 * pay, Color(glow, (0.10 if held else 0.05) + 0.10 * pay), true, -1.0, true)
	var w := 8.0 + 2.0 * pay
	var h := 13.0 + 3.0 * pay
	var color := glow if held else glow.darkened(0.3)
	var gem := PackedVector2Array([at + Vector2(0, -h), at + Vector2(w, 0), at + Vector2(0, h), at + Vector2(-w, 0)])
	_block(gem, color.lerp(Color.WHITE, 0.5 * pay))
	_body.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -h + 2.0), at + Vector2(0, h - 2.0), at + Vector2(-w + 1.5, 0)]), Color(color.lightened(0.45), 0.8))
