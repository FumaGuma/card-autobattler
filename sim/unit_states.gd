extends RefCounted
## What a unit can be in for a while: charging, burning, drunk and so on. Any card can cause, use or counter any of them.
## `give()` puts a unit into a state and `tick()` runs all of a unit's states. Also what lies on the ground (puddles)
## and what is thrown there (lobs), since most of it is about states. Everything here works on a BattleSim.
## To add a state: a line in ALL, who can't have it in `can_have()`, and what it does. "airborne" and "chilled" are
## read from the flight and the chill of a unit, and have no entry in `SimUnit.states`.

## `text` explains the keyword. `rest` is how many seconds a unit is safe from a state after it ends, so nobody is
## kept in one forever.
const ALL := {
	"charging": {"name": "Charging", "text": "runs faster, and its next hit is stronger and throws the target back", "rest": 0.0},
	"airborne": {"name": "Airborne", "text": "melee can't touch it, shots deal 50% more damage to it, and it hurts whoever it lands on", "rest": 0.0},
	"down": {"name": "Knocked down", "text": "lies on the ground for a moment and can't do anything", "rest": 2.5},
	"burning": {"name": "Burning", "text": "takes 27 damage over 3s, runs around in panic and sets neighbors alight. Whoever explodes on death does so early", "rest": 6.0},
	"tarred": {"name": "Tarred", "text": "slowed to a crawl, can't charge, and burns longer and hotter", "rest": 0.0},
	"drunk": {"name": "Drunk", "text": "deals 40% more damage, but staggers, and every third blow lands on a friend", "rest": 2.0},
	"giant": {"name": "Giant", "text": "+220 HP, hits everyone around it and sends small ones flying. Too heavy to throw, hook or push", "rest": 3.0},
	"chilled": {"name": "Chilled", "text": "moves and attacks slower with every hit. The fourth freezes it", "rest": 0.0},
	"frozen": {"name": "Frozen", "text": "stuck in a block of ice for 3s. It slides far when pushed, and fire thaws it", "rest": 6.0},
}
## These don't get longer when a unit gets them again.
const HELPLESS := ["down", "burning", "frozen"]

const CHARGE_GRACE := 0.5
const CHARGE_SPEED := 1.25
const CHARGE_DEFAULT := {"multiplier": 2.0, "knockback": 40.0}
const PIKE_REACH := 6.0
const PIKE_DOWN := 1.1
const AIR_BONUS := 1.5
const DOWN_TIME := 0.8
const BURN_TIME := 3.0
const BURN_DPS := 9.0
const BURN_TICK := 0.5
const BURN_SPEED := 1.35
const TAR_FUEL := 1.6
## Whoever explodes on death does so after burning this long.
const FUSE := 1.0
## A fire is passed on this many times in a row, by each unit to at most SPREAD_MAX others.
const SPARKS := 2
const SPREAD_MAX := 2
const SPREAD_GAP := 7.0
const TAR_SPEED := 26.0
const DRUNK_DAMAGE := 1.4
const DRUNK_SPEED := 0.85
const GIANT_HP := 220.0
const GIANT_RADIUS := 31.0
const GIANT_DAMAGE := 12.0
const GIANT_SWEEP := {"angle": 360.0, "launch": 150.0}
## Whoever is no bigger than this flies when a giant hits it.
const SMALL := 14.5
const FREEZE_HITS := 4
const FREEZE_TIME := 3.0
const SHARD_REACH := 75.0
const SHARD_DAMAGE := 12.0
## Pushed units tumble over the ground at this speed and knock over whoever they hit. Shorter pushes only shove.
const TUMBLE_SPEED := 420.0
const TUMBLE_MIN := 14.0
const TUMBLE_FACTOR := 1.6
const ICE_SLIDE := 2.6
const BOWL_DAMAGE := 6.0
const STRIKE := 3
const PUDDLES_MAX := 14
const FIRE_TIME := 3.5


