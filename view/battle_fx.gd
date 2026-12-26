extends Node2D
## Battle visuals: arrivals, swings, hits, damage numbers, projectiles, explosions and heals.
## Watches the sim's counters and only reads from it, so battles stay deterministic.

## A blow worth a hit-stop just landed; `hold` is how long to freeze, in effect seconds.
signal impact(hold: float)
## Something hit the table hard enough to shake it. `strength` runs from 0 to 1 and fades to nothing at `reach`.
signal thumped(at: Vector2, strength: float, reach: float)
## An effect throws light on the map for `time` seconds.
signal lit(at: Vector2, reach: float, color: Color, time: float)
## A boss has just taken the field.
signal boss_arrived(u: SimUnit)

const Burst := preload("res://view/burst.gd")
const StateLook := preload("res://view/state_look.gd")
const EnergyTower := preload("res://sim/energy_tower.gd")
const SWING_TIME := 0.24
const BLAST_TIME := 0.6
const HEAL_TIME := 0.4
const DEPLOY_TIME := 0.55
const SUMMON_TIME := 0.5
const SWING_ARC := 2.8
const SWING_STEPS := 12
## Melee units reaching at least this far thrust instead of swinging.
const THRUST_RANGE := 20.0
## Melee units at least this big also shake up dust where they hit.
const HEAVY_SCALE := 1.3
const BOMB_LOB := 0.22
const DUST := Color(0.75, 0.68, 0.5, 0.7)
const EARTH := Color(0.36, 0.25, 0.15)
const LIGHTNING := Color(0.62, 0.86, 1.0)
const BOLT := Color(0.72, 0.45, 1.0)
const FROST := Color(0.6, 0.9, 1.0)
const POISON := Color(0.55, 0.9, 0.3)
const SMOKE := Color(0.20, 0.13, 0.30, 0.85)
const HOLY := Color(1.0, 0.92, 0.55)
const TERROR := Color(0.5, 0.2, 0.65)
const WARD := Color(0.55, 0.8, 1.0)
const FIRE := Color(1.0, 0.5, 0.15)
const HEX := Color(0.6, 0.95, 0.35)
const SOUL := Color(0.55, 0.95, 0.8)
const SHOUT_TIME := 2.0
## Projectiles that fly as a glowing orb, and its color.
const ORBS := {"bolt": BOLT, "frost": FROST, "poison": POISON, "fire": FIRE}
## Where each side's energy bar is, for the energy a tower sends there.
const ENERGY_BARS := [Vector2(166, 52), Vector2(1024, 52)]
const TowerView := preload("res://view/tower_view.gd")
const NUMBER_TIME := 0.75
const NUMBER_POP_TIME := 0.12
const NUMBER_RISE := 26.0
const NUMBER_FONT_SIZE := 15
const NUMBER_SPACING := Vector2(22, 15)
## Most steps a number is moved up to find room.
const NUMBER_STACK := 3
## Damage at which a number reaches full size.
const NUMBER_BIG_DAMAGE := 30.0
const HOLD_HIT := 0.05
const HOLD_KILL := 0.06
const HOLD_BIG := 0.1
## Hits at least this strong freeze the battle even when they don't kill.
const HOLD_HIT_DAMAGE := 20.0


class Particle:
	var pos: Vector2
	var velocity: Vector2
	var gravity := 0.0
	var life := 0.0
	var max_life := 0.0
	var size := 2.0
	var color: Color
	## Streaks stretch along their velocity; the rest are round.
	var streak := false


## A short animation: {"kind", "pos", "dir", "size", "color", "age", "time", ...}.
var _shots: Array[Dictionary] = []
var _particles: Array[Particle] = []
## Effects painted by shaders. They lie below everything drawn here.
var _bursts: Array[Burst] = []
## Floating damage: {"text", "pos", "drift", "scale", "color", "age"}.
var _numbers: Array[Dictionary] = []
## uid -> {"attacks", "hurts", "hp"} as last seen.
var _seen: Dictionary = {}
## Projectile -> {"start", "dir", "target", "kind"}; kept so an impact still knows where it came from.
var _tracked: Dictionary = {}
var _last_tick := 0
var _alpha := 0.0
## Longest hold asked for by anything seen this frame.
var _hold := 0.0
var _sim: BattleSim


func sync(sim: BattleSim, alpha: float, delta: float) -> void:
	_sim = sim
	_alpha = alpha
	_hold = 0.0
	_advance(delta)
	var hit_dirs := {}
	_watch_attacks(hit_dirs)
	_watch_projectiles(hit_dirs, delta)
	_watch_hits(hit_dirs)
	_watch_blasts()
	_watch_rolling(delta)
	_last_tick = sim.tick
	if _hold > 0.0:
		impact.emit(_hold)
	queue_redraw()


func _add_burst(kind: Burst.Kind, at: Vector2, radius: float, tint: Color, time: float) -> void:
	var burst: Burst = Burst.new().setup(kind, at, radius, tint, time)
	burst.show_behind_parent = true
	add_child(burst)
	_bursts.append(burst)


func _advance(delta: float) -> void:
	for burst: Burst in _bursts.duplicate():
		if not burst.advance(delta):
			_bursts.erase(burst)
			burst.queue_free()
	for shot in _shots:
		shot["age"] += delta
	_shots = _shots.filter(func(s: Dictionary) -> bool: return s["age"] < s["time"])
	for p in _particles:
		p.life -= delta
		p.velocity.y += p.gravity * delta
		p.velocity *= exp(-3.0 * delta)
		p.pos += p.velocity * delta
	_particles = _particles.filter(func(p: Particle) -> bool: return p.life > 0.0)
	for number in _numbers:
		number["age"] += delta
	_numbers = _numbers.filter(func(n: Dictionary) -> bool: return n["age"] < NUMBER_TIME)


func _watch_attacks(hit_dirs: Dictionary) -> void:
	for u in _sim.units:
		if not _seen.has(u.uid):
			_seen[u.uid] = {"attacks": 0, "hurts": 0, "hp": u.max_hp}
			_add_arrival(u)
			if u.def.has("boss") and not u.mirrored:
				boss_arrived.emit(u)
		var seen: Dictionary = _seen[u.uid]
		if u.attack_count == int(seen["attacks"]):
			continue
		seen["attacks"] = u.attack_count
		if u.def.has("heal"):
			if u.target:
				_add_heal(u, u.target)
		elif not u.def.has("projectile") and not u.def.get("self_destruct", false) and not _just_breathed(u):
			_add_swing(u, hit_dirs)


## Breathing fire, sweeping and throwing count as attacks, but have a look of their own.
func _just_breathed(u: SimUnit) -> bool:
	for effect in _sim.effects:
		if effect["kind"] in ["breath", "sweep", "hurl"] and int(effect["tick"]) > _last_tick and effect["pos"] == u.pos:
			return true
	return false


## Played cards land in a beam of their team color; summoned units rise from a magic circle.
func _add_arrival(u: SimUnit) -> void:
	var size := u.radius * UnitView.DRAW_SCALE
	var ground := u.pos + Vector2(0, size * 0.9)
	if u.owner_uid == 0:
		var color: Color = Palette.SIDE[u.side].lightened(0.25)
		_shots.append({"kind": "deploy", "pos": ground, "size": size, "color": color, "age": 0.0, "time": DEPLOY_TIME})
		for i in 12:
			var angle := randf() * TAU
			_emit(ground, Vector2(cos(angle), sin(angle) * 0.35) * randf_range(80, 190), randf_range(0.35, 0.6), randf_range(2.5, 4.5), DUST)
		return
	var accent := Color(String(u.def.get("accent", "#ffffff")))
	var glow: Color = Palette.SIDE[u.side].lerp(accent, 0.5)
	_shots.append({"kind": "summon", "pos": ground, "size": size * 1.4, "color": glow, "age": 0.0, "time": SUMMON_TIME})
	for i in 10:
		var angle := TAU * i / 10.0
		_emit(ground + Vector2(cos(angle), sin(angle) * 0.4) * size * 1.3, Vector2(0, randf_range(-110, -45)), randf_range(0.35, 0.6), randf_range(1.5, 3.0), glow.lightened(0.3))


