class_name UnitView
extends Node2D
## Draws a unit procedurally: shape = role, color = side, glyph = unit type.

const NameTag := preload("res://view/name_tag.gd")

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
const TOAD_DEF := {"icon": "toad"}
## How high a flying unit rises above its shadow.
const FLIGHT_HEIGHT := 150.0
const MIRROR_ALPHA := 0.72

var unit: SimUnit
## Set while the unit's details are on screen, to show whose they are.
var hovered := false
var _shape := "circle"
var _accent := Color.WHITE
var _ranged := false
var _healer := false
var _name_tag: NameTag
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
	_shape = u.def.get("shape", "circle")
	var accent_code: String = u.def.get("accent", "#ffffff")
	_accent = Color(accent_code)
	_ranged = u.def.has("projectile")
	_healer = u.def.has("heal")
	_time = float(u.uid) * 0.37
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	position = u.pos
	if not u.def.get("token", false):
		_name_tag = NameTag.new()
		_name_tag.setup(u.def)
		_name_tag.position.y = u.radius * DRAW_SCALE + 3.0
		add_child(_name_tag)


## `effect_delta` is the time for things that should pass quicker when the battle is sped up.
func sync(alpha: float, delta: float, effect_delta: float) -> void:
	position = unit.prev_pos.lerp(unit.pos, alpha)
	z_index = int(position.y) + (1000 if unit.air_left > 0.0 else 0)
	_time += delta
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
	_arrive = minf(ARRIVE_TIME, _arrive + delta)
	if not unit.is_alive():
		_death = minf(DEATH_TIME, _death + delta)
	if _name_tag:
		_name_tag.sync(effect_delta if _arrive >= ARRIVE_TIME else 0.0)
		if not unit.is_alive() or unit.air_left > 0.0:
			_name_tag.hide()
	queue_redraw()


