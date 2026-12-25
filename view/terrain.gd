extends RefCounted
## The land shown on the map: smooth hills and hollows, so that its contour lines work like real ones.
## They close around peaks, never cross, and lie closer together on steep ground. `battlefield.gdshader` draws
## the lines from the same heights, so `height()` here and there must stay the same.

const HILLS := 8
const HOLLOWS := 2
## Height between two contour lines. Every fifth is an index line, drawn thicker.
const STEP := 0.1
const INDEX_EVERY := 5
## Meters per height step, for the numbers on the index lines.
const STEP_METERS := 20

## Per hill: middle x and y, 1 / width squared, height. Hollows have negative heights.
var hills := PackedVector4Array()
## Per hill: the direction it stretches in, and how much.
var ridges := PackedVector4Array()
var phase := 0.0


func setup(sheet: Rect2, seed_value: int) -> RefCounted:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	phase = rng.randf_range(0.0, 50.0)
	var flip := rng.randi() % 2
	for i in HILLS + HOLLOWS:
		var hollow := i >= HILLS
		# Hills stand along the upper and lower edge in turn, which leaves gentle ground where most of the fighting is.
		var column := (i + rng.randf_range(0.2, 0.8)) / HILLS if not hollow else (i - HILLS + rng.randf_range(0.3, 0.7)) / HOLLOWS
		var row := rng.randf_range(0.1, 0.27)
		if hollow:
			row = rng.randf_range(0.42, 0.58)
		elif i % 2 == flip:
			row = 1.0 - row
		var width := rng.randf_range(75.0, 125.0)
		var tall := rng.randf_range(0.55, 1.15) if not hollow else rng.randf_range(-0.4, -0.25)
		var at := sheet.position + sheet.size * Vector2(column, row)
		hills.append(Vector4(at.x, at.y, 1.0 / (width * width), tall))
		var along := Vector2.from_angle(rng.randf_range(-0.6, 0.6))
		ridges.append(Vector4(along.x, along.y, rng.randf_range(0.3, 0.75), 0.0))
	return self


func height(p: Vector2) -> float:
	# Bends the land a little, so that the lines look surveyed and not drawn with a compass.
	var q := p + 13.0 * Vector2(sin(p.y / 47.0 + phase), sin(p.x / 53.0 + phase * 1.7))
	q += 4.0 * Vector2(sin(p.y / 17.0 + phase * 2.3), sin(p.x / 19.0 + phase * 0.6))
	var h := 0.5 + 0.13 * sin(q.x / 131.0 + phase) * sin(q.y / 103.0 + phase * 1.3) + 0.07 * sin((q.x + q.y) / 83.0 + phase * 2.1)
	for i in hills.size():
		var gap := q - Vector2(hills[i].x, hills[i].y)
		var along := gap.x * ridges[i].x + gap.y * ridges[i].y
		var across := gap.y * ridges[i].x - gap.x * ridges[i].y
		h += hills[i].w * exp(-(along * along * ridges[i].z + across * across) * hills[i].z)
	return h


func slope(p: Vector2) -> Vector2:
	return Vector2(height(p + Vector2(1, 0)) - height(p - Vector2(1, 0)), height(p + Vector2(0, 1)) - height(p - Vector2(0, 1))) * 0.5


## The summits: climbs from each hill's middle to the highest point near it. Hills that melt into a neighbor share one.
func peaks(within: Rect2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in HILLS:
		var at := Vector2(hills[i].x, hills[i].y)
		var stride := 8.0
		while stride > 0.3:
			var best := at
			for turn in 8:
				var there := at + Vector2.from_angle(TAU * turn / 8.0) * stride
				if height(there) > height(best):
					best = there
			if best == at:
				stride *= 0.5
			at = best
		if within.has_point(at) and not out.any(func(other: Vector2) -> bool: return other.distance_to(at) < 40.0):
			out.append(at)
	return out


## Spots on index lines for their heights: {"pos", "angle", "text"}, going down from every other summit.
func labels(within: Rect2, most := 4) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tops := peaks(within)
	for i in range(0, tops.size(), 2):
		var at := tops[i]
		var every := STEP * INDEX_EVERY
		var level := floorf((height(at) - 0.04) / every) * every
		# Toward the middle of the map, where the slope is in full view.
		var dir := (Vector2(at.x + 60.0 * (1.0 if i % 4 == 0 else -1.0), within.get_center().y) - at).normalized()
		for step in 160:
			if height(at) <= level:
				break
			at += dir
		if height(at) > level or not within.has_point(at) or out.size() >= most:
			continue
		var line := slope(at).orthogonal().angle()
		# Never upside down.
		if absf(line) > PI * 0.5:
			line -= PI * signf(line)
		out.append({"pos": at, "angle": line, "text": str(roundi(level / STEP) * STEP_METERS)})
	return out
