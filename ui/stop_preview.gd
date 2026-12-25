extends HBoxContainer
## What waits at a stop on the map, on a strip under it: the enemy army and its spoils, or what a shop or event is about.

signal go_pressed

const EnergyTower := preload("res://sim/energy_tower.gd")
const InfoPanel := preload("res://ui/info_panel.gd")
const GO_TEXT := {"battle": "  Fight!  ", "shop": "  Go shopping  ", "event": "  Take a look  "}

var _run: RunState


func setup(run: RunState, stop: Dictionary) -> HBoxContainer:
	_run = run
	add_theme_constant_override("separation", 20)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 1)
	add_child(texts)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 12)
	title.add_child(UiKit.heading(stop["name"], 28, Palette.INK))
	texts.add_child(title)
	texts.add_child(_line(stop["about"], 19, Palette.INK))
	if stop["stop"] == "battle":
		var kind: String = stop["kind"]
		if kind != "normal":
			title.add_child(UiKit.heading(kind.capitalize(), 22, Palette.WAX if kind == "boss" else Palette.BRASS.darkened(0.45)))
		if stop["tower"]:
			texts.add_child(_line("Energy Tower in the middle. " + EnergyTower.text_of(_run.data["energy_tower"]), 17, InfoPanel.TOWER))
		var reward := _run.reward_text(stop)
		if not reward.is_empty():
			texts.add_child(_line("Winning brings %s." % reward, 17, Palette.BRASS.darkened(0.55)))
		texts.add_child(_army(stop))
	elif stop["stop"] == "shop":
		var kind: Dictionary = _run.data["shops"]["kinds"][stop["shop"]]
		var relics := int(kind["relics"])
		var goods := PackedStringArray()
		if not kind["slots"].is_empty():
			goods.append("%d units" % kind["slots"].size())
		if relics > 0:
			goods.append("a relic" if relics == 1 else "%d relics" % relics)
		texts.add_child(_line("%s for sale. You have %d gold." % [" and ".join(goods), _run.gold], 17, Palette.INK_SOFT))
	var go := UiKit.button(GO_TEXT[stop["stop"]], func() -> void: go_pressed.emit(), 26, true)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(go)
	return self


func _line(text: String, font_size: int, color: Color) -> Label:
	var line := UiKit.label(text, font_size, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line


func _army(stop: Dictionary) -> Control:
	var defs: Dictionary = _run.data["units"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for entry in UiKit.group_cards(RunState.army_for(_run.data, stop, _run.deck), defs):
		row.add_child(Troop.new().setup(entry["id"], entry["count"], defs))
	return row


## A kind of unit and how many of them there are, on the enemy's side or yours. Hovering shows its card.
class Troop:
	extends HBoxContainer

	var _id := ""
	var _defs: Dictionary = {}

	func setup(id: String, count: int, defs: Dictionary, side := 1) -> HBoxContainer:
		_id = id
		_defs = defs
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_theme_constant_override("separation", -4)
		var icon := UnitIcon.new().setup(defs[id], side)
		icon.custom_minimum_size = Vector2(56, 50)
		add_child(icon)
		var number := UiKit.number("×%d" % count, 19, Palette.INK)
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.custom_minimum_size.x = 26
		add_child(number)
		return self

	func hover_key() -> String:
		return "troop " + _id

	func hover_panel() -> Control:
		return InfoPanel.new().show_card(_defs[_id], _defs)
