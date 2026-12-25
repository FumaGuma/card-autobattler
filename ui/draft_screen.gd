class_name DraftScreen
extends Control
## Card pick: one of the offers. After a win it can be skipped; at the start of a run it cannot.

signal picked(id: String)
signal skipped
signal deck_pressed
signal trial_pressed

const Badge := preload("res://ui/badge.gd")
const CardDeal := preload("res://ui/card_deal.gd")
const FactionRow := preload("res://ui/faction_row.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")
## Colors in which cards gleam once they are turned over, by rarity.
const GLEAMS := {"rare": Color(1.0, 0.84, 0.36), "uncommon": Color(0.62, 0.84, 1.0)}

var _run: RunState
var _offers: Array[String] = []
var _is_start := false
var _title := ""
var _deck_button: Button


func setup(run: RunState, offers: Array[String], is_start := false, title := "") -> DraftScreen:
	_run = run
	_offers = offers
	_is_start = is_start
	_title = title
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The map grows with the number of cards laid on it.
	var sheet_width := 56.0 + 268.0 * maxi(3, _offers.size())
	add_child(UiKit.background(Rect2(640.0 - sheet_width * 0.5, 116, sheet_width, 452)))
	var margin := UiKit.margins(48, 12, 48, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(Badge.new().setup("heart", "", 24))
	header.add_child(UiKit.heading("%d / %d" % [_run.hp, _run.max_hp], 24))
	header.add_child(UiKit.gap(4))
	header.add_child(Badge.new().setup("coin", "", 24))
	header.add_child(UiKit.heading(str(_run.gold), 24, Palette.ELITE))
	header.add_child(UiKit.gap(14))
	header.add_child(RelicRow.new().setup(_run.data["relics"], _run.relics, 38.0))
	header.add_child(UiKit.spacer(false))
	header.add_child(FactionRow.new().setup(_run.deck, _run.data["units"]))
	header.add_child(UiKit.gap(6))
	_deck_button = UiKit.button(Touch.with_key("Deck (%d)" % _run.deck.size(), "D"), func() -> void: deck_pressed.emit(), 16)
	header.add_child(_deck_button)
	column.add_child(header)

	column.add_child(Ribbon.new().setup("Choose your first card" if _is_start else "Victory!" if _title.is_empty() else _title, 46))
	var subtitle_text := "It joins your starting deck for the whole run"
	if not _title.is_empty():
		subtitle_text = "Choose a card to add to your deck"
	elif not _is_start:
		subtitle_text = "You earned %d gold. Choose one of these %s cards" % [_run.last_gold, _run.data["loot"][_run.loot_due]["name"]]
	if _title.is_empty() and _run.reward_min_rarity() != "common":
		subtitle_text += "  (elite reward: uncommon or better)"
	if _run.relic_effects().has("common_copies"):
		subtitle_text += "  (Silver Mirror: two copies of a common)"
	var subtitle := UiKit.label(subtitle_text, 20, Palette.INK)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	var offers_row := HBoxContainer.new()
	offers_row.alignment = BoxContainer.ALIGNMENT_CENTER
	offers_row.add_theme_constant_override("separation", 24)
	var defs: Dictionary = _run.data["units"]
	var deal := CardDeal.new()
	var cards: Array[Control] = []
	var gleams: Array[Color] = []
	for i in _offers.size():
		var id := _offers[i]
		var offer := VBoxContainer.new()
		offer.add_theme_constant_override("separation", 8)
		offers_row.add_child(offer)
		var card := CardView.new().setup(id, defs, 0, 1, "large", true)
		card.pressed.connect(func(card_id: String) -> void: deal.pick(card, card_id, _deck_button.get_global_rect().get_center()))
		cards.append(card)
		gleams.append(GLEAMS.get(defs[id].get("rarity", ""), Color.TRANSPARENT))
		offer.add_child(card)
	column.add_child(offers_row)
	deal.done.connect(func(id: String) -> void: picked.emit(id))
	add_child(deal.setup(cards, gleams))
	column.add_child(UiKit.spacer())

	var ahead := UiKit.label(_run.ahead_text(), 18)
	ahead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(ahead)
	if _is_start:
		var trial := UiKit.button("Testing ground", func() -> void: trial_pressed.emit(), 18)
		trial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(trial)
		return
	var skip := UiKit.button("Skip", func() -> void: skipped.emit(), 18)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(skip)