static func can_have(sim: BattleSim, u: SimUnit, id: String) -> bool:
	if not u.is_exposed() or u.def.get("immune", []).has(id):
		return false
	var still := sim._is_rooted(u)
	match id:
		"charging":
			return not still and not u.states.has("tarred") and not u.is_floored()
		"down":
			# Rams and elephants are too heavy to fall over.
			return sim._can_be_moved(u) and not u.states.has("frozen") and not u.def.has("ram") and not u.def.has("stampede")
		"tarred":
			return not still
		"drunk":
			return sim._can_fight(u) and not u.def.get("self_destruct", false)
		"giant":
			return not still and not u.def.has("boss") and sim._can_fight(u)
		"frozen":
			return not u.def.has("boss")
	return true


## Returns whether the unit is newly in the state. `source_id` and `side` say whose doing it is.
static func give(sim: BattleSim, u: SimUnit, id: String, time: float, source_id := "", side := -1) -> bool:
	if id == "burning":
		return ignite(sim, u, source_id, side)
	return _enter(sim, u, id, time, source_id, side)


static func _enter(sim: BattleSim, u: SimUnit, id: String, time: float, source_id: String, side: int) -> bool:
	if not can_have(sim, u, id):
		return false
	if u.states.has(id):
		if id not in HELPLESS:
			u.states[id]["left"] = maxf(u.states[id]["left"], time)
		return false
	if sim.tick < int(u.rests.get(id, 0)):
		return false
	u.states[id] = {"left": time, "time": time, "source": source_id, "side": side}
	match id:
		"down", "frozen":
			_halt(sim, u)
		"tarred":
			_stop_charge(u)
		"giant":
			u.swell = clampf(GIANT_RADIUS / u.radius, 1.5, 3.4)
			u.radius *= u.swell
			u.max_hp += GIANT_HP
			u.hp += GIANT_HP
			u.pos = sim._clamp_to_field(u.pos, u.radius)
	sim.effects.append({"kind": "state", "id": id, "pos": u.pos, "radius": u.radius, "tick": sim.tick})
	return true


## Every state in a dictionary like {"down": 0.8}, as cards have them.
static func give_all(sim: BattleSim, u: SimUnit, states: Dictionary, source_id: String, side: int) -> void:
	for id: String in states:
		give(sim, u, id, float(states[id]), source_id, side)


static func end(sim: BattleSim, u: SimUnit, id: String) -> void:
	if not u.states.has(id):
		return
	u.states.erase(id)
	u.rests[id] = sim.tick + roundi(float(ALL[id]["rest"]) * BattleSim.TICK_RATE)
	if id == "giant":
		# As hurt as it was, but never dead from shrinking.
		var share := u.hp / u.max_hp
		u.max_hp -= GIANT_HP
		u.hp = maxf(1.0, u.max_hp * share)
		u.radius /= u.swell
		u.swell = 1.0


static func end_all(sim: BattleSim, u: SimUnit) -> void:
	for id: String in u.states.keys():
		end(sim, u, id)


static func _halt(sim: BattleSim, u: SimUnit) -> void:
	sim._let_go(u)
	_stop_charge(u)
	u.target = null
	u.breath_windup = 0.0


static func _stop_charge(u: SimUnit) -> void:
	u.states.erase("charging")
	u.run_up = 0.0


## Runs the clocks of all states. The unit may be dead afterwards.
static func tick(sim: BattleSim, u: SimUnit) -> void:
	if u.state != SimUnit.State.MOVE and u.state != SimUnit.State.FLEE:
		u.run_up = 0.0
	if u.states.is_empty():
		return
	for id: String in u.states.keys():
		u.states[id]["left"] -= BattleSim.DT
		if u.states[id]["left"] <= 0.0:
			end(sim, u, id)
	if u.states.has("burning"):
		_burn(sim, u, u.states["burning"])
	if u.is_alive() and u.states.has("charging"):
		_meet_pikes(sim, u)


