class_name UnitView
extends Node2D
## Draws a unit procedurally: shape = role, color = side, glyph = unit type.
## It moves like a wooden piece on a table: it rocks as it walks, lands with weight and topples over when it falls.

const Burst := preload("res://view/burst.gd")
const NameTag := preload("res://view/name_tag.gd")
const StateLook := preload("res://view/state_look.gd")
const PIECE := preload("res://view/piece.gdshader")

const LUNGE_TIME := 0.18
const LUNGE_DIST := 8.0
const FLASH_TIME := 0.12
const HEAL_FLASH_TIME := 0.3
const DEATH_TIME := 0.8
const ARRIVE_TIME := 0.3
const DROP_HEIGHT := 70.0
const HOP_HEIGHT := 3.0
const HOP_SPEED := 14.0
## Tokens draw larger than their collision radius so icons stay readable.
const DRAW_SCALE := 1.6
const RECOIL_DIST := 4.0
const KNOCK_DIST := 3.0
const CHILL := Color(0.6, 0.9, 1.0)
const VENOM := Color(0.5, 0.85, 0.25)
const WARD := Color(0.6, 0.85, 1.0)
const TOAD := Color(0.45, 0.75, 0.3)
const SOUL := Color(0.55, 0.95, 0.8)
const TOAD_DEF := {"icon": "frog"}
## How high a flying unit rises above its shadow.
const FLIGHT_HEIGHT := 150.0
const LEAP_HEIGHT := 44.0
## A unit held by a hurler sits on top of it, and flies in a high arc from there.
const HELD_GAP := 6.0
const HURL_HEIGHT := 120.0
const HURL_SPINS := 2.0
## A rocket flies low over the map.
const ROCKET_HEIGHT := 30.0
## Shot from the camp, in a high arc.
const FIRED_HEIGHT := 150.0
const RESCUE_HEIGHT := 26.0
## How far legs lift a turret, as a share of its size, and how long it takes to get up.
const LEGS := 0.75
const LEGS_TIME := 0.5
const SHIELD_WOOD := Color(0.45, 0.28, 0.15)
const SHIELD_TIME := 0.25
const STAR := Color(1.0, 0.88, 0.4)
const STOLEN := Color(0.75, 0.45, 1.0)
const MIRROR_ALPHA := 0.72
const GLASS := Color(0.75, 0.95, 1.0)
const BONE := Color(0.93, 0.89, 0.76)
## How thick the piece looks, as a share of its size.
const THICKNESS := 0.13
## Walking pieces rock from side to side by this angle, big ones less.
const ROCK := 0.1
const LEAN := 0.22
const SQUASH_TIME := 0.24
const SQUASH := 0.24
## A blow to the table nearby makes pieces hop.
const JOLT_TIME := 0.3
const JOLT_HEIGHT := 15.0
const TOPPLE_ANGLE := 1.75
const TOPPLE_DIST := 24.0
const TOPPLE_HEIGHT := 20.0
## Share of the death after which the fallen piece burns to ash.
const TOPPLE_FADE := 0.4
const CHEER_HEIGHT := 11.0
const CHEER_SPEED := 9.0

var unit: SimUnit
## Set while the unit's details are on screen, to show whose they are.
var hovered := false
## Set for the winners once the battle is over.
var cheering := false
var _body := Node2D.new()
var _paint := ShaderMaterial.new()
## The bubble around a unit with a shield.
var _ward: Burst
## How much frost and poison show, from 0 to 1.
var _frost := 0.0
var _venom := 0.0
## Rings and bars, which stay level while the body tilts.
var _marks := Node2D.new()
var _tilt := 0.0
## The unit's radius as it is drawn. It grows and shrinks smoothly.
var _girth := 12.0
## How far the piece has fallen over, from 0 to 1, and how high it was when it was shot out of the air.
var _fallen := 0.0
var _drop := 0.0
var _squash := 0.0
var _was_leaping := false
var _jolt := 0.0
var _jolt_strength := 0.0
var _shape := "circle"
var _accent := Color.WHITE
var _ranged := false
var _healer := false
var _name_tag: NameTag
## The unit's `forms` when its look was last set.
var _worn := 0
## How far a planted shield is up, from 0 to 1, and which way a rocket points.
var _shield := 0.0
var _heading := 0.0
## How far a turret has stood up on its legs, from 0 to 1.
var _legs := 0.0
## How high above the ground a carried unit is drawn, which outlasts the hold a little.
var _lift := 0.0
var _time := 0.0
var _lunge := 0.0
var _lunge_dir := Vector2.RIGHT
var _flash := 0.0
var _heal_flash := 0.0
var _death := 0.0
var _arrive := 0.0
var _last_attack := 0
var _last_hurt := 0
var _last_heal := 0


