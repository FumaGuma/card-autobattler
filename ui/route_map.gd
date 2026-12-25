extends Control
## The map of the run: columns of battles, shops and events with roads between them, the boss at the far end.
## Stops behind the army are crossed out, the ones it can go to next are ringed, and the ones it can no longer reach fade.
## The map is inked in when a run begins. When the player sets out, the army, a small piece, walks to the chosen stop.

## A stop that the army can go to was clicked, or clicked again while it was already chosen.
signal picked(row: int)
signal confirmed
## The army has walked to the chosen stop.
signal arrived

const InfoPanel := preload("res://ui/info_panel.gd")
const EnergyTower := preload("res://sim/energy_tower.gd")
const Factions := preload("res://data/factions.gd")
const TowerView := preload("res://view/tower_view.gd")
const RADIUS := {"normal": 24.0, "elite": 27.0, "boss": 36.0, "shop": 22.0, "event": 22.0}
const RED_INK := Color(0.60, 0.12, 0.08)
const FADED := 0.32
## Seconds until the whole map is inked in, until a cross is drawn, and that the army walks.
const INK_TIME := 1.5
const CROSS_TIME := 0.4
const WALK_TIME := 0.75
const ARMY_RADIUS := 14.0
const ARMY_SPOT := Vector2(-25, 20)
## Room under a stop for its name.
const LABEL_ROOM := 42.0

## The run and step drawn last, so that each step is only animated once.
static var _shown_run := 0
static var _shown_step := -1

var _run: RunState
## The row chosen in the next column, or -1.
var _chosen := -1
var _compact := false
var _hovered := Vector2i(-1, -1)
## Stops the army can still get to, as keys.
var _open := {}
var _time := 0.0
var _inking := false
var _crossing := false
## Share of the road to the chosen stop that the army has walked. Negative while it stands.
var _walk := -1.0


## `compact` leaves out names and notes, for looking back at a finished run.
func setup(run: RunState, compact := false) -> Control:
	_run = run
	_compact = compact
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)
	var same_run := _shown_run == run.get_instance_id()
	_inking = not same_run and run.trail.is_empty()
	_crossing = same_run and _shown_step == run.trail.size() - 1
	_shown_run = run.get_instance_id()
	_shown_step = run.trail.size()
	_find_open()
	return self


func choose(row: int) -> void:
	_chosen = row
	queue_redraw()


## Walks the army to the chosen stop, then emits `arrived`.
func set_out() -> void:
	if _walk >= 0.0:
		return
	_inking = false
	_crossing = false
	var tween := create_tween()
	tween.tween_method(func(share: float) -> void:
		_walk = share
		queue_redraw(), 0.0, 1.0, WALK_TIME).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void: arrived.emit())


func _process(delta: float) -> void:
	if not _inking and not _crossing:
		return
	_time += delta
	if _time > (INK_TIME + 0.4 if _inking else CROSS_TIME):
		_inking = false
		_crossing = false
	queue_redraw()


func _find_open() -> void:
	var rows := _run.reachable()
	for i in range(_run.trail.size(), _run.columns.size()):
		var next: Array[int] = []
		for row in rows:
			_open[Vector2i(i, row)] = true
			for link: int in _run.columns[i][row]["links"]:
				if not next.has(link):
					next.append(link)
		rows = next


func _stop(place: Vector2i) -> Dictionary:
	return _run.columns[place.x][place.y]


func _radius(stop: Dictionary) -> float:
	return RADIUS[stop.get("kind", stop["stop"])] * (0.72 if _compact else 1.0)


func _point(place: Vector2i) -> Vector2:
	var step := size.x / _run.columns.size()
	var rows: int = _run.columns[place.x].size()
	var room := 0.0 if _compact else LABEL_ROOM
	var lane := size.y / rows
	# A little out of line, as if drawn by hand.
	var nudge := Vector2(hash([_run.seed_value, place.x, place.y]) % 11 - 5, hash([place.y, _run.seed_value, place.x]) % 15 - 7)
	if rows == 1:
		nudge = Vector2.ZERO
	return Vector2(step * (place.x + 0.5), lane * (place.y + 0.5) - room * 0.5) + nudge * (0.5 if _compact else 1.0)


