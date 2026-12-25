class_name RunState
extends RefCounted
## Roguelike run progress: deck, relics, HP, floor and rewards. No UI, so tools can drive whole runs headless.

const Factions := preload("res://data/factions.gd")

const RARITY_ORDER := ["common", "uncommon", "rare"]
const RARITY_WEIGHTS := {"common": 60.0, "uncommon": 30.0, "rare": 10.0}
const RARE_PITY_STEP := 5.0
const OFFER_SIZE := 3
const RELIC_OFFER_SIZE := 3
const DRAW_DAMAGE := 3

var data: Dictionary = {}
## The battles of this run, one per floor, drawn from data["floors"].
var route: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var seed_value := 0
var deck: Array[String] = []
var relics: Array[String] = []
## True while a relic is waiting: at the start of a run and after winning an encounter that holds one.
var relic_due := false
## True while the player may send a card away: after beating an elite.
var dismissal_due := false
## The kind of shop waiting before the next battle, "" for none. Floors marked "shop" have one, won or lost.
var shop_due := ""
var gold := 0
## Gold from the most recent battle.
var last_gold := 0
## Cards that shops have removed in this run, which makes the next one pricier.
var dismissals_bought := 0
## The theme of the cards the last battle earned, a key of data["loot"]. "" when it earned none.
var loot_due := ""
var hp := 0
var max_hp := 0
var floor_index := 0
var defeated := false
## Damage taken in the most recent battle, 0 after a win.
var last_damage := 0
var _rare_pity := 0.0
var _reward_min_rarity := "common"


func start(p_data: Dictionary, p_seed: int) -> void:
	data = p_data
	seed_value = p_seed
	rng.seed = p_seed
	var config: Dictionary = data["run"]
	max_hp = int(config["start_hp"])
	hp = max_hp
	gold = int(data["shops"]["gold"]["start"])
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
	# Drawn separately, so towers don't change which battles a seed brings.
	picker.seed = hash("towers:%d" % seed_value)
	for encounter in route:
		encounter["tower"] = picker.randf() < float(data["run"]["tower_chance"])
	picker.seed = hash("relics:%d" % seed_value)
	for i in route.size():
		route[i]["relic"] = picker.randf() < float(data["floors"][i].get("relic_chance", 0.0))
	picker.seed = hash("cards:%d" % seed_value)
	for i in route.size():
		route[i]["card"] = picker.randf() < float(data["floors"][i].get("card_chance", 0.0))


## An encounter together with its floor's kind and shop.
static func _with_stage(encounter: Dictionary, stage: Dictionary) -> Dictionary:
	var out := encounter.duplicate()
	out["kind"] = stage.get("kind", "normal")
	out["shop"] = stage.get("shop", "")
	return out


## Puts an encounter on its floor and moves the run there, for trying it out. Returns false if there is none by that name.
func jump_to(deck_name: String) -> bool:
	for i in data["floors"].size():
		for encounter: Dictionary in data["floors"][i]["encounters"]:
			if encounter["deck"] == deck_name:
				var before := route[i]
				route[i] = _with_stage(encounter, data["floors"][i])
				for rolled: String in ["tower", "relic", "card"]:
					route[i][rolled] = before[rolled]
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


## The numbers of the energy tower in the current battle, or empty when it has none.
func tower_config() -> Dictionary:
	return data["energy_tower"] if current_encounter()["tower"] else {}


func enemy_regen() -> float:
	return float(current_encounter().get("regen", 1.0))


func battle_seed() -> int:
	return hash("%d:%d" % [seed_value, floor_index])


func is_finished() -> bool:
	return defeated or floor_index >= floor_count()


func is_victory() -> bool:
	return not defeated and floor_index >= floor_count()


## The theme name of the cards a battle offers, or "" when it offers none.
func loot_name(encounter: Dictionary) -> String:
	return data["loot"][encounter["loot"]]["name"] if encounter["card"] else ""


## What winning a battle brings, for the map. "" for the boss, after which nothing is left to spend it on.
func reward_text(encounter: Dictionary) -> String:
	if encounter["kind"] == "boss":
		return ""
	var parts := PackedStringArray(["%d gold" % int(data["shops"]["gold"][encounter["kind"]])])
	if encounter["card"]:
		parts.append("a pick of %s cards" % loot_name(encounter))
	if encounter["relic"]:
		parts.append("a random relic")
	if parts.size() == 1:
		return parts[0]
	return ", ".join(parts.slice(0, -1)) + " and " + parts[-1]


func reward_min_rarity() -> String:
	return _reward_min_rarity