static func speed_factor(u: SimUnit) -> float:
	var factor := CHARGE_SPEED if u.states.has("charging") else 1.0
	if u.states.has("burning"):
		factor *= BURN_SPEED
	if u.states.has("drunk"):
		factor *= DRUNK_SPEED
	return factor


## How fast the unit walks right now. Tar holds everyone at the same crawl, so slow units hardly notice it.
static func speed_of(u: SimUnit) -> float:
	var speed := (BattleSim.LEG_SPEED if u.legs else float(u.def["speed"])) * speed_factor(u) * (u.slow_factor if u.slow_left > 0.0 else 1.0)
	return minf(speed, TAR_SPEED) if u.states.has("tarred") else speed


## Called with every step a unit takes. `run` is its own kind of charge.
static func run_up(sim: BattleSim, u: SimUnit) -> void:
	if u.def.has("charge") and u.run_up >= float(u.def["charge"]["distance"]):
		give(sim, u, "charging", CHARGE_GRACE)


## Takes the charge for a blow: its numbers, or empty without one.
static func spend_charge(u: SimUnit) -> Dictionary:
	if not u.states.has("charging"):
		return {}
	_stop_charge(u)
	return u.def.get("charge", CHARGE_DEFAULT)


## A charge that runs into a braced pike ends right there.
static func _meet_pikes(sim: BattleSim, u: SimUnit) -> void:
	for e: SimUnit in sim._armies[1 - u.side]:
		if not e.def.has("brace") or not e.is_exposed() or e.is_floored() or e.hex_left > 0.0 or e.states.has("burning"):
			continue
		var offset := e.pos - u.pos
		if offset.length() - e.radius - u.radius > float(e.def["range"]) + PIKE_REACH or offset.dot(u.heading) <= 0.0:
			continue
		_stop_charge(u)
		e.attack_count += 1
		e.cooldown = sim._attack_cooldown(e)
		e.target = u
		e.facing = 1 if u.pos.x >= e.pos.x else -1
		sim._add_effect("brace", (u.pos + e.pos) * 0.5, u.radius)
		sim._damage(u, sim.attack_damage(e) * float(e.def["brace"]), e.def_id)
		if not u.is_alive():
			sim._on_kill(e, u)
		elif not give(sim, u, "down", PIKE_DOWN) and not u.def.has("boss"):
			u.stun_left = PIKE_DOWN
		return


## Sets a unit on fire. `sparks` is how many times the fire can still be passed on.
static func ignite(sim: BattleSim, u: SimUnit, source_id: String, side: int, sparks := SPARKS) -> bool:
	if u.states.has("frozen") and u.is_exposed():
		end(sim, u, "frozen")
		sim._add_effect("steam", u.pos, u.radius)
		return false
	var tarred := u.states.has("tarred")
	var time := BURN_TIME * (TAR_FUEL if tarred else 1.0) * (0.5 if u.def.has("boss") else 1.0)
	if not _enter(sim, u, "burning", time, source_id, side):
		return false
	var fire: Dictionary = u.states["burning"]
	fire["hot"] = tarred
	fire["sparks"] = SPARKS if tarred else sparks
	fire["spread"] = 0
	fire["next"] = BURN_TICK
	u.slow_left = 0.0
	if tarred:
		end(sim, u, "tarred")
	return true


