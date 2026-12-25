class_name RunScreen
extends Control
## Between battles: run HP, the floor path, and a preview of the next enemy army.

signal fight_pressed
signal deck_pressed

const EnergyTower := preload("res://sim/energy_tower.gd")
const InfoPanel := preload("res://ui/info_panel.gd")
const Badge := preload("res://ui/badge.gd")
const BattleMood := preload("res://view/battle_mood.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const RouteMap := preload("res://ui/route_map.gd")
const SHEET := Rect2(48, 70, 1184, 566)
## Where the boss waits on the map, and how far its mood reaches from there: on the first floor, and more on each one after.
const BOSS_AT := Vector2(1190, 140)
const MOOD_REACH := 330.0
const MOOD_STEP := 75.0

var _run: RunState


func setup(run: RunState) -> RunScreen:
	_run = run
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(SHEET))
	add_child(BattleMood.new().setup(_run.encounters()[-1]["name"], SHEET, BOSS_AT, MOOD_REACH + MOOD_STEP * _run.floor_index))
	var margin := UiKit.margins(48, 12, 48, 12)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	column.add_child(_header())

	var map := UiKit.margins(28, 14, 28, 0)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(map)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	map.add_child(page)
	page.add_child(RouteMap.new().setup(_run))

	var encounter := _run.current_encounter()
	var kind: String = encounter.get("kind", "normal")
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	title_row.add_child(UiKit.heading("Next battle: %s" % encounter["name"], 32, Palette.INK))
	if kind != "normal":
		title_row.add_child(UiKit.heading(kind.capitalize(), 24, Palette.WAX if kind == "boss" else Palette.BRASS.darkened(0.45)))
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(title_row)

	var deck := _run.enemy_deck()
	var hint := UiKit.label(encounter["hint"], 20, Palette.INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(hint)
	if encounter["tower"]:
		var tower := UiKit.label("Energy Tower in the middle. " + EnergyTower.text_of(_run.tower_config()), 18, InfoPanel.TOWER)
		tower.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(tower)
	var summary := UiKit.label("%d cards, %d energy total. Openers deploy first, Reserves last, the rest shuffled." % [deck.size(), _deck_cost(deck)], 18, Palette.INK_SOFT)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(summary)
	var space := Control.new()
	space.custom_minimum_size.y = 8
	page.add_child(space)
	var enemies := HFlowContainer.new()
	enemies.alignment = FlowContainer.ALIGNMENT_CENTER
	enemies.add_theme_constant_override("h_separation", 14)
	enemies.add_theme_constant_override("v_separation", 10)
	var defs: Dictionary = _run.data["units"]
	for entry in UiKit.group_cards(deck, defs):
		enemies.add_child(CardView.new().setup(entry["id"], defs, 1, entry["count"], "small"))
	page.add_child(enemies)

	if _run.last_damage > 0:
		var loss := UiKit.label("Your last battle was lost: the army took %d damage and found %d gold." % [_run.last_damage, _run.last_gold], 18, Palette.WAX)
		loss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(loss)

	var fight := UiKit.button("  Fight!  ", func() -> void: fight_pressed.emit(), 28, true)
	fight.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(fight)


func _header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(UiKit.heading("Floor %d of %d" % [_run.floor_index + 1, _run.floor_count()], 24))
	row.add_child(UiKit.gap(14))
	row.add_child(Badge.new().setup("heart", "", 24))
	row.add_child(UiKit.heading("%d / %d" % [_run.hp, _run.max_hp], 24))
	row.add_child(UiKit.gap(4))
	row.add_child(Badge.new().setup("coin", "", 24))
	row.add_child(UiKit.heading(str(_run.gold), 24, Palette.ELITE))
	row.add_child(UiKit.gap(14))
	row.add_child(RelicRow.new().setup(_run.data["relics"], _run.relics, 38.0))
	row.add_child(UiKit.spacer(false))
	row.add_child(UiKit.button(Touch.with_key("Deck (%d)" % _run.deck.size(), "D"), func() -> void: deck_pressed.emit(), 16))
	return row


func _deck_cost(deck: Array) -> int:
	var total := 0
	for id in deck:
		total += int(_run.data["units"][id].get("cost", 0))
	return total
