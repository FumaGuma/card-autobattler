class_name RunState
extends RefCounted
## Roguelike run progress: deck, relics, HP, the way through the map and rewards. No UI, so tools can drive whole runs headless.

const Factions := preload("res://data/factions.gd")
const RunMap := preload("res://sim/run_map.gd")

const RARITY_ORDER := ["common", "uncommon", "rare"]
const RARITY_WEIGHTS := {"common": 60.0, "uncommon": 30.0, "rare": 10.0}
const RARE_PITY_STEP := 5.0
const OFFER_SIZE := 3
## For a unit that an event turns into a random other one.
const SWAP_WEIGHTS := {"common": 45.0, "uncommon": 35.0, "rare": 20.0}
const RELIC_OFFER_SIZE := 3
const DRAW_DAMAGE := 3

var data: Dictionary = {}
## The map of this run, see run_map.gd: columns of stops, the boss alone in the last one.
var columns: Array[Array] = []
## The row of the stop chosen in each column so far. The last one is where the army is now.
var trail: Array[int] = []
var rng := RandomNumberGenerator.new()
var seed_value := 0
var deck: Array[String] = []
var relics: Array[String] = []
## True while a relic is waiting: after winning an encounter that holds one and at some events.
var relic_due := false
## Whether that relic is one of the cursed ones.
var relic_cursed := false
## True while the player may send a card away: after beating an elite.
var dismissal_due := false
## How many copies of a card in the deck the player may add.
var copies_due := 0
## The event choice that waits for a unit to be given up, see event.gd. Empty for none.
var gift_due: Dictionary = {}
## True while an event has turned into a battle that has yet to be fought.
var fight_due := false
## The lowest rarity of a card pick that an event brings, "" for none.
var card_due := ""
## The kind of shop and the event at the current stop, until the player leaves them. "" for none.
var shop_due := ""
var event_due := ""
var gold := 0
## Gold from the most recent battle.
var last_gold := 0
## Cards that shops have removed in this run, which makes the next one pricier.
var dismissals_bought := 0
## The theme of the cards the last battle earned, a key of data["loot"]. "" when it earned none.
var loot_due := ""
var hp := 0
var max_hp := 0
var defeated := false
var _boss_fought := false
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
	columns = RunMap.draw(data, seed_value)


## The rows in the next column that the army can go to from here.
func reachable() -> Array[int]:
	var out: Array[int] = []
	if is_finished():
		return out
	if trail.is_empty():
		out.assign(range(columns[0].size()))
	else:
		out.assign(current_stop()["links"])
	return out


## Moves the army to a stop in the next column. A shop or an event there is then due.
func enter(row: int) -> void:
	assert(reachable().has(row))
	trail.append(row)
	last_damage = 0
	shop_due = current_stop().get("shop", "")
	event_due = current_stop().get("event", "")


## Where the army is. Empty at the start of a run.
func current_stop() -> Dictionary:
	return {} if trail.is_empty() else columns[trail.size() - 1][trail[-1]]


## The battle at the current stop.
func current_encounter() -> Dictionary:
	return current_stop()


func boss() -> Dictionary:
	return columns[-1][0]


## What the player can choose from next, in one line.
func ahead_text() -> String:
	var names := PackedStringArray()
	for row in reachable():
		names.append(columns[trail.size()][row]["name"])
	if names.is_empty():
		return ""
	var last := names[-1]
	names.remove_at(names.size() - 1)
	return "The road ahead: %s." % (last if names.is_empty() else "%s or %s" % [", ".join(names), last])


## Turns the event at the current stop into a battle. `fight` is an encounter with a deck for the first half of the
## map and one for the second under "decks", the gold it pays under "pay", and optionally "relic", "card" and "min_rarity".
func start_ambush(fight: Dictionary) -> void:
	var stop := current_stop()
	stop.merge({"relic": false, "card": false}, true)
	stop.merge(fight, true)
	stop.merge({"stop": "battle", "kind": "normal", "tower": false, "deck": ambush_deck(fight), "about": fight["hint"]}, true)
	fight_due = true


func ambush_deck(fight: Dictionary) -> String:
	return fight["decks"][int(trail.size() > columns.size() / 2.0 - 1.0)]


## Puts an encounter on the map and moves the army right before it, for trying it out.
## Returns its row, or -1 if there is none by that name.
func jump_to(deck_name: String) -> int:
	for stage: Dictionary in data["floors"]:
		for encounter: Dictionary in stage["encounters"]:
			if encounter["deck"] != deck_name:
				continue
			var stop := RunMap.battle_stop(encounter, stage)
			# Its own place if the map has it, else that of another battle of its kind.
			var places: Array[Vector2i] = []
			for i in columns.size():
				for row in columns[i].size():
					var other: Dictionary = columns[i][row]
					if other.get("deck", "") == deck_name:
						places.push_front(Vector2i(i, row))
					elif other.get("kind", "") == stop["kind"]:
						places.append(Vector2i(i, row))
			var place := places[0]
			columns[place.x][place.y].merge(stop, true)
			trail = _way_to(place)
			return place.y
	return -1


## The rows of stops that lead to a place on the map.
func _way_to(place: Vector2i) -> Array[int]:
	var way: Array[int] = []
	var row := place.y
	for i in range(place.x - 1, -1, -1):
		row = columns[i].find_custom(func(stop: Dictionary) -> bool: return stop["links"].has(row))
		way.push_front(row)
	return way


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
	return encounter_effects(current_encounter())


## A stage's "might" is a share of extra HP and damage for its enemies.
static func encounter_effects(encounter: Dictionary) -> Dictionary:
	var effects: Dictionary = encounter.get("effects", {}).duplicate()
	effects["might"] = float(encounter.get("might", 0.0))
	return effects


