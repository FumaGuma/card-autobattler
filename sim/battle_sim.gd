class_name BattleSim
extends RefCounted
## Deterministic battle simulation. Same defs, decks and seed always give the same result.
## Rendering reads this state; it never writes to it.
## With a siege (see units.json) both decks are shuffled again and again, each side has a camp along its edge of the
## field, and the side whose camp falls loses. Late in the battle the camp with less ground in front of it burns.
## Without one each card deploys once, and a side loses when it has no cards left and nobody on the field who can
## fight or heal. The tools use that to compare the two.

const EnergyTower := preload("res://sim/energy_tower.gd")
const UnitStates := preload("res://sim/unit_states.gd")
const TICK_RATE := 20
const DT := 1.0 / TICK_RATE
const FIELD := Rect2(70, 160, 1140, 440)
const TIME_LIMIT := 180.0
const START_ENERGY := 4.0
## Energy per second before an encounter's "regen". Slow on purpose: a deck full of weak cards takes too long to deploy.
const ENERGY_RATE := 0.5
const DEATH_LINGER_TICKS := 40
const EFFECT_TICKS := 10
const SPAWN_SPREAD := 150.0
const PROJECTILE_SPEED := 420.0
const FLEE_SPEED_FACTOR := 0.85
## Scared units stop running this far in from their own edge, as a share of the field.
const RETREAT_LIMIT := 0.25
const FRONT_LINE_OFFSET := 80.0
const SPLASH_FACTOR := 0.6
const SUMMON_RING := 26.0
const POISON_TICK := 0.5
## Growing units also get bigger, up to this multiple of their normal size.
const GROW_SIZE_STEP := 1.06
const GROW_SIZE_MAX := 1.7
## Armor never blocks a hit completely.
const ARMOR_MIN_DAMAGE := 1.0
const TOAD_SPEED := 26.0
## How far the edge units of a ward stand from the top and bottom of the field.
const WARD_EDGE := 50.0
## How far into the tower's ring units walk to take it, as a share of its radius.
const TOWER_STAND := 0.65
## With camps, units arrive all along their edge of the field instead of near its middle.
const SIEGE_SPREAD := 185.0
## How many of a side's foremost fighters mark how far it has come, and how fast the line follows them.
const VANGUARD := 3
const LINE_SPEED := 90.0
## Raiders and flankers ride this far from the edge of the field, bend around fighters closer than SHY.
## They cut in once they are LINE_PASSED beyond the front line or within CUT_IN of their goal.
const WING := 45.0
const SHY := 95.0
const LINE_PASSED := 50.0
const CUT_IN := 150.0
## Raiders also hunt shooters this near who have no fighter within RAID_GUARD of them.
const RAID_HUNT := 220.0
const RAID_GUARD := 110.0
## Gap to an enemy in the way at which a leap goes off.
const LEAP_CONTACT := 16.0
## Gap to an enemy fighter at which a shadowstep goes off.
const STEP_CONTACT := 14.0
## A hurler throws at enemies at least this far away, and a hook is for those out of reach of a sword.
const HURL_MIN := 140.0
const HOOK_MIN := 50.0
## Allies this near mark the middle of the army that a hook drags its catch into, at most HOOK_PULL past the hookman.
const HOOK_CROWD := 130.0
const HOOK_PULL := 55.0
const HURL_SPEED := 480.0
## A tunnel comes up this far beyond the front line, but not closer to the enemy's camp than TUNNEL_EDGE. With a shooter
## near that spot it comes up TUNNEL_BEHIND it.
const TUNNEL_DEPTH := 190.0
const TUNNEL_EDGE := 130.0
const TUNNEL_BEHIND := 48.0
const TUNNEL_SEEK := 200.0
## How long someone stands at a hole before jumping in, and how long an empty hole stays in sight.
const DIVE_TIME := 0.5
const HOLE_LINGER := 3.0
## A turret on legs walks this fast, and a decoy on legs stops this close to an enemy.
const LEG_SPEED := 42.0
const DECOY_GAP := 40.0
## Cards shot from the camp land among enemies up to FIRED_DEPTH beyond the front line, and never closer to the enemy's
## camp than FIRED_EDGE.
const FIRED_SPEED := 560.0
const FIRED_DEPTH := 240.0
const FIRED_EDGE := 150.0
const FIRED_SPREAD := 24.0
## A rocket needs this much room to fly, and swings from side to side ROCKET_SWINGS times on the way.
const ROCKET_MIN := 180.0
const ROCKET_SPEED := 340.0
const ROCKET_SWINGS := 2.5
## A shield comes out of the ground again after this many seconds with nobody near.
const SHIELD_WAIT := 2.0
## A ram knocks people over once it has rolled this far, and is at full speed after RAM_ROLL.
const RAM_START := 30.0
const RAM_ROLL := 240.0
## Glass copies hit this hard, compared to the real one.
const FAKE_POWER := 0.5
## The fallen lie around for this many seconds, for those who can use their bones.
const REMAINS_TIME := 16.0
## A panicking elephant runs this much faster, at friends within PANIC_SEEK.
const PANIC_SPEED := 1.7
const PANIC_SEEK := 280.0
## How close to a turret or the tower a unit starts to walk around it, and for how many ticks it remembers which way.
const WALL_GAP := 3.0
const DETOUR_MEMORY := 20

enum Result { ONGOING = -1, PLAYER = 0, ENEMY = 1, DRAW = 2 }


class Projectile:
	var pos := Vector2.ZERO
	var prev_pos := Vector2.ZERO
	var target: SimUnit
	var source: SimUnit
	var damage := 0.0
	var done := false
	## Where on the wall it lands, for shots at a camp.
	var spot := Vector2.INF
	## A drunk's shot at a friend.
	var wild := false

	func goal() -> Vector2:
		return target.pos if spot == Vector2.INF else spot


## A way under the fight. The next few melee cards of its side go through it.
class Tunnel:
	extends RefCounted
	var side := 0
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var uses := 0
	var speed := 0.0
	## Seconds that an empty one has left to be seen.
	var fading := HOLE_LINGER


var defs: Dictionary = {}
var rng := RandomNumberGenerator.new()
var sides: Array[SideState] = []
var units: Array[SimUnit] = []
## The units of each side, and those of them with an aura. Kept up to date in every step, because most questions are
## only about one side. Units that died in this step are still in them.
var _armies: Array = [[], []]
## Everything that never moves, for those who have to walk around it.
var _turrets: Array[SimUnit] = []
var _aura_bearers: Array = [[], []]
var projectiles: Array[Projectile] = []
var tunnels: Array[Tunnel] = []
## Where units fell: {"pos": Vector2, "tick": int, "side": int}.
var remains: Array[Dictionary] = []
## On the ground: {"kind" (tar, fire, poison or ice), "pos", "radius", "left", "time", "source", "side", "seed"}.
var puddles: Array[Dictionary] = []
## Barrels in the air: {"from", "to", "left", "time", "cfg", "source", "side"}.
var lobs: Array[Dictionary] = []
## {"kind", "pos": Vector2, "radius": float, "tick": int}. Visual only. Kinds: explosion, splash, bless,
## shield, fear, plague, charge, grow, energy, lightning, rally, revive, steal, hex, breath (with "dir" and "angle"),
## slam, ward, mirror, shout (with "text"), capture and tower_energy (both with "side"), hurl, crash, hooked,
## snatch (with "from"), trample, dive, surface, chain (with "points"),
## rescued, patched, legs, fired (with "side"), launch, plant, block, strings, copies, shatter, bones (with "from"), panic,
## state (with "id"), brace, steam, smash, bowl (with "strike"), ignite, slip, splat (with "look"), feed (with "from") and oops.
var effects: Array[Dictionary] = []
## Null in battles without one.
var tower: EnergyTower
## The numbers of the siege, or empty in a battle without camps.
var siege: Dictionary = {}
## One per side in a siege. They are not among `units`, so nothing heals, scares or targets them by accident.
var camps: Array[SimUnit] = []
## Where the armies meet, as an x on the field. Everything on a side's own side of it is its ground.
var front_x := FIELD.get_center().x
var tick := 0
var winner: int = Result.ONGOING
var seed_value := 0
## Per unit id: {"deployed", "damage", "healing", "deaths"}. Read by balance tools.
var stats: Dictionary = {}
## Per side: damage dealt by unit id, for the testing ground.
var damage_by: Array[Dictionary] = [{}, {}]
var _next_uid := 1
## Whether anyone on the field has an aura of haste, so that the others are only asked for when it matters.
var _any_haste_aura := false
## Damage that the latest hit lost to a shield or a shield wall.
var _last_blocked := 0.0
var _pending_spawns: Array[Dictionary] = []


func setup(p_defs: Dictionary, deck_a: Array, deck_b: Array, p_seed: int, regen_a := 1.0, regen_b := 1.0, relics_a := {}, relics_b := {}, tower_cfg := {}, siege_cfg := {}) -> void:
	defs = p_defs
	seed_value = p_seed
	rng.seed = p_seed
	if not tower_cfg.is_empty():
		tower = EnergyTower.new().setup(tower_cfg, FIELD.get_center())
	siege = siege_cfg
	var decks := [deck_a, deck_b]
	var regens := [regen_a, regen_b]
	var relics := [relics_a, relics_b]
	for side in 2:
		var state := SideState.new()
		state.setup(side, decks[side], rng, START_ENERGY, float(siege.get("energy_rate", ENERGY_RATE)) * regens[side])
		state.relics = relics[side]
		state.energy = maxf(state.energy, maxf(state.relic("start_energy"), state.relic("early_energy")))
		state.regen *= 1.0 - state.relic("slow_regen")
		state.storm_timer = state.relic("storm_interval")
		state.moon_timer = state.relic("moon_interval")
		state.moon_damage = state.relic("moon_damage")
		for id in state.draw_pile:
			if state.relic_covers("moon_faction", defs[id]):
				state.moon_damage += state.relic("moon_per_card")
		_draw_army(state)
		_order_by_keywords(state)
		state.returns = not siege.is_empty()
		sides.append(state)
		if not siege.is_empty():
			camps.append(_build_camp(side))


func step() -> void:
	if is_finished():
		return
	tick += 1
	for state in sides:
		_update_side(state)
		_update_relics(state)
	_update_tower()
	_flush_spawns()
	_any_haste_aura = units.any(func(u: SimUnit) -> bool: return u.is_alive() and u.def.get("aura", {}).has("haste"))
	_sort_units()
	for u in units:
		u.prev_pos = u.pos
	for u in units:
		if u.is_alive():
			_think(u)
	_separate()
	_keep_off_tower()
	_update_projectiles()
	_update_tunnels()
	UnitStates.update_lobs(self)
	UnitStates.update_puddles(self)
	_flush_spawns()
	_cleanup()
	_sort_units()
	if not siege.is_empty():
		_update_ground()
	_check_end()


func _sort_units() -> void:
	_armies = [[], []]
	_turrets.clear()
	_aura_bearers = [[], []]
	for u in units:
		if u.is_alive():
			_armies[u.side].append(u)
			if _is_rooted(u):
				_turrets.append(u)
			if u.def.has("aura"):
				_aura_bearers[u.side].append(u)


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
		if u.side == side and u.is_alive() and not u.fake:
			total += float(u.def.get("cost", 0))
	for id in sides[side].draw_pile:
		total += float(defs[id].get("cost", 0))
	return int(total)


## What losing this battle costs the run: with camps, more the better the enemy's camp still stands.
func defeat_damage() -> int:
	if siege.is_empty():
		return army_value(1)
	return maxi(int(siege["min_defeat"]), roundi(float(siege["defeat"]) * camp_share(1)))


## Health left in a side's camp, from 0 to 1.
func camp_share(side: int) -> float:
	return clampf(camps[side].hp / camps[side].max_hp, 0.0, 1.0)


func time_limit() -> float:
	return float(siege.get("time_limit", TIME_LIMIT))


## The side that holds less ground, or -1 while both hold the same.
func losing_ground() -> int:
	var lead := front_x - FIELD.get_center().x
	return -1 if absf(lead) < 1.0 else (1 if lead > 0.0 else 0)


## The side whose camp is burning right now, or -1.
func burning_side() -> int:
	return -1 if siege.is_empty() or elapsed() < float(siege["burn_after"]) else losing_ground()


## Energy a side pays for a card, after relics.
func card_cost(side: int, id: String) -> float:
	var cost := float(defs[id]["cost"])
	var state := sides[side]
	if cost <= state.relic("cheap_cost"):
		# Never below 1, and cards that cost less than that keep their cost.
		return maxf(minf(cost, 1.0), cost - state.relic("cheap_discount"))
	return cost


## Damage of the unit's next normal hit, with everything it has gained and the aura it stands in.
func attack_damage(u: SimUnit) -> float:
	var base := float(u.def.get("damage", 0.0)) + u.bonus_damage + (UnitStates.GIANT_DAMAGE if u.states.has("giant") else 0.0)
	return base * u.power * (1.0 + float(aura_at(u)["damage_bonus"]) + u.bless) * (UnitStates.DRUNK_DAMAGE if u.states.has("drunk") else 1.0)


## Seconds between the unit's attacks at its current pace.
func attack_interval(u: SimUnit) -> float:
	var pace := u.slow_factor if u.slow_left > 0.0 else 1.0
	return _attack_cooldown(u) / (pace * _tempo(u))


## How much faster the unit attacks and builds than normal, from relics, a frenzy and auras.
func _tempo(u: SimUnit) -> float:
	var state := sides[u.side]
	var tempo := 1.0
	if is_hasted(u):
		tempo += state.relic("haste_bonus")
	tempo += state.frenzy_bonus
	if _any_haste_aura:
		tempo += float(aura_at(u)["haste"])
	return tempo


func is_hasted(u: SimUnit) -> bool:
	return sides[u.side].haste_left > 0.0


func dispose() -> void:
	for u in units:
		u.target = null
		u.quarry = null
		u.carrier = null
		u.cargo = null
		u.tunnel = null
		u.puppeteer = null
	for p in projectiles:
		p.target = null
		p.source = null
	units.clear()
	_armies = [[], []]
	_turrets.clear()
	_aura_bearers = [[], []]
	projectiles.clear()
	effects.clear()
	camps.clear()


