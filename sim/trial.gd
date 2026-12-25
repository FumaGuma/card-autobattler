extends RefCounted
## Fights of the testing ground: the starter deck plus a ready-made combo from data/combos.json, against a test battle
## or one from the end of a run. No UI, so tools/build_lab.gd fights the same battles.

## A plain card that takes the place of a combo's key card, to see what the key card adds.
const STAND_IN := "veteran"


## The starter deck and the combo's cards. Without its key card a combo gets a Veteran for each copy.
static func deck_of(data: Dictionary, combo: Dictionary, with_key := true) -> Array:
	var deck: Array = data["decks"][data["run"]["start_deck"]].duplicate()
	for id: String in [combo["key"]] + combo["cards"]:
		deck.append(id if with_key or id != combo["key"] else STAND_IN)
	return deck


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