func setup(u: SimUnit) -> void:
	unit = u
	_girth = u.radius
	_time = float(u.uid) * 0.37
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	position = u.pos
	_paint.shader = PIECE
	_paint.set_shader_parameter("seed", fmod(u.uid * 0.37, 10.0))
	_body.material = _paint
	_body.draw.connect(_draw_body)
	add_child(_body)
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_take_look()


## The looks that come from the unit's def, which changes when it steals a body.
func _take_look() -> void:
	_worn = unit.forms
	_shape = unit.def.get("shape", "circle")
	var accent_code: String = unit.def.get("accent", "#ffffff")
	_accent = Color(accent_code)
	_ranged = unit.def.has("projectile")
	_healer = unit.def.has("heal")
	_paint.set_shader_parameter("radius", _girth * DRAW_SCALE)
	if _ward:
		_ward.queue_free()
		_ward = null
	if _name_tag:
		_name_tag.queue_free()
		_name_tag = null
	if not unit.def.get("token", false) or unit.bodies > 0:
		_name_tag = NameTag.new()
		_name_tag.setup(unit.def)
		_name_tag.position.y = _girth * DRAW_SCALE + 3.0
		add_child(_name_tag)


## `effect_delta` is the time for things that should pass quicker when the battle is sped up.
func sync(alpha: float, delta: float, effect_delta: float) -> void:
	position = unit.prev_pos.lerp(unit.pos, alpha)
	# The ground view draws the mound above whoever is in a tunnel.
	# Glass doesn't fall over: it is gone in shards.
	visible = not (unit.air_left > 0.0 and unit.air_kind == "dug") and (unit.is_alive() or not unit.fake)
	z_index = int(position.y) + (1000 if unit.air_left > 0.0 else 0)
	_time += delta
	if _worn != unit.forms:
		_take_look()
		_squash = SQUASH_TIME
	if absf(_girth - unit.radius) > 0.05:
		_girth = lerpf(_girth, unit.radius, 1.0 - exp(-9.0 * delta))
		_paint.set_shader_parameter("radius", _girth * DRAW_SCALE)
		if _name_tag:
			_name_tag.position.y = _girth * DRAW_SCALE + 3.0
	if unit.is_alive():
		_drop = _lift if unit.air_left > 0.0 else 0.0
	_fallen = move_toward(_fallen, 1.0 if unit.states.has("down") and unit.air_left <= 0.0 and unit.is_alive() else 0.0, effect_delta * 7.0)
	_lift = _carried_height(alpha)
	_shield = move_toward(_shield, 1.0 if unit.planted and unit.is_alive() else 0.0, delta / SHIELD_TIME)
	_legs = move_toward(_legs, 1.0 if unit.legs and not unit.is_floored() else 0.0, delta / LEGS_TIME)
	var step := unit.pos - unit.prev_pos
	if unit.air_kind == "rocket" and step.length() > 0.5:
		_heading = lerp_angle(_heading, step.angle(), 1.0 - exp(-14.0 * delta))
	elif unit.air_kind != "rocket":
		_heading = 0.0 if unit.side == 0 else PI
	if _was_leaping and unit.air_left <= 0.0:
		_squash = SQUASH_TIME
	_was_leaping = unit.air_left > 0.0
	if unit.attack_count != _last_attack:
		_last_attack = unit.attack_count
		_lunge = LUNGE_TIME
		_lunge_dir = Vector2(unit.facing, 0.0)
		if unit.target:
			_lunge_dir = (unit.target.pos - unit.pos).normalized()
	if unit.hurt_count != _last_hurt:
		_last_hurt = unit.hurt_count
		_flash = FLASH_TIME
	if unit.heal_count != _last_heal:
		_last_heal = unit.heal_count
		_heal_flash = HEAL_FLASH_TIME
	_lunge = maxf(0.0, _lunge - delta)
	_flash = maxf(0.0, _flash - delta)
	_heal_flash = maxf(0.0, _heal_flash - delta)
	if _arrive < ARRIVE_TIME and _arrive + delta >= ARRIVE_TIME and unit.owner_uid == 0:
		_squash = SQUASH_TIME
	_arrive = minf(ARRIVE_TIME, _arrive + delta)
	_squash = maxf(0.0, _squash - effect_delta)
	if _jolt > 0.0:
		_jolt = maxf(0.0, _jolt - effect_delta)
		if _jolt <= 0.0:
			_squash = SQUASH_TIME * _jolt_strength
	_tilt = lerpf(_tilt, _wanted_tilt(), 1.0 - exp(-22.0 * delta))
	if not unit.is_alive():
		_death = minf(DEATH_TIME, _death + effect_delta)
	if _name_tag:
		_name_tag.sync(effect_delta if _arrive >= ARRIVE_TIME else 0.0)
		if not unit.is_alive() or unit.air_left > 0.0:
			_name_tag.hide()
	_sync_paint(effect_delta)
	_pose_body()
	queue_redraw()
	_body.queue_redraw()
	_marks.queue_redraw()


