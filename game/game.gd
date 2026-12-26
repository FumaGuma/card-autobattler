extends Node
## Run flow: starting card pick -> map -> a stop on it -> map ... -> end screen. A stop is a battle
## (-> card draft) (-> relic pick) (-> card dismissal), a shop, or an event with
## whatever picks or battle it brings.
## Debug args: --run-seed=N --debug-deck=id,id --debug-relics=id,id --encounter=deck --tower=0|1 --gold=N --shop=kind --event=id --steps=N --combo=id --trial=battle --trial-deck=combo|no_key|rival --screen=start|trial|relic|run|battle|draft|dismiss|shop|event|deck|end --screenshot=path.png --hover=x,y --touch=1

const DismissScreen := preload("res://ui/dismiss_screen.gd")
const Event := preload("res://sim/event.gd")
const EventScreen := preload("res://ui/event_screen.gd")
const HoverInfo := preload("res://ui/hover_info.gd")
const LeaveNote := preload("res://ui/leave_note.gd")
const RelicScreen := preload("res://ui/relic_screen.gd")
const Shop := preload("res://sim/shop.gd")
const ShopScreen := preload("res://ui/shop_screen.gd")
const Trial := preload("res://sim/trial.gd")
const TrialScreen := preload("res://ui/trial_screen.gd")

var _data: Dictionary
var _run: RunState
var _screen: Node
var _deck_viewer: DeckViewer
var _args: Dictionary
var _leave_note: LeaveNote
## The row of the battle that `--encounter` asks for, or -1.
var _asked_row := -1
## What is chosen on the testing ground and how its battles went, see trial_screen.gd.
var _trial := {"combo": "flying_zombies", "battle": "goblin_flood", "deck": "combo", "rival": 1, "score": {}, "last": {}}
var _in_trial := false


func _ready() -> void:
	UiKit.use_default_font()
	_args = Args.parse()
	Touch.detect(_args)
	if _args.has("screenshot"):
		# Keeps screenshots at the base size instead of the monitor's.
		get_window().mode = Window.MODE_WINDOWED
		get_window().size = Vector2i(1280, 720)
	_data = GameData.load_data()
	_deck_viewer = DeckViewer.new().setup(_data["units"])
	add_child(_deck_viewer)
	add_child(HoverInfo.new())
	_leave_note = LeaveNote.new()
	add_child(_leave_note)
	_start_run()
	_apply_debug_args()
	if _args.has("hover"):
		var at := String(_args["hover"]).split(",")
		get_viewport().warp_mouse(Vector2(float(at[0]), float(at[1])))


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _deck_viewer.is_open():
		return
	if key.keycode == KEY_D:
		_open_deck()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE:
		if not _leave_trial():
			get_tree().quit()


## The back button or gesture on Android. Leaving loses the run, so it takes a second press.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if _deck_viewer.is_open():
		_deck_viewer.close()
	elif _leave_trial():
		pass
	elif _leave_note.is_showing():
		get_tree().quit()
	else:
		_leave_note.pop_up()


func _start_run() -> void:
	_run = RunState.new()
	var seed_value := int(_args["run-seed"]) if _args.has("run-seed") else randi()
	_run.start(_data, seed_value)
	for id in String(_args.get("debug-deck", "")).split(",", false):
		_run.take_card(id)
	for id in String(_args.get("debug-relics", "")).split(",", false):
		_run.take_relic(id)
	if _args.has("gold"):
		_run.gold = int(_args["gold"])
	for i in int(_args.get("steps", "0")):
		_run.enter(_run.reachable()[-1])
	_run.shop_due = ""
	_run.event_due = ""
	if _args.has("encounter"):
		_asked_row = _run.jump_to(_args["encounter"])
		if _asked_row < 0:
			push_warning("No encounter with deck %s" % _args["encounter"])
	if _args.has("tower"):
		for column in _run.columns:
			for stop: Dictionary in column:
				if stop["stop"] == "battle":
					stop["tower"] = _args["tower"] == "1"
	_show_start_pick()


func _set_screen(node: Node) -> void:
	if _screen:
		_screen.queue_free()
	_screen = node
	add_child(node)


func _show_start_pick() -> void:
	_show_card_pick(true)


func _show_draft() -> void:
	_show_card_pick(false)


func _show_card_pick(is_start: bool) -> void:
	_show_offers(_run.make_offers(), is_start)


