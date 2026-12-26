class_name BattleView
extends Node2D
## One battle on screen. Emits `finished` after the victory popup, or when the player presses Continue after a defeat or draw.

signal finished(winner: int, enemy_value: int)
signal deck_pressed

const EnergyTower := preload("res://sim/energy_tower.gd")
const BattleFx := preload("res://view/battle_fx.gd")
const BattleMood := preload("res://view/battle_mood.gd")
const BossEntrance := preload("res://view/boss_entrance.gd")
const CampView := preload("res://view/camp_view.gd")
const Battlefield := preload("res://view/battlefield.gd")
const GroundView := preload("res://view/ground_view.gd")
const HoverInfo := preload("res://ui/hover_info.gd")
const InfoPanel := preload("res://ui/info_panel.gd")
const MapLight := preload("res://view/map_light.gd")
const MapMarks := preload("res://view/map_marks.gd")
const TableLayer := preload("res://view/table_layer.gd")
const Burst := preload("res://view/burst.gd")
const TableLife := preload("res://view/table_life.gd")
const TowerView := preload("res://view/tower_view.gd")
const UnitRadii := preload("res://view/unit_radii.gd")
## Hit-stop waits this long after a blow, so it freezes on a visible swing or blast instead of the frame before it.
const HIT_STOP_DELAY := 0.05
## Shortest real time between hit-stops, so big melees don't stutter.
const HIT_STOP_GAP := 0.5
## Longest time one frame may cover. A phone coming back to the game reports its whole absence as one frame.
## Weaker blows than this only make the pieces hop.
const RIPPLE_STRENGTH := 0.4
const MAX_FRAME := 0.25

var _data: Dictionary
var _player_deck: Array = []
var _enemy_deck: Array = []
var _seed := 0
var _enemy_regen := 1.0
var _enemy_name := "Enemy"
var _relics: Array = []
var _enemy_effects: Dictionary = {}
var _tower_config: Dictionary = {}
var _tower_view: TowerView
var _sim: BattleSim
var _camps: CampView
var _views: Dictionary = {}
var _accumulator := 0.0
var _speed := 1.0
## Seconds until the pending hit-stop starts, how long it still lasts, and when the next one may be asked for.
var _stop_delay := 0.0
var _stop_left := 0.0
var _stop_gap := 0.0
## The unit whose details are showing, by uid. 0 for none.
var _hovered := 0
## False again in every frame in which nobody asks for a unit, for example with the mouse on a card.
var _hover_asked := false
var _tower_hover_asked := false
var _radii: UnitRadii
var _table: TableLife
## Ripples running through the map, below the pieces.
var _ripples: Array[Burst] = []
var _ripple_layer := Node2D.new()
var _marks: MapMarks
var _light: MapLight
var _entrance: BossEntrance
var _ground: GroundView
var _unit_layer: Node2D
var _fx: BattleFx
var _hud: BattleHud
var _screenshot_path := ""
var _screenshot_at := -1.0
## Waits for a unit in this kind of flight (see SimUnit.air_kind), or for this kind of effect, before the screenshot.
var _screenshot_on := ""


func setup(data: Dictionary, player_deck: Array, enemy_deck: Array, seed_value: int, enemy_regen: float, enemy_name: String, relics: Array = [], enemy_effects := {}, tower_config := {}) -> BattleView:
	_data = data
	_player_deck = player_deck
	_enemy_deck = enemy_deck
	_seed = seed_value
	_enemy_regen = enemy_regen
	_enemy_name = enemy_name
	_relics = relics
	_enemy_effects = enemy_effects
	_tower_config = tower_config
	return self