func _sync_paint(delta: float) -> void:
	var alive := unit.is_alive()
	var frost := move_toward(_frost, 1.0 if alive and unit.slow_left > 0.0 else 0.0, delta * 5.0)
	var venom := move_toward(_venom, 1.0 if alive and not unit.poisons.is_empty() else 0.0, delta * 4.0)
	if frost != _frost:
		_paint.set_shader_parameter("frost", frost)
	if venom != _venom:
		_paint.set_shader_parameter("venom", venom)
	_frost = frost
	_venom = venom
	if not alive:
		_paint.set_shader_parameter("burnt", _burnt())
	var shielded := alive and unit.shield > 0.0
	if shielded and _ward == null:
		_ward = Burst.new().setup(Burst.Kind.WARD, Vector2.ZERO, _girth * DRAW_SCALE * 1.4, WARD)
		add_child(_ward)
	if _ward:
		_ward.visible = shielded
		_ward.position = _body.position - _ward.size * 0.5


## A blow shook the table under this piece. `strength` runs from 0 to 1.
func jolt(strength: float) -> void:
	if not unit.is_alive() or unit.air_left > 0.0 or _arrive < ARRIVE_TIME or strength < 0.1:
		return
	_jolt = JOLT_TIME
	_jolt_strength = minf(1.0, strength)


func _wanted_tilt() -> float:
	if not unit.is_alive() or unit.air_left > 0.0:
		return 0.0
	if unit.trick_windup > 0.0 and unit.def.has("rocket"):
		return sin(_time * 55.0) * 0.07
	if unit.trick_windup > 0.0 and unit.cargo:
		# Leans back before the throw.
		return -unit.look_dir() * LEAN * (1.0 if unit.def.has("hurl") else 0.5)
	if unit.trick_windup > 0.0 and unit.def.has("lob"):
		return -unit.look_dir() * LEAN * 1.4
	if unit.states.has("frozen"):
		return 0.0
	if unit.states.has("drunk"):
		return sin(_time * 3.6) * 0.42
	if unit.states.has("charging") and _lunge <= 0.0:
		return (signf(unit.heading.x) if absf(unit.heading.x) > 0.1 else float(unit.facing)) * 0.42 + sin(_time * 20.0) * 0.06
	if unit.puppeteer:
		# Jerked about.
		return signf(sin(_time * 9.0)) * 0.26 * absf(sin(_time * 4.5))
	if unit.stun_left > 0.0:
		return sin(_time * 7.0) * ROCK * 1.4
	if _lunge > 0.0 and not _healer:
		return _lunge_dir.x * LEAN * sin(_lunge / LUNGE_TIME * PI) * (-0.6 if _ranged else 1.0)
	if unit.state == SimUnit.State.MOVE or unit.state == SimUnit.State.FLEE:
		return sin(_time * HOP_SPEED) * ROCK * minf(1.0, 14.0 / _girth)
	return 0.0


