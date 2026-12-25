class_name BattleHud
extends CanvasLayer

signal continue_pressed
signal speed_changed(value: float)

const EnergyBar := preload("res://ui/energy_bar.gd")
const PREVIEW_SIZE := 3
const PANEL_WIDTH := 390.0
const PLAYED_SLIDE := 58.0
const CARD_SIZE := Vector2((PANEL_WIDTH - 16) / PREVIEW_SIZE, 46)
const CARD_STEP := CARD_SIZE.x + 4.0
const SPEEDS := [1.0, 2.0, 4.0]
const RESULT_TEXT := {0: "VICTORY", 1: "DEFEAT", 2: "DRAW"}

var titles: Array = ["Your army", "Enemy"]

var _titles: Array[Label] = []
var _energy_bars: Array[EnergyBar] = []
var _energy_labels: Array[Label] = []
var _card_labels: Array = []
var _card_panels: Array = []
## Cards each side has played so far, to notice new ones.
var _played := [0, 0]
## Of those, how many have left the preview row. The row only moves up once played cards are out of the way.
var _departed := [0, 0]
## Played cards per side whose animation still holds the row in place.
var _waiting := [0, 0]
var _card_rows: Array[Control] = []
var _slides: Array[Tween] = [null, null]
var _anim_speed := 1.0
var _root: Control
var _timer_label: Label
var _seed_label: Label
var _result_box: ColorRect
var _result_label: Label
var _result_detail: Label


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_root = root
	for side in 2:
		root.add_child(_build_side_panel(side))
	root.add_child(_build_center_panel())
	root.add_child(_build_result())


func refresh(sim: BattleSim) -> void:
	for side in 2:
		var state := sim.sides[side]
		_titles[side].text = "%s   %d cards left · %d on field" % [titles[side], state.draw_pile.size(), sim.alive_count(side)]
		_energy_bars[side].set_energy(state.energy, state.max_energy)
		_energy_labels[side].text = "%4.1f / %d" % [state.energy, int(state.max_energy)]
		if _waiting[side] == 0 and _departed[side] < _played[side]:
			_advance_row(side)
		while _played[side] < state.discard.size():
			_show_played(side, sim.defs[state.discard[_played[side]]])
			_played[side] += 1
		var gone: int = _played[side] - _departed[side]
		var upcoming: Array[String] = state.discard.slice(_departed[side])
		upcoming.append_array(state.peek(PREVIEW_SIZE))
		var labels: Array = _card_labels[side]
		for i in PREVIEW_SIZE:
			var label: Label = labels[i]
			if i < gone:
				label.text = ""
				continue
			if i >= upcoming.size():
				label.text = "deck empty" if i == 0 else ""
				continue
			var def: Dictionary = sim.defs[upcoming[i]]
			label.text = "%s\ncost %d" % [def["name"], int(def["cost"])]
	var remaining := maxf(0.0, BattleSim.TIME_LIMIT - sim.elapsed())
	_timer_label.text = "%d:%02d" % [floori(remaining / 60.0), int(remaining) % 60]
	_seed_label.text = "seed %d" % sim.seed_value
	_result_box.visible = sim.is_finished()
	if sim.is_finished():
		_result_label.text = RESULT_TEXT[sim.winner]
		_result_detail.text = _result_line(sim)


