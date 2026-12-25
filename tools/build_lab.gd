extends SceneTree
## Compares decks in battle: the starter deck plus some cards and relics, against a gauntlet of encounters.
## Usage: godot --headless --path . --script res://tools/build_lab.gd -- --mode=builds --games=6
## --mode=builds   every build in tools/builds.json, with and without its relics
## --mode=cards    the starter deck plus one of each card
## --mode=relics   one deck with each relic in turn
## --mode=deck --cards=id,id --relics=id,id --without=id,id   one deck, to compare by hand
## --against=deck,deck picks the encounters; --base=id,id adds cards to every deck; --only=id,id limits builds, cards or relics.
## --part=0/8 does an eighth of the list, to split a run over processes.
## --regen=1.4 gives the enemy more energy, to tell strong decks apart.
## --field=N changes how many cards of the deck are drawn for a battle, 0 for all.
## "margin" is the average army value left (ours minus theirs), which says more than win rates in few games.

const LATE := "war_camp,restless_barrow,war_drums,warlord,barrow_king,ashwing,mirror_queen"
const MIDDLE := "goblin_raid,orc_warband,iron_line,cutpurse_gang,troll_hunters"

var _data: Dictionary
var _encounters: Array[Dictionary] = []
var _games := 6
var _regen := 1.0
var _field := 0


func _init() -> void:
	var args := Args.parse()
	_data = GameData.load_data()
	_games = int(args.get("games", "6"))
	_field = int(args.get("field", _data["run"].get("field_cards", 0)))
	_regen = float(args.get("regen", "1.0"))
	var mode: String = args.get("mode", "builds")
	var against: String = args.get("against", MIDDLE if mode == "cards" else LATE)
	for stage: Dictionary in _data["floors"]:
		for encounter: Dictionary in stage["encounters"]:
			if encounter["deck"] in against.split(","):
				_encounters.append(encounter)
	var base: Array = _data["decks"]["player_starter"].duplicate()
	base.append_array(_list(args, "base"))
	for id in _list(args, "without"):
		base.erase(id)
	var jobs: Array[Array] = []
	match mode:
		"builds":
			var builds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/builds.json"))
			for id: String in builds:
				jobs.append([id, builds[id]["cards"], []])
				if not builds[id]["relics"].is_empty():
					jobs.append([id + "+relics", builds[id]["cards"], builds[id]["relics"]])
		"cards":
			jobs.append(["none", [], []])
			for id: String in _data["units"]:
				if _data["units"][id].has("rarity"):
					jobs.append([id, [id], _list(args, "relics")])
		"relics":
			jobs.append(["none", [], []])
			for id: String in _data["relics"]:
				jobs.append([id, [], [id]])
		"deck":
			jobs.append(["deck", _list(args, "cards"), _list(args, "relics")])
	var only := _list(args, "only")
	var part: PackedStringArray = String(args.get("part", "0/1")).split("/")
	for i in jobs.size():
		if i % int(part[1]) == int(part[0]) and (only.is_empty() or jobs[i][0].trim_suffix("+relics") in only):
			_report(jobs[i][0], base + Array(jobs[i][1]), jobs[i][2])
	quit()


func _report(title: String, deck: Array, relics: Array) -> void:
	var effects := RunState.merge_effects(_data["relics"], relics)
	effects["field_cards"] = _field
	var cells := PackedStringArray()
	var wins_total := 0
	var margin_total := 0.0
	for encounter in _encounters:
		var enemy: Array = RunState.army_for(_data, encounter, deck)
		var wins := 0
		for g in _games:
			var sim := BattleSim.new()
			sim.setup(_data["units"], deck, enemy, g + 1, 1.0, _regen * float(encounter.get("regen", 1.0)), effects, encounter.get("effects", {}))
			while not sim.is_finished():
				sim.step()
			wins += int(sim.winner == BattleSim.Result.PLAYER)
			margin_total += sim.army_value(0) - sim.army_value(1)
			sim.dispose()
		wins_total += wins
		cells.append("%s %3d" % [String(encounter["deck"]).left(9), roundi(100.0 * wins / _games)])
	var games := _games * _encounters.size()
	print("%-26s win=%3d%% margin=%+6.1f | %s" % [title, roundi(100.0 * wins_total / games), margin_total / games, "  ".join(cells)])


func _list(args: Dictionary, key: String) -> Array:
	return Array(String(args.get(key, "")).split(",", false))