func _pose_body() -> void:
	var turn := _tilt
	var stretch := Vector2.ONE
	if _squash > 0.0:
		var press := SQUASH * sin(PI * _squash / SQUASH_TIME)
		stretch = Vector2(1.0 + press * 0.7, 1.0 - press)
	var offset := _body_offset()
	if unit.air_left > 0.0:
		match unit.air_kind:
			"held":
				# Kicking and wriggling.
				turn = sin(_time * 22.0) * 0.22
			"hurled":
				turn = (1.0 - unit.air_left / unit.air_time) * TAU * HURL_SPINS * unit.facing
			"launched", "tumbling":
				var rolls := 1.0 if unit.air_kind == "tumbling" else HURL_SPINS
				turn = 0.0 if unit.states.has("frozen") else (1.0 - unit.air_left / unit.air_time) * TAU * rolls * signf(unit.air_to.x - unit.air_from.x + 0.01)
			"fired":
				turn = (1.0 - unit.air_left / unit.air_time) * TAU * HURL_SPINS * unit.facing
			"dragged", "rescued":
				turn = signf(unit.air_from.x - unit.air_to.x) * 0.45
	if _fallen > 0.0:
		# Flat on its back.
		turn = lerp_angle(turn, -unit.look_dir() * PI * 0.5, _fallen)
		stretch *= Vector2(lerpf(1.0, 1.12, _fallen), lerpf(1.0, 0.55, _fallen))
		offset = offset * (1.0 - _fallen) + Vector2(0, _girth * 0.75 * _fallen)
	if not unit.is_alive():
		var fall := minf(1.0, _death / DEATH_TIME / TOPPLE_FADE)
		turn = -unit.look_dir() * TOPPLE_ANGLE * ease(fall, 0.6)
		stretch = Vector2(1.0, lerpf(1.0, 0.6, ease(fall, 2.0)))
		offset += Vector2(-unit.look_dir() * TOPPLE_DIST * ease(fall, 0.5), lerpf(0.0, _girth * 0.6, fall) - TOPPLE_HEIGHT * sin(PI * fall) - _drop * (1.0 - fall))
	# Squashed as seen on screen, whichever way the piece is turned.
	_body.transform = Transform2D(Vector2(stretch.x, 0.0), Vector2(0.0, stretch.y), offset) * Transform2D(turn, Vector2.ZERO)


## 0 until the piece has fallen over, 1 once nothing but ash is left.
func _burnt() -> float:
	return clampf((_death / DEATH_TIME - TOPPLE_FADE) / (1.0 - TOPPLE_FADE), 0.0, 1.0)


## For the shadow, which goes as the piece burns.
func _fade() -> float:
	return (1.0 - _burnt()) * (MIRROR_ALPHA if unit.mirrored or unit.fake else 1.0)


func _draw() -> void:
	var size := _girth * DRAW_SCALE
	var shade := 1.0 - 0.4 * _height()
	draw_set_transform(Vector2(_body.position.x if not unit.is_alive() else 0.0, size * 0.9), 0.0, Vector2(1.0, 0.35) * shade)
	draw_circle(Vector2.ZERO, size, Color(0, 0, 0, 0.35 * _fade()))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if unit.states.has("burning") and unit.is_alive():
		StateLook.flames(self, _body.position, size, _time, false)
	if _legs > 0.0 and unit.is_alive() and unit.air_left <= 0.0 and unit.hex_left <= 0.0:
		_draw_legs()


## How high a turret stands on its legs, with a wobble as it gets up.
func _stand() -> float:
	return _girth * DRAW_SCALE * LEGS * (_legs + 0.3 * sin(_legs * TAU) * (1.0 - _legs))


## Four wooden legs with big feet, which take turns.
func _draw_legs() -> void:
	var size := _girth * DRAW_SCALE
	var hip_y := _body.position.y + size * 0.55
	var walking := unit.state == SimUnit.State.MOVE
	for i in 4:
		var x := (i - 1.5) * size * 0.42
		var swing := sin(_time * 13.0 + (PI if i % 2 == 0 else 0.0)) if walking else 0.0
		var foot := Vector2(x * 1.25 + swing * size * 0.3, size * 1.0 - maxf(0.0, cos(_time * 13.0 + (PI if i % 2 == 0 else 0.0))) * size * 0.25 * float(walking))
		var knee := Vector2((x * 1.1 + foot.x) * 0.5 + unit.look_dir() * size * 0.16, (hip_y + foot.y) * 0.5)
		var leg := PackedVector2Array([Vector2(x, hip_y), knee, foot])
		var toe := foot + Vector2(unit.look_dir() * size * 0.26, 0)
		draw_polyline(leg, Palette.INK, size * 0.26, true)
		draw_line(foot, toe, Palette.INK, size * 0.3, true)
		draw_polyline(leg, SHIELD_WOOD.lightened(0.25), size * 0.14, true)
		draw_line(foot, toe, SHIELD_WOOD.lightened(0.1), size * 0.17, true)


