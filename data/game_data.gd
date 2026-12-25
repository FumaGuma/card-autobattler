class_name GameData
extends RefCounted

const DATA_PATH := "res://data/units.json"
const RELICS_PATH := "res://data/relics.json"


## Everything from units.json, plus the relics under "relics".
static func load_data() -> Dictionary:
	var data := _load_json(DATA_PATH)
	data["relics"] = _load_json(RELICS_PATH).get("relics", {})
	return data


static func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Failed to parse %s" % path)
		return {}
	return parsed
