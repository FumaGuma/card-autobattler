extends SceneTree
## Checks the shop's rules: prices, sold shelves, rerolls, card removal, themed stock, and what battles pay.
## godot --headless --path . --script res://tools/shop_check.gd

const Factions := preload("res://data/factions.gd")
const Shop := preload("res://sim/shop.gd")

var _failed := 0


func _init() -> void:
	var data := GameData.load_data()
	data["shops"]["kinds"]["test_coven"] = {"name": "Test", "slots": ["wild", "wild", "wild"], "weights": {"common": 1, "uncommon": 1}, "factions": ["coven"], "relics": 0}
	var units: Dictionary = data["units"]
	var run := RunState.new()
	run.start(data, 1)
	_check("a run starts with gold", run.gold == 20)

	run.gold = 0
	var shop: Shop = Shop.new().open(run, "general")
	_check("the shop has five cards and two relics", shop.cards.size() == 5 and shop.relics.size() == 2)
	var deck_size := run.deck.size()
	_check("nothing sells without gold", not shop.buy_card(0) and not shop.buy_relic(0) and not shop.reroll() and not shop.dismiss(run.deck[0]) and run.gold == 0 and run.deck.size() == deck_size)

	run.gold = 1000
	var id := shop.cards[0]
	_check("a card costs its price and joins the deck", shop.buy_card(0) and run.gold == 1000 - shop.card_price(id) and run.deck[-1] == id)
	_check("and is then sold out", not shop.buy_card(0))
	var relic := shop.relics[1]
	_check("a relic joins the run", shop.buy_relic(1) and run.relics == [relic])
	var before := shop.cards.duplicate()
	_check("a reroll fills every shelf with other cards", shop.reroll() and shop.cards.size() == 5 and shop.relics.size() == 2 and not shop.cards.any(func(card: String) -> bool: return before.has(card)))
	_check("never with a relic the run holds", not shop.relics.has(relic))
	_check("and the next one costs more", shop.reroll_price() == 20)
	deck_size = run.deck.size()
	_check("removing a card works, and the next one costs more", shop.dismiss(run.deck[0]) and run.deck.size() == deck_size - 1 and shop.dismiss_price() == 60)
	_check("rerolls are cheap again in the next shop", Shop.new().open(run, "general").reroll_price() == 10)

	var only_theme := true
	for i in 50:
		var themed: Shop = Shop.new().open(run, "test_coven")
		only_theme = only_theme and themed.cards.size() == 3
		for card in themed.cards:
			only_theme = only_theme and Factions.of(units[card]).has("coven") and units[card]["rarity"] != "rare"
	_check("a themed shop sells only its theme", only_theme)

	run = RunState.new()
	run.start(data, 2)
	run.route[0]["card"] = true
	var earned := run.resolve_battle(BattleSim.Result.PLAYER, 0)
	_check("a win pays, earns a card and leads to a shop", earned and run.gold == 60 and run.shop_due == "general")
	run.resolve_battle(BattleSim.Result.ENEMY, 1)
	_check("a loss pays a little, and floor 2 has no shop", run.gold == 70 and run.shop_due.is_empty())
	var with_relic := 0
	for i in 200:
		var other := RunState.new()
		other.start(data, i)
		var holds := other.route.map(func(encounter: Dictionary) -> bool: return encounter["relic"])
		with_relic += int(holds[3])
		holds.remove_at(3)
		if holds.has(true):
			with_relic = -1000
	_check("the elite always holds a relic, and nothing else does", with_relic == 200)
	run = RunState.new()
	run.start(data, 4)
	_check("the first relic is a choice of three", run.make_relic_offers().size() == 3)
	run.floor_index = 3
	run.resolve_battle(BattleSim.Result.PLAYER, 0)
	_check("and an elite's is a single one", run.relic_due and run.make_relic_offers().size() == 1)

	var card_floors := [0, 0, 0, 0, 0, 0]
	for i in 200:
		var other := RunState.new()
		other.start(data, i)
		for floor_number in 6:
			card_floors[floor_number] += int(other.route[floor_number]["card"])
	_check("floors 2 and 4 always bring a card, 1, 3 and 5 sometimes, the boss never", card_floors[1] == 200 and card_floors[3] == 200 and card_floors[5] == 0 and [0, 2, 4].all(func(i: int) -> bool: return card_floors[i] > 35 and card_floors[i] < 85))
	var on_theme := true
	var enough := true
	for stage in 5:
		for encounter: Dictionary in data["floors"][stage]["encounters"]:
			for i in 10:
				var other := RunState.new()
				other.start(data, i)
				other.relics.append("recruiters_ledger")
				other.jump_to(encounter["deck"])
				other.route[stage]["card"] = true
				other.resolve_battle(BattleSim.Result.PLAYER, 0)
				var offers := other.make_offers()
				enough = enough and offers.size() == 4
				on_theme = on_theme and offers.all(func(card: String) -> bool: return other.is_loot(card, encounter["loot"]))
	_check("every fight's cards fit its theme", on_theme)
	_check("and there are enough of them, even for the Recruiter's Ledger", enough)
	run = RunState.new()
	run.start(data, 3)
	run.route[0]["card"] = false
	_check("a fight without a card still pays", not run.resolve_battle(BattleSim.Result.PLAYER, 0) and run.last_gold == 40)
	print("All shop checks passed" if _failed == 0 else "%d shop checks failed" % _failed)
	quit(mini(_failed, 1))


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok    " if ok else "FAILED", what])
	if not ok:
		_failed += 1