static func _burn(sim: BattleSim, u: SimUnit, fire: Dictionary) -> void:
	fire["next"] -= BattleSim.DT
	if fire["next"] <= 0.0:
		fire["next"] = BURN_TICK
		sim._damage(u, BURN_DPS * BURN_TICK * (1.5 if fire["hot"] else 1.0), fire["source"], true, fire["side"] == u.side)
		if not u.is_alive() or not u.states.has("burning"):
			return
	var burnt: float = fire["time"] - fire["left"]
	if burnt >= FUSE and u.def.get("on_death", {}).has("explode"):
		sim._die(u)
		return
	if burnt < 0.4 or sim.tick % 4 != 0:
		return
	for puddle in sim.puddles:
		if puddle["kind"] == "tar" and u.pos.distance_to(puddle["pos"]) < float(puddle["radius"]) + u.radius:
			_light(sim, puddle, fire["source"], fire["side"])
	if fire["sparks"] <= 0:
		return
	for e in sim.units:
		if fire["spread"] >= SPREAD_MAX:
			return
		if e != u and e.is_exposed() and not e.states.has("burning") and e.pos.distance_to(u.pos) - e.radius - u.radius <= SPREAD_GAP:
			if ignite(sim, e, fire["source"], fire["side"], fire["sparks"] - 1):
				fire["spread"] += 1


## Runs in circles, and at friends. Bosses, turrets and whoever stands by a banner burn without losing their heads.
static func run_burning(sim: BattleSim, u: SimUnit, speed: float) -> bool:
	if u.def.has("boss") or speed <= 0.0 or sim.aura_at(u)["fearless"]:
		return false
	if u.def.has("stampede"):
		u.fear_left = maxf(u.fear_left, 0.1)
		return false
	sim._let_go(u)
	u.planted = false
	u.target = null
	u.trick_windup = 0.0
	var dir := Vector2.from_angle(sim.elapsed() * (4.0 if u.uid % 2 == 0 else -4.0) + u.uid * 1.7)
	var best_dist := 110.0
	var friend: SimUnit = null
	for a: SimUnit in sim._armies[u.side]:
		var dist := a.pos.distance_to(u.pos)
		if a != u and dist < best_dist and a.is_exposed() and not a.states.has("burning"):
			best_dist = dist
			friend = a
	if friend:
		dir += (friend.pos - u.pos).normalized() * 0.8
	u.state = SimUnit.State.FLEE
	sim._move(u, dir.normalized(), speed)
	return true


## A cold hit. It puts out a fire first; otherwise every one slows more, and the last freezes the unit solid.
static func chill(sim: BattleSim, u: SimUnit, cfg: Dictionary, source_id: String, side: int) -> void:
	if u.states.has("burning"):
		end(sim, u, "burning")
		sim._add_effect("steam", u.pos, u.radius)
		return
	if u.states.has("frozen") or not u.is_alive():
		return
	u.chills = mini(FREEZE_HITS, u.chills + 1 if u.slow_left > 0.0 else 1)
	u.slow_factor = 1.0 - (1.0 - float(cfg["factor"])) * (0.5 + 0.25 * mini(u.chills, FREEZE_HITS - 1))
	u.slow_left = float(cfg["duration"])
	if u.chills >= FREEZE_HITS and give(sim, u, "frozen", FREEZE_TIME, source_id, side):
		u.chills = 0
		u.slow_left = 0.0


## Breaks a frozen unit to pieces. The shards hurt and chill its friends, and leave ice on the ground.
static func smash(sim: BattleSim, source: SimUnit, u: SimUnit) -> float:
	var at := u.pos
	var side := u.side
	u.shield = 0.0
	sim._add_effect("smash", at, u.radius)
	# More than enough to get through a shield wall.
	var dealt := sim._damage(u, u.hp * 5.0, source.def_id, true)
	end(sim, u, "frozen")
	for e: SimUnit in sim._armies[side].duplicate():
		if e != u and e.is_exposed() and e.pos.distance_to(at) <= SHARD_REACH:
			sim._damage(e, SHARD_DAMAGE * source.power, source.def_id)
			chill(sim, e, {"factor": 0.6, "duration": 2.5}, source.def_id, source.side)
	add_puddle(sim, "ice", at, 46.0, 5.0, source.def_id, source.side)
	return dealt


