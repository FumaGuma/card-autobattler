extends Control
## The testing ground: pick a ready-made combo deck and a battle, and watch how the combo does.
## Shows the results so far, and what each unit did in the last battle.

signal fight_pressed
signal deck_pressed
signal left

const RelicRow := preload("res://ui/relic_row.gd")
const Trial := preload("res://sim/trial.gd")
const SHEET := Rect2(48, 62, 1184, 634)
const RIVAL_ABOUT := "As many cards, as much energy and as many relics as the combo, but nothing works together. Every fight brings another one."
const LIST_WIDTH := 190.0
## For the scroll bar beside the combos.
const SCROLL_ROOM := 8.0
## Room for the cards, and what one of them takes up at full size.
const PAGE_WIDTH := 910.0
const CARD_STEP := 190.0

var _data: Dictionary
## Kept by the game between battles: {"combo", "battle", "deck", "rival", "score", "last"}. "deck" is one of
## Trial.DECKS, and "rival" the seed of the rival deck, which changes with every fight.
var _state: Dictionary
var _page: VBoxContainer


func setup(data: Dictionary, state: Dictionary) -> Control:
	_data = data
	_state = state
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(SHEET))
	var margin := UiKit.margins(48, 10, 48, 34)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.add_child(UiKit.heading("Testing ground", 28))
	header.add_child(UiKit.gap(8))
	header.add_child(UiKit.label("The starter deck plus a ready-made combo", 18))
	header.add_child(UiKit.spacer(false))
	header.add_child(UiKit.button(Touch.with_key("Whole deck", "D"), func() -> void: deck_pressed.emit(), 16))
	header.add_child(UiKit.button("Back to the run", func() -> void: left.emit(), 16))
	column.add_child(header)
	var inside := UiKit.margins(24, 16, 24, 10)
	inside.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(inside)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	inside.add_child(row)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	var roll := ScrollContainer.new()
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.custom_minimum_size.x = LIST_WIDTH + SCROLL_ROOM
	roll.add_child(list)
	row.add_child(roll)
	var combos: Dictionary = _data["combos"]["combos"]
	for id: String in combos:
		if RunState.is_unused(combos[id]):
			continue
		list.add_child(_choice(combos[id]["name"], "combo", id))
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 8)
	row.add_child(_page)
	_fill_page()


func _choice(text: String, key: String, id: String) -> Button:
	var button := UiKit.button(text, _choose.bind(key, id), 17)
	button.set_meta("choice", [key, id])
	_mark(button)
	return button


func _choose(key: String, id: String) -> void:
	_state[key] = id
	if key == "combo":
		_state["last"] = {}
	for button: Button in find_children("*", "Button", true, false):
		if button.has_meta("choice"):
			_mark(button)
	_fill_page()


## The chosen combo and battle are in teal, unlike the red button that starts the fight.
func _mark(button: Button) -> void:
	var choice: Array = button.get_meta("choice")
	UiKit.style_button(button, Palette.TEAL_CLOTH if _state[choice[0]] == choice[1] else Palette.LEATHER, 10.0)


func _fill_page() -> void:
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	var combo: Dictionary = _data["combos"]["combos"][_state["combo"]]
	var defs: Dictionary = _data["units"]
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 14)
	title.add_child(UiKit.heading(combo["name"], 30, Palette.INK))
	title.add_child(UiKit.spacer(false))
	title.add_child(RelicRow.new().setup(_data["relics"], Trial.relics_of(combo, _state["deck"], _state["rival"]), 36.0))
	_page.add_child(title)
	_page.add_child(_text(RIVAL_ABOUT if _state["deck"] == "rival" else combo["about"]))

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 10)
	var added := Trial.added_cards(_data, combo, _state["deck"], _state["rival"])
	var kinds := UiKit.group_cards(added, defs)
	for entry in kinds:
		cards.add_child(CardView.new().setup(entry["id"], defs, 0, entry["count"], "small"))
	# Many different cards shrink to fit side by side. Hovering one still shows it in full.
	var shrink := minf(1.0, PAGE_WIDTH / (kinds.size() * CARD_STEP))
	cards.scale = Vector2.ONE * shrink
	var room := Control.new()
	room.custom_minimum_size.y = 246.0 * shrink
	cards.position.y = 12.0
	room.add_child(cards)
	_page.add_child(room)

	var battles := GridContainer.new()
	battles.columns = 5
	battles.add_theme_constant_override("h_separation", 8)
	battles.add_theme_constant_override("v_separation", 6)
	var hint := ""
	for battle in Trial.battles(_data, []):
		if battle["late"] and battles.get_child_count() == 4:
			battles.add_child(Control.new())
		var button := _choice(battle["name"] + _score_text(battle["id"]), "battle", battle["id"])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		battles.add_child(button)
		if battle["id"] == _state["battle"]:
			hint = battle["hint"]
	_page.add_child(battles)
	_page.add_child(_text(hint))
	_page.add_child(UiKit.spacer())
	var last: Dictionary = _state["last"]
	if not last.is_empty():
		_page.add_child(_text(last["result"], Palette.INK))
		_page.add_child(_text(last["damage"]))

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	var key_name: String = defs[combo["key"]]["name"]
	bottom.add_child(_choice("The combo" + _total_text("combo"), "deck", "combo"))
	bottom.add_child(_choice("Without %s" % key_name + _total_text("no_key"), "deck", "no_key"))
	bottom.add_child(_choice("Plain rival" + _total_text("rival"), "deck", "rival"))
	bottom.add_child(UiKit.spacer(false))
	bottom.add_child(UiKit.button("Fight", func() -> void: fight_pressed.emit(), 24, true))
	_page.add_child(bottom)


## Fights won of those fought with this deck, once there are any.
func _score_text(battle: String) -> String:
	var score: Array = _state["score"].get(score_key(_state, battle), [])
	return "" if score.is_empty() else "  %d/%d" % [score[0], score[1]]


## The same over all battles, for one of the decks of this combo.
func _total_text(deck: String) -> String:
	var won := 0
	var fought := 0
	for key: String in _state["score"]:
		if key.begins_with("%s %s " % [_state["combo"], deck]):
			won += _state["score"][key][0]
			fought += _state["score"][key][1]
	return "" if fought == 0 else "  %d/%d" % [won, fought]


static func score_key(state: Dictionary, battle: String) -> String:
	return "%s %s %s" % [state["combo"], state["deck"], battle]


## What a finished battle says on this screen.
static func summary(sim: BattleSim, battle_name: String) -> Dictionary:
	var ours := sim.damage_by[0]
	var ids := ours.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return ours[a] > ours[b])
	var parts := PackedStringArray()
	for id: String in ids.slice(0, 6):
		parts.append("%s %d" % [sim.defs[id]["name"] if sim.defs.has(id) else id.capitalize(), roundi(ours[id])])
	var outcome: String = {BattleSim.Result.PLAYER: "Won", BattleSim.Result.ENEMY: "Lost"}.get(sim.winner, "Drew")
	return {
		"result": "%s against %s in %d seconds. Camps at the end: yours %d%%, theirs %d%%" % [outcome, battle_name, roundi(sim.elapsed()), roundi(sim.camp_share(0) * 100.0), roundi(sim.camp_share(1) * 100.0)],
		"damage": "Most damage: " + ", ".join(parts),
	}


func _text(text: String, color := Palette.INK_SOFT) -> Label:
	var label := UiKit.label(text, 18, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
