extends SceneTree
## Plays through the touch controls with simulated fingers and reports what does not work:
## godot --headless --path . --script res://tools/touch_check.gd -- --touch=1 --run-seed=1 --tower=1 --debug-relics=<any relic id>

var _game: Node
var _failed := 0
## Dealing the cards on offer, or sealing the one that is picked, takes less than this.
const DEAL_TIME := 1.3
## A script error stops the checks without ending the program, so this many seconds in, it gives up.
const TIME_LIMIT := 58.0


func _initialize() -> void:
	create_timer(TIME_LIMIT, true).timeout.connect(func() -> void:
		print("FAILED  the checks stopped before the end")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_game = load("res://scenes/main.tscn").instantiate()
	root.add_child(_game)
	await _wait(DEAL_TIME)
	var hover: Node = _game.get_children().filter(func(n: Node) -> bool: return "_press_time" in n)[0]

	var card := _find(CardView)
	await _press(_center(card))
	await _wait(0.5)
	_check("holding a card on offer shows its details", hover._panel != null)
	await _lift(_center(card))
	_check("letting go picks nothing and closes them", _game._screen is DraftScreen and hover._panel == null)
	await _press(_center(card))
	await _drag(_center(card), _center(card) + Vector2(0, 60))
	await _lift(_center(card) + Vector2(0, 60))
	_check("swiping over a card picks nothing", _game._screen is DraftScreen)
	# As if an event had brought a relic, to get to that screen next.
	_game._run.relic_due = true
	await _tap(_center(card))
	await _wait(DEAL_TIME)
	_check("tapping a card picks it", not _game._screen is DraftScreen)

	var relic := _find(load("res://ui/relic_card.gd"))
	_check("nothing on the next screen is lit up", relic != null and is_equal_approx(relic.scale.x, 1.0))
	await _tap(_center(relic))
	await _wait(0.8)
	await _tap(_center(relic))
	await _wait(DEAL_TIME)
	_check("tapping a relic picks it", _game._screen is RunScreen)

	var icon := _find(load("res://ui/relic_icon.gd"))
	await _tap(_center(icon) + Vector2(0, 28))
	await _wait(0.5)
	_check("tapping near a relic opens its details, and they stay", hover._panel != null)
	await _tap(_center(icon))
	_check("tapping it again closes them", hover._panel == null)
	await _tap(_center(_troop()))
	_check("tapping an enemy under the map opens its details", hover._panel != null)
	await _tap(Vector2(640, 90))
	_check("tapping elsewhere closes them", hover._panel == null)

	var map := _find(load("res://ui/route_map.gd"))
	await _tap(map.global_position + map._point(Vector2i(1, 0)))
	await _wait(0.5)
	_check("tapping a stop on the map opens its hint, and it stays", hover._panel != null and hover._key == "stop 1 0")
	await _tap(map.global_position + map._point(Vector2i(3, 0)))
	await _wait(0.3)
	_check("tapping another stop switches to its hint", hover._panel != null and hover._key == "stop 3 0")
	await _tap(map.global_position + map._point(Vector2i(3, 0)))
	_check("tapping it again closes it", hover._panel == null)

	_game._run.deck.append_array(_game._run.data["units"].keys().filter(func(id: String) -> bool: return _game._run.data["units"][id].has("rarity")))
	_game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _wait(0.1)
	_check("the back button asks first", _game._leave_note.visible)
	await _wait(3.0)
	_check("and forgets about it later", not _game._leave_note.visible)

	await _check_card_removal(hover)
	await _check_shop(hover)
	_game._show_run_screen()
	await _wait(0.2)

	_game._start_battle()
	await _wait(0.2)
	if _game._screen._tower_view:
		await _tap(_game._screen._tower_view.body_rect().get_center())
		await _wait(0.5)
		_check("tapping the energy tower opens its details, and they stay", hover._panel != null and hover._key.begins_with("tower"))
		await _tap(Vector2(640, 700))
		_check("tapping the table closes them", hover._panel == null)
	await _tap(_center(_button("4x")))
	_check("the speed buttons work", _game._screen._speed == 4.0)
	await _wait(3.0)
	await _tap(_center(_button("Deck")))
	var viewer: DeckViewer = _game._deck_viewer
	_check("the deck button opens the deck during battle", viewer.is_open())
	await _press(Vector2(500, 560))
	await _drag(Vector2(500, 560), Vector2(500, 300))
	await _lift(Vector2(500, 300))
	_check("swiping scrolls the deck", viewer._grid._scroll.scroll_vertical > 50)
	_check("and opens no details", hover._panel == null)
	await _wait(1.0)
	# To the end of the deck, where the last card is in view.
	viewer._grid._scroll.scroll_vertical = 100000
	await _wait(0.1)
	await _tap(_center(viewer._grid._grid.get_children()[-1]))
	_check("tapping a deck card opens its details", hover._panel != null)
	_game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _wait(0.1)
	_check("the back button closes the deck and its details", not viewer.is_open() and hover._panel == null)

	var battle: BattleView = _game._screen
	await _tap(_center(_button("1x")))
	var uid := 0
	for u in battle._sim.units:
		if u.is_alive():
			uid = u.uid
	await _tap(battle._views[uid].position)
	await _wait(0.6)
	_check("tapping a unit opens its details, and they stay", hover._panel != null and battle._hovered != 0)
	await _tap(Vector2(640, 700))
	_check("tapping the table closes them", hover._panel == null and battle._hovered == 0)
	print("All touch checks passed" if _failed == 0 else "%d touch checks failed" % _failed)
	quit(mini(_failed, 1))


func _check_card_removal(hover: Node) -> void:
	var run: RunState = _game._run
	run.dismissal_due = true
	_game._show_dismissal()
	await _wait(0.3)
	var tag: Control = _game._screen.find_children("*", "PanelContainer", true, false).filter(func(n: Node) -> bool: return "_count" in n)[0]
	await _tap(_center(tag) + Vector2(0, 24))
	await _wait(0.3)
	_check("tapping near a faction tag explains the faction", hover._panel != null and hover._key.begins_with("faction"))
	await _tap(Vector2(640, 30))
	var cards := run.deck.size()
	var at := _center(_find(CardView))
	await _press(at)
	await _wait(0.5)
	_check("holding a card on the dismiss screen shows its details", hover._panel != null)
	await _lift(at)
	_check("and keeps the card", run.deck.size() == cards)
	await _press(Vector2(500, 560))
	await _drag(Vector2(500, 560), Vector2(500, 300))
	await _lift(Vector2(500, 300))
	var grid: Control = _find(load("res://ui/card_grid.gd"))
	_check("swiping there scrolls and keeps every card", grid._scroll.scroll_vertical > 50 and run.deck.size() == cards)
	await _wait(1.0)
	var in_view: Array = grid._grid.get_children().filter(func(card: Control) -> bool: return Rect2(0, 260, 1280, 380).has_point(_center(card)))
	await _tap(_center(in_view[0]))
	await _wait(DEAL_TIME)
	_check("tapping a card dismisses one copy", run.deck.size() == cards - 1 and _game._screen is RunScreen)


func _check_shop(hover: Node) -> void:
	var run: RunState = _game._run
	run.enter(0)
	run.current_encounter()["card"] = true
	_game._on_battle_finished(BattleSim.Result.PLAYER, 0)
	await _wait(DEAL_TIME)
	await _tap(_center(_find(CardView)))
	await _wait(DEAL_TIME)
	_check("the map opens after the card of a won battle", _game._screen is RunScreen)
	run.shop_due = "general"
	_game._continue_run()
	await _wait(0.2)
	var screen: Node = _game._screen
	run.gold = 1000
	screen._show_page()
	await _wait(0.2)
	var cards := run.deck.size()
	var card := _find(CardView)
	await _press(_center(card))
	await _wait(0.5)
	_check("holding a card in the shop shows its details", hover._panel != null)
	await _lift(_center(card))
	_check("and buys nothing", run.gold == 1000 and run.deck.size() == cards)
	await _tap(_center(card))
	await _wait(0.1)
	_check("tapping it buys it", run.gold < 1000 and run.deck.size() > cards and screen._shop.cards[0] == "")
	await _tap(_center(_button("100 gold")))
	_check("tapping a relic's price buys it", screen._shop.relics.has(""))
	await _tap(_center(_button("Reroll: 10 gold")))
	_check("rerolling fills the shelves", screen._shop.rerolls == 1 and not screen._shop.cards.has(""))
	var gold := run.gold
	cards = run.deck.size()
	await _tap(_center(_button("Dismiss a unit: 40 gold")))
	await _wait(0.2)
	await _tap(_center(_button("Back to the shop")))
	_check("backing out of dismissing a card costs nothing", "_shop" in _game._screen and run.gold == gold)
	await _tap(_center(_button("Dismiss a unit: 40 gold")))
	await _wait(0.2)
	await _tap(_center(_find(CardView)))
	await _wait(DEAL_TIME)
	_check("dismissing a card costs gold and leads back to the shop", "_shop" in _game._screen and run.gold == gold - 40 and run.deck.size() == cards - 1)
	screen = _game._screen
	# Without a window Godot reports lines of text twice as high as they are, so only a window shows what fits.
	if DisplayServer.get_name() != "headless":
		screen._shop.cards = _tallest_cards(5)
		screen._shop.relics.assign(["witching_moon", "grave_candle"])
	else:
		screen._shop.cards.assign(["swordsman"])
		screen._shop.relics.clear()
	screen._show_page()
	await _wait(0.2)
	if DisplayServer.get_name() != "headless":
		_check("the longest cards and relics fit in the shop", root.get_visible_rect().encloses(_button("  Leave the shop  ").get_global_rect()))
	await _tap(_center(_button("  Leave the shop  ")))
	_check("leaving the shop leads to the map", _game._screen is RunScreen)


func _tallest_cards(count: int) -> Array[String]:
	var units: Dictionary = _game._run.data["units"]
	var heights := {}
	for id: String in units:
		if units[id].has("rarity"):
			var card := CardView.new().setup(id, units)
			card.size.x = card.custom_minimum_size.x
			_game._screen.add_child(card)
			heights[id] = card.get_combined_minimum_size().y
			card.free()
	var ids: Array[String] = []
	ids.assign(heights.keys())
	ids.sort_custom(func(a: String, b: String) -> bool: return heights[a] > heights[b])
	return ids.slice(0, count)


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok    " if ok else "FAILED", what])
	if not ok:
		_failed += 1


func _find(type: Script) -> Control:
	for node in _game._screen.find_children("*", "Control", true, false):
		if node.get_script() == type and (type != load("res://ui/relic_icon.gd") or node.mouse_filter == Control.MOUSE_FILTER_STOP):
			return node
	return null


## The first kind of enemy on the strip under the map.
func _troop() -> Control:
	return _game._screen._preview_box.find_children("*", "HBoxContainer", true, false).filter(func(n: Node) -> bool: return n.has_method("hover_key"))[0]


func _button(text: String) -> Button:
	for node: Button in _game._screen.find_children("*", "Button", true, false):
		if node.text == text:
			return node
	return null


func _center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _wait(seconds: float) -> void:
	await create_timer(seconds, true).timeout


func _tap(at: Vector2) -> void:
	await _press(at)
	await _lift(at)


func _press(at: Vector2) -> void:
	await _touch(at, true)


func _lift(at: Vector2) -> void:
	await _touch(at, false)
	await _wait(0.1)


func _touch(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = root.get_final_transform() * at
	event.pressed = down
	Input.parse_input_event(event)
	await _wait(0.05)


func _drag(from: Vector2, to: Vector2) -> void:
	for i in 10:
		var event := InputEventScreenDrag.new()
		event.position = root.get_final_transform() * from.lerp(to, (i + 1) / 10.0)
		event.relative = root.get_final_transform().basis_xform((to - from) / 10.0)
		Input.parse_input_event(event)
		await _wait(0.02)
