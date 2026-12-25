extends SceneTree
## Checks the shop's rules: prices, sold shelves, rerolls, card removal, themed stock and the gold from battles.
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
	_check("only the elite can hold a relic, about half the time", with_relic > 70 and with_relic < 130)
	data["run"]["card_after_win"] = false
	_check("the free card can be switched off", not run.resolve_battle(BattleSim.Result.PLAYER, 0) and run.shop_due == "general")
	print("All shop checks passed" if _failed == 0 else "%d shop checks failed" % _failed)
	quit(mini(_failed, 1))


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok    " if ok else "FAILED", what])
	if not ok:
		_failed += 1
