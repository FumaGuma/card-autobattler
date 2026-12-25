extends SceneTree
## Plays whole runs through the real screens, with battles won or lost at random, and reports a run that gets stuck.
## godot --headless --path . --script res://tools/play_check.gd

const RUNS := 12

var _game: Node
var _seen := {}


func _initialize() -> void:
	_play.call_deferred()


func _play() -> void:
	Engine.time_scale = 20.0
	_game = load("res://scenes/main.tscn").instantiate()
	root.add_child(_game)
	var finished := 0
	for i in RUNS:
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
	print("All runs reached the end" if finished == RUNS else "FAILED: only %d of %d runs reached the end" % [finished, RUNS])
	quit(int(finished < RUNS))


func _act(screen: Node) -> void:
	var run: RunState = _game._run
	_seen[screen.get_script().resource_path.get_file().get_basename()] = true
	if screen is RunScreen:
		var rows := run.reachable()
		screen._choose(rows[randi() % rows.size()])
		screen._set_out()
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