## With a limit on cards per battle, the pile is already shuffled, so its end stays home.
func _draw_army(state: SideState) -> void:
	var limit := int(state.relic("field_cards"))
	if limit <= 0:
		return
	state.benched = state.draw_pile.slice(limit)
	state.draw_pile = state.draw_pile.slice(0, limit)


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
	state.played.append(id)
	# A boss only comes once.
	if not (state.returns and defs[id].has("boss")):
		state.discard.append(id)
	var copies := 1
	if state.double_next > 0:
		state.double_next -= 1
		copies = 2
	if state.played.size() <= int(state.relic("echo_cards")):
		copies += 1
		state.note_relic("echo_cards")
	for i in copies:
		_enter(_spawn(id, state.side))
	var ringleader := _ringleader_for(state.side, id)
	if ringleader:
		_add_effect("rally", ringleader.pos, ringleader.radius)
		var double := _spawn(id, state.side)
		_enter(double)
		double.max_hp *= float(ringleader.def["double_health"])
		double.hp = double.max_hp
	if state.relic("haste_time") > 0.0:
		_rally(state)
	if state.returns and state.draw_pile.is_empty():
		state.reshuffle(rng)
		_order_by_keywords(state)
		state.fallen = 0


## The unit on the field that brings a second copy of cards as cheap as this one. Two such units don't add up.
func _ringleader_for(side: int, id: String) -> SimUnit:
	for u in units:
		if u.side == side and u.is_alive() and u.hex_left <= 0.0 and float(defs[id]["cost"]) <= float(u.def.get("double_cheap", -1.0)):
			return u
	return null


## Relic effects that run on a clock.
func _update_relics(state: SideState) -> void:
	state.haste_left = maxf(0.0, state.haste_left - DT)
	state.storm_timer = _tick_lightning(state, "storm_interval", state.storm_timer, state.relic("storm_damage"), "bottled_storm")
	state.moon_timer = _tick_lightning(state, "moon_interval", state.moon_timer, state.moon_damage, "witching_moon")


## Counts down to a relic's next lightning strike on the healthiest enemy. Returns the time left.
func _tick_lightning(state: SideState, key: String, left: float, damage: float, source_id: String) -> float:
	if state.relic(key) <= 0.0:
		return left
	left -= DT
	if left > 0.0:
		return left
	var target := _healthiest_enemy(state.side)
	if target == null:
		return left
	state.note_relic(key)
	_add_effect("lightning", target.pos, target.radius)
	_damage(target, damage, source_id)
	return state.relic(key)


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
	var bonus := state.relic("might")
	var big_cost := state.relic("big_cost")
	if big_cost > 0.0 and float(u.def.get("cost", 0)) >= big_cost:
		bonus += state.relic("big_bonus")
		u.radius *= 1.2
	if state.deck_size <= int(state.relic("lean_deck")):
		bonus += state.relic("lean_bonus")
	bonus += state.relic("crowd_bonus") * state.deck_size
	u.power = 1.0 + bonus + state.relic("glass_power")
	u.max_hp *= (1.0 + bonus) * (1.0 - state.relic("glass_frailty"))
	if u.fake:
		u.power *= FAKE_POWER
		u.max_hp = 1.0
	u.hp = u.max_hp


## `original` is the unit that this one is a glass copy of. Copies weren't played, so nothing happens "on deploy".
func _spawn(id: String, side: int, at := Vector2.INF, owner_uid := 0, original: SimUnit = null) -> SimUnit:
	var u := SimUnit.new()
	u.uid = _take_uid()
	u.def_id = id
	u.def = defs[id]
	u.side = side
	u.home_side = side
	u.owner_uid = owner_uid
	u.max_hp = u.def["hp"]
	u.hp = u.max_hp
	u.radius = 12.0 * float(u.def.get("scale", 1.0))
	if original:
		u.fake = true
		u.def = original.def
		u.bones = original.bones
		u.bonus_damage = original.bonus_damage
	_apply_relic_stats(u)
	if original:
		u.radius = original.radius / original.swell
	if at == Vector2.INF:
		var x: float = FIELD.position.x + 30.0 if side == 0 else FIELD.end.x - 30.0
		if u.def.get("deploy_at", "") == "front":
			# An army that was pushed back has its front line closer to home.
			var line := FIELD.get_center().x
			if losing_ground() == side:
				line = front_x
			x = clampf(line - _forward(side) * FRONT_LINE_OFFSET, FIELD.position.x + 30.0, FIELD.end.x - 30.0)
		var spread := SPAWN_SPREAD if siege.is_empty() else SIEGE_SPREAD
		u.pos = Vector2(x, FIELD.get_center().y + rng.randf_range(-spread, spread))
	else:
		u.pos = _clamp_to_field(at, u.radius)
	u.prev_pos = u.pos
	u.facing = 1 if side == 0 else -1
	u.cooldown = 0.3
	_start_timers(u)
	units.append(u)
	if u.fake:
		return u
	_stat(id, "deployed", 1.0)
	var on_deploy: Dictionary = u.def.get("on_deploy", {})
	# Whoever flies in brings the others along to where it lands.
	if on_deploy.has("summon") and not (at == Vector2.INF and _is_fired(u)):
		_summon(u, on_deploy["summon"])
	if on_deploy.has("double_next"):
		sides[side].double_next += int(on_deploy["double_next"])
	if on_deploy.has("avenge"):
		var fallen := sides[side].fallen
		if fallen > 0:
			_grow(u, on_deploy["avenge"], fallen)
	return u


## Sets the clocks of everything the unit does now and then.
func _start_timers(u: SimUnit) -> void:
	var spawner: Dictionary = u.def.get("spawner", {})
	if not spawner.is_empty():
		u.spawn_timer = float(spawner["interval"])
	if u.def.has("energy"):
		u.energy_timer = float(u.def["energy"]["interval"])
	if u.def.has("hatch"):
		u.hatch_left = float(u.def["hatch"]["time"])
	if u.def.has("breath"):
		u.breath_timer = float(u.def["breath"]["first"])
	for trick: String in ["hurl", "hook", "puppets", "copies", "lob", "feed"]:
		if u.def.has(trick):
			u.trick_timer = float(u.def[trick]["first"])
	if u.def.has("tunnel"):
		u.dive_left = float(u.def["tunnel"]["first"])
	var pulse: Dictionary = u.def.get("pulse", {})
	u.pulse_timer = float(pulse.get("first", 0.0))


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
			var u := _spawn(spawn["id"], spawn["side"], spawn["pos"], spawn["owner"], spawn.get("original"))
			if spawn.has("mirror_hp"):
				u.mirrored = true
				u.max_hp *= float(spawn["mirror_hp"])
				u.hp = u.max_hp


func _think(u: SimUnit) -> void:
	if u.air_left > 0.0:
		_fly(u)
		return
	_tick_poison(u)
	if not u.is_alive() or u.air_left > 0.0 or _tick_hatch(u):
		return
	if not u.next_body.is_empty():
		_wear_body(u)
	if u.puppeteer:
		u.puppet_left -= DT
		if u.puppet_left <= 0.0 or not u.puppeteer.is_alive() or u.puppeteer.cargo != u:
			_cut_strings(u)
	if u.def.has("bones"):
		_gather_bones(u, u.def["bones"])
	if u.warded and tick > u.warded_at and _count_summons(u, _ward_unit(u)) == 0:
		u.warded = false
	UnitStates.tick(self, u)
	if not u.is_alive() or u.air_left > 0.0:
		return
	var pace := _tick_slow(u)
	if u.states.has("down") or u.states.has("frozen"):
		u.state = SimUnit.State.IDLE
		u.target = null
		return
	if u.hex_left > 0.0:
		_let_go(u)
		_hop_about(u, pace)
		return
	if u.stun_left > 0.0:
		u.stun_left -= DT
		u.state = SimUnit.State.IDLE
		u.target = null
		_let_go(u)
		return
	var tempo := _tempo(u)
	u.cooldown = maxf(0.0, u.cooldown - DT * pace * tempo)
	u.leap_wait = maxf(0.0, u.leap_wait - DT)
	_tick_spawner(u, tempo)
	_tick_pulse(u)
	_tick_energy(u)
	u.slips = false
	var temperament: String = u.def.get("temperament", "aggressive")
	if temperament == "turret" and not u.legs and aura_at(u)["legs"]:
		u.legs = true
		_add_effect("legs", u.pos, u.radius)
	var speed := UnitStates.speed_of(u)

	if u.dive_left > 0.0:
		u.state = SimUnit.State.IDLE
		u.dive_left -= DT
		if u.dive_left <= 0.0:
			_dive(u)
		return
	if u.states.has("burning") and UnitStates.run_burning(self, u, speed):
		return
	if u.def.has("lob") and UnitStates.think_lob(self, u, u.def["lob"]):
		return
	if u.def.has("feed") and UnitStates.think_feed(self, u, u.def["feed"]):
		return
	if u.def.has("hurl") and _think_hurl(u, u.def["hurl"]):
		return
	if u.def.has("rocket") and _think_rocket(u, u.def["rocket"]):
		return
	if u.def.has("puppets") and _think_puppets(u, u.def["puppets"]):
		return
	if u.def.has("copies") and _think_copies(u, u.def["copies"]):
		return
	if u.def.has("bulwark") and _think_bulwark(u, u.def["bulwark"]):
		return
	if u.def.has("hook") and _think_hook(u, u.def["hook"]):
		return
	if u.def.has("rescue") and _think_rescue(u):
		return
	if u.def.has("stampede") and _run_wild(u, speed):
		return
	if u.fear_left > 0.0:
		u.fear_left -= DT
		if _panic(u, speed):
			return

	if temperament == "scared" and not aura_at(u)["fearless"]:
		var threat := _nearest_enemy_to(u.pos, u.side, float(u.def.get("flee_radius", 0.0)))
		if threat == null:
			u.cornered = false
		elif u.cornered or _at_retreat_limit(u):
			u.cornered = true
			_stand_ground(u, threat, speed)
			return
		else:
			var away := (u.pos - threat.pos).normalized() + Vector2(-_forward(u.side) * 0.5, 0.0)
			u.state = SimUnit.State.FLEE
			u.target = null
			_move(u, away.normalized(), speed * FLEE_SPEED_FACTOR)
			return

	if u.def.has("heal"):
		_think_healer(u, speed)
		return
	if not _can_fight(u):
		if u.legs:
			_march_decoy(u, speed)
		else:
			u.state = SimUnit.State.IDLE
		return

	if u.def.has("breath") and _think_breath(u):
		return
	if u.def.has("ram") and not siege.is_empty():
		_ram(u, speed)
		return
	if u.def.has("stampede") and not siege.is_empty():
		_stampede(u, speed)
		return
	if _wants_tower(u):
		u.target = null
		_approach_tower(u, speed)
		return
	if not siege.is_empty():
		if u.def.get("raider", false):
			_raid(u, speed)
			return
		if u.def.has("flanker"):
			if not _flank(u, speed):
				_raid(u, speed)
			return
	if u.def.get("shadowstep", false) and _think_shadow(u, speed):
		return
	var target := _pick_target(u)
	if target == null:
		u.target = null
		if _is_rooted(u):
			u.state = SimUnit.State.IDLE
		elif not siege.is_empty():
			_storm_camp(u, speed)
		else:
			_hold_front_line(u, speed)
		return
	_engage(u, target, speed)


## Picks up a small ally, holds it overhead for a moment and throws it at the enemy's back row.
## Returns true while it is busy with that.
func _think_hurl(u: SimUnit, cfg: Dictionary) -> bool:
	if u.cargo:
		if u.cargo.carrier != u or not u.cargo.is_alive():
			u.cargo = null
			return false
		u.state = SimUnit.State.IDLE
		u.target = null
		u.trick_windup -= DT
		if u.trick_windup <= 0.0:
			_hurl(u, cfg)
		return true
	u.trick_timer -= DT
	if u.trick_timer > 0.0 or u.fear_left > 0.0:
		return false
	var mark := _hurl_mark(u, float(cfg["distance"]))
	if mark == null:
		return false
	var ally := _hurl_cargo(u, float(cfg["reach"]))
	if ally == null:
		return false
	u.trick_timer = float(cfg["interval"])
	u.trick_windup = float(cfg["windup"])
	u.cargo = ally
	u.facing = 1 if mark.pos.x >= u.pos.x else -1
	ally.carrier = u
	ally.air_kind = "held"
	ally.air_time = float(cfg["windup"])
	ally.air_left = ally.air_time
	ally.air_from = ally.pos
	ally.target = null
	return true


## The best body to throw: one that blows up, then the cheapest. Fighters of cost 2 or less that stand near.
func _hurl_cargo(u: SimUnit, reach: float) -> SimUnit:
	var best: SimUnit = null
	var best_score := INF
	for a: SimUnit in _armies[u.side]:
		if a == u or not a.is_exposed() or not (_is_fighter(a) or a.legs) or not _can_be_moved(a):
			continue
		var dist := a.pos.distance_to(u.pos)
		if float(a.def.get("cost", 0)) > 2.0 or dist > reach:
			continue
		var score := float(a.def.get("cost", 0)) * 1000.0 + dist
		if a.def.get("on_death", {}).has("explode"):
			score -= 10000.0
		if a.states.has("burning"):
			score -= 20000.0
		if score < best_score:
			best_score = score
			best = a
	return best


## Shooters first, then whoever stands deepest and in the thickest crowd.
func _hurl_mark(u: SimUnit, distance: float) -> SimUnit:
	var best: SimUnit = null
	var best_score := -INF
	for e: SimUnit in _armies[1 - u.side]:
		if not e.is_exposed():
			continue
		var dist := e.pos.distance_to(u.pos)
		if dist < HURL_MIN or dist > distance:
			continue
		var score := (e.pos.x - u.pos.x) * _forward(u.side) + _crowd_around(e, 60.0) * 50.0
		if _is_ranged(e):
			score += 1000.0
		# A burning body goes where the tar is.
		if e.states.has("tarred") and u.cargo and u.cargo.states.has("burning"):
			score += 5000.0
		if score > best_score:
			best_score = score
			best = e
	return best


func _hurl(u: SimUnit, cfg: Dictionary) -> void:
	var ally := u.cargo
	u.cargo = null
	var mark := _hurl_mark(u, float(cfg["distance"]))
	# Everyone it could have hit is gone, so it just throws ahead.
	var goal := mark.pos if mark else u.pos + Vector2(_forward(u.side) * float(cfg["distance"]) * 0.6, 0.0)
	u.attack_count += 1
	u.facing = 1 if goal.x >= u.pos.x else -1
	effects.append({"kind": "hurl", "pos": u.pos, "radius": u.radius, "tick": tick})
	ally.air_kind = "hurled"
	ally.air_from = u.pos
	ally.air_to = _clamp_to_field(goal, ally.radius)
	ally.air_time = 0.35 + u.pos.distance_to(ally.air_to) / HURL_SPEED
	ally.air_left = ally.air_time
	ally.landing = {"damage": float(cfg["damage"]) * u.power * (1.0 + u.bless), "radius": float(cfg["radius"]), "knockback": float(cfg["knockback"]), "source": u.def_id, "states": cfg.get("states", {})}


