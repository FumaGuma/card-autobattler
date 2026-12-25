extends SceneTree
## Plays whole runs headless with a drafting bot, to check that drafting decisions matter.
## Usage: godot --headless --path . --script res://tools/run_sim.gd -- --runs=100 --policy=random
## Every run opens with the starting card pick, which cannot be skipped: the skip bot takes the first offer.
## Relics are picked at random. --relics=none plays without them; --relics=id,id starts with those and picks no others.
## --from=N starts at that run seed, so big batches can be split over several processes.
## --tower-chance=0 plays without energy towers, 1 puts one in every battle.
## Every bot but skip spends its gold in shops, on the card its policy likes best until nothing is affordable.
## Every bot takes roads and makes choices at events at random.
## --field=N changes how many cards of the deck are drawn for a battle, 0 for all.
## Policies: skip (takes no rewards), random, rarity (highest rarity offered), focus (the strongest faction, and dismisses a Swordsman after elites), favorite (always takes --card=id if offered, else rarity).

const POLICIES := ["skip", "random", "rarity", "focus"]
const Event := preload("res://sim/event.gd")
const Factions := preload("res://data/factions.gd")
const Shop := preload("res://sim/shop.gd")
const RARITY_RANK := {"common": 0, "uncommon": 1, "rare": 2}


func _init() -> void:
	var args := Args.parse()
	var runs := int(args.get("runs", "100"))
	var data := GameData.load_data()
	data["run"]["tower_chance"] = float(args.get("tower-chance", data["run"]["tower_chance"]))
	data["run"]["field_cards"] = int(args.get("field", data["run"].get("field_cards", 0)))
	var policies: Array = [args["policy"]] if args.has("policy") else POLICIES
	for policy: String in policies:
		_simulate(data, policy, runs, args.get("card", ""), args.get("relics", ""), int(args.get("from", "1")))
	quit()


func _simulate(data: Dictionary, policy: String, runs: int, favorite: String, relics: String, from: int) -> void:
	## Encounter deck -> how often it was fought and won.
	var fought := {}
	var won := {}
	var seconds := {}
	var victories := 0
	var floors_cleared := 0
	var hp_left := 0
	var faction_cards := 0
	var picks := {}
	## Relic id -> [runs that held it, how many of those were won].
	var relic_runs := {}
	for r in range(from - 1, from - 1 + runs):
		var run := RunState.new()
		run.start(data, r + 1)
		var picker := RandomNumberGenerator.new()
		picker.seed = r + 1000
		var first_card := _choose(run, policy, picker, data["units"], favorite, true)
		run.take_card(first_card)
		if not relics.is_empty() and relics != "none":
			for id in relics.split(","):
				run.take_relic(id)
		picks[first_card] = int(picks.get(first_card, 0)) + 1
		while not run.is_finished():
			var roads := run.reachable()
			run.enter(roads[picker.randi_range(0, roads.size() - 1)])
			if run.current_stop()["stop"] != "battle":
				if not run.event_due.is_empty():
					_visit_event(run, policy, picker, data["units"], favorite)
				elif policy != "skip":
					_visit_shop(run, policy, picker, data["units"], favorite, picks)
				# Some events turn into a battle.
				if not run.fight_due:
					continue
				run.fight_due = false
			var index: String = run.current_encounter()["deck"]
			var sim := BattleSim.new()
			sim.setup(data["units"], run.deck, run.enemy_deck(), run.battle_seed(), 1.0, run.enemy_regen(), run.battle_effects(), run.enemy_effects(), run.tower_config(), data["siege"])
			while not sim.is_finished():
				sim.step()
			fought[index] = int(fought.get(index, 0)) + 1
			seconds[index] = float(seconds.get(index, 0.0)) + sim.elapsed()
			if sim.winner == BattleSim.Result.PLAYER:
				won[index] = int(won.get(index, 0)) + 1
				floors_cleared += 1
			var earned := run.resolve_battle(sim.winner, sim.defeat_damage())
			sim.dispose()
			if earned:
				var choice := _choose(run, policy, picker, data["units"], favorite)
				if not choice.is_empty():
					run.take_card(choice)
					picks[choice] = int(picks.get(choice, 0)) + 1
			if run.relic_due and relics.is_empty():
				_pick_relic(run, picker)
			if run.dismissal_due and policy == "focus" and run.deck.has("swordsman"):
				run.dismiss_card("swordsman")
		faction_cards += int(Factions.count(run.deck, data["units"]).values().max())
		for id in run.relics:
			var record: Array = relic_runs.get_or_add(id, [0, 0])
			record[0] += 1
			record[1] += int(run.is_victory())
		if run.is_victory():
			victories += 1
			hp_left += run.hp

	print("policy=%-8s victory=%5.1f%%  fights won per run=%.2f  avg hp left on victory=%.1f  cards in top faction=%.1f" % [
		policy, 100.0 * victories / runs, float(floors_cleared) / runs, float(hp_left) / maxf(1.0, victories), float(faction_cards) / runs])
	for i in data["floors"].size():
		for encounter: Dictionary in data["floors"][i]["encounters"]:
			var id: String = encounter["deck"]
			var count := maxf(1.0, fought.get(id, 0))
			print("   %d. %-20s fought=%4d  won=%5.1f%%  length=%5.1fs" % [i + 1, encounter["name"], fought.get(id, 0), 100.0 * won.get(id, 0) / count, seconds.get(id, 0.0) / count])
	if not picks.is_empty():
		var ids := picks.keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return picks[a] > picks[b])
		var parts := PackedStringArray()
		for id: String in ids:
			parts.append("%s:%d" % [id, picks[id]])
		print("   picks: " + "  ".join(parts))
	for id: String in relic_runs:
		print("   relic %-18s held=%4d  victory=%5.1f%%" % [id, relic_runs[id][0], 100.0 * relic_runs[id][1] / relic_runs[id][0]])


