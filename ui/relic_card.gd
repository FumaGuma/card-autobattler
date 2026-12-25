extends PanelContainer
## A relic on offer: medallion, name and what it does. Click to take it.

signal pressed(id: String)

const CardSurface := preload("res://ui/card_surface.gd")
const RelicIcon := preload("res://ui/relic_icon.gd")
const CARD_SIZE := Vector2(244, 310)

var _id := ""
var _style: StyleBoxFlat


func setup(id: String, def: Dictionary) -> PanelContainer:
	_id = id
	custom_minimum_size = CARD_SIZE
	_style = UiKit.panel_style(Palette.PAPER, Palette.WAX if def.get("cursed", false) else Palette.BRASS.darkened(0.3), 3, 9)
	_style.set_content_margin_all(16)
	_style.shadow_color = Color(0, 0, 0, 0.4)
	_style.shadow_size = 5
	_style.shadow_offset = Vector2(2, 4)
	add_theme_stylebox_override("panel", _style)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: UiKit.lift(self, _style, true))
	mouse_exited.connect(func() -> void: UiKit.lift(self, _style, false))

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.add_child(RelicIcon.new().setup(def, 112.0, false))
	var title: String = def["name"]
	var title_label := UiKit.heading(title, UiKit.fit_font_size(title, 27, CARD_SIZE.x - 32.0), Palette.INK)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title_label)
	var body := UiKit.label(RelicIcon.text_of(def), 19, Palette.INK_SOFT)
	body.add_theme_font_override("font", UiKit.text_font)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	add_child(CardSurface.new().setup(_style, CardSurface.LEAVES["rare"]))
	return self


func _gui_input(event: InputEvent) -> void:
	if Touch.is_pick(event, self):
		pressed.emit(_id)
		accept_event()