## Sends a unit off along the ground, where it bowls over whoever is in the way, or with "high" through the air.
## `cfg`: "source" (card id), "side" (whose doing it is), "down" (seconds it lies there afterwards), "bowls" and "high".
static func push(sim: BattleSim, u: SimUnit, way: Vector2, cfg: Dictionary) -> void:
	if not u.is_alive() or u.air_left > 0.0 or not sim._can_be_moved(u):
		return
	if way.length() < TUMBLE_MIN:
		u.pos = sim._shove(u, way)
		return
	var high: bool = cfg.get("high", false)
	if cfg.get("bowls", true):
		way *= ICE_SLIDE if u.states.has("frozen") else (1.0 if high else TUMBLE_FACTOR)
	_halt(sim, u)
	u.dive_left = 0.0
	u.tunnel = null
	u.trick_windup = 0.0
	u.air_kind = "launched" if high else "tumbling"
	u.air_from = u.pos
	u.air_to = sim._clamp_to_field(u.pos + way, u.radius)
	u.air_time = (0.5 if high else 0.15) + u.pos.distance_to(u.air_to) / TUMBLE_SPEED
	u.air_left = u.air_time
	u.bowled.clear()
	u.landing = {"source": cfg["source"], "side": cfg["side"], "bowls": cfg.get("bowls", true), "own_states": {"down": cfg.get("down", DOWN_TIME)}}
	if high:
		u.landing.merge({"damage": BOWL_DAMAGE * 1.5, "radius": u.radius + 24.0, "knockback": 0.0, "states": {"down": DOWN_TIME}, "everyone": true})


## Knocks over whoever a tumbling unit runs into. Something that doesn't budge stops it.
static func bowl(sim: BattleSim, u: SimUnit) -> void:
	if not u.landing.get("bowls", false):
		return
	var way := u.air_to - u.air_from
	for e in sim.units:
		if e == u or not e.is_exposed() or u.bowled.has(e.uid):
			continue
		var offset := e.pos - u.pos
		if offset.length() > e.radius + u.radius or offset.dot(way) <= 0.0:
			continue
		u.bowled.append(e.uid)
		if not sim._can_be_moved(e):
			u.air_to = u.pos
			u.air_left = 0.0
			return
		if give(sim, e, "down", DOWN_TIME, u.landing["source"], u.landing["side"]):
			u.pins += 1
			sim.effects.append({"kind": "bowl", "pos": e.pos, "radius": e.radius, "tick": sim.tick, "strike": u.pins == STRIKE})
			sim._damage(e, BOWL_DAMAGE, u.landing["source"], false, e.side == u.landing["side"])


## An explosion: everyone it hits falls over, and tar catches fire.
static func blast(sim: BattleSim, at: Vector2, radius: float, source_id: String, side: int) -> void:
	for e: SimUnit in sim._armies[1 - side].duplicate():
		if e.is_exposed() and e.pos.distance_to(at) <= radius:
			give(sim, e, "down", DOWN_TIME, source_id, side)
	light_tar(sim, at, radius, source_id, side)


static func light_tar(sim: BattleSim, at: Vector2, radius: float, source_id: String, side: int) -> void:
	for puddle in sim.puddles:
		if puddle["kind"] == "tar" and at.distance_to(puddle["pos"]) < radius + float(puddle["radius"]):
			_light(sim, puddle, source_id, side)


static func _light(sim: BattleSim, puddle: Dictionary, source_id: String, side: int) -> void:
	puddle["kind"] = "fire"
	puddle["left"] = FIRE_TIME
	puddle["time"] = FIRE_TIME
	puddle["source"] = source_id
	puddle["side"] = side
	sim._add_effect("ignite", puddle["pos"], puddle["radius"])


## `kind` is "tar", "fire", "poison" or "ice". Puddles don't care whose feet are in them.
static func add_puddle(sim: BattleSim, kind: String, at: Vector2, radius: float, time: float, source_id: String, side: int) -> void:
	at = sim._clamp_to_field(at, radius * 0.5)
	sim.puddles.append({"kind": kind, "pos": at, "radius": radius, "left": time, "time": time, "source": source_id, "side": side, "seed": sim.tick % 997})
	if sim.puddles.size() > PUDDLES_MAX:
		sim.puddles.pop_front()