func _add_swing(u: SimUnit, hit_dirs: Dictionary) -> void:
	# The sim drops a target the moment it dies, so killing blows fall back to facing.
	var dir := Vector2(u.facing, 0.0)
	if u.target:
		dir = (u.target.pos - u.pos).normalized()
		hit_dirs[u.target.uid] = dir
	var size := u.radius * UnitView.DRAW_SCALE
	var accent := Color(String(u.def.get("accent", "#ffffff")))
	_shots.append({
		"kind": "thrust" if float(u.def["range"]) >= THRUST_RANGE else "swing",
		"pos": u.pos, "dir": dir, "size": size, "color": accent.lerp(Color.WHITE, 0.4),
		"flip": 1.0 if u.attack_count % 2 == 0 else -1.0, "age": 0.0, "time": SWING_TIME,
	})
	if float(u.def.get("scale", 1.0)) >= HEAVY_SCALE:
		var ground := u.pos + dir * size * 1.4 + Vector2(0, 12)
		_shots.append({"kind": "ring", "pos": ground, "size": size * 1.1, "color": DUST, "age": 0.0, "time": 0.3})
		for i in 7:
			_emit(ground, Vector2.from_angle(randf_range(-PI, 0.0)) * randf_range(30, 90), 0.45, randf_range(2.0, 4.0), DUST)


func _add_heal(healer: SimUnit, patient: SimUnit) -> void:
	_shots.append({"kind": "heal", "pos": healer.pos, "end": patient.pos, "size": 1.0, "color": Palette.HEAL, "age": 0.0, "time": HEAL_TIME})
	for i in 7:
		var offset := Vector2(randf_range(-1, 1), randf_range(-0.3, 1)) * patient.radius * 1.3
		_emit(patient.pos + offset, Vector2(0, randf_range(-70, -30)), randf_range(0.4, 0.7), randf_range(1.5, 3.0), Palette.HEAL)


func _watch_projectiles(hit_dirs: Dictionary, delta: float) -> void:
	var flying := {}
	for p in _sim.projectiles:
		flying[p] = true
		if not _tracked.has(p):
			var kind: String = p.source.def.get("projectile", "arrow")
			_tracked[p] = {"start": p.prev_pos, "dir": Vector2.RIGHT, "target": p.target.uid, "kind": kind}
			if ORBS.has(kind):
				_shots.append({"kind": "ring", "pos": p.prev_pos, "size": 13.0, "color": ORBS[kind], "age": 0.0, "time": 0.2})
		var info: Dictionary = _tracked[p]
		var dir := (p.goal() - p.pos).normalized()
		if dir != Vector2.ZERO:
			info["dir"] = dir
		# Chance per second rather than per frame, so trails look the same at any frame rate.
		if info["kind"] != "arrow" and info["kind"] != "spear" and randf() < delta * 50.0:
			var color: Color = ORBS.get(info["kind"], Palette.EXPLOSION)
			var at := _projectile_point(p, info)
			_emit(at, Vector2.from_angle(randf() * TAU) * 14.0, 0.3, 2.0, color)
	for p: BattleSim.Projectile in _tracked.keys():
		if not flying.has(p):
			hit_dirs[_tracked[p]["target"]] = _tracked[p]["dir"]
			_tracked.erase(p)


func _watch_hits(hit_dirs: Dictionary) -> void:
	var present := {}
	for u in _sim.units:
		present[u.uid] = true
		var seen: Dictionary = _seen[u.uid]
		if u.hurt_count != int(seen["hurts"]):
			seen["hurts"] = u.hurt_count
			_add_hit(u, hit_dirs.get(u.uid, Vector2.ZERO), maxf(0.0, float(seen["hp"]) - u.hp))
		seen["hp"] = u.hp
	for uid: int in _seen.keys():
		if not present.has(uid):
			_seen.erase(uid)


func _add_hit(u: SimUnit, dir: Vector2, damage: float) -> void:
	var at := u.pos - dir * u.radius
	_shots.append({"kind": "flash", "pos": at, "size": clampf(7.0 + damage * 0.4, 8.0, 18.0), "color": Color(1.0, 0.95, 0.75), "spin": randf() * PI, "age": 0.0, "time": 0.14})
	for i in clampi(3 + int(damage * 0.3), 4, 11):
		var angle := randf() * TAU if dir == Vector2.ZERO else dir.angle() + randf_range(-0.9, 0.9)
		_emit(at, Vector2.from_angle(angle) * randf_range(90, 230), randf_range(0.15, 0.32), 2.0, Color(1.0, 0.85, 0.45), true, 260.0)
	_add_number(u, damage)
	if damage >= HOLD_HIT_DAMAGE:
		_hold = maxf(_hold, HOLD_HIT)
	if not u.is_alive():
		if u.def.has("boss"):
			thumped.emit(u.pos, 1.0, 900.0)
		if not u.def.get("token", false):
			_hold = maxf(_hold, HOLD_BIG if float(u.def.get("scale", 1.0)) >= HEAVY_SCALE else HOLD_KILL)
		var color: Color = Palette.SIDE[u.side]
		_shots.append({"kind": "ring", "pos": u.pos, "size": u.radius * 2.4, "color": color, "age": 0.0, "time": 0.35})
		for i in 12:
			_emit(u.pos, Vector2.from_angle(randf() * TAU) * randf_range(50, 150), randf_range(0.35, 0.6), randf_range(2.0, 4.0), color.lightened(0.2), false, 160.0)


## Shows the health actually lost, so overkill is left out. Your own losses are tinted red.
func _add_number(u: SimUnit, damage: float) -> void:
	var shown := roundi(damage)
	if shown <= 0:
		return
	var top := u.radius * UnitView.DRAW_SCALE * 1.45 + 10.0
	_numbers.append({
		"text": str(shown),
		"pos": _free_spot(u.pos + Vector2(randf_range(-12, 12), -top)),
		"drift": randf_range(-14, 14),
		"scale": lerpf(0.9, 1.7, minf(1.0, damage / NUMBER_BIG_DAMAGE)),
		"color": Palette.HURT_FLASH if u.side == 0 else Color.WHITE,
		"age": 0.0,
	})


## Moves a new number above any it would cover, so crowded melees stay readable.
func _free_spot(at: Vector2) -> Vector2:
	for attempt in NUMBER_STACK:
		var clear := true
		for number in _numbers:
			var gap := (_number_point(number) - at).abs()
			if gap.x < NUMBER_SPACING.x and gap.y < NUMBER_SPACING.y:
				clear = false
				break
		if clear:
			break
		at.y -= NUMBER_SPACING.y
	return at


func _number_point(number: Dictionary) -> Vector2:
	var t: float = number["age"] / NUMBER_TIME
	return number["pos"] + Vector2(number["drift"] * t, -NUMBER_RISE * ease(t, 0.5))


## Dust behind a ram, more the faster it goes, and earth thrown up over a digger.
func _watch_rolling(delta: float) -> void:
	for puddle in _sim.puddles:
		if puddle["kind"] == "fire" and randf() < delta * 25.0:
			_add_smoke(puddle["pos"] + Vector2.from_angle(randf() * TAU) * float(puddle["radius"]) * randf())
	for u in _sim.units:
		if u.is_alive() and u.states.has("burning"):
			if randf() < delta * 12.0:
				_add_smoke(u.pos - Vector2(0, u.radius * 2.0))
			if randf() < delta * 25.0:
				_emit(u.pos + Vector2(randf_range(-1, 1) * u.radius, 0), Vector2(randf_range(-30, 30), randf_range(-130, -60)), 0.45, 2.5, FIRE.lightened(0.3))
		if u.is_alive() and u.air_left <= 0.0 and u.states.has("charging") and randf() < delta * 45.0:
			_emit(u.pos + Vector2(0, u.radius) - u.heading * u.radius, -u.heading * randf_range(20, 90) + Vector2(0, randf_range(-45, -5)), randf_range(0.35, 0.7), randf_range(4.0, 8.0), DUST)
		if u.air_left > 0.0 and u.air_kind == "dug":
			if randf() < delta * 40.0:
				_emit(u.pos + Vector2(randf_range(-14, 14), 0), Vector2(randf_range(-50, 50), randf_range(-130, -50)), 0.45, randf_range(2.0, 4.5), EARTH, false, 420.0)
		elif u.air_left > 0.0 and u.air_kind == "rocket":
			var back := (u.prev_pos - u.pos).normalized()
			var tail := u.pos + back * u.radius * 2.6 - Vector2(0, UnitView.ROCKET_HEIGHT * 0.7)
			for i in int(ceilf(delta * 90.0)):
				_emit(tail, back.rotated(randf_range(-0.35, 0.35)) * randf_range(60, 200), randf_range(0.2, 0.4), randf_range(3.0, 6.0), FIRE.lerp(Color(1.0, 0.9, 0.4), randf()))
			if randf() < delta * 45.0:
				_emit(tail, back * 30.0 + Vector2(randf_range(-20, 20), -25), randf_range(0.7, 1.3), randf_range(6.0, 11.0), Color(0.75, 0.72, 0.66, 0.5))
		elif u.is_alive() and u.trick_windup > 0.0 and u.def.has("rocket"):
			if randf() < delta * 60.0:
				_emit(u.pos + Vector2(-u.facing * u.radius * 3.0, u.radius * 0.8), Vector2(-u.facing * randf_range(40, 140), randf_range(-70, 20)), 0.3, 2.0, FIRE.lightened(0.4), true, 160.0)
		elif u.is_alive() and (u.panic_left > 0.0 or ((u.def.has("ram") or u.def.has("stampede")) and u.state == SimUnit.State.MOVE)) and randf() < delta * minf(1.0, u.run_up / BattleSim.RAM_ROLL) * 60.0:
			_emit(u.pos + Vector2(-u.facing * u.radius * 1.4, u.radius + randf_range(-10, 6)), Vector2(-u.facing * randf_range(20, 90), randf_range(-40, -5)), randf_range(0.4, 0.8), randf_range(4.0, 8.0), DUST)


