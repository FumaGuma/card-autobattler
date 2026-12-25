class_name EndScreen
extends Control

signal new_run_pressed
signal deck_pressed

const RelicRow := preload("res://ui/relic_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")
const RouteMap := preload("res://ui/route_map.gd")

var _run: RunState


func setup(run: RunState) -> EndScreen:
	_run = run
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(Rect2(230, 150, 820, 420)))
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	add_child(column)

	var won := _run.is_victory()
	column.add_child(Ribbon.new().setup("Victory" if won else "Defeat", 64, Palette.BRASS.darkened(0.35) if won else Palette.WAX))
	var detail := "%s falls. Your %d-card army holds the field with %d HP left." % [_run.encounters()[-1]["name"], _run.deck.size(), _run.hp]
	if not won:
		var floor_name: String = _run.encounters()[_run.floor_index - 1]["name"]
		detail = "Your army was broken on floor %d (%s)." % [_run.floor_index, floor_name]
	var detail_label := UiKit.label(detail, 22, Palette.INK)
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(detail_label)

	var route := RouteMap.new().setup(_run, -1 if won else _run.floor_index - 1)
	route.custom_minimum_size.x = 760
	route.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(route)

	if not _run.relics.is_empty():
		var relics := RelicRow.new().setup(_run.data["relics"], _run.relics, 46.0)
		relics.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(relics)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	buttons.add_child(UiKit.button("View final deck", func() -> void: deck_pressed.emit(), 20))
	buttons.add_child(UiKit.button("New run", func() -> void: new_run_pressed.emit(), 20, true))
	column.add_child(buttons)
