class_name CardView
extends PanelContainer
## A unit card: cost, name, token icon, stats and generated rules text.

signal pressed(id: String)

const SIZES := {"large": Vector2(230, 330), "small": Vector2(178, 260), "mini": Vector2(128, 132)}
const ICON_HEIGHT := {"large": 80.0, "small": 60.0, "mini": 50.0}

var unit_id := ""
var _style: StyleBoxFlat
var _hover_style: StyleBoxFlat


func setup(id: String, defs: Dictionary, side := 0, count := 1, size_name := "small", clickable := false) -> CardView:
	unit_id = id
	var def: Dictionary = defs[id]
	custom_minimum_size = SIZES[size_name]
	var border: Color = CardText.rarity_color(def) if side == 0 else Palette.SIDE[1]
	_style = UiKit.panel_style(Palette.PANEL, border, 2, 10)
	_hover_style = UiKit.panel_style(Palette.PANEL_LIGHT, border, 4, 10)
	add_theme_stylebox_override("panel", _style)
	mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_PASS

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_size := 18 if size_name == "large" else (15 if size_name == "small" else 12)
	header.add_child(UiKit.label(str(int(def.get("cost", 0))), title_size + 2, Palette.ENERGY))
	var name_label := UiKit.label(def["name"], title_size)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	header.add_child(name_label)
	if count > 1:
		header.add_child(UiKit.label("x%d" % count, title_size, Palette.FLEE_MARK))
	box.add_child(header)

	var icon := UnitIcon.new().setup(def, side)
	icon.custom_minimum_size = Vector2(0, ICON_HEIGHT[size_name])
	box.add_child(icon)

	if size_name == "mini":
		box.add_child(_wrapped(CardText.stat_line(def), 10, Palette.MUTED))
	else:
		var rarity: String = def.get("rarity", "")
		if not rarity.is_empty():
			box.add_child(UiKit.label(rarity.capitalize(), 11, CardText.rarity_color(def)))
		box.add_child(UiKit.label(CardText.stat_line(def), 12 if size_name == "small" else 14, Color(0.85, 0.9, 1.0)))
		var rules := "\n".join(CardText.ability_lines(def, defs))
		box.add_child(_wrapped(rules, 11 if size_name == "small" else 13, Color(1, 1, 1, 0.85)))

	if clickable:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: add_theme_stylebox_override("panel", _hover_style))
		mouse_exited.connect(func() -> void: add_theme_stylebox_override("panel", _style))
	return self


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and mouse_filter == Control.MOUSE_FILTER_STOP:
		pressed.emit(unit_id)
		accept_event()


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var l := UiKit.label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
