class_name RunScreen
extends Control
## Between stops: the map with its roads, and a preview of the stop that is chosen on it.

## The army has arrived at a stop in the next column.
signal stop_chosen(row: int)
signal deck_pressed

const Badge := preload("res://ui/badge.gd")
const BattleMood := preload("res://view/battle_mood.gd")
const FactionRow := preload("res://ui/faction_row.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const RouteMap := preload("res://ui/route_map.gd")
const StopPreview := preload("res://ui/stop_preview.gd")
const SHEET := Rect2(48, 70, 1184, 626)
const PREVIEW_HEIGHT := 176.0
## Where the boss waits on the map, and how far its mood reaches from there: at first, and more with each stop.
const BOSS_AT := Vector2(1160, 270)
const MOOD_REACH := 300.0
const MOOD_STEP := 50.0

var _run: RunState
var _map: RouteMap
var _preview_box: Control
var _row := -1
var _leaving := false


func setup(run: RunState) -> RunScreen:
	_run = run
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(SHEET))
	add_child(BattleMood.new().setup(_run.boss()["name"], SHEET, BOSS_AT, MOOD_REACH + MOOD_STEP * _run.trail.size()))
	var margin := UiKit.margins(48, 12, 48, 34)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	column.add_child(_header())

	var inside := UiKit.margins(30, 18, 30, 0)
	inside.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(inside)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	inside.add_child(page)
	_map = RouteMap.new().setup(_run)
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.picked.connect(_choose)
	_map.confirmed.connect(_set_out)
	_map.arrived.connect(func() -> void: stop_chosen.emit(_row))
	page.add_child(_map)
	if _run.last_damage > 0:
		var loss := UiKit.label("Your last battle was lost: the army took %d damage and found %d gold." % [_run.last_damage, _run.last_gold], 18, Palette.WAX)
		loss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(loss)
	_preview_box = MarginContainer.new()
	_preview_box.custom_minimum_size.y = PREVIEW_HEIGHT
	page.add_child(_preview_box)
	_choose(_run.reachable()[0])


func _choose(row: int) -> void:
	if _leaving or row == _row:
		return
	_row = row
	_map.choose(row)
	for child in _preview_box.get_children():
		child.queue_free()
	var preview := StopPreview.new().setup(_run, _run.columns[_run.trail.size()][row])
	preview.go_pressed.connect(_set_out)
	_preview_box.add_child(preview)


func _set_out() -> void:
	if not _leaving:
		_leaving = true
		_map.set_out()


func _header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(Badge.new().setup("heart", "", 24))
	row.add_child(UiKit.heading("%d / %d" % [_run.hp, _run.max_hp], 24))
	row.add_child(UiKit.gap(4))
	row.add_child(Badge.new().setup("coin", "", 24))
	row.add_child(UiKit.heading(str(_run.gold), 24, Palette.ELITE))
	row.add_child(UiKit.gap(14))
	row.add_child(RelicRow.new().setup(_run.data["relics"], _run.relics, 38.0))
	row.add_child(UiKit.spacer(false))
	row.add_child(FactionRow.new().setup(_run.deck, _run.data["units"]))
	row.add_child(UiKit.gap(6))
	row.add_child(UiKit.button(Touch.with_key("Deck (%d)" % _run.deck.size(), "D"), func() -> void: deck_pressed.emit(), 16))
	return row
