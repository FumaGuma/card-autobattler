class_name DeckViewer
extends CanvasLayer
## Full-screen roster of the current deck. Pauses the game while open; D or Esc closes it.

var _defs: Dictionary = {}
var _title: Label
var _grid: GridContainer


func setup(defs: Dictionary) -> DeckViewer:
	_defs = defs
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
	header.add_child(UiKit.spacer(false))
	header.add_child(UiKit.button("Close  [D / Esc]", close, 16))
	column.add_child(header)
	column.add_child(UiKit.label("Each battle shuffles your deck. Openers deploy first, Reserves last. A card deploys as soon as you have its energy.", 16, Palette.MUTED))
	var space := Control.new()
	# Keeps the cards and their gems below the line drawn along the edge of the map.
	space.custom_minimum_size.y = 26
	column.add_child(space)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.style_scroll(scroll)
	var inset := UiKit.margins(14, 0, 10, 0)
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(inset)
	inset.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	# Room for the gems that stick out of the cards, which the scroll area would cut off.
	var room := UiKit.margins(0, 14, 0, 10)
	scroll.add_child(room)
	room.add_child(_grid)


func open(deck: Array) -> void:
	for child in _grid.get_children():
		child.queue_free()
	var total_cost := 0
	for id in deck:
		total_cost += int(_defs[id].get("cost", 0))
	_title.text = "Your deck: %d cards, %d energy total" % [deck.size(), total_cost]
	for entry in UiKit.group_cards(deck, _defs):
		_grid.add_child(CardView.new().setup(entry["id"], _defs, 0, entry["count"], "small"))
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