## Throws a hook at the nearest shooter and drags it into the middle of its own army.
## Returns true while the chain is out.
func _think_hook(u: SimUnit, cfg: Dictionary) -> bool:
	if u.cargo:
		var prey := u.cargo
		u.state = SimUnit.State.IDLE
		u.target = null
		if u.trick_windup <= 0.0:
			if prey.carrier == u and prey.air_left > 0.0:
				return true
			u.cargo = null
			return false
		if not prey.is_exposed():
			# Somebody else got it first. The next throw comes sooner.
			_let_go(u)
			u.trick_timer = minf(u.trick_timer, 1.0)
			return false
		u.facing = 1 if prey.pos.x >= u.pos.x else -1
		u.trick_windup -= DT
		if u.trick_windup <= 0.0:
			_catch(u, prey, cfg)
		return true
	u.trick_timer -= DT
	if u.trick_timer > 0.0 or u.fear_left > 0.0:
		return false
	var best: SimUnit = null
	var best_dist := float(cfg["range"])
	for e: SimUnit in _armies[1 - u.side]:
		var dist := e.pos.distance_to(u.pos)
		if dist < HOOK_MIN or dist >= best_dist or not e.is_exposed() or not _is_ranged(e) or not _can_be_moved(e):
			continue
		if _armies[u.side].any(func(a: SimUnit) -> bool: return a.cargo == e):
			continue
		best_dist = dist
		best = e
	if best == null:
		return false
	u.trick_timer = float(cfg["interval"])
	u.trick_windup = float(cfg["windup"])
	u.cargo = best
	return true


func _catch(u: SimUnit, prey: SimUnit, cfg: Dictionary) -> void:
	_add_effect("hooked", prey.pos, prey.radius)
	_hit(u, prey, float(cfg["damage"]) * u.power)
	if not prey.is_alive():
		u.cargo = null
		return
	prey.carrier = u
	prey.air_kind = "dragged"
	prey.air_from = prey.pos
	prey.air_to = _hook_spot(u, prey)
	prey.air_time = float(cfg["drag"])
	prey.air_left = prey.air_time
	prey.landing = {"stun": float(cfg["stun"])}
	prey.target = null
	_let_go(prey)


## The middle of the hookman's friends nearby, but never far from the hookman.
func _hook_spot(u: SimUnit, prey: SimUnit) -> Vector2:
	var middle := Vector2.ZERO
	var count := 0
	for a: SimUnit in _armies[u.side]:
		if a.is_alive() and a.pos.distance_to(u.pos) <= HOOK_CROWD:
			middle += a.pos
			count += 1
	var pull := (middle / maxi(1, count) - u.pos).limit_length(HOOK_PULL)
	if pull.length() < 1.0:
		pull = (prey.pos - u.pos).normalized() * (u.radius + prey.radius)
	return _clamp_to_field(u.pos + pull, prey.radius)


## Drops whoever the unit holds overhead, or lets the chain fall if nothing is on it yet.
func _let_go(u: SimUnit) -> void:
	if u.cargo == null:
		return
	if u.cargo.carrier == u and u.cargo.air_kind == "held":
		_come_down(u.cargo)
	if u.cargo.puppeteer == u:
		_cut_strings(u.cargo)
	u.cargo = null
	u.trick_windup = 0.0


func _come_down(u: SimUnit) -> void:
	u.air_left = 0.0
	u.air_kind = ""
	u.carrier = null
	u.landing = {}
	u.cooldown = 0.0
	u.run_up = 0.0


## Another unit has this one in the air: overhead, in flight or on a hook.
func _be_carried(u: SimUnit) -> void:
	if u.air_kind == "held":
		var holder := u.carrier
		if holder == null or not holder.is_alive() or holder.cargo != u:
			_come_down(u)
			return
		# Its holder decides when it goes, so this never runs out by itself.
		u.air_left = maxf(DT, u.air_left - DT)
		u.pos = u.air_from.lerp(holder.pos, clampf((1.0 - u.air_left / u.air_time) * 3.0, 0.0, 1.0))
		u.facing = holder.facing
		return
	u.air_left = maxf(0.0, u.air_left - DT)
	var done := 1.0 - u.air_left / u.air_time
	u.pos = u.air_from.lerp(u.air_to, ease(done, 1.6) if u.air_kind in ["dragged", "rocket"] else done)
	if u.air_kind == "rocket":
		var swing := sin(done * TAU * ROCKET_SWINGS) * sin(PI * done) * float(u.def["rocket"]["wobble"])
		u.pos = _clamp_to_field(u.pos + (u.air_to - u.air_from).normalized().orthogonal() * swing, u.radius)
	if u.air_kind == "tumbling":
		UnitStates.bowl(self, u)
	if u.air_left > 0.0:
		return
	_land(u)


func _land(u: SimUnit) -> void:
	var landing_cfg := u.landing
	var kind := u.air_kind
	var holder := u.carrier
	_come_down(u)
	UnitStates.give_all(self, u, landing_cfg.get("own_states", {}), landing_cfg.get("source", ""), int(landing_cfg.get("side", u.side)))
	if kind == "dug":
		_add_effect("surface", u.pos, u.radius)
		(u.tunnel as Tunnel).uses += int(landing_cfg.get("uses", 0))
		u.tunnel = null
	u.stun_left = float(landing_cfg.get("stun", 0.0))
	if kind == "rocket":
		# The rocket is gone, and its pilot fights on as somebody small.
		_add_effect("explosion", u.pos, float(landing_cfg["radius"]))
		u.def = defs[u.def["rocket"]["pilot"]]
		u.radius = 12.0 * float(u.def.get("scale", 1.0)) * u.swell
		u.forms += 1
	if kind == "rescued":
		_heal(holder, u, u.max_hp * float(landing_cfg["patch"]))
		_add_effect("patched", u.pos, u.radius)
	if not landing_cfg.has("radius"):
		return
	if kind in ["hurled", "launched", "fired"]:
		_add_effect("crash", u.pos, float(landing_cfg["radius"]))
	var doer := int(landing_cfg.get("side", u.side))
	for e in units:
		if e == u or not e.is_exposed() or e.pos.distance_to(u.pos) > float(landing_cfg["radius"]):
			continue
		# Someone who was sent flying lands on friend and foe alike.
		if e.side == u.side and not landing_cfg.get("everyone", false):
			continue
		_damage(e, float(landing_cfg["damage"]), landing_cfg["source"], false, e.side == doer)
		UnitStates.give_all(self, e, landing_cfg.get("states", {}), landing_cfg["source"], doer)
		if u.states.has("burning"):
			UnitStates.ignite(self, e, landing_cfg["source"], doer)
		UnitStates.push(self, e, (e.pos - u.pos).normalized() * float(landing_cfg["knockback"]), {"source": landing_cfg["source"], "side": doer})
	if kind == "rocket" or u.states.has("burning"):
		UnitStates.light_tar(self, u.pos, float(landing_cfg["radius"]), landing_cfg["source"], doer)
	# Whatever blows up when it dies doesn't survive the landing.
	if kind == "hurled" and u.def.get("on_death", {}).has("explode"):
		_die(u)
	if kind == "fired":
		if u.def.get("on_deploy", {}).has("summon"):
			_summon(u, u.def["on_deploy"]["summon"])
		# Whatever it does now and then, it does first thing.
		u.pulse_timer = 0.0


## How a card that was just played gets onto the field.
func _enter(u: SimUnit) -> void:
	if _is_fired(u):
		_fire(u)
	else:
		_use_tunnel(u)


func _is_fired(u: SimUnit) -> bool:
	return u.def.has("fired") and not siege.is_empty()


## The camp shoots the unit over the line, into the biggest crowd near it.
func _fire(u: SimUnit) -> void:
	var cfg: Dictionary = u.def["fired"]
	var goal := _fired_goal(u) + Vector2(rng.randf_range(-FIRED_SPREAD, FIRED_SPREAD), rng.randf_range(-FIRED_SPREAD, FIRED_SPREAD))
	effects.append({"kind": "fired", "pos": u.pos, "radius": u.radius, "tick": tick, "side": u.side})
	u.air_kind = "fired"
	u.air_from = u.pos
	u.air_to = _clamp_to_field(goal, u.radius)
	u.air_time = 0.4 + u.pos.distance_to(u.air_to) / FIRED_SPEED
	u.air_left = u.air_time
	u.landing = {"damage": float(cfg["damage"]) * u.power, "radius": float(cfg["radius"]), "knockback": float(cfg["knockback"]), "states": cfg["states"], "source": u.def_id}


func _fired_goal(u: SimUnit) -> Vector2:
	var forward := _forward(u.side)
	var best: SimUnit = null
	var best_score := -INF
	for e: SimUnit in _armies[1 - u.side]:
		var depth := (e.pos.x - front_x) * forward
		if not e.is_exposed() or depth > FIRED_DEPTH or absf(e.pos.x - camps[e.side].pos.x) < FIRED_EDGE:
			continue
		var score := _crowd_around(e, 75.0) * 200.0 + depth
		if score > best_score:
			best_score = score
			best = e
	if best:
		return best.pos
	return Vector2(clampf(front_x + forward * 40.0, FIELD.position.x + FIRED_EDGE, FIELD.end.x - FIRED_EDGE), u.pos.y)


## Sends a card that was just played to a tunnel of its side, if there is one and the unit fights hand to hand.
func _use_tunnel(u: SimUnit) -> void:
	if not _is_fighter(u) or not _can_be_moved(u) or u.def.has("tunnel") or u.def.get("deploy_at", "") == "front":
		return
	for hole in tunnels:
		if hole.side == u.side and hole.uses > 0:
			hole.uses -= 1
			u.tunnel = hole
			u.pos = _clamp_to_field(hole.from, u.radius)
			u.prev_pos = u.pos
			u.dive_left = DIVE_TIME
			return


## Into the ground here, and out on the other side of the fight.
func _dive(u: SimUnit) -> void:
	u.dive_left = 0.0
	_add_effect("dive", u.pos, u.radius)
	var way: Tunnel = u.tunnel
	if way == null:
		var cfg: Dictionary = u.def["tunnel"]
		way = Tunnel.new()
		way.side = u.side
		way.from = u.pos
		way.to = _tunnel_exit(u)
		way.speed = float(cfg["speed"])
		tunnels.append(way)
		u.landing = {"damage": float(cfg["damage"]) * u.power, "radius": float(cfg["radius"]), "knockback": float(cfg["knockback"]), "source": u.def_id, "uses": int(cfg["uses"])}
	u.tunnel = way
	u.target = null
	u.air_kind = "dug"
	u.air_from = u.pos
	u.air_to = way.to
	# The way is quicker once it has been dug.
	u.air_time = 0.3 + u.pos.distance_to(way.to) / (way.speed * (1.5 if u.landing.is_empty() else 1.0))
	u.air_left = u.air_time


func _tunnel_exit(u: SimUnit) -> Vector2:
	var forward := _forward(u.side)
	var near := FIELD.position.x + TUNNEL_EDGE
	var far := FIELD.end.x - TUNNEL_EDGE
	var spot := Vector2(clampf(front_x + forward * TUNNEL_DEPTH, near, far), clampf(u.pos.y, FIELD.position.y + 60.0, FIELD.end.y - 60.0))
	var best_dist := TUNNEL_SEEK
	var prey: SimUnit = null
	for e: SimUnit in _armies[1 - u.side]:
		if e.is_exposed() and _is_ranged(e) and e.pos.distance_to(spot) < best_dist:
			best_dist = e.pos.distance_to(spot)
			prey = e
	if prey:
		spot = Vector2(clampf(prey.pos.x + forward * TUNNEL_BEHIND, near, far), prey.pos.y)
	return _clamp_to_field(spot, u.radius)


func _update_tunnels() -> void:
	for hole in tunnels:
		# One that is still being dug isn't open yet.
		if hole.uses <= 0 and not _armies[hole.side].any(func(u: SimUnit) -> bool: return u.tunnel == hole):
			hole.fading -= DT
	tunnels = tunnels.filter(func(hole: Tunnel) -> bool: return hole.fading > 0.0)


## Rolls straight at the enemy's camp, faster and faster. Whoever is in the way is thrown aside; only turrets and bosses
## stop it, and it batters those down.
func _ram(u: SimUnit, speed: float) -> void:
	u.slips = true
	u.target = null
	var wall := _trample(u, 1 - u.side, u.def["ram"], Vector2(_forward(u.side), 0.0))
	if wall:
		_engage(u, wall, speed)
		return
	_storm_camp(u, speed * (0.45 + 0.9 * minf(1.0, u.run_up / RAM_ROLL)))


## Knocks over everyone of a side who stands in the way. Returns whoever doesn't budge, or null.
func _trample(u: SimUnit, side: int, cfg: Dictionary, heading: Vector2) -> SimUnit:
	var rolling := u.run_up > RAM_START
	var across := Vector2(-heading.y, heading.x)
	for e: SimUnit in _armies[side].duplicate():
		if e == u or not e.is_exposed():
			continue
		var offset := e.pos - u.pos
		var touch := e.radius + u.radius + 4.0
		if offset.length() > touch or offset.dot(heading) < -u.radius * 0.4:
			continue
		var off := offset.dot(across)
		if not _rolls_over(u, e):
			if absf(off) < touch * 0.8:
				return e
			continue
		if not rolling or e.stun_left > 0.0 or e.states.has("down"):
			continue
		var aside := signf(off) if absf(off) > 1.0 else (1.0 if e.uid % 2 == 0 else -1.0)
		_add_effect("trample", e.pos, e.radius)
		if side == u.side:
			_damage(e, float(cfg["own_damage"]) * u.power, u.def_id, false, true)
		else:
			_hit(u, e, float(cfg["damage"]) * u.power)
		if e.is_alive():
			UnitStates.push(self, e, (heading * 0.35 + across * aside).normalized() * float(cfg["knockback"]), {"source": u.def_id, "side": u.side, "down": float(cfg["stun"])})
	return null


## Whether a unit walks right over another one instead of bumping into it. A ram does that to everyone who can be moved,
## an elephant only to those who are small enough.
func _rolls_over(u: SimUnit, other: SimUnit) -> bool:
	if not _can_be_moved(other):
		return false
	return u.def.has("ram") or (u.def.has("stampede") and other.states.has("down")) or (u.def.has("stampede") and other.radius <= float(u.def["stampede"]["small"]))


