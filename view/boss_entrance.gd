extends Node2D
## A boss takes the field: the light sinks, the boss lands hard, and its name appears across the map in large ink
## letters before it fades. Lies between the map and the units, so the battle stays visible.

## The boss has touched down.
signal landed(at: Vector2)

const LAND_TIME := UnitView.ARRIVE_TIME
const DARK_TIME := 1.3
const DARKNESS := 0.5
const NAME_START := 0.55
const NAME_TIME := 2.9
const NAME_ALPHA := 0.6
const FONT_SIZE := 118
const MAX_WIDTH := 960.0

var _name := ""
var _font_size := FONT_SIZE
var _color := Color.WHITE
var _at := Vector2.ZERO
var _age := -1.0


func _ready() -> void:
	# Above the map, its marks and the rings; units are layered by their height on the field, which starts at 160.
	z_index = 1


func start(u: SimUnit) -> void:
	_name = u.def["name"]
	_font_size = UiKit.fit_font_size(_name, FONT_SIZE, MAX_WIDTH)
	_color = Palette.INK.lerp(Palette.SIDE[u.side], 0.22)
	_at = u.pos
	_age = 0.0


func sync(delta: float) -> void:
	if _age < 0.0:
		return
	var before := _age
	_age += delta
	if before < LAND_TIME and _age >= LAND_TIME:
		landed.emit(_at)
	if _age > NAME_START + NAME_TIME:
		_age = -1.0
	queue_redraw()


func _draw() -> void:
	if _age < 0.0:
		return
	var dark := minf(_age / 0.15, clampf((DARK_TIME - _age) / (DARK_TIME - 0.5), 0.0, 1.0))
	if dark > 0.0:
		draw_rect(Rect2(-20, -20, 1320, 760), Color(0.02, 0.01, 0.02, DARKNESS * dark))
	var t := (_age - NAME_START) / NAME_TIME
	if t <= 0.0:
		return
	var shown := minf(t / 0.12, clampf((1.0 - t) / 0.35, 0.0, 1.0))
	var font := UiKit.heading_font
	var middle := BattleSim.FIELD.get_center()
	var width := font.get_string_size(_name, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
	var from := Vector2(middle.x - width * 0.5, middle.y + _font_size * 0.3)
	draw_string(font, from, _name, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, Color(_color, NAME_ALPHA * shown))
	var line := width * 0.5 * ease(clampf(t / 0.25, 0.0, 1.0), 0.3)
	for y: float in [from.y - _font_size * 0.82, from.y + _font_size * 0.28]:
		draw_line(Vector2(middle.x - line, y), Vector2(middle.x + line, y), Color(_color, NAME_ALPHA * 0.8 * shown), 2.5, true)
