extends RefCounted
## Fights of the testing ground: the starter deck plus a ready-made combo from data/combos.json, against a test battle
## or one from the end of a run. No UI, so tools/build_lab.gd fights the same battles.

## The decks a combo can be tried with: the combo itself, the combo with a plain card for its key card, and a rival
## of the same value whose cards do nothing for each other.
const DECKS := ["combo", "no_key", "rival"]
## A plain card that takes the place of a combo's key card, to see what the key card adds.
const STAND_IN := "veteran"
## Cards that are good alone, by cost, for rival decks. No rare here costs 3 and few cost 4, so uncommons stand in.
const PLAIN := {
	1: ["squire"],
	2: ["swordsman", "pikeman"],
	3: ["archer", "militia", "outrider", "berserker", "cleric"],
	4: ["cavalry", "bombardier", "packmaster", "shadow_blade"],
	5: ["veteran", "ballista", "vampire_lord", "dread_knight"],
	6: ["vampire_lord", "dread_knight"],
}
## Relics that help any deck, for rival decks.
const PLAIN_RELICS := ["bottled_storm", "battle_hymn", "phoenix_feather"]


## The starter deck and the cards that join it.
static func deck_of(data: Dictionary, combo: Dictionary, kind := "combo", seed_value := 0) -> Array:
	return data["decks"][data["run"]["start_deck"]] + added_cards(data, combo, kind, seed_value)


## What the combo, or one of the decks it is compared with, adds to the starter deck. Each seed gives another rival.
static func added_cards(data: Dictionary, combo: Dictionary, kind := "combo", seed_value := 0) -> Array:
	var cards: Array = [combo["key"]] + combo["cards"]
	match kind:
		"no_key":
			return cards.map(func(id: String) -> String: return STAND_IN if id == combo["key"] else id)
		"rival":
			return _rival_cards(data["units"], cards, seed_value)
	return cards


static func relics_of(combo: Dictionary, kind := "combo", seed_value := 0) -> Array:
	if kind != "rival":
		return combo["relics"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("relics %d" % seed_value)
	return _draw(PLAIN_RELICS, combo["relics"].size(), rng)


## A plain card of the same cost for every card, so the count and the energy match. Of the same rarity if there is one
## left, and without repeats until every plain card of that cost is in.
static func _rival_cards(defs: Dictionary, cards: Array, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("rival %d" % seed_value)
	var out: Array = []
	var left := {}
	for id: String in cards:
		var cost := int(defs[id]["cost"])
		if left.get(cost, []).is_empty():
			left[cost] = PLAIN[cost].duplicate()
		var pool: Array = left[cost].filter(func(other: String) -> bool: return defs[other]["rarity"] == defs[id]["rarity"])
		var pick: String = _draw(left[cost] if pool.is_empty() else pool, 1, rng)[0]
		left[cost].erase(pick)
		out.append(pick)
	return out


static func _draw(pool: Array, count: int, rng: RandomNumberGenerator) -> Array:
	var left := pool.duplicate()
	var out: Array = []
	for i in mini(count, left.size()):
		out.append(left.pop_at(rng.randi() % left.size()))
	return out


## Test battles first, then those from the end of a run: [{"id", "name", "hint", "army", "effects", "regen", "tower"}].
static func battles(data: Dictionary, deck: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tests: Dictionary = data["combos"]["battles"]
	for id: String in tests:
		out.append({
			"id": id, "name": tests[id]["name"], "hint": tests[id]["hint"], "army": tests[id]["army"],
			"effects": RunState.encounter_effects(tests[id]), "regen": 1.0, "late": false,
		})
	for id: String in data["combos"]["late"]:
		for stage: Dictionary in data["floors"]:
			for encounter: Dictionary in stage["encounters"]:
				if encounter["deck"] == id:
					var real: Dictionary = encounter.merged({"might": stage.get("might", 0.0)})
					out.append({
						"id": id, "name": encounter["name"], "hint": encounter.get("hint", ""), "army": RunState.army_for(data, real, deck),
						"effects": RunState.encounter_effects(real), "regen": float(encounter.get("regen", 1.0)), "late": true,
					})
	return out