## Applies a battle outcome, pays its gold and advances the floor. Returns true when the player earned a card reward.
func resolve_battle(winner: int, enemy_value: int) -> bool:
	var kind: String = current_encounter().get("kind", "normal")
	var guards_relic: bool = current_encounter()["relic"]
	var shop: String = current_encounter()["shop"]
	var loot: String = current_encounter()["loot"] if current_encounter()["card"] else ""
	last_damage = 0
	if winner == BattleSim.Result.ENEMY:
		last_damage = maxi(1, enemy_value)
	elif winner == BattleSim.Result.DRAW:
		last_damage = DRAW_DAMAGE
	hp -= last_damage
	last_gold = int(data["shops"]["gold"][kind if winner == BattleSim.Result.PLAYER else "loss"])
	gold += last_gold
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
	shop_due = "" if is_finished() else shop
	loot_due = loot if earned else ""
	return not loot_due.is_empty()


## Cards for a new pick: from the theme of the battle just won, or three different factions on the first pick
## of a run. An elite's are uncommon or better, as far as its theme has them.
func make_offers() -> Array[String]:
	var offers: Array[String] = []
	var weights := {}
	for rarity: String in RARITY_ORDER.slice(RARITY_ORDER.find(_reward_min_rarity)):
		weights[rarity] = RARITY_WEIGHTS[rarity]
	weights = with_pity(weights)
	for i in int(relic_effects().get("draft_size", OFFER_SIZE)):
		var id := ""
		if loot_due.is_empty():
			id = draw_card(weights, offers, _brings_new_faction.bind(Factions.count(offers, data["units"])))
		else:
			var in_theme := is_loot.bind(loot_due)
			id = draw_card(weights, offers, in_theme, in_theme)
		if id.is_empty():
			break
		offers.append(id)
	note_offers(offers)
	return offers


## Whether a card belongs to a theme from data["loot"], which lists "cards", "factions" or both.
func is_loot(id: String, theme: String) -> bool:
	var loot: Dictionary = data["loot"][theme]
	return loot.get("cards", []).has(id) or Factions.of(data["units"][id]).any(func(faction: String) -> bool: return loot.get("factions", []).has(faction))


## Rarity weights with the rare chance that has built up since the last rare on offer.
func with_pity(weights: Dictionary) -> Dictionary:
	var out := weights.duplicate()
	if float(out.get("rare", 0.0)) > 0.0:
		out["rare"] += _rare_pity
	return out


## Call with every new set of cards on offer, to keep count of how long rares have stayed away.
func note_offers(offers: Array[String]) -> void:
	var got_rare := offers.any(func(id: String) -> bool: return data["units"][id]["rarity"] == "rare")
	_rare_pity = 0.0 if got_rare else _rare_pity + RARE_PITY_STEP


## A random card for one offer. Small factions lack some rarities, so another rarity that still fits comes
## next. Only cards that pass `allowed` are ever drawn. "" when all of them are taken.
func draw_card(weights: Dictionary, taken: Array[String], fits: Callable, allowed := Callable()) -> String:
	var rarity := _roll_rarity(weights)
	var anything := func(id: String) -> bool: return not allowed.is_valid() or allowed.call(id)
	var fitting := func(id: String) -> bool: return anything.call(id) and fits.call(id)
	var tries: Array = [[rarity, fitting]]
	for other: String in weights:
		tries.append([other, fitting])
	tries.append_array([[rarity, anything], ["", anything]])
	for attempt: Array in tries:
		var pool := _pool(attempt[0], taken, attempt[1])
		if not pool.is_empty():
			return pool[rng.randi_range(0, pool.size() - 1)]
	return ""


func fits_slot(id: String, slot: String, leading: Array[String]) -> bool:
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
	var common: bool = data["units"][id].get("rarity", "") == "common"
	for i in int(relic_effects().get("common_copies", 1)) if common else 1:
		deck.append(id)


## A choice at the start of a run, and a single random relic after a battle.
func make_relic_offers() -> Array[String]:
	return draw_relics(RELIC_OFFER_SIZE if floor_index == 0 else 1)


## Up to `count` random relics that the run doesn't have yet and that aren't in `exclude`.
func draw_relics(count: int, exclude: Array[String] = []) -> Array[String]:
	var pool: Array[String] = []
	for id: String in data["relics"]:
		if not relics.has(id) and not exclude.has(id):
			pool.append(id)
	var offers: Array[String] = []
	while offers.size() < count and not pool.is_empty():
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


func _roll_rarity(weights: Dictionary) -> String:
	var total := 0.0
	for rarity: String in weights:
		total += weights[rarity]
	var roll := rng.randf() * total
	for rarity: String in weights:
		roll -= weights[rarity]
		if roll <= 0.0:
			return rarity
	return weights.keys()[-1]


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
