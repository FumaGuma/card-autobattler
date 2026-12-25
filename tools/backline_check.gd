extends SceneTree
## Follows units that go for the enemy's ranged units, and prints how often they get a kill before they die.
## Usage: godot --headless --path . --script res://tools/backline_check.gd -- --unit=shadow_blade --games=6 --verbose=1

const Trial := preload("res://sim/trial.gd")
## This close to a ranged enemy counts as having arrived, and a fighter this near to that enemy guards it.
const ARRIVED := 45.0
const GUARD := 90.0


func _init() -> void:
	var args := Args.parse()
	var data := GameData.load_data()
	var id: String = args.get("unit", "shadow_blade")
	var deck: Array = data["decks"]["player_starter"] + ["hunter", id, id, id]
	for guarded in [false, true]:
		var alone := {"sent": 0, "kills": 0, "died": 0}
		for seed in range(1, 9):
			_duel(data, id, seed, guarded, alone)
		print("%s against %s archer: %s" % [id, "a guarded" if guarded else "a lone", alone])
	var all := {}
	for battle: Dictionary in Trial.battles(data, deck):
		if battle["id"] not in ["spear_rain", "war_drums", "goblin_flood", "warlord", "mirror_queen"]:
			continue
		for seed in range(1, int(args.get("games", "4")) + 1):
			var sim := BattleSim.new()
			sim.setup(data["units"], deck.duplicate(), battle["army"], seed, 1.0, float(battle.get("regen", 1.0)), {}, battle["effects"], {}, data["siege"])
			_follow(sim, id, all, args.has("verbose"))
	var units := all.values()
	var count := func(key: String) -> int: return units.filter(func(r: Dictionary) -> bool: return r[key] > 0).size()
	var mean := func(key: String) -> float: return units.reduce(func(sum: float, r: Dictionary) -> float: return sum + r[key], 0.0) / maxi(1, units.size())
	print("%s in battle: %d sent, %d reached a ranged unit, %d killed one, %.2f kills each, %.1f hits, %.1f s chasing out of reach, %.1f changes of target, %d hit the camp" % [
		id, units.size(), count.call("arrived"), count.call("kills"), mean.call("kills"), mean.call("hits"), mean.call("chase"), mean.call("switches"), count.call("camp")])
	quit()


func _duel(data: Dictionary, id: String, seed: int, guarded: bool, out: Dictionary) -> void:
	var sim := BattleSim.new()
	sim.setup(data["units"], [id], ["archer"], seed, 0.0, 0.0, {}, {}, {}, data["siege"])
	for state in sim.sides:
		state.energy = 0.0
	var hero := sim._spawn(id, 0, Vector2(500, 380))
	var archer := sim._spawn("archer", 1, Vector2(800, 380))
	if guarded:
		sim._spawn("swordsman", 1, Vector2(750, 370))
		sim._spawn("swordsman", 1, Vector2(750, 400))
	while hero.is_alive() and archer.is_alive() and sim.elapsed() < 30.0:
		sim.step()
	out["sent"] += 1
	out["kills"] += int(not archer.is_alive())
	out["died"] += int(not hero.is_alive())


func _follow(sim: BattleSim, id: String, all: Dictionary, verbose: bool) -> void:
	var mine := {}
	while not sim.is_finished():
		sim.step()
		for u in sim.units:
			if u.def_id != id or u.side != 0 or (not u.is_alive() and not mine.has(u.uid)):
				continue
			if not mine.has(u.uid):
				mine[u.uid] = {"arrived": 0, "kills": 0, "hits": 0, "chase": 0.0, "switches": 0, "camp": 0, "attacks": 0, "last": null, "over": false}
				all["%d %d" % [sim.get_instance_id(), u.uid]] = mine[u.uid]
			var r: Dictionary = mine[u.uid]
			if r["over"]:
				continue
			if not u.is_alive():
				r["over"] = true
				if verbose:
					print("  t=%.1f #%d DEAD, kills %d, hits %d, chase %.1f" % [sim.elapsed(), u.uid, r["kills"], r["hits"], r["chase"]])
				continue
			var hit: bool = u.attack_count > r["attacks"]
			r["attacks"] = u.attack_count
			var last: SimUnit = r["last"]
			# A target that has just died is no longer the unit's target.
			if hit and last and sim._is_ranged(last):
				r["hits"] += 1
				if not last.is_alive():
					r["kills"] += 1
					if verbose:
						print("  t=%.1f #%d hp %d KILLED %s" % [sim.elapsed(), u.uid, u.hp, last.def_id])
			var t := u.target
			if t == null:
				if hit and absf(u.pos.x - sim.camps[1].pos.x) < 80.0:
					r["camp"] += 1
				continue
			if last and last != t and last.is_alive():
				r["switches"] += 1
			if verbose and last != t:
				print("  t=%.1f #%d hp %d goes for %s hp %d at %d, guards %d" % [sim.elapsed(), u.uid, u.hp, t.def_id, t.hp, u.pos.distance_to(t.pos), _guards(sim, t)])
			r["last"] = t
			if not sim._is_ranged(t):
				continue
			var gap := u.pos.distance_to(t.pos) - u.radius - t.radius
			if gap <= ARRIVED:
				if not r["arrived"] and verbose:
					print("  t=%.1f #%d hp %d ARRIVES at %s hp %d, guards %d" % [sim.elapsed(), u.uid, u.hp, t.def_id, t.hp, _guards(sim, t)])
				r["arrived"] = 1
				if gap > float(u.def["range"]) and not hit:
					r["chase"] += BattleSim.DT
	sim.dispose()


func _guards(sim: BattleSim, t: SimUnit) -> int:
	return sim.units.filter(func(g: SimUnit) -> bool: return g.side == t.side and g != t and g.is_alive() and sim._is_fighter(g) and g.pos.distance_to(t.pos) <= GUARD).size()
