class_name BattleHud
extends CanvasLayer

## The result has been shown: the victory popup closed itself, or the player pressed Continue.
signal result_closed
signal speed_changed(value: float)
signal deck_pressed

const VictoryPopup := preload("res://ui/victory_popup.gd")
const ArmyPlate := preload("res://ui/army_plate.gd")
const BattleClock := preload("res://ui/battle_clock.gd")
const EnergyBar := preload("res://ui/energy_bar.gd")
const EnergyCount := preload("res://ui/energy_count.gd")
const QueueCard := preload("res://ui/queue_card.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")
const PREVIEW_SIZE := 3
const PANEL_WIDTH := 390.0
const PLATE_HEIGHT := 32.0
const PLAYED_SLIDE := 58.0
const CARD_SIZE := Vector2((PANEL_WIDTH - 16) / PREVIEW_SIZE, 46)
const CARD_STEP := CARD_SIZE.x + 4.0
const SPEEDS := [1.0, 2.0, 4.0]
const RESULT_TEXT := {1: "Defeat", 2: "Draw"}

var titles: Array = ["Your army", "Enemy"]

var _plates: Array[ArmyPlate] = []
var _energy_bars: Array[EnergyBar] = []
var _energy_counts: Array[EnergyCount] = []
var _cards: Array = []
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
var _relic_row: RelicRow
var _clock: BattleClock
var _seed_label: Label
## Says when lost ground starts to burn, and then whose camp does.
var _ground_label: Label
var _result_shown := false
var _result_box: ColorRect
var _result_ribbon: Ribbon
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
	_ground_label = UiKit.heading("", 20)
	_ground_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ground_label.position = Vector2(400, 128)
	_ground_label.size = Vector2(480, 28)
	_ground_label.add_theme_constant_override("outline_size", 6)
	_ground_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	root.add_child(_ground_label)
	root.add_child(_build_result())


## Your relics sit under your card queue and flash when they go off.
func show_relics(relic_defs: Dictionary, ids: Array) -> void:
	_relic_row = RelicRow.new().setup(relic_defs, ids, 38.0)
	_relic_row.position = Vector2(16, 126)
	_root.add_child(_relic_row)
	_root.move_child(_relic_row, 0)


## Lets the queued cards show their details on hover.
func set_defs(defs: Dictionary) -> void:
	for row: Array in _cards:
		for card: QueueCard in row:
			card.defs = defs


func refresh(sim: BattleSim) -> void:
	for side in 2:
		var state := sim.sides[side]
		_plates[side].show_counts(titles[side], state.draw_pile.size(), sim.alive_count(side))
		_energy_bars[side].set_energy(state.energy, state.max_energy)
		if _waiting[side] == 0 and _departed[side] < _played[side]:
			_advance_row(side)
		var paid := 0.0
		while _played[side] < state.played.size():
			var id := state.played[_played[side]]
			var cost := sim.card_cost(side, id)
			_show_played(side, sim.defs[id], cost)
			paid += cost
			_played[side] += 1
		_energy_counts[side].speed = _anim_speed
		_energy_counts[side].set_energy(state.energy, paid, state.max_energy)
		var gone: int = _played[side] - _departed[side]
		var upcoming: Array[String] = state.played.slice(_departed[side])
		upcoming.append_array(state.peek(PREVIEW_SIZE))
		for i in PREVIEW_SIZE:
			var card: QueueCard = _cards[side][i]
			if i < gone:
				card.show_note("")
			elif i >= upcoming.size():
				card.show_note("Shuffle" if i == upcoming.size() else "")
			else:
				card.show_card(sim.defs[upcoming[i]], sim.card_cost(side, upcoming[i]))
	_relic_row.show_triggers(sim.sides[0].relic_triggers)
	_clock.show_time(maxf(0.0, sim.time_limit() - sim.elapsed()), sim.time_limit())
	_show_ground(sim)
	_seed_label.text = "seed %d" % sim.seed_value
	if sim.is_finished() and not _result_shown:
		_result_shown = true
		if sim.winner == BattleSim.Result.PLAYER:
			var popup := VictoryPopup.new()
			popup.closed.connect(result_closed.emit)
			_root.add_child(popup)
			return
		_result_box.visible = true
		_result_ribbon.setup(RESULT_TEXT[sim.winner], 60)
		_result_detail.text = _result_line(sim)


func _show_ground(sim: BattleSim) -> void:
	var left := float(sim.siege["burn_after"]) - sim.elapsed()
	var burning := sim.burning_side()
	var color := Palette.CREAM
	if left > 0.0:
		_ground_label.text = "Lost ground burns in %d" % ceili(left)
	elif burning < 0:
		_ground_label.text = "Even ground"
	else:
		_ground_label.text = "You hold less ground: your camp burns!" if burning == 0 else "They hold less ground: their camp burns!"
		color = Palette.SIDE[burning].lightened(0.35)
	_ground_label.add_theme_color_override("font_color", color)


