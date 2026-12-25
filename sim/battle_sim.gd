class_name BattleSim
extends RefCounted
## Deterministic battle simulation. Same defs, decks and seed always give the same result.
## Rendering reads this state; it never writes to it.
## Each card deploys once. A side loses when it has no cards left and nobody on the field who can fight or heal.

const TICK_RATE := 20
const DT := 1.0 / TICK_RATE
const FIELD := Rect2(70, 160, 1140, 440)
const TIME_LIMIT := 120.0
const START_ENERGY := 4.0
const DEATH_LINGER_TICKS := 40
const EFFECT_TICKS := 10
const SPAWN_SPREAD := 150.0
const PROJECTILE_SPEED := 420.0
const FLEE_SPEED_FACTOR := 0.85
const FRONT_LINE_OFFSET := 80.0
const SPLASH_FACTOR := 0.6
const SUMMON_RING := 26.0
const HEALER_FOLLOW_GAP := 60.0
const POISON_TICK := 0.5
## Growing units also get bigger, up to this multiple of their normal size.
const GROW_SIZE_STEP := 1.06
const GROW_SIZE_MAX := 1.7

enum Result { ONGOING = -1, PLAYER = 0, ENEMY = 1, DRAW = 2 }


class Projectile:
	var pos := Vector2.ZERO
	var prev_pos := Vector2.ZERO
	var target: SimUnit
	var source: SimUnit
	var damage := 0.0
	var done := false


var defs: Dictionary = {}
var rng := RandomNumberGenerator.new()
var sides: Array[SideState] = []
var units: Array[SimUnit] = []
var projectiles: Array[Projectile] = []
## {"kind", "pos": Vector2, "radius": float, "tick": int}. Visual only. Kinds: explosion, splash, bless,
## shield, fear, charge, grow, energy, lightning, rally, revive.
var effects: Array[Dictionary] = []
var tick := 0
var winner: int = Result.ONGOING
var seed_value := 0
## Per unit id: {"deployed", "damage", "healing", "deaths"}. Read by balance tools.
var stats: Dictionary = {}
var _next_uid := 1
var _pending_spawns: Array[Dictionary] = []


func setup(p_defs: Dictionary, deck_a: Array, deck_b: Array, p_seed: int, regen_a := 1.0, regen_b := 1.0, relics_a := {}, relics_b := {}) -> void:
	defs = p_defs
	seed_value = p_seed
	rng.seed = p_seed
	var decks := [deck_a, deck_b]
	var regens := [regen_a, regen_b]
	var relics := [relics_a, relics_b]
	for side in 2:
		var state := SideState.new()
		state.setup(side, decks[side], rng, START_ENERGY, regens[side])
		state.relics = relics[side]
		state.energy = maxf(state.energy, state.relic("start_energy"))
		state.storm_timer = state.relic("storm_interval")
		for id in state.draw_pile:
			state.top_cost = maxf(state.top_cost, float(defs[id].get("cost", 0)))
		_order_by_keywords(state)
		sides.append(state)


func step() -> void:
	if is_finished():
		return
	tick += 1
	for state in sides:
		_update_side(state)
		_update_relics(state)
	_flush_spawns()
	for u in units:
		u.prev_pos = u.pos
	for u in units:
		if u.is_alive():
			_think(u)
	_separate()
	_update_projectiles()
	_flush_spawns()
	_cleanup()
	_check_end()


func is_finished() -> bool:
	return winner != Result.ONGOING


func elapsed() -> float:
	return tick * DT


func alive_count(side: int) -> int:
	var count := 0
	for u in units:
		if u.side == side and u.is_alive():
			count += 1
	return count


## Cost of a side's surviving units plus its undeployed cards. The loser takes the winner's value as run damage.
func army_value(side: int) -> int:
	var total := 0.0
	for u in units:
		if u.side == side and u.is_alive():
			total += float(u.def.get("cost", 0))
	for id in sides[side].draw_pile:
		total += float(defs[id].get("cost", 0))
	return int(total)


## Energy a side pays for a card, after relics.
func card_cost(side: int, id: String) -> float:
	var cost := float(defs[id]["cost"])
	var state := sides[side]
	if cost <= state.relic("cheap_cost"):
		return maxf(0.0, cost - state.relic("cheap_discount"))
	return cost


## Damage of the unit's next normal hit, with everything it has gained and the aura it stands in.
func attack_damage(u: SimUnit) -> float:
	return (float(u.def.get("damage", 0.0)) + u.bonus_damage) * u.power * (1.0 + float(aura_at(u)["damage_bonus"]) + u.bless)


