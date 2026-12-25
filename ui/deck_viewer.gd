class_name DeckViewer
extends CanvasLayer
## Full-screen roster of the current deck. Pauses the game while open; D, Esc or the phone's back button closes it.

const CardGrid := preload("res://ui/card_grid.gd")
const FactionRow := preload("res://ui/faction_row.gd")

var _defs: Dictionary = {}
var _field_cards := 0
var _title: Label
var _factions: HBoxContainer
var _grid: CardGrid


## `field_cards` is how many cards are drawn for a battle, 0 for the whole deck.
func setup(defs: Dictionary, field_cards := 0) -> DeckViewer:
	_defs = defs
	_field_cards = field_cards
	return self


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	var table := UiKit.background(Rect2(48, 104, 1184, 584))
	table.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(table)
	var margin := UiKit.margins(48, 14, 48, 40)
	table.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)

	var header := HBoxContainer.new()
	_title = UiKit.heading("", 30)
	header.add_child(_title)
	header.add_child(UiKit.gap(18))
	_factions = HBoxContainer.new()
	header.add_child(_factions)
	header.add_child(UiKit.spacer(false))
	header.add_child(UiKit.button(Touch.with_key("Close", "D / Esc"), close, 16))
	column.add_child(header)
	column.add_child(UiKit.label(("Each battle draws %d random cards from your deck. " % _field_cards if _field_cards > 0 else "Each battle shuffles your deck. ") + "Openers deploy first, Reserves last. A card deploys as soon as you have its energy.", 16, Palette.MUTED))
	var space := Control.new()
	# Keeps the cards and their gems below the line drawn along the edge of the map.
	space.custom_minimum_size.y = 26
	column.add_child(space)

	_grid = CardGrid.new()
	column.add_child(_grid)


func open(deck: Array) -> void:
	var total_cost := 0
	for id in deck:
		total_cost += int(_defs[id].get("cost", 0))
	_title.text = "Your deck: %d cards, %d energy total" % [deck.size(), total_cost]
	for child in _factions.get_children():
		child.queue_free()
	_factions.add_child(FactionRow.new().setup(deck, _defs))
	_grid.show_cards(deck, _defs)
	visible = true
	get_tree().paused = true


func close() -> void:
	visible = false
	get_tree().paused = false


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and (key.keycode == KEY_D or key.keycode == KEY_ESCAPE):
		close()
		get_viewport().set_input_as_handled()
