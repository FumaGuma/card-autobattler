extends Control
## Health bars, damage numbers and the key hints, drawn flat over the 3D picture.

const NUMBER_TIME := 0.7

var camera: Camera3D
var pieces: Dictionary
var hint := ""
var _numbers: Array[Dictionary] = []
var _hp := {}


func _process(delta: float) -> void:
	for uid: int in pieces:
		var piece: Node3D = pieces[uid]
		var before: float = _hp.get(uid, piece.unit.max_hp)
		if before - piece.unit.hp >= 1.0:
			_numbers.append({"at": piece.head, "text": str(roundi(before - piece.unit.hp)), "age": 0.0, "side": randf_range(-14, 14)})
		_hp[uid] = piece.unit.hp
	for number in _numbers:
		number["age"] += delta
	_numbers = _numbers.filter(func(n: Dictionary) -> bool: return n["age"] < NUMBER_TIME)
	queue_redraw()


func clear() -> void:
	_numbers.clear()
	_hp.clear()


func _draw() -> void:
	for uid: int in pieces:
		var piece: Node3D = pieces[uid]
		var u: SimUnit = piece.unit
		if not u.is_alive() or u.hp >= u.max_hp or u.air_left > 0.0:
			continue
		var width := 26.0 * u.radius * 1.6 / 12.0
		var bar := Rect2(camera.unproject_position(piece.head) - Vector2(width * 0.5, 7), Vector2(width, 4))
		draw_rect(bar.grow(1), Palette.BAR_BG)
		bar.size.x *= u.hp / u.max_hp
		draw_rect(bar, Palette.SIDE[u.side])
	for number in _numbers:
		var t: float = number["age"] / NUMBER_TIME
		var at := camera.unproject_position(number["at"]) + Vector2(number["side"] - 20.0, -10.0 - 26.0 * ease(t, 0.4))
		var fade := clampf((1.0 - t) * 2.5, 0.0, 1.0)
		draw_string_outline(UiKit.stat_digits, at, number["text"], HORIZONTAL_ALIGNMENT_CENTER, 40, 18, 5, Color(0.1, 0.05, 0.03, fade))
		draw_string(UiKit.stat_digits, at, number["text"], HORIZONTAL_ALIGNMENT_CENTER, 40, 18, Color(Palette.CREAM, fade))
	draw_string(UiKit.text_font, Vector2(0, 706), hint, HORIZONTAL_ALIGNMENT_CENTER, 1280, 15, Color(Palette.CREAM, 0.6))
