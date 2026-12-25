extends Control
## Picks one card out of the deck: to send it away for good after an elite or in a shop, or to train a double at an event.

signal picked(id: String)
signal skipped

const CardGrid := preload("res://ui/card_grid.gd")
const FactionRow := preload("res://ui/faction_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")

var _run: RunState
var _skip_text := ""
var _title := ""
var _subtitle := ""


func setup(run: RunState, skip_text := "Keep them all", title := "Dismiss a unit", subtitle := "One copy leaves your deck for good, and a smaller deck focuses your strategy") -> Control:
	_run = run
	_skip_text = skip_text
	_title = title
	_subtitle = subtitle
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(Rect2(48, 116, 1184, 584)))
	var margin := UiKit.margins(48, 12, 48, 40)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var defs: Dictionary = _run.data["units"]
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(UiKit.heading("%d cards" % _run.deck.size(), 24))
	header.add_child(UiKit.gap(14))
	header.add_child(FactionRow.new().setup(_run.deck, defs))
	header.add_child(UiKit.spacer(false))
	header.add_child(UiKit.button(_skip_text, func() -> void: skipped.emit(), 18))
	column.add_child(header)

	column.add_child(Ribbon.new().setup(_title, 40, Palette.BRASS.darkened(0.45)))
	var subtitle := UiKit.label(_subtitle, 20, Palette.INK)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	var grid := CardGrid.new()
	column.add_child(grid)
	grid.show_cards(_run.deck, defs, true)
	grid.pressed.connect(func(id: String) -> void: picked.emit(id))
