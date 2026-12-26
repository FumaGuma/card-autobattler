extends SceneTree
## Short checks of battles with camps and returning cards. Prints wins, length and how often the side behind comes back.
## Usage: godot --headless --path . --script res://tools/siege_check.gd -- --mode=lean --games=4
## --mode=lean    good decks against the same decks with weak cards added, in the late battles of the testing ground
## --mode=combos  combos next to their plain rivals. --only=id,id picks some.
## --mode=floors  the starter deck plus --cards=id,id in every encounter of the run
## --mode=fast    three of a fast unit against three of a plain one of the same cost
## --mode=sweep   swarms, archers and champions against the wave-clearing enemies
## --rules=old plays each card once, without camps. --set="camp_hp=900;energy_rate=0.8" changes the siege.
## --part=0/8 fights an eighth of the games; "behind" is who held less ground at 30 seconds.
## --regen=1.2 gives the enemy more energy. --from=N starts at another seed.

const Trial := preload("res://sim/trial.gd")
## When it is written down who is behind, in seconds.
const HALFWAY := 30.0
const WEAK := ["refugee", "deserter", "refugee", "deserter", "refugee", "kettle_toad"]
const SWEEP_DECKS := {
	"swarm": ["militia", "militia", "squire", "squire", "packmaster", "grave_digger", "bone_rattler", "plunderer"],
	"shooters": ["archer", "archer", "archer", "frost_mage", "poisoner", "tower_shield", "ballista", "bombardier"],
	"champions": ["veteran", "veteran", "dread_knight", "vampire_lord", "tower_shield", "cleric", "oathkeeper", "berserker"],
}

## Each fast unit next to a plain one of the same cost.
const FAST_PAIRS := [["cavalry", "packmaster"], ["outrider", "berserker"], ["shadow_blade", "bombardier"]]

var _data: Dictionary
var _siege := {}
var _games := 4
var _regen := 1.0
var _from := 1
var _part := 0
var _parts := 1
var _job := 0


func _init() -> void:
	var args := Args.parse()
	_data = GameData.load_data()
	_games = int(args.get("games", "4"))
	_regen = float(args.get("regen", "1.0"))
	_from = int(args.get("from", "1"))
	_part = int(String(args.get("part", "0/1")).get_slice("/", 0))
	_parts = int(String(args.get("part", "0/1")).get_slice("/", 1))
	if args.get("rules", "new") != "old":
		_siege = _data["siege"]
	for entry in String(args.get("set", "")).split(";", false):
		_siege[entry.get_slice("=", 0)] = entry.get_slice("=", 1).to_float()
	var only := String(args.get("only", "")).split(",", false)
	var combos: Dictionary = _data["combos"]["combos"]
	var starter: Array = _data["decks"]["player_starter"]
	match args.get("mode", "lean"):
		"lean":
			for id: String in ["rampage", "deep_freeze", "double_volley"]:
				if not only.is_empty() and id not in only:
					continue
				var lean: Array = [combos[id]["key"]] + combos[id]["cards"]
				_report(id + " lean", lean, combos[id]["relics"], _late)
				_report(id + " +starter", lean + starter, combos[id]["relics"], _late)
				_report(id + " +6 weak", lean + WEAK, combos[id]["relics"], _late)
		"combos":
			for id: String in combos:
				if only.is_empty() or id in only:
					for kind: String in ["combo", "rival"]:
						_report("%s %s" % [id, kind], Trial.deck_of(_data, combos[id], kind, 1), Trial.relics_of(combos[id], kind, 1), _all)
		"floors":
			_report("starter", starter + Array(String(args.get("cards", "")).split(",", false)), [], _floors)
		"fast":
			for pair: Array in FAST_PAIRS:
				for id: String in pair:
					if only.is_empty() or id in only:
						_report(id, starter + ["veteran", "archer", id, id, id], [], _all)
		"sweep":
			for id: String in SWEEP_DECKS:
				_report(id, SWEEP_DECKS[id], [], _tests)
	quit()


func _late(deck: Array) -> Array[Dictionary]:
	return _all(deck).filter(func(b: Dictionary) -> bool: return b["late"])


func _tests(deck: Array) -> Array[Dictionary]:
	return _all(deck).filter(func(b: Dictionary) -> bool: return not b["late"])


func _all(deck: Array) -> Array[Dictionary]:
	return Trial.battles(_data, deck)


func _floors(deck: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in _data["floors"].size():
		var stage: Dictionary = _data["floors"][i]
		for encounter: Dictionary in stage["encounters"]:
			var real := encounter.merged({"might": stage.get("might", 0.0), "regen": stage.get("regen", 1.0)})
			out.append({
				"id": "%d:%s" % [i, encounter["deck"]], "army": RunState.army_for(_data, real, deck),
				"effects": RunState.encounter_effects(real), "regen": float(real["regen"]),
			})
	return out


## Fights every game and prints one line. With --part=0/4 only a quarter of the games are fought, and the line holds
## counts that can be added up over the parts, so that several processes can share the work.
func _report(title: String, deck: Array, relics: Array, pick: Callable) -> void:
	var effects := RunState.merge_effects(_data["relics"], relics)
	var total := {"games": 0, "won": 0, "seconds": 0, "timeouts": 0, "led": 0, "comebacks": 0, "behind": 0, "rescued": 0}
	var cells := PackedStringArray()
	for battle: Dictionary in pick.call(deck):
		var won := 0
		for g in range(_from, _from + _games):
			_job += 1
			if _job % _parts != _part:
				continue
			var sim := BattleSim.new()
			sim.setup(_data["units"], deck, battle["army"], g, 1.0, _regen * float(battle["regen"]), effects, battle["effects"], {}, _siege)
			var ahead := -1
			while not sim.is_finished():
				sim.step()
				if sim.tick == int(HALFWAY / BattleSim.DT) and not _siege.is_empty():
					var lead := sim.front_x - BattleSim.FIELD.get_center().x
					ahead = -1 if absf(lead) < 60.0 else (0 if lead > 0.0 else 1)
			won += int(sim.winner == BattleSim.Result.PLAYER)
			total["games"] += 1
			total["seconds"] += roundi(sim.elapsed())
			total["timeouts"] += int(sim.elapsed() >= sim.time_limit())
			if ahead >= 0:
				total["led"] += 1
				total["comebacks"] += int(sim.winner != ahead)
				total["behind"] += int(ahead == 1)
				total["rescued"] += int(ahead == 1 and sim.winner == 0)
			sim.dispose()
		total["won"] += won
		cells.append("%s=%d" % [battle["id"], won])
	print("%s | %s | %s" % [title, " ".join(total.keys().map(func(key: String) -> String: return "%s=%d" % [key, total[key]])), " ".join(cells)])
