extends Node2D
## The name under a unit. Played units show it for a moment as they arrive, bosses keep it.
## After that a unit's name is in its details, on hover or tap.

const GROUP := "name_tags"
const SHOW_TIME := 1.6
const FADE_TIME := 0.4
const FONT_SIZE := 15
const BOSS_FONT_SIZE := 20
## Phone screens are small, so names are larger there.
const TOUCH_SCALE := 1.3
## Above every unit, below the battle effects.
const LAYER := 1900

var _text := ""
var _font_size := FONT_SIZE
var _width := 0.0
var _stays := false
var _age := 0.0


func setup(def: Dictionary) -> void:
	_text = def["name"]
	_stays = def.has("boss")
	_font_size = roundi((BOSS_FONT_SIZE if _stays else FONT_SIZE) * (TOUCH_SCALE if Touch.on else 1.0))
	_width = UiKit.heading_font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
	add_to_group(GROUP)
	z_as_relative = false
	z_index = LAYER


## `delta` runs from the moment the unit has landed.
func sync(delta: float) -> void:
	_age += delta
	if not _stays and _is_covered():
		_age = maxf(_age, SHOW_TIME - FADE_TIME)
	modulate.a = clampf(_age / 0.15, 0.0, 1.0)
	if not _stays:
		modulate.a *= clampf((SHOW_TIME - _age) / FADE_TIME, 0.0, 1.0)
		if _age >= SHOW_TIME:
			remove_from_group(GROUP)
	visible = modulate.a > 0.0


## Where names would overlap, the newest one stays readable and the others fade. A boss's name always stays.
func _is_covered() -> bool:
	for other: Node2D in get_tree().get_nodes_in_group(GROUP):
		if other == self or not other.visible or not _area().intersects(other._area()):
			continue
		if other._stays or other._age < _age or (other._age == _age and other.get_instance_id() > get_instance_id()):
			return true
	return false


func _area() -> Rect2:
	return Rect2(global_position - Vector2(_width * 0.5, 0.0), Vector2(_width, _font_size * 1.2))


func _draw() -> void:
	var font := UiKit.heading_font
	var from := Vector2(-_width * 0.5, font.get_ascent(_font_size))
	draw_string_outline(font, from, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, 6, Color(Palette.INK, 0.85))
	draw_string(font, from, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, Palette.CREAM)