func _draw_body() -> void:
	var alive := unit.is_alive()
	var alpha := 0.55 if unit.fake else (MIRROR_ALPHA if unit.mirrored else 1.0)
	var r := _girth * DRAW_SCALE * _arrive_scale()

	var side_color: Color = Palette.SIDE[unit.side]
	var fill := side_color
	if unit.slow_left > 0.0:
		fill = fill.lerp(CHILL, 0.3)
	if not unit.poisons.is_empty():
		fill = fill.lerp(VENOM, 0.25)
	if unit.states.has("burning"):
		fill = fill.lerp(Color(0.25, 0.08, 0.03), 0.35)
	if unit.fake:
		fill = fill.lerp(GLASS, 0.45)
	if unit.hex_left > 0.0:
		fill = TOAD
	if _flash > 0.0:
		fill = side_color.lerp(Color.WHITE, 0.7)
	elif _heal_flash > 0.0:
		fill = side_color.lerp(Palette.HEAL, 0.6)
	if not alive:
		fill = fill.lerp(Color(0.3, 0.3, 0.3), 0.6)
	fill.a = alpha
	var outline := side_color.darkened(0.55)
	outline.a = alpha

	if unit.def.has("rocket") and alive:
		_draw_rocket(r)
	if unit.bones > 0:
		_draw_bones(r, alpha)
	var side := outline.darkened(0.25)
	var edge := Vector2(0, r * THICKNESS).rotated(-_body.rotation)
	if unit.hex_left > 0.0 and alive:
		UnitShape.draw(_body, "circle", edge, r * 0.85, unit.look_dir(), side, side)
		UnitShape.draw(_body, "circle", Vector2.ZERO, r * 0.85, unit.look_dir(), fill, outline)
		UnitShape.draw_emblem(_body, TOAD_DEF, Vector2.ZERO, r * 0.95, unit.look_dir(), Color.WHITE)
		return
	UnitShape.draw(_body, _shape, edge, r, unit.look_dir(), side, side)
	UnitShape.draw(_body, _shape, Vector2.ZERO, r, unit.look_dir(), fill, outline)
	var emblem_color := _accent
	emblem_color.a = alpha
	UnitShape.draw_emblem(_body, unit.def, Vector2.ZERO, r, unit.look_dir(), emblem_color)
	if unit.states.has("tarred") and alive:
		StateLook.tar(_body, r, _time)


## Everything it has picked up sticks out on all sides, longer the more there is.
func _draw_bones(r: float, alpha: float) -> void:
	for i in unit.bones:
		var out := Vector2.from_angle(i * 2.4 - PI * 0.5)
		var tip := out * r * (1.28 + 0.12 * sin(i * 1.7))
		var knob := out.orthogonal() * r * 0.085
		for pass_width: float in [0.2, 0.12]:
			var color := Color(Palette.INK if pass_width > 0.15 else BONE, alpha)
			_body.draw_line(out * r * 0.6, tip, color, r * pass_width, true)
			for end: Vector2 in [tip + knob, tip - knob]:
				_body.draw_circle(end, r * (pass_width * 0.5 + 0.045), color, true, -1.0, true)


