extends RefCounted
## One visit to a shop: what is on the shelves, what it costs, and buying it. No UI, so tools can shop too.
## data/shops.json describes each kind of shop, so a themed one only needs an entry there.

const Factions := preload("res://data/factions.gd")

var run: RunState
var kind: Dictionary = {}
## Card and relic ids for sale. "" marks one that was bought.
var cards: Array[String] = []
var relics: Array[String] = []
var rerolls := 0
var _prices: Dictionary = {}


func open(p_run: RunState, kind_id: String) -> RefCounted:
	run = p_run
	kind = run.data["shops"]["kinds"][kind_id]
	_prices = run.data["shops"]["prices"]
	_restock()
	return self


func card_price(id: String) -> int:
	return int(_prices[run.data["units"][id]["rarity"]])


func relic_price() -> int:
	return int(_prices["relic"])


## Goes up with every reroll of this visit.
func reroll_price() -> int:
	return int(_prices["reroll"]) + int(_prices["reroll_step"]) * rerolls


## Goes up with every card a shop has removed in this run.
func dismiss_price() -> int:
	return int(_prices["dismiss"]) + int(_prices["dismiss_step"]) * run.dismissals_bought


func can_afford(price: int) -> bool:
	return run.gold >= price


func can_dismiss() -> bool:
	return run.deck.size() > 1 and can_afford(dismiss_price())


## The buying functions return false, and change nothing, when it is sold out or too expensive.
func buy_card(index: int) -> bool:
	var id := cards[index]
	if id.is_empty() or not _pay(card_price(id)):
		return false
	run.take_card(id)
	cards[index] = ""
	return true


func buy_relic(index: int) -> bool:
	var id := relics[index]
	if id.is_empty() or not _pay(relic_price()):
		return false
	run.relics.append(id)
	relics[index] = ""
	return true


## Fills every shelf anew, sold ones too.
func reroll() -> bool:
	if not _pay(reroll_price()):
		return false
	rerolls += 1
	_restock()
	return true


func dismiss(id: String) -> bool:
	if not can_dismiss() or not run.deck.has(id):
		return false
	_pay(dismiss_price())
	run.dismissals_bought += 1
	run.dismiss_card(id)
	return true


func _pay(price: int) -> bool:
	if not can_afford(price):
		return false
	run.gold -= price
	return true


## What was on the shelves before only comes back when there is nothing else.
func _restock() -> void:
	var old_cards := cards
	cards = []
	var weights := run.with_pity(kind["weights"])
	var leading := run.leading_factions()
	for slot: String in kind["slots"]:
		var fits := run.fits_slot.bind(slot, leading)
		var id := run.draw_card(weights, cards + old_cards, fits, _stocks)
		if id.is_empty():
			id = run.draw_card(weights, cards, fits, _stocks)
		if not id.is_empty():
			cards.append(id)
	if not cards.is_empty():
		run.note_offers(cards)

	var old_relics := relics
	relics = run.draw_relics(int(kind["relics"]), old_relics)
	relics.append_array(run.draw_relics(int(kind["relics"]) - relics.size(), relics))


## Whether this kind of shop ever sells a card. Rarities without a weight are never sold, and "factions"
## limits it to cards of those factions, "theme" to ranged units or to those that summon.
func _stocks(id: String) -> bool:
	var def: Dictionary = run.data["units"][id]
	if float(kind["weights"].get(def["rarity"], 0.0)) <= 0.0:
		return false
	match kind.get("theme", ""):
		"ranged":
			if CardText.is_melee(def) or (not def.has("heal") and float(def["damage"]) <= 0.0):
				return false
		"summons":
			if CardText.summon_ids(def).is_empty():
				return false
	return not kind.has("factions") or Factions.of(def).any(func(faction: String) -> bool: return kind["factions"].has(faction))
