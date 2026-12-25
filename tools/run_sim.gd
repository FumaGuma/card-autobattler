extends SceneTree
## Plays whole runs headless with a drafting bot, to check that drafting decisions matter.
## Usage: godot --headless --path . --script res://tools/run_sim.gd -- --runs=100 --policy=random
## Every run opens with the starting card pick, which cannot be skipped: the skip bot takes the first offer.
## Policies: skip (takes no rewards), random, rarity (highest rarity offered), favorite (always takes --card=id if offered, else rarity).

const POLICIES := ["skip", "random", "rarity"]
const RARITY_RANK := {"common": 0, "uncommon": 1, "rare": 2}


func _init() -> void:
	var args := Args.parse()
	var runs := int(args.get("runs", "100"))
	var data := GameData.load_data()
	var policies: Array = [args["policy"]] if args.has("policy") else POLICIES
	for policy: String in policies:
		_simulate(data, policy, runs, args.get("card", ""))
	quit()


func _simulate(data: Dictionary, policy: String, runs: int, favorite: String) -> void:
	var floors: Array = data["encounters"]
	var fought: Array[int] = []
	var won: Array[int] = []
	fought.resize(floors.size())
	won.resize(floors.size())
	var victories := 0
	var floors_cleared := 0
	var hp_left := 0
	var picks := {}
	for r in runs:
		var run := RunState.new()
		run.start(data, r + 1)
		var picker := RandomNumberGenerator.new()
		picker.seed = r + 1000
		var first_card := _choose(run, policy, picker, data["units"], favorite, true)
		run.take_card(first_card)
		picks[first_card] = int(picks.get(first_card, 0)) + 1
		while not run.is_finished():
			var index := run.floor_index
			var sim := BattleSim.new()
			sim.setup(data["units"], run.deck, run.enemy_deck(), run.battle_seed(), 1.0, run.enemy_regen())
			while not sim.is_finished():
				sim.step()
			fought[index] += 1
			if sim.winner == BattleSim.Result.PLAYER:
				won[index] += 1
				floors_cleared += 1
			var earned := run.resolve_battle(sim.winner, sim.army_value(1))
			sim.dispose()
			if earned:
				var choice := _choose(run, policy, picker, data["units"], favorite)
				if choice.is_empty():
					run.skip_reward()
				else:
					run.take_card(choice)
					picks[choice] = int(picks.get(choice, 0)) + 1
		if run.is_victory():
			victories += 1
			hp_left += run.hp

	print("policy=%-8s victory=%5.1f%%  fights won per run=%.2f  avg hp left on victory=%.1f" % [
		policy, 100.0 * victories / runs, float(floors_cleared) / runs, float(hp_left) / maxf(1.0, victories)])
	for i in floors.size():
		print("   %d. %-14s fought=%4d  won=%5.1f%%" % [i + 1, floors[i]["name"], fought[i], 100.0 * won[i] / maxf(1.0, fought[i])])
	if not picks.is_empty():
		var ids := picks.keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return picks[a] > picks[b])
		var parts := PackedStringArray()
		for id: String in ids:
			parts.append("%s:%d" % [id, picks[id]])
		print("   picks: " + "  ".join(parts))


func _choose(run: RunState, policy: String, picker: RandomNumberGenerator, defs: Dictionary, favorite: String, must_take := false) -> String:
	var offers := run.make_offers()
	if offers.is_empty():
		return ""
	if policy == "skip":
		return offers[0] if must_take else ""
	if policy == "random":
		return offers[picker.randi_range(0, offers.size() - 1)]
	if policy == "favorite" and offers.has(favorite):
		return favorite
	var best := offers[0]
	for id in offers:
		if RARITY_RANK[defs[id]["rarity"]] > RARITY_RANK[defs[best]["rarity"]]:
			best = id
	return best