## Marches at the nearest enemy ahead and right over the small ones. Big ones have to be fought.
func _stampede(u: SimUnit, speed: float) -> void:
	u.slips = true
	u.target = null
	var ahead := Vector2(_forward(u.side), 0.0)
	var best_dist := float(u.def["aggro"])
	for e: SimUnit in _armies[1 - u.side]:
		var offset := e.pos - u.pos
		# Whoever lies on the ground or stands off to the side doesn't make it turn around.
		if not e.is_exposed() or e.is_floored() or offset.length() >= best_dist or offset.x * _forward(u.side) < absf(offset.y) * 0.6:
			continue
		best_dist = offset.length()
		ahead = offset.normalized()
	var wall := _trample(u, 1 - u.side, u.def["stampede"], ahead)
	if wall:
		_engage(u, wall, speed)
	elif best_dist < float(u.def["aggro"]):
		u.state = SimUnit.State.MOVE
		_move(u, ahead, speed)
	else:
		_storm_camp(u, speed)


## Badly hurt or scared, an elephant turns around and runs through its own army for a while.
## A banner that keeps units from fleeing keeps it calm too. Returns true while it runs.
func _run_wild(u: SimUnit, speed: float) -> bool:
	var cfg: Dictionary = u.def["stampede"]
	if u.panic_left <= 0.0:
		var hurt := not u.panicked and u.hp <= u.max_hp * float(cfg["panic_at"])
		if (not hurt and u.fear_left <= 0.0) or aura_at(u)["fearless"]:
			return false
		u.panicked = u.panicked or hurt
		u.panic_left = float(cfg["panic"])
		u.run_up = 0.0
		_add_effect("panic", u.pos, u.radius)
	u.fear_left = 0.0
	u.panic_left -= DT
	u.slips = true
	u.target = null
	u.planted = false
	var friend: SimUnit = null
	var best_dist := PANIC_SEEK
	for a: SimUnit in _armies[u.side]:
		if a != u and a.is_exposed() and not a.is_floored() and _rolls_over(u, a) and a.pos.distance_to(u.pos) < best_dist:
			best_dist = a.pos.distance_to(u.pos)
			friend = a
	var heading := (friend.pos - u.pos).normalized() if friend and best_dist > 1.0 else Vector2(-_forward(u.side), 0.0)
	_trample(u, u.side, cfg, heading)
	_trample(u, 1 - u.side, cfg, heading)
	u.state = SimUnit.State.FLEE
	_move(u, heading, speed * PANIC_SPEED)
	if u.panic_left <= 0.0:
		u.run_up = 0.0
	return true


## Holds a mirror up to the priciest ally near, and then two copies of it step out of the glass.
func _think_copies(u: SimUnit, cfg: Dictionary) -> bool:
	if u.trick_windup > 0.0:
		u.state = SimUnit.State.IDLE
		u.target = null
		if u.cargo == null or not u.cargo.is_exposed():
			u.cargo = null
			u.trick_windup = 0.0
			u.trick_timer = 1.0
			return false
		u.facing = 1 if u.cargo.pos.x >= u.pos.x else -1
		u.trick_windup -= DT
		if u.trick_windup <= 0.0:
			_make_copies(u, u.cargo, int(cfg["count"]))
			u.cargo = null
			u.trick_timer = float(cfg["interval"])
		return true
	u.trick_timer -= DT
	if u.trick_timer > 0.0 or u.fear_left > 0.0 or _count_fakes(u) > 0:
		return false
	var best: SimUnit = null
	for a: SimUnit in _armies[u.side]:
		if a == u or not _can_be_copied(a) or a.pos.distance_to(u.pos) > float(cfg["range"]):
			continue
		if best == null or float(a.def["cost"]) > float(best.def["cost"]):
			best = a
	if best == null:
		return false
	u.cargo = best
	u.trick_windup = float(cfg["windup"])
	return true


func _make_copies(u: SimUnit, original: SimUnit, count: int) -> void:
	_add_effect("copies", original.pos, original.radius)
	for i in count:
		var angle := PI * 0.5 + TAU * i / count
		_pending_spawns.append({
			"id": original.def_id, "side": u.side, "owner": u.uid, "original": original,
			"pos": original.pos + Vector2.from_angle(angle) * (original.radius * 2.0 + 10.0),
		})


## No copies of copies, of other witches, or of anything that would hatch into something real.
func _can_be_copied(a: SimUnit) -> bool:
	return a.is_exposed() and not a.fake and a.hex_left <= 0.0 and float(a.def.get("cost", 0)) > 0.0 \
		and not a.def.has("copies") and not a.def.has("boss") and not a.def.has("hatch")


func _count_fakes(owner: SimUnit) -> int:
	var count := 0
	for u in units:
		if u.fake and u.owner_uid == owner.uid and u.is_alive():
			count += 1
	return count


## The bones of everyone who fell near fly to the colossus and become a part of it. With enough of them it is a giant.
func _gather_bones(u: SimUnit, cfg: Dictionary) -> void:
	for i in range(remains.size() - 1, -1, -1):
		if u.bones >= int(cfg["max"]):
			return
		var at: Vector2 = remains[i]["pos"]
		if at.distance_to(u.pos) > u.radius + float(cfg["reach"]):
			continue
		remains.remove_at(i)
		u.bones += 1
		u.max_hp += float(cfg["hp"])
		u.hp += float(cfg["hp"])
		u.bonus_damage += float(cfg["damage"])
		u.radius = 12.0 * float(u.def.get("scale", 1.0)) * (1.0 + float(cfg["size"]) * u.bones) * u.swell
		effects.append({"kind": "bones", "pos": u.pos, "radius": u.radius, "tick": tick, "from": at})
		if cfg.has("giant") and u.bones >= int(cfg["giant_at"]):
			u.def = defs[cfg["giant"]]
			u.forms += 1
			effects.append({"kind": "shout", "pos": u.pos, "radius": u.radius, "tick": tick, "text": "It towers!"})
			return


## Lights the fuse once there is somebody to fly at, and then rides the rocket into the thickest crowd in reach.
func _think_rocket(u: SimUnit, cfg: Dictionary) -> bool:
	if u.trick_windup > 0.0:
		u.state = SimUnit.State.IDLE
		u.target = null
		u.trick_windup -= DT
		if u.trick_windup <= 0.0:
			_launch(u, cfg)
		return true
	if u.fear_left > 0.0 or _rocket_mark(u, float(cfg["distance"])) == null:
		return false
	u.trick_windup = float(cfg["windup"])
	return true


func _rocket_mark(u: SimUnit, distance: float) -> SimUnit:
	var best: SimUnit = null
	var best_score := -INF
	for e: SimUnit in _armies[1 - u.side]:
		var dist := e.pos.distance_to(u.pos)
		if not e.is_exposed() or dist < ROCKET_MIN or dist > distance:
			continue
		var score := _crowd_around(e, 75.0) * 200.0 + dist
		if score > best_score:
			best_score = score
			best = e
	return best


func _launch(u: SimUnit, cfg: Dictionary) -> void:
	var mark := _rocket_mark(u, float(cfg["distance"]))
	var goal := mark.pos if mark else u.pos + Vector2(_forward(u.side) * float(cfg["distance"]) * 0.7, 0.0)
	_add_effect("launch", u.pos, u.radius)
	u.air_kind = "rocket"
	u.air_from = u.pos
	u.air_to = _clamp_to_field(goal, u.radius)
	u.air_time = 0.3 + u.pos.distance_to(u.air_to) / ROCKET_SPEED
	u.air_left = u.air_time
	u.landing = {"damage": float(cfg["damage"]) * u.power * (1.0 + u.bless), "radius": float(cfg["radius"]), "knockback": float(cfg["knockback"]), "source": u.def_id, "states": cfg.get("states", {})}


## Sticks the shield into the ground when enemies come near. From then on the unit only fights those who come to it,
## until nobody has been near for a while.
func _think_bulwark(u: SimUnit, cfg: Dictionary) -> bool:
	var near := _nearest_enemy_to(u.pos, u.side, float(cfg["range"]))
	if not u.planted:
		if near == null:
			return false
		u.planted = true
		u.quiet_time = 0.0
		_add_effect("plant", u.pos + Vector2(_forward(u.side) * u.radius, 0.0), float(cfg["width"]) * 0.5)
	u.quiet_time = 0.0 if near else u.quiet_time + DT
	if u.quiet_time > SHIELD_WAIT:
		u.planted = false
		return false
	u.run_up = 0.0
	if near and _in_range(u, near):
		_engage(u, near, 0.0)
	else:
		u.target = null
		u.state = SimUnit.State.IDLE
		u.facing = int(_forward(u.side))
	return true


## The planted shield that a shot runs into on its way from one point to another, or null.
func _shield_between(from: Vector2, to: Vector2, side: int) -> SimUnit:
	for u: SimUnit in _armies[1 - side]:
		if not u.planted or not u.is_exposed():
			continue
		var x := u.pos.x + _forward(u.side) * (u.radius + 6.0)
		if (from.x - x) * _forward(u.side) < 0.0 or (to.x - x) * _forward(u.side) > 0.0 or is_equal_approx(from.x, to.x):
			continue
		var y := lerpf(from.y, to.y, (x - from.x) / (to.x - from.x))
		if absf(y - u.pos.y) <= float(u.def["bulwark"]["width"]) * 0.5:
			return u
	return null


## Takes the strings of the most expensive enemy near and stands still while that one fights for its side.
func _think_puppets(u: SimUnit, cfg: Dictionary) -> bool:
	if u.cargo:
		if u.cargo.puppeteer != u:
			u.cargo = null
			return false
		u.state = SimUnit.State.IDLE
		u.target = null
		u.facing = 1 if u.cargo.pos.x >= u.pos.x else -1
		return true
	u.trick_timer -= DT
	if u.trick_timer > 0.0 or u.fear_left > 0.0:
		return false
	var best: SimUnit = null
	var best_score := -INF
	for e: SimUnit in _armies[1 - u.side]:
		if not e.is_exposed() or not _can_be_moved(e) or not _can_fight(e) or e.fake or e.puppeteer or e.hex_left > 0.0:
			continue
		var dist := e.pos.distance_to(u.pos)
		var score := float(e.def.get("cost", 0)) * 1000.0 - dist
		if dist <= float(cfg["range"]) and score > best_score:
			best_score = score
			best = e
	if best == null:
		return false
	u.trick_timer = float(cfg["interval"])
	u.cargo = best
	best.puppeteer = u
	best.puppet_left = float(cfg["time"]) * (FAKE_POWER if u.fake else 1.0)
	_add_effect("strings", best.pos, best.radius)
	_change_side(best, u.side)
	return true


func _cut_strings(u: SimUnit) -> void:
	var master := u.puppeteer
	u.puppeteer = null
	u.puppet_left = 0.0
	if master.cargo == u:
		master.cargo = null
	if u.is_alive():
		_change_side(u, u.home_side)


## Everybody forgets what they had planned with or against the unit.
func _change_side(u: SimUnit, side: int) -> void:
	_let_go(u)
	u.side = side
	u.target = null
	u.quarry = null
	u.wing = 0
	u.planted = false
	u.trick_windup = 0.0
	for other in units:
		if other.target == u:
			other.target = null
		if other.quarry == u:
			other.quarry = null
		if other.cargo == u and u.puppeteer != other:
			other.cargo = null
			other.trick_windup = 0.0
	_sort_units()


## Pulls a card out of the fight at the very moment it would die, if a cleric near it is ready. Those who are of use
## when they die are left to it, and nobody gets pulled out of a block of ice.
func _try_rescue(u: SimUnit) -> bool:
	if u.owner_uid != 0 or u.fake or u.puppeteer or u.def.has("on_death") or u.def.has("boss") or _is_rooted(u) or u.states.has("frozen"):
		return false
	var savior: SimUnit = null
	var best_dist := INF
	for a: SimUnit in _armies[u.side]:
		if a == u or not a.def.has("rescue") or not a.is_exposed() or a.trick_timer > 0.0 or a.cargo or a.hex_left > 0.0 or a.is_floored() or a.states.has("burning"):
			continue
		var dist := a.pos.distance_to(u.pos)
		if dist <= float(a.def["rescue"]["range"]) and dist < best_dist:
			best_dist = dist
			savior = a
	if savior == null:
		return false
	var cfg: Dictionary = savior.def["rescue"]
	_let_go(u)
	UnitStates.end_all(self, u)
	savior.trick_timer = float(cfg["interval"])
	savior.cargo = u
	savior.facing = 1 if u.pos.x >= savior.pos.x else -1
	u.hp = 1.0
	u.poisons.clear()
	u.planted = false
	u.target = null
	u.fear_left = 0.0
	u.slow_left = 0.0
	u.chills = 0
	u.dive_left = 0.0
	u.tunnel = null
	u.carrier = savior
	u.air_kind = "rescued"
	u.air_from = u.pos
	u.air_to = _clamp_to_field(savior.pos - Vector2(_forward(u.side) * (savior.radius + u.radius + 14.0), 0.0), u.radius)
	u.air_time = float(cfg["drag"])
	u.air_left = u.air_time
	u.landing = {"patch": float(cfg["patch"])}
	_add_effect("rescued", u.pos, u.radius)
	return true


## Returns true while a cleric hauls somebody in.
func _think_rescue(u: SimUnit) -> bool:
	u.trick_timer = maxf(0.0, u.trick_timer - DT)
	if u.cargo == null:
		return false
	if u.cargo.carrier != u or u.cargo.air_left <= 0.0:
		u.cargo = null
		return false
	u.state = SimUnit.State.IDLE
	u.target = null
	return true


## A decoy on legs walks up to the nearest enemy and stays in front of it.
func _march_decoy(u: SimUnit, speed: float) -> void:
	var foe := _nearest_enemy_to(u.pos, u.side, INF)
	var ahead := Vector2(_forward(u.side), 0.0)
	var gap := FIELD.end.x - FIRED_EDGE - u.pos.x if u.side == 0 else u.pos.x - FIELD.position.x - FIRED_EDGE
	if foe:
		ahead = (foe.pos - u.pos).normalized()
		gap = foe.pos.distance_to(u.pos) - foe.radius - u.radius - DECOY_GAP
	if gap <= 0.0:
		u.state = SimUnit.State.IDLE
		return
	u.state = SimUnit.State.MOVE
	_move(u, ahead, speed)


## Whether the unit stands where it was built, like every turret that has no legs.
func _is_rooted(u: SimUnit) -> bool:
	return u.def.get("temperament", "") == "turret" and not u.legs


## Bosses, turrets and giants can't be pushed, hooked or thrown.
func _can_be_moved(u: SimUnit) -> bool:
	return not _is_rooted(u) and not u.def.has("boss") and not u.planted and not u.states.has("giant")


