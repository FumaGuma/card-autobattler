extends Control
## The run's floors as a route inked on the map: crossed-out battles behind, the next one ringed, the boss at the end.
## The route is inked in when a run begins. After each battle the army, a small piece, walks on to the next one.

const InfoPanel := preload("res://ui/info_panel.gd")
const EnergyTower := preload("res://sim/energy_tower.gd")
const TowerView := preload("res://view/tower_view.gd")
const Badge := preload("res://ui/badge.gd")
const NODE_RADIUS := 25.0
const BOSS_RADIUS := 31.0
## Up and down steps that keep the route from looking like a straight progress bar.
const WAVE := [10.0, -12.0, 8.0, -10.0, 12.0, -4.0]
const RED_INK := Color(0.60, 0.12, 0.08)
## Seconds until the whole route is inked in.
const INK_TIME := 1.5
## When a walk's steps happen, in seconds: the last battle is crossed out, the army walks, the next one is ringed.
const CROSS_TIME := 0.4
const WALK_TIME := 1.0
const RING_TIME := 0.35
const ARMY_RADIUS := 15.0
const ARMY_SPOT := Vector2(-30, 23)

## The run and floor drawn last, so that each step is only animated once.
static var _shown_run := 0
static var _shown_floor := -1

var _run: RunState
var _current := 0
var _lost_at := -1
## The floor under the mouse, or -1.
var _hovered := -1
var _time := INF
## Whether the route is being inked in for the first time, and whether the army is walking.
var _inking := false
var _walking := false
var _step := 0.0


## `lost_at` marks the floor where the run ended, or -1.
func setup(run: RunState, lost_at := -1) -> Control:
	_run = run
	_current = run.floor_index
	_lost_at = lost_at
	custom_minimum_size = Vector2(0, 124)
	mouse_filter = Control.MOUSE_FILTER_PASS
	if lost_at < 0 and not run.is_finished():
		var same_run := _shown_run == run.get_instance_id()
		_inking = not same_run and _current == 0
		_walking = same_run and _shown_floor == _current - 1
		_shown_run = run.get_instance_id()
		_shown_floor = _current
	_time = 0.0
	_place_shops.call_deferred()
	resized.connect(_place_shops)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)
	return self


func _process(delta: float) -> void:
	if not _inking and not _walking:
		set_process(false)
		return
	_time += delta
	_step += delta
	for child in get_children():
		child.modulate.a = clampf((_inked() - float(child.get_meta("road", 0)) - 0.6) * 3.0, 0.0, 1.0)
	if _time > INK_TIME + 0.3 and _time > CROSS_TIME + WALK_TIME + RING_TIME:
		_inking = false
		_walking = false
	queue_redraw()


## How many floors the pen has reached.
func _inked() -> float:
	return _time / INK_TIME * _run.floor_count() if _inking else INF


## 0 while the army is still at the last battle, 1 once it stands at the next one.
func _walked() -> float:
	return smoothstep(0.0, 1.0, (_time - CROSS_TIME) / WALK_TIME) if _walking else 1.0


func _point(i: int) -> Vector2:
	var step := size.x / _run.floor_count()
	return Vector2(step * (i + 0.5), 46.0 + WAVE[i % WAVE.size()])


## Hovering a battle tells what it is about, so the deck can be built for what lies ahead.
func hover_key() -> String:
	# A lifted finger is nowhere, so the floor it tapped stays the one in question.
	if Touch.on and _hovered >= 0 and not get_global_rect().has_point(get_global_mouse_position()):
		return "floor %d" % _hovered
	_hovered = -1
	for i in _run.floor_count():
		if get_local_mouse_position().distance_to(_point(i)) <= BOSS_RADIUS + 6.0:
			_hovered = i
	return "" if _hovered < 0 else "floor %d" % _hovered


func hover_panel() -> Control:
	var encounter: Dictionary = _run.encounters()[_hovered]
	return InfoPanel.new().show_encounter(encounter, EnergyTower.text_of(_run.data["energy_tower"]) if encounter["tower"] else "")


func hover_rect() -> Rect2:
	var reach := Vector2.ONE * BOSS_RADIUS
	return Rect2(global_position + _point(_hovered) - reach, reach * 2.0)


func _draw() -> void:
	var floors := _run.encounters()
	for i in floors.size() - 1:
		var share := 1.0 if i + 1 <= (_current if _lost_at < 0 else _lost_at) else 0.0
		if i == _current - 1 and _lost_at < 0:
			share = _walked()
		_draw_road(_point(i), _point(i + 1), share, clampf(_inked() - i - 0.4, 0.0, 1.0), 1.0 if i % 2 == 0 else -1.0)
	for i in floors.size():
		_draw_floor(i, floors[i])
	if _lost_at < 0 and _current < floors.size():
		_draw_army()


## A coin on the road for each shop still ahead.
func _place_shops() -> void:
	for child in get_children():
		child.free()
	for i in range(_current, _run.floor_count() - 1):
		if String(_run.encounters()[i]["shop"]).is_empty() or _lost_at >= 0:
			continue
		var bend := 1.0 if i % 2 == 0 else -1.0
		var at := _curve(_point(i), _road_control(_point(i), _point(i + 1), bend), _point(i + 1), 0.5)
		var coin := Badge.new().setup("coin", "", 24.0)
		coin.set_meta("road", i)
		add_child(coin)
		coin.size = Vector2.ONE * 24.0
		coin.position = at - coin.size * 0.5
		var label := UiKit.heading("Shop", 16, Palette.INK)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.set_meta("road", i)
		add_child(label)
		label.position = at + Vector2(-label.get_minimum_size().x * 0.5, 9)


