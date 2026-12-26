extends Node2D
## What units do to the ground itself, drawn under everyone: tunnels with their two holes, and the mound of earth
## above whoever is on the way through. While a Bone Colossus is about, also the bones it can pick up. Only reads from the sim.

const StateLook := preload("res://view/state_look.gd")
const EARTH := Color(0.36, 0.25, 0.15)
const PIT := Color(0.07, 0.04, 0.03)
const HOLE := 24.0
const BONES := preload("res://assets/icons/crossed-bones.svg")
const BONES_SIZE := 24.0

var _sim: BattleSim
var _alpha := 0.0
var _time := 0.0
## Tunnel -> how open its far hole is, from 0 to 1.
var _open: Dictionary = {}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func sync(sim: BattleSim, alpha: float, delta: float) -> void:
	_sim = sim
	_alpha = alpha
	_time += delta
	for hole: BattleSim.Tunnel in _open.keys():
		if not sim.tunnels.has(hole):
			_open.erase(hole)
	for hole in sim.tunnels:
		var before: float = _open.get(hole, 0.0)
		_open[hole] = move_toward(before, 1.0 if hole.uses > 0 or before > 0.0 else 0.0, delta * 5.0)
	queue_redraw()


func _draw() -> void:
	if _sim == null:
		return
	for puddle in _sim.puddles:
		_draw_puddle(puddle)
	if _sim.units.any(func(u: SimUnit) -> bool: return u.is_alive() and u.def.has("bones")):
		for fallen in _sim.remains:
			var age := (_sim.tick - int(fallen["tick"])) * BattleSim.DT
			var solid := clampf(age * 2.0, 0.0, 1.0) * clampf((BattleSim.REMAINS_TIME - age) / 3.0, 0.0, 1.0)
			var spot := Rect2(fallen["pos"] + Vector2(-0.5, -0.1) * BONES_SIZE, Vector2.ONE * BONES_SIZE)
			draw_texture_rect(BONES, Rect2(spot.position + Vector2(1, 2), spot.size), false, Color(PIT, 0.7 * solid))
			draw_texture_rect(BONES, spot, false, Color(UnitView.BONE, solid))
	for hole in _sim.tunnels:
		var shown := clampf(hole.fading / BattleSim.HOLE_LINGER * 2.0, 0.0, 1.0)
		_draw_way(hole, shown)
		_draw_hole(hole.from, shown, hole.side, 0)
		_draw_hole(hole.to, shown * float(_open.get(hole, 0.0)), hole.side, hole.uses)
	for u in _sim.units:
		if u.air_left > 0.0 and u.air_kind == "dug":
			_draw_mound(u.prev_pos.lerp(u.pos, _alpha), u.radius)


## Crumbs of earth along the tunnel, so it stays clear which holes belong together.
func _draw_way(hole: BattleSim.Tunnel, shown: float) -> void:
	var reach := hole.from.distance_to(hole.to)
	if float(_open.get(hole, 0.0)) <= 0.0:
		# Only as far as it has been dug.
		for u in _sim.units:
			if u.tunnel == hole and u.air_left > 0.0:
				reach = hole.from.distance_to(u.pos)
	var dir := (hole.to - hole.from).normalized()
	var normal := dir.orthogonal()
	for i in int(reach / 13.0):
		var wobble := sin(i * 2.4) * 4.0
		draw_circle(hole.from + dir * (i + 0.5) * 13.0 + normal * wobble, 2.6 + 1.6 * absf(sin(i * 1.7)), Color(EARTH, 0.45 * shown), true, -1.0, true)