## A snatcher slips into the body of whoever it has just killed and is that unit from now on, until its next kill.
## Its card is still its own, so that is what comes back with the next shuffle.
func _wear_body(u: SimUnit) -> void:
	_let_go(u)
	UnitStates.end_all(self, u)
	u.tunnel = null
	u.dive_left = 0.0
	var kept := u.hp
	u.def = u.next_body
	u.next_body = {}
	u.bodies += 1
	u.forms += 1
	u.planted = false
	u.bones = 0
	u.panicked = false
	u.panic_left = 0.0
	u.bonus_damage = 0.0
	u.radius = 12.0 * float(u.def.get("scale", 1.0))
	u.max_hp = u.def["hp"]
	_apply_relic_stats(u)
	# A small body never costs it health.
	u.hp = maxf(kept, u.max_hp * float(defs[u.def_id]["snatch"]["health"]))
	u.max_hp = maxf(u.max_hp, u.hp)
	u.poisons.clear()
	u.quarry = null
	u.wing = 0
	u.stepped = false
	u.target = null
	u.run_up = 0.0
	u.cooldown = 0.3
	u.spawn_timer = 0.0
	_start_timers(u)
	effects.append({"kind": "snatch", "pos": u.pos, "radius": u.radius, "tick": tick, "from": u.body_from})


## Bosses, turrets and decoys are no bodies to wear. Everybody else is, down to the smallest goblin.
func _is_body(victim: SimUnit) -> bool:
	return not victim.fake and not victim.def.has("boss") and victim.def.get("temperament", "") != "turret" and _can_fight(victim)


## The camp stands behind the whole edge of the field, in place of a unit so that shots can fly at it.
func _build_camp(side: int) -> SimUnit:
	var camp := SimUnit.new()
	camp.uid = _take_uid()
	camp.side = side
	camp.max_hp = float(siege["camp_hp"])
	camp.hp = camp.max_hp
	camp.pos = Vector2(FIELD.position.x if side == 0 else FIELD.end.x, FIELD.get_center().y)
	camp.prev_pos = camp.pos
	return camp


## Nobody in the way: walk straight at the enemy's camp and strike it.
func _storm_camp(u: SimUnit, speed: float) -> void:
	var camp := camps[1 - u.side]
	if absf(camp.pos.x - u.pos.x) - u.radius > maxf(float(u.def["range"]), 4.0):
		u.state = SimUnit.State.MOVE
		_move(u, Vector2(_forward(u.side), 0.0), speed)
		return
	u.state = SimUnit.State.ATTACK
	u.facing = int(_forward(u.side))
	if u.cooldown > 0.0:
		return
	u.cooldown = _attack_cooldown(u)
	var charge := UnitStates.spend_charge(u)
	var rush := 1.0
	if not charge.is_empty():
		rush = float(charge["multiplier"])
		_add_effect("charge", u.pos, 30.0)
	u.run_up = 0.0
	u.attack_count += 1
	if u.def.get("self_destruct", false):
		_hurt_camp(camp, float(u.def["on_death"]["explode"]["damage"]), u.def_id)
		_die(u)
	elif u.def.has("chain"):
		_add_bolt([u.pos, Vector2(camp.pos.x, u.pos.y)] as Array[Vector2])
		_hurt_camp(camp, _camp_damage(u), u.def_id)
	elif u.def.has("projectile"):
		_shoot(u, camp, _camp_damage(u))
		projectiles[-1].spot = Vector2(camp.pos.x, u.pos.y)
	else:
		_hurt_camp(camp, _camp_damage(u) * rush, u.def_id)


## Rides around the fight to the enemy's camp. On the way it only stops for a taunt and for shooters nobody protects.
func _raid(u: SimUnit, speed: float) -> void:
	var target := _taunter_near(u)
	if target == null:
		target = _lone_shooter(u)
	if target:
		_engage(u, target, speed)
		return
	u.target = null
	u.slips = true
	var wall := camps[1 - u.side].pos.x
	if absf(wall - u.pos.x) > CUT_IN:
		_ride_wing(u, speed)
	else:
		_storm_camp(u, speed)


