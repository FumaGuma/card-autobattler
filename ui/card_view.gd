class_name CardView
extends PanelContainer
## A unit card: token beside the name on a scrap of map, energy gem on the corner, then stats and generated rules text.

signal pressed(id: String)

const Badge := preload("res://ui/badge.gd")
const SIZES := {"large": Vector2(244, 310), "small": Vector2(180, 226)}
const HEADER_HEIGHT := {"large": 100.0, "small": 74.0}
const GEM_SIZE := {"large": 50.0, "small": 38.0}

var unit_id := ""
var _style: StyleBoxFlat


func setup(id: String, defs: Dictionary, side := 0, count := 1, size_name := "small", clickable := false) -> CardView:
	unit_id = id
	var def: Dictionary = defs[id]
	var large := size_name == "large"
	custom_minimum_size = SIZES[size_name]
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var color: Color = CardText.rarity_color(def) if side == 0 else Palette.WAX.lightened(0.06)
	_style = UiKit.panel_style(Palette.PAPER, color, 3, 9)
	_style.set_content_margin_all(3)
	_style.content_margin_bottom = 8
	_style.shadow_color = Color(0, 0, 0, 0.4)
	_style.shadow_size = 5
	_style.shadow_offset = Vector2(2, 4)
	add_theme_stylebox_override("panel", _style)
	mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_PASS

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	box.add_child(_header(def, side, color, count, size_name))

	var body := MarginContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for edge in ["left", "right"]:
		body.add_theme_constant_override("margin_" + edge, 11 if large else 7)
	body.add_theme_constant_override("margin_top", 6 if large else 4)
	box.add_child(body)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("separation", 3 if large else 1)
	body.add_child(text)
	text.add_child(UiKit.label(CardText.stat_line(def), 18 if large else 14, Palette.INK))
	for line in CardText.ability_lines(def, defs):
		text.add_child(_wrapped(line, 18 if large else 14))

	var gem_size: float = GEM_SIZE[size_name]
	var corner := Control.new()
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)
	var gem := Badge.new().setup("gem", str(int(def.get("cost", 0))), gem_size)
	gem.size = Vector2.ONE * gem_size
	gem.position = Vector2(custom_minimum_size.x - gem_size * 0.78, -gem_size * 0.3)
	corner.add_child(gem)

	if clickable:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(_lift.bind(true))
		mouse_exited.connect(_lift.bind(false))
	return self


func _header(def: Dictionary, side: int, color: Color, count: int, size_name: String) -> Control:
	var large := size_name == "large"
	var height: float = HEADER_HEIGHT[size_name]
	var scrap := MapScrap.new()
	scrap.edge_color = color
	scrap.custom_minimum_size = Vector2(0, height)
	scrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	scrap.add_child(row)
	var icon := UnitIcon.new().setup(def, side)
	icon.custom_minimum_size = Vector2(height, 0)
	row.add_child(icon)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.add_theme_constant_override("separation", -2)
	row.add_child(names)
	var title: String = def["name"]
	var words := title.split(" ")
	# Two-word names wrap early, so they stay clear of the gem on the corner.
	var gem_room := 18.0 if words.size() > 1 else 4.0
	var title_size := 25 if large else 18
	for word in words:
		title_size = mini(title_size, UiKit.fit_font_size(word, title_size, SIZES[size_name].x - 6.0 - height - gem_room))
	var name_label := UiKit.heading(title, title_size, Palette.INK)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_label.add_theme_constant_override("line_spacing", -7 if large else -5)
	names.add_child(name_label)
	row.add_child(UiKit.gap(gem_room))
	var rarity: String = def.get("rarity", "")
	var note := PackedStringArray()
	if not rarity.is_empty():
		note.append(rarity.capitalize())
	if count > 1:
		note.append("x%d" % count)
	if not note.is_empty():
		names.add_child(UiKit.label("  ".join(note), 16 if large else 14, color.darkened(0.15)))
	return scrap


## A card under the mouse rises off the table.
func _lift(up: bool) -> void:
	pivot_offset = size * 0.5
	z_index = 1 if up else 0
	_style.bg_color = Palette.PAPER_LIGHT if up else Palette.PAPER
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2.ONE * (1.05 if up else 1.0), 0.14)
	tween.tween_property(_style, "shadow_size", 14 if up else 5, 0.14)
	tween.tween_property(_style, "shadow_offset", Vector2(5, 12) if up else Vector2(2, 4), 0.14)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and mouse_filter == Control.MOUSE_FILTER_STOP:
		pressed.emit(unit_id)
		accept_event()


func _wrapped(text: String, font_size: int) -> Label:
	var l := UiKit.label(text, font_size, Palette.INK_SOFT)
	l.add_theme_font_override("font", UiKit.TEXT_FONT)
	l.add_theme_constant_override("line_spacing", -2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The strip of map behind the token and name.
class MapScrap:
	extends Control

	var edge_color := Palette.INK

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Palette.PAPER_DARK)
		var ink := Color(Palette.INK, 0.2)
		for i in 3:
			draw_arc(Vector2(size.y * 0.47, size.y * 0.5), size.y * (0.52 + i * 0.2), -0.9 + i * 0.1, 1.1 - i * 0.1, 24, ink, 1.2, true)
		draw_line(Vector2(0, size.y), size, edge_color, 3.0)
