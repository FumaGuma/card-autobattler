class_name RunState
extends RefCounted
## Roguelike run progress: deck, relics, HP, floor and rewards. No UI, so tools can drive whole runs headless.

const Factions := preload("res://data/factions.gd")

const RARITY_ORDER := ["common", "uncommon", "rare"]
const RARITY_WEIGHTS := {"common": 60.0, "uncommon": 30.0, "rare": 10.0}
const RARE_PITY_STEP := 5.0
const OFFER_SIZE := 3
const RELIC_OFFER_SIZE := 3
const SKIP_HEAL := 5
const REROLL_COST := 2
## What each offer of a pick is for. A bigger pick adds wild ones.
const OFFER_SLOTS := ["faction", "flexible", "wild"]
const DRAW_DAMAGE := 3

var data: Dictionary = {}
## The battles of this run, one per floor, drawn from data["floors"].
var route: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var seed_value := 0
var deck: Array[String] = []
var relics: Array[String] = []
## True while a relic pick is waiting: at the start of a run and after winning an encounter marked "relic".
var relic_due := false
## True while the player may send a card away: after beating an elite.
var dismissal_due := false
## The slot each current offer was drawn for, "" on the first pick of a run.
var offer_slots: Array[String] = []
var hp := 0
var max_hp := 0
var floor_index := 0
var defeated := false
## Damage taken in the most recent battle, 0 after a win.
var last_damage := 0
var _rare_pity := 0.0
var _pity_before_pick := 0.0
var _offers: Array[String] = []
var _rerolled := false
var _reward_min_rarity := "common"


func start(p_data: Dictionary, p_seed: int) -> void:
	data = p_data
	seed_value = p_seed
	rng.seed = p_seed
	var config: Dictionary = data["run"]
	max_hp = int(config["start_hp"])
	hp = max_hp
	for id in data["decks"][config["start_deck"]]:
		deck.append(String(id))
	relic_due = true
	_draw_route()


## Picks one encounter per floor. Uses its own randomness, so more encounters don't change which cards a seed offers.
func _draw_route() -> void:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash("route:%d" % seed_value)
	route.clear()
	for stage: Dictionary in data["floors"]:
		var options: Array = stage["encounters"]
		route.append(_with_stage(options[picker.randi_range(0, options.size() - 1)], stage))


## An encounter together with its floor's kind and relic reward.
static func _with_stage(encounter: Dictionary, stage: Dictionary) -> Dictionary:
	var out := encounter.duplicate()
	out["kind"] = stage.get("kind", "normal")
	out["relic"] = stage.get("relic", false)
	return out


## Puts an encounter on its floor and moves the run there, for trying it out. Returns false if there is none by that name.
func jump_to(deck_name: String) -> bool:
	for i in data["floors"].size():
		for encounter: Dictionary in data["floors"][i]["encounters"]:
			if encounter["deck"] == deck_name:
				route[i] = _with_stage(encounter, data["floors"][i])
				floor_index = i
				return true
	return false


func encounters() -> Array:
	return route


func floor_count() -> int:
	return encounters().size()


func current_encounter() -> Dictionary:
	return encounters()[floor_index]


func enemy_deck() -> Array:
	return army_for(data, current_encounter(), deck)


## The cards an encounter fields. One with "copies" also takes your most expensive cards, one of each.
static func army_for(p_data: Dictionary, encounter: Dictionary, player_deck: Array) -> Array:
	var army: Array = p_data["decks"][encounter["deck"]].duplicate()
	var best: Array = []
	for id in player_deck:
		if not best.has(id):
			best.append(id)
	var units: Dictionary = p_data["units"]
	best.sort_custom(func(a: String, b: String) -> bool:
		return a < b if units[a]["cost"] == units[b]["cost"] else units[a]["cost"] > units[b]["cost"])
	army.append_array(best.slice(0, int(encounter.get("copies", 0))))
	return army


## Effects the enemy side fights with, under the same keys as relic effects.
func enemy_effects() -> Dictionary:
	return current_encounter().get("effects", {})