func _add_smoke(at: Vector2) -> void:
	_emit(at, Vector2(randf_range(-12, 12), randf_range(-70, -35)), randf_range(0.6, 1.1), randf_range(5.0, 9.0), Color(0.12, 0.1, 0.09, 0.45))


func _shout(at: Vector2, text: String, size: float, color: Color) -> void:
	_shots.append({"kind": "shout", "pos": at, "text": text, "size": size, "color": color, "age": 0.0, "time": 0.9})


## A state begins. Most of them only need a small flourish, since the piece itself shows them.
func _add_state(id: String, at: Vector2, radius: float) -> void:
	match id:
		"burning":
			lit.emit(at, 110.0, FIRE, 0.5)
			for i in 8:
				_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(40, 130), 0.35, 3.0, FIRE.lightened(randf() * 0.4))
		"frozen":
			_shots.append({"kind": "ring", "pos": at, "size": radius * 3.4, "color": Color.WHITE, "age": 0.0, "time": 0.35})
			for i in 12:
				_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(50, 150), 0.4, 2.5, FROST.lightened(0.4))
			_hold = maxf(_hold, HOLD_HIT)
		"giant":
			_add_burst(Burst.Kind.WAVE, at, radius * 3.0, Color(1.0, 0.45, 0.35), 0.6)
			thumped.emit(at, 0.6, 260.0)
			_hold = maxf(_hold, HOLD_BIG)
		"down":
			for i in 7:
				_emit(at + Vector2(0, radius), Vector2(randf_range(-110, 110), randf_range(-50, -5)), 0.4, randf_range(3.0, 6.0), DUST)
		"tarred":
			for i in 5:
				_emit(at + Vector2(0, radius), Vector2(randf_range(-60, 60), randf_range(-90, -30)), 0.4, 3.5, StateLook.TAR, false, 420.0)


