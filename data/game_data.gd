class_name GameData
extends RefCounted

const DATA_PATH := "res://data/units.json"
const RELICS_PATH := "res://data/relics.json"
const SHOPS_PATH := "res://data/shops.json"
const EVENTS_PATH := "res://data/events.json"
const MAP_PATH := "res://data/map.json"
const COMBOS_PATH := "res://data/combos.json"


## Everything from units.json, plus the relics under "relics" gold, prices and shops under "shops",
## events under "events", the layout of the map under "map" and the testing ground under "combos".
static func load_data() -> Dictionary:
	var data := _load_json(DATA_PATH)
	data["relics"] = _load_json(RELICS_PATH).get("relics", {})
	data["shops"] = _load_json(SHOPS_PATH)
	data["events"] = _load_json(EVENTS_PATH)
	data["map"] = _load_json(MAP_PATH)
	data["combos"] = _load_json(COMBOS_PATH)
	return data


static func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Failed to parse %s" % path)
		return {}
	return parsed
