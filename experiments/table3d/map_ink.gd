extends "res://view/battlefield.gd".Props
## The ink and the flat things of the 2D battlefield, without its candles, which are real objects here.


func _draw() -> void:
	var y := F.position.y + 12.0
	while y < F.end.y - 12.0:
		draw_line(Vector2(F.get_center().x, y), Vector2(F.get_center().x, minf(y + 11.0, F.end.y - 8.0)), Color(INK, 0.5), 2.0)
		y += 20.0
	for i in 9:
		for side in 2:
			_map_hill(Vector2(_r(120, 1160), F.position.y + _r(24, 40) if side == 0 else F.end.y - _r(12, 24)))
	_compass(Vector2(1135, 540))
	for side in 2:
		var x := F.position.x + 30.0 if side == 0 else F.end.x - 30.0
		draw_line(Vector2(x, F.position.y + 26), Vector2(x, F.end.y - 26), Color(Palette.SIDE[side].darkened(0.35), 0.55), 3.0, true)
	_dagger(Vector2(560, 668), -0.12)
	_scroll(Vector2(330, 676))