## Seconds between the unit's attacks at its current pace.
func attack_interval(u: SimUnit) -> float:
	var pace := u.slow_factor if u.slow_left > 0.0 else 1.0
	if is_hasted(u):
		pace *= 1.0 + sides[u.side].relic("haste_bonus")
	return _attack_cooldown(u) / pace


func is_hasted(u: SimUnit) -> bool:
	return sides[u.side].haste_left > 0.0


func dispose() -> void:
	for u in units:
		u.target = null
	for p in projectiles:
		p.target = null
		p.source = null
	units.clear()
	projectiles.clear()
	effects.clear()


func _order_by_keywords(state: SideState) -> void:
	var openers: Array[String] = []
	var middle: Array[String] = []
	var reserves: Array[String] = []
	for id in state.draw_pile:
		var keywords: Array = defs[id].get("keywords", [])
		if keywords.has("opener"):
			openers.append(id)
		elif keywords.has("reserve"):
			reserves.append(id)
		else:
			middle.append(id)
	state.draw_pile.clear()
	state.draw_pile.append_array(openers)
	state.draw_pile.append_array(middle)
	state.draw_pile.append_array(reserves)


func _update_side(state: SideState) -> void:
	var id := state.top()
	if id.is_empty():
		return
	state.energy = minf(state.max_energy, state.energy + state.regen * DT)
	var cost := card_cost(state.side, id)
	if state.energy < cost:
		return
	state.energy -= cost
	state.draw_pile.pop_front()
	state.discard.append(id)
	var copies := 1
	if state.double_next > 0:
		state.double_next -= 1
		copies = 2
	if state.discard.size() <= int(state.relic("echo_cards")):
		copies += 1
		state.note_relic("echo_cards")
	for i in copies:
		_spawn(id, state.side)
	if state.relic("haste_time") > 0.0:
		_rally(state)


## Relic effects that run on a clock.
func _update_relics(state: SideState) -> void:
	state.haste_left = maxf(0.0, state.haste_left - DT)
	if state.relic("storm_interval") <= 0.0:
		return
	state.storm_timer -= DT
	if state.storm_timer > 0.0:
		return
	var target := _healthiest_enemy(state.side)
	if target == null:
		return
	state.storm_timer = state.relic("storm_interval")
	state.note_relic("storm_interval")
	_add_effect("lightning", target.pos, target.radius)
	_damage(target, state.relic("storm_damage"), "bottled_storm")


## The whole side attacks faster for a moment.
func _rally(state: SideState) -> void:
	state.haste_left = state.relic("haste_time")
	state.note_relic("haste_time")
	for u in units:
		if u.side == state.side and u.is_alive():
			_add_effect("rally", u.pos, u.radius)


## HP, damage and size bonuses a unit gets from its side's relics when it arrives.
func _apply_relic_stats(u: SimUnit) -> void:
	var state := sides[u.side]
	var bonus := 0.0
	var big_cost := state.relic("big_cost")
	if big_cost > 0.0 and float(u.def.get("cost", 0)) >= big_cost:
		bonus += state.relic("big_bonus")
		u.radius *= 1.2
	if state.deck_size <= int(state.relic("lean_deck")):
		bonus += state.relic("lean_bonus")
	u.power = 1.0 + bonus
	u.max_hp *= u.power
	u.hp = u.max_hp


func _spawn(id: String, side: int, at := Vector2.INF, owner_uid := 0) -> SimUnit:
	var u := SimUnit.new()
	u.uid = _take_uid()
	u.def_id = id
	u.def = defs[id]
	u.side = side
	u.owner_uid = owner_uid
	u.max_hp = u.def["hp"]
	u.hp = u.max_hp
	u.radius = 12.0 * float(u.def.get("scale", 1.0))
	_apply_relic_stats(u)
	if at == Vector2.INF:
		var x: float = FIELD.position.x + 30.0 if side == 0 else FIELD.end.x - 30.0
		if u.def.get("deploy_at", "") == "front":
			x = FIELD.get_center().x - _forward(side) * FRONT_LINE_OFFSET
		u.pos = Vector2(x, FIELD.get_center().y + rng.randf_range(-SPAWN_SPREAD, SPAWN_SPREAD))
	else:
		u.pos = _clamp_to_field(at, u.radius)
	u.prev_pos = u.pos
	u.facing = 1 if side == 0 else -1
	u.cooldown = 0.3
	var spawner: Dictionary = u.def.get("spawner", {})
	if not spawner.is_empty():
		u.spawn_timer = float(spawner["interval"])
	if u.def.has("energy"):
		u.energy_timer = float(u.def["energy"]["interval"])
	units.append(u)
	_stat(id, "deployed", 1.0)
	var on_deploy: Dictionary = u.def.get("on_deploy", {})
	if on_deploy.has("summon"):
		_summon(u, on_deploy["summon"])
	if on_deploy.has("double_next"):
		sides[side].double_next += int(on_deploy["double_next"])
	if on_deploy.has("avenge"):
		var fallen := sides[side].fallen
		if fallen > 0:
			_grow(u, on_deploy["avenge"], fallen)
	return u


