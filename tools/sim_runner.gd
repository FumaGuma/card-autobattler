extends SceneTree
## Headless balance runner for one matchup.
## Usage: godot --headless --path . --script res://tools/sim_runner.gd -- --games=500 --player=player_starter --enemy=orc_scouts --enemy-regen=1.2 --set="archer.range=150;orc_grunt.hp=90"
## --player-cards=id,id adds cards to the player deck for "what if I drafted X" checks.
## --relics=id,id gives the player relics. --tower=1 puts an energy tower in the middle.

var _enemy_regen := 1.0
var _relics := {}
var _enemy_effects := {}
var _tower := {}


func _init() -> void:
	var args := Args.parse()
	var games := int(args.get("games", "200"))
	var data := GameData.load_data()
	_apply_overrides(data["units"], args.get("set", ""))
	if args.get("tower", "0") == "1":
		_tower = data["energy_tower"]
	var player_deck: Array = data["decks"][args.get("player", "player_starter")].duplicate()
	for id in String(args.get("player-cards", "")).split(",", false):
		player_deck.append(id)
	var enemy_deck: Array = data["decks"][args.get("enemy", "orc_scouts")]
	for stage: Dictionary in data["floors"]:
		for encounter: Dictionary in stage["encounters"]:
			if encounter["deck"] == args.get("enemy", ""):
				enemy_deck = RunState.army_for(data, encounter, player_deck)
				_enemy_effects = RunState.encounter_effects(encounter.merged({"might": stage.get("might", 0.0)}))
	_enemy_regen = float(args.get("enemy-regen", "1.0"))

	_relics = RunState.merge_effects(data["relics"], String(args.get("relics", "")).split(",", false))

	var wins := [0, 0, 0]
	var leftover := [0.0, 0.0]
	var total_time := 0.0
	var timeouts := 0
	var totals := {}
	for i in games:
		var sim := _run(data, player_deck, enemy_deck, i + 1)
		wins[sim.winner] += 1
		if sim.winner < 2:
			leftover[sim.winner] += sim.army_value(sim.winner)
		if sim.elapsed() >= BattleSim.TIME_LIMIT:
			timeouts += 1
		total_time += sim.elapsed()
		_accumulate(totals, sim.stats)
		sim.dispose()

	print("games=%d  player=%.1f%%  enemy=%.1f%%  draw=%.1f%%  avg_length=%.1fs  timeouts=%d" % [
		games,
		100.0 * wins[0] / games,
		100.0 * wins[1] / games,
		100.0 * wins[2] / games,
		total_time / games,
		timeouts,
	])
	print("avg leftover value when winning: player=%.1f  enemy=%.1f" % [
		leftover[0] / maxf(1.0, wins[0]),
		leftover[1] / maxf(1.0, wins[1]),
	])
	_print_unit_table(totals, data["units"])

	var first := _fingerprint(_run(data, player_deck, enemy_deck, 12345))
	var second := _fingerprint(_run(data, player_deck, enemy_deck, 12345))
	print("determinism: %s (%s)" % ["ok" if first == second else "MISMATCH", first])
	quit()


func _run(data: Dictionary, player_deck: Array, enemy_deck: Array, seed_value: int) -> BattleSim:
	var sim := BattleSim.new()
	sim.setup(data["units"], player_deck, enemy_deck, seed_value, 1.0, _enemy_regen, _relics, _enemy_effects, _tower)
	while not sim.is_finished():
		sim.step()
	return sim


## "archer.range=150;orc_grunt.hp=90" -> patches unit defs in memory. Numbers stay numbers.
func _apply_overrides(units: Dictionary, spec: String) -> void:
	for entry in spec.split(";", false):
		var key_value := entry.split("=", true, 1)
		var path := key_value[0].split(".")
		var unit: Dictionary = units[path[0]]
		var value: Variant = key_value[1]
		if key_value[1].is_valid_float():
			value = key_value[1].to_float()
		unit[path[1]] = value
		print("override %s.%s = %s" % [path[0], path[1], value])


func _accumulate(totals: Dictionary, stats: Dictionary) -> void:
	for id: String in stats:
		if not totals.has(id):
			totals[id] = {}
		var src: Dictionary = stats[id]
		var dst: Dictionary = totals[id]
		for key: String in src:
			dst[key] = dst.get(key, 0.0) + src[key]


func _print_unit_table(totals: Dictionary, defs: Dictionary) -> void:
	print("%-14s %5s %9s %9s %9s %8s %8s" % ["unit", "cost", "deployed", "dmg/unit", "heal/unit", "per cost", "survive"])
	# Relic damage has no unit or cost of its own, so it stays out of this table.
	var ids := totals.keys().filter(func(id: String) -> bool: return defs.has(id))
	ids.sort()
	for id: String in ids:
		var t: Dictionary = totals[id]
		var deployed: float = maxf(1.0, t["deployed"])
		var cost: float = maxf(1.0, float(defs[id].get("cost", 0)))
		var dmg: float = t["damage"] / deployed
		var heal: float = t["healing"] / deployed
		print("%-14s %5d %9d %9.1f %9.1f %8.1f %7.0f%%" % [
			id, int(defs[id].get("cost", 0)), int(t["deployed"]), dmg, heal, (dmg + heal) / cost,
			100.0 * (1.0 - t["deaths"] / deployed),
		])


func _fingerprint(sim: BattleSim) -> String:
	return "winner=%d tick=%d value=%d/%d" % [sim.winner, sim.tick, sim.army_value(0), sim.army_value(1)]
