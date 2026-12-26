extends SceneTree
## Fights a few battles with the units that throw, hook and steal bodies, counts how often each trick goes off, and
## checks the rules around them.
## Usage: godot --headless --path . --script res://tools/tricks_check.gd -- --games=2 --only=stolen_faces
## Each combo takes about a minute, so run them side by side with --only, and split them with --battles=ashwing,warlord.

const Trial := preload("res://sim/trial.gd")
const COMBOS := ["flying_zombies", "hook_and_scythe", "stolen_faces", "under_and_through", "rolling_thunder", "knock_knock",
	"rocket_day", "behind_the_wall", "puppet_show", "hall_of_mirrors", "bone_harvest", "stampede", "not_today", "walking_turrets", "incoming"]
const BATTLES := ["odd_company", "siege_party", "puppet_theater", "wild_parade", "spear_rain", "goblin_flood", "warlord", "ashwing"]
const KINDS := ["hurl", "crash", "hooked", "snatch", "trample", "surface", "chain", "launch", "plant", "block", "strings", "copies", "shatter", "bones", "panic", "rescued", "legs", "fired"]
## No trick keeps a unit in the air for longer than this, in seconds.
const LONGEST_FLIGHT := 4.0

var _failed := {}


func _init() -> void:
	var data := GameData.load_data()
	var games := int(Args.parse().get("games", "2"))
	var only := String(Args.parse().get("only", "")).split(",", false)
	var fights := String(Args.parse().get("battles", "")).split(",", false)
	for combo_id: String in COMBOS:
		if not only.is_empty() and combo_id not in only:
			continue
		var combo: Dictionary = data["combos"]["combos"][combo_id]
		var deck := Trial.deck_of(data, combo)
		for battle in Trial.battles(data, deck):
			if battle["id"] not in BATTLES or (not fights.is_empty() and battle["id"] not in fights):
				continue
			var won := 0
			var counts := {}
			var biggest := 0
			for i in games:
				var sim := BattleSim.new()
				sim.setup(data["units"], deck, battle["army"], i + 1, 1.0, battle["regen"], RunState.army_effects(data, combo["relics"]), battle["effects"], {}, data["siege"])
				biggest = maxi(biggest, _fight(sim, counts))
				won += int(sim.winner == BattleSim.Result.PLAYER)
				sim.dispose()
			print("%-16s %-13s won %d/%d  %s  most units %d" % [combo_id, battle["id"], won, games, counts, biggest])
	for rule: String in _failed:
		print("FAILED: %s (%d times)" % [rule, _failed[rule]])
	print("All rules hold" if _failed.is_empty() else "Some rules are broken")
	quit(0 if _failed.is_empty() else 1)


func _fight(sim: BattleSim, counts: Dictionary) -> int:
	var airborne := {}
	var shielded := {}
	var most := 0
	while not sim.is_finished():
		sim.step()
		most = maxi(most, sim.units.size())
		for effect in sim.effects:
			if int(effect["tick"]) == sim.tick and effect["kind"] in KINDS:
				var key := effect["kind"] as String
				counts[key] = int(counts.get(key, 0)) + 1
		for u in sim.units:
			airborne[u.uid] = int(airborne.get(u.uid, 0)) + 1 if u.air_left > 0.0 else 0
			_check(airborne[u.uid] * BattleSim.DT < LONGEST_FLIGHT, "units come down again")
			_check(u.air_kind.is_empty() or sim._can_be_moved(u), "bosses and turrets stay put")
			_check(u.is_alive() or u.air_left <= 0.0, "nobody dies in the air")
			_check(u.bodies == 0 or not u.def.has("boss"), "nobody steals a boss's body")
			_check(BattleSim.FIELD.has_point(u.pos), "everyone stays on the field")
			_check(u.side == u.home_side or (u.puppeteer and u.puppeteer.side == u.side) or not u.is_alive(), "nobody stays on the other side without strings")
			_check(u.puppeteer == null or not u.def.has("boss"), "bosses can't be puppets")
			_check(not u.fake or not u.is_alive() or (u.owner_uid != 0 and not u.def.has("copies")), "copies come from a witch and never make copies")
			_check(not u.fake or u.hurt_count == 0 or not u.is_alive() or u.shield > 0.0 or shielded.has(u.uid), "glass breaks at the first hit")
			if u.fake and u.shield > 0.0:
				shielded[u.uid] = true
			if u.bodies > 0:
				_check(u.def_id == "body_snatcher", "a snatcher keeps its own card")
	for state in sim.sides:
		for id in state.draw_pile + state.discard:
			_check(sim.defs[id].has("cost") and not sim.defs[id].get("token", false), "only cards are in the piles")
	return most


func _check(holds: bool, rule: String) -> void:
	if not holds:
		_failed[rule] = int(_failed.get(rule, 0)) + 1