func _summon(source: SimUnit, cfg: Dictionary, at := Vector2.INF) -> void:
	var center := source.pos if at == Vector2.INF else at
	var count := int(cfg.get("count", 1)) + int(sides[source.side].relic("extra_summons"))
	for i in count:
		var angle := TAU * i / count + 0.5
		_pending_spawns.append({
			"id": cfg["unit"],
			"side": source.side,
			"pos": center + Vector2(cos(angle), sin(angle)) * SUMMON_RING,
			"owner": source.uid,
		})


func _flush_spawns() -> void:
	while not _pending_spawns.is_empty():
		var batch := _pending_spawns.duplicate()
		_pending_spawns.clear()
		for spawn: Dictionary in batch:
			_spawn(spawn["id"], spawn["side"], spawn["pos"], spawn["owner"])


func _think(u: SimUnit) -> void:
	_tick_poison(u)
	if not u.is_alive():
		return
	var pace := _tick_slow(u)
	var state := sides[u.side]
	var tempo := 1.0 + state.relic("haste_bonus") if is_hasted(u) else 1.0
	u.cooldown = maxf(0.0, u.cooldown - DT * pace * tempo)
	_tick_spawner(u)
	_tick_pulse(u)
	_tick_energy(u)
	var speed: float = u.def["speed"] * pace
	var temperament: String = u.def.get("temperament", "aggressive")

	if u.fear_left > 0.0:
		u.fear_left -= DT
		if _panic(u, speed):
			return

	if temperament == "scared" and not aura_at(u)["fearless"]:
		var threat := _nearest_enemy_to(u.pos, u.side, float(u.def.get("flee_radius", 0.0)))
		if threat:
			var away := (u.pos - threat.pos).normalized() + Vector2(-_forward(u.side) * 0.5, 0.0)
			u.state = SimUnit.State.FLEE
			u.target = null
			_move(u, away.normalized(), speed * FLEE_SPEED_FACTOR)
			return

	if u.def.has("heal"):
		_think_healer(u, speed)
		return
	if temperament == "guardian" and _think_guardian(u, speed):
		return
	if not _can_fight(u):
		u.state = SimUnit.State.IDLE
		return

	var target := _pick_target(u)
	if target == null:
		u.target = null
		if temperament == "turret":
			u.state = SimUnit.State.IDLE
		else:
			_hold_front_line(u, speed)
		return
	_engage(u, target, speed)


func _engage(u: SimUnit, target: SimUnit, speed: float) -> void:
	u.target = target
	var gap := u.pos.distance_to(target.pos) - target.radius - u.radius
	if gap <= float(u.def["range"]):
		u.state = SimUnit.State.ATTACK
		u.facing = 1 if target.pos.x >= u.pos.x else -1
		if u.cooldown <= 0.0:
			_attack(u, target)
			u.cooldown = _attack_cooldown(u)
			u.run_up = 0.0
	elif u.def.get("temperament", "") == "turret":
		u.state = SimUnit.State.IDLE
		u.facing = 1 if target.pos.x >= u.pos.x else -1
	else:
		u.state = SimUnit.State.MOVE
		_move(u, (target.pos - u.pos).normalized(), speed)


## Stays beside the side's most expensive unit and attacks whatever comes near it.
## Returns false when there is nothing to guard, so the unit fights normally.
func _think_guardian(u: SimUnit, speed: float) -> bool:
	var ward := ward_of(u)
	if ward == null:
		return false
	var threat := _nearest_enemy_to(ward.pos, u.side, float(u.def.get("guard_radius", 120.0)))
	if threat:
		_engage(u, threat, speed)
		return true
	u.target = null
	var spot := ward.pos + Vector2(_forward(u.side) * (ward.radius + u.radius + 6.0), 0.0)
	_walk_to(u, spot, speed)
	return true


