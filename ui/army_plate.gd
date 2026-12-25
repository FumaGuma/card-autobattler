extends Control
## An army's cloth nameplate in battle: its name, the cards it still has to play and its units on the field.

const InfoPanel := preload("res://ui/info_panel.gd")
const SHADER := preload("res://ui/ribbon.gdshader")
const CLOTH := [Color(0.10, 0.25, 0.50), Color(0.55, 0.12, 0.10)]
const TAIL := 15.0
const FOLD := 7.0
const DROP := 4.0
const MARGIN := 14.0
const TRIM := 0.5
const FONT_SIZE := 18
## Room for one symbol and its number.
const COUNT_WIDTH := 50.0
const POP_TIME := 0.3

var _side := 0
var _title := ""
var _cards := -1
var _units := -1
## Cards of the deck that sit this battle out.
var _benched := 0
## Time left of the hop a number makes when it changes.
var _cards_pop := 0.0
var _units_pop := 0.0


func setup(side: int, title: String, plate: Vector2) -> Control:
	_side = side
	_title = title
	custom_minimum_size = plate
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("size", plate)
	paint.set_shader_parameter("margin", MARGIN)
	paint.set_shader_parameter("tail", TAIL)
	paint.set_shader_parameter("fold", FOLD)
	paint.set_shader_parameter("drop", DROP)
	paint.set_shader_parameter("trim", TRIM)
	paint.set_shader_parameter("cloth", CLOTH[side])
	var cloth := ColorRect.new()
	cloth.material = paint
	cloth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cloth.show_behind_parent = true
	cloth.position = Vector2.ONE * -MARGIN
	cloth.size = plate + Vector2.ONE * MARGIN * 2.0
	add_child(cloth)
	return self


func show_counts(title: String, cards: int, units: int, benched := 0) -> void:
	_benched = benched
	if title == _title and cards == _cards and units == _units:
		return
	if cards != _cards and _cards >= 0:
		_cards_pop = POP_TIME
	if units != _units and _units >= 0:
		_units_pop = POP_TIME
	_title = title
	_cards = cards
	_units = units
	queue_redraw()


func _process(delta: float) -> void:
	if _cards_pop > 0.0 or _units_pop > 0.0:
		_cards_pop = maxf(0.0, _cards_pop - delta)
		_units_pop = maxf(0.0, _units_pop - delta)
		queue_redraw()


func _draw() -> void:
	# The cloth hangs a little lower toward its ends, where the text is.
	var middle := (size.y - DROP) * 0.5 + 0.5
	var right := size.x - TAIL - 10.0
	var left := TAIL + 12.0
	var room := right - COUNT_WIDTH * 2.0 - 12.0 - left
	_write(_title, Vector2(left, middle), UiKit.heading_font, UiKit.fit_font_size(_title, FONT_SIZE, room), Palette.CREAM)
	_draw_cards(Vector2(right - COUNT_WIDTH * 2.0 + 2.0, middle))
	_draw_count(str(_cards), Vector2(right - COUNT_WIDTH * 2.0 + 17.0, middle), _cards_pop, _cards == 0)
	_draw_piece(Vector2(right - COUNT_WIDTH + 2.0, middle))
	_draw_count(str(_units), Vector2(right - COUNT_WIDTH + 17.0, middle), _units_pop, _units == 0)


func _write(text: String, at: Vector2, font: Font, font_size: int, color: Color) -> void:
	at.y += (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string_outline(font, at + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, CLOTH[_side].darkened(0.7))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_count(text: String, at: Vector2, pop: float, faint: bool) -> void:
	var grow := 1.0 + 0.35 * sin(PI * pop / POP_TIME)
	draw_set_transform(at, 0.0, Vector2.ONE * grow)
	_write(text, Vector2.ZERO, UiKit.heading_digits, FONT_SIZE, Color(Palette.CREAM, 0.6 if faint else 1.0))
	draw_set_transform(Vector2.ZERO)


## Two cards, one behind the other, with the compass star of a card's back.
func _draw_cards(at: Vector2) -> void:
	for i in 2:
		draw_set_transform(at + Vector2(3.0 - i * 4.0, 0.0), 0.22 - i * 0.3)
		draw_rect(Rect2(-6, -8, 12, 16), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-5, -7, 10, 14), Palette.BRASS.lightened(0.15))
		draw_rect(Rect2(-4, -6, 8, 12), Palette.LEATHER)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -4), Vector2(1, -1), Vector2(3, 0), Vector2(1, 1), Vector2(0, 4), Vector2(-1, 1), Vector2(-3, 0), Vector2(-1, -1)]), Palette.BRASS.lightened(0.3))
	draw_set_transform(Vector2.ZERO)


## A piece as it stands on the map.
func _draw_piece(at: Vector2) -> void:
	var color: Color = Palette.SIDE[_side]
	draw_set_transform(at + Vector2(0, 6), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 8.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_circle(at + Vector2(0, 1.5), 7.5, color.darkened(0.65), true, -1.0, true)
	draw_circle(at + Vector2(0, -0.5), 7.5, color.darkened(0.45), true, -1.0, true)
	draw_circle(at + Vector2(0, -0.5), 6.0, color, true, -1.0, true)
	draw_circle(at + Vector2(-2, -2.5), 1.8, Color(1, 1, 1, 0.55), true, -1.0, true)


func hover_key() -> String:
	return "army %d %d %d" % [_side, _cards, _units]


func hover_panel() -> Control:
	var cards := "%d %s left to play" % [_cards, "card" if _cards == 1 else "cards"]
	var units := "%d %s on the field" % [_units, "unit" if _units == 1 else "units"]
	var note := "%s, %s." % [cards, units]
	if _benched > 0:
		note += " %d %s not drawn for this battle." % [_benched, "card was" if _benched == 1 else "cards were"]
	return InfoPanel.new().show_note(_title, note)