func _draw() -> void:
	var alive := unit.is_alive()
	var life := 1.0 - _death / DEATH_TIME
	var alpha := life if not alive else 1.0
	if unit.mirrored:
		alpha *= MIRROR_ALPHA
	var size := unit.radius * DRAW_SCALE
	var r := size * (0.5 + 0.5 * life) * _arrive_scale()
	var center := _body_offset()

	var shade := 1.0 - 0.4 * _height()
	draw_set_transform(Vector2(0, size * 0.9), 0.0, Vector2(1.0, 0.35) * shade)
	draw_circle(Vector2.ZERO, size, Color(0, 0, 0, 0.35 * alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var side_color: Color = Palette.SIDE[unit.side]
	var fill := side_color
	if unit.slow_left > 0.0:
		fill = fill.lerp(CHILL, 0.55)
	if not unit.poisons.is_empty():
		fill = fill.lerp(VENOM, 0.55)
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

	if alive and _healer and _lunge > 0.0:
		var pulse := 1.0 - _lunge / LUNGE_TIME
		var ring := Palette.HEAL
		ring.a = 1.0 - pulse
		draw_arc(center, r * (1.1 + pulse * 0.8), 0.0, TAU, 24, ring, 2.5, true)
	if unit.hex_left > 0.0 and alive:
		UnitShape.draw(self, "circle", center, r * 0.85, unit.facing, fill, outline)
		UnitShape.draw_emblem(self, TOAD_DEF, center, r * 0.95, unit.facing, Color.WHITE)
	else:
		UnitShape.draw(self, _shape, center, r, unit.facing, fill, outline)
		var emblem_color := _accent
		emblem_color.a = alpha
		UnitShape.draw_emblem(self, unit.def, center, r, unit.facing, emblem_color)

	if not alive or _arrive < ARRIVE_TIME or unit.air_left > 0.0:
		return
	if unit.warded:
		draw_circle(center, r * 1.3, Color(SOUL, 0.14 + 0.06 * sin(_time * 4.0)), true, -1.0, true)
		draw_arc(center, r * 1.3, 0.0, TAU, 40, Color(SOUL, 0.9), 2.5, true)
	if unit.hatch_left > 0.0:
		# Fills up until the egg hatches or the bones stand up again.
		var done := 1.0 - unit.hatch_left / float(unit.def["hatch"]["time"])
		draw_arc(center, r * 1.35, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 3.0, true)
		draw_arc(center, r * 1.35, -PI / 2.0, -PI / 2.0 + TAU * done, 32, _accent, 3.0, true)
	if unit.def.get("pulse", {}).has("fear") and unit.hex_left <= 0.0:
		_draw_charge(center, r * 1.2)
	if hovered:
		draw_arc(center, r * 1.3, 0.0, TAU, 32, Palette.CREAM, 2.0, true)
	if unit.shield > 0.0:
		draw_circle(center, r * 1.35, Color(WARD, 0.16), true, -1.0, true)
		draw_arc(center, r * 1.35, 0.0, TAU, 32, Color(WARD, 0.85), 2.0, true)
	var top := -size * 1.45 - 6.0
	var width := 26.0 * size / 12.0
	var bar := Rect2(-width * 0.5, top, width, 4.0)
	draw_rect(bar, Palette.BAR_BG)
	bar.size.x = width * unit.hp / unit.max_hp
	draw_rect(bar, side_color)
	for i in range(unit.phase, unit.def.get("phases", []).size()):
		# Marks where the next phases begin.
		var mark := -width * 0.5 + width * float(unit.def["phases"][i]["below"])
		draw_line(Vector2(mark, top - 2.0), Vector2(mark, top + 6.0), Palette.CREAM, 2.0)
	var font := ThemeDB.fallback_font
	if unit.state == SimUnit.State.FLEE:
		draw_string(font, Vector2(-10, top - 4.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 20, 16, Palette.FLEE_MARK)
	if _heal_flash > 0.0:
		draw_string(font, Vector2(-10, top - 4.0 - (HEAL_FLASH_TIME - _heal_flash) * 30.0), "+", HORIZONTAL_ALIGNMENT_CENTER, 20, 16, Palette.HEAL)


## Fills up until the unit's pulse is ready, then glows softly until someone comes close enough to set it off.
func _draw_charge(center: Vector2, radius: float) -> void:
	var done := 1.0 - clampf(unit.pulse_timer / float(unit.def["pulse"]["interval"]), 0.0, 1.0)
	draw_arc(center, radius, 0.0, TAU, 40, Color(0, 0, 0, 0.35), 3.0, true)
	if done >= 1.0:
		draw_arc(center, radius, 0.0, TAU, 40, Color(_accent, 0.2 + 0.12 * sin(_time * 4.0)), 7.0, true)
		draw_arc(center, radius, 0.0, TAU, 40, _accent, 3.0, true)
	elif done > 0.0:
		draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU * done, 40, _accent, 3.0, true)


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
	if unit.air_left <= 0.0 or unit.phase == 0:
		return 0.0
	return sin(PI * clampf(unit.air_left / float(unit.def["phases"][unit.phase - 1]["fly"]["time"]), 0.0, 1.0))


func _body_offset() -> Vector2:
	var offset := Vector2.ZERO
	if unit.air_left > 0.0:
		return Vector2(0, -FLIGHT_HEIGHT * _height())
	if unit.hatch_left > 0.0 and unit.hatch_left < 2.0:
		offset.x += sin(_time * 40.0) * 1.5
	if unit.owner_uid == 0:
		var left := 1.0 - _arrive / ARRIVE_TIME
		offset.y -= DROP_HEIGHT * left * left
	if not unit.is_alive():
		return offset
	var moving := unit.state == SimUnit.State.MOVE or unit.state == SimUnit.State.FLEE
	if moving:
		offset.y -= absf(sin(_time * HOP_SPEED * (0.5 if unit.hex_left > 0.0 else 1.0))) * HOP_HEIGHT * (3.0 if unit.hex_left > 0.0 else 1.0)
	if unit.state == SimUnit.State.FLEE:
		offset.x += sin(_time * 60.0) * 1.2
	if _lunge > 0.0 and not _healer:
		var kick := sin(_lunge / LUNGE_TIME * PI)
		offset += _lunge_dir * kick * (-RECOIL_DIST if _ranged else LUNGE_DIST)
	if _flash > 0.0:
		offset.x -= unit.facing * KNOCK_DIST * _flash / FLASH_TIME
	return offset
