extends SceneTree
## Plays whole runs through the real screens, with battles won or lost at random, and reports a run that gets stuck.
## godot --headless --path . --script res://tools/play_check.gd -- --runs=6 --from=6
## Without arguments it plays runs 0 to 11. With them, a batch can be split over processes.

const RUNS := 12

var _runs := RUNS
var _from := 0
var _game: Node
var _seen := {}


func _initialize() -> void:
	var args := Args.parse()
	_runs = int(args.get("runs", RUNS))
	_from = int(args.get("from", 0))
	_play.call_deferred()


func _play() -> void:
	Engine.time_scale = 20.0
	_game = load("res://scenes/main.tscn").instantiate()
	root.add_child(_game)
	await _try_testing_ground()
	var finished := 0
	for i in range(_from, _from + _runs):
		seed(i)
		_game._args["run-seed"] = str(i)
		_game._start_run()
		for turn in 120:
			await create_timer(0.05).timeout
			if _game._screen is EndScreen:
				finished += 1
				break
			_act(_game._screen)
	print("Screens seen: %s" % ", ".join(_seen.keys()))
	print("All runs reached the end" if finished == _runs else "FAILED: only %d of %d runs reached the end" % [finished, _runs])
	quit(int(finished < _runs))


## Every combo once, through the screen's own buttons, each against a battle of its own.
func _try_testing_ground() -> void:
	_game._screen.trial_pressed.emit()
	var combos: Array = _game._data["combos"]["combos"].keys().filter(func(id: String) -> bool: return not RunState.is_unused(_game._data["combos"]["combos"][id]))
	for i in combos.size():
		var screen: Node = _game._screen
		var battles: Array = screen.Trial.battles(_game._data, [])
		screen._choose("combo", combos[i])
		screen._choose("battle", battles[i % battles.size()]["id"])
		screen._choose("deck", screen.Trial.DECKS[i % 3])
		screen.fight_pressed.emit()
		await create_timer(0.5).timeout
		var battle: Node = _game._screen
		if not battle is BattleView:
			print("FAILED: the testing ground did not start %s" % combos[i])
			return
		battle.finished.emit(BattleSim.Result.PLAYER, 0)
		await create_timer(0.05).timeout
		if _game._trial["last"].is_empty():
			print("FAILED: no result shown for %s" % combos[i])
	_game._screen.left.emit()
	print("Testing ground: %d combos fought, back on %s" % [combos.size(), _game._screen.get_script().resource_path.get_file()])


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		root.push_input(event, true)


func _act(screen: Node) -> void:
	var run: RunState = _game._run
	_seen[screen.get_script().resource_path.get_file().get_basename()] = true
	if screen is RunScreen:
		if screen._leaving:
			return  # Still walking, which takes a turn or two when frames are short.
		var rows := run.reachable()
		# A click on the map chooses a stop, a second one sets out. The first stop is already chosen.
		var row: int = rows[randi() % rows.size()]
		var at: Vector2 = screen._map.global_position + screen._map._point(Vector2i(run.trail.size(), row))
		if row != screen._row:
			_click(at)
			if screen._row != row:
				print("FAILED: a click did not choose the stop")
		_click(at)
	elif screen is BattleView:
		_game._on_battle_finished(BattleSim.Result.PLAYER if randf() < 0.85 else BattleSim.Result.ENEMY, 4)
	elif "_event" in screen:
		var buttons := screen.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return not b.disabled and not b.is_queued_for_deletion() and not b.text.begins_with("Deck"))
		buttons[randi() % buttons.size()].pressed.emit()
	elif "_shop" in screen:
		screen.left.emit()
	elif screen.has_signal("picked"):
		var ids: Array = screen._offers if "_offers" in screen else run.deck
		screen.picked.emit(ids[randi() % ids.size()])