## `title` replaces "Victory!" for cards that no battle was won for.
func _show_offers(offers: Array[String], is_start: bool, title := "") -> void:
	var screen := DraftScreen.new().setup(_run, offers, is_start, title)
	screen.picked.connect(func(id: String) -> void:
		_run.take_card(id)
		_continue_run())
	screen.skipped.connect(_continue_run)
	screen.deck_pressed.connect(_open_deck)
	screen.trial_pressed.connect(_show_trial)
	_set_screen(screen)


## Whatever is due next: picks from a battle or an event, then the shop or event of this stop, otherwise the map.
func _continue_run() -> void:
	if not _run.gift_due.is_empty():
		_show_gift()
	elif _run.relic_due:
		_show_relic_pick()
	elif _run.dismissal_due:
		_show_dismissal()
	elif _run.copies_due > 0:
		_show_copy_pick()
	elif not _run.card_due.is_empty():
		_show_event_cards()
	elif _run.fight_due:
		_run.fight_due = false
		_start_battle()
	elif not _run.event_due.is_empty():
		_show_event(_run.event_due)
	elif not _run.shop_due.is_empty():
		_show_shop(Shop.new().open(_run, _run.shop_due))
	else:
		_show_run_screen()


## The cards an event brings, on the same screen as the ones from a battle.
func _show_event_cards() -> void:
	var offers := _run.make_event_offers()
	_run.card_due = ""
	_show_offers(offers, false, "A new recruit")


func _show_event(id: String, outcome := "") -> void:
	var screen := EventScreen.new().setup(_run, id, outcome)
	screen.done.connect(_continue_run)
	screen.deck_pressed.connect(_open_deck)
	_set_screen(screen)


## The unit that an event asks for. Nothing is paid until one is picked, and going back returns to the event.
func _show_gift() -> void:
	var choice := _run.gift_due
	var id := _run.event_due
	var title: String = choice.get("pick_title", "Dismiss a unit")
	var subtitle: String = choice.get("pick_text", "One copy leaves your deck for good")
	var screen := DismissScreen.new().setup(_run, "Never mind", title, subtitle, true, Event.givable(_run, choice))
	screen.picked.connect(func(card: String) -> void:
		var outcome := Event.give(_run, card)
		if outcome.is_empty():
			_continue_run()
		else:
			_show_event(id, outcome))
	screen.skipped.connect(func() -> void:
		_run.gift_due = {}
		_continue_run())
	_set_screen(screen)


func _show_copy_pick() -> void:
	var several := _run.copies_due > 1
	var subtitle := "Your deck gets %s of the unit you choose" % ("%d more copies" % _run.copies_due if several else "a second copy")
	var screen := DismissScreen.new().setup(_run, "", "Train doubles" if several else "Train a double", subtitle, false)
	screen.picked.connect(func(id: String) -> void:
		_run.copy_card(id)
		_continue_run())
	_set_screen(screen)


func _show_relic_pick() -> void:
	var screen := RelicScreen.new().setup(_run, _run.make_relic_offers())
	screen.picked.connect(func(id: String) -> void:
		_run.take_relic(id)
		_continue_run())
	screen.deck_pressed.connect(_open_deck)
	_set_screen(screen)


func _show_dismissal() -> void:
	var screen := DismissScreen.new().setup(_run)
	screen.picked.connect(func(id: String) -> void:
		_run.dismiss_card(id)
		_continue_run())
	screen.skipped.connect(func() -> void:
		_run.keep_all_cards()
		_continue_run())
	_set_screen(screen)


func _show_shop(shop: Shop) -> void:
	var screen := ShopScreen.new().setup(shop)
	screen.left.connect(func() -> void:
		_run.shop_due = ""
		_continue_run())
	screen.dismiss_pressed.connect(_show_shop_dismissal.bind(shop))
	screen.deck_pressed.connect(_open_deck)
	_set_screen(screen)


## The gold is only paid once a card is picked.
func _show_shop_dismissal(shop: Shop) -> void:
	var screen := DismissScreen.new().setup(_run, "Back to the shop")
	screen.picked.connect(func(id: String) -> void:
		shop.dismiss(id)
		_show_shop(shop))
	screen.skipped.connect(_show_shop.bind(shop))
	_set_screen(screen)


func _show_run_screen() -> void:
	var screen := RunScreen.new().setup(_run)
	screen.stop_chosen.connect(_enter_stop)
	screen.deck_pressed.connect(_open_deck)
	_set_screen(screen)


func _enter_stop(row: int) -> void:
	_run.enter(row)
	if _run.current_stop()["stop"] == "battle":
		_start_battle()
	else:
		_continue_run()


