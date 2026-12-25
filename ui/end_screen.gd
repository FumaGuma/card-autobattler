class_name EndScreen
extends Control

signal new_run_pressed
signal deck_pressed

var _run: RunState


func setup(run: RunState) -> EndScreen:
	_run = run
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background())
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	add_child(column)

	var won := _run.is_victory()
	var title := UiKit.label("VICTORY" if won else "DEFEAT", 72, Palette.ELITE if won else Palette.HP)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var detail := "The Warlord falls. Your %d-card army holds the field with %d HP left." % [_run.deck.size(), _run.hp]
	if not won:
		var floor_name: String = _run.encounters()[_run.floor_index - 1]["name"]
		detail = "Your army was broken on floor %d (%s)." % [_run.floor_index, floor_name]
	var detail_label := UiKit.label(detail, 20, Palette.MUTED)
	detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(detail_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	buttons.add_child(UiKit.button("View final deck", func() -> void: deck_pressed.emit(), 18))
	buttons.add_child(UiKit.button("New run", func() -> void: new_run_pressed.emit(), 18))
	column.add_child(buttons)