## The rocket under its pilot, nose first.
func _draw_rocket(r: float) -> void:
	_body.draw_set_transform(Vector2(0, r * 0.55), _heading - _body.rotation, Vector2.ONE)
	var shell := PackedVector2Array([
		Vector2(-1.9, -0.42), Vector2(1.2, -0.42), Vector2(1.75, -0.2), Vector2(2.2, 0.0),
		Vector2(1.75, 0.2), Vector2(1.2, 0.42), Vector2(-1.9, 0.42)])
	var fin := PackedVector2Array([Vector2(-1.1, 0.0), Vector2(-2.3, -1.0), Vector2(-1.9, 0.0), Vector2(-2.3, 1.0)])
	for i in shell.size():
		shell[i] *= r
	for i in fin.size():
		fin[i] *= r
	_body.draw_colored_polygon(fin, Color(0.55, 0.16, 0.12))
	_body.draw_colored_polygon(shell, Color(0.78, 0.27, 0.18))
	_body.draw_line(Vector2(1.2, -0.42) * r, Vector2(1.2, 0.42) * r, Palette.CREAM, 3.0, true)
	_body.draw_line(Vector2(-0.9, -0.42) * r, Vector2(-0.9, 0.42) * r, Palette.CREAM, 3.0, true)
	shell.append(shell[0])
	_body.draw_polyline(shell, Palette.INK, 2.0, true)
	_body.draw_set_transform(Vector2.ZERO)


## A wall of planks as wide as what it covers, bulging toward the enemy.
func _draw_shield(center: Vector2) -> void:
	var half: float = float(unit.def["bulwark"]["width"]) * 0.5 * ease(_shield, 0.5)
	var ahead := 1.0 if unit.side == 0 else -1.0
	var from := center + Vector2(ahead * (_girth + 6.0), 0.0)
	var planks := 6
	var front := PackedVector2Array()
	var back := PackedVector2Array()
	for i in 13:
		var s := i / 6.0 - 1.0
		var bulge := (1.0 - s * s) * 12.0 - 6.0
		front.append(from + Vector2(ahead * (bulge + 8.0), s * half))
		back.append(from + Vector2(ahead * (bulge - 8.0), s * half))
	var outline := front.duplicate()
	var reversed_back := back.duplicate()
	reversed_back.reverse()
	outline.append_array(reversed_back)
	var shade := PackedVector2Array()
	for point in outline:
		shade.append(point + Vector2(3, 8))
	_marks.draw_colored_polygon(shade, Color(0, 0, 0, 0.3))
	_marks.draw_colored_polygon(outline, SHIELD_WOOD)
	for i in range(1, planks):
		_marks.draw_line(front[i * 2], back[i * 2], SHIELD_WOOD.darkened(0.45), 2.0, true)
	_marks.draw_polyline(front, Palette.STEEL, 5.0, true)
	outline.append(outline[0])
	_marks.draw_polyline(outline, Palette.INK, 2.0, true)
	for i: int in [2, 6, 10]:
		_marks.draw_circle((front[i] + back[i]) * 0.5, 5.0, Palette.INK, true, -1.0, true)
		_marks.draw_circle((front[i] + back[i]) * 0.5, 3.6, Palette.SIDE[unit.side].lightened(0.2), true, -1.0, true)


