extends Control
## The run's floors as a route inked on the map: crossed-out battles behind, the next one ringed, the boss at the end.

const InfoPanel := preload("res://ui/info_panel.gd")
const EnergyTower := preload("res://sim/energy_tower.gd")
const TowerView := preload("res://view/tower_view.gd")
const Badge := preload("res://ui/badge.gd")
const NODE_RADIUS := 25.0
const BOSS_RADIUS := 31.0
## Up and down steps that keep the route from looking like a straight progress bar.
const WAVE := [10.0, -12.0, 8.0, -10.0, 12.0, -4.0]
const RED_INK := Color(0.60, 0.12, 0.08)

var _run: RunState
var _current := 0
var _lost_at := -1
## The floor under the mouse, or -1.
var _hovered := -1


## `lost_at` marks the floor where the run ended, or -1.
func setup(run: RunState, lost_at := -1) -> Control:
	_run = run
	_current = run.floor_index
	_lost_at = lost_at
	custom_minimum_size = Vector2(0, 124)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_place_shops.call_deferred()
	resized.connect(_place_shops)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)
	return self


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
	return InfoPanel.new().show_encounter(encounter, EnergyTower.text_of(_run.data["energy_tower"]) if encounter["tower"] else "", _run.reward_text(encounter))


func hover_rect() -> Rect2:
	var reach := Vector2.ONE * BOSS_RADIUS
	return Rect2(global_position + _point(_hovered) - reach, reach * 2.0)


func _draw() -> void:
	var floors := _run.encounters()
	for i in floors.size() - 1:
		_draw_road(_point(i), _point(i + 1), i + 1 <= (_current if _lost_at < 0 else _lost_at), 1.0 if i % 2 == 0 else -1.0)
	for i in floors.size():
		_draw_floor(i, floors[i])


## A coin on the road for each shop still ahead.
func _place_shops() -> void:
	for child in get_children():
		child.queue_free()
	for i in range(_current, _run.floor_count() - 1):
		if String(_run.encounters()[i]["shop"]).is_empty() or _lost_at >= 0:
			continue
		var bend := 1.0 if i % 2 == 0 else -1.0
		var at := _curve(_point(i), _road_control(_point(i), _point(i + 1), bend), _point(i + 1), 0.5)
		var coin := Badge.new().setup("coin", "", 24.0)
		add_child(coin)
		coin.size = Vector2.ONE * 24.0
		coin.position = at - coin.size * 0.5
		var label := UiKit.heading("Shop", 16, Palette.INK)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		label.position = at + Vector2(-label.get_minimum_size().x * 0.5, 9)


func _road_control(from: Vector2, to: Vector2, bend: float) -> Vector2:
	return (from + to) * 0.5 + Vector2(0, 26.0 * bend)


func _draw_road(from: Vector2, to: Vector2, walked: bool, bend: float) -> void:
	var control := _road_control(from, to, bend)
	var steps := 26
	for i in range(5, steps - 5, 2):
		var a := _curve(from, control, to, float(i) / steps)
		var b := _curve(from, control, to, float(i + 1) / steps)
		draw_line(a, b, RED_INK if walked else Color(Palette.INK, 0.65), 3.5 if walked else 2.5, true)


func _curve(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


func _draw_floor(i: int, encounter: Dictionary) -> void:
	var at := _point(i)
	var kind: String = encounter.get("kind", "normal")
	var r := BOSS_RADIUS if kind == "boss" else NODE_RADIUS
	var next := i == _current and _lost_at < 0
	var done := i < _current
	var rim := Palette.INK
	if kind == "elite":
		rim = Palette.BRASS.darkened(0.25)
	elif kind == "boss":
		rim = RED_INK
	if next:
		draw_circle(at, r + 9.0, Color(Palette.PAPER_LIGHT, 0.45), true, -1.0, true)
		draw_arc(at, r + 7.0, 0.3, TAU + 0.1, 48, Palette.SIDE[0].darkened(0.25), 3.0, true)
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
		draw_line(at + Vector2(-d, -d), at + Vector2(d, d * 0.9), RED_INK, 4.0, true)
		draw_line(at + Vector2(d * 0.9, -d), at + Vector2(-d, d), RED_INK, 4.0, true)
	var font := UiKit.heading_font
	var width := size.x / _run.floor_count()
	var name_color := Palette.INK if next else Palette.INK_SOFT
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
	if i >= _current and i != _lost_at:
		var extras := PackedStringArray()
		if not note.is_empty():
			extras.append(note)
		if encounter["card"]:
			extras.append("%s card" % _run.loot_name(encounter))
		if encounter["relic"]:
			extras.append("relic")
		note = ", ".join(extras)
	draw_string(ThemeDB.fallback_font, Vector2(at.x - width * 0.5, y + 16.0), note, HORIZONTAL_ALIGNMENT_CENTER, width, 13, RED_INK if kind == "boss" or i == _lost_at else Palette.INK_SOFT)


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