func enemy_regen() -> float:
	return float(current_encounter().get("regen", 1.0))


func battle_seed() -> int:
	return hash("%d:%d" % [seed_value, floor_index])


func is_finished() -> bool:
	return defeated or floor_index >= floor_count()


func is_victory() -> bool:
	return not defeated and floor_index >= floor_count()


func reward_min_rarity() -> String:
	return _reward_min_rarity


## Applies a battle outcome and advances the floor. Returns true when the player earned a card reward.
func resolve_battle(winner: int, enemy_value: int) -> bool:
	var kind: String = current_encounter().get("kind", "normal")
	var guards_relic: bool = current_encounter().get("relic", false)
	last_damage = 0
	if winner == BattleSim.Result.ENEMY:
		last_damage = maxi(1, enemy_value)
	elif winner == BattleSim.Result.DRAW:
		last_damage = DRAW_DAMAGE
	hp -= last_damage
	if hp <= 0:
		hp = 0
		defeated = true
	if kind == "boss" and winner != BattleSim.Result.PLAYER:
		defeated = true
	floor_index += 1
	_reward_min_rarity = "uncommon" if kind == "elite" else "common"
	var earned := winner == BattleSim.Result.PLAYER and not is_finished()
	relic_due = earned and guards_relic
	dismissal_due = earned and kind == "elite" and deck.size() > 1
	return earned


## Cards for a new pick. The first pick of a run shows three different factions. After that one offer comes
## from the deck's strongest faction, one is flexible (neutral or a bridge card) and one is wild (any faction).
func make_offers() -> Array[String]:
	_rerolled = false
	_pity_before_pick = _rare_pity
	_offers = _roll_offers([])
	return _offers


func can_reroll() -> bool:
	return not _rerolled and hp > REROLL_COST


## Pays HP to replace the current offers with other cards, once per pick.
func reroll_offers() -> Array[String]:
	hp -= REROLL_COST
	_rerolled = true
	_rare_pity = _pity_before_pick
	_offers = _roll_offers(_offers)
	return _offers


func _roll_offers(exclude: Array[String]) -> Array[String]:
	var offers: Array[String] = []
	var taken := exclude.duplicate()
	var got_rare := false
	var effects := relic_effects()
	var sure_rare := effects.has("draft_size")
	var leading := leading_factions()
	var first_pick := floor_index == 0 and added_cards().is_empty()
	offer_slots.clear()
	for i in int(effects.get("draft_size", OFFER_SIZE)):
		var slot: String = OFFER_SLOTS[mini(i, OFFER_SLOTS.size() - 1)]
		var fits := _fits_slot.bind(slot, leading)
		if first_pick:
			slot = ""
			fits = _brings_new_faction.bind(Factions.count(offers, data["units"]))
		var must_be_rare := sure_rare and i == 0
		var id := _draw_card("rare" if must_be_rare else _roll_rarity(), taken, fits, must_be_rare)
		if id.is_empty():
			break
		if not first_pick and not fits.call(id):
			slot = "wild"
		offers.append(id)
		taken.append(id)
		offer_slots.append(slot)
		got_rare = got_rare or data["units"][id]["rarity"] == "rare"
	_rare_pity = 0.0 if got_rare else _rare_pity + RARE_PITY_STEP
	return offers


## A random card for one offer. Small factions lack some rarities, so another rarity that still fits comes
## next, unless `keep_rarity` puts the rarity first. "" when every card is taken.
func _draw_card(rarity: String, taken: Array[String], fits: Callable, keep_rarity: bool) -> String:
	var anything := func(_id: String) -> bool: return true
	var tries: Array = [[rarity, fits]]
	if keep_rarity:
		tries.append([rarity, anything])
	for other: String in RARITY_ORDER.slice(RARITY_ORDER.find(_reward_min_rarity)):
		tries.append([other, fits])
	tries.append_array([[rarity, anything], ["", anything]])
	for attempt: Array in tries:
		var pool := _pool(attempt[0], taken, attempt[1])
		if not pool.is_empty():
			return pool[rng.randi_range(0, pool.size() - 1)]
	return ""