func _draw_marks() -> void:
	if _shield > 0.0 and unit.def.has("bulwark"):
		_draw_shield(Vector2.ZERO)
	if not unit.is_alive() or _arrive < ARRIVE_TIME:
		return
	var center := _body.position
	var size := _girth * DRAW_SCALE
	var r := size
	if unit.states.has("burning"):
		StateLook.flames(_marks, center, r, _time, true)
	if unit.states.has("frozen"):
		StateLook.ice(_marks, center, r, unit.states["frozen"]["left"])
	if unit.air_left > 0.0:
		return
	if unit.states.has("charging"):
		StateLook.speed_lines(_marks, center, r, unit.heading, _time)
	if unit.states.has("drunk"):
		StateLook.beer(_marks, center, r, _time)
	if _healer and _lunge > 0.0:
		var pulse := 1.0 - _lunge / LUNGE_TIME
		_marks.draw_arc(center, r * (1.1 + pulse * 0.8), 0.0, TAU, 24, Color(Palette.HEAL, 1.0 - pulse), 2.5, true)
	if unit.warded:
		_marks.draw_circle(center, r * 1.3, Color(SOUL, 0.14 + 0.06 * sin(_time * 4.0)), true, -1.0, true)
		_marks.draw_arc(center, r * 1.3, 0.0, TAU, 40, Color(SOUL, 0.9), 2.5, true)
	if unit.hatch_left > 0.0:
		# Fills up until the egg hatches or the bones stand up again.
		var done := 1.0 - unit.hatch_left / float(unit.def["hatch"]["time"])
		_marks.draw_arc(center, r * 1.35, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 3.0, true)
		_marks.draw_arc(center, r * 1.35, -PI / 2.0, -PI / 2.0 + TAU * done, 32, _accent, 3.0, true)
	if unit.bodies > 0:
		# Its own mask, and stitches around a body that isn't its own.
		var mask := center + Vector2(r * 0.95, -r * 0.95)
		_marks.draw_circle(mask, 12.0, Palette.INK, true, -1.0, true)
		_marks.draw_circle(mask, 10.0, STOLEN.darkened(0.35), true, -1.0, true)
		UnitShape.draw_icon(_marks, IconLibrary.get_icon("duality-mask"), mask, 11.5, 1, Color.WHITE)
		for i in 14:
			var stitch := Vector2.from_angle(TAU * i / 14.0 + _time * 0.3)
			_marks.draw_line(center + stitch * r * 1.12, center + stitch.rotated(0.12) * r * 1.34, Color(STOLEN, 0.9), 2.0, true)
	if unit.fake:
		# A gleam that runs over the glass.
		_marks.draw_arc(center, r * 1.08, 0.0, TAU, 32, Color(GLASS, 0.85), 2.0, true)
		var sweep := fmod(_time * 0.9, 1.6) * 2.0 - 1.0
		if absf(sweep) < 0.9:
			var half := sqrt(1.0 - sweep * sweep) * r * 0.85
			_marks.draw_line(center + Vector2(sweep * r - half * 0.3, half * 0.9), center + Vector2(sweep * r + half * 0.3, -half * 0.9), Color(1, 1, 1, 0.6), 4.0, true)
	if unit.stun_left > 0.0:
		for i in 3:
			var spin := _time * 6.0 + TAU * i / 3.0
			_draw_star(center + Vector2(cos(spin) * r * 0.9, sin(spin) * r * 0.28 - r * 1.25), 5.0)
	if unit.def.get("pulse", {}).has("fear") and unit.hex_left <= 0.0:
		_draw_charge(center, r * 1.2)
	if hovered:
		_marks.draw_arc(center, r * 1.3, 0.0, TAU, 32, Palette.CREAM, 2.0, true)
	var top := -size * 1.45 - 6.0
	var width := 26.0 * size / 12.0
	# Only damaged units have a health bar, to keep the field readable.
	if unit.hp < unit.max_hp:
		var bar := Rect2(-width * 0.5, top, width, 4.0)
		_marks.draw_rect(bar, Palette.BAR_BG)
		bar.size.x = width * unit.hp / unit.max_hp
		_marks.draw_rect(bar, Palette.SIDE[unit.side])
		for i in range(unit.phase, unit.def.get("phases", []).size()):
			# Marks where the next phases begin.
			var mark := -width * 0.5 + width * float(unit.def["phases"][i]["below"])
			_marks.draw_line(Vector2(mark, top - 2.0), Vector2(mark, top + 6.0), Palette.CREAM, 2.0)
	var font := ThemeDB.fallback_font
	if unit.state == SimUnit.State.FLEE:
		_marks.draw_string(font, Vector2(-10, top - 4.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 20, 16, Palette.FLEE_MARK)
	if _heal_flash > 0.0:
		_marks.draw_string(font, Vector2(-10, top - 4.0 - (HEAL_FLASH_TIME - _heal_flash) * 30.0), "+", HORIZONTAL_ALIGNMENT_CENTER, 20, 16, Palette.HEAL)


func _draw_star(at: Vector2, reach: float) -> void:
	var points := PackedVector2Array()
	for i in 10:
		points.append(at + Vector2.from_angle(TAU * i / 10.0 - PI * 0.5) * reach * (1.0 if i % 2 == 0 else 0.45))
	_marks.draw_colored_polygon(points, STAR)
	points.append(points[0])
	_marks.draw_polyline(points, Color(0.25, 0.15, 0.05, 0.8), 1.0, true)


## Fills up until the unit's pulse goes off, then starts over.
func _draw_charge(center: Vector2, radius: float) -> void:
	var done := 1.0 - clampf(unit.pulse_timer / float(unit.def["pulse"]["interval"]), 0.0, 1.0)
	_marks.draw_arc(center, radius, 0.0, TAU, 40, Color(0, 0, 0, 0.35), 3.0, true)
	if done > 0.0:
		_marks.draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU * done, 40, _accent, 3.0, true)


