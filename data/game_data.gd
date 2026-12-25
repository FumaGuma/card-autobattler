class_name GameData
extends RefCounted

const DATA_PATH := "res://data/units.json"


static func load_data() -> Dictionary:
	var text := FileAccess.get_file_as_string(DATA_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Failed to parse %s" % DATA_PATH)
		return {}
	return parsed
