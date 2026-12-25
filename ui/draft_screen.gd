class_name DraftScreen
extends Control
## Card pick: one of the offers. After a win it can be skipped to heal; at the start of a run it cannot.

signal picked(id: String)
signal skipped
signal deck_pressed

const Badge := preload("res://ui/badge.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")

var _run: RunState
var _offers: Array[String] = []
var _is_start := false


func setup(run: RunState, offers: Array[String], is_start := false) -> DraftScreen:
	_run = run
	_offers = offers
	_is_start = is_start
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
	header.add_child(UiKit.gap(14))
	header.add_child(RelicRow.new().setup(_run.data["relics"], _run.relics, 38.0))
	header.add_child(UiKit.spacer(false))
	header.add_child(UiKit.button("Deck (%d)  [D]" % _run.deck.size(), func() -> void: deck_pressed.emit(), 16))
	column.add_child(header)

	column.add_child(Ribbon.new().setup("Choose your first card" if _is_start else "Victory!", 46))
	var subtitle_text := "It joins your starting deck for the whole run" if _is_start else "Choose a card to add to your deck"
	if _run.reward_min_rarity() != "common":
		subtitle_text += "  (elite reward: uncommon or better)"
	if _run.relic_effects().has("draft_copies"):
		subtitle_text += "  (Silver Mirror: you get two copies)"
	var subtitle := UiKit.label(subtitle_text, 20, Palette.INK)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	var offers_row := HBoxContainer.new()
	offers_row.alignment = BoxContainer.ALIGNMENT_CENTER
	offers_row.add_theme_constant_override("separation", 24)
	var defs: Dictionary = _run.data["units"]
	for id in _offers:
		var card := CardView.new().setup(id, defs, 0, 1, "large", true)
		card.pressed.connect(func(card_id: String) -> void: picked.emit(card_id))
		offers_row.add_child(card)
	column.add_child(offers_row)
	column.add_child(UiKit.spacer())

	var next := _run.current_encounter()
	var ahead := UiKit.label("Next battle: %s. %s" % [next["name"], next["hint"]], 18)
	ahead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(ahead)
	if _is_start:
		return
	var skip := UiKit.button("Skip and heal %d HP" % RunState.SKIP_HEAL, func() -> void: skipped.emit(), 18)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(skip)
