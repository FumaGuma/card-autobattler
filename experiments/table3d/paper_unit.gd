extends Node3D
## One unit as a thick paper cutout. Reads the same SimUnit that UnitView draws in 2D.

const Table := preload("res://experiments/table3d/table_3d.gd")
const PAPER := preload("res://experiments/table3d/paper.gdshader")
## Leaning back turns the face toward the camera, which looks down steeply.
const LEAN := 0.42
## How far a piece stays turned from the camera, so its thickness shows.
const REST_TURN := 0.2
const FLIP_SPEED := 15.0
const HOP_SPEED := 14.0
const ROCK := 0.13
const LUNGE_TIME := 0.2
const FLASH_TIME := 0.12
const ARRIVE_TIME := 0.32
const DROP_HEIGHT := 1.6
const SQUASH_TIME := 0.24
const JOLT_TIME := 0.32
const FALL_TIME := 0.38
const LIE_TIME := 3.2
const FLIGHT_HEIGHT := 2.3

var unit: SimUnit
var gone := false
var cheering := false
## Where the health bar goes.
var head := Vector3.ZERO
var _card := MeshInstance3D.new()
var _stand := MeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _size := 0.1
var _yaw := 0.0
var _time := 0.0
var _rock := 0.0
var _lunge := 0.0
var _lunge_dir := Vector2.RIGHT
var _flash := 0.0
var _arrive := 0.0
var _squash := 0.0
var _jolt := 0.0
var _jolt_strength := 0.0
var _death := 0.0
var _last_attack := 0
var _last_hurt := 0


func setup(u: SimUnit, mesh: ArrayMesh, art: Texture2D) -> void:
	unit = u
	_time = u.uid * 0.37
	_yaw = _wanted_yaw()
	_paint.shader = PAPER
	_paint.set_shader_parameter("art", art)
	_card.mesh = mesh
	_card.material_override = _paint
	add_child(_card)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.58
	disc.height = 0.16
	disc.radial_segments = 28
	disc.rings = 1
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(Palette.SIDE[u.side]).darkened(0.45)
	wood.roughness = 0.7
	wood.disable_receive_shadows = true
	_stand.mesh = disc
	_stand.material_override = wood
	add_child(_stand)


func sync(alpha: float, delta: float) -> void:
	_time += delta
	if unit.attack_count != _last_attack:
		_last_attack = unit.attack_count
		_lunge = LUNGE_TIME
		_lunge_dir = Vector2(unit.facing, 0)
		if unit.target:
			_lunge_dir = (unit.target.pos - unit.pos).normalized()
	if unit.hurt_count != _last_hurt:
		_last_hurt = unit.hurt_count
		_flash = FLASH_TIME
	_lunge = maxf(0.0, _lunge - delta)
	_flash = maxf(0.0, _flash - delta)
	_squash = maxf(0.0, _squash - delta)
	_jolt = maxf(0.0, _jolt - delta)
	if _arrive < ARRIVE_TIME and _arrive + delta >= ARRIVE_TIME:
		_squash = SQUASH_TIME
	_arrive = minf(ARRIVE_TIME, _arrive + delta)
	_size = unit.radius * UnitView.DRAW_SCALE * Table.SCALE * 1.12
	if unit.is_alive():
		position = Table.on_map(unit.prev_pos.lerp(unit.pos, alpha))
		_pose_standing(delta)
	else:
		_death += delta
		_pose_fallen()
	_color()


## A blow shook the table. `strength` runs from 0 to 1.
func jolt(strength: float) -> void:
	if unit.is_alive() and unit.air_left <= 0.0 and _arrive >= ARRIVE_TIME and strength > 0.1:
		_jolt = JOLT_TIME
		_jolt_strength = minf(1.0, strength)


func _wanted_yaw() -> float:
	return REST_TURN if unit.facing > 0 else PI - REST_TURN