## Where the army stands, or where it enters the map.
func _start() -> Vector2:
	var column := _run.trail.size() - 1
	return Vector2(-6, size.y * 0.5) if column < 0 else _point(Vector2i(column, _run.trail[-1]))


func _place_at(point: Vector2) -> Vector2i:
	for i in _run.columns.size():
		for row in _run.columns[i].size():
			var place := Vector2i(i, row)
			if point.distance_to(_point(place)) <= _radius(_stop(place)) + 7.0:
				return place
	return Vector2i(-1, -1)


func _is_next(place: Vector2i) -> bool:
	return place.x == _run.trail.size() and _open.has(place)


func _gui_input(event: InputEvent) -> void:
	if _compact or _walk >= 0.0:
		return
	if event is InputEventMouse:
		var place := _place_at(event.position)
		var can_go := place.x >= 0 and _is_next(place)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_go else Control.CURSOR_ARROW
		if can_go and Touch.is_pick(event, self):
			accept_event()
			if place.y == _chosen:
				confirmed.emit()
			else:
				picked.emit(place.y)


## Hovering a stop tells what it is about, so the deck can be built for what lies ahead.
func hover_key() -> String:
	# A lifted finger is nowhere, so the stop it tapped stays the one in question.
	if not Touch.on or _hovered.x < 0 or get_global_rect().has_point(get_global_mouse_position()):
		_hovered = _place_at(get_local_mouse_position())
	return "" if _hovered.x < 0 else "stop %d %d" % [_hovered.x, _hovered.y]


func hover_panel() -> Control:
	var stop := _stop(_hovered)
	if stop["stop"] == "battle":
		return InfoPanel.new().show_encounter(stop, EnergyTower.text_of(_run.data["energy_tower"]) if stop["tower"] else "", _run.reward_text(stop))
	return InfoPanel.new().show_note(stop["name"], stop["about"])


func hover_rect() -> Rect2:
	var reach := Vector2.ONE * _radius(_stop(_hovered))
	return Rect2(global_position + _point(_hovered) - reach, reach * 2.0)


## How many columns the pen has reached.
func _inked() -> float:
	return _time / INK_TIME * _run.columns.size() if _inking else INF


func _draw() -> void:
	var step := _run.trail.size()
	if step == 0:
		for row in _run.columns[0].size():
			_draw_road(_start(), Vector2i(0, row), true, false, true)
	for i in _run.columns.size() - 1:
		for row in _run.columns[i].size():
			for link: int in _run.columns[i][row]["links"]:
				var from := Vector2i(i, row)
				var walked := i + 1 < step and _run.trail[i] == row and _run.trail[i + 1] == link
				var here := i == step - 1 and _run.trail[i] == row and not _run.is_finished()
				_draw_road(_point(from), Vector2i(i + 1, link), here or _open.has(from), walked, here)
	for i in _run.columns.size():
		for row in _run.columns[i].size():
			_draw_stop(Vector2i(i, row))
	if not _run.is_finished():
		_draw_army()


func _bend(to: Vector2i) -> float:
	return 9.0 if (to.x + to.y) % 2 == 0 else -9.0


func _road_control(from: Vector2, to: Vector2i) -> Vector2:
	return (from + _point(to)) * 0.5 + Vector2(0, _bend(to))


