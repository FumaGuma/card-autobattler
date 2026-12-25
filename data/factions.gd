extends RefCounted
## The card factions from factions.json. A card lists its own under "factions" in units.json:
## none makes it neutral, two make it a bridge card.

const DATA_PATH := "res://data/factions.json"

static var _all: Dictionary = {}


## Faction id -> {name, icon, color, motto}, in display order.
static func all() -> Dictionary:
	if _all.is_empty():
		_all = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))["factions"]
	return _all


static func of(def: Dictionary) -> Array:
	return def.get("factions", [])


static func color(id: String) -> Color:
	return Color(String(all()[id]["color"]))


## Faction id -> number of cards, for factions the cards have at all. Bridge cards count for both of theirs.
static func count(cards: Array, defs: Dictionary) -> Dictionary:
	var out := {}
	for id: String in all():
		var total := 0
		for card in cards:
			total += int(of(defs[card]).has(id))
		if total > 0:
			out[id] = total
	return out