func _show_trial() -> void:
	_in_trial = true
	var screen := TrialScreen.new().setup(_data, _trial)
	screen.fight_pressed.connect(_start_trial)
	screen.deck_pressed.connect(_open_deck)
	screen.left.connect(_leave_trial)
	_set_screen(screen)


## Back from a fight to the testing ground, or from there to the first card pick. False when not there at all.
func _leave_trial() -> bool:
	if not _in_trial:
		return false
	if _screen is BattleView:
		_show_trial()
	else:
		_in_trial = false
		_start_run()
	return true


func _trial_deck() -> Array:
	return Trial.deck_of(_data, _data["combos"]["combos"][_trial["combo"]], _trial["deck"], _trial["rival"])


## No run is touched: the fight only counts on the testing ground.
func _start_trial() -> void:
	_in_trial = true
	var combo: Dictionary = _data["combos"]["combos"][_trial["combo"]]
	var deck := _trial_deck()
	for fight in Trial.battles(_data, deck):
		if fight["id"] != _trial["battle"]:
			continue
		var battle := BattleView.new().setup(_data, deck, fight["army"], randi(), fight["regen"], fight["name"], Trial.relics_of(combo, _trial["deck"], _trial["rival"]), fight["effects"])
		battle.finished.connect(func(winner: int, _enemy_value: int) -> void:
			var key: String = TrialScreen.score_key(_trial, fight["id"])
			var score: Array = _trial["score"].get(key, [0, 0])
			_trial["score"][key] = [score[0] + int(winner == BattleSim.Result.PLAYER), score[1] + 1]
			_trial["rival"] += 1
			_trial["last"] = TrialScreen.summary(battle.sim(), fight["name"])
			_show_trial())
		battle.deck_pressed.connect(_open_deck)
		_set_screen(battle)
		return


func _start_battle() -> void:
	var encounter := _run.current_encounter()
	var battle := BattleView.new().setup(_data, _run.deck, _run.enemy_deck(), _run.battle_seed(), _run.enemy_regen(), encounter["name"], _run.relics, _run.enemy_effects(), _run.tower_config())
	battle.finished.connect(_on_battle_finished)
	battle.deck_pressed.connect(_open_deck)
	_set_screen(battle)


func _on_battle_finished(winner: int, enemy_value: int) -> void:
	var earned_reward := _run.resolve_battle(winner, enemy_value)
	if _run.is_finished():
		_show_end()
	elif earned_reward:
		_show_draft()
	else:
		_continue_run()


func _show_end() -> void:
	var screen := EndScreen.new().setup(_run)
	screen.new_run_pressed.connect(_start_run)
	screen.deck_pressed.connect(_open_deck)
	_set_screen(screen)


func _open_deck() -> void:
	_deck_viewer.open(_trial_deck() if _in_trial else _run.deck)


func _apply_debug_args() -> void:
	var screen: String = _args.get("screen", "")
	_trial["combo"] = _args.get("combo", _trial["combo"])
	_trial["battle"] = _args.get("trial", _trial["battle"])
	_trial["deck"] = _args.get("trial-deck", _trial["deck"])
	match screen:
		"trial":
			_show_trial()
		"relic":
			_show_relic_pick()
		"run":
			_show_run_screen()
		"battle":
			if _args.has("combo"):
				_start_trial()
			else:
				_enter_stop(maxi(_asked_row, _run.reachable()[0]))
		"draft":
			_run.loot_due = "warband"
			_show_draft()
		"dismiss":
			_show_dismissal()
		"shop":
			_run.shop_due = _args.get("shop", "general")
			_run.relic_due = false
			_continue_run()
		"event":
			var id: String = _args.get("event", "campfire")
			if _run.trail.is_empty():
				_run.enter(0)
			# As if the map had this event here, since some of them turn into a battle.
			_run.current_stop().merge({"stop": "event", "event": id}, true)
			_run.event_due = id
			_continue_run()
		"deck":
			_open_deck()
		"end":
			_enter_debug_end()
	if _args.has("screenshot") and screen != "battle":
		_save_screenshot(_args["screenshot"])


## A run that was lost in its fourth column.
func _enter_debug_end() -> void:
	while _run.trail.size() < 4:
		_run.enter(_run.reachable()[0])
	_run.defeated = true
	_show_end()


func _save_screenshot(path: String) -> void:
	await get_tree().create_timer(float(_args.get("screenshot-at", "2.5"))).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
