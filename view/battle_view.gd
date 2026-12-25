class_name BattleView
extends Node2D
## One battle on screen. Emits `finished` when the player presses Continue on the result overlay.

signal finished(winner: int, enemy_value: int)

const BattleFx := preload("res://view/battle_fx.gd")
## Hit-stop waits this long after a blow, so it freezes on a visible swing or blast instead of the frame before it.
const HIT_STOP_DELAY := 0.05
## Shortest real time between hit-stops, so big melees don't stutter.
const HIT_STOP_GAP := 0.5

var _data: Dictionary
var _player_deck: Array = []
var _enemy_deck: Array = []
var _seed := 0
var _enemy_regen := 1.0
var _enemy_name := "Enemy"
var _sim: BattleSim
var _views: Dictionary = {}
var _accumulator := 0.0
var _speed := 1.0
## Seconds until the pending hit-stop starts, how long it still lasts, and when the next one may be asked for.
var _stop_delay := 0.0
var _stop_left := 0.0
var _stop_gap := 0.0
var _unit_layer: Node2D
var _fx: BattleFx
var _hud: BattleHud
var _screenshot_path := ""
var _screenshot_at := -1.0


func setup(data: Dictionary, player_deck: Array, enemy_deck: Array, seed_value: int, enemy_regen: float, enemy_name: String) -> BattleView:
	_data = data
	_player_deck = player_deck
	_enemy_deck = enemy_deck
	_seed = seed_value
	_enemy_regen = enemy_regen
	_enemy_name = enemy_name
	return self


func _ready() -> void:
	var args := Args.parse()
	if args.get("screen", "") == "battle" and args.has("screenshot"):
		_screenshot_path = args["screenshot"]
		_screenshot_at = float(args.get("screenshot-at", "20"))
		_speed = 4.0
	_unit_layer = Node2D.new()
	add_child(_unit_layer)
	_fx = BattleFx.new()
	_fx.z_index = 2000
	_fx.impact.connect(_on_impact)
	add_child(_fx)
	_hud = BattleHud.new()
	_hud.titles = ["Your army", _enemy_name]
	add_child(_hud)
	_hud.speed_changed.connect(func(value: float) -> void: _speed = value)
	_hud.continue_pressed.connect(func() -> void: finished.emit(_sim.winner, _sim.army_value(1)))
	_sim = BattleSim.new()
	_sim.setup(_data["units"], _player_deck, _enemy_deck, _seed, 1.0, _enemy_regen)


func _exit_tree() -> void:
	if _sim:
		_sim.dispose()


func _process(delta: float) -> void:
	delta = _take_hit_stop(delta)
	if not _sim.is_finished():
		_accumulator += delta * _speed
		while _accumulator >= BattleSim.DT and not _sim.is_finished():
			_sim.step()
			_accumulator -= BattleSim.DT
	_sync_views(delta)
	# Effects speed up less than the battle does, so they stay visible at 4x.
	_fx.sync(_sim, _alpha(), delta * sqrt(_speed))
	_hud.refresh(_sim)
	queue_redraw()
	if _screenshot_at >= 0.0 and (_sim.elapsed() >= _screenshot_at or _sim.is_finished()):
		_screenshot_at = -1.0
		_save_screenshot.call_deferred()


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


func _save_screenshot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_screenshot_path)
	get_tree().quit()


func _alpha() -> float:
	return clampf(_accumulator / BattleSim.DT, 0.0, 1.0)


func _sync_views(delta: float) -> void:
	var alpha := _alpha()
	var present := {}
	for u in _sim.units:
		present[u.uid] = true
		var view: UnitView = _views.get(u.uid)
		if view == null:
			view = UnitView.new()
			_unit_layer.add_child(view)
			view.setup(u)
			_views[u.uid] = view
		view.sync(alpha, delta)
	for uid: int in _views.keys():
		if not present.has(uid):
			_views[uid].queue_free()
			_views.erase(uid)


func _draw() -> void:
	draw_rect(get_viewport_rect(), Palette.GROUND)
	draw_rect(BattleSim.FIELD, Palette.FIELD)
	var mid := BattleSim.FIELD.get_center().x
	draw_line(Vector2(mid, BattleSim.FIELD.position.y), Vector2(mid, BattleSim.FIELD.end.y), Color(1, 1, 1, 0.08), 2.0)
	for side in 2:
		var color: Color = Palette.SIDE[side]
		color.a = 0.25
		var x := BattleSim.FIELD.position.x if side == 0 else BattleSim.FIELD.end.x - 6.0
		draw_rect(Rect2(x, BattleSim.FIELD.position.y, 6.0, BattleSim.FIELD.size.y), color)