static func update_puddles(sim: BattleSim) -> void:
	for puddle in sim.puddles:
		puddle["left"] -= BattleSim.DT
	sim.puddles = sim.puddles.filter(func(p: Dictionary) -> bool: return p["left"] > 0.0)
	if sim.tick % 4 != 0:
		return
	for puddle in sim.puddles:
		var at: Vector2 = puddle["pos"]
		var reach: float = puddle["radius"]
		if puddle["kind"] == "fire":
			for other in sim.puddles:
				var gap := at.distance_to(other["pos"]) - reach - float(other["radius"])
				if gap < 0.0 and other["kind"] == "tar":
					_light(sim, other, puddle["source"], puddle["side"])
				elif gap < 0.0 and other["kind"] == "ice":
					other["left"] = 0.0
		for u in sim.units:
			if not u.is_exposed() or u.pos.distance_to(at) > reach:
				continue
			match puddle["kind"]:
				"tar":
					give(sim, u, "tarred", 1.0, puddle["source"], puddle["side"])
				"fire":
					ignite(sim, u, puddle["source"], puddle["side"], 1)
				"poison":
					if sim.tick % 20 == 0:
						u.poisons.append({"dps": 5.0, "left": 1.5, "source": puddle["source"], "own": puddle["side"] == u.side})
				"ice":
					_slip(sim, u, puddle)


## Whoever walks over ice falls on it, and whoever charges over it slides a long way.
static func _slip(sim: BattleSim, u: SimUnit, puddle: Dictionary) -> void:
	if u.state != SimUnit.State.MOVE and u.state != SimUnit.State.FLEE:
		return
	var charging := u.states.has("charging")
	if give(sim, u, "down", DOWN_TIME, puddle["source"], puddle["side"]):
		sim._add_effect("slip", u.pos, u.radius)
		if charging:
			push(sim, u, u.heading * 80.0, {"source": puddle["source"], "side": puddle["side"]})


## Throws a barrel at a crowd every now and then: `def.lob` says what is in it. Returns true while it winds up.
static func think_lob(sim: BattleSim, u: SimUnit, cfg: Dictionary) -> bool:
	if u.trick_windup > 0.0:
		u.state = SimUnit.State.IDLE
		u.target = null
		u.trick_windup -= BattleSim.DT
		if u.trick_windup <= 0.0:
			var mark := _lob_mark(sim, u, cfg)
			if mark:
				u.attack_count += 1
				u.facing = 1 if mark.pos.x >= u.pos.x else -1
				var time := 0.45 + u.pos.distance_to(mark.pos) / 420.0
				sim.lobs.append({"from": u.pos, "to": mark.pos, "left": time, "time": time, "cfg": cfg, "source": u.def_id, "side": u.side})
				u.trick_timer = float(cfg["interval"])
			else:
				u.trick_timer = 1.0
		return true
	u.trick_timer -= BattleSim.DT
	if u.trick_timer > 0.0 or u.fear_left > 0.0 or _lob_mark(sim, u, cfg) == null:
		return false
	u.trick_windup = float(cfg["windup"])
	return true


## The enemy with the most others around it, but nobody the barrel would do nothing to.
static func _lob_mark(sim: BattleSim, u: SimUnit, cfg: Dictionary) -> SimUnit:
	var best: SimUnit = null
	var best_score := -INF
	for e: SimUnit in sim._armies[1 - u.side]:
		var dist := e.pos.distance_to(u.pos)
		if not e.is_exposed() or dist > float(cfg["range"]) or dist < 45.0 or e.states.has(cfg["gives"]):
			continue
		if cfg.has("puddle") and sim.puddles.any(func(p: Dictionary) -> bool: return e.pos.distance_to(p["pos"]) < p["radius"]):
			continue
		var score := sim._crowd_around(e, float(cfg["radius"])) * 100.0 - dist * 0.1
		if score > best_score:
			best_score = score
			best = e
	return best