## The numbers of the energy tower in the current battle, or empty when it has none.
func tower_config() -> Dictionary:
	return data["energy_tower"] if current_encounter()["tower"] else {}


func enemy_regen() -> float:
	return float(current_encounter().get("regen", 1.0))


func battle_seed() -> int:
	return hash("%d:%d:%d" % [seed_value, trail.size() - 1, trail[-1]])


func is_finished() -> bool:
	return defeated or _boss_fought


func is_victory() -> bool:
	return _boss_fought and not defeated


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


## Applies a battle outcome, and pays its gold. Returns true when the player earned a card reward.
func resolve_battle(winner: int, enemy_value: int) -> bool:
	var kind: String = current_encounter().get("kind", "normal")
	var guards_relic: bool = current_encounter()["relic"]
	var loot: String = current_encounter()["loot"] if current_encounter()["card"] else ""
	last_damage = 0
	if winner == BattleSim.Result.ENEMY:
		last_damage = maxi(1, enemy_value)
	elif winner == BattleSim.Result.DRAW:
		last_damage = DRAW_DAMAGE
	hp -= last_damage
	last_gold = int(data["shops"]["gold"]["loss"])
	if winner == BattleSim.Result.PLAYER:
		last_gold = int(current_encounter().get("pay", data["shops"]["gold"][kind]))
	gold += last_gold
	if hp <= 0:
		hp = 0
		defeated = true
	if kind == "boss":
		_boss_fought = true
		defeated = defeated or winner != BattleSim.Result.PLAYER
	_reward_min_rarity = "uncommon" if kind == "elite" else current_encounter().get("min_rarity", "common")
	var earned := winner == BattleSim.Result.PLAYER and not is_finished()
	relic_due = earned and guards_relic
	relic_cursed = false
	dismissal_due = earned and kind == "elite" and can_dismiss()
	loot_due = loot if earned else ""
	return not loot_due.is_empty()


## Cards for a new pick: from the theme of the battle just won, or three different factions on the first pick
## of a run and at events. An elite's are uncommon or better, as far as its theme has them.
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


## Whether a card fits a shop slot: "faction" (the deck's strongest), "flexible" (neutral or a bridge), "wild" (any
## faction) or "any" (neutral ones too).
func fits_slot(id: String, slot: String, leading: Array[String]) -> bool:
	var factions := Factions.of(data["units"][id])
	match slot:
		"faction":
			if leading.is_empty():
				return not factions.is_empty()
			return factions.any(func(faction: String) -> bool: return leading.has(faction))
		"flexible":
			return factions.size() != 1
		"any":
			return true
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


func can_dismiss() -> bool:
	return deck.size() > 1 and not forbids_dismissal()


## Whether a relic keeps every unit in the deck.
func forbids_dismissal() -> bool:
	return relic_effects().has("no_dismissal")


## Sends one copy of a card away for good.
func dismiss_card(id: String) -> void:
	deck.erase(id)
	dismissal_due = false


func keep_all_cards() -> void:
	dismissal_due = false


## Adds the copies that are due of a card in the deck.
func copy_card(id: String) -> void:
	for i in copies_due:
		deck.append(id)
	copies_due = 0


## Cards for the pick that an event brought.
func make_event_offers() -> Array[String]:
	_reward_min_rarity = card_due
	loot_due = ""
	return make_offers()


func take_card(id: String) -> void:
	var common: bool = data["units"][id].get("rarity", "") == "common"
	for i in int(relic_effects().get("common_copies", 1)) if common else 1:
		deck.append(id)


## A choice at events, and a single random relic after a battle.
func make_relic_offers() -> Array[String]:
	var from_battle: bool = current_stop().get("stop", "") == "battle"
	return draw_relics(1 if from_battle else RELIC_OFFER_SIZE, [], relic_cursed)


## Up to `count` random relics that the run doesn't have yet and that aren't in `exclude`. Cursed ones only come
## when asked for.
func draw_relics(count: int, exclude: Array[String] = [], cursed := false) -> Array[String]:
	var pool: Array[String] = []
	for id: String in data["relics"]:
		if is_unused(data["relics"][id]):
			continue
		if not relics.has(id) and not exclude.has(id) and data["relics"][id].get("cursed", false) == cursed:
			pool.append(id)
	var offers: Array[String] = []
	while offers.size() < count and not pool.is_empty():
		offers.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return offers


func take_relic(id: String) -> void:
	relics.append(id)
	relic_due = false
	relic_cursed = false


## The effects of every relic held, in one dictionary. Each relic uses effect keys of its own.
func relic_effects() -> Dictionary:
	return merge_effects(data["relics"], relics)


## What the player's side fights with: the relics, and how many cards of the deck are drawn for a battle.
func battle_effects() -> Dictionary:
	return army_effects(data, relics)


static func army_effects(p_data: Dictionary, ids: Array) -> Dictionary:
	var effects := merge_effects(p_data["relics"], ids)
	effects["field_cards"] = int(p_data["run"].get("field_cards", 0))
	return effects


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


## Cards, relics and combos marked "unused" stay in the data and still work, but the game never offers them.
static func is_unused(def: Dictionary) -> bool:
	return def.get("unused", false)


## Draftable card ids of a rarity ("" = any rarity) that pass `fits`, excluding ones already offered.
func _pool(rarity: String, exclude: Array[String], fits: Callable) -> Array[String]:
	var out: Array[String] = []
	for id: String in data["units"]:
		var card_rarity: String = data["units"][id].get("rarity", "")
		if card_rarity.is_empty() or is_unused(data["units"][id]) or exclude.has(id) or not fits.call(id):
			continue
		if rarity.is_empty() or card_rarity == rarity:
			out.append(id)
	return out