func _watch_blasts() -> void:
	for effect in _sim.effects:
		if int(effect["tick"]) <= _last_tick:
			continue
		var at: Vector2 = effect["pos"]
		var radius := float(effect["radius"])
		match effect["kind"]:
			"bless":
				_add_wave(at, radius, HOLY, -60.0)
				continue
			"shield":
				_add_wave(at, radius, WARD, -30.0)
				continue
			"fear":
				_add_wave(at, radius, TERROR, 0.0)
				# It also goes off with nobody near, and then nothing should freeze.
				if _sim.units.any(func(u: SimUnit) -> bool: return u.fear_left > 0.0):
					_hold = maxf(_hold, HOLD_HIT)
				continue
			"charge":
				_shots.append({"kind": "ring", "pos": at, "size": radius * 1.6, "color": Color.WHITE, "age": 0.0, "time": 0.35})
				for i in 10:
					_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(60, 170), 0.45, randf_range(3.0, 5.0), DUST)
				_hold = maxf(_hold, HOLD_BIG)
				thumped.emit(at, 0.45, 170.0)
				continue
			"grow":
				_shots.append({"kind": "ring", "pos": at, "size": radius * 2.6, "color": HOLY, "age": 0.0, "time": 0.4})
				for i in 8:
					_emit(at + Vector2(randf_range(-1, 1) * radius, radius), Vector2(0, randf_range(-120, -60)), 0.5, 2.5, HOLY)
				continue
			"energy":
				_numbers.append({
					"text": "+%d" % int(effect.get("amount", 1)), "pos": at + Vector2(0, -radius * UnitView.DRAW_SCALE * 1.45 - 10.0), "drift": 0.0,
					"scale": 1.4, "color": Palette.ENERGY.lightened(0.35), "age": 0.0,
				})
				for i in 8:
					_emit(at, Vector2(randf_range(-30, 30), randf_range(-150, -70)), 0.6, 2.5, Palette.ENERGY.lightened(0.3))
				continue
			"capture":
				_add_wave(at, radius, Palette.SIDE[effect["side"]], -50.0)
				_shots.append({"kind": "shout", "pos": at + Vector2(0, -TowerView.RADIUS - 30.0), "text": "Tower taken!", "size": 22.0, "color": Palette.SIDE[effect["side"]].lightened(0.4), "age": 0.0, "time": 1.2})
				continue
			"tower_energy":
				_add_tower_energy(at + TowerView.GEM, effect["side"], effect["amount"])
				continue
			"lightning":
				_add_lightning(at, radius)
				thumped.emit(at, 0.6, 260.0)
				continue
			"rally":
				_shots.append({"kind": "ring", "pos": at, "size": radius * 2.8, "color": Color(Palette.ELITE, 0.5), "age": 0.0, "time": 0.4})
				continue
			"revive":
				_add_revival(at, radius)
				continue
			"steal":
				_numbers.append({
					"text": "Stolen!", "pos": at + Vector2(0, -radius * UnitView.DRAW_SCALE * 1.45 - 10.0), "drift": 0.0,
					"scale": 1.0, "color": Palette.ENERGY.lightened(0.35), "age": 0.0,
				})
				for i in 8:
					_emit(at, Vector2(randf_range(-60, 60), randf_range(-130, -50)), 0.5, 2.5, Palette.ENERGY.lightened(0.3))
				continue
			"hex":
				_add_wave(at, radius * 3.0, HEX, -40.0)
				_hold = maxf(_hold, HOLD_HIT)
				continue
			"plague":
				_add_wave(at, radius, HEX, -40.0)
				continue
			"mirror":
				_add_wave(at, radius * 2.5, FROST, -40.0)
				continue
			"ward":
				_add_wave(at, radius * 5.0, SOUL, -60.0)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"shout":
				_shots.append({"kind": "shout", "pos": at + Vector2(0, -radius * UnitView.DRAW_SCALE * 1.45 - 24.0), "text": effect["text"], "size": 22.0, "color": Palette.CREAM, "age": 0.0, "time": SHOUT_TIME})
				continue
			"breath":
				_add_breath(at, radius, effect["dir"], effect["angle"])
				continue
			"sweep":
				_shots.append({"kind": "sweep", "pos": at, "dir": effect["dir"], "angle": effect["angle"], "size": radius + 14.0, "color": Palette.STEEL, "age": 0.0, "time": 0.4})
				thumped.emit(at, 0.2, 140.0)
				continue
			"rescued":
				_shots.append({"kind": "shout", "pos": at + Vector2(0, -radius * UnitView.DRAW_SCALE - 22.0), "text": "Not today!", "size": 19.0, "color": HOLY.lightened(0.3), "age": 0.0, "time": 1.1})
				_shots.append({"kind": "ring", "pos": at, "size": radius * 2.6, "color": HOLY, "age": 0.0, "time": 0.35})
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"patched":
				_add_wave(at, radius * 2.8, Palette.HEAL, -50.0)
				continue
			"legs":
				_shots.append({"kind": "ring", "pos": at + Vector2(0, radius), "size": radius * 2.8, "color": DUST, "age": 0.0, "time": 0.4})
				for i in 12:
					_emit(at + Vector2(randf_range(-1, 1), 1) * radius, Vector2(randf_range(-80, 80), randf_range(-70, -15)), 0.5, randf_range(3.0, 6.0), DUST)
				continue
			"fired":
				for i in 16:
					_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(40, 140), randf_range(0.4, 0.8), randf_range(4.0, 8.0), DUST)
				thumped.emit(at, 0.45, 200.0)
				continue
			"launch":
				_add_burst(Burst.Kind.WAVE, at, 60.0, DUST, 0.5)
				for i in 16:
					_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(40, 140), randf_range(0.5, 0.9), randf_range(5.0, 10.0), Color(0.75, 0.72, 0.66, 0.6))
				lit.emit(at, 150.0, FIRE, 0.4)
				thumped.emit(at, 0.35, 170.0)
				continue
			"plant":
				for i in 14:
					_emit(at + Vector2(0, randf_range(-radius, radius)), Vector2(randf_range(-70, 70), randf_range(-80, -20)), 0.5, randf_range(3.0, 6.0), DUST)
				_hold = maxf(_hold, HOLD_HIT)
				thumped.emit(at, 0.6, 240.0)
				continue
			"block":
				_shots.append({"kind": "flash", "pos": at, "size": 14.0, "color": Palette.STEEL.lightened(0.3), "spin": randf() * PI, "age": 0.0, "time": 0.15})
				for i in 5:
					_emit(at, Vector2(randf_range(-120, 120), randf_range(-140, 20)), 0.3, 2.0, Color(1.0, 0.85, 0.45), true, 300.0)
				continue
			"strings":
				_add_wave(at, radius * 3.5, UnitView.STOLEN, -70.0)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"copies":
				_add_burst(Burst.Kind.WAVE, at, radius * 5.0, UnitView.GLASS, 0.6)
				lit.emit(at, 200.0, UnitView.GLASS, 0.6)
				for i in 16:
					_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(60, 200), randf_range(0.3, 0.6), 2.0, Color.WHITE, true)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"shatter":
				for i in 14:
					_shots.append({
						"kind": "shard", "pos": at + Vector2.from_angle(randf() * TAU) * radius * randf(), "dir": Vector2(randf_range(-150, 150), randf_range(-210, -40)),
						"spin": randf_range(-14, 14), "size": randf_range(5.0, 12.0), "color": UnitView.GLASS.lerp(Color.WHITE, randf() * 0.7), "age": 0.0, "time": randf_range(0.5, 0.8),
					})
				_shots.append({"kind": "flash", "pos": at, "size": 26.0, "color": Color.WHITE, "spin": randf() * PI, "age": 0.0, "time": 0.2})
				lit.emit(at, 110.0, UnitView.GLASS, 0.3)
				_hold = maxf(_hold, HOLD_HIT)
				continue
			"bones":
				for i in 4:
					_shots.append({"kind": "bone", "pos": effect["from"] + Vector2(randf_range(-9, 9), randf_range(-9, 9)), "end": at, "spin": randf_range(-16, 16), "size": randf_range(8.0, 13.0), "color": UnitView.BONE, "age": -0.05 * i, "time": 0.4})
				for i in 6:
					_emit(at + Vector2(randf_range(-1, 1), 1) * radius, Vector2(randf_range(-60, 60), randf_range(-70, -20)), 0.45, randf_range(2.0, 4.0), UnitView.BONE.darkened(0.2))
				continue
			"state":
				_add_state(effect["id"], at, radius)
				continue
			"brace":
				_shots.append({"kind": "flash", "pos": at, "size": 38.0, "color": Color.WHITE, "spin": randf() * PI, "age": 0.0, "time": 0.25})
				_shout(at + Vector2(0, -46), "Stopped!", 20.0, Palette.CREAM)
				for i in 12:
					_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(80, 220), 0.35, 2.0, Color(1.0, 0.85, 0.45), true, 260.0)
				thumped.emit(at, 0.5, 200.0)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"steam":
				for i in 14:
					_emit(at + Vector2(randf_range(-1, 1) * radius, 0), Vector2(randf_range(-30, 30), randf_range(-110, -40)), randf_range(0.5, 1.0), randf_range(6.0, 11.0), Color(1, 1, 1, 0.5))
				continue
			"smash":
				for i in 20:
					_shots.append({
						"kind": "shard", "pos": at + Vector2.from_angle(randf() * TAU) * radius * randf(), "dir": Vector2(randf_range(-260, 260), randf_range(-280, -40)),
						"spin": randf_range(-14, 14), "size": randf_range(8.0, 17.0), "color": StateLook.ICE.lerp(Color.WHITE, randf() * 0.6), "age": 0.0, "time": randf_range(0.5, 0.9),
					})
				_shots.append({"kind": "flash", "pos": at, "size": 46.0, "color": Color.WHITE, "spin": randf() * PI, "age": 0.0, "time": 0.25})
				lit.emit(at, 170.0, FROST, 0.4)
				thumped.emit(at, 0.6, 240.0)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"bowl":
				_shots.append({"kind": "flash", "pos": at, "size": 20.0, "color": Color.WHITE, "spin": randf() * PI, "age": 0.0, "time": 0.18})
				if effect["strike"]:
					_shout(at + Vector2(0, -78), "Strike!", 26.0, HOLY)
					thumped.emit(at, 0.5, 220.0)
					_hold = maxf(_hold, HOLD_BIG)
				continue
			"ignite":
				lit.emit(at, radius * 2.8, FIRE, 1.0)
				_add_burst(Burst.Kind.BOOM, at, radius * 0.8, FIRE, 0.6)
				for i in 24:
					_emit(at + Vector2.from_angle(randf() * TAU) * radius * randf(), Vector2(randf_range(-40, 40), randf_range(-230, -90)), randf_range(0.4, 0.8), randf_range(4.0, 8.0), FIRE.lerp(Color(1.0, 0.9, 0.4), randf()))
				thumped.emit(at, 0.4, 200.0)
				continue
			"slip":
				_shout(at + Vector2(0, -radius * 2.0 - 12.0), "Whoops!", 16.0, FROST.lightened(0.5))
				continue
			"splat":
				var wet: Color = StateLook.BEER if effect["look"] == "drunk" else StateLook.TAR
				_add_burst(Burst.Kind.WAVE, at, radius, wet, 0.6)
				for i in 30:
					var out := Vector2.from_angle(randf() * TAU)
					_emit(at + out * radius * 0.2, out * randf_range(60, 260) + Vector2(0, -80), randf_range(0.4, 0.8), randf_range(3.0, 6.5), wet.lightened(randf() * 0.3), false, 420.0)
				for i in 7:
					_shots.append({"kind": "shard", "pos": at, "dir": Vector2(randf_range(-190, 190), randf_range(-240, -60)), "spin": randf_range(-14, 14), "size": 9.0, "color": UnitView.SHIELD_WOOD, "age": 0.0, "time": 0.6})
				thumped.emit(at, 0.35, 180.0)
				continue
			"feed":
				_shots.append({"kind": "mote", "pos": effect["from"], "end": at, "size": 7.0, "color": Color(1.0, 0.4, 0.3), "age": 0.0, "time": 0.25})
				continue
			"oops":
				_shout(at + Vector2(0, -radius * 2.0 - 10.0), "Oops!", 16.0, StateLook.BEER)
				continue
			"panic":
				_shots.append({"kind": "shout", "pos": at + Vector2(0, -radius * UnitView.DRAW_SCALE - 26.0), "text": "Panic!", "size": 26.0, "color": Palette.FLEE_MARK.lightened(0.25), "age": 0.0, "time": 1.5})
				for i in 3:
					_shots.append({"kind": "ring", "pos": at, "size": radius * (3.0 + i * 1.4), "color": Palette.CREAM, "age": -0.12 * i, "time": 0.45})
				thumped.emit(at, 0.8, 380.0)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"trample":
				_shots.append({"kind": "ring", "pos": at, "size": radius * 3.0, "color": Color.WHITE, "age": 0.0, "time": 0.3})
				for i in 10:
					_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(60, 190), 0.45, randf_range(3.0, 6.0), DUST)
				_hold = maxf(_hold, HOLD_HIT)
				thumped.emit(at, 0.4, 170.0)
				continue
			"dive", "surface":
				var up: bool = effect["kind"] == "surface"
				for i in 26 if up else 14:
					_emit(at + Vector2(randf_range(-1, 1) * radius, 4), Vector2(randf_range(-130, 130), randf_range(-330, -90) * (1.0 if up else 0.6)), randf_range(0.5, 0.9), randf_range(3.0, 7.0), EARTH.lightened(randf() * 0.2), false, 620.0)
				if up:
					_shots.append({"kind": "ring", "pos": at, "size": radius * 3.5, "color": DUST, "age": 0.0, "time": 0.35})
					thumped.emit(at, 0.55, 240.0)
				continue
			"chain":
				_add_chain(effect["points"])
				continue
			"hurl":
				_shots.append({"kind": "ring", "pos": at, "size": radius * 2.6, "color": DUST, "age": 0.0, "time": 0.3})
				thumped.emit(at, 0.35, 160.0)
				continue
			"crash":
				add_landing(at, radius)
				thumped.emit(at, 0.7, 300.0)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"hooked":
				_shots.append({"kind": "flash", "pos": at, "size": 24.0, "color": Color.WHITE, "spin": randf() * PI, "age": 0.0, "time": 0.2})
				_shots.append({"kind": "ring", "pos": at, "size": radius * 2.4, "color": Palette.STEEL, "age": 0.0, "time": 0.3})
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"snatch":
				_shots.append({"kind": "shout", "pos": at + Vector2(0, -radius * UnitView.DRAW_SCALE - 22.0), "text": "Body stolen!", "size": 18.0, "color": UnitView.STOLEN.lightened(0.45), "age": 0.0, "time": 1.2})
				_add_burst(Burst.Kind.WAVE, at, radius * 4.0, UnitView.STOLEN, 0.7)
				lit.emit(at, 170.0, UnitView.STOLEN, 0.7)
				for i in 7:
					_shots.append({"kind": "mote", "pos": effect["from"] + Vector2(randf_range(-12, 12), randf_range(-12, 12)), "end": at, "size": 4.0, "color": UnitView.STOLEN, "age": -0.04 * i, "time": 0.4})
				for i in 16:
					var out := Vector2.from_angle(randf() * TAU)
					_emit(at + out * radius, out * randf_range(20.0, 90.0) + Vector2(0, -45), randf_range(0.5, 0.9), randf_range(4.0, 9.0), SMOKE.lerp(UnitView.STOLEN, randf() * 0.5))
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"smoke":
				_add_burst(Burst.Kind.WAVE, at, 70.0, SMOKE, 0.6)
				for i in 26:
					var out := Vector2.from_angle(randf() * TAU)
					_emit(at + out * randf_range(2.0, 14.0), out * randf_range(20.0, 130.0) + Vector2(0, -35), randf_range(0.6, 1.2), randf_range(7.0, 14.0), SMOKE.lightened(randf() * 0.2))
				continue
			"alarm":
				_add_wave(at, radius, Palette.SIDE[effect["side"]], -40.0)
				_shots.append({"kind": "shout", "pos": at + Vector2(0, -90.0), "text": "To arms!", "size": 30.0, "color": Palette.SIDE[effect["side"]].lightened(0.45), "age": 0.0, "time": SHOUT_TIME})
				thumped.emit(at, 1.0, 700.0)
				_hold = maxf(_hold, HOLD_BIG)
				continue
			"slam":
				thumped.emit(at, 1.0, 700.0)
				_hold = maxf(_hold, HOLD_BIG)
				_add_wave(at, radius, Color.WHITE, 0.0)
				for i in 30:
					var out := Vector2.from_angle(randf() * TAU)
					_emit(at + out * radius * 0.3, out * Vector2(1.0, 0.5) * randf_range(120, 380), randf_range(0.4, 0.8), randf_range(4.0, 8.0), DUST)
				continue
			"explosion":
				_hold = maxf(_hold, HOLD_BIG)
				thumped.emit(at, 0.75, radius * 3.5)
			"splash":
				if effect["look"] == "frost":
					_add_wave(at, radius, FROST, -30.0)
					for i in 12:
						_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(1.0, 3.0) * radius, 0.4, 2.5, FROST.lightened(0.4), true, 200.0)
					continue
				thumped.emit(at, 0.25, radius * 2.0)
		lit.emit(at, maxf(110.0, radius * 2.6), Palette.EXPLOSION, 0.55)
		_add_burst(Burst.Kind.BOOM, at, radius, Palette.EXPLOSION, BLAST_TIME)
		for i in 16:
			_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(2.0, 5.0) * radius, randf_range(0.25, 0.5), 2.5, Palette.EXPLOSION.lightened(0.25), true, 200.0)