func _visit_event(run: RunState, policy: String, picker: RandomNumberGenerator, defs: Dictionary, favorite: String) -> void:
	var options := Event.choices(run, run.event_due).filter(func(choice: Dictionary) -> bool: return Event.obstacle(run, choice).is_empty())
	Event.choose(run, options[picker.randi_range(0, options.size() - 1)])
	if not run.gift_due.is_empty():
		var fitting := Event.givable(run, run.gift_due)
		Event.give(run, fitting[picker.randi_range(0, fitting.size() - 1)])
	if run.relic_due:
		_pick_relic(run, picker)
	if run.copies_due > 0:
		run.copy_card(run.deck[picker.randi_range(0, run.deck.size() - 1)])
	if not run.card_due.is_empty():
		var offers := run.make_event_offers()
		run.card_due = ""
		if policy != "skip":
			run.take_card(_best(offers, run, policy, picker, defs, favorite))


func _visit_shop(run: RunState, policy: String, picker: RandomNumberGenerator, defs: Dictionary, favorite: String, picks: Dictionary) -> void:
	var shop: Shop = Shop.new().open(run, run.shop_due)
	while true:
		var affordable: Array[String] = []
		for id in shop.cards:
			if not id.is_empty() and shop.can_afford(shop.card_price(id)):
				affordable.append(id)
		if affordable.is_empty():
			return
		var choice := _best(affordable, run, policy, picker, defs, favorite)
		shop.buy_card(shop.cards.find(choice))
		picks[choice] = int(picks.get(choice, 0)) + 1


func _pick_relic(run: RunState, picker: RandomNumberGenerator) -> void:
	var offers := run.make_relic_offers()
	if offers.is_empty():
		run.relic_due = false
		return
	run.take_relic(offers[picker.randi_range(0, offers.size() - 1)])


func _choose(run: RunState, policy: String, picker: RandomNumberGenerator, defs: Dictionary, favorite: String, must_take := false) -> String:
	var offers := run.make_offers()
	if offers.is_empty():
		return ""
	if policy == "skip":
		return offers[0] if must_take else ""
	return _best(offers, run, policy, picker, defs, favorite)


func _best(offers: Array[String], run: RunState, policy: String, picker: RandomNumberGenerator, defs: Dictionary, favorite: String) -> String:
	if policy == "random":
		return offers[picker.randi_range(0, offers.size() - 1)]
	if policy == "favorite" and offers.has(favorite):
		return favorite
	var leading: Array[String] = []
	if policy == "focus":
		leading = run.leading_factions()
	var best := ""
	var best_score := -1
	for id in offers:
		var score: int = RARITY_RANK[defs[id]["rarity"]]
		if Factions.of(defs[id]).any(func(faction: String) -> bool: return leading.has(faction)):
			score += 10
		if score > best_score:
			best = id
			best_score = score
	return best
