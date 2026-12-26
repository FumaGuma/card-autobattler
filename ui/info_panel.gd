extends PanelContainer
## The parchment slip that hovering shows: everything about a unit, or what a relic does.

const Factions := preload("res://data/factions.gd")
const UnitStates := preload("res://sim/unit_states.gd")
const StatLine := preload("res://ui/stat_line.gd")
const WIDTH := 264.0
const RAISED := Color(0.13, 0.42, 0.13)
const TOWER := Color(0.30, 0.12, 0.45)
const LOWERED := Color(0.66, 0.13, 0.11)

var _column: VBoxContainer


func _init() -> void:
	var style := UiKit.panel_style(Palette.PAPER_LIGHT, Palette.BRASS.darkened(0.3), 2, 6)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 7
	style.shadow_offset = Vector2(2, 4)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size.x = WIDTH
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 1)
	add_child(_column)


func show_relic(def: Dictionary, text: String) -> PanelContainer:
	return show_note(def["name"], text)


func show_note(title: String, text: String) -> PanelContainer:
	_column.add_child(UiKit.heading(title, 20, Palette.INK))
	_text(text)
	return self


## A battle on the route map. `tower` is what its energy tower does and `reward` what winning brings, if there is any.
func show_encounter(encounter: Dictionary, tower := "", reward := "") -> PanelContainer:
	_column.add_child(UiKit.heading(encounter["name"], 20, Palette.INK))
	_text(encounter["hint"])
	if not tower.is_empty():
		_column.add_child(UiKit.heading("Energy Tower", 16, TOWER))
		_text(tower)
	if not reward.is_empty():
		_column.add_child(UiKit.heading("Reward", 16, Palette.BRASS.darkened(0.45)))
		_text(reward[0].to_upper() + reward.substr(1))
	return self


## A card, before it is a unit on the field. With `all_rules` off it only explains keywords,
## for when the card itself can be read right beside it.
func show_card(def: Dictionary, defs: Dictionary, all_rules := true) -> PanelContainer:
	_title(def)
	_stats(def, live_stats(def))
	if all_rules:
		_faction_names(def)
	_rules(def, defs, all_rules)
	_summons(def, defs)
	return self


## A unit in battle, with its numbers as they are right now.
func show_unit(unit: SimUnit, sim: BattleSim) -> PanelContainer:
	_title(unit.def)
	_stats(unit.def, live_stats(unit.def, unit, sim))
	var status := status_line(unit, sim)
	if not status.is_empty():
		_text(status, Palette.WAX)
	for id: String in UnitStates.ALL:
		if unit.has_state(id):
			_rule({"title": UnitStates.ALL[id]["name"], "text": UnitStates.ALL[id]["text"]})
	_faction_names(unit.def)
	_rules(unit.def, sim.defs)
	_summons(unit.def, sim.defs)
	return self


## The numbers a unit fights with. Without a `unit` they are the ones on its card.
static func live_stats(def: Dictionary, unit: SimUnit = null, sim: BattleSim = null) -> Dictionary:
	var stats := {
		"hp": float(def["hp"]), "max_hp": float(def["hp"]),
		"heal": float(def.get("heal", 0.0)), "damage": float(def["damage"]) if def.has("damage") else 0.0,
		"pace": float(def["attack_cooldown"]), "speed": float(def["speed"]),
	}
	if unit:
		stats["hp"] = unit.hp
		stats["max_hp"] = unit.max_hp
		stats["heal"] *= unit.power
		stats["damage"] = sim.attack_damage(unit)
		stats["pace"] = sim.attack_interval(unit)
		stats["speed"] = UnitStates.speed_of(unit)
	return stats


## Changes whenever a number on the unit's panel does.
static func shown_stats(unit: SimUnit, sim: BattleSim) -> String:
	var stats := live_stats(unit.def, unit, sim)
	return "%d/%d %d %d %.1f %d" % [ceili(stats["hp"]), roundi(stats["max_hp"]), roundi(stats["heal"]), roundi(stats["damage"]), stats["pace"], roundi(stats["speed"])]


