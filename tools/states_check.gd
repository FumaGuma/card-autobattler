extends SceneTree
## Fights battles full of unit states, counts how often each one starts and checks that none lasts forever.
## Usage: godot --headless --path . --script res://tools/states_check.gd -- --games=2 --from=1 --only=happy_hour --battles=tavern_fire
## `--from` is the first seed. Every battle prints its seed before it starts and gives up after MAX_WALL seconds, so an
## endless one can be found again; `--states=0` skips the slow rules to get through more seeds.

const Trial := preload("res://sim/trial.gd")
const UnitStates := preload("res://sim/unit_states.gd")
const COMBOS := ["tar_and_feather", "happy_hour", "big_little_men", "bowling_night", "ice_breakers", "not_today", "walking_turrets", "incoming"]
const BATTLES := ["tavern_fire", "horse_country", "goblin_flood", "ashwing", "warlord"]
const KINDS := ["brace", "steam", "smash", "bowl", "ignite", "slip", "splat", "feed", "oops", "crash", "fired", "rescued", "legs"]
## Longest that a unit may be unable to act in one go, and the largest share of its life, for those who live a while.
const LONGEST_HELPLESS := 8.0
const LONGEST_FLIGHT := 4.0
## No battle takes longer than this to work out, in seconds of real time.
const MAX_WALL := 25.0

var _failed := {}


func _init() -> void:
	var data := GameData.load_data()
	var args := Args.parse()
	var only := String(args.get("only", ",".join(COMBOS))).split(",", false)
	var fights := String(args.get("battles", ",".join(BATTLES))).split(",", false)
	for combo_id in only:
		var combo: Dictionary = data["combos"]["combos"][combo_id]
		var deck := Trial.deck_of(data, combo)
		for battle in Trial.battles(data, deck):
			if battle["id"] not in fights:
				continue
			var won := 0
			var counts := {}
			var games := int(args.get("games", "2"))
			for i in games:
				var number := int(args.get("from", "1")) + i
				print("%s against %s, seed %d" % [combo_id, battle["id"], number])
				var sim := BattleSim.new()
				sim.setup(data["units"], deck, battle["army"], number, 1.0, battle["regen"], RunState.army_effects(data, combo["relics"]), battle["effects"], {}, data["siege"])
				var start := Time.get_ticks_msec()
				_fight(sim, counts, args.get("states", "1") == "1")
				if Time.get_ticks_msec() - start > MAX_WALL * 400:
					print("SLOW: %.1fs for %.0fs of battle" % [(Time.get_ticks_msec() - start) / 1000.0, sim.elapsed()])
				won += int(sim.winner == BattleSim.Result.PLAYER)
				sim.dispose()
			print("%-16s %-13s won %d/%d  %s" % [combo_id, battle["id"], won, games, counts])
	for rule: String in _failed:
		print("FAILED: %s (%d times)" % [rule, _failed[rule]])
	print("All rules hold" if _failed.is_empty() else "Some rules are broken")
	quit(int(not _failed.is_empty()))


func _fight(sim: BattleSim, counts: Dictionary, rules := true) -> void:
	var deadline := Time.get_ticks_msec() + int(MAX_WALL * 1000)
	var helpless := {}
	var burning := {}
	var flying := {}
	while not sim.is_finished():
		sim.step()
		if Time.get_ticks_msec() > deadline:
			_check(false, "every battle ends")
			return
		if not rules:
			continue
		for effect in sim.effects:
			if int(effect["tick"]) != sim.tick:
				continue
			var key: String = effect["id"] if effect["kind"] == "state" else effect["kind"]
			if effect["kind"] == "state" or key in KINDS:
				counts[key] = int(counts.get(key, 0)) + 1
			if effect.get("strike", false):
				counts["strike"] = int(counts.get("strike", 0)) + 1
		for u in sim.units:
			var boss: bool = u.def.has("boss")
			var out := u.is_alive() and (u.is_floored() or u.air_left > 0.0 or (u.states.has("burning") and not boss))
			helpless[u.uid] = int(helpless.get(u.uid, 0)) + 1 if out else 0
			burning[u.uid] = int(burning.get(u.uid, 0)) + 1 if u.states.has("burning") else 0
			flying[u.uid] = int(flying.get(u.uid, 0)) + 1 if u.air_left > 0.0 else 0
			_check(helpless[u.uid] * BattleSim.DT < LONGEST_HELPLESS, "nobody is helpless for long: " + u.def_id)
			_check(not sim._is_rooted(u) or not (u.states.has("giant") or u.states.has("down") or u.air_left > 0.0), "turrets without legs stay put")
			_check(u.air_kind != "rescued" or u.states.is_empty(), "a rescue ends every state")
			_check(burning[u.uid] * BattleSim.DT < 7.0, "every fire goes out")
			_check(flying[u.uid] * BattleSim.DT < LONGEST_FLIGHT, "units come down again")
			_check(u.is_alive() or u.air_left <= 0.0, "the dead fall down")
			_check(BattleSim.FIELD.has_point(u.pos), "everyone stays on the field")
			_check(not boss or not (u.states.has("down") or u.states.has("frozen") or u.states.has("giant")), "bosses stay on their feet")
			_check(not (u.states.has("tarred") and u.states.has("charging")), "nobody charges in tar")
			_check(not u.states.has("giant") or u.air_left <= 0.0 or u.air_kind in ["", "rocket", "dug"], "giants are too heavy to throw")
			_check(u.states.has("giant") or is_equal_approx(u.swell, 1.0), "giants shrink again")
			_check(u.radius < 60.0 and u.hp == u.hp and u.max_hp > 0.0, "sizes and health stay sane")
		_check(sim.puddles.size() <= UnitStates.PUDDLES_MAX, "puddles dry up")


func _check(holds: bool, rule: String) -> void:
	if not holds:
		_failed[rule] = int(_failed.get(rule, 0)) + 1