## Summoned units grow out of the ground with a slight overshoot; played ones drop in from above.
func _arrive_scale() -> float:
	var t := _arrive / ARRIVE_TIME
	if t >= 1.0:
		return 1.0
	if unit.owner_uid == 0:
		return 0.6 + 0.4 * t
	return maxf(0.05, t + 0.35 * sin(PI * t))


## 0 on the ground, 1 at the top of a flight.
func _height() -> float:
	if unit.air_left <= 0.0:
		return 0.0
	if not unit.air_kind.is_empty():
		return minf(1.0, _lift / HURL_HEIGHT)
	if unit.def.has("leap"):
		return sin(PI * clampf(unit.air_left / float(unit.def["leap"]["time"]), 0.0, 1.0))
	if unit.phase == 0:
		return 0.0
	return sin(PI * clampf(unit.air_left / float(unit.def["phases"][unit.phase - 1]["fly"]["time"]), 0.0, 1.0))


## Up onto the hurler's head, then along an arc from there to the ground.
func _carried_height(alpha: float) -> float:
	if unit.air_left <= 0.0 or unit.air_kind.is_empty() or unit.air_kind in ["dragged", "dug"]:
		return 0.0
	# Smooth between two steps of the sim, like the position.
	var done := clampf(1.0 - (unit.air_left - alpha * BattleSim.DT + BattleSim.DT) / unit.air_time, 0.0, 1.0)
	if unit.air_kind == "fired":
		return FIRED_HEIGHT * sin(PI * done)
	if unit.air_kind == "rescued":
		return RESCUE_HEIGHT * sin(PI * done)
	if unit.air_kind == "rocket":
		return ROCKET_HEIGHT * minf(1.0, sin(PI * done) * 2.0)
	var top := 0.0
	if unit.carrier:
		top = (unit.carrier.radius + _girth) * DRAW_SCALE + HELD_GAP
	if unit.air_kind == "tumbling":
		return 0.0 if unit.states.has("frozen") else 26.0 * sin(PI * done)
	if unit.air_kind == "held":
		return top * ease(minf(1.0, done * 3.0), 0.4)
	return top * (1.0 - done) + HURL_HEIGHT * sin(PI * done)


func _body_offset() -> Vector2:
	var offset := Vector2.ZERO
	if unit.air_left > 0.0 and not unit.air_kind.is_empty():
		return Vector2(0, -_lift)
	if unit.dive_left > 0.0 and unit.dive_left < 0.22:
		# A hop, and then down the hole.
		return Vector2(0, -26.0 * sin(PI * minf(1.0, (1.0 - unit.dive_left / 0.22) * 1.3)))
	if unit.air_left > 0.0:
		return Vector2(0, -(LEAP_HEIGHT if unit.def.has("leap") else FLIGHT_HEIGHT) * _height())
	if unit.hatch_left > 0.0 and unit.hatch_left < 2.0:
		offset.x += sin(_time * 40.0) * 1.5
	if unit.owner_uid == 0:
		var left := 1.0 - _arrive / ARRIVE_TIME
		offset.y -= DROP_HEIGHT * left * left
	if not unit.is_alive():
		return offset
	offset.y -= _stand()
	if _jolt > 0.0:
		offset.y -= JOLT_HEIGHT * _jolt_strength * sin(PI * _jolt / JOLT_TIME)
	if cheering:
		return offset - Vector2(0, absf(sin(_time * CHEER_SPEED)) * CHEER_HEIGHT)
	var moving := unit.state == SimUnit.State.MOVE or unit.state == SimUnit.State.FLEE
	if moving:
		offset.y -= absf(sin(_time * HOP_SPEED * (0.5 if unit.hex_left > 0.0 else 1.0))) * HOP_HEIGHT * (3.0 if unit.hex_left > 0.0 else 1.0)
	if unit.state == SimUnit.State.FLEE:
		offset.x += sin(_time * 60.0) * 1.2
	if _lunge > 0.0 and not _healer:
		var kick := sin(_lunge / LUNGE_TIME * PI)
		offset += _lunge_dir * kick * (-RECOIL_DIST if _ranged else LUNGE_DIST)
	if _flash > 0.0:
		offset.x -= unit.look_dir() * KNOCK_DIST * _flash / FLASH_TIME
	return offset