static func status_line(unit: SimUnit, sim: BattleSim) -> String:
	var parts := PackedStringArray()
	for id: String in UnitStates.ALL:
		if unit.has_state(id):
			parts.append(UnitStates.ALL[id]["name"])
	if unit.shield > 0.0:
		parts.append("Shield %d" % ceili(unit.shield))
	if unit.hex_left > 0.0:
		parts.append("Turned into a toad")
	if unit.bodies > 0:
		parts.append("%s in a stolen body" % sim.defs[unit.def_id]["name"])
	if unit.fake:
		parts.append("Glass copy, breaks at the first hit")
	if unit.bones > 0:
		parts.append("%d bones" % unit.bones)
	if unit.panic_left > 0.0:
		parts.append("In panic")
	if unit.legs:
		parts.append("On legs")
	if unit.puppeteer:
		parts.append("On strings")
	if unit.planted:
		parts.append("Shield planted")
	if unit.stun_left > 0.0:
		parts.append("Dazed")
	if unit.warded:
		parts.append("Can't be hurt")
	if unit.mirrored:
		parts.append("Mirror copy")
	if unit.breath_windup > 0.0:
		parts.append("Drawing breath")
	if unit.hatch_left > 0.0:
		parts.append("%d s left" % ceili(unit.hatch_left))
	if not unit.poisons.is_empty():
		parts.append("Poisoned")
	if unit.state == SimUnit.State.FLEE:
		parts.append("Fleeing")
	if sim.is_hasted(unit):
		parts.append("Rallied")
	if unit.bless > 0.0:
		parts.append("+%d%% damage" % roundi(unit.bless * 100.0))
	return "  ·  ".join(parts)


func _title(def: Dictionary) -> void:
	var row := HBoxContainer.new()
	_column.add_child(row)
	row.add_child(UiKit.heading(def["name"], 20, Palette.INK))
	row.add_child(UiKit.spacer(false))
	var rarity: String = def.get("rarity", "")
	if not rarity.is_empty():
		row.add_child(UiKit.label(rarity.capitalize(), 15, CardText.rarity_color(def)))


func _stats(def: Dictionary, stats: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 0)
	_column.add_child(grid)
	var hp := str(ceili(stats["hp"]))
	if stats["hp"] < stats["max_hp"]:
		hp += " / %d" % roundi(stats["max_hp"])
	_stat(grid, "hp", "Health", hp, stats["max_hp"] - float(def["hp"]))
	if def.has("heal"):
		_stat(grid, "heal", "Healing", str(roundi(stats["heal"])), stats["heal"] - float(def["heal"]))
	elif float(def["damage"]) > 0.0:
		_stat(grid, "damage", "Damage", str(roundi(stats["damage"])), stats["damage"] - float(def["damage"]))
	if def.has("heal") or float(def["damage"]) > 0.0:
		_stat(grid, "pace", "Heals every" if def.has("heal") else "Attacks every", "%.1f s" % stats["pace"], float(def["attack_cooldown"]) - stats["pace"])
		_stat(grid, "range", "Range", "Melee" if CardText.is_melee(def) else str(int(def["range"])))
	_stat(grid, "speed", "Move speed", CardText.speed_text(def, stats["speed"]), stats["speed"] - float(def["speed"]))


## `change` colors the value: better than on the card, or worse.
func _stat(grid: GridContainer, kind: String, title: String, value: String, change := 0.0) -> void:
	grid.add_child(StatLine.symbol(kind, 18.0))
	var name_label := UiKit.label(title, 16, Palette.INK_SOFT)
	name_label.add_theme_font_override("font", UiKit.text_font)
	name_label.custom_minimum_size.x = 104
	grid.add_child(name_label)
	var color := Palette.INK
	if absf(change) > 0.01:
		color = RAISED if change > 0.0 else LOWERED
	grid.add_child(UiKit.number(value, 16, color))


func _faction_names(def: Dictionary) -> void:
	for id: String in Factions.of(def):
		_text(Factions.all()[id]["name"], Factions.color(id))


func _rules(def: Dictionary, defs: Dictionary, all_rules := true) -> void:
	for rule in CardText.rules(def, defs):
		if all_rules or rule["kind"] in ["keyword", "state"]:
			_rule(rule)


func _rule(rule: Dictionary) -> void:
	var line := UiKit.titled_text(rule["title"], rule["text"], 16)
	line.custom_minimum_size.x = WIDTH - 20.0
	_column.add_child(line)


## Units this one brings along, which have no card of their own to look at.
func _summons(def: Dictionary, defs: Dictionary) -> void:
	for id in CardText.summon_ids(def):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_column.add_child(row)
		row.add_child(UiKit.heading(defs[id].get("card_name", defs[id]["name"]), 16, Palette.INK))
		row.add_child(StatLine.new().setup(defs[id], 15))


func _text(text: String, color := Palette.INK_SOFT) -> void:
	var l := UiKit.label(text, 16, color)
	l.add_theme_font_override("font", UiKit.text_font)
	l.add_theme_constant_override("line_spacing", -2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 20.0
	_column.add_child(l)