func _ready() -> void:
	var args := Args.parse()
	if args.get("screen", "") == "battle" and args.has("screenshot"):
		_screenshot_path = args["screenshot"]
		_screenshot_at = float(args.get("screenshot-at", "20"))
		_screenshot_on = args.get("screenshot-on", "")
		_speed = 4.0
	var field := Battlefield.new()
	field.setup(_seed)
	add_child(field)
	var layer := TableLayer.new()
	add_child(layer)
	_table = TableLife.new()
	_table.changed.connect(layer.refresh)
	add_child(_table)
	_marks = MapMarks.new()
	_marks.changed.connect(layer.refresh)
	layer.add_item(_marks)
	layer.add_item(_table.pieces)
	add_child(BattleMood.new().setup(_enemy_name))
	_light = MapLight.new()
	add_child(_light)
	add_child(_ripple_layer)
	_entrance = BossEntrance.new()
	_entrance.landed.connect(_on_boss_landed)
	add_child(_entrance)
	_sim = BattleSim.new()
	_sim.setup(_data["units"], _player_deck, _enemy_deck, _seed, 1.0, _enemy_regen, RunState.army_effects(_data, _relics), _enemy_effects, _tower_config, _data["siege"])
	_camps = CampView.new().setup(_sim)
	add_child(_camps)
	if _sim.tower:
		_tower_view = TowerView.new().setup(_sim.tower)
		add_child(_tower_view)
	_radii = UnitRadii.new()
	add_child(_radii)
	_ground = GroundView.new()
	add_child(_ground)
	_unit_layer = Node2D.new()
	add_child(_unit_layer)
	_fx = BattleFx.new()
	_fx.z_index = 2000
	_fx.impact.connect(_on_impact)
	_fx.thumped.connect(_on_thump)
	_fx.lit.connect(_light.flash)
	_fx.boss_arrived.connect(_on_boss_arrived)
	add_child(_fx)
	_hud = BattleHud.new()
	_hud.titles = ["Your army", _enemy_name]
	add_child(_hud)
	_hud.show_relics(_data["relics"], _relics)
	_hud.speed_changed.connect(func(value: float) -> void: _speed = value)
	_hud.deck_pressed.connect(deck_pressed.emit)
	_hud.result_closed.connect(func() -> void: finished.emit(_sim.winner, _sim.defeat_damage()))
	_hud.set_defs(_data["units"])
	add_to_group(HoverInfo.FIELD_GROUP)


func sim() -> BattleSim:
	return _sim


func _exit_tree() -> void:
	if _sim:
		_sim.dispose()


func _process(delta: float) -> void:
	delta = _take_hit_stop(minf(delta, MAX_FRAME))
	if not _sim.is_finished():
		_accumulator += delta * _speed
		while _accumulator >= BattleSim.DT and not _sim.is_finished():
			_sim.step()
			_accumulator -= BattleSim.DT
	_sync_views(delta)
	# Effects speed up less than the battle does, so they stay visible at 4x.
	_fx.sync(_sim, _alpha(), delta * sqrt(_speed))
	_light.sync(_fx.carried_lights(), delta * sqrt(_speed))
	_ground.sync(_sim, _alpha(), delta * sqrt(_speed))
	_camps.sync(delta * sqrt(_speed))
	_marks.sync(_sim, delta * sqrt(_speed))
	_entrance.sync(delta * sqrt(_speed))
	for ripple: Burst in _ripples.duplicate():
		if not ripple.advance(delta * sqrt(_speed)):
			_ripples.erase(ripple)
			ripple.queue_free()
	_hud.refresh(_sim)
	if _screenshot_at >= 0.0 and ((_sim.elapsed() >= _screenshot_at and _is_moment()) or _sim.is_finished()):
		_screenshot_at = -1.0
		_save_screenshot.call_deferred()


## Pieces near the blow hop, and so do the things around the map.
func _on_thump(at: Vector2, strength: float, reach: float) -> void:
	_table.thump(strength)
	if strength >= RIPPLE_STRENGTH:
		var ripple: Burst = Burst.new().setup_ripple(at, clampf(reach * 0.6, 110.0, 340.0), strength)
		_ripple_layer.add_child(ripple)
		_ripples.append(ripple)
	for uid: int in _views:
		var view: UnitView = _views[uid]
		view.jolt(strength * (1.0 - view.position.distance_to(at) / reach))


func _on_boss_arrived(u: SimUnit) -> void:
	_entrance.start(u)
	_table.gutter(1.0)


func _on_boss_landed(at: Vector2) -> void:
	_fx.add_landing(at, 130.0)
	_marks.add_cracks(at, 68.0, 9)
	_on_thump(at, 1.0, 900.0)


## Holds are in effect seconds, so like the other effects they shorten less than the battle does at 4x.
func _on_impact(hold: float) -> void:
	if _stop_gap > 0.0:
		return
	_stop_gap = HIT_STOP_GAP
	_stop_delay = HIT_STOP_DELAY / sqrt(_speed)
	_stop_left = hold / sqrt(_speed)


## Returns what is left of the frame after any hit-stop. The sim just gets less time to step through,
## in the same fixed ticks, so its results don't change.
func _take_hit_stop(delta: float) -> float:
	_stop_gap = maxf(0.0, _stop_gap - delta)
	if _stop_left <= 0.0:
		return delta
	var before := minf(_stop_delay, delta)
	_stop_delay -= before
	var held := minf(_stop_left, delta - before)
	_stop_left -= held
	return delta - held