## Dust thrown up all around something heavy that just landed.
func add_landing(at: Vector2, radius: float) -> void:
	_add_burst(Burst.Kind.WAVE, at, radius, DUST, 0.75)
	for i in 34:
		var out := Vector2.from_angle(randf() * TAU)
		_emit(at + out * radius * 0.2, out * Vector2(1.0, 0.5) * randf_range(120, 380), randf_range(0.4, 0.85), randf_range(3.0, 7.0), DUST)


## The light of glowing shots in flight: {"pos", "reach", "color"}.
func carried_lights() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: BattleSim.Projectile in _tracked:
		var info: Dictionary = _tracked[p]
		if ORBS.has(info["kind"]):
			out.append({"pos": _projectile_point(p, info), "reach": 75.0, "color": ORBS[info["kind"]]})
	return out


func _add_tower_energy(from: Vector2, side: int, amount: float) -> void:
	_numbers.append({"text": "+%s" % EnergyTower.number_text(amount), "pos": from + Vector2(0, -20), "drift": 0.0, "scale": 1.4, "color": Palette.ENERGY.lightened(0.35), "age": 0.0})
	for i in 5:
		_shots.append({"kind": "mote", "pos": from, "end": ENERGY_BARS[side] + Vector2(randf_range(-60, 60), 0), "size": randf_range(3.0, 4.5), "color": Palette.ENERGY, "age": -0.05 * i, "time": 0.7})


## A ground wave out to `radius`, with sparks that rise at `lift`.
func _add_wave(at: Vector2, radius: float, color: Color, lift: float) -> void:
	lit.emit(at, radius * 1.4, color, 0.6)
	_add_burst(Burst.Kind.WAVE, at, radius, color, 0.75)
	for i in 18:
		var spot := Vector2.from_angle(TAU * i / 18.0) * radius
		_emit(at + spot * 0.5, spot * 1.4 + Vector2(0, lift), randf_range(0.4, 0.7), randf_range(2.0, 3.5), color)


func _add_breath(at: Vector2, reach: float, dir: Vector2, half: float) -> void:
	_hold = maxf(_hold, HOLD_BIG)
	for share: float in [0.3, 0.75]:
		lit.emit(at + dir * reach * share, reach * 0.9, FIRE, 0.8)
	_shots.append({"kind": "scorch", "pos": at, "dir": dir, "angle": half, "size": reach, "color": FIRE, "age": 0.0, "time": 0.6})
	for i in 70:
		var ray := dir.rotated(randf_range(-half, half))
		var color := FIRE.lerp(Color(1.0, 0.9, 0.4), randf())
		# Particles slow down by a factor of e every third of a second, so three times the reach gets them to the end.
		_emit(at + ray * 30.0, ray * reach * randf_range(1.0, 3.0), randf_range(0.4, 0.8), randf_range(4.0, 9.0), color)


func _add_lightning(at: Vector2, radius: float) -> void:
	lit.emit(at, 330.0, LIGHTNING, 0.45)
	_hold = maxf(_hold, HOLD_BIG)
	var points := PackedVector2Array([at])
	while points[-1].y > -20.0:
		points.append(points[-1] + Vector2(randf_range(-26, 26), randf_range(-46, -24)))
	_shots.append({"kind": "lightning", "pos": at, "points": points, "size": radius, "color": LIGHTNING, "age": 0.0, "time": 0.35})
	_shots.append({"kind": "ring", "pos": at, "size": radius * 3.0, "color": LIGHTNING, "age": 0.0, "time": 0.35})
	for i in 14:
		_emit(at, Vector2.from_angle(randf() * TAU) * randf_range(90, 260), randf_range(0.2, 0.4), 2.0, LIGHTNING.lightened(0.3), true, 200.0)


## Lightning that runs from one unit to the next, quickly enough to be one bolt and slowly enough to follow.
func _add_chain(points: Array) -> void:
	_hold = maxf(_hold, HOLD_HIT)
	for i in points.size() - 1:
		var from: Vector2 = points[i]
		var to: Vector2 = points[i + 1]
		var steps := maxi(3, int(from.distance_to(to) / 16.0))
		var normal := (to - from).normalized().orthogonal()
		var path := PackedVector2Array([from])
		for step in range(1, steps):
			path.append(from.lerp(to, float(step) / steps) + normal * randf_range(-10, 10))
		path.append(to)
		_shots.append({"kind": "lightning", "pos": to, "points": path, "size": 12.0, "color": LIGHTNING, "age": -0.07 * i, "time": 0.4})
		_shots.append({"kind": "ring", "pos": to, "size": 30.0, "color": LIGHTNING, "age": -0.07 * i, "time": 0.35})
		lit.emit(to, 130.0, LIGHTNING, 0.4)
		for spark in 5:
			_emit(to, Vector2.from_angle(randf() * TAU) * randf_range(80, 210), randf_range(0.2, 0.4), 2.0, LIGHTNING.lightened(0.3), true, 200.0)