func _curve(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


## Dashes from stop to stop, leaving room around both. `open` roads can still be taken, `walked` ones were,
## and those `from_army` start where the army stands.
func _draw_road(from: Vector2, to: Vector2i, open: bool, walked: bool, from_army: bool) -> void:
	var end := _point(to)
	var control := _road_control(from, to)
	var length := from.distance_to(end)
	var near := 4.0 if to.x == 0 else 30.0 * (0.72 if _compact else 1.0)
	var far := _radius(_stop(to)) + 7.0
	var inked := clampf(_inked() - to.x + 0.4, 0.0, 1.0)
	var chosen := from_army and to.y == _chosen
	var color := Color(Palette.INK, 0.68 if open else 0.68 * FADED)
	var width := 2.4
	if walked:
		color = RED_INK
		width = 3.4
	elif chosen:
		color = Palette.SIDE[0].darkened(0.35)
		width = 3.4
	var at := near
	while at < length - far:
		var share := at / length
		if share > inked:
			break
		var red := chosen and _walk > share
		draw_line(_curve(from, control, end, share), _curve(from, control, end, minf(at + 6.0, length - far + 2.0) / length), RED_INK if red else color, width, true)
		at += 11.0


func _draw_stop(place: Vector2i) -> void:
	var stop := _stop(place)
	var at := _point(place)
	var shown := clampf((_inked() - place.x) * 1.8, 0.0, 1.0)
	if shown <= 0.0:
		return
	var step := _run.trail.size()
	var visited := place.x < step and _run.trail[place.x] == place.y
	var open := _open.has(place)
	var next := _is_next(place) and not _compact
	var fade := 1.0 if open or visited else FADED
	# Stamped onto the map: a little too large at first.
	var press := shown + 0.35 * sin(PI * shown)
	draw_set_transform(at * (1.0 - press), 0.0, Vector2.ONE * press)
	var r := _radius(stop)
	var ink := _ink(stop)
	if next:
		var chosen := place.y == _chosen
		draw_circle(at, r + 8.0, Color(Palette.PAPER_LIGHT, 0.75 if chosen else 0.35), true, -1.0, true)
		draw_arc(at, r + 7.0, 0.3, TAU + 0.1, 48, Color(Palette.SIDE[0].darkened(0.3), 1.0 if chosen else 0.5), 3.4 if chosen else 1.8, true)
	var paper := Palette.PAPER_LIGHT if open else Palette.PAPER_DARK.lerp(Palette.PAPER, 0.4)
	match stop["stop"]:
		"battle":
			_draw_token(at, r, stop["kind"], Color(paper, fade), Color(ink, fade))
		"shop":
			_draw_stall(at, r, Color(paper, fade), Color(ink, fade))
		"event":
			_draw_signpost(at, r, Color(paper, fade), Color(ink, fade))
	var icon := IconLibrary.get_icon(_icon_name(stop))
	if icon:
		var half := r * (0.66 if stop["stop"] == "battle" else 0.6)
		var middle := at + Vector2(0, r * 0.2 if stop["stop"] == "shop" else 0.0)
		draw_texture_rect(icon, Rect2(middle - Vector2.ONE * half, Vector2.ONE * half * 2.0), false, Color(ink, 0.45 if visited else fade))
	if open and stop.get("relic", false):
		_draw_relic_mark(at + Vector2(r, -r) * 0.85)
	if open and stop.get("tower", false):
		_draw_tower_mark(at + Vector2(-r, -r) * 0.85)
	if visited:
		_draw_visited(place, stop, at, r)
	draw_set_transform(Vector2.ZERO)
	if not _compact:
		_draw_name(stop, at + Vector2(0, r), next, Color(Palette.INK if next else Palette.INK_SOFT, shown * (0.75 if visited else 1.0 if open else 0.45)))


## Shops of a faction wear its color, elites brass and the boss red.
func _ink(stop: Dictionary) -> Color:
	match stop.get("kind", stop["stop"]):
		"elite":
			return Palette.BRASS.darkened(0.45)
		"boss":
			return RED_INK
		"shop":
			if Factions.all().has(stop["shop"]):
				return Factions.color(stop["shop"])
	return Palette.INK


func _icon_name(stop: Dictionary) -> String:
	return _leader(stop).get("icon", "") if stop["stop"] == "battle" else stop["icon"]


## A round token for a battle. Elites have spikes around them, the boss a second rim.
func _draw_token(at: Vector2, r: float, kind: String, paper: Color, ink: Color) -> void:
	if kind == "elite":
		for i in 12:
			var dir := Vector2.from_angle(TAU * i / 12.0)
			var side := dir.orthogonal() * r * 0.17
			draw_colored_polygon(PackedVector2Array([at + dir * r * 0.95 + side, at + dir * r * 1.24, at + dir * r * 0.95 - side]), ink)
	draw_circle(at + Vector2(1, 3), r, Color(0, 0, 0, 0.3 * paper.a), true, -1.0, true)
	draw_circle(at, r, Color(paper, 1.0 if paper.a >= 1.0 else paper.a), true, -1.0, true)
	draw_arc(at, r, 0, TAU, 40, ink, 3.0, true)
	if kind == "boss":
		draw_arc(at, r - 5.0, 0, TAU, 40, Color(ink, 0.7 * ink.a), 1.4, true)


## A market stall: a square counter under a striped awning.
func _draw_stall(at: Vector2, r: float, paper: Color, ink: Color) -> void:
	var body := Rect2(at + Vector2(-r * 0.86, -r * 0.55), Vector2(r * 1.72, r * 1.5))
	draw_rect(Rect2(body.position + Vector2(1, 3), body.size), Color(0, 0, 0, 0.3 * paper.a))
	draw_rect(body, paper)
	draw_rect(body, ink, false, 2.4)
	var stripes := 5
	var width := r * 2.3 / stripes
	for i in stripes:
		var x := at.x - r * 1.15 + width * i
		var color := ink if i % 2 == 0 else paper
		draw_rect(Rect2(x, at.y - r * 1.05, width, r * 0.42), color)
		draw_circle(Vector2(x + width * 0.5, at.y - r * 0.63), width * 0.5, color, true, -1.0, true)
	draw_line(at + Vector2(-r * 1.15, -r * 1.05), at + Vector2(r * 1.15, -r * 1.05), ink, 2.4, true)


## A slip of paper standing on its corner, for something unknown.
func _draw_signpost(at: Vector2, r: float, paper: Color, ink: Color) -> void:
	var corners := PackedVector2Array()
	for i in 5:
		corners.append(at + Vector2.from_angle(TAU * i / 4.0) * r * 1.22)
	var shadow := PackedVector2Array()
	for corner in corners.slice(0, 4):
		shadow.append(corner + Vector2(1, 3))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.3 * paper.a))
	draw_colored_polygon(corners.slice(0, 4), paper)
	draw_polyline(corners, ink, 2.4, true)


