extends RefCounted
## How each unit state looks on its piece (see sim/unit_states.gd). Every one has a color and an outline of its own, so
## it can be told apart in a crowd: flames, black goo, a block of ice, a mug, speed lines.
## The poses (lying down, leaning, swaying, growing) are in unit_view.gd.

const FLAME := [Color(0.86, 0.2, 0.05), Color(1.0, 0.55, 0.1), Color(1.0, 0.9, 0.45)]
const TAR := Color(0.09, 0.06, 0.05)
const TAR_SHINE := Color(0.55, 0.45, 0.4)
const ICE := Color(0.66, 0.9, 1.0)
const BEER := Color(1.0, 0.78, 0.25)


## Tongues of fire that stand around the piece, tall behind it and low in front, so its icon can still be read.
static func flames(canvas: CanvasItem, center: Vector2, r: float, time: float, front: bool) -> void:
	var count := 4 if front else 5
	for layer in 3:
		var share: float = [1.0, 0.72, 0.42][layer]
		for i in count:
			var s := (i + 0.5) / count * 2.0 - 1.0
			var flick := 0.8 + 0.2 * sin(time * 17.0 + i * 2.3) + 0.15 * sin(time * 29.0 + i * 4.1)
			var base := center + Vector2(s * r * 1.0, r * (0.95 if front else 0.1) - absf(s) * r * 0.15)
			var tall := r * (0.85 if front else 2.0 - absf(s) * 0.8) * flick * share
			var wide := r * (0.34 if front else 0.46) * share
			var tip := base + Vector2(sin(time * 11.0 + i * 1.9) * r * 0.2, -tall)
			var color: Color = FLAME[layer]
			color.a = 0.9
			canvas.draw_colored_polygon(PackedVector2Array([
				base + Vector2(0, wide * 0.5), base + Vector2(-wide, -wide * 0.2), base.lerp(tip, 0.45) + Vector2(-wide * 0.7, 0), tip,
				base.lerp(tip, 0.45) + Vector2(wide * 0.7, 0), base + Vector2(wide, -wide * 0.2)]), color)


## Thick black goo over the lower half of the piece, with drops that run down it.
static func tar(canvas: CanvasItem, r: float, time: float) -> void:
	var points := PackedVector2Array()
	for i in 13:
		var s := i / 6.0 - 1.0
		points.append(Vector2(s * r * 1.06, r * (0.12 + 0.1 * sin(i * 2.1 + time * 1.5))))
	for i in range(1, 12):
		var angle := PI * i / 12.0
		points.append(Vector2(cos(angle), sin(angle) * (1.05 + 0.14 * absf(sin(i * 2.6)))) * r * 1.08)
	canvas.draw_colored_polygon(points, TAR)
	for i in 3:
		var x := (i - 1) * r * 0.55
		var run := fmod(time * 0.5 + i * 0.37, 1.0)
		canvas.draw_circle(Vector2(x, r * (0.95 + run * 0.6)), r * 0.15 * (1.0 - run * 0.5), TAR, true, -1.0, true)
	canvas.draw_line(Vector2(-r * 0.62, r * 0.45), Vector2(-r * 0.3, r * 0.68), TAR_SHINE, r * 0.1, true)
	canvas.draw_circle(Vector2(r * 0.4, r * 0.45), r * 0.08, TAR_SHINE, true, -1.0, true)


## A clear block around the piece. It cracks as it is about to thaw.
static func ice(canvas: CanvasItem, center: Vector2, r: float, left: float) -> void:
	var w := r * 1.35
	var top := center.y - r * 1.4
	var low := center.y + r * 1.2
	var cut := r * 0.4
	var face := PackedVector2Array([Vector2(center.x - w, top + cut), Vector2(center.x + w - cut, top + cut), Vector2(center.x + w - cut, low), Vector2(center.x - w, low)])
	var lid := PackedVector2Array([Vector2(center.x - w, top + cut), Vector2(center.x - w + cut, top), Vector2(center.x + w, top), Vector2(center.x + w - cut, top + cut)])
	var flank := PackedVector2Array([Vector2(center.x + w - cut, top + cut), Vector2(center.x + w, top), Vector2(center.x + w, low - cut), Vector2(center.x + w - cut, low)])
	canvas.draw_colored_polygon(face, Color(ICE, 0.5))
	canvas.draw_colored_polygon(lid, Color(ICE.lightened(0.6), 0.8))
	canvas.draw_colored_polygon(flank, Color(ICE.darkened(0.25), 0.65))
	for side: PackedVector2Array in [face, lid, flank]:
		side.append(side[0])
		canvas.draw_polyline(side, Color(1, 1, 1, 0.9), 2.0, true)
	for i in 2:
		var x := center.x - w * (0.55 - i * 0.28)
		canvas.draw_line(Vector2(x, low - r * 0.5), Vector2(x + r * 0.7, top + cut * 1.6), Color(1, 1, 1, 0.55), 4.0 - i * 2.0, true)
	if left < 1.0:
		canvas.draw_polyline(PackedVector2Array([Vector2(center.x + r * 0.1, top + cut), center + Vector2(-r * 0.2, -r * 0.4), center + Vector2(r * 0.35, r * 0.1), Vector2(center.x, low)]), Color.WHITE, 2.0, true)


## A mug that swings overhead, with bubbles rising from it.
static func beer(canvas: CanvasItem, center: Vector2, r: float, time: float) -> void:
	var at := center + Vector2(sin(time * 2.7) * r * 0.5, -r * 1.75)
	var size := maxf(12.0, r * 0.62)
	for i in 4:
		var rise := fmod(time * 0.8 + i * 0.25, 1.0)
		canvas.draw_circle(at + Vector2(sin(time * 4.0 + i * 2.0) * 8.0 + (i - 1.5) * 6.0, -rise * 26.0), 3.6 * (1.0 - rise * 0.5), Color(1, 0.96, 0.8, 0.9 * (1.0 - rise)), true, -1.0, true)
	canvas.draw_circle(at, size + 2.0, Palette.INK, true, -1.0, true)
	canvas.draw_circle(at, size, BEER, true, -1.0, true)
	UnitShape.draw_icon(canvas, IconLibrary.get_icon("beer-stein"), at, size, 1, Color.WHITE)


## Streaks behind a charging piece.
static func speed_lines(canvas: CanvasItem, center: Vector2, r: float, heading: Vector2, time: float) -> void:
	var across := heading.orthogonal()
	for i in 5:
		var shift := fmod(time * 3.0 + i * 0.37, 1.0)
		var from := center - heading * r * (1.25 + shift * 0.8) + across * r * (i - 2) * 0.42
		canvas.draw_line(from, from - heading * r * (1.5 - absf(i - 2) * 0.3), Color(1, 0.97, 0.85, 0.85 * (1.0 - shift)), 3.0, true)