## A pillar of fire around a unit that refuses to die.
func _add_revival(at: Vector2, radius: float) -> void:
	lit.emit(at, 230.0, FIRE, 0.9)
	_hold = maxf(_hold, HOLD_BIG)
	_shots.append({"kind": "deploy", "pos": at + Vector2(0, radius), "size": radius * 2.2, "color": Palette.EXPLOSION, "age": 0.0, "time": 0.8})
	for i in 26:
		var offset := Vector2(randf_range(-1, 1), randf_range(-0.2, 0.8)) * radius * 1.6
		_emit(at + offset, Vector2(randf_range(-25, 25), randf_range(-190, -70)), randf_range(0.5, 0.95), randf_range(2.5, 5.0), Palette.EXPLOSION.lightened(randf() * 0.35))


func _emit(at: Vector2, velocity: Vector2, life: float, size: float, color: Color, streak := false, gravity := 0.0) -> void:
	var p := Particle.new()
	p.pos = at
	p.velocity = velocity
	p.life = life
	p.max_life = life
	p.size = size
	p.color = color
	p.streak = streak
	p.gravity = gravity
	_particles.append(p)


func _draw() -> void:
	if _sim == null:
		return
	for u in _sim.units:
		if u.is_alive() and u.breath_windup > 0.0:
			_draw_breath_warning(u)
		if u.is_alive() and u.warded:
			_draw_tethers(u)
		if u.is_alive() and u.puppeteer:
			_draw_strings(u, u.puppeteer)
		if u.is_alive() and u.cargo:
			if u.def.has("rescue"):
				_draw_crook(u, u.cargo)
			elif u.def.has("hook"):
				_draw_hook(u, u.cargo)
			elif u.trick_windup > 0.0 and u.def.has("copies"):
				_draw_mirror(u, u.cargo)
			elif u.trick_windup > 0.0 and u.def.has("hurl"):
				_draw_hurl_warning(u)
	for lob in _sim.lobs:
		_draw_lob(lob)
	for shot in _shots:
		_draw_shot(shot)
	for p: BattleSim.Projectile in _tracked:
		_draw_projectile(p, _tracked[p])
	for p in _particles:
		var fade := p.life / p.max_life
		var color := Color(p.color, p.color.a * fade)
		if p.streak:
			_draw_taper(p.pos, p.pos - p.velocity * 0.07, p.size * 0.6, color)
		else:
			draw_circle(p.pos, p.size * (0.4 + 0.6 * fade), color, true, -1.0, true)
	for number in _numbers:
		_draw_number(number)


## Where the fire is about to go, filling up as the dragon draws breath.
func _draw_breath_warning(u: SimUnit) -> void:
	var cfg: Dictionary = u.def["breath"]
	var half := deg_to_rad(float(cfg["angle"])) * 0.5
	var filled := 1.0 - u.breath_windup / float(cfg["windup"])
	draw_colored_polygon(_cone(u.pos, u.breath_dir, half, float(cfg["range"])), Color(FIRE, 0.16))
	draw_colored_polygon(_cone(u.pos, u.breath_dir, half, float(cfg["range"]) * maxf(0.05, filled)), Color(FIRE, 0.22))


## A shepherd's crook, long enough to reach anybody, around the neck of whoever is being pulled out.
func _draw_crook(u: SimUnit, friend: SimUnit) -> void:
	var from := u.prev_pos.lerp(u.pos, _alpha) + Vector2(u.facing * u.radius * 0.8, -4.0)
	var done := 1.0 - friend.air_left / friend.air_time if friend.air_left > 0.0 else 1.0
	var to := friend.prev_pos.lerp(friend.pos, _alpha) - Vector2(0, UnitView.RESCUE_HEIGHT * sin(PI * done))
	if from.distance_to(to) < 12.0:
		return
	var dir := (to - from).normalized()
	var loop := friend.radius * UnitView.DRAW_SCALE * 0.95
	var staff := PackedVector2Array([from - dir * 26.0, to - dir * loop * 0.6 + dir.orthogonal() * loop])
	for i in 11:
		staff.append(to + (dir.orthogonal() * loop).rotated(PI * 1.15 * i / 10.0))
	draw_polyline(staff, Palette.INK, 9.0, true)
	draw_polyline(staff, HOLY.lerp(UnitView.SHIELD_WOOD, 0.35), 5.5, true)


## The chain runs out to its catch, bites, and then hauls it in.
func _draw_hook(u: SimUnit, prey: SimUnit) -> void:
	var from := u.prev_pos.lerp(u.pos, _alpha) + Vector2(u.facing * u.radius, -4.0)
	var to := prey.prev_pos.lerp(prey.pos, _alpha)
	var slack := 0.0
	if u.trick_windup > 0.0:
		var out := clampf(1.0 - (u.trick_windup - _alpha * BattleSim.DT) / float(u.def["hook"]["windup"]), 0.0, 1.0)
		slack = 16.0 * (1.0 - out)
		to = from.lerp(to, out)
	var length := from.distance_to(to)
	if length < 4.0:
		return
	var dir := (to - from) / length
	var normal := dir.orthogonal()
	var links := maxi(2, int(length / 9.0))
	var before := from
	for i in range(1, links + 1):
		var s := float(i) / links
		var at := from.lerp(to, s) + normal * sin(s * 11.0) * slack * sin(PI * s)
		# Every other link is seen from its edge.
		draw_line(before, at, Color(Palette.INK, 0.85), 7.0 if i % 2 == 0 else 4.5, true)
		draw_line(before, at, Palette.STEEL, 4.0 if i % 2 == 0 else 2.0, true)
		before = at
	# The hook: a shank and a barb that curls back.
	var barb := PackedVector2Array()
	for i in 13:
		barb.append(to + dir * 5.0 + dir.rotated(-1.3 + 4.0 * i / 12.0) * 11.0)
	draw_polyline(barb, Palette.INK, 7.0, true)
	draw_polyline(barb, Palette.STEEL.lightened(0.25), 4.0, true)


## A puppet hangs from a wooden cross above its head, and the cross follows the puppeteer's hands.
func _draw_strings(u: SimUnit, master: SimUnit) -> void:
	var at := u.prev_pos.lerp(u.pos, _alpha)
	var size := u.radius * UnitView.DRAW_SCALE
	var time := _sim.elapsed() + _alpha * BattleSim.DT
	var cross := at + Vector2(sin(time * 5.0) * 7.0, -size * 1.2 - 48.0 + sin(time * 9.0) * 4.0)
	var turn := sin(time * 7.0) * 0.22
	var arm := Vector2.from_angle(turn) * 24.0
	var depth := Vector2.from_angle(turn + 0.9) * 13.0
	for pair: Array in [[-arm, Vector2(-0.85, -0.1)], [arm, Vector2(0.85, -0.1)], [-depth, Vector2(-0.4, 0.6)], [depth, Vector2(0.4, 0.6)]]:
		draw_line(cross + pair[0], at + pair[1] * size, Color(Palette.INK, 0.5), 3.0, true)
		draw_line(cross + pair[0], at + pair[1] * size, Color(Palette.CREAM, 0.95), 1.3, true)
	var hands := master.prev_pos.lerp(master.pos, _alpha) + Vector2(master.facing * master.radius, -master.radius * 1.6)
	var middle := (hands + cross) * 0.5 - Vector2(0, 40)
	for strand in 2:
		var points := PackedVector2Array()
		for i in 21:
			var s := i / 20.0
			points.append(hands.lerp(middle, s).lerp(middle.lerp(cross, s), s) + Vector2(0, sin(s * 9.0 + time * 6.0 + strand * 2.0) * 3.0 * sin(PI * s)))
		draw_polyline(points, Color(UnitView.STOLEN, 0.3), 5.0, true)
		draw_polyline(points, Color(UnitView.STOLEN.lightened(0.4), 0.9), 1.4, true)
	for bar: Vector2 in [depth, arm]:
		draw_line(cross - bar, cross + bar, Palette.INK, 8.0, true)
		draw_line(cross - bar, cross + bar, UnitView.SHIELD_WOOD.lightened(0.15), 5.0, true)