func _fits_slot(id: String, slot: String, leading: Array[String]) -> bool:
	var factions := Factions.of(data["units"][id])
	match slot:
		"faction":
			if leading.is_empty():
				return not factions.is_empty()
			return factions.any(func(faction: String) -> bool: return leading.has(faction))
		"flexible":
			return factions.size() != 1
	return not factions.is_empty()


func _brings_new_faction(id: String, shown: Dictionary) -> bool:
	var factions := Factions.of(data["units"][id])
	return not factions.is_empty() and not factions.any(func(faction: String) -> bool: return shown.has(faction))


## The deck without the starter cards, oldest first.
func added_cards() -> Array[String]:
	var starters: Array = data["decks"][data["run"]["start_deck"]].duplicate()
	var out: Array[String] = []
	for id in deck:
		if starters.has(id):
			starters.erase(id)
		else:
			out.append(id)
	return out


## The faction with the most cards among those added during the run. On a tie, the one picked for last leads,
## so a deck can change course. More than one only when the last pick was a bridge between them.
func leading_factions() -> Array[String]:
	var added := added_cards()
	var counts := Factions.count(added, data["units"])
	var leading: Array[String] = []
	if counts.is_empty():
		return leading
	var most: int = counts.values().max()
	for i in range(added.size() - 1, -1, -1):
		for faction: String in Factions.of(data["units"][added[i]]):
			if counts[faction] == most:
				leading.append(faction)
		if not leading.is_empty():
			break
	return leading


## Sends one copy of a card away for good.
func dismiss_card(id: String) -> void:
	deck.erase(id)
	dismissal_due = false


func keep_all_cards() -> void:
	dismissal_due = false


func take_card(id: String) -> void:
	for i in int(relic_effects().get("draft_copies", 1)):
		deck.append(id)


## Up to three relics the run doesn't have yet.
func make_relic_offers() -> Array[String]:
	var pool: Array[String] = []
	for id: String in data["relics"]:
		if not relics.has(id):
			pool.append(id)
	var offers: Array[String] = []
	while offers.size() < RELIC_OFFER_SIZE and not pool.is_empty():
		offers.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return offers


func take_relic(id: String) -> void:
	relics.append(id)
	relic_due = false


## The effects of every relic held, in one dictionary. Each relic uses effect keys of its own.
func relic_effects() -> Dictionary:
	return merge_effects(data["relics"], relics)


static func merge_effects(relic_defs: Dictionary, ids: Array) -> Dictionary:
	var effects := {}
	for id in ids:
		effects.merge(relic_defs[id]["effect"])
	return effects


func skip_reward() -> void:
	hp = mini(max_hp, hp + SKIP_HEAL)


func _roll_rarity() -> String:
	var weights := {}
	var total := 0.0
	for i in range(RARITY_ORDER.find(_reward_min_rarity), RARITY_ORDER.size()):
		var rarity: String = RARITY_ORDER[i]
		var weight: float = RARITY_WEIGHTS[rarity]
		if rarity == "rare":
			weight += _rare_pity
		weights[rarity] = weight
		total += weight
	var roll := rng.randf() * total
	for rarity: String in weights:
		roll -= weights[rarity]
		if roll <= 0.0:
			return rarity
	return RARITY_ORDER[-1]


## Draftable card ids of a rarity ("" = any rarity) that pass `fits`, excluding ones already offered.
func _pool(rarity: String, exclude: Array[String], fits: Callable) -> Array[String]:
	var out: Array[String] = []
	for id: String in data["units"]:
		var card_rarity: String = data["units"][id].get("rarity", "")
		if card_rarity.is_empty() or exclude.has(id) or not fits.call(id):
			continue
		if rarity.is_empty() or card_rarity == rarity:
			out.append(id)
	return out
