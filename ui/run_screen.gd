class_name RunScreen
extends Control
## Between battles: run HP, the floor path, and a preview of the next enemy army.

signal fight_pressed
signal deck_pressed

var _run: RunState


func setup(run: RunState) -> RunScreen:
	_run = run
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background())
	var margin := UiKit.margin(36)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)

	column.add_child(_header())
	column.add_child(_path())

	var encounter := _run.current_encounter()
	var kind: String = encounter.get("kind", "normal")
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	title_row.add_child(UiKit.label("Next battle: %s" % encounter["name"], 28))
	if kind != "normal":
		title_row.add_child(UiKit.label(kind.to_upper(), 20, Palette.BOSS if kind == "boss" else Palette.ELITE))
	column.add_child(title_row)

	var deck := _run.enemy_deck()
	column.add_child(UiKit.label("Enemy army: %d cards, %d energy total. Openers deploy first, Reserves last, the rest shuffled." % [deck.size(), _deck_cost(deck)], 14, Palette.MUTED))
	var enemies := HFlowContainer.new()
	enemies.add_theme_constant_override("h_separation", 10)
	enemies.add_theme_constant_override("v_separation", 10)
	var defs: Dictionary = _run.data["units"]
	for entry in UiKit.group_cards(deck, defs):
		enemies.add_child(CardView.new().setup(entry["id"], defs, 1, entry["count"], "small"))
	column.add_child(enemies)

	if _run.last_damage > 0:
		column.add_child(UiKit.label("Your last battle was lost: the army took %d damage." % _run.last_damage, 16, Palette.HP))
	column.add_child(UiKit.spacer())

	var fight := UiKit.button("  Fight!  ", func() -> void: fight_pressed.emit(), 26)
	fight.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(fight)


func _header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.add_child(UiKit.label("Floor %d / %d" % [_run.floor_index + 1, _run.floor_count()], 22))
	row.add_child(UiKit.label("HP %d / %d" % [_run.hp, _run.max_hp], 22, Palette.HP))
	row.add_child(UiKit.spacer(false))
	row.add_child(UiKit.button("Deck (%d)  [D]" % _run.deck.size(), func() -> void: deck_pressed.emit(), 16))
	return row


func _path() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var floors := _run.encounters()
	for i in floors.size():
		var encounter: Dictionary = floors[i]
		var kind: String = encounter.get("kind", "normal")
		var border := Color(1, 1, 1, 0.2)
		if kind == "elite":
			border = Palette.ELITE
		elif kind == "boss":
			border = Palette.BOSS
		var bg := Palette.PANEL
		if i == _run.floor_index:
			bg = Palette.PANEL_LIGHT
			border = Color.WHITE
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiKit.panel_style(bg, border, 2 if i == _run.floor_index else 1, 6))
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var text := "%d. %s" % [i + 1, encounter["name"]]
		var color := Color.WHITE
		if i < _run.floor_index:
			text += "  (done)"
			color = Palette.MUTED
		var label := UiKit.label(text, 14, color)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.add_child(label)
		row.add_child(chip)
	return row


func _deck_cost(deck: Array) -> int:
	var total := 0
	for id in deck:
		total += int(_run.data["units"][id].get("cost", 0))
	return total