## A dashed arc to where the unit held overhead is about to land.
func _draw_hurl_warning(u: SimUnit) -> void:
	var mark := _sim._hurl_mark(u, float(u.def["hurl"]["distance"]))
	if mark == null:
		return
	var from := u.pos - Vector2(0, u.radius * UnitView.DRAW_SCALE * 1.6)
	var color: Color = Palette.SIDE[u.side].lightened(0.35)
	for i in 16:
		var a := (i + 0.15) / 16.0
		var b := (i + 0.65) / 16.0
		draw_line(from.lerp(mark.pos, a) - Vector2(0, UnitView.HURL_HEIGHT * sin(PI * a)), from.lerp(mark.pos, b) - Vector2(0, UnitView.HURL_HEIGHT * sin(PI * b)), Color(color, 0.55), 2.5, true)
	_draw_ground_ring(mark.pos + Vector2(0, mark.radius), float(u.def["hurl"]["radius"]), Color(color, 0.8), 2.5)


## A barrel that tumbles through the air, and a ring where it comes down.
func _draw_lob(lob: Dictionary) -> void:
	var done := clampf(1.0 - (float(lob["left"]) - _alpha * BattleSim.DT) / float(lob["time"]), 0.0, 1.0)
	var cfg: Dictionary = lob["cfg"]
	var beer: bool = cfg["gives"] == "drunk"
	var ground: Vector2 = lob["from"].lerp(lob["to"], done)
	draw_circle(ground, 9.0, Color(0, 0, 0, 0.3), true, -1.0, true)
	draw_arc(lob["to"], float(cfg["radius"]), 0.0, TAU, 48, Color(StateLook.BEER if beer else StateLook.TAR, 0.35 + 0.5 * done), 2.5, true)
	draw_set_transform(ground - Vector2(0, 20.0 + 110.0 * sin(PI * done)), done * TAU * 1.5)
	var staves := PackedVector2Array([Vector2(-11, -15), Vector2(11, -15), Vector2(15, 0), Vector2(11, 15), Vector2(-11, 15), Vector2(-15, 0)])
	draw_colored_polygon(staves, UnitView.SHIELD_WOOD.lightened(0.2) if beer else StateLook.TAR.lightened(0.1))
	for y: float in [-8.0, 8.0]:
		draw_line(Vector2(-13, y), Vector2(13, y), StateLook.BEER if beer else Palette.STEEL, 3.0, true)
	staves.append(staves[0])
	draw_polyline(staves, Palette.INK, 2.5, true)
	draw_set_transform(Vector2.ZERO)


## A tall mirror beside the ally that is about to be copied, and the light that the witch throws on it.
func _draw_mirror(u: SimUnit, ally: SimUnit) -> void:
	var done := 1.0 - u.trick_windup / float(u.def["copies"]["windup"])
	var size := ally.radius * UnitView.DRAW_SCALE * 1.7
	draw_colored_polygon(PackedVector2Array([u.pos + Vector2(0, -8), ally.pos + Vector2(0, -size), ally.pos + Vector2(0, size)]), Color(UnitView.GLASS, 0.22))
	draw_set_transform(ally.pos, 0.0, Vector2(maxf(0.05, 0.75 * ease(done, 0.4)), 1.0))
	draw_circle(Vector2.ZERO, size, Color(UnitView.GLASS, 0.3), true, -1.0, true)
	draw_arc(Vector2.ZERO, size, 0.0, TAU, 48, Palette.INK, 8.0, true)
	draw_arc(Vector2.ZERO, size, 0.0, TAU, 48, HOLY, 4.0, true)
	draw_set_transform(Vector2.ZERO)


func _cone(at: Vector2, dir: Vector2, half: float, reach: float) -> PackedVector2Array:
	var points := PackedVector2Array([at])
	for i in 13:
		points.append(at + dir.rotated(lerpf(-half, half, i / 12.0)) * reach)
	return points


## Threads of soul light from the things that guard a unit.
func _draw_tethers(u: SimUnit) -> void:
	for a in _sim.units:
		if a.owner_uid != u.uid or not a.is_alive() or a.def_id != "soul_candle":
			continue
		var points := PackedVector2Array()
		var normal := (u.pos - a.pos).normalized().orthogonal()
		for i in 25:
			var s := i / 24.0
			points.append(a.pos.lerp(u.pos, s) + normal * sin(s * 14.0 - _sim.tick * 0.35) * 5.0 * sin(PI * s))
		draw_polyline(points, Color(SOUL, 0.25), 6.0, true)
		draw_polyline(points, Color(SOUL, 0.85), 1.5, true)


## Pops in oversized, settles, then floats up and fades over its second half.
func _draw_number(number: Dictionary) -> void:
	var age: float = number["age"]
	var t := age / NUMBER_TIME
	var fade := minf(1.0, (1.0 - t) * 2.0)
	var pop := 1.0 + 0.5 * (1.0 - minf(1.0, age / NUMBER_POP_TIME))
	var color: Color = number["color"]
	var font := ThemeDB.fallback_font
	draw_set_transform(_number_point(number), 0.0, Vector2.ONE * number["scale"] * pop)
	draw_string_outline(font, Vector2(-30, 0), number["text"], HORIZONTAL_ALIGNMENT_CENTER, 60, NUMBER_FONT_SIZE, 5, Color(0, 0, 0, 0.8 * fade))
	draw_string(font, Vector2(-30, 0), number["text"], HORIZONTAL_ALIGNMENT_CENTER, 60, NUMBER_FONT_SIZE, Color(color, fade))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_shot(shot: Dictionary) -> void:
	var t: float = shot["age"] / shot["time"]
	if t < 0.0:
		return
	var fade := 1.0 - t
	var pos: Vector2 = shot["pos"]
	var size: float = shot["size"]
	var color: Color = shot["color"]
	match shot["kind"]:
		"swing":
			_draw_swing(pos, shot["dir"], size, color, shot["flip"], t)
		"sweep":
			_draw_sweep(pos, shot["dir"], shot["angle"], size, color, t)
		"thrust":
			var dir: Vector2 = shot["dir"]
			var tip := pos + dir * size * (1.4 + 1.8 * minf(1.0, t * 2.5))
			var neck := tip - dir * size * 0.75
			_draw_taper(neck, tip, size * 0.24, Color(color, fade))
			_draw_taper(neck, pos + dir * size * 0.5, size * 0.24, Color(color, 0.6 * fade))
		"ring":
			draw_arc(pos, size * (0.4 + 0.6 * ease(t, 0.4)), 0.0, TAU, 32, Color(color, color.a * fade), 1.0 + 2.5 * fade, true)
		"mote":
			if t > 0.0:
				var path := pos.lerp(shot["end"], ease(t, 1.8)) - Vector2(0, 30.0 * sin(PI * t))
				var behind := pos.lerp(shot["end"], ease(maxf(0.0, t - 0.08), 1.8)) - Vector2(0, 30.0 * sin(PI * maxf(0.0, t - 0.08)))
				_draw_taper(path, behind, size, Color(color, 0.45))
				draw_circle(path, size * 1.8, Color(color, 0.3), true, -1.0, true)
				draw_circle(path, size * 0.8, color.lightened(0.55), true, -1.0, true)
		"shard":
			var spot: Vector2 = pos + shot["dir"] * shot["age"] + Vector2(0, 460.0 * shot["age"] * shot["age"])
			var turn: float = shot["spin"] * shot["age"]
			var glass := PackedVector2Array([spot + Vector2(-0.6, 0.5).rotated(turn) * size, spot + Vector2(0.9, 0.2).rotated(turn) * size, spot + Vector2(-0.1, -0.9).rotated(turn) * size])
			draw_colored_polygon(glass, Color(color, 0.85 * minf(1.0, fade * 2.0)))
			glass.append(glass[0])
			draw_polyline(glass, Color(1, 1, 1, minf(1.0, fade * 2.0)), 1.0, true)
		"bone":
			var at := pos.lerp(shot["end"], ease(t, 1.8)) - Vector2(0, 45.0 * sin(PI * t))
			var half := Vector2.from_angle(shot["spin"] * shot["age"]) * size * 0.5
			for thick: float in [7.0, 4.0]:
				var tint := Palette.INK if thick > 5.0 else color
				draw_line(at - half, at + half, tint, thick, true)
				draw_circle(at - half, thick * 0.75, tint, true, -1.0, true)
				draw_circle(at + half, thick * 0.75, tint, true, -1.0, true)
		"flash":
			for i in 2:
				var arm := Vector2.from_angle(shot["spin"] + i * PI * 0.5) * size * (0.6 + 0.4 * t)
				_draw_taper(pos, pos + arm, size * 0.22 * fade, Color(color, fade))
				_draw_taper(pos, pos - arm, size * 0.22 * fade, Color(color, fade))
			draw_circle(pos, size * 0.35 * fade, Color(1, 1, 1, fade), true, -1.0, true)
		"scorch":
			draw_colored_polygon(_cone(pos, shot["dir"], shot["angle"], size * ease(t, 0.3) + 1.0), Color(color, 0.45 * fade))
		"shout":
			var font := UiKit.heading_font
			var line: String = shot["text"]
			var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size)).x
			# Stays on screen for bosses near the edge.
			var from := Vector2(clampf(pos.x - width * 0.5, 12.0, 1268.0 - width), pos.y - 10.0 * ease(t, 0.3))
			var solid := minf(1.0, fade * 4.0)
			draw_string_outline(font, from, line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size), 7, Color(0, 0, 0, 0.8 * solid))
			draw_string(font, from, line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size), Color(color, solid))
		"lightning":
			draw_polyline(shot["points"], Color(color, 0.35 * fade), 12.0, true)
			draw_polyline(shot["points"], Color(1, 1, 1, fade), 1.0 + 3.0 * fade, true)
		"deploy":
			_draw_beam(pos, size * (1.1 - 0.7 * t), Color(color, 0.75 * fade))
			_draw_ground_ring(pos, size * (0.6 + 1.7 * ease(t, 0.4)), Color(color, fade), 1.0 + 3.0 * fade)
		"summon":
			var ring_color := Color(color, minf(1.0, fade * 1.6))
			var radius := size * ease(minf(1.0, t * 3.0), 0.4)
			_draw_ground_ring(pos, radius, ring_color, 2.5)
			_draw_ground_ring(pos, radius * 0.65, Color(ring_color, ring_color.a * 0.6), 1.5)
			for i in 6:
				var spoke := Vector2.from_angle(TAU * i / 6.0 + t * 3.0) * Vector2(1.0, 0.4) * radius
				draw_circle(pos + spoke, 2.5, ring_color, true, -1.0, true)
		"heal":
			var end: Vector2 = shot["end"]
			var middle := (pos + end) * 0.5 - Vector2(0, 24)
			var points := PackedVector2Array()
			for i in 17:
				var s := i / 16.0
				points.append(pos.lerp(middle, s).lerp(middle.lerp(end, s), s))
			draw_polyline(points, Color(color, 0.25 * fade), 6.0, true)
			draw_polyline(points, Color(color.lightened(0.4), 0.8 * fade), 2.0, true)