func _think_healer(u: SimUnit, speed: float) -> void:
	var patient := _most_injured_ally(u, float(u.def["aggro"]))
	if patient:
		u.target = patient
		var gap := u.pos.distance_to(patient.pos) - patient.radius - u.radius
		if gap <= float(u.def["range"]):
			u.state = SimUnit.State.ATTACK
			u.facing = 1 if patient.pos.x >= u.pos.x else -1
			if u.cooldown <= 0.0:
				u.attack_count += 1
				_heal(u, patient, float(u.def["heal"]) * u.power)
				u.cooldown = _attack_cooldown(u)
		else:
			u.state = SimUnit.State.MOVE
			_move(u, (patient.pos - u.pos).normalized(), speed)
		return
	u.target = null
	var anchor := _nearest_ally(u)
	if anchor == null:
		_hold_front_line(u, speed)
		return
	_walk_to(u, anchor.pos - Vector2(_forward(u.side) * HEALER_FOLLOW_GAP, 0.0), speed)


## No enemies on the field: walk to just short of midfield and wait there.
func _hold_front_line(u: SimUnit, speed: float) -> void:
	var line_x := FIELD.get_center().x - _forward(u.side) * FRONT_LINE_OFFSET
	_walk_to(u, Vector2(line_x, u.pos.y), speed)


func _walk_to(u: SimUnit, spot: Vector2, speed: float) -> void:
	if u.pos.distance_to(spot) <= maxf(speed * DT, 4.0):
		u.state = SimUnit.State.IDLE
		u.facing = 1 if u.side == 0 else -1
		return
	u.state = SimUnit.State.MOVE
	_move(u, (spot - u.pos).normalized(), speed)


## Taunting enemies in reach come first, then enemies inside aggro range by the unit's targeting rule,
## then the nearest enemy anywhere.
func _pick_target(u: SimUnit) -> SimUnit:
	var bait := _taunter_near(u)
	if bait:
		return bait
	var aggro: float = u.def["aggro"]
	var rule: String = u.def.get("targeting", "nearest")
	var best: SimUnit = null
	var best_score := INF
	for e in units:
		if e.side == u.side or not e.is_alive():
			continue
		var dist := u.pos.distance_to(e.pos)
		if dist > aggro:
			continue
		var score := dist
		match rule:
			"weakest":
				score += e.hp * 10000.0
			"strongest":
				score -= e.hp * 10000.0
			"backline":
				score += 0.0 if _is_ranged(e) else 100000.0
		if score < best_score:
			best_score = score
			best = e
	if best:
		return best
	return _nearest_enemy_to(u.pos, u.side, INF)


func _nearest_enemy_to(point: Vector2, side: int, radius: float) -> SimUnit:
	var best: SimUnit = null
	var best_dist := radius
	for e in units:
		if e.side == side or not e.is_alive():
			continue
		var dist := point.distance_to(e.pos)
		if dist < best_dist:
			best_dist = dist
			best = e
	return best


