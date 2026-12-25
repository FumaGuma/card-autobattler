extends MarginContainer
## Scrolling grid of small cards. Scrolls with the mouse wheel or a swipe; shaded edges show where there are more.

signal pressed(id: String)

const SHADE_HEIGHT := 44.0

var _grid: GridContainer
var _scroll: ScrollContainer
var _top_shade: TextureRect
var _bottom_shade: TextureRect


func _init() -> void:
	add_theme_constant_override("margin_left", 22)
	add_theme_constant_override("margin_right", 8)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(_scroll)
	var edges := Control.new()
	edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(edges)
	_top_shade = _shade(edges, Control.PRESET_TOP_WIDE)
	_bottom_shade = _shade(edges, Control.PRESET_BOTTOM_WIDE)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	# Room for the gems that stick out of the cards, which the scroll area would cut off.
	var room := UiKit.margins(0, 14, 0, 10)
	_scroll.add_child(room)
	room.add_child(_grid)


func show_cards(deck: Array, defs: Dictionary, clickable := false) -> void:
	for child in _grid.get_children():
		child.queue_free()
	for entry in UiKit.group_cards(deck, defs):
		var card := CardView.new().setup(entry["id"], defs, 0, entry["count"], "small", clickable)
		# Lets the mouse wheel and swipes through to the scroll area.
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.pressed.connect(func(id: String) -> void: pressed.emit(id))
		_grid.add_child(card)
	_scroll.scroll_vertical = 0


func card_of(id: String) -> CardView:
	for card: CardView in _grid.get_children():
		if card.unit_id == id and not card.is_queued_for_deletion():
			return card
	return null


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var bar := _scroll.get_v_scroll_bar()
	_top_shade.modulate.a = clampf(bar.value / SHADE_HEIGHT, 0.0, 1.0)
	_bottom_shade.modulate.a = clampf((bar.max_value - bar.page - bar.value) / SHADE_HEIGHT, 0.0, 1.0)


## A soft shadow along the top or bottom of the cards, darkest at the edge.
func _shade(parent: Control, side: Control.LayoutPreset) -> TextureRect:
	var fade := Gradient.new()
	fade.set_color(0, Color(Palette.INK, 0.75))
	fade.set_color(1, Color(Palette.INK, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.width = 4
	texture.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = texture
	shade.flip_v = side == Control.PRESET_BOTTOM_WIDE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(side)
	if shade.flip_v:
		shade.offset_top = -SHADE_HEIGHT
	else:
		shade.offset_bottom = SHADE_HEIGHT
	return shade