## Whether what the screenshot waits for is on screen right now, about halfway through.
func _is_moment() -> bool:
	if _screenshot_on.is_empty():
		return true
	return _sim.units.any(func(u: SimUnit) -> bool: return u.air_kind == _screenshot_on and u.air_left < u.air_time * 0.55) \
		or _sim.effects.any(func(e: Dictionary) -> bool: return (e["kind"] == _screenshot_on or e.get("id", "") == _screenshot_on) and _sim.tick - int(e["tick"]) >= 3)


func _save_screenshot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_screenshot_path)
	get_tree().quit()


## Details of the unit under the mouse, or else the tower, with live numbers, for the hover panel.
func hover_at(point: Vector2) -> Dictionary:
	var best: UnitView = null
	var best_dist := INF
	for uid: int in _views:
		var view: UnitView = _views[uid]
		var dist := view.position.distance_to(point)
		# The unit already showing keeps a wider reach, so it is easier to follow as it walks.
		var reach := view.unit.radius * UnitView.DRAW_SCALE * (1.6 if uid == _hovered else 1.1)
		if Touch.on:
			reach += Touch.REACH
		if view.unit.is_alive() and dist <= reach and dist < best_dist:
			best = view
			best_dist = dist
	if best == null:
		_hovered = 0
		if _tower_view and _tower_view.body_rect().grow(Touch.REACH if Touch.on else 0.0).has_point(point):
			return _tower_details()
		for side in 2:
			if _camps.camp_rect(side).has_point(point):
				return _camp_details(side)
		return {}
	return _unit_details(best.unit.uid)


func _camp_details(side: int) -> Dictionary:
	var siege := _sim.siege
	var text := "The battle is lost when it falls. It never heals. At half health it sounds an alarm once, which throws attackers back and gives %d energy. After %d seconds the camp of the army with less ground burns, faster and faster." % [int(siege["alarm_energy"]), int(siege["burn_after"])]
	return {
		"id": -2 - side,
		"follow": _camp_details.bind(side),
		"key": "camp %d" % side,
		"build": func() -> Control: return InfoPanel.new().show_note("Your camp" if side == 0 else "Enemy camp", text),
		"rect": _camps.camp_rect(side),
	}


func _tower_details() -> Dictionary:
	_tower_hover_asked = true
	var holder: String = {0: "Your army holds it.", 1: "The enemy holds it."}.get(_sim.tower.owner, "Nobody holds it yet.")
	return {
		"id": -1,
		"follow": _tower_details,
		"key": "tower " + holder,
		"build": func() -> Control: return InfoPanel.new().show_note("Energy Tower", EnergyTower.text_of(_tower_config) + " " + holder),
		"rect": _tower_view.body_rect(),
	}


## Empty once the unit is gone.
func _unit_details(uid: int) -> Dictionary:
	var view: UnitView = _views.get(uid)
	if view == null or not view.unit.is_alive():
		return {}
	_hovered = uid
	_hover_asked = true
	var unit := view.unit
	var half := Vector2(1.0, 1.6) * unit.radius * UnitView.DRAW_SCALE
	return {
		"id": uid,
		"follow": _unit_details.bind(uid),
		"key": "%d %s %s" % [unit.uid, InfoPanel.shown_stats(unit, _sim), InfoPanel.status_line(unit, _sim)],
		"build": func() -> Control: return InfoPanel.new().show_unit(unit, _sim),
		"rect": Rect2(view.position - half, half * 2.0),
	}


func _alpha() -> float:
	return clampf(_accumulator / BattleSim.DT, 0.0, 1.0)


func _sync_views(delta: float) -> void:
	var alpha := _alpha()
	if not _hover_asked:
		_hovered = 0
	_hover_asked = false
	if _tower_view:
		_tower_view.hovered = _tower_hover_asked
		_tower_view.sync(delta)
	_tower_hover_asked = false
	var present := {}
	for u in _sim.units:
		present[u.uid] = true
		var view: UnitView = _views.get(u.uid)
		if view == null:
			view = UnitView.new()
			_unit_layer.add_child(view)
			view.setup(u)
			_views[u.uid] = view
		view.hovered = u.uid == _hovered
		view.cheering = _sim.is_finished() and u.side == _sim.winner
		view.sync(alpha, delta, delta * sqrt(_speed))
	for uid: int in _views.keys():
		if not present.has(uid):
			_views[uid].queue_free()
			_views.erase(uid)
	_radii.sync(_views, _sim, _hovered, delta, delta * sqrt(_speed))