func _road_control(from: Vector2, to: Vector2, bend: float) -> Vector2:
	return (from + to) * 0.5 + Vector2(0, 26.0 * bend)


## `walked` is the share of the road behind the army, `inked` the share that is on the map yet.
func _draw_road(from: Vector2, to: Vector2, walked: float, inked: float, bend: float) -> void:
	var control := _road_control(from, to, bend)
	var steps := 26
	for i in range(5, steps - 5, 2):
		if float(i) / steps > inked:
			break
		var red := walked > 0.0 and float(i) / steps <= walked
		var a := _curve(from, control, to, float(i) / steps)
		var b := _curve(from, control, to, float(i + 1) / steps)
		draw_line(a, b, RED_INK if red else Color(Palette.INK, 0.65), 3.5 if red else 2.5, true)


func _curve(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


## The army stands at the next battle, or is on its way there, rocking like the pieces in a battle.
func _draw_army() -> void:
	var at := _point(_current)
	var turn := 0.0
	var walked := _walked()
	if walked < 1.0:
		var from := _point(_current - 1)
		at = _curve(from, _road_control(from, at, 1.0 if (_current - 1) % 2 == 0 else -1.0), at, walked)
		if walked > 0.0:
			turn = sin(_step * 13.0) * 0.14
			at.y -= absf(sin(_step * 13.0)) * 4.0
	at += ARMY_SPOT
	var shown := clampf((_inked() - 0.5) * 2.0, 0.0, 1.0)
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
	var flag := IconLibrary.get_icon("flying-flag")
	var half := ARMY_RADIUS * 0.74
	draw_texture_rect(flag, Rect2(Vector2.ONE * -half, Vector2.ONE * half * 2.0), false, Color(1, 1, 1, shown))
	draw_set_transform(Vector2.ZERO)


func _draw_floor(i: int, encounter: Dictionary) -> void:
	var at := _point(i)
	var shown := clampf((_inked() - i) * 1.8, 0.0, 1.0)
	if shown <= 0.0:
		return
	# Stamped onto the map: a little too large at first.
	var press := shown + 0.35 * sin(PI * shown)
	draw_set_transform(at * (1.0 - press), 0.0, Vector2.ONE * press)
	var kind: String = encounter.get("kind", "normal")
	var r := BOSS_RADIUS if kind == "boss" else NODE_RADIUS
	var next := i == _current and _lost_at < 0
	var done := i < _current
	var rim := Palette.INK
	if kind == "elite":
		rim = Palette.BRASS.darkened(0.25)
	elif kind == "boss":
		rim = RED_INK
	var ring := 1.0
	if _walking:
		ring = clampf((_time - CROSS_TIME - WALK_TIME) / RING_TIME, 0.0, 1.0)
	if next and ring > 0.0:
		draw_circle(at, r + 9.0, Color(Palette.PAPER_LIGHT, 0.45 * ring), true, -1.0, true)
		draw_arc(at, r + 7.0, 0.3, lerpf(0.35, TAU + 0.1, ring), 48, Palette.SIDE[0].darkened(0.25), 3.0, true)
	draw_circle(at + Vector2(1, 3), r, Color(0, 0, 0, 0.3), true, -1.0, true)
	draw_circle(at, r, Palette.PAPER_DARK if done else Palette.PAPER_LIGHT, true, -1.0, true)
	draw_arc(at, r, 0, TAU, 40, rim, 3.0, true)
	if kind != "normal":
		draw_arc(at, r - 4.5, 0, TAU, 40, Color(rim, 0.7), 1.3, true)
	if encounter["relic"] and not done:
		_draw_relic_mark(at + Vector2(r, -r) * 0.85)
	if encounter["tower"] and not done:
		_draw_tower_mark(at + Vector2(-r, -r) * 0.85)
	var icon := IconLibrary.get_icon(_leader(encounter).get("icon", ""))
	if icon:
		var half := r * 0.66
		draw_texture_rect(icon, Rect2(at - Vector2.ONE * half, Vector2.ONE * half * 2.0), false, Color(rim, 0.4 if done else 1.0))
	if done:
		var d := r * 0.75
		# The latest cross is drawn stroke by stroke.
		var pen := 2.0
		if _walking and i == _current - 1:
			pen = clampf(_time / CROSS_TIME, 0.0, 1.0) * 2.0
		_draw_stroke(at + Vector2(-d, -d), at + Vector2(d, d * 0.9), pen)
		_draw_stroke(at + Vector2(d * 0.9, -d), at + Vector2(-d, d), pen - 1.0)
	draw_set_transform(Vector2.ZERO)
	var font := UiKit.heading_font
	var width := size.x / _run.floor_count()
	var name_color := Color(Palette.INK if next else Palette.INK_SOFT, shown)
	var y := 46.0 + BOSS_RADIUS + 31.0
	draw_string(font, Vector2(at.x - width * 0.5, y), encounter["name"], HORIZONTAL_ALIGNMENT_CENTER, width, 19 if next else 17, name_color)
	var note := ""
	if i == _lost_at:
		note = "Fell here"
	elif done:
		note = "Fought"
	elif next:
		note = "You are here"
	elif kind != "normal":
		note = kind.capitalize()
	if encounter["relic"] and i >= _current and i != _lost_at:
		note = "Relic" if note.is_empty() else note + ", relic"
	draw_string(ThemeDB.fallback_font, Vector2(at.x - width * 0.5, y + 16.0), note, HORIZONTAL_ALIGNMENT_CENTER, width, 13, Color(RED_INK if kind == "boss" or i == _lost_at else Palette.INK_SOFT, shown))


func _draw_stroke(from: Vector2, to: Vector2, share: float) -> void:
	if share > 0.0:
		draw_line(from, from.lerp(to, minf(1.0, share)), RED_INK, 4.0, true)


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
