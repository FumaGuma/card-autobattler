extends Control
## An event on the map: a short scene and a choice. What chance brings is shown before moving on.

signal done
signal deck_pressed

const Badge := preload("res://ui/badge.gd")
const Event := preload("res://sim/event.gd")
const FactionRow := preload("res://ui/faction_row.gd")
const RelicRow := preload("res://ui/relic_row.gd")
const Ribbon := preload("res://ui/ribbon.gd")
const StopPreview := preload("res://ui/stop_preview.gd")
const TEXT_WIDTH := 640.0

var _run: RunState
var _event: Dictionary = {}
var _id := ""
var _outcome := ""
var _page: Control


## With an `outcome`, the choice was already made and this is what came of it.
func setup(run: RunState, id: String, outcome := "") -> Control:
	_run = run
	_outcome = outcome
	_id = id
	_event = run.data["events"][id]
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiKit.background(Rect2(180, 92, 920, 500)))
	_show_page(_event["text"], _outcome)


## With an `outcome` the choices are over and only the way onward is left.
func _show_page(text: String, outcome: String) -> void:
	if _page:
		_page.queue_free()
	_page = UiKit.margins(48, 12, 48, 24)
	add_child(_page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	_page.add_child(column)
	column.add_child(_header())
	column.add_child(Ribbon.new().setup(_event["name"], 40, Palette.TEAL_CLOTH))
	var icon := TextureRect.new()
	icon.texture = IconLibrary.get_icon(_event["icon"])
	icon.modulate = Palette.INK
	icon.custom_minimum_size = Vector2.ONE * 92.0
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	column.add_child(icon)
	column.add_child(_text(text if outcome.is_empty() else outcome, 21))
	if not outcome.is_empty():
		var onward := UiKit.button("  Move on  ", func() -> void: done.emit(), 24, true)
		onward.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(onward)
		return
	for choice: Dictionary in Event.choices(_run, _id):
		column.add_child(_choice(choice))


func _choice(choice: Dictionary) -> Control:
	var obstacle := Event.obstacle(_run, choice)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	var button := UiKit.button(choice["title"], _pick.bind(choice), 21)
	button.custom_minimum_size.x = 260
	button.disabled = not obstacle.is_empty()
	row.add_child(button)
	var what := Event.text_of(choice)
	var label := UiKit.label(what if obstacle.is_empty() else "%s (%s)" % [what, obstacle], 19, Palette.INK)
	label.custom_minimum_size.x = TEXT_WIDTH - 200.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var what_column := VBoxContainer.new()
	what_column.alignment = BoxContainer.ALIGNMENT_CENTER
	what_column.add_theme_constant_override("separation", 0)
	what_column.add_child(label)
	var units := _units_of(choice["effect"])
	if units:
		what_column.add_child(units)
	row.add_child(what_column)
	return row


## The units a choice brings into the deck, or the army it is a fight with. Hovering shows their cards.
func _units_of(effect: Dictionary) -> Control:
	var ids: Array = effect.get("add", [])
	var side := 0
	if effect.has("fight"):
		ids = _run.data["decks"][_run.ambush_deck(effect["fight"])]
		side = 1
	if ids.is_empty():
		return null
	var defs: Dictionary = _run.data["units"]
	var troops := HBoxContainer.new()
	troops.add_theme_constant_override("separation", 4)
	for entry in UiKit.group_cards(ids, defs):
		troops.add_child(StopPreview.Troop.new().setup(entry["id"], entry["count"], defs, side))
	return troops


func _pick(choice: Dictionary) -> void:
	var outcome := Event.choose(_run, choice)
	if outcome.is_empty():
		done.emit()
	else:
		_show_page("", outcome)


func _text(text: String, font_size: int) -> Label:
	var label := UiKit.label(text, font_size, Palette.INK)
	label.add_theme_font_override("font", UiKit.text_font)
	label.custom_minimum_size.x = TEXT_WIDTH
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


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