## The played card pops out of its preview slot, absorbs the energy it cost and drops toward the field.
func _show_played(side: int, def: Dictionary, cost: float) -> void:
	var slot := mini(_played[side] - _departed[side], PREVIEW_SIZE - 1)
	var at := _card_rows[side].global_position + Vector2(slot * CARD_STEP, 0)
	_waiting[side] += 1
	var card := QueueCard.new().setup(side, true, CARD_SIZE)
	card.show_card(def, cost)
	card.mark_played()
	_root.add_child(card)
	card.global_position = at
	card.pivot_offset = CARD_SIZE * 0.5
	_energy_bars[side].speed = _anim_speed
	_energy_bars[side].spend(cost, at + CARD_SIZE * 0.5)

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
		var panel: QueueCard = _cards[side][i]
		panel.position.x = (i + shift * count) * CARD_STEP
		panel.modulate.a = 1.0 - shift if i + count >= PREVIEW_SIZE else 1.0


func _result_line(sim: BattleSim) -> String:
	match sim.winner:
		BattleSim.Result.ENEMY:
			return "Your camp %s, which costs your run %d HP" % ["has fallen" if sim.camps[0].hp <= 0.0 else "is worse off at the end", sim.defeat_damage()]
	return "Both armies are spent"


func _build_side_panel(side: int) -> Control:
	var box := VBoxContainer.new()
	box.position = Vector2(16, 4) if side == 0 else Vector2(1280 - 16 - PANEL_WIDTH, 4)
	box.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	box.add_theme_constant_override("separation", 4)

	var plate: ArmyPlate = ArmyPlate.new().setup(side, titles[side], Vector2(PANEL_WIDTH, PLATE_HEIGHT))
	box.add_child(plate)
	_plates.append(plate)

	var energy_row := HBoxContainer.new()
	energy_row.add_theme_constant_override("separation", 12)
	var bar := EnergyBar.new()
	bar.custom_minimum_size = Vector2(PANEL_WIDTH - 90, 18)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	energy_row.add_child(bar)
	var energy_count := EnergyCount.new()
	energy_row.add_child(energy_count)
	box.add_child(energy_row)
	_energy_bars.append(bar)
	_energy_counts.append(energy_count)

	var cards_row := Control.new()
	cards_row.custom_minimum_size = Vector2(PANEL_WIDTH, CARD_SIZE.y)
	var cards := []
	for i in PREVIEW_SIZE:
		var card := QueueCard.new().setup(side, i == 0, CARD_SIZE)
		card.position.x = i * CARD_STEP
		cards_row.add_child(card)
		cards.append(card)
	box.add_child(cards_row)
	_cards.append(cards)
	_card_rows.append(cards_row)
	return box


func _build_center_panel() -> Control:
	var box := VBoxContainer.new()
	# On a phone the buttons are larger and the deck button sits beside them.
	var width := 300.0 if Touch.on else 220.0
	box.position = Vector2(640 - width * 0.5, 10)
	box.custom_minimum_size = Vector2(width, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER

	_clock = BattleClock.new()
	box.add_child(_clock)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var group := ButtonGroup.new()
	for value: float in SPEEDS:
		var button := UiKit.RoomyButton.new()
		button.text = "%dx" % int(value)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = value == 1.0
		button.focus_mode = Control.FOCUS_NONE
		UiKit.style_button(button)
		if Touch.on:
			button.custom_minimum_size.x = 58
		var chosen: StyleBoxFlat = button.get_theme_stylebox("pressed").duplicate()
		chosen.bg_color = Palette.WAX
		button.add_theme_stylebox_override("pressed", chosen)
		button.add_theme_stylebox_override("hover_pressed", chosen)
		button.pressed.connect(func() -> void:
			# Card animations speed up less than the battle does, so they stay readable at 4x.
			_anim_speed = sqrt(value)
			speed_changed.emit(value))
		buttons.add_child(button)
	box.add_child(buttons)
	if Touch.on:
		buttons.add_child(UiKit.button("Deck", func() -> void: deck_pressed.emit(), 16))
	else:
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
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_box.add_child(center)
	var sheet := PanelContainer.new()
	var style := UiKit.panel_style(Palette.PAPER, Palette.INK_SOFT, 2, 4)
	style.set_content_margin_all(28)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 16
	style.shadow_offset = Vector2(0, 6)
	sheet.add_theme_stylebox_override("panel", style)
	center.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	sheet.add_child(column)

	_result_ribbon = Ribbon.new()
	column.add_child(_result_ribbon)
	_result_detail = UiKit.label("", 22, Palette.INK)
	_result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_detail)

	var continue_button := UiKit.button("Continue", func() -> void: result_closed.emit(), 22, true)
	continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(continue_button)
	return _result_box