func _pose_standing(delta: float) -> void:
	_yaw = lerpf(_yaw, _wanted_yaw(), 1.0 - exp(-FLIP_SPEED * delta))
	# Edge on in the middle of a flip, the piece hops.
	var lift := maxf(0.0, sin(_yaw) - sin(REST_TURN)) * 0.16
	var lean := LEAN
	var slide := Vector2.ZERO
	var rock := 0.0
	var ranged := unit.def.has("projectile")
	var flying := unit.air_left > 0.0 and unit.phase > 0
	if flying:
		var whole := float(unit.def["phases"][unit.phase - 1]["fly"]["time"])
		var height := sin(PI * clampf(unit.air_left / whole, 0.0, 1.0))
		lift += FLIGHT_HEIGHT * height
		rock = sin(_time * 11.0) * 0.16 * height
		lean += 0.35 * height
	elif cheering:
		lift += absf(sin(_time * 9.0)) * 0.16
	elif unit.state == SimUnit.State.MOVE or unit.state == SimUnit.State.FLEE:
		rock = sin(_time * HOP_SPEED) * ROCK * minf(1.0, 14.0 / unit.radius)
		lift += absf(sin(_time * HOP_SPEED)) * 0.045
	if _lunge > 0.0 and not unit.def.has("heal"):
		var kick := sin(_lunge / LUNGE_TIME * PI)
		slide = _lunge_dir * kick * (-0.05 if ranged else 0.14)
		rock = -_lunge_dir.x * 0.32 * kick * (-0.5 if ranged else 1.0)
		lean -= _lunge_dir.y * 0.3 * kick * (-0.5 if ranged else 1.0)
	if _flash > 0.0:
		lean += 0.22 * _flash / FLASH_TIME
	if unit.hatch_left > 0.0 and unit.hatch_left < 2.0:
		rock += sin(_time * 40.0) * 0.07
	_rock = lerpf(_rock, rock, 1.0 - exp(-24.0 * delta))
	if _jolt > 0.0:
		lift += 0.24 * _jolt_strength * sin(PI * _jolt / JOLT_TIME)
	var left := 1.0 - _arrive / ARRIVE_TIME
	if unit.owner_uid == 0:
		lift += DROP_HEIGHT * left * left
	else:
		# Summoned pieces lie flat and fold up.
		lean = lerpf(lean, PI * 0.5, left * left)
	var press := 0.26 * sin(PI * _squash / SQUASH_TIME)
	_place(Vector3(slide.x, lift, slide.y), lean, _rock, Vector3(1.0 + press * 0.6, 1.0 - press, 1.0))
	_stand.scale = Vector3.ONE * _size
	_stand.position = Vector3(slide.x, lift + 0.08 * _size, slide.y)


## Falls flat on its back, bounces once, lies there and sinks into the map.
func _pose_fallen() -> void:
	var t := _death / FALL_TIME
	var flat := PI * 0.5
	var lean := lerpf(LEAN, flat, minf(1.0, t * t))
	if t > 1.0 and t < 1.7:
		lean = flat - 0.2 * sin(PI * (t - 1.0) / 0.7)
	var sink := clampf((_death - LIE_TIME) / 0.7, 0.0, 1.0)
	# A little different for each piece, so that fallen ones don't flicker where they overlap.
	var rest := _size * 0.07 + 0.004 + (unit.uid % 9) * 0.003
	_place(Vector3(0, lerpf(0.0, rest, minf(1.0, t)) - sink * 0.09, 0), lean, _rock, Vector3.ONE)
	_stand.scale = Vector3.ONE * _size * maxf(0.001, 1.0 - t)
	_stand.position.y = 0.08 * _stand.scale.y
	gone = sink >= 1.0


func _place(offset: Vector3, lean: float, rock: float, stretch: Vector3) -> void:
	var turn := Basis(Vector3.RIGHT, -lean) * Basis(Vector3.BACK, rock) * Basis(Vector3.UP, _yaw)
	var foot := Vector3(0, _size * 0.02, 0) if unit.is_alive() else Vector3.ZERO
	_card.transform = Transform3D(turn * Basis.from_scale(stretch * _size), offset + foot)
	head = position + offset + Basis(Vector3.RIGHT, -lean) * Vector3(0, _size * 2.45, 0)


func _color() -> void:
	var tint := Color(1, 1, 1, 0)
	if not unit.is_alive():
		tint = Color(0.25, 0.2, 0.17, 0.5 * minf(1.0, _death / FALL_TIME))
	elif _flash > 0.0:
		tint = Color(1, 1, 1, 0.3 if unit.def.has("boss") else 0.65)
	elif unit.slow_left > 0.0:
		tint = Color(UnitView.CHILL, 0.2 if unit.def.has("boss") else 0.4)
	elif not unit.poisons.is_empty():
		tint = Color(UnitView.VENOM, 0.4)
	_paint.set_shader_parameter("tint", tint)