static func update_lobs(sim: BattleSim) -> void:
	for lob in sim.lobs:
		lob["left"] -= BattleSim.DT
		if lob["left"] > 0.0:
			continue
		var cfg: Dictionary = lob["cfg"]
		var at: Vector2 = lob["to"]
		sim.effects.append({"kind": "splat", "pos": at, "radius": float(cfg["radius"]), "tick": sim.tick, "look": cfg["gives"]})
		if cfg.has("puddle"):
			add_puddle(sim, cfg["puddle"], at, float(cfg["radius"]), float(cfg["time"]), lob["source"], lob["side"])
		for u in sim.units:
			if u.is_exposed() and u.pos.distance_to(at) <= float(cfg["radius"]):
				give(sim, u, cfg["gives"], float(cfg.get("state_time", 1.0)), lob["source"], lob["side"])
	sim.lobs = sim.lobs.filter(func(lob: Dictionary) -> bool: return lob["left"] > 0.0)


## Feeds a mushroom to the smallest ally that has somebody to fight. Returns true while it cooks.
static func think_feed(sim: BattleSim, u: SimUnit, cfg: Dictionary) -> bool:
	if u.trick_windup > 0.0:
		u.state = SimUnit.State.IDLE
		u.target = null
		u.trick_windup -= BattleSim.DT
		if u.trick_windup <= 0.0:
			var eater := _feed_mark(sim, u, cfg)
			u.trick_timer = float(cfg["interval"]) if eater else 1.0
			if eater:
				u.facing = 1 if eater.pos.x >= u.pos.x else -1
				sim.effects.append({"kind": "feed", "pos": eater.pos, "radius": eater.radius, "tick": sim.tick, "from": u.pos})
				give(sim, eater, "giant", float(cfg["time"]), u.def_id, u.side)
		return true
	u.trick_timer -= BattleSim.DT
	if u.trick_timer > 0.0 or u.fear_left > 0.0 or _feed_mark(sim, u, cfg) == null:
		return false
	u.trick_windup = float(cfg["windup"])
	return true


static func _feed_mark(sim: BattleSim, u: SimUnit, cfg: Dictionary) -> SimUnit:
	var best: SimUnit = null
	for a: SimUnit in sim._armies[u.side]:
		if a == u or not sim._is_fighter(a) or a.fake or a.states.has("giant") or not can_have(sim, a, "giant") or sim.tick < int(a.rests.get("giant", 0)):
			continue
		if a.pos.distance_to(u.pos) > float(cfg["range"]) or (best and a.radius >= best.radius):
			continue
		if sim._nearest_enemy_to(a.pos, a.side, 170.0):
			best = a
	return best


## Every third blow of a drunk lands on a friend, if one is near enough. Returns whether it did.
static func hit_friend(sim: BattleSim, u: SimUnit) -> bool:
	if not u.states.has("drunk") or u.attack_count % 3 != 2:
		return false
	var shoots := u.def.has("projectile")
	var friend: SimUnit = null
	var best_gap := 90.0 if shoots else float(u.def["range"]) + 10.0
	for a: SimUnit in sim._armies[u.side]:
		var gap := a.pos.distance_to(u.pos) - a.radius - u.radius
		if a != u and a.is_exposed() and not a.def.has("boss") and gap <= best_gap:
			best_gap = gap
			friend = a
	if friend == null or u.def.has("chain"):
		return false
	u.attack_count += 1
	u.target = friend
	u.facing = 1 if friend.pos.x >= u.pos.x else -1
	sim._add_effect("oops", friend.pos, friend.radius)
	if shoots:
		sim._shoot(u, friend, sim.attack_damage(u))
		sim.projectiles[-1].wild = true
	else:
		sim._damage(friend, sim.attack_damage(u), u.def_id, false, true)
	return true