## Battles are crossed out, the latest one stroke by stroke. Shops and events get a tick.
func _draw_visited(place: Vector2i, stop: Dictionary, at: Vector2, r: float) -> void:
	var pen := 2.0
	if _crossing and place.x == _run.trail.size() - 1:
		pen = clampf(_time / CROSS_TIME, 0.0, 1.0) * 2.0
	var d := r * 0.75
	if stop["stop"] == "battle":
		_draw_stroke(at + Vector2(-d, -d), at + Vector2(d, d * 0.9), pen)
		_draw_stroke(at + Vector2(d * 0.9, -d), at + Vector2(-d, d), pen - 1.0)
	else:
		_draw_stroke(at + Vector2(-d * 0.7, d * 0.1), at + Vector2(-d * 0.1, d * 0.8), pen)
		_draw_stroke(at + Vector2(-d * 0.1, d * 0.8), at + Vector2(d, -d * 0.7), pen - 1.0)


func _draw_stroke(from: Vector2, to: Vector2, share: float) -> void:
	if share > 0.0:
		draw_line(from, from.lerp(to, minf(1.0, share)), RED_INK, 4.0, true)


## The name on up to two lines, then what kind of battle it is and which cards it pays with.
func _draw_name(stop: Dictionary, under: Vector2, next: bool, color: Color) -> void:
	var font := UiKit.heading_font
	var font_size := 16 if next else 14
	var width := size.x / _run.columns.size() - 4.0
	var lines := PackedStringArray([""])
	for word: String in String(stop["name"]).split(" "):
		var longer := (lines[-1] + " " + word).strip_edges()
		if lines[-1].is_empty() or font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
			lines[-1] = longer
		else:
			lines.append(word)
	var y := under.y + 20.0
	# A little bare paper around the letters, where roads pass under them.
	var paper := Color(Palette.PAPER.darkened(0.18), color.a * 0.6)
	for line in lines:
		draw_string_outline(font, Vector2(under.x - width * 0.5, y), line, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 7, paper)
		draw_string(font, Vector2(under.x - width * 0.5, y), line, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
		y += 14.0
	var kind: String = stop.get("kind", "normal")
	if kind != "normal":
		draw_string(ThemeDB.fallback_font, Vector2(under.x - width * 0.5, y), kind.capitalize(), HORIZONTAL_ALIGNMENT_CENTER, width, 13, Color(_ink(stop), color.a))
		y += 13.0
	if stop.get("card", false):
		draw_string(ThemeDB.fallback_font, Vector2(under.x - width * 0.5, y), "%s card" % _run.loot_name(stop), HORIZONTAL_ALIGNMENT_CENTER, width, 13, Color(Palette.BRASS.darkened(0.55), color.a))


## A flag piece that rocks while it walks, like the pieces in a battle.
func _draw_army() -> void:
	var at := _start()
	var turn := 0.0
	var spot := ARMY_SPOT
	if _run.trail.is_empty():
		spot = Vector2(8, 0)
	if _walk >= 0.0 and _chosen >= 0:
		var to := Vector2i(_run.trail.size(), _chosen)
		spot = spot.lerp(ARMY_SPOT, _walk)
		at = _curve(at, _road_control(at, to), _point(to), _walk)
		turn = sin(_walk * WALK_TIME * 16.0) * 0.14
		at.y -= absf(sin(_walk * WALK_TIME * 16.0)) * 4.0
	at += spot
	var shown := clampf((_inked() - 0.2) * 2.0, 0.0, 1.0)
	if shown <= 0.0:
		return
	at.y -= (1.0 - shown) * (1.0 - shown) * 40.0
	var color: Color = Palette.SIDE[0]
	var rim := color.darkened(0.55)
	draw_set_transform(at + Vector2(0, ARMY_RADIUS * 0.95), 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, ARMY_RADIUS, Color(0, 0, 0, 0.35 * shown))
	draw_set_transform(at, turn)
	draw_circle(Vector2(0, 2.5), ARMY_RADIUS, Color(rim.darkened(0.25), shown), true, -1.0, true)
	draw_circle(Vector2.ZERO, ARMY_RADIUS, Color(color, shown), true, -1.0, true)
	draw_arc(Vector2.ZERO, ARMY_RADIUS, 0.0, TAU, 32, Color(rim, shown), 2.0, true)
	var half := ARMY_RADIUS * 0.74
	draw_texture_rect(IconLibrary.get_icon("flying-flag"), Rect2(Vector2.ONE * -half, Vector2.ONE * half * 2.0), false, Color(1, 1, 1, shown))
	draw_set_transform(Vector2.ZERO)


## A small jewel beside battles that award a relic.
func _draw_relic_mark(at: Vector2) -> void:
	draw_circle(at + Vector2(1, 2), 10.0, Color(0, 0, 0, 0.3), true, -1.0, true)
	draw_circle(at, 10.0, Palette.BRASS, true, -1.0, true)
	draw_arc(at, 10.0, 0, TAU, 24, Palette.BRASS.darkened(0.5), 1.5, true)
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -6), at + Vector2(5, 0), at + Vector2(0, 6), at + Vector2(-5, 0)]), Palette.WAX)


## The tower from the battlefield's token, beside battles that have one.
func _draw_tower_mark(at: Vector2) -> void:
	draw_circle(at + Vector2(1, 2), 11.0, Color(0, 0, 0, 0.3), true, -1.0, true)
	draw_circle(at, 11.0, InfoPanel.TOWER, true, -1.0, true)
	draw_arc(at, 11.0, 0, TAU, 24, Palette.ENERGY.lightened(0.3), 1.5, true)
	var points := PackedVector2Array()
	for point: Vector2 in TowerView.EMBLEM:
		points.append(at + point * 11.0)
	draw_colored_polygon(points, Color.WHITE)


## The costliest unit in the army stands for it on the map, unless the encounter names a "leader".
func _leader(encounter: Dictionary) -> Dictionary:
	var best := {}
	for id in _run.data["decks"][encounter["deck"]]:
		var def: Dictionary = _run.data["units"][id]
		if encounter.get("leader", "") == id:
			return def
		if best.is_empty() or float(def.get("cost", 0)) > float(best.get("cost", 0)):
			best = def
	return best