func _draw_ground_ring(pos: Vector2, radius: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 33:
		var angle := TAU * i / 32.0
		points.append(pos + Vector2(cos(angle), sin(angle) * 0.4) * radius)
	draw_polyline(points, color, width, true)


## A column of light, brightest at the ground and fading out upward and toward its sides.
func _draw_beam(pos: Vector2, half_width: float, color: Color) -> void:
	var up := Vector2(0, -130)
	var clear := Color(color, 0.0)
	for side: float in [-1.0, 1.0]:
		var edge := pos + Vector2(side * half_width, 0)
		draw_primitive(PackedVector2Array([pos, edge, edge + up, pos + up]), PackedColorArray([color, clear, clear, clear]), PackedVector2Array())


## A crescent that sweeps past the target, brightest at its leading edge.
func _draw_swing(pos: Vector2, dir: Vector2, size: float, color: Color, flip: float, t: float) -> void:
	var lead := ease(minf(1.0, t * 1.7), 0.5)
	var tail := lead * clampf((t - 0.35) / 0.65, 0.0, 1.0)
	var alpha := 1.0 - t * t
	var outer := size * 1.85
	var points: Array[Vector2] = []
	var inner_points: Array[Vector2] = []
	for i in SWING_STEPS + 1:
		var s := float(i) / SWING_STEPS
		var ray := Vector2.from_angle(dir.angle() + flip * (lerpf(tail, lead, s) - 0.5) * SWING_ARC)
		points.append(pos + ray * outer)
		inner_points.append(pos + ray * (outer - size * 0.85 * sin(PI * pow(s, 1.5))))
	for i in SWING_STEPS:
		var from := Color(color, alpha * sqrt(float(i) / SWING_STEPS))
		var to := Color(color, alpha * sqrt(float(i + 1) / SWING_STEPS))
		draw_primitive(
			PackedVector2Array([points[i], points[i + 1], inner_points[i + 1], inner_points[i]]),
			PackedColorArray([from, to, Color(to, to.a * 0.3), Color(from, from.a * 0.3)]),
			PackedVector2Array())


## A blade that travels the whole arc it hits, with the area behind it lit up.
func _draw_sweep(pos: Vector2, dir: Vector2, half: float, reach: float, color: Color, t: float) -> void:
	var lead := lerpf(-half, half, ease(minf(1.0, t * 1.6), 0.6))
	var tail := lerpf(-half, half, clampf((t - 0.3) / 0.7, 0.0, 1.0))
	var fade := 1.0 - t * t
	var from := dir.angle()
	for i in 20:
		var a := Vector2.from_angle(from + lerpf(tail, lead, i / 20.0))
		var b := Vector2.from_angle(from + lerpf(tail, lead, (i + 1) / 20.0))
		var glow := fade * (i + 1) / 20.0
		draw_primitive(
			PackedVector2Array([pos + a * reach, pos + b * reach, pos + b * reach * 0.62, pos + a * reach * 0.62]),
			PackedColorArray([Color(color, glow), Color(color, glow), Color(color, 0.0), Color(color, 0.0)]), PackedVector2Array())


## A spike: wide at `from`, pointed at `to`.
func _draw_taper(from: Vector2, to: Vector2, half_width: float, color: Color) -> void:
	var normal := (to - from).normalized().orthogonal() * half_width
	draw_primitive(PackedVector2Array([from + normal, to, from - normal]), PackedColorArray([color, color, color]), PackedVector2Array())


## Where a projectile appears on screen. Bombs are lobbed; the sim itself moves them in a straight line.
func _projectile_point(p: BattleSim.Projectile, info: Dictionary) -> Vector2:
	var at := p.prev_pos.lerp(p.pos, _alpha)
	if info["kind"] != "bomb" or p.target == null:
		return at
	var flown := at.distance_to(info["start"])
	var total := flown + at.distance_to(p.goal())
	return at - Vector2(0, sin(PI * flown / maxf(total, 1.0)) * total * BOMB_LOB)


func _draw_projectile(p: BattleSim.Projectile, info: Dictionary) -> void:
	var tip := _projectile_point(p, info)
	var dir: Vector2 = info["dir"]
	var flown := tip.distance_to(info["start"])
	match info["kind"]:
		"bomb":
			draw_circle(p.prev_pos.lerp(p.pos, _alpha) + Vector2(0, 12), 4.0, Color(0, 0, 0, 0.3), true, -1.0, true)
			draw_circle(tip, 6.0, Color(0.15, 0.15, 0.15), true, -1.0, true)
			draw_circle(tip + Vector2(-2, -2), 1.8, Color(1, 1, 1, 0.45), true, -1.0, true)
			draw_circle(tip + Vector2(3, -6), 2.5, Palette.EXPLOSION, true, -1.0, true)
		"bolt", "frost", "poison", "fire":
			var glow: Color = ORBS[info["kind"]]
			_draw_taper(tip, tip - dir * minf(flown, 46.0), 4.5, Color(glow, 0.55))
			draw_circle(tip, 8.0, Color(glow, 0.35), true, -1.0, true)
			draw_circle(tip, 4.0, Color.WHITE, true, -1.0, true)
		_:
			var shaft := 22.0 if info["kind"] == "spear" else 14.0
			var tail := tip - dir * shaft
			var normal := dir.orthogonal() * 3.0
			_draw_taper(tail, tail - dir * minf(flown, 34.0), 2.0, Color(1, 1, 1, 0.3))
			draw_line(tail, tip, Palette.BOW, 2.5 if info["kind"] == "spear" else 2.0, true)
			draw_colored_polygon(PackedVector2Array([tip + dir * 6.0, tip + normal, tip - normal]), Palette.STEEL)
			if info["kind"] != "spear":
				draw_line(tail, tail - dir * 3.0 + normal, Color.WHITE, 1.0)
				draw_line(tail, tail - dir * 3.0 - normal, Color.WHITE, 1.0)
