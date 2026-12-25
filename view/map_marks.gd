extends Node2D
## What the battle leaves on the map: an ink cross where a unit fell, scorched paper after fire and explosions,
## and cracks where something heavy landed. They stay until the battle ends. Only reads from the sim.

## The marks look different now and need painting again.
signal changed

const GROW_TIME := 0.35
## The oldest marks go once there are more than this.
const MAX_MARKS := 90
const BURN := Color(0.09, 0.05, 0.03)
const CROSS_ALPHA := 0.8
const BURN_ALPHA := 0.085

## {"kind", "pos", "age", ...}, with shapes worked out when the mark is made.
var _marks: Array[Dictionary] = []
## uids of the dead that already have their cross.
var _fallen := {}
var _last_tick := 0


func sync(sim: BattleSim, delta: float) -> void:
	var growing := false
	for mark in _marks:
		growing = growing or mark["age"] < GROW_TIME
		mark["age"] += delta
	for u in sim.units:
		if not u.is_alive() and not _fallen.has(u.uid):
			_fallen[u.uid] = true
			if _leaves_cross(u):
				_add_cross(u)
	for effect in sim.effects:
		if int(effect["tick"]) > _last_tick:
			_mark_effect(effect)
	_last_tick = sim.tick
	if growing or (not _marks.is_empty() and _marks[-1]["age"] == 0.0):
		queue_redraw()
		changed.emit()


func _leaves_cross(u: SimUnit) -> bool:
	return not u.def.get("token", false) and not u.def.get("self_destruct", false) and not u.def.has("hatch")


func _mark_effect(effect: Dictionary) -> void:
	var at: Vector2 = effect["pos"]
	var radius := float(effect["radius"])
	match effect["kind"]:
		"explosion":
			_add_burn(at, radius * 0.75)
		"splash":
			_add_burn(at, radius * 0.45)
		"lightning":
			_add_burn(at, radius * 1.3)
			add_cracks(at, radius * 2.0, 5)
		"slam":
			add_cracks(at, radius * 0.8, 9)
		"breath":
			var dir: Vector2 = effect["dir"]
			for i in 4:
				var share := (i + 1.0) / 4.0
				var spread := float(effect["angle"]) * randf_range(-0.45, 0.45)
				_add_burn(at + dir.rotated(spread) * radius * share * 0.92, radius * (0.09 + 0.13 * share))


func _add(mark: Dictionary) -> void:
	mark["age"] = 0.0
	_marks.append(mark)
	if _marks.size() > MAX_MARKS:
		_marks.pop_front()


func _add_cross(u: SimUnit) -> void:
	var reach := clampf(u.radius * 0.8, 10.0, 26.0)
	var strokes: Array[PackedVector2Array] = []
	for angle: float in [PI * 0.25, PI * 0.75]:
		var arm := Vector2.from_angle(angle + randf_range(-0.14, 0.14)) * reach * randf_range(0.9, 1.1)
		var side := arm.normalized().orthogonal() * reach * 0.19
		# A pen stroke: heavy where it starts, thin where the pen leaves the paper.
		strokes.append(PackedVector2Array([-arm + side * 0.7, -arm * 0.5 + side, arm, -arm * 0.5 - side, -arm - side * 0.7]))
	var drops: Array[Vector3] = []
	for i in 3:
		var spot := Vector2.from_angle(randf() * TAU) * reach * randf_range(0.9, 1.5)
		drops.append(Vector3(spot.x, spot.y, randf_range(0.7, 1.7)))
	var ink: Color = Palette.INK.lerp(Palette.SIDE[u.side].darkened(0.4), 0.6)
	_add({"kind": "cross", "pos": u.pos + Vector2(-u.look_dir() * UnitView.TOPPLE_DIST, u.radius), "strokes": strokes, "drops": drops, "color": ink})


func _add_burn(at: Vector2, reach: float) -> void:
	for mark in _marks:
		# Shelling the same spot again doesn't pile up until the map is black.
		if mark["kind"] == "burn" and mark["pos"].distance_to(at) < (reach + mark["reach"]) * 0.45:
			return
	var layers: Array[PackedVector2Array] = []
	for layer in 3:
		var points := PackedVector2Array()
		var phase := randf() * TAU
		for i in 28:
			var angle := TAU * i / 28.0
			var wobble := 1.0 + 0.10 * sin(angle * 3.0 + phase) + 0.07 * sin(angle * 7.0 + phase * 2.0) + randf_range(-0.05, 0.05)
			points.append(Vector2.from_angle(angle) * reach * (1.0 - layer * 0.25) * wobble)
		layers.append(points)
	_add({"kind": "burn", "pos": at, "reach": reach, "layers": layers})


func add_cracks(at: Vector2, reach: float, count: int) -> void:
	var lines: Array[PackedVector2Array] = []
	var turn := randf() * TAU
	for i in count:
		var angle := turn + TAU * i / count + randf_range(-0.25, 0.25)
		var length := reach * randf_range(0.6, 1.0)
		var points := PackedVector2Array()
		for step in 6:
			angle += randf_range(-0.5, 0.5)
			var before := points[-1] if step > 0 else Vector2.from_angle(angle) * reach * 0.15
			points.append(before + Vector2.from_angle(angle) * length * 0.16)
		lines.append(points)
	_add({"kind": "cracks", "pos": at, "lines": lines})


func _draw() -> void:
	# Burns first, so that no cross disappears under one.
	for kind: String in ["burn", "cracks", "cross"]:
		for mark in _marks:
			if mark["kind"] == kind:
				_draw_mark(mark, minf(1.0, mark["age"] / GROW_TIME))
	draw_set_transform(Vector2.ZERO)


func _draw_mark(mark: Dictionary, shown: float) -> void:
	draw_set_transform(mark["pos"])
	match mark["kind"]:
		"burn":
			for points: PackedVector2Array in mark["layers"]:
				draw_colored_polygon(points, Color(BURN, BURN_ALPHA * shown))
		"cracks":
			for points: PackedVector2Array in mark["lines"]:
				for i in points.size() - 1:
					draw_line(points[i], points[i + 1], Color(BURN, 0.45 * shown), 2.2 - 0.35 * i, true)
		"cross":
			var color := Color(mark["color"], CROSS_ALPHA * shown)
			for points: PackedVector2Array in mark["strokes"]:
				draw_colored_polygon(points, color)
			for drop: Vector3 in mark["drops"]:
				draw_circle(Vector2(drop.x, drop.y), drop.z, color, true, -1.0, true)
