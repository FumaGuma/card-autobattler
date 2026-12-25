extends RefCounted
## Draws the map of a run: columns of stops, with roads from each stop to some of the next column.
## data/map.json says what each column holds. No UI and no state, so the same seed always gives the same map.

## A stop is a Dictionary. All of them have "stop" (battle, shop or event), "name", "about" and "links", the rows
## in the next column that it leads to. A battle also has everything from its encounter, its "kind" and what
## it holds ("tower", "relic", "card"). A shop has "shop" and an event has "event", the id of which one it is.


static func draw(data: Dictionary, seed_value: int) -> Array[Array]:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash("map:%d" % seed_value)
	# Shops and events are drawn from bags, so a map repeats none before it has shown the others.
	var shops := Bag.new(data["map"]["shops"], picker)
	var events := Bag.new(data["events"], picker)
	var fought: Array[String] = []
	var columns: Array[Array] = []
	for layout: Dictionary in data["map"]["columns"]:
		var kinds: Array = layout["stops"].duplicate()
		_shuffle(kinds, picker)
		var column: Array[Dictionary] = []
		var here: Array[String] = []
		for kind: String in kinds:
			match kind:
				"shop":
					var id := shops.draw(here)
					here.append(id)
					var shop: Dictionary = data["shops"]["kinds"][id]
					column.append({"stop": "shop", "shop": id, "name": shop["name"], "about": shop["about"], "icon": shop["icon"]})
				"event":
					var id := events.draw(here)
					here.append(id)
					var event: Dictionary = data["events"][id]
					column.append({"stop": "event", "event": id, "name": event["name"], "about": event["about"], "icon": event["icon"]})
				_:
					column.append(_battle(data, _stage(data, kind, layout), fought, picker))
		columns.append(column)
	for i in columns.size():
		_link(columns[i], columns[i + 1].size() if i + 1 < columns.size() else 0, float(data["map"]["fork_chance"]), picker)
	return columns


## An encounter as a stop, together with the kind of its stage.
static func battle_stop(encounter: Dictionary, stage: Dictionary) -> Dictionary:
	var out := encounter.duplicate()
	out["stop"] = "battle"
	out["kind"] = stage.get("kind", "normal")
	out["about"] = encounter["hint"]
	out["might"] = stage.get("might", 0.0)
	return out


## Elites and the boss come from their own stage, other battles from the tier of their column.
static func _stage(data: Dictionary, kind: String, layout: Dictionary) -> Dictionary:
	for stage: Dictionary in data["floors"]:
		if stage.get("kind", "normal") == kind:
			if kind != "normal":
				return stage
	return data["floors"][int(layout["tier"])]


static func _battle(data: Dictionary, stage: Dictionary, fought: Array[String], picker: RandomNumberGenerator) -> Dictionary:
	var options: Array = stage["encounters"]
	var fresh := options.filter(func(encounter: Dictionary) -> bool: return not fought.has(encounter["deck"]))
	if fresh.is_empty():
		fresh = options
	var encounter: Dictionary = fresh[picker.randi_range(0, fresh.size() - 1)]
	fought.append(encounter["deck"])
	var out := battle_stop(encounter, stage)
	out["tower"] = picker.randf() < float(data["run"]["tower_chance"])
	out["relic"] = picker.randf() < float(stage.get("relic_chance", 0.0))
	out["card"] = picker.randf() < float(stage.get("card_chance", 0.0))
	return out


## Roads that never cross: walks down both columns at once, so every stop has a way in and a way out.
## With a fork, one side stays where it is and gets another road.
static func _link(column: Array, next_size: int, fork_chance: float, picker: RandomNumberGenerator) -> void:
	for stop: Dictionary in column:
		stop["links"] = [] as Array[int]
	if next_size == 0:
		return
	var from := 0
	var to := 0
	while true:
		column[from]["links"].append(to)
		var more_from := from < column.size() - 1
		var more_to := to < next_size - 1
		if not more_from and not more_to:
			return
		if more_from and more_to:
			# Two roads out are enough, so that the choices spread over the whole column.
			if column[from]["links"].size() >= 2:
				from += 1
			elif picker.randf() >= fork_chance:
				from += 1
				to += 1
			elif picker.randf() < 0.3:
				from += 1
			else:
				to += 1
		elif more_from:
			from += 1
		else:
			to += 1


static func _shuffle(list: Array, picker: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var other := picker.randi_range(0, i)
		var held: Variant = list[i]
		list[i] = list[other]
		list[other] = held


class Bag:
	var _ids: Array[String] = []
	var _counts: Dictionary = {}
	var _picker: RandomNumberGenerator

	## `counts` maps ids to how many of each go into the bag. Anything but a number counts as one.
	func _init(counts: Dictionary, picker: RandomNumberGenerator) -> void:
		_counts = counts
		_picker = picker
		_fill()

	func _fill() -> void:
		for id: String in _counts:
			for i in int(_counts[id]) if _counts[id] is float else 1:
				_ids.append(id)

	## Takes one out that is not in `exclude`, refilling the bag when it holds nothing else.
	func draw(exclude: Array[String]) -> String:
		var fits := _ids.filter(func(id: String) -> bool: return not exclude.has(id))
		if fits.is_empty():
			_fill()
			fits = _ids.filter(func(id: String) -> bool: return not exclude.has(id))
		var id: String = fits[_picker.randi_range(0, fits.size() - 1)]
		_ids.erase(id)
		return id