func _taunter_near(u: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_dist := INF
	for e in units:
		if e.side == u.side or not e.is_alive() or not e.def.has("taunt"):
			continue
		var dist := u.pos.distance_to(e.pos)
		if dist <= float(e.def["taunt"]) and dist < best_dist:
			best_dist = dist
			best = e
	return best


func _healthiest_enemy(side: int) -> SimUnit:
	var best: SimUnit = null
	for e in units:
		if e.side == side or not e.is_alive():
			continue
		if best == null or e.hp > best.hp:
			best = e
	return best


func _nearest_ally(u: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_dist := INF
	for a in units:
		if a == u or a.side != u.side or not a.is_alive():
			continue
		var dist := u.pos.distance_to(a.pos)
		if dist < best_dist:
			best_dist = dist
			best = a
	return best


func _most_injured_ally(u: SimUnit, radius: float) -> SimUnit:
	var best: SimUnit = null
	var best_ratio := 0.999
	for a in units:
		if a == u or a.side != u.side or not a.is_alive():
			continue
		if u.pos.distance_to(a.pos) > radius:
			continue
		var ratio := a.hp / a.max_hp
		if ratio < best_ratio:
			best_ratio = ratio
			best = a
	return best


## The ally a guardian stays with: the most expensive one that is no guardian itself.
func ward_of(u: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_cost := -1.0
	for a in units:
		if a == u or a.side != u.side or not a.is_alive():
			continue
		if a.def.get("temperament", "") == "guardian":
			continue
		var cost := float(a.def.get("cost", 0))
		if cost > best_cost:
			best_cost = cost
			best = a
	return best


func _is_ranged(u: SimUnit) -> bool:
	return u.def.has("projectile") or u.def.has("heal")


func _in_faction(u: SimUnit, faction: String) -> bool:
	return u.def.get("factions", []).has(faction)


## Decoys like the Scarecrow have no attack and nothing to heal with.
func _can_fight(u: SimUnit) -> bool:
	return u.def.has("heal") or float(u.def.get("damage", 0.0)) > 0.0


## Strongest aura covering the unit: {"damage_bonus": float, "fearless": bool}. Auras do not stack.
## An aura with a "faction" only covers units of that faction.
func aura_at(u: SimUnit) -> Dictionary:
	var bonus := 0.0
	var fearless := false
	for a in units:
		if a.side != u.side or not a.is_alive() or not a.def.has("aura"):
			continue
		var aura: Dictionary = a.def["aura"]
		if a.pos.distance_to(u.pos) > float(aura["radius"]):
			continue
		if aura.has("faction") and not _in_faction(u, aura["faction"]):
			continue
		bonus = maxf(bonus, float(aura.get("damage_bonus", 0.0)))
		fearless = fearless or bool(aura.get("fearless", false))
	return {"damage_bonus": bonus, "fearless": fearless}


func _attack_cooldown(u: SimUnit) -> float:
	var base: float = u.def["attack_cooldown"]
	if u.def.get("temperament", "") == "berserker":
		return base * (0.5 + 0.5 * u.hp / u.max_hp)
	return base


func _tick_spawner(u: SimUnit) -> void:
	var cfg: Dictionary = u.def.get("spawner", {})
	if cfg.is_empty():
		return
	u.spawn_timer -= DT
	if u.spawn_timer > 0.0:
		return
	u.spawn_timer = float(cfg["interval"])
	var extra := int(sides[u.side].relic("extra_summons"))
	var room := int(cfg["max"]) + extra - _count_summons(u)
	for i in mini(1 + extra, room):
		_pending_spawns.append({
			"id": cfg["unit"],
			"side": u.side,
			"pos": u.pos + Vector2(_forward(u.side) * (u.radius + 14.0), i * SUMMON_RING),
			"owner": u.uid,
		})


## Every few seconds, scares nearby enemies or shields nearby allies. Waits until that would do something.
func _tick_pulse(u: SimUnit) -> void:
	var cfg: Dictionary = u.def.get("pulse", {})
	if cfg.is_empty():
		return
	u.pulse_timer -= DT
	if u.pulse_timer > 0.0:
		return
	var radius := float(cfg["radius"])
	var reached := false
	if cfg.has("fear"):
		for e in units:
			if e.side == u.side or not e.is_alive() or e.pos.distance_to(u.pos) > radius:
				continue
			if e.def.get("temperament", "") == "turret" or aura_at(e)["fearless"]:
				continue
			e.fear_left = float(cfg["fear"])
			reached = true
		if reached:
			_add_effect("fear", u.pos, radius)
	if cfg.has("shield") and alive_count(1 - u.side) > 0:
		var amount := float(cfg["shield"])
		for a in units:
			if a.side == u.side and a.is_alive() and a.shield < amount and a.pos.distance_to(u.pos) <= radius:
				a.shield = amount
				reached = true
		if reached:
			_add_effect("shield", u.pos, radius)
	if reached:
		u.pulse_timer = float(cfg["interval"])


func _tick_energy(u: SimUnit) -> void:
	var cfg: Dictionary = u.def.get("energy", {})
	if cfg.is_empty():
		return
	u.energy_timer -= DT
	var state := sides[u.side]
	if u.energy_timer > 0.0 or state.draw_pile.is_empty():
		return
	u.energy_timer = float(cfg["interval"])
	state.energy = minf(state.max_energy, state.energy + float(cfg["amount"]))
	_add_effect("energy", u.pos, u.radius)


func _tick_poison(u: SimUnit) -> void:
	if u.poisons.is_empty():
		return
	u.poison_timer -= DT
	if u.poison_timer > 0.0:
		return
	u.poison_timer = POISON_TICK
	for dose in u.poisons:
		_damage(u, float(dose["dps"]) * POISON_TICK, dose["source"])
		dose["left"] -= POISON_TICK
	u.poisons = u.poisons.filter(func(d: Dictionary) -> bool: return d["left"] > 0.0)


## Returns how fast the unit moves and attacks right now: 1 normally, less while chilled.
func _tick_slow(u: SimUnit) -> float:
	if u.slow_left <= 0.0:
		return 1.0
	u.slow_left -= DT
	return u.slow_factor


## Runs from the nearest enemy. Returns false when there is nobody to run from.
func _panic(u: SimUnit, speed: float) -> bool:
	var threat := _nearest_enemy_to(u.pos, u.side, INF)
	if threat == null:
		return false
	u.state = SimUnit.State.FLEE
	u.target = null
	_move(u, ((u.pos - threat.pos).normalized() + Vector2(-_forward(u.side) * 0.5, 0.0)).normalized(), speed)
	return true


## Permanent HP and damage for the rest of the battle, `times` over.
func _grow(u: SimUnit, cfg: Dictionary, times := 1) -> void:
	u.max_hp += float(cfg["hp"]) * times
	u.hp += float(cfg["hp"]) * times
	u.bonus_damage += float(cfg["damage"]) * times
	var base := 12.0 * float(u.def.get("scale", 1.0))
	u.radius = minf(base * GROW_SIZE_MAX, u.radius * pow(GROW_SIZE_STEP, times))
	_add_effect("grow", u.pos, u.radius)


func _count_summons(owner: SimUnit) -> int:
	var count := 0
	for u in units:
		if u.owner_uid == owner.uid and u.is_alive():
			count += 1
	return count


func _attack(u: SimUnit, target: SimUnit) -> void:
	u.attack_count += 1
	var damage := attack_damage(u)
	var charge: Dictionary = u.def.get("charge", {})
	if not charge.is_empty() and u.run_up >= float(charge["distance"]):
		damage *= float(charge["multiplier"])
		target.pos = _shove(target, (target.pos - u.pos).normalized() * float(charge["knockback"]))
		_add_effect("charge", target.pos, 30.0)
	if u.def.has("projectile"):
		_shoot(u, target, damage)
		var twin := sides[u.side].relic("twin_shot")
		if twin > 0.0:
			var other := _second_target(u, target)
			if other:
				_shoot(u, other, damage * twin)
	else:
		_hit(u, target, damage)


func _shoot(u: SimUnit, target: SimUnit, damage: float) -> void:
	var p := Projectile.new()
	p.pos = u.pos + Vector2(u.facing * 10.0, -6.0)
	p.prev_pos = p.pos
	p.target = target
	p.source = u
	p.damage = damage
	projectiles.append(p)


## Nearest enemy in range other than the one already being shot at.
func _second_target(u: SimUnit, first: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_gap := float(u.def["range"])
	for e in units:
		if e == first or e.side == u.side or not e.is_alive():
			continue
		var gap := u.pos.distance_to(e.pos) - e.radius - u.radius
		if gap <= best_gap:
			best_gap = gap
			best = e
	return best


## Applies a landed attack: main damage, then splash, on-hit effects, kills and lifesteal from the source's card.
func _hit(source: SimUnit, target: SimUnit, amount: float) -> void:
	var target_pos := target.pos
	var target_side := target.side
	var dealt := _strike(source, target, amount)
	var splash := float(source.def.get("splash", 0.0))
	if splash > 0.0:
		_add_effect("splash", target_pos, splash)
		for e in units:
			if e == target or e.side != target_side or not e.is_alive():
				continue
			if e.pos.distance_to(target_pos) <= splash:
				dealt += _strike(source, e, amount * SPLASH_FACTOR)
	var lifesteal := float(source.def.get("lifesteal", 0.0)) + sides[source.side].relic("army_lifesteal")
	if lifesteal > 0.0 and source.is_alive():
		source.hp = minf(source.max_hp, source.hp + dealt * lifesteal)
	var thorns := sides[target_side].relic("thorns")
	if thorns > 0.0 and not source.def.has("projectile"):
		_damage(source, thorns, target.def_id)


func _strike(source: SimUnit, target: SimUnit, amount: float) -> float:
	if not target.is_alive():
		return 0.0
	var dealt := _damage(target, amount, source.def_id)
	if target.is_alive():
		_apply_on_hit(source, target)
	else:
		_on_kill(source, target)
	return dealt


func _apply_on_hit(source: SimUnit, target: SimUnit) -> void:
	var cfg: Dictionary = source.def.get("on_hit", {})
	if cfg.has("slow"):
		target.slow_factor = float(cfg["slow"]["factor"])
		target.slow_left = float(cfg["slow"]["duration"])
	if cfg.has("poison"):
		target.poisons.append({
			"dps": float(cfg["poison"]["dps"]),
			"left": float(cfg["poison"]["duration"]),
			"source": source.def_id,
		})


func _on_kill(source: SimUnit, victim: SimUnit) -> void:
	var cfg: Dictionary = source.def.get("on_kill", {})
	if cfg.has("grow") and source.is_alive():
		_grow(source, cfg["grow"])
	if cfg.has("raise"):
		_summon(source, cfg["raise"], victim.pos)


## Share of incoming damage blocked by standing beside allies.
func _block_of(u: SimUnit) -> float:
	var cfg: Dictionary = u.def.get("shield_wall", {})
	if cfg.is_empty():
		return 0.0
	var neighbors := 0
	for a in units:
		if a != u and a.side == u.side and a.is_alive() and a.pos.distance_to(u.pos) <= float(cfg["radius"]):
			neighbors += 1
	return minf(float(cfg["max"]), neighbors * float(cfg["per_ally"]))


func _damage(target: SimUnit, amount: float, source_id: String) -> float:
	if not target.is_alive():
		return 0.0
	amount *= 1.0 - _block_of(target)
	var absorbed := minf(target.shield, amount)
	target.shield -= absorbed
	amount -= absorbed
	var dealt := minf(amount, target.hp)
	_stat(source_id, "damage", dealt)
	target.hp -= amount
	target.hurt_count += 1
	if target.hp <= 0.0 and not _try_revive(target):
		target.hp = 0.0
		target.state = SimUnit.State.DEAD
		target.death_tick = tick
		target.target = null
		_stat(target.def_id, "deaths", 1.0)
		sides[target.side].fallen += 1
		_on_death(target)
	return dealt


## The Phoenix Feather saves the side's most expensive unit from death.
func _try_revive(u: SimUnit) -> bool:
	var state := sides[u.side]
	if state.revived >= int(state.relic("revives")) or u.owner_uid != 0 or float(u.def.get("cost", 0)) < state.top_cost:
		return false
	state.revived += 1
	state.note_relic("revives")
	u.hp = u.max_hp
	_add_effect("revive", u.pos, u.radius)
	return true


func _heal(healer: SimUnit, patient: SimUnit, amount: float) -> void:
	var healed := minf(amount, patient.max_hp - patient.hp)
	patient.hp += healed
	patient.heal_count += 1
	_stat(healer.def_id, "healing", healed)


func _on_death(u: SimUnit) -> void:
	var cfg: Dictionary = u.def.get("on_death", {})
	if cfg.has("explode"):
		var boom: Dictionary = cfg["explode"]
		var radius := float(boom["radius"])
		_add_effect("explosion", u.pos, radius)
		for e in units:
			if e.side != u.side and e.is_alive() and e.pos.distance_to(u.pos) <= radius:
				_damage(e, float(boom["damage"]), u.def_id)
	if cfg.has("summon"):
		_summon(u, cfg["summon"])
	if cfg.has("bless"):
		_bless_around(u, cfg["bless"])
	_relics_on_death(u)
	if u.owner_uid == 0:
		for a in units:
			if a.side == u.side and a.is_alive() and a.def.has("raise_fallen"):
				_summon(a, a.def["raise_fallen"], u.pos)


## Heals nearby allies and raises their damage for the rest of the battle.
func _bless_around(u: SimUnit, cfg: Dictionary) -> void:
	var radius := float(cfg["radius"])
	_add_effect("bless", u.pos, radius)
	for a in units:
		if a.side == u.side and a.is_alive() and a.pos.distance_to(u.pos) <= radius:
			_heal(u, a, float(cfg["heal"]))
			a.bless += float(cfg["damage_bonus"])


## Where a unit ends up when pushed. Turrets are bolted down.
func _shove(u: SimUnit, push: Vector2) -> Vector2:
	if u.def.get("temperament", "") == "turret":
		return u.pos
	return _clamp_to_field(u.pos + push, u.radius)


func _relics_on_death(u: SimUnit) -> void:
	var state := sides[u.side]
	var radius := state.relic("keg_radius")
	if radius > 0.0:
		state.note_relic("keg_radius")
		_add_effect("explosion", u.pos, radius)
		for e in units:
			if e.side != u.side and e.is_alive() and e.pos.distance_to(u.pos) <= radius:
				_damage(e, state.relic("keg_damage"), "powder_keg")
	if u.owner_uid == 0 and state.risen < int(state.relic("risen_dead")):
		state.risen += 1
		state.note_relic("risen_dead")
		_pending_spawns.append({"id": "skeleton", "side": u.side, "pos": u.pos, "owner": u.uid})


func _add_effect(kind: String, pos: Vector2, radius: float) -> void:
	effects.append({"kind": kind, "pos": pos, "radius": radius, "tick": tick})


func _move(u: SimUnit, dir: Vector2, speed: float) -> void:
	u.run_up += speed * DT
	u.pos = _clamp_to_field(u.pos + dir * speed * DT, u.radius)
	if absf(dir.x) > 0.05:
		u.facing = 1 if dir.x > 0.0 else -1


func _separate() -> void:
	var count := units.size()
	for i in count:
		var a := units[i]
		if not a.is_alive():
			continue
		for j in range(i + 1, count):
			var b := units[j]
			if not b.is_alive():
				continue
			var delta := b.pos - a.pos
			var min_dist := a.radius + b.radius
			var dist_sq := delta.length_squared()
			if dist_sq >= min_dist * min_dist:
				continue
			var dist := sqrt(dist_sq)
			var push := Vector2(0.0, min_dist * 0.5)
			if dist > 0.001:
				push = delta / dist * (min_dist - dist) * 0.5
			var a_fixed: bool = a.def.get("temperament", "") == "turret"
			var b_fixed: bool = b.def.get("temperament", "") == "turret"
			if a_fixed and b_fixed:
				continue
			if a_fixed:
				b.pos = _clamp_to_field(b.pos + push * 2.0, b.radius)
			elif b_fixed:
				a.pos = _clamp_to_field(a.pos - push * 2.0, a.radius)
			else:
				a.pos = _clamp_to_field(a.pos - push, a.radius)
				b.pos = _clamp_to_field(b.pos + push, b.radius)


func _update_projectiles() -> void:
	var step_len := PROJECTILE_SPEED * DT
	for p in projectiles:
		p.prev_pos = p.pos
		if not p.target.is_alive():
			p.done = true
			continue
		var to_target := p.target.pos - p.pos
		if to_target.length() <= step_len:
			_hit(p.source, p.target, p.damage)
			p.done = true
		else:
			p.pos += to_target.normalized() * step_len
	for i in range(projectiles.size() - 1, -1, -1):
		if projectiles[i].done:
			projectiles[i].target = null
			projectiles[i].source = null
			projectiles.remove_at(i)


func _cleanup() -> void:
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		if not u.is_alive() and tick - u.death_tick > DEATH_LINGER_TICKS:
			units.remove_at(i)
	for u in units:
		if u.target and not u.target.is_alive():
			u.target = null
	for i in range(effects.size() - 1, -1, -1):
		if tick - int(effects[i]["tick"]) > EFFECT_TICKS:
			effects.remove_at(i)


func _check_end() -> void:
	var player_out := _is_out(0)
	var enemy_out := _is_out(1)
	if player_out and enemy_out:
		winner = Result.DRAW
	elif player_out:
		winner = Result.ENEMY
	elif enemy_out:
		winner = Result.PLAYER
	elif elapsed() >= TIME_LIMIT:
		var player_value := army_value(0)
		var enemy_value := army_value(1)
		if player_value == enemy_value:
			winner = Result.DRAW
		else:
			winner = Result.PLAYER if player_value > enemy_value else Result.ENEMY


func _is_out(side: int) -> bool:
	if not sides[side].draw_pile.is_empty():
		return false
	for u in units:
		if u.side == side and u.is_alive() and _can_fight(u):
			return false
	return true


func _clamp_to_field(p: Vector2, r: float) -> Vector2:
	return Vector2(
		clampf(p.x, FIELD.position.x + r, FIELD.end.x - r),
		clampf(p.y, FIELD.position.y + r, FIELD.end.y - r))


func _stat(id: String, key: String, amount: float) -> void:
	if not stats.has(id):
		stats[id] = {"deployed": 0.0, "damage": 0.0, "healing": 0.0, "deaths": 0.0}
	stats[id][key] += amount


func _forward(side: int) -> float:
	return 1.0 if side == 0 else -1.0


func _take_uid() -> int:
	_next_uid += 1
	return _next_uid - 1
