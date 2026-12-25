extends Control
## The shop between battles: cards, relics, rerolls and card removal, all for gold.

signal left
signal dismiss_pressed
signal deck_pressed

const Badge := preload("res://ui/badge.gd")
const FactionRow := preload("res://ui/faction_row.gd")
const RelicIcon := preload("res://ui/relic_icon.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")
const Shop := preload("res://sim/shop.gd")
const RELIC_SIZE := Vector2(430, 128)
## Laid over what the player can't afford.
const TOO_DEAR := Color(0.78, 0.75, 0.72)

var _shop: Shop
var _run: RunState
var _page: Control


func setup(shop: Shop) -> Control:
	_shop = shop
	_run = shop.run
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(Rect2(48, 92, 1184, 512)))
	_show_page()


## Builds everything anew, since each purchase changes the gold and with it what is affordable.
func _show_page() -> void:
	if _page:
		_page.queue_free()
	_page = UiKit.margins(48, 12, 48, 12)
	add_child(_page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_page.add_child(column)
	column.add_child(_header())
	column.add_child(Ribbon.new().setup(_shop.kind["name"], 34, Palette.TEAL_CLOTH))

	# Without cards, the relics get their place.
	var only_relics := _shop.cards.is_empty()
	var cards_row := _row(24)
	for i in _shop.cards.size():
		cards_row.add_child(_card_offer(i))
	if only_relics:
		cards_row.add_child(_relic_shelves())
	column.add_child(cards_row)

	var lower := _row(18)
	for i in 0 if only_relics else _shop.relics.size():
		lower.add_child(_relic_offer(i))
	lower.add_child(_services())
	column.add_child(lower)
	column.add_child(UiKit.spacer())

	# Side by side, which leaves room for the longest cards.
	var footer := _row(24)
	var ahead := UiKit.label(_run.ahead_text(), 18)
	ahead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ahead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ahead.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Clear of the candles in the corners.
	footer.add_child(UiKit.gap(4))
	footer.add_child(ahead)
	footer.add_child(UiKit.button("  Leave the shop  ", func() -> void: left.emit(), 22, true))
	footer.add_child(UiKit.gap(4))
	column.add_child(footer)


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


func _row(separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", separation)
	return row


func _card_offer(index: int) -> Control:
	var id := _shop.cards[index]
	if id.is_empty():
		return _sold(CardView.SIZES["small"] + Vector2(0, 54 if Touch.on else 42))
	var price := _shop.card_price(id)
	var buy := func() -> void: _after(_shop.buy_card(index))
	var offer := VBoxContainer.new()
	offer.add_theme_constant_override("separation", 8)
	var affordable := _shop.can_afford(price)
	var card := CardView.new().setup(id, _run.data["units"], 0, 1, "small", affordable)
	card.pressed.connect(func(_id: String) -> void: buy.call())
	card.self_modulate = Color.WHITE if affordable else TOO_DEAR
	offer.add_child(card)
	# Keeps the prices in line under cards of different heights.
	offer.add_child(UiKit.spacer())
	offer.add_child(_price_button("%d gold" % price, buy, affordable))
	return offer


func _relic_shelves() -> Control:
	var shelves := GridContainer.new()
	shelves.columns = 2
	shelves.add_theme_constant_override("h_separation", 24)
	shelves.add_theme_constant_override("v_separation", 18)
	for i in _shop.relics.size():
		shelves.add_child(_relic_offer(i))
	return shelves


func _relic_offer(index: int) -> Control:
	var id := _shop.relics[index]
	if id.is_empty():
		return _sold(RELIC_SIZE)
	var def: Dictionary = _run.data["relics"][id]
	var affordable := _shop.can_afford(_shop.relic_price())
	var panel := PanelContainer.new()
	panel.custom_minimum_size = RELIC_SIZE
	panel.self_modulate = Color.WHITE if affordable else TOO_DEAR
	var style := UiKit.panel_style(Palette.PAPER, Palette.BRASS.darkened(0.3), 3, 9)
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 5
	style.shadow_offset = Vector2(2, 4)
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(RelicIcon.new().setup(def, 72.0, false))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", -2)
	row.add_child(texts)
	texts.add_child(UiKit.heading(def["name"], 22, Palette.INK))
	texts.add_child(UiKit.titled_text("", RelicIcon.text_of(def), 16))
	var buy := _price_button("%d gold" % _shop.relic_price(), func() -> void: _after(_shop.buy_relic(index)), affordable)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(buy)
	return panel


func _services() -> Control:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	column.add_child(_price_button("Reroll: %d gold" % _shop.reroll_price(), func() -> void: _after(_shop.reroll()), _shop.can_afford(_shop.reroll_price()), 20))
	column.add_child(_price_button("Your crown lets nobody leave" if _shop.run.forbids_dismissal() else "Dismiss a unit: %d gold" % _shop.dismiss_price(), func() -> void: dismiss_pressed.emit(), _shop.can_dismiss(), 20))
	return column


func _price_button(text: String, on_press: Callable, affordable: bool, font_size := 17) -> Button:
	var button := UiKit.button(text, on_press, font_size)
	button.disabled = not affordable
	return button


## `room` is the size of what was sold, which keeps the rows in place.
func _sold(room: Vector2) -> Control:
	var label := UiKit.heading("Sold", 24, Color(Palette.INK_SOFT, 0.6))
	label.custom_minimum_size = room
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _after(changed: bool) -> void:
	if changed:
		_show_page()
