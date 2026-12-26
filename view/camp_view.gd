extends Node2D
## The two camps along the edges of the field, and the line between the armies. A camp is a palisade that loses its
## stakes as its health falls, with a bar beside it. Ground a side has won is tinted in its color, and a camp that
## burns for lost ground is on fire. Only reads from the sim.

const TableLife := preload("res://view/table_life.gd")
const F := BattleSim.FIELD
const STAKES := 24
const WOOD := Color(0.47, 0.32, 0.19)
const BAR := Vector2(18, 330)
## From the edge of the field to the middle of the bar.
const BAR_GAP := 38.0
const HURT_TIME := 0.35
## The catapult swings its arm, rests a moment and is rolled away.
const SWING_TIME := 0.16
const CATAPULT_TIME := 1.4

var _sim: BattleSim
var _time := 0.0
## Health as shown, which runs after the real one, and what is left of the shake after a blow.
var _shown := [1.0, 1.0]
var _hurt := [0.0, 0.0]
var _hits := [0, 0]
## The order in which stakes fall, so that gaps open all along the wall.
var _order: Array[int] = []
## Catapults that have just shot a card over the line: {"pos", "side", "tick", "age"}.
var _catapults: Array[Dictionary] = []


func setup(sim: BattleSim) -> Node2D:
	_sim = sim
	for i in STAKES:
		_order.append((i * 7 + 3) % STAKES)
	return self


func sync(delta: float) -> void:
	_time += delta
	for side in 2:
		var camp := _sim.camps[side]
		if camp.hurt_count != _hits[side]:
			_hits[side] = camp.hurt_count
			if _sim.burning_side() != side:
				_hurt[side] = HURT_TIME
		_hurt[side] = maxf(0.0, _hurt[side] - delta)
		_shown[side] = move_toward(_shown[side], _sim.camp_share(side), delta * 0.5)
	for shot in _catapults:
		shot["age"] += delta
	_catapults = _catapults.filter(func(shot: Dictionary) -> bool: return shot["age"] < CATAPULT_TIME)
	for effect in _sim.effects:
		if effect["kind"] == "fired" and not _catapults.any(func(shot: Dictionary) -> bool: return shot["tick"] == effect["tick"] and shot["pos"] == effect["pos"]):
			_catapults.append({"pos": effect["pos"], "side": effect["side"], "tick": effect["tick"], "age": 0.0})
	queue_redraw()


## The wall and its bar, for the mouse.
func camp_rect(side: int) -> Rect2:
	var x: float = 14.0 if side == 0 else F.end.x - 12.0
	return Rect2(x, F.position.y, F.position.x - 2.0, F.size.y)


func _draw() -> void:
	_draw_ground()
	for side in 2:
		_draw_wall(side)
		_draw_bar(side)
	for shot in _catapults:
		_draw_catapult(shot)


func _draw_ground() -> void:
	var middle := F.get_center().x
	var line := _sim.front_x
	var loser := _sim.losing_ground()
	var color := Palette.INK_SOFT
	if loser >= 0:
		color = Palette.SIDE[1 - loser]
		var burning := _sim.burning_side() == loser
		var strength := 0.10 if not burning else 0.16 + 0.05 * sin(_time * 6.0)
		draw_rect(Rect2(minf(middle, line), F.position.y, absf(line - middle), F.size.y), Color(color, strength))
	var y := F.position.y + 6.0
	while y < F.end.y - 6.0:
		draw_line(Vector2(line, y), Vector2(line, minf(y + 14.0, F.end.y - 6.0)), Color(color.darkened(0.25), 0.8), 3.0, true)
		y += 22.0