func _lone_shooter(u: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_dist := RAID_HUNT
	for e: SimUnit in _armies[1 - u.side]:
		if e.side == u.side or not e.is_exposed() or not _is_ranged(e) or e.pos.distance_to(u.pos) >= best_dist:
			continue
		if not units.any(func(g: SimUnit) -> bool: return g.side == e.side and _is_fighter(g) and g.pos.distance_to(e.pos) <= RAID_GUARD):
			best_dist = e.pos.distance_to(u.pos)
			best = e
	return best


## Rides around the fight to a ranged unit and stays on it until it dies, and lets nobody but a taunt stop it.
## Returns false when there is none.
func _flank(u: SimUnit, speed: float) -> bool:
	if u.quarry and not u.quarry.is_exposed():
		u.quarry = null
	if u.quarry == null:
		var best_dist := INF
		for e: SimUnit in _armies[1 - u.side]:
			if e.side != u.side and e.is_exposed() and _is_ranged(e) and e.pos.distance_to(u.pos) < best_dist:
				best_dist = e.pos.distance_to(u.pos)
				u.quarry = e
		u.wing = 0
	if u.quarry == null:
		return false
	var prey := u.quarry
	var close := u.pos.distance_to(prey.pos) <= CUT_IN
	var bait := _taunter_near(u)
	if bait:
		_engage(u, bait, speed)
		return true
	u.slips = true
	# Past the line, or level with its prey, it cuts in.
	var past := (u.pos.x - front_x) * _forward(u.side) > LINE_PASSED or (u.pos.x - prey.pos.x) * _forward(u.side) > -LINE_PASSED
	if close or past:
		var gap := u.pos.distance_to(prey.pos) - prey.radius - u.radius
		if gap <= float(u.def["range"]):
			_engage(u, prey, speed)
		else:
			u.target = prey
			u.state = SimUnit.State.MOVE
			_move(u, _around_fighters(u, (prey.pos - u.pos).normalized()), speed)
		return true
	u.target = null
	_ride_wing(u, speed)
	return true


## Vanishes the first time an enemy fighter is in its face, and comes out behind the nearest ranged unit. From then on
## it only goes for those. Returns false when it should fight like any other unit.
func _think_shadow(u: SimUnit, speed: float) -> bool:
	if u.quarry and not u.quarry.is_exposed():
		u.quarry = null
	if u.quarry == null:
		var best_dist := INF
		for e: SimUnit in _armies[1 - u.side]:
			if e.side != u.side and e.is_exposed() and _is_ranged(e) and e.pos.distance_to(u.pos) < best_dist:
				best_dist = e.pos.distance_to(u.pos)
				u.quarry = e
	if u.quarry == null:
		return false
	if u.stepped:
		_engage(u, u.quarry, speed)
		return true
	var met := units.any(func(e: SimUnit) -> bool:
		return e.side != u.side and _is_fighter(e) and e.pos.distance_to(u.pos) - e.radius - u.radius <= STEP_CONTACT)
	if not met:
		return false
	u.stepped = true
	_add_effect("smoke", u.pos, u.radius)
	var prey := u.quarry
	u.pos = _clamp_to_field(prey.pos + Vector2(_forward(u.side) * (prey.radius + u.radius + 4.0), 0.0), u.radius)
	# Without this it would be drawn sliding across the field.
	u.prev_pos = u.pos
	u.cooldown = minf(u.cooldown, 0.25)
	_add_effect("smoke", u.pos, u.radius)
	_engage(u, prey, speed)
	return true


## Out to the edge of the field with fewer enemy fighters on that half, and then along it.
func _ride_wing(u: SimUnit, speed: float) -> void:
	if u.wing == 0:
		var lean := 0
		for e in units:
			if e.side != u.side and _is_fighter(e):
				lean += -1 if e.pos.y < FIELD.get_center().y else 1
		# With as many on both, the nearer edge.
		u.wing = -signi(lean) if lean != 0 else (1 if u.pos.y > FIELD.get_center().y else -1)
	var lane := FIELD.position.y + WING if u.wing < 0 else FIELD.end.y - WING
	var out := clampf((lane - u.pos.y) / 60.0, -1.5, 1.5)
	u.state = SimUnit.State.MOVE
	_move(u, _around_fighters(u, Vector2(_forward(u.side), out).normalized()), speed)


## Bends a step away from enemy fighters nearby, more the closer they are.
func _around_fighters(u: SimUnit, dir: Vector2) -> Vector2:
	var push := Vector2.ZERO
	for e: SimUnit in _armies[1 - u.side]:
		if e.side == u.side or not _is_fighter(e):
			continue
		var offset := u.pos - e.pos
		var dist := offset.length()
		if dist < SHY and dist > 0.001:
			push += offset / dist * (1.0 - dist / SHY)
	return (dir + push.limit_length(0.8)).normalized()


## Someone who can stop a rider: alive, awake and fighting hand to hand.
func _is_fighter(u: SimUnit) -> bool:
	return u.is_alive() and not _is_ranged(u) and _can_fight(u) and u.hex_left <= 0.0


## Poison does all of its damage to a camp at once.
func _camp_damage(u: SimUnit) -> float:
	var dose: Dictionary = u.def.get("on_hit", {}).get("poison", {})
	return attack_damage(u) + float(dose.get("dps", 0.0)) * float(dose.get("duration", 0.0))


## Camps never heal. Each one sounds its alarm once, which throws back everyone who is on its ground.
func _hurt_camp(camp: SimUnit, amount: float, source_id: String) -> void:
	if camp.hp <= 0.0:
		return
	var dealt := minf(amount, camp.hp)
	camp.hp -= dealt
	camp.hurt_count += 1
	if not source_id.is_empty():
		_stat(source_id, "damage", dealt)
		var tally := damage_by[1 - camp.side]
		tally[source_id] = float(tally.get(source_id, 0.0)) + dealt
	if camp.phase == 0 and camp.hp > 0.0 and camp.hp <= camp.max_hp * float(siege["alarm_at"]):
		_sound_alarm(camp)


func _sound_alarm(camp: SimUnit) -> void:
	camp.phase = 1
	var reach := float(siege["alarm_reach"])
	effects.append({"kind": "alarm", "pos": camp.pos, "radius": reach, "tick": tick, "side": camp.side})
	for e in units:
		if e.side == camp.side or not e.is_exposed() or absf(e.pos.x - camp.pos.x) > reach:
			continue
		var gap := reach - absf(e.pos.x - camp.pos.x)
		UnitStates.push(self, e, Vector2(_forward(camp.side) * gap, 0.0), {"source": "", "side": camp.side, "bowls": false, "down": 0.0})
		if not e.def.has("boss"):
			e.fear_left = maxf(e.fear_left, float(siege["alarm_fear"]))
	var state := sides[camp.side]
	state.energy = minf(state.max_energy, state.energy + float(siege["alarm_energy"]))


## Moves the line between the armies, and burns the camp of the side with less ground once it is late enough.
func _update_ground() -> void:
	var middle := (_advance_of(0) + _advance_of(1)) * 0.5
	front_x = move_toward(front_x, middle, LINE_SPEED * DT)
	var side := burning_side()
	if side >= 0:
		var pace := float(siege["burn_growth"]) * (elapsed() - float(siege["burn_after"]))
		_hurt_camp(camps[side], camps[side].max_hp * pace * DT, "")


## How far a side's foremost fighters have come, as an x. Its own edge when it has none.
func _advance_of(side: int) -> float:
	var reached: Array[float] = []
	for u in units:
		if u.side == side and u.is_alive() and _can_fight(u) and u.air_left <= 0.0:
			reached.append((u.pos.x - camps[side].pos.x) * _forward(side))
	if reached.is_empty():
		return camps[side].pos.x
	reached.sort()
	var foremost := reached.slice(-VANGUARD)
	var total := 0.0
	for depth in foremost:
		total += depth
	return camps[side].pos.x + _forward(side) * total / foremost.size()


func _at_retreat_limit(u: SimUnit) -> bool:
	var from_own_edge := u.pos.x - FIELD.position.x if u.side == 0 else FIELD.end.x - u.pos.x
	return from_own_edge <= FIELD.size.x * RETREAT_LIMIT


## A cornered unit uses its usual target if that is in range, and otherwise turns on whatever is closing in.
func _stand_ground(u: SimUnit, threat: SimUnit, speed: float) -> void:
	if u.def.has("heal"):
		var patient := _most_injured_ally(u, float(u.def["aggro"]))
		if patient and _in_range(u, patient):
			_think_healer(u, speed)
		else:
			u.target = null
			u.state = SimUnit.State.IDLE
		return
	var target := _pick_target(u)
	_engage(u, target if target and _in_range(u, target) else threat, speed)


func _in_range(u: SimUnit, other: SimUnit) -> bool:
	return u.pos.distance_to(other.pos) - other.radius - u.radius <= float(u.def["range"])


func _engage(u: SimUnit, target: SimUnit, speed: float) -> void:
	u.target = target
	var gap := u.pos.distance_to(target.pos) - target.radius - u.radius
	if gap <= float(u.def["range"]):
		u.state = SimUnit.State.ATTACK
		u.facing = 1 if target.pos.x >= u.pos.x else -1
		if u.cooldown <= 0.0:
			if not UnitStates.hit_friend(self, u):
				_attack(u, target)
			u.cooldown = _attack_cooldown(u)
			u.run_up = 0.0
	elif _is_rooted(u):
		u.state = SimUnit.State.IDLE
		u.facing = 1 if target.pos.x >= u.pos.x else -1
	elif not _leap(u, target):
		u.state = SimUnit.State.MOVE
		_move(u, (target.pos - u.pos).normalized(), speed)


## Jumps over an enemy that stands between the unit and its target. A target too far off is not reached in one jump,
## so a deep line still stops it.
func _leap(u: SimUnit, target: SimUnit) -> bool:
	if u.leap_wait > 0.0 or not u.def.has("leap"):
		return false
	var cfg: Dictionary = u.def["leap"]
	var to_target := target.pos - u.pos
	var dir := to_target.normalized()
	var over := 0.0
	for e: SimUnit in _armies[1 - u.side]:
		if e == target or not e.is_exposed():
			continue
		var gap := e.pos - u.pos
		var along := gap.dot(dir)
		var touching := gap.length() <= e.radius + u.radius + LEAP_CONTACT
		if touching and along > 0.0 and along < to_target.length() and absf(gap.cross(dir)) < e.radius + u.radius:
			over = maxf(over, along + e.radius + u.radius)
	if over <= 0.0:
		return false
	var beside := target.radius + u.radius + 4.0
	var length := to_target.length() - beside
	# With the blocker right in front of the target, it comes down on the far side.
	if length < over:
		length = to_target.length() + beside
	length = minf(length, float(cfg["distance"]))
	if length < over:
		return false
	u.leap_wait = float(cfg["cooldown"])
	u.air_left = float(cfg["time"])
	u.air_from = u.pos
	u.air_to = _clamp_to_field(u.pos + dir * length, u.radius)
	u.state = SimUnit.State.MOVE
	return true


func _update_tower() -> void:
	if tower == null:
		return
	if tower.contest(_count_at_tower(0), _count_at_tower(1), DT):
		effects.append({"kind": "capture", "pos": tower.pos, "radius": tower.radius, "tick": tick, "side": tower.owner})
	if tower.owner == EnergyTower.NOBODY:
		return
	var state := sides[tower.owner]
	tower.energy_timer -= DT
	if tower.energy_timer > 0.0 or state.draw_pile.is_empty():
		return
	tower.energy_timer = tower.interval
	state.energy = minf(state.max_energy, state.energy + tower.amount)
	effects.append({"kind": "tower_energy", "pos": tower.pos, "radius": EnergyTower.SIZE, "tick": tick, "side": tower.owner, "amount": tower.amount})


## Units that count toward holding the tower. Decoys, eggs, toads and whoever is in the air don't.
func _count_at_tower(side: int) -> int:
	var count := 0
	for u in units:
		if u.side == side and u.is_alive() and _can_fight(u) and u.hex_left <= 0.0 and u.air_left <= 0.0 and u.pos.distance_to(tower.pos) <= tower.radius:
			count += 1
	return count


## Melee fighters go and take a tower their side doesn't hold, unless there is somebody to fight first.
## Archers, bosses and those who hunt the back row keep to their own plans.
func _wants_tower(u: SimUnit) -> bool:
	if tower == null or tower.owner == u.side or not u.def.get("temperament", "aggressive") in ["aggressive", "berserker"]:
		return false
	if _is_ranged(u) or u.def.has("boss") or u.def.get("self_destruct", false) or u.def.get("targeting", "") == "backline":
		return false
	return _nearest_enemy_to(u.pos, u.side, float(u.def["aggro"])) == null \
		and _nearest_enemy_to(tower.pos, u.side, tower.radius) == null and _taunter_near(u) == null


func _approach_tower(u: SimUnit, speed: float) -> void:
	if u.pos.distance_to(tower.pos) <= tower.radius * TOWER_STAND:
		u.state = SimUnit.State.IDLE
		return
	u.state = SimUnit.State.MOVE
	_move(u, (tower.pos - u.pos).normalized(), speed)


## Turns a step into something that stands firm (a turret or the tower) into one along its side. The unit keeps
## going around the same way, so that it also gets past a few of them in a row. What it is after never counts.
func _around_obstacles(u: SimUnit, dir: Vector2) -> Vector2:
	var walls: Array[Vector2] = []
	if tower and u.pos.distance_to(tower.pos) <= EnergyTower.SIZE + u.radius + WALL_GAP:
		walls.append((tower.pos - u.pos).normalized())
	for other in _turrets:
		if other == u or other == u.target or not other.is_alive():
			continue
		# A rider slips past enemy turrets like past any other fighter.
		if u.slips and other.side != u.side:
			continue
		if u.pos.distance_to(other.pos) <= other.radius + u.radius + WALL_GAP:
			walls.append((other.pos - u.pos).normalized())
	if not walls.any(func(wall: Vector2) -> bool: return dir.dot(wall) > 0.01):
		return dir
	if u.detour_side == 0 or tick - u.detour_tick > DETOUR_MEMORY:
		var left := _along_walls(dir, walls, -1)
		var right := _along_walls(dir, walls, 1)
		u.detour_side = -1 if dir.dot(left) > dir.dot(right) else 1
	u.detour_tick = tick
	var along := _along_walls(dir, walls, u.detour_side)
	var ahead := u.pos + along * 2.0
	if absf(along.y) > 0.3 and not is_equal_approx(_clamp_to_field(ahead, u.radius).y, ahead.y):
		u.detour_side = -u.detour_side
		along = _along_walls(dir, walls, u.detour_side)
	return along


## Turns a direction one way until it no longer leads into any of the walls.
func _along_walls(dir: Vector2, walls: Array[Vector2], side: int) -> Vector2:
	for i in walls.size() * 2:
		var blocked := false
		for wall in walls:
			if dir.dot(wall) > 0.01:
				dir = wall.rotated(side * PI * 0.5)
				blocked = true
		if not blocked:
			break
	return dir


## Heals the most injured ally in reach. With nobody to heal, it advances on the nearest enemy like an archer would,
## and stops at its own range.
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
	var foe := _nearest_enemy_to(u.pos, u.side, INF)
	if foe == null:
		_hold_front_line(u, speed)
	elif _in_range(u, foe):
		u.state = SimUnit.State.IDLE
		u.facing = 1 if foe.pos.x >= u.pos.x else -1
	else:
		u.state = SimUnit.State.MOVE
		_move(u, (foe.pos - u.pos).normalized(), speed)


## No enemies on the field: walk to just short of midfield and wait there.
func _hold_front_line(u: SimUnit, speed: float) -> void:
	var line_x := FIELD.get_center().x - _forward(u.side) * FRONT_LINE_OFFSET
	_walk_to(u, Vector2(line_x, u.pos.y), speed)


func _walk_to(u: SimUnit, spot: Vector2, speed: float) -> void:
	if u.pos.distance_to(spot) <= maxf(speed * DT, 4.0) or _is_taken(u, spot):
		u.state = SimUnit.State.IDLE
		u.facing = 1 if u.side == 0 else -1
		return
	u.state = SimUnit.State.MOVE
	_move(u, (spot - u.pos).normalized(), speed)


## Whether the unit already stands next to a turret that covers the spot it is heading for.
func _is_taken(u: SimUnit, spot: Vector2) -> bool:
	for other in _turrets:
		if other == u or not other.is_alive():
			continue
		var reach := other.radius + u.radius
		if other.pos.distance_to(spot) < reach and other.pos.distance_to(u.pos) <= reach + WALL_GAP:
			return true
	return false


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
	for e: SimUnit in _armies[1 - u.side]:
		if e.side == u.side or not (e.is_exposed() or (u.def.has("projectile") and e.is_airborne() and _in_range(u, e))):
			continue
		var dist := u.pos.distance_to(e.pos)
		if dist > aggro:
			continue
		var score := dist
		if e.air_left > 0.0:
			# Nobody can resist a shot at something that flies.
			score -= 10000000.0
		match rule:
			"weakest":
				score += e.hp * 10000.0
			"strongest":
				score -= e.hp * 10000.0
			"backline":
				score += 0.0 if _is_ranged(e) else 100000.0
			"crowd":
				score -= _crowd_around(e, float(u.def.get("splash", 50.0))) * 10000.0
		if score < best_score:
			best_score = score
			best = e
	if best or not siege.is_empty():
		return best
	return _nearest_enemy_to(u.pos, u.side, INF)


## How many of a unit's own side stand within `radius` of it.
func _crowd_around(u: SimUnit, radius: float) -> int:
	var count := 0
	for a: SimUnit in _armies[u.side]:
		if a != u and a.side == u.side and a.is_exposed() and a.pos.distance_to(u.pos) <= radius:
			count += 1
	return count


func _nearest_enemy_to(point: Vector2, side: int, radius: float) -> SimUnit:
	var best: SimUnit = null
	var best_dist := radius
	for e: SimUnit in _armies[1 - side]:
		if e.side == side or not e.is_exposed():
			continue
		var dist := point.distance_to(e.pos)
		if dist < best_dist:
			best_dist = dist
			best = e
	return best


func _taunter_near(u: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_dist := INF
	for e: SimUnit in _armies[1 - u.side]:
		if e.side == u.side or not e.is_exposed() or not e.def.has("taunt") or e.hex_left > 0.0:
			continue
		var dist := u.pos.distance_to(e.pos)
		if dist <= float(e.def["taunt"]) and dist < best_dist:
			best_dist = dist
			best = e
	return best


func _healthiest_enemy(side: int) -> SimUnit:
	var best: SimUnit = null
	for e in units:
		if e.side == side or not e.is_exposed():
			continue
		if best == null or e.hp > best.hp:
			best = e
	return best


func _most_injured_ally(u: SimUnit, radius: float) -> SimUnit:
	var best: SimUnit = null
	var best_ratio := 0.999
	for a: SimUnit in _armies[u.side]:
		if a == u or a.side != u.side or not a.is_alive():
			continue
		if u.pos.distance_to(a.pos) > radius:
			continue
		var ratio := a.hp / a.max_hp
		if ratio < best_ratio:
			best_ratio = ratio
			best = a
	return best


func _is_ranged(u: SimUnit) -> bool:
	return u.def.has("projectile") or u.def.has("heal")


func _in_faction(u: SimUnit, faction: String) -> bool:
	return u.def.get("factions", []).has(faction)


## Decoys like the Scarecrow have no attack and nothing to heal with.
func _can_fight(u: SimUnit) -> bool:
	return u.def.has("heal") or float(u.def.get("damage", 0.0)) > 0.0


## Strongest auras covering the unit: {"damage_bonus", "fearless", "haste", "twin", "reflect", "crew"}. The same kind does not stack.
## An aura with a "faction" only covers units of that faction.
func aura_at(u: SimUnit) -> Dictionary:
	var bonus := 0.0
	var fearless := false
	var haste := 0.0
	var twin := 0.0
	var reflect := 0.0
	var crew := 0
	var legs := false
	for a: SimUnit in _aura_bearers[u.side]:
		if a.side != u.side or not a.is_alive() or not a.def.has("aura") or a.hex_left > 0.0:
			continue
		var aura: Dictionary = a.def["aura"]
		if a.pos.distance_to(u.pos) > float(aura["radius"]):
			continue
		if aura.has("faction") and not _in_faction(u, aura["faction"]):
			continue
		bonus = maxf(bonus, float(aura.get("damage_bonus", 0.0)))
		fearless = fearless or bool(aura.get("fearless", false))
		haste = maxf(haste, float(aura.get("haste", 0.0)))
		twin = maxf(twin, float(aura.get("twin", 0.0)))
		crew = maxi(crew, int(aura.get("crew", 0)))
		reflect = maxf(reflect, float(aura.get("reflect", 0.0)))
		legs = legs or bool(aura.get("legs", false))
	return {"damage_bonus": bonus, "fearless": fearless, "haste": haste, "twin": twin, "reflect": reflect, "crew": crew, "legs": legs}


func _attack_cooldown(u: SimUnit) -> float:
	var base: float = u.def["attack_cooldown"]
	if u.def.get("temperament", "") == "berserker":
		return base * (0.5 + 0.5 * u.hp / u.max_hp)
	return base


func _tick_spawner(u: SimUnit, tempo: float) -> void:
	var cfg: Dictionary = u.def.get("spawner", {})
	if cfg.is_empty():
		return
	u.spawn_timer -= DT * tempo
	if u.spawn_timer > 0.0:
		return
	u.spawn_timer = float(cfg["interval"])
	var extra := int(sides[u.side].relic("extra_summons"))
	var room := int(cfg["max"]) + int(aura_at(u)["crew"]) + extra - _count_summons(u, cfg["unit"])
	for i in mini(1 + extra, room):
		_pending_spawns.append({
			"id": cfg["unit"],
			"side": u.side,
			"pos": u.pos + Vector2(_forward(u.side) * (u.radius + 14.0), i * SUMMON_RING),
			"owner": u.uid,
		})


## Every few seconds, scares nearby enemies or shields nearby allies. Fear goes off on time even with nobody near;
## the others wait until they would do something.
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
			if e.def.get("temperament", "") == "turret" or e.def.has("boss") or aura_at(e)["fearless"]:
				continue
			e.fear_left = float(cfg["fear"])
		_add_effect("fear", u.pos, radius)
		reached = true
	if cfg.has("shield") and alive_count(1 - u.side) > 0:
		var amount := float(cfg["shield"])
		for a in units:
			if a.side == u.side and a.is_alive() and a.shield < amount and a.pos.distance_to(u.pos) <= radius:
				a.shield = amount
				reached = true
		if reached:
			_add_effect("shield", u.pos, radius)
	if cfg.has("hex"):
		var victim := _priciest(1 - u.side, u.pos, radius)
		if victim:
			victim.hex_left = float(cfg["hex"])
			victim.target = null
			victim.breath_windup = 0.0
			_add_effect("hex", victim.pos, victim.radius)
			reached = true
	if cfg.has("devour"):
		var meal := _nearest_of(u, cfg["devour"], radius)
		if meal:
			_die(meal)
			_grow(u, cfg)
			reached = true
	if cfg.has("sacrifice"):
		var state := sides[u.side]
		var victim := _least_ally(u, radius)
		# With the whole deck played there is nothing left to pay for.
		if victim and not state.draw_pile.is_empty():
			_die(victim)
			state.energy = minf(state.max_energy, state.energy + float(cfg["sacrifice"]))
			effects.append({"kind": "energy", "pos": u.pos, "radius": u.radius, "tick": tick, "amount": int(cfg["sacrifice"])})
			reached = true
	if cfg.has("drum") and alive_count(1 - u.side) > 0:
		for a in units:
			if a.side == u.side and a.is_alive():
				a.bless += float(cfg["drum"])
				_add_effect("rally", a.pos, a.radius)
		reached = true
	if cfg.has("mirror") and _count_mirrored(u) < int(cfg["max"]):
		var original := _priciest(1 - u.side, u.pos, radius)
		if original:
			var gap := u.radius + original.radius + 8.0
			_pending_spawns.append({
				"id": original.def_id, "side": u.side, "owner": u.uid, "mirror_hp": cfg["mirror"],
				"pos": u.pos + Vector2(_forward(u.side) * gap, (original.pos - u.pos).normalized().y * 30.0),
			})
			_add_effect("mirror", original.pos, original.radius)
			reached = true
	if reached:
		u.pulse_timer = float(cfg["interval"])


## The most expensive card a side has on the field near a point, for hexes and mirrors. Summoned units and toads don't count.
func _priciest(side: int, point: Vector2, radius: float) -> SimUnit:
	var best: SimUnit = null
	for e in units:
		if e.side != side or not e.is_exposed() or e.owner_uid != 0 or e.hex_left > 0.0 or e.def.has("boss"):
			continue
		if e.pos.distance_to(point) > radius:
			continue
		var gain := float(e.def.get("cost", 0)) - (float(best.def.get("cost", 0)) if best else -1.0)
		if gain > 0.0 or (gain == 0.0 and e.hp > best.hp):
			best = e
	return best


## The closest ally of one kind within a radius, or null.
func _nearest_of(u: SimUnit, id: String, radius: float) -> SimUnit:
	var best: SimUnit = null
	var best_dist := radius
	for a in units:
		if a.side == u.side and a != u and a.def_id == id and a.is_alive() and a.air_left <= 0.0 and a.pos.distance_to(u.pos) <= best_dist:
			best_dist = a.pos.distance_to(u.pos)
			best = a
	return best


## The cheapest ally nearby that costs 2 or less, summoned ones first, and the most hurt of those.
func _least_ally(u: SimUnit, radius: float) -> SimUnit:
	var best: SimUnit = null
	var best_score := INF
	for a in units:
		var cost := float(a.def.get("cost", 0))
		if a == u or a.side != u.side or not a.is_alive() or a.fake or a.air_left > 0.0 or cost > 2.0 or a.pos.distance_to(u.pos) > radius:
			continue
		var score := cost * 10000.0 + a.hp
		if score < best_score:
			best_score = score
			best = a
	return best


func _count_mirrored(owner: SimUnit) -> int:
	var count := 0
	for u in units:
		if u.owner_uid == owner.uid and u.mirrored and u.is_alive():
			count += 1
	return count


## A toad wanders in small circles until the hex wears off.
func _hop_about(u: SimUnit, pace: float) -> void:
	u.hex_left -= DT
	u.state = SimUnit.State.MOVE
	if not _is_rooted(u):
		_move(u, Vector2.from_angle(u.hex_left * 2.5 + u.uid), TOAD_SPEED * pace)


## Eggs and bone piles turn into another unit if they are left alone for long enough.
func _tick_hatch(u: SimUnit) -> bool:
	if u.hatch_left <= 0.0:
		return false
	u.hatch_left -= DT
	if u.hatch_left > 0.0:
		return false
	u.state = SimUnit.State.DEAD
	u.death_tick = tick
	u.target = null
	_pending_spawns.append({"id": u.def["hatch"]["unit"], "side": u.side, "pos": u.pos, "owner": u.uid})
	return true


## Every few seconds the unit stops, draws breath toward the biggest crowd in reach and burns everyone in a cone.
## Returns true while it is busy with that.
func _think_breath(u: SimUnit) -> bool:
	var cfg: Dictionary = u.def["breath"]
	var reach := float(cfg["range"])
	if u.breath_windup > 0.0:
		u.state = SimUnit.State.IDLE
		u.breath_windup -= DT
		if u.breath_windup <= 0.0:
			_breathe(u, cfg)
		return true
	u.breath_timer -= DT
	if u.breath_timer > 0.0:
		return false
	var best: SimUnit = null
	var best_crowd := -1
	for e in units:
		if e.side == u.side or not e.is_exposed() or e.pos.distance_to(u.pos) > reach * 0.8:
			continue
		var crowd := _crowd_around(e, 70.0)
		if crowd > best_crowd:
			best_crowd = crowd
			best = e
	if best == null:
		return false
	u.breath_timer = float(cfg["interval"])
	u.breath_windup = float(cfg["windup"])
	u.breath_dir = (best.pos - u.pos).normalized()
	u.facing = 1 if u.breath_dir.x >= 0.0 else -1
	u.target = null
	return true


func _breathe(u: SimUnit, cfg: Dictionary) -> void:
	u.attack_count += 1
	var half := deg_to_rad(float(cfg["angle"])) * 0.5
	effects.append({"kind": "breath", "pos": u.pos, "radius": float(cfg["range"]), "tick": tick, "dir": u.breath_dir, "angle": half})
	for e in units:
		if e.side == u.side or not e.is_exposed():
			continue
		var offset := e.pos - u.pos
		if offset.length() - e.radius <= float(cfg["range"]) and absf(u.breath_dir.angle_to(offset)) <= half:
			_damage(e, float(cfg["damage"]) * u.power * (1.0 + u.bless), u.def_id)
			UnitStates.ignite(self, e, u.def_id, u.side)
	for share: float in [0.35, 0.8]:
		UnitStates.light_tar(self, u.pos + u.breath_dir * float(cfg["range"]) * share, 20.0, u.def_id, u.side)


## Begins the unit's next phase once its HP has fallen far enough.
func _begin_phase(u: SimUnit, cfg: Dictionary) -> void:
	u.phase += 1
	effects.append({"kind": "shout", "pos": u.pos, "radius": u.radius, "tick": tick, "text": cfg.get("shout", "")})
	if cfg.has("summon"):
		_summon(u, cfg["summon"])
	if cfg.has("ward"):
		u.warded = true
		u.warded_at = tick
		_add_effect("ward", u.pos, u.radius)
		for spot in _ward_spots(u, int(cfg["ward"]["count"])):
			_pending_spawns.append({"id": cfg["ward"]["unit"], "side": u.side, "pos": spot, "owner": u.uid})
	if cfg.has("fly"):
		u.air_left = float(cfg["fly"]["time"])
		u.air_from = u.pos
		u.air_to = _landing_spot(u)
		u.breath_windup = 0.0
		u.poisons.clear()
		u.target = null
		u.state = SimUnit.State.MOVE


## Top and bottom of the field level with the unit, then behind it.
func _ward_spots(u: SimUnit, count: int) -> Array[Vector2]:
	var x := clampf(u.pos.x, FIELD.position.x + 160.0, FIELD.end.x - 160.0)
	var back: float = FIELD.end.x - WARD_EDGE if u.side == 1 else FIELD.position.x + WARD_EDGE
	var spots: Array[Vector2] = [
		Vector2(x, FIELD.position.y + WARD_EDGE),
		Vector2(x, FIELD.end.y - WARD_EDGE),
		Vector2(back, FIELD.get_center().y),
	]
	return spots.slice(0, count)


func _ward_unit(u: SimUnit) -> String:
	for cfg: Dictionary in u.def.get("phases", []):
		if cfg.has("ward"):
			return cfg["ward"]["unit"]
	return ""


## On top of the enemy farthest from the unit, or straight across the field when there is nobody.
func _landing_spot(u: SimUnit) -> Vector2:
	var best := Vector2(FIELD.get_center().x + _forward(u.side) * 300.0, FIELD.get_center().y)
	var best_dist := 0.0
	for e in units:
		if e.side == u.side or not e.is_exposed():
			continue
		var dist := e.pos.distance_to(u.pos)
		if dist > best_dist:
			best_dist = dist
			best = e.pos
	return _clamp_to_field(best, u.radius)


func _fly(u: SimUnit) -> void:
	if not u.air_kind.is_empty():
		_be_carried(u)
		return
	if u.def.has("leap"):
		u.air_left = maxf(0.0, u.air_left - DT)
		u.pos = u.air_from.lerp(u.air_to, 1.0 - u.air_left / float(u.def["leap"]["time"]))
		u.facing = 1 if u.air_to.x >= u.air_from.x else -1
		if u.air_left <= 0.0:
			u.cooldown = 0.0
			for e: SimUnit in _armies[1 - u.side].duplicate():
				if e.is_exposed() and e.pos.distance_to(u.pos) <= e.radius + u.radius + 6.0:
					_damage(e, attack_damage(u) * 0.5, u.def_id)
		return
	var cfg: Dictionary = u.def["phases"][u.phase - 1]["fly"]
	u.air_left = maxf(0.0, u.air_left - DT)
	u.pos = u.air_from.lerp(u.air_to, smoothstep(0.0, 1.0, 1.0 - u.air_left / float(cfg["time"])))
	u.facing = 1 if u.air_to.x >= u.air_from.x else -1
	if u.air_left > 0.0:
		return
	var radius := float(cfg["radius"])
	_add_effect("slam", u.pos, radius)
	for e in units:
		if e.side == u.side or not e.is_exposed() or e.pos.distance_to(u.pos) > radius:
			continue
		var away := (e.pos - u.pos).normalized()
		_damage(e, float(cfg["damage"]) * u.power, u.def_id)
		UnitStates.push(self, e, away * float(cfg["knockback"]), {"source": u.def_id, "side": u.side})


func _tick_energy(u: SimUnit) -> void:
	var cfg: Dictionary = u.def.get("energy", {})
	if cfg.is_empty():
		return
	u.energy_timer -= DT
	var state := sides[u.side]
	if u.energy_timer > 0.0 or u.fake or state.draw_pile.is_empty():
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
		_damage(u, float(dose["dps"]) * POISON_TICK, dose["source"], true, dose.get("own", false))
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
	u.radius = minf(base * GROW_SIZE_MAX * u.swell, u.radius * pow(GROW_SIZE_STEP, times))
	_add_effect("grow", u.pos, u.radius)


func _count_summons(owner: SimUnit, id: String) -> int:
	var count := 0
	for u in units:
		if u.owner_uid == owner.uid and u.def_id == id and not u.mirrored and u.is_alive():
			count += 1
	return count


func _attack(u: SimUnit, target: SimUnit) -> void:
	u.attack_count += 1
	if u.def.get("self_destruct", false):
		_die(u)
		return
	var damage := attack_damage(u)
	if _is_ranged(target):
		damage *= float(u.def.get("flanker", 1.0))
	var charge := UnitStates.spend_charge(u)
	if not charge.is_empty():
		damage *= float(charge["multiplier"])
		_add_effect("charge", target.pos, 30.0)
	if u.def.has("projectile"):
		_shoot(u, target, damage)
		var double_shot := float(aura_at(u)["twin"])
		if double_shot > 0.0:
			var second := _second_target(u, target)
			_shoot(u, second if second else target, damage * double_shot)
		var twin := sides[u.side].relic("twin_shot")
		if twin > 0.0:
			var other := _second_target(u, target)
			if other:
				_shoot(u, other, damage * twin)
	elif u.states.has("giant"):
		_sweep(u, target, damage, UnitStates.GIANT_SWEEP)
	elif u.def.has("sweep"):
		_sweep(u, target, damage, u.def["sweep"])
	else:
		_hit(u, target, damage)
	if not charge.is_empty() and target.is_alive():
		UnitStates.push(self, target, (target.pos - u.pos).normalized() * float(charge["knockback"]), {"source": u.def_id, "side": u.side})


## A blow that hits everyone in an arc toward the target, each for full damage.
## With "launch" it sends small ones flying that far.
func _sweep(u: SimUnit, target: SimUnit, damage: float, cfg: Dictionary) -> void:
	var dir := (target.pos - u.pos).normalized()
	var half := deg_to_rad(float(cfg["angle"])) * 0.5
	var reach := u.radius + float(u.def["range"])
	effects.append({"kind": "sweep", "pos": u.pos, "radius": reach, "tick": tick, "dir": dir, "angle": half})
	for e in units:
		if e.side == u.side or not e.is_exposed() or not u.is_alive():
			continue
		var offset := e.pos - u.pos
		if e != target and (offset.length() - e.radius > reach or absf(dir.angle_to(offset)) > half):
			continue
		_hit(u, e, damage)
		if cfg.has("knockback") and e.is_alive():
			UnitStates.push(self, e, offset.normalized() * float(cfg["knockback"]), {"source": u.def_id, "side": u.side})
		elif cfg.has("launch") and e.is_alive() and e.radius <= UnitStates.SMALL:
			UnitStates.push(self, e, offset.normalized() * float(cfg["launch"]), {"source": u.def_id, "side": u.side, "high": true})


## Lightning that jumps from the target to whoever stands closest to it, a little weaker every time.
func _chain(u: SimUnit, target: SimUnit, damage: float) -> void:
	var cfg: Dictionary = u.def["chain"]
	var points: Array[Vector2] = [u.pos + Vector2(u.facing * 8.0, -10.0)]
	var struck: Array[SimUnit] = []
	var next := target
	while next and struck.size() <= int(cfg["jumps"]):
		struck.append(next)
		points.append(next.pos)
		var from := next.pos
		next = null
		var best_dist := float(cfg["radius"])
		for e: SimUnit in _armies[1 - u.side]:
			if e.is_exposed() and not struck.has(e) and e.pos.distance_to(from) <= best_dist:
				best_dist = e.pos.distance_to(from)
				next = e
	_add_bolt(points)
	for e in struck:
		_hit(u, e, damage)
		damage *= float(cfg["falloff"])


func _add_bolt(points: Array[Vector2]) -> void:
	effects.append({"kind": "chain", "pos": points[-1], "radius": 12.0, "tick": tick, "points": points})


func _shoot(u: SimUnit, target: SimUnit, damage: float) -> void:
	if u.def.has("chain"):
		_chain(u, target, damage)
		return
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
	for e: SimUnit in _armies[1 - u.side]:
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
	var aloft := target.is_airborne()
	var dealt := _strike(source, target, amount)
	var splash := float(source.def.get("splash", 0.0))
	if splash > 0.0:
		_add_effect("splash", target_pos, splash)
		effects[-1]["look"] = source.def.get("projectile", "")
		for e in units:
			if e == target or e.side != target_side or not e.is_alive() or e.is_airborne() != aloft:
				continue
			if e.pos.distance_to(target_pos) <= splash:
				dealt += _strike(source, e, amount * SPLASH_FACTOR)
	var lifesteal := float(source.def.get("lifesteal", 0.0))
	if sides[source.side].relic_covers("fang_faction", source.def):
		lifesteal += sides[source.side].relic("fang_lifesteal")
	if lifesteal > 0.0 and source.is_alive():
		source.hp = minf(source.max_hp, source.hp + dealt * lifesteal)
	var thorns := sides[target_side].relic("thorns")
	if thorns > 0.0 and not source.def.has("projectile"):
		_damage(source, thorns, target.def_id)


func _strike(source: SimUnit, target: SimUnit, amount: float) -> float:
	var aloft := target.is_airborne() and source.def.has("projectile")
	if not target.is_exposed() and not aloft:
		return 0.0
	if aloft:
		amount *= UnitStates.AIR_BONUS
	for id: String in source.def.get("versus", {}):
		if target.has_state(id):
			amount *= float(source.def["versus"][id])
			_add_effect("charge", target.pos, 24.0)
	if target.states.has("frozen") and source.def.has("shatter"):
		var broken := UnitStates.smash(self, source, target)
		if not target.is_alive():
			_on_kill(source, target)
		return broken
	if target.slow_left > 0.0 and source.def.has("shatter"):
		amount *= float(source.def["shatter"])
		_add_effect("charge", target.pos, 30.0)
	var dealt := _damage(target, amount, source.def_id, false, source.side == target.side, aloft)
	if _last_blocked > 0.0 and source.is_alive():
		var returned := _last_blocked * float(aura_at(target)["reflect"])
		if returned > 0.0:
			_damage(source, returned, target.def_id)
	if target.is_alive():
		_apply_on_hit(source, target)
	else:
		_on_kill(source, target)
	return dealt


func _apply_on_hit(source: SimUnit, target: SimUnit) -> void:
	var cfg: Dictionary = source.def.get("on_hit", {})
	if cfg.has("slow"):
		UnitStates.chill(self, target, cfg["slow"], source.def_id, source.side)
	if cfg.has("states"):
		UnitStates.give_all(self, target, cfg["states"], source.def_id, source.side)
	if cfg.has("poison"):
		_poison(source, target, cfg["poison"])
	if cfg.has("steal") and not source.has_stolen and not source.fake:
		source.has_stolen = true
		var victim := sides[target.side]
		var thief := sides[source.side]
		var loot := minf(victim.energy, float(cfg["steal"]))
		if loot > 0.0 and not victim.draw_pile.is_empty():
			victim.energy -= loot
			thief.energy = minf(thief.max_energy, thief.energy + loot)
			_add_effect("steal", source.pos, source.radius)


func _on_kill(source: SimUnit, victim: SimUnit) -> void:
	if victim.fake or victim.side == source.side:
		return
	var cfg: Dictionary = source.def.get("on_kill", {})
	if cfg.has("grow") and source.is_alive():
		_grow(source, cfg["grow"])
	if cfg.has("raise"):
		_summon(source, cfg["raise"], victim.pos)
	if defs[source.def_id].has("snatch") and source.is_alive() and _is_body(victim):
		# With several kills at once it takes the most expensive one.
		if source.next_body.is_empty() or float(victim.def.get("cost", 0)) > float(source.next_body.get("cost", 0)):
			source.next_body = victim.def
			source.body_from = victim.pos


## Share of incoming damage blocked by standing beside allies.
func _block_of(u: SimUnit) -> float:
	var cfg: Dictionary = u.def.get("shield_wall", {})
	if cfg.is_empty():
		return 0.0
	var neighbors := 0
	for a: SimUnit in _armies[u.side]:
		if a != u and a.side == u.side and a.is_alive() and a.pos.distance_to(u.pos) <= float(cfg["radius"]):
			neighbors += 1
	return minf(float(cfg["max"]), neighbors * float(cfg["per_ally"]))


## `piercing` damage ignores armor. `own` is damage from its own side, which nobody gets credit for.
## Only what goes off `aloft` reaches someone in the air.
func _damage(target: SimUnit, amount: float, source_id: String, piercing := false, own := false, aloft := false) -> float:
	_last_blocked = 0.0
	if not target.is_exposed() and not (aloft and target.is_airborne()):
		return 0.0
	var blocked := amount * _block_of(target)
	amount -= blocked
	var armor := float(target.def.get("armor", 0.0))
	if armor > 0.0 and not piercing:
		amount = maxf(minf(amount, ARMOR_MIN_DAMAGE), amount - armor)
	var absorbed := minf(target.shield, amount)
	target.shield -= absorbed
	blocked += absorbed
	amount -= absorbed
	if target.fake and amount > 0.0:
		amount = target.hp
	var next := _next_phase(target)
	if not next.is_empty():
		# One huge hit can't skip a phase.
		amount = minf(amount, target.hp - float(next["below"]) * target.max_hp)
	var dealt := minf(amount, target.hp)
	if not own:
		_stat(source_id, "damage", dealt)
		var tally := damage_by[1 - target.side]
		tally[source_id] = float(tally.get(source_id, 0.0)) + dealt
	target.hp -= amount
	target.hurt_count += 1
	if not next.is_empty() and target.hp <= float(next["below"]) * target.max_hp + 0.001:
		_begin_phase(target, next)
	elif target.hp <= 0.0 and not _try_rescue(target) and not _try_revive(target):
		_die(target)
	# Set last, because a death can set off explosions that land here too.
	_last_blocked = blocked
	return dealt


## The phase a unit has yet to reach, or empty.
func _next_phase(u: SimUnit) -> Dictionary:
	var phases: Array = u.def.get("phases", [])
	return phases[u.phase] if u.phase < phases.size() else {}


func _die(u: SimUnit) -> void:
	u.hp = 0.0
	u.state = SimUnit.State.DEAD
	u.death_tick = tick
	u.target = null
	_let_go(u)
	if u.air_left > 0.0:
		_fall_dead(u)
	if u.fake:
		# Only glass: nobody counts it among the fallen.
		_add_effect("shatter", u.pos, u.radius)
	else:
		_stat(u.def_id, "deaths", 1.0)
		sides[u.home_side].fallen += 1
		_add_frenzy(1 - u.side)
		remains.append({"pos": u.pos, "tick": tick, "side": u.home_side})
	if u.def.has("rampage") and _chief_of(u.side) == null:
		sides[u.side].frenzy_bonus = 0.0
	_on_death(u)


## Shot out of the sky. A rocket goes off right there.
func _fall_dead(u: SimUnit) -> void:
	var blast := u.landing if u.air_kind == "rocket" else {}
	_come_down(u)
	if blast.is_empty():
		return
	_add_effect("explosion", u.pos, float(blast["radius"]))
	for e: SimUnit in _armies[1 - u.side].duplicate():
		if e.is_exposed() and e.pos.distance_to(u.pos) <= float(blast["radius"]):
			_damage(e, float(blast["damage"]), blast["source"])
	UnitStates.blast(self, u.pos, float(blast["radius"]), blast["source"], u.side)


## An army with a "rampage" unit attacks faster with every enemy that dies, until that unit falls.
func _add_frenzy(side: int) -> void:
	var chief := _chief_of(side)
	if chief:
		var cfg: Dictionary = chief.def["rampage"]
		sides[side].frenzy_bonus = minf(float(cfg["max"]), sides[side].frenzy_bonus + float(cfg["per_kill"]))
		_add_effect("rally", chief.pos, chief.radius)


func _chief_of(side: int) -> SimUnit:
	for a in units:
		if a.side == side and a.is_alive() and a.hex_left <= 0.0 and a.def.has("rampage"):
			return a
	return null


## The Phoenix Feather saves the side's first dying card unit. Summons don't count.
func _try_revive(u: SimUnit) -> bool:
	var state := sides[u.side]
	if state.revived >= int(state.relic("revives")) or u.owner_uid != 0:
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
	var strength := FAKE_POWER if u.fake else 1.0
	if cfg.has("explode"):
		var boom: Dictionary = cfg["explode"]
		var radius := float(boom["radius"])
		_add_effect("explosion", u.pos, radius)
		for e in units:
			if e.side != u.side and e.is_alive() and e.pos.distance_to(u.pos) <= radius:
				_damage(e, float(boom["damage"]) * strength, u.def_id)
		UnitStates.blast(self, u.pos, radius, u.def_id, u.side)
	if cfg.has("puddle") and not u.fake:
		UnitStates.add_puddle(self, cfg["puddle"]["kind"], u.pos, float(cfg["puddle"]["radius"]), float(cfg["puddle"]["time"]), u.def_id, u.side)
	if cfg.has("summon") and not u.fake:
		_summon(u, cfg["summon"])
	if cfg.has("bless"):
		_bless_around(u, cfg["bless"], strength)
	_blow_up_with_demolitionist(u)
	_relics_on_death(u)
	for e in units:
		if not u.fake and e.side != u.side and e.is_alive() and e.def.has("raise_foes"):
			var raise: Dictionary = e.def["raise_foes"]
			if _count_summons(e, raise["unit"]) < int(raise["max"]):
				_summon(e, raise, u.pos)
	if u.owner_uid == 0:
		for a in units:
			if a.side == u.side and a.is_alive() and a.def.has("raise_fallen"):
				_summon(a, a.def["raise_fallen"], u.pos)


## A unit with "volatile" makes its whole army explode on death, though not itself.
func _blow_up_with_demolitionist(u: SimUnit) -> void:
	for a in units:
		if a == u or a.side != u.side or not a.is_alive() or a.hex_left > 0.0 or not a.def.has("volatile"):
			continue
		var cfg: Dictionary = a.def["volatile"]
		var blast := float(cfg["blast"])
		_add_effect("explosion", u.pos, blast)
		for e in units:
			if e.side != u.side and e.is_alive() and e.pos.distance_to(u.pos) <= blast:
				_damage(e, float(cfg["damage"]) * a.power, a.def_id)
		UnitStates.blast(self, u.pos, blast, a.def_id, u.side)
		return


## A poisoned hit. While the shooter's side has a unit with "contagion", its poison is stronger and
## also gets on everyone near the target.
func _poison(source: SimUnit, target: SimUnit, cfg: Dictionary) -> void:
	var reach := 0.0
	var power := 1.0
	for a in units:
		if a.side == source.side and a.is_alive() and a.hex_left <= 0.0:
			var cfg_of: Dictionary = a.def.get("contagion", {})
			reach = maxf(reach, float(cfg_of.get("radius", 0.0)))
			power = maxf(power, float(cfg_of.get("power", 1.0)))
	if reach > 0.0:
		_add_effect("plague", target.pos, reach)
	for e in units:
		if e == target or (e.side == target.side and e.is_exposed() and e.pos.distance_to(target.pos) <= reach):
			e.poisons.append({"dps": float(cfg["dps"]) * power, "left": float(cfg["duration"]), "source": source.def_id})


## Heals nearby allies and raises their damage for the rest of the battle.
func _bless_around(u: SimUnit, cfg: Dictionary, strength := 1.0) -> void:
	var radius := float(cfg["radius"])
	_add_effect("bless", u.pos, radius)
	for a in units:
		if a.side == u.side and a.is_alive() and a.pos.distance_to(u.pos) <= radius:
			_heal(u, a, float(cfg["heal"]) * strength)
			a.bless += float(cfg["damage_bonus"]) * strength


## Where a unit ends up when pushed. Turrets are bolted down and bosses stand firm.
func _shove(u: SimUnit, push: Vector2) -> Vector2:
	if not _can_be_moved(u):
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
		UnitStates.blast(self, u.pos, radius, "powder_keg", u.side)
	if u.owner_uid == 0 and state.risen < int(state.relic("risen_dead")):
		state.risen += 1
		state.note_relic("risen_dead")
		_pending_spawns.append({"id": "skeleton", "side": u.side, "pos": u.pos, "owner": u.uid})


func _add_effect(kind: String, pos: Vector2, radius: float) -> void:
	effects.append({"kind": kind, "pos": pos, "radius": radius, "tick": tick})


func _move(u: SimUnit, dir: Vector2, speed: float) -> void:
	if u.states.has("drunk"):
		dir = dir.rotated(sin(tick * 0.17 + u.uid) * 1.1)
	dir = _around_obstacles(u, dir)
	u.heading = dir
	u.run_up += speed * DT
	UnitStates.run_up(self, u)
	u.pos = _clamp_to_field(u.pos + dir * speed * DT, u.radius)
	if absf(dir.x) > 0.05:
		u.facing = 1 if dir.x > 0.0 else -1


func _separate() -> void:
	var count := units.size()
	for i in count:
		var a := units[i]
		if not a.is_alive() or a.air_left > 0.0:
			continue
		for j in range(i + 1, count):
			var b := units[j]
			if not b.is_alive() or b.air_left > 0.0:
				continue
			var delta := b.pos - a.pos
			var min_dist := a.radius + b.radius
			if absf(delta.x) >= min_dist:
				continue
			var dist_sq := delta.length_squared()
			if dist_sq >= min_dist * min_dist:
				continue
			if _rolls_over(a, b) or _rolls_over(b, a):
				continue
			if a.side != b.side and ((a.slips and a.target != b) or (b.slips and b.target != a)):
				continue
			var dist := sqrt(dist_sq)
			var push := Vector2(0.0, min_dist * 0.5)
			if dist > 0.001:
				push = delta / dist * (min_dist - dist) * 0.5
			var a_fixed := _is_rooted(a)
			var b_fixed := _is_rooted(b)
			if a_fixed and b_fixed:
				continue
			if a_fixed:
				b.pos = _clamp_to_field(b.pos + push * 2.0, b.radius)
			elif b_fixed:
				a.pos = _clamp_to_field(a.pos - push * 2.0, a.radius)
			else:
				a.pos = _clamp_to_field(a.pos - push, a.radius)
				b.pos = _clamp_to_field(b.pos + push, b.radius)


## The tower stands firm, so units give way to it.
func _keep_off_tower() -> void:
	if tower == null:
		return
	for u in units:
		if not u.is_alive() or u.air_left > 0.0 or _is_rooted(u):
			continue
		var offset := u.pos - tower.pos
		var reach := EnergyTower.SIZE + u.radius
		if offset.length() < reach:
			var out := offset.normalized() if offset.length() > 0.001 else Vector2(-_forward(u.side), 0.0)
			u.pos = tower.pos + out * reach


func _update_projectiles() -> void:
	var step_len := PROJECTILE_SPEED * DT
	for p in projectiles:
		p.prev_pos = p.pos
		if not p.target.is_alive():
			p.done = true
			continue
		# Someone on strings changed sides while this was in the air.
		if p.source.side == p.target.side and not p.wild:
			p.done = true
			continue
		var to_target := p.goal() - p.pos
		var shield := null if p.wild else _shield_between(p.pos, p.pos + to_target.limit_length(step_len), p.source.side)
		if shield:
			_add_effect("block", Vector2(shield.pos.x + _forward(shield.side) * (shield.radius + 6.0), p.pos.y), 8.0)
			_damage(shield, p.damage * float(shield.def["bulwark"]["share"]), p.source.def_id)
			p.pos += to_target.limit_length(step_len)
			p.done = true
			continue
		if to_target.length() <= step_len:
			if p.spot == Vector2.INF:
				_hit(p.source, p.target, p.damage)
			else:
				_hurt_camp(p.target, p.damage, p.source.def_id)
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
		if u.quarry and not u.quarry.is_alive():
			u.quarry = null
	while not remains.is_empty() and tick - int(remains[0]["tick"]) > REMAINS_TIME * TICK_RATE:
		remains.pop_front()
	for i in range(effects.size() - 1, -1, -1):
		if tick - int(effects[i]["tick"]) > EFFECT_TICKS:
			effects.remove_at(i)


func _check_end() -> void:
	if not siege.is_empty():
		var fallen := camps.any(func(camp: SimUnit) -> bool: return camp.hp <= 0.0)
		if fallen or elapsed() >= time_limit():
			# An exact tie goes to the enemy.
			winner = Result.PLAYER if camp_share(0) > camp_share(1) else Result.ENEMY
		return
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
