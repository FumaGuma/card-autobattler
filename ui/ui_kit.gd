class_name UiKit
extends RefCounted
## Small builders so screens built in code stay short and share one look: ink on parchment,
## light text on wood, leather buttons with brass edges.

const Battlefield := preload("res://view/battlefield.gd")
const RoomyButton := preload("res://ui/roomy_button.gd")

static var heading_font := _load_font("AlegreyaSC-Bold")
static var text_font := _load_font("AlegreyaSans-Medium")
static var keyword_font := _load_font("AlegreyaSans-Bold")
## For numbers that stand alone: digits of equal height, where the default ones hang below the line or stay low.
static var heading_digits := _even_digits(heading_font)
static var stat_digits := _even_digits(_load_font("AlegreyaSans-Bold"))


## Text without a font of its own, on screens and on the battlefield, gets this one. Call once at startup.
static func use_default_font() -> void:
	var font := _load_font("AlegreyaSans-Bold")
	ThemeDB.get_default_theme().default_font = font
	ThemeDB.fallback_font = font


## Reads the .ttf itself, so the game starts even when Godot has not imported the fonts yet.
## Their .import files say "keep", which also puts the .ttf files into exported builds.
static func _load_font(font_name: String) -> Font:
	var font := FontFile.new()
	if font.load_dynamic_font("res://assets/fonts/%s.ttf" % font_name) != OK:
		push_error("Missing font: %s" % font_name)
	return font


static func _even_digits(font: Font) -> Font:
	var out := FontVariation.new()
	out.base_font = font
	out.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
	return out


static func label(text: String, font_size := 16, color := Palette.CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


## A stat's value, in digits of equal height.
static func number(text: String, font_size := 16, color := Palette.INK) -> Label:
	var l := label(text, font_size, color)
	l.add_theme_font_override("font", stat_digits)
	return l


static func heading(text: String, font_size := 28, color := Palette.CREAM) -> Label:
	var l := label(text, font_size, color)
	l.add_theme_font_override("font", heading_font)
	return l


## Wrapped card text whose `title`, if it has one, stands out in bold before it.
static func titled_text(title: String, text: String, font_size: int) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("normal_font", text_font)
	line.add_theme_font_override("bold_font", keyword_font)
	line.add_theme_font_size_override("normal_font_size", font_size)
	line.add_theme_font_size_override("bold_font_size", font_size)
	line.add_theme_color_override("default_color", Palette.INK_SOFT)
	line.add_theme_constant_override("line_separation", -2)
	if not title.is_empty():
		line.push_color(Palette.INK)
		line.push_bold()
		line.add_text("%s: " % title)
		line.pop()
		line.pop()
	line.add_text(text)
	return line


## Largest heading size up to `font_size` at which `text` fits in `width`.
static func fit_font_size(text: String, font_size: int, width: float) -> int:
	while font_size > 8 and heading_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	return font_size


## `primary` marks the one button that moves the game on, in wax red.
static func button(text: String, on_press: Callable, font_size := 18, primary := false) -> Button:
	var b := RoomyButton.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size = Vector2(0, font_size * 2.0)
	style_button(b, Palette.WAX if primary else Palette.LEATHER, font_size * 0.9)
	b.pressed.connect(on_press)
	return b


static func style_button(b: Button, color := Palette.LEATHER, side_margin := 10.0) -> void:
	b.add_theme_font_override("font", heading_font)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var looks := {
		"normal": [color, Palette.BRASS.darkened(0.2)],
		"hover": [color.lightened(0.12), Palette.BRASS.lightened(0.25)],
		"pressed": [color.darkened(0.3), Palette.BRASS],
		"disabled": [Palette.PAPER_DARK.darkened(0.25), Palette.PAPER_DARK.darkened(0.45)],
	}
	for state: String in looks:
		var style := panel_style(looks[state][0], looks[state][1], 2, 6)
		style.content_margin_left = side_margin
		style.content_margin_right = side_margin
		style.content_margin_top = 2
		style.content_margin_bottom = 4
		# A thicker lower edge makes the button stand off the table until it is pressed.
		style.border_width_bottom = 2 if state == "pressed" else 4
		style.shadow_color = Color(0, 0, 0, 0.4)
		style.shadow_size = 1 if state == "pressed" else 4
		style.shadow_offset = Vector2(0, 1 if state == "pressed" else 3)
		b.add_theme_stylebox_override(state, style)
	b.add_theme_stylebox_override("hover_pressed", b.get_theme_stylebox("pressed"))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Palette.CREAM)
	b.add_theme_color_override("font_disabled_color", Color(Palette.INK, 0.7))


static func panel_style(bg: Color, border := Color.TRANSPARENT, border_width := 0, radius := 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(10)
	return style


## Wooden table with a map on it. `sheet` is where the map lies on the 1280x720 screen.
static func background(sheet: Rect2) -> Control:
	var table := Battlefield.new()
	table.setup_menu(sheet)
	return table


## A card under the mouse rises off the table. `style` is the card's own panel style.
static func lift(card: Control, style: StyleBoxFlat, up: bool) -> void:
	card.pivot_offset = card.size * 0.5
	card.z_index = 1 if up else 0
	style.bg_color = Palette.PAPER_LIGHT if up else Palette.PAPER
	var tween := card.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "scale", Vector2.ONE * (1.05 if up else 1.0), 0.14)
	tween.tween_property(style, "shadow_size", 14 if up else 5, 0.14)
	tween.tween_property(style, "shadow_offset", Vector2(5, 12) if up else Vector2(2, 4), 0.14)


static func margin(amount: int) -> MarginContainer:
	return margins(amount, amount, amount, amount)


static func margins(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right)
	m.add_theme_constant_override("margin_bottom", bottom)
	return m


static func spacer(vertical := true) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func gap(width: float) -> Control:
	var c := Control.new()
	# Otherwise a gap inside a card would swallow clicks on the card.
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size.x = width
	return c


## Unique ids with counts, sorted by cost then name: [{"id": String, "count": int}].
static func group_cards(ids: Array, defs: Dictionary) -> Array[Dictionary]:
	var counts := {}
	for id in ids:
		counts[id] = int(counts.get(id, 0)) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		var cost_a := int(defs[a].get("cost", 0))
		var cost_b := int(defs[b].get("cost", 0))
		if cost_a != cost_b:
			return cost_a < cost_b
		return String(defs[a]["name"]) < String(defs[b]["name"]))
	var out: Array[Dictionary] = []
	for id: String in keys:
		out.append({"id": id, "count": counts[id]})
	return out
