extends Control
## Relic pick: one of three at an event, or the one a battle brought. It cannot be skipped.

signal picked(id: String)
signal deck_pressed

const CardDeal := preload("res://ui/card_deal.gd")
const Badge := preload("res://ui/badge.gd")
const RelicCard := preload("res://ui/relic_card.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")

var _run: RunState
var _offers: Array[String] = []


func setup(run: RunState, offers: Array[String]) -> Control:
	_run = run
	_offers = offers
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(Rect2(210, 116, 860, 452)))
	var margin := UiKit.margins(48, 12, 48, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var defs: Dictionary = _run.data["relics"]
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(Badge.new().setup("heart", "", 24))
	header.add_child(UiKit.heading("%d / %d" % [_run.hp, _run.max_hp], 24))
	header.add_child(UiKit.gap(4))
	header.add_child(Badge.new().setup("coin", "", 24))
	header.add_child(UiKit.heading(str(_run.gold), 24, Palette.ELITE))
	header.add_child(UiKit.gap(14))
	var kept := RelicRow.new().setup(defs, _run.relics, 38.0)
	header.add_child(kept)
	header.add_child(UiKit.spacer(false))
	header.add_child(UiKit.button(Touch.with_key("Deck (%d)" % _run.deck.size(), "D"), func() -> void: deck_pressed.emit(), 16))
	column.add_child(header)

	var cursed: bool = defs[_offers[0]].get("cursed", false)
	var title := "Choose your curse" if cursed else "Choose a relic" if _offers.size() > 1 else "You found a relic"
	column.add_child(Ribbon.new().setup(title, 46, Palette.WAX if cursed else Palette.TEAL_CLOTH))
	var subtitle := UiKit.label("It stays with your army for the whole run, for better and for worse" if cursed else "It helps your army for the whole run", 20, Palette.INK)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	var offers_row := HBoxContainer.new()
	offers_row.alignment = BoxContainer.ALIGNMENT_CENTER
	offers_row.add_theme_constant_override("separation", 24)
	var deal := CardDeal.new()
	var cards: Array[Control] = []
	var gleams: Array[Color] = []
	for id in _offers:
		var card := RelicCard.new()
		card.setup(id, defs[id])
		# It joins the end of the row of relics.
		card.pressed.connect(func(relic_id: String) -> void: deal.pick(card, relic_id, kept.global_position + Vector2(kept.size.x + 24.0, 19.0)))
		cards.append(card)
		gleams.append(Color.TRANSPARENT)
		offers_row.add_child(card)
	column.add_child(offers_row)
	deal.done.connect(func(id: String) -> void: picked.emit(id))
	add_child(deal.setup(cards, gleams))