func _draw_wall(side: int) -> void:
	var out := -1.0 if side == 0 else 1.0
	var x: float = _sim.camps[side].pos.x + out * 5.0
	var standing := ceili(_shown[side] * STAKES)
	var shake: float = _hurt[side] / HURT_TIME
	var step := (F.size.y - 24.0) / (STAKES - 1)
	for i in STAKES:
		var foot := Vector2(x + shake * sin(_time * 70.0 + i) * 2.0, F.position.y + 18.0 + i * step)
		draw_line(foot + Vector2(3, 2), foot + Vector2(9, 2), Color(0, 0, 0, 0.3), 5.0, true)
		if _order[i] >= standing:
			# A broken stake is a stump.
			draw_line(foot, foot - Vector2(0, 5), WOOD.darkened(0.45), 9.0)
			continue
		var top := foot - Vector2(0, 21)
		draw_line(foot, top, WOOD.darkened(0.5), 11.0)
		draw_line(foot, top, WOOD.lerp(Palette.HURT_FLASH, 0.5 * shake), 8.0)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-5.5, 0.5), top + Vector2(0, -8), top + Vector2(5.5, 0.5)]), WOOD.lightened(0.2))
		if i % 6 == 2:
			var wave := sin(_time * 3.0 + i) * 2.0
			draw_colored_polygon(PackedVector2Array([top + Vector2(0, -20), top + Vector2(out * 17.0, -15 + wave), top + Vector2(0, -9)]), Palette.SIDE[side])
			draw_line(top, top - Vector2(0, 21), WOOD.darkened(0.4), 2.0, true)
	if _sim.burning_side() == side:
		var heat := clampf((_sim.elapsed() - float(_sim.siege["burn_after"])) / 20.0, 0.25, 1.0)
		for i in 9:
			var at := Vector2(x, F.position.y + 32.0 + i * (F.size.y - 50.0) / 8.0)
			TableLife.draw_flame(self, at, (0.8 + 0.9 * heat) * (0.8 + 0.25 * sin(_time * 9.0 + i * 2.1)), sin(_time * 5.0 + i) * 4.0)


func _draw_catapult(shot: Dictionary) -> void:
	var at: Vector2 = shot["pos"]
	var age: float = shot["age"]
	var ahead := 1.0 if shot["side"] == 0 else -1.0
	var shown := clampf((CATAPULT_TIME - age) / 0.4, 0.0, 1.0)
	var ink := Color(Palette.INK, shown)
	var wood := Color(WOOD.lightened(0.1), shown)
	var axle := at + Vector2(0, 2)
	draw_line(at + Vector2(-26, 17), at + Vector2(26, 17), ink, 12.0, true)
	draw_line(at + Vector2(-25, 17), at + Vector2(25, 17), wood, 8.0, true)
	for x: float in [-18.0, 18.0]:
		draw_line(at + Vector2(x * 0.7, 16), axle, ink, 9.0, true)
		draw_line(at + Vector2(x * 0.7, 16), axle, wood, 5.0, true)
		draw_circle(at + Vector2(x, 23), 9.0, ink, true, -1.0, true)
		draw_circle(at + Vector2(x, 23), 6.0, wood, true, -1.0, true)
	# From lying back to just past upright, with a little bounce at the stop.
	var swing := minf(1.0, age / SWING_TIME)
	var angle := lerpf(-2.8, -1.25, swing) + 0.16 * sin((age - SWING_TIME) * 26.0) * exp(-(age - SWING_TIME) * 7.0) * float(swing >= 1.0)
	var arm := Vector2(cos(angle) * ahead, sin(angle)) * 46.0
	draw_line(axle - arm * 0.25, axle + arm, ink, 10.0, true)
	draw_line(axle - arm * 0.25, axle + arm, wood, 6.0, true)
	draw_circle(axle + arm, 10.0, ink, true, -1.0, true)
	draw_circle(axle + arm, 7.0, Color(Palette.SIDE[shot["side"]], shown), true, -1.0, true)


func _draw_bar(side: int) -> void:
	var out := -1.0 if side == 0 else 1.0
	var middle := Vector2(_sim.camps[side].pos.x + out * BAR_GAP, F.get_center().y)
	var box := Rect2(middle - BAR * 0.5, BAR)
	draw_rect(box.grow(4.0), Palette.LEATHER.darkened(0.3))
	draw_rect(box.grow(4.0), Palette.BRASS.darkened(0.3), false, 2.0)
	var real := _sim.camp_share(side)
	draw_rect(_filled(box, _shown[side]), Palette.CREAM)
	draw_rect(_filled(box, real), Palette.SIDE[side].darkened(0.1).lerp(Color.WHITE, 0.4 * _hurt[side] / HURT_TIME))
	# The alarm goes off at this mark.
	if _sim.camps[side].phase == 0:
		var y := box.end.y - BAR.y * float(_sim.siege["alarm_at"])
		draw_line(Vector2(box.position.x - 6.0, y), Vector2(box.end.x + 6.0, y), Palette.ELITE, 2.0)
	var font := UiKit.heading_digits
	var at := Vector2(middle.x - 40.0, box.position.y - 12.0)
	var text := str(ceili(_sim.camps[side].hp))
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 22, 6, Color(0, 0, 0, 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 22, Palette.CREAM)


func _filled(box: Rect2, share: float) -> Rect2:
	return Rect2(box.position.x, box.end.y - box.size.y * share, box.size.x, box.size.y * share)