## The played card pops out of its preview slot, absorbs the energy it cost and drops toward the field.
func _show_played(side: int, def: Dictionary) -> void:
	var slot := mini(_played[side] - _departed[side], PREVIEW_SIZE - 1)
	var at := _card_rows[side].global_position + Vector2(slot * CARD_STEP, 0)
	_waiting[side] += 1
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiKit.panel_style(Palette.ENERGY.darkened(0.6), Palette.ENERGY, 2, 6)
	style.set_content_margin_all(0)
	style.shadow_color = Color(Palette.ENERGY, 0.35)
	style.shadow_size = 6
	card.add_theme_stylebox_override("panel", style)
	var label := UiKit.label("%s\n-%d energy" % [def["name"], int(def["cost"])], 13)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(label)
	_root.add_child(card)
	card.global_position = at
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	_energy_bars[side].speed = _anim_speed
	_energy_bars[side].spend(float(def["cost"]), at + CARD_SIZE * 0.5)

	var tween := card.create_tween().set_speed_scale(_anim_speed)
	tween.tween_interval(0.25)
	tween.tween_property(card, "scale", Vector2.ONE * 1.12, 0.1).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "scale", Vector2.ONE, 0.12)
	tween.tween_property(card, "position:y", at.y + PLAYED_SLIDE, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(card, "modulate:a", 0.0, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_callback(func() -> void: _waiting[side] -= 1).set_delay(0.15)
	tween.tween_callback(card.queue_free)


## Once every played card has cleared its slot, the rest of the queue slides left to fill the gap.
func _advance_row(side: int) -> void:
	var count: int = _played[side] - _departed[side]
	_departed[side] = _played[side]
	if _slides[side]:
		_slides[side].kill()
	_place_cards(1.0, side, count)
	_slides[side] = create_tween().set_speed_scale(_anim_speed)
	_slides[side].tween_method(_place_cards.bind(side, count), 1.0, 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## `shift` runs from 1 (cards still `count` slots to the right) to 0 (in place). Newly revealed cards fade in.
func _place_cards(shift: float, side: int, count: int) -> void:
	for i in PREVIEW_SIZE:
		var panel: PanelContainer = _card_panels[side][i]
		panel.position.x = (i + shift * count) * CARD_STEP
		panel.modulate.a = 1.0 - shift if i + count >= PREVIEW_SIZE else 1.0


func _result_line(sim: BattleSim) -> String:
	match sim.winner:
		BattleSim.Result.PLAYER:
			return "Your army survives with %d value left" % sim.army_value(0)
		BattleSim.Result.ENEMY:
			return "Surviving enemies deal %d damage to your run" % sim.army_value(1)
	return "Both armies are spent"


func _build_side_panel(side: int) -> Control:
	var box := VBoxContainer.new()
	box.position = Vector2(16, 10) if side == 0 else Vector2(1280 - 16 - PANEL_WIDTH, 10)
	box.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	box.add_theme_constant_override("separation", 4)

	var title := Label.new()
	title.text = titles[side]
	title.add_theme_color_override("font_color", Palette.SIDE[side])
	box.add_child(title)
	_titles.append(title)

	var energy_row := HBoxContainer.new()
	energy_row.add_theme_constant_override("separation", 8)
	var bar := EnergyBar.new()
	bar.custom_minimum_size = Vector2(PANEL_WIDTH - 90, 18)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	energy_row.add_child(bar)
	var energy_label := Label.new()
	energy_row.add_child(energy_label)
	box.add_child(energy_row)
	_energy_bars.append(bar)
	_energy_labels.append(energy_label)

	var cards_row := Control.new()
	cards_row.custom_minimum_size = Vector2(PANEL_WIDTH, CARD_SIZE.y)
	var labels := []
	var panels := []
	for i in PREVIEW_SIZE:
		var panel := PanelContainer.new()
		panel.position.x = i * CARD_STEP
		panel.size = CARD_SIZE
		panel.custom_minimum_size = CARD_SIZE
		var style := _flat(Color(0, 0, 0, 0.55 if i == 0 else 0.35))
		if i == 0:
			style.border_color = Palette.SIDE[side]
			style.set_border_width_all(2)
		panel.add_theme_stylebox_override("panel", style)
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 13)
		if i > 0:
			label.modulate.a = 0.7
		panel.add_child(label)
		cards_row.add_child(panel)
		panels.append(panel)
		labels.append(label)
	box.add_child(cards_row)
	_card_labels.append(labels)
	_card_panels.append(panels)
	_card_rows.append(cards_row)
	return box


func _build_center_panel() -> Control:
	var box := VBoxContainer.new()
	box.position = Vector2(640 - 110, 10)
	box.custom_minimum_size = Vector2(220, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER

	_timer_label = Label.new()
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 24)
	box.add_child(_timer_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var group := ButtonGroup.new()
	for value: float in SPEEDS:
		var button := Button.new()
		button.text = "%dx" % int(value)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = value == 1.0
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void:
			# Card animations speed up less than the battle does, so they stay readable at 4x.
			_anim_speed = sqrt(value)
			speed_changed.emit(value))
		buttons.add_child(button)
	box.add_child(buttons)
	var hint := Label.new()
	hint.text = "D: view deck"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Palette.MUTED
	box.add_child(hint)

	_seed_label = Label.new()
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed_label.add_theme_font_size_override("font_size", 11)
	_seed_label.modulate.a = 0.6
	box.add_child(_seed_label)
	return box


func _build_result() -> Control:
	_result_box = ColorRect.new()
	_result_box.color = Color(0, 0, 0, 0.55)
	_result_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_box.visible = false
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_box.add_child(column)

	_result_label = Label.new()
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.add_theme_font_size_override("font_size", 72)
	_result_label.add_theme_constant_override("outline_size", 12)
	_result_label.add_theme_color_override("font_outline_color", Color.BLACK)
	column.add_child(_result_label)

	_result_detail = Label.new()
	_result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_detail.add_theme_font_size_override("font_size", 22)
	_result_detail.add_theme_constant_override("outline_size", 8)
	_result_detail.add_theme_color_override("font_outline_color", Color.BLACK)
	column.add_child(_result_detail)

	var continue_button := UiKit.button("Continue", func() -> void: continue_pressed.emit(), 22)
	continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(continue_button)
	return _result_box


func _flat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style
