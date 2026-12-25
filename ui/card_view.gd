class_name CardView
extends PanelContainer
## A unit card: token beside the name on a darker strip, energy gem on the corner, a band for its faction, then stats and generated rules text.

signal pressed(id: String)

const Badge := preload("res://ui/badge.gd")
const CardSurface := preload("res://ui/card_surface.gd")
const Factions := preload("res://data/factions.gd")
const FactionStrip := preload("res://ui/faction_strip.gd")
const InkPrint := preload("res://ui/ink_print.gd")
const InfoPanel := preload("res://ui/info_panel.gd")
const StatLine := preload("res://ui/stat_line.gd")
const SIZES := {"large": Vector2(244, 310), "small": Vector2(180, 226)}
const HEADER_HEIGHT := {"large": 100.0, "small": 74.0}
## Keeps "Armor 4" together at the end of a line.
const NO_BREAK := "\u00a0"
## Size of the faction's mark printed at the bottom.
const PRINT_SIZE := {"large": 92.0, "small": 58.0}
const GEM_SIZE := {"large": 50.0, "small": 38.0}

var unit_id := ""
var _style: StyleBoxFlat
var _defs: Dictionary = {}
var _clickable := false


func setup(id: String, defs: Dictionary, side := 0, count := 1, size_name := "small", clickable := false) -> CardView:
	unit_id = id
	_defs = defs
	_clickable = clickable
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

	var factions := Factions.of(def)
	if not factions.is_empty():
		var ink := Factions.color(factions[0]).darkened(0.25)
		add_child(InkPrint.new().setup(Factions.all()[factions[0]]["icon"], PRINT_SIZE[size_name], ink))

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	box.add_child(_header(def, side, color, count, size_name))
	if side == 0 or def.has("factions"):
		box.add_child(FactionStrip.new().setup(def, 16 if large else 13))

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
	text.add_child(StatLine.new().setup(def, 20 if large else 16))
	_add_rules(text, CardText.rules(def, defs), 18 if large else 14)

	var leaf: Color = CardSurface.LEAVES.get(def.get("rarity", ""), Color.TRANSPARENT) if side == 0 else Color.TRANSPARENT
	add_child(CardSurface.new().setup(_style, leaf))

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
		mouse_entered.connect(func() -> void: UiKit.lift(self, _style, true))
		mouse_exited.connect(func() -> void: UiKit.lift(self, _style, false))
	return self


## Keywords share a line in bolder ink, since hovering explains them. Everything else gets its own line.
func _add_rules(text: VBoxContainer, rules: Array[Dictionary], font_size: int) -> void:
	var names := PackedStringArray()
	for rule in rules:
		if rule["kind"] == "keyword":
			names.append(String(rule["short"]).replace(" ", NO_BREAK))
	if not names.is_empty():
		var line := _wrapped(", ".join(names), font_size)
		line.add_theme_font_override("font", UiKit.keyword_font)
		line.add_theme_color_override("font_color", Palette.INK)
		text.add_child(line)
	for rule in rules:
		if rule["kind"] == "trigger":
			text.add_child(UiKit.titled_text(rule["title"], rule["text"], font_size))
		elif rule["kind"] == "plain":
			text.add_child(_wrapped(rule["short"], font_size))


func _header(def: Dictionary, side: int, color: Color, count: int, size_name: String) -> Control:
	var large := size_name == "large"
	var height: float = HEADER_HEIGHT[size_name]
	var strip := HeaderStrip.new()
	strip.edge_color = color
	strip.custom_minimum_size = Vector2(0, height)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	strip.add_child(row)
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
	return strip


func _gui_input(event: InputEvent) -> void:
	if _clickable and Touch.is_pick(event, self):
		pressed.emit(unit_id)
		accept_event()


func hover_key() -> String:
	return unit_id


func hover_panel() -> Control:
	# On a phone the card's own text is small, so the larger panel repeats all of it.
	return InfoPanel.new().show_card(_defs[unit_id], _defs, Touch.on)


## A tap picks this card, so its details need a longer press.
func tap_picks() -> bool:
	return _clickable


func _wrapped(text: String, font_size: int) -> Label:
	var l := UiKit.label(text, font_size, Palette.INK_SOFT)
	l.add_theme_font_override("font", UiKit.text_font)
	l.add_theme_constant_override("line_spacing", -2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The darker strip behind the token and name.
class HeaderStrip:
	extends Control

	var edge_color := Palette.INK

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Palette.PAPER_DARK)
		draw_line(Vector2(0, size.y), size, edge_color, 3.0)
