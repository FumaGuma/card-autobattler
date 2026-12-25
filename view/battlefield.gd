extends TextureRect
## An old map on a wooden table. Battles are fought on it, and the menus lay their contents out on it.
## Painted once into a texture when the screen opens, then only shown.
## Objects lie outside BattleSim.FIELD, so nothing looks like an obstacle units ignore.

const TableLife := preload("res://view/table_life.gd")
const Terrain := preload("res://view/terrain.gd")
const SHADER := preload("res://view/battlefield.gdshader")
const SCREEN := Vector2i(1280, 720)
## Painted larger than the window so it stays sharp when the game is scaled up.
const DETAIL := 2


## Backdrop for a menu, with `sheet` as the map's place on the table.
func setup_menu(sheet: Rect2, seed_value := 1) -> void:
	_paint(sheet, seed_value, true)


func setup(seed_value: int) -> void:
	_paint(BattleSim.FIELD, seed_value, false)


func _paint(sheet: Rect2, seed_value: int, menu: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -10
	size = SCREEN
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var port := SubViewport.new()
	port.size = SCREEN * DETAIL
	port.size_2d_override = SCREEN
	port.size_2d_override_stretch = true
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(port)
	var ground := ColorRect.new()
	ground.size = SCREEN
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("field_center", sheet.get_center())
	paint.set_shader_parameter("field_half", sheet.size * 0.5)
	paint.set_shader_parameter("side_a", Palette.SIDE[0])
	paint.set_shader_parameter("side_b", Palette.SIDE[1])
	var land := Terrain.new().setup(sheet, seed_value)
	var labels: Array[Dictionary] = []
	if not menu:
		labels = land.labels(sheet.grow(-30.0))
	paint.set_shader_parameter("hills", land.hills)
	paint.set_shader_parameter("ridges", land.ridges)
	paint.set_shader_parameter("phase", land.phase)
	paint.set_shader_parameter("height_step", Terrain.STEP)
	paint.set_shader_parameter("index_every", float(Terrain.INDEX_EVERY))
	var gaps := PackedVector3Array()
	for i in 4:
		gaps.append(Vector3(labels[i]["pos"].x, labels[i]["pos"].y, 13.0) if i < labels.size() else Vector3.ZERO)
	paint.set_shader_parameter("labels", gaps)
	if menu:
		paint.set_shader_parameter("side_tint", 0.0)
		paint.set_shader_parameter("ink_lines", 0.55)
		paint.set_shader_parameter("paper_light", 1.27)
	ground.material = paint
	port.add_child(ground)
	var props := Props.new()
	props.rng.seed = seed_value
	props.menu = menu
	props.sheet = sheet
	props.land = land
	props.labels = labels
	port.add_child(props)
	if not menu:
		port.add_child(_top_shade())
	texture = port.get_texture()


## Darkens the scenery behind the energy bars and cards so their text stays easy to read.
func _top_shade() -> TextureRect:
	var fade := Gradient.new()
	fade.set_color(0, Color(0.02, 0.03, 0.03, 0.82))
	fade.set_color(1, Color(0.02, 0.03, 0.03, 0.0))
	fade.set_offset(0, 0.55)
	var fill := GradientTexture2D.new()
	fill.gradient = fade
	fill.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = fill
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.size = Vector2(SCREEN.x, 165)
	return shade


class Props:
	extends Node2D

	const INK := Color(0.2, 0.13, 0.08)
	const F := BattleSim.FIELD
	const COMPASS := Vector2(1135, 540)
	var rng := RandomNumberGenerator.new()
	var menu := false
	var sheet := F
	var land: Terrain
	var labels: Array[Dictionary] = []

	func _r(a: float, b: float) -> float:
		return rng.randf_range(a, b)

	func _shadow(at: Vector2, w: float) -> void:
		draw_set_transform(at, 0.0, Vector2(1.0, 0.35))
		draw_circle(Vector2.ZERO, w, Color(0, 0, 0, 0.32))
		draw_set_transform(Vector2.ZERO)

	func _draw() -> void:
		if menu:
			_draw_menu()
		else:
			_draw_battle()

	## Menus put text on the map, so only the table around it gets objects.
	func _draw_menu() -> void:
		_candle(Vector2(30, 684))
		_candle(Vector2(1250, 684))
		if sheet.position.x > 200.0:
			for i in 5:
				TableLife.draw_coin(self, Vector2(110 + (i % 3) * 21 + _r(-4, 4), 560 + (i / 2) * 19 + _r(-3, 3)))
			_scroll(Vector2(140, 190))
			_dagger(Vector2(1130, 215), 1.2)
			TableLife.draw_die(self, Vector2(1120, 545), 0.3, 5)
			TableLife.draw_die(self, Vector2(1160, 566), -0.5, 3)

	func _draw_battle() -> void:
		var mid := F.get_center().x
		var y := F.position.y + 12.0
		while y < F.end.y - 12.0:
			draw_line(Vector2(mid, y), Vector2(mid, minf(y + 11.0, F.end.y - 8.0)), Color(INK, 0.5), 2.0)
			y += 20.0
		for at in land.peaks(F.grow(-22.0)):
			if at.distance_to(COMPASS) > 60.0:
				_map_hill(at + Vector2(0, 5))
		for label in labels:
			var text: String = label["text"]
			var width := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			draw_set_transform(label["pos"], label["angle"])
			draw_string(ThemeDB.fallback_font, Vector2(-width * 0.5, 3.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(INK, 0.5))
			draw_set_transform(Vector2.ZERO)
		_compass(COMPASS)
		for side in 2:
			var x := F.position.x + 30.0 if side == 0 else F.end.x - 30.0
			draw_line(Vector2(x, F.position.y + 26), Vector2(x, F.end.y - 26), Color(Palette.SIDE[side].darkened(0.35), 0.55), 3.0, true)
		# Things left on the table. The flames, coins and dice move, so `table_life.gd` draws them.
		for at: Vector2 in TableLife.CANDLES:
			_candle(at, false)
		_dagger(Vector2(560, 668), -0.12)
		_scroll(Vector2(330, 676))

	func _map_hill(at: Vector2) -> void:
		var w := _r(9, 15)
		draw_polyline(PackedVector2Array([at + Vector2(-w, 0), at + Vector2(-w * 0.1, -w), at + Vector2(w, 0)]), Color(INK, 0.55), 1.6, true)
		for i in 3:
			var x := w * (0.12 + i * 0.24)
			draw_line(at + Vector2(x, -w + x + 1.0), at + Vector2(x - 1.5, -1), Color(INK, 0.35), 1.0, true)

	func _compass(at: Vector2) -> void:
		var c := Color(INK, 0.42)
		draw_arc(at, 25.0, 0, TAU, 40, c, 1.4, true)
		for i in 8:
			var d := Vector2.from_angle(i * TAU / 8.0)
			var l := 34.0 if i % 2 == 0 else 18.0
			draw_colored_polygon(PackedVector2Array([at + d * l, at + d.rotated(0.7) * 6.0, at, at + d.rotated(-0.7) * 6.0]), c)

	func _candle(at: Vector2, lit := true) -> void:
		for i in 12:
			draw_circle(at + Vector2(0, -30), 150.0 - i * 11.0, Color(1.0, 0.62, 0.22, 0.014))
		_shadow(at + Vector2(2, 3), 20.0)
		draw_circle(at, 17.0, Color(0.42, 0.33, 0.16))
		draw_circle(at, 13.0, Color(0.30, 0.23, 0.11))
		draw_rect(Rect2(at + Vector2(-7, -27), Vector2(14, 29)), Color(0.80, 0.74, 0.60))
		draw_rect(Rect2(at + Vector2(2, -27), Vector2(5, 29)), Color(0.64, 0.56, 0.42))
		if lit:
			TableLife.draw_flame(self, at + TableLife.WICK, 0.8)

	func _dagger(at: Vector2, angle: float) -> void:
		for pass_index in 2:
			var dark := pass_index == 0
			draw_set_transform(at + (Vector2(3, 6) if dark else Vector2.ZERO), angle)
			var shade := Color(0, 0, 0, 0.35)
			draw_colored_polygon(PackedVector2Array([Vector2(-10, -5), Vector2(66, -4), Vector2(86, 0), Vector2(66, 4), Vector2(-10, 5)]), shade if dark else Color(0.55, 0.57, 0.62))
			if not dark:
				draw_colored_polygon(PackedVector2Array([Vector2(-10, 0), Vector2(86, 0), Vector2(66, 4), Vector2(-10, 5)]), Color(0.40, 0.42, 0.47))
			draw_rect(Rect2(-15, -14, 6, 28), shade if dark else Color(0.55, 0.42, 0.18))
			draw_rect(Rect2(-46, -4, 32, 8), shade if dark else Color(0.24, 0.12, 0.09))
			draw_circle(Vector2(-49, 0), 6.0, shade if dark else Color(0.55, 0.42, 0.18))
		draw_set_transform(Vector2.ZERO)

	func _scroll(at: Vector2) -> void:
		draw_rect(Rect2(at + Vector2(-37, -6), Vector2(80, 20)), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(at + Vector2(-40, -10), Vector2(80, 19)), Color(0.60, 0.51, 0.36))
		draw_rect(Rect2(at + Vector2(-40, 2), Vector2(80, 7)), Color(0.47, 0.39, 0.26))
		draw_rect(Rect2(at + Vector2(-5, -11), Vector2(10, 21)), Color(0.50, 0.14, 0.12))
		for x: float in [-41.0, 41.0]:
			draw_circle(at + Vector2(x, -0.5), 10.5, Color(0.42, 0.34, 0.22))
			draw_arc(at + Vector2(x, -0.5), 5.0, 0, TAU, 16, Color(0.25, 0.18, 0.1), 1.4, true)