## `uses` shows as pips under the hole: how many more can go through.
func _draw_hole(at: Vector2, shown: float, side: int, uses: int) -> void:
	if shown <= 0.0:
		return
	var size := HOLE * (0.4 + 0.6 * shown)
	for i in 14:
		var out := Vector2.from_angle(TAU * i / 14.0)
		draw_circle(at + Vector2(out.x, out.y * 0.5) * size * 1.08, 4.5 + 2.0 * absf(sin(i * 2.1)), Color(EARTH.lightened(0.12 * absf(sin(i * 1.3))), shown), true, -1.0, true)
	draw_set_transform(at, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, size, Color(PIT, shown), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	for i in uses:
		var pip := at + Vector2((i - (uses - 1) * 0.5) * 13.0, size * 0.5 + 15.0)
		draw_circle(pip, 5.0, Color(Palette.INK, 0.9 * shown), true, -1.0, true)
		draw_circle(pip, 3.5, Color(Palette.SIDE[side].lightened(0.25), shown), true, -1.0, true)


## Drawn as round as it works, since units are in it when their middle is. It spreads as it lands and shrinks as it dries.
func _draw_puddle(puddle: Dictionary) -> void:
	var at: Vector2 = puddle["pos"]
	var age: float = puddle["time"] - puddle["left"]
	var shown := minf(1.0, puddle["left"] * 1.2) * ease(minf(1.0, age * 5.0 + (0.8 if puddle["kind"] == "fire" else 0.0)), 0.4)
	var reach: float = float(puddle["radius"]) * shown
	if reach < 3.0:
		return
	var seed_value: int = puddle["seed"]
	match puddle["kind"]:
		"tar", "fire":
			_blot(at, reach, StateLook.TAR.lightened(0.12), seed_value)
			_blot(at, reach * 0.93, StateLook.TAR, seed_value)
			for i in 4:
				var pop := fmod(_time * 0.6 + i * 0.27, 1.0)
				var spot := at + Vector2.from_angle(seed_value + i * 2.2) * reach * 0.55
				draw_arc(spot, 2.0 + pop * 7.0, 0.0, TAU, 14, Color(StateLook.TAR_SHINE, 0.8 * (1.0 - pop)), 2.0, true)
			draw_arc(at, reach * 0.72, 3.6, 4.5, 16, Color(StateLook.TAR_SHINE, 0.7), 4.0, true)
			if puddle["kind"] == "fire":
				_blot(at, reach * 0.9, Color(0.9, 0.3, 0.05, 0.6), seed_value)
				for i in 9:
					var spot := Vector2.from_angle(seed_value + i * 2.4) * reach * (0.2 + 0.7 * i / 9.0)
					StateLook.flames(self, at + spot, reach * 0.17, _time + i * 0.7, false)
		"poison":
			_blot(at, reach, Color(0.16, 0.3, 0.05, 0.8), seed_value)
			_blot(at, reach * 0.92, Color(0.45, 0.75, 0.16, 0.75), seed_value)
			for i in 6:
				var pop := fmod(_time * 0.7 + i * 0.19, 1.0)
				var spot := at + Vector2.from_angle(seed_value + i * 2.4) * reach * (0.2 + 0.1 * i)
				draw_circle(spot - Vector2(0, pop * 8.0), 2.0 + 4.0 * pop, Color(0.75, 1.0, 0.35, 0.9 * (1.0 - pop)), true, -1.0, true)
		"ice":
			_blot(at, reach, Color(1, 1, 1, 0.8), seed_value)
			_blot(at, reach * 0.93, Color(StateLook.ICE, 0.85), seed_value)
			for i in 4:
				var way := Vector2.from_angle(seed_value + i * 1.7) * reach * 0.8
				draw_line(at + way * 0.15, at + way, Color(1, 1, 1, 0.7), 1.5, true)
				draw_line(at + way * 0.55, at + way * 0.55 + way.rotated(0.9) * 0.3, Color(1, 1, 1, 0.7), 1.5, true)


func _blot(at: Vector2, reach: float, color: Color, seed_value: int) -> void:
	var points := PackedVector2Array()
	for i in 28:
		var angle := TAU * i / 28.0
		points.append(at + Vector2.from_angle(angle) * reach * (0.95 + 0.06 * sin(angle * 3.0 + seed_value) + 0.05 * sin(angle * 7.0 + seed_value * 2.0)))
	draw_colored_polygon(points, color)


func _draw_mound(at: Vector2, radius: float) -> void:
	var size := radius * 1.5
	for i in 9:
		var spot := Vector2(cos(i * 2.4), sin(i * 2.4) * 0.45) * size * (0.35 + 0.65 * i / 9.0)
		var bump := 6.0 + 3.0 * sin(_time * 16.0 + i * 1.9)
		draw_circle(at + spot + Vector2(0, 2), bump + 1.5, Color(PIT, 0.7), true, -1.0, true)
		draw_circle(at + spot, bump, EARTH.lightened(0.05 * (i % 4)), true, -1.0, true)
