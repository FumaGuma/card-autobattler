extends SceneTree
## Checks the map, its themed shops and its events in a few seconds.
## godot --headless --path . --script res://tools/map_check.gd

const Event := preload("res://sim/event.gd")
const Shop := preload("res://sim/shop.gd")
const MAPS := 200

var _failed := 0


func _init() -> void:
	var data := GameData.load_data()
	var linked := true
	var crossing := false
	var doubles := false
	var elites := 0
	var elite_relics := 0
	var other_relics := 0
	var forks := 0
	var steps := 0
	for i in MAPS:
		var run := RunState.new()
		run.start(data, i)
		for c in run.columns.size() - 1:
			var arrivals: Array[int] = []
			var names := {}
			for stop: Dictionary in run.columns[c]:
				doubles = doubles or names.has(stop["name"])
				names[stop["name"]] = true
				linked = linked and not stop["links"].is_empty()
				if not arrivals.is_empty() and stop["links"][0] < arrivals[-1]:
					crossing = true
				arrivals.append_array(stop["links"])
				if stop["stop"] == "battle" and stop["kind"] == "elite":
					elites += 1
					elite_relics += int(stop["relic"])
				elif stop.get("relic", false):
					other_relics += 1
			for row in run.columns[c + 1].size():
				linked = linked and arrivals.has(row)
		while run.trail.size() < run.columns.size():
			forks += int(run.reachable().size() > 1)
			steps += 1
			run.enter(run.reachable()[i % run.reachable().size()])
		linked = linked and run.current_stop().get("kind", "") == "boss"
	_check("every stop has a way in and a way out, and all roads end at the boss", linked)
	_check("roads never cross", not crossing)
	_check("a column never offers the same thing twice", not doubles)
	_check("every elite holds a relic, and nothing else does", other_relics == 0 and elite_relics == elites)
	print("        a choice of road at %d%% of the steps" % roundi(100.0 * forks / steps))
	_check("most steps are a choice", forks > steps * 0.5)

	var a := RunState.new()
	a.start(data, 7)
	var b := RunState.new()
	b.start(data, 7)
	_check("the same seed gives the same map", str(a.columns) == str(b.columns))
	var row := a.jump_to("ashwing")
	_check("jumping to a battle puts it next on the road", a.reachable().has(row) and a.columns[a.trail.size()][row]["deck"] == "ashwing")
	a.enter(row)
	a.resolve_battle(BattleSim.Result.PLAYER, 0)
	_check("beating the boss wins the run", a.is_victory() and a.reachable().is_empty())

	for kind: String in data["shops"]["kinds"]:
		var full := true
		var themed := true
		for i in 20:
			var shop: Shop = Shop.new().open(b, kind)
			full = full and shop.cards.size() == shop.kind["slots"].size() and shop.relics.size() == int(shop.kind["relics"])
			for id in shop.cards:
				themed = themed and shop._stocks(id)
		_check("%s has full shelves within its theme" % data["shops"]["kinds"][kind]["name"], full and themed)
	_check("every shop on the map exists", data["map"]["shops"].keys().all(func(id: String) -> bool: return data["shops"]["kinds"].has(id)))
	for id: String in data["events"]:
		var texts: Array = Event.choices(b, id).map(func(choice: Dictionary) -> String: return Event.text_of(choice))
		_check("%s fills in its numbers and can be left by a poor army: %s" % [data["events"][id]["name"], texts], not str(texts).contains("{") and _has_free_choice(b, id))
		_check("  and has a picture", IconLibrary.get_icon(data["events"][id]["icon"]) != null)
	_check_effects(data)
	_check_ambushes(data)
	print("All map checks passed" if _failed == 0 else "%d map checks failed" % _failed)
	quit(mini(_failed, 1))


func _has_free_choice(run: RunState, id: String) -> bool:
	run.gold = 0
	run.hp = 1
	return Event.choices(run, id).any(func(choice: Dictionary) -> bool: return Event.obstacle(run, choice).is_empty())


func _check_effects(data: Dictionary) -> void:
	var run := RunState.new()
	run.start(data, 3)
	run.relic_due = false
	run.hp = 25
	Event.choose(run, data["events"]["campfire"]["choices"][0])
	_check("resting never heals beyond full", run.hp == run.max_hp)
	Event.choose(run, data["events"]["shrine"]["choices"][0])
	_check("the shrine costs HP and brings a relic", run.hp == run.max_hp - 8 and run.relic_due)
	run.relic_due = false
	run.gold = 30
	Event.choose(run, data["events"]["deserters"]["choices"][0])
	var offers := run.make_event_offers()
	_check("deserters cost gold and are never common", run.gold == 0 and not run.relic_due and offers.size() == 3 and offers.all(func(id: String) -> bool: return data["units"][id]["rarity"] != "common"))
	_check("cursed relics only come when asked for", run.draw_relics(99).all(func(id: String) -> bool: return not data["relics"][id].has("cursed")) and run.draw_relics(99, [], true).size() == 3)
	run.gold = 100
	var size := run.deck.size()
	var farewell: Dictionary = data["events"]["campfire"]["choices"][2]
	Event.choose(run, farewell)
	_check("nothing is paid before a unit is picked", run.gold == 100 and run.deck.size() == size and not run.gift_due.is_empty())
	Event.give(run, "swordsman")
	_check("then the gold and the unit are gone", run.gold == 40 and run.deck.size() == size - 1 and run.gift_due.is_empty())
	_check("a starter deck has no champion to offer", not Event.obstacle(run, data["events"]["shrine"]["choices"][1]).is_empty())
	var kettle: Dictionary = data["events"]["kettle"]["choices"][0]
	Event.choose(run, kettle)
	var outcome := Event.give(run, "archer")
	_check("the kettle turns one unit into another: %s" % outcome, run.deck.size() == size - 1 and data["units"][run.deck[-1]].has("rarity"))
	Event.choose(run, data["events"]["training"]["choices"][1])
	run.copy_card("pikeman")
	_check("live steel trains two copies", run.deck.size() == size + 1 and run.copies_due == 0)
	run.gold = 100
	var ends := {}
	for i in 40:
		run.gold = 100
		Event.choose(run, data["events"]["dice"]["choices"][1])
		ends[run.gold] = true
	_check("staking everything ends with nothing or twice as much", ends.size() == 2 and ends.has(0) and ends.has(200))
	run.take_relic("gluttons_crown")
	run.gold = 500
	_check("the crown forbids every dismissal", not run.can_dismiss() and not Event.obstacle(run, farewell).is_empty())
	var wins := 0
	for i in 200:
		run.gold = 30
		Event.choose(run, data["events"]["dice"]["choices"][0])
		wins += int(run.gold == 75)
	_check("the dice win about half the time", wins > 70 and wins < 130)


## Every fight that events hold, early and late on the map.
func _check_ambushes(data: Dictionary) -> void:
	var fights: Array[Dictionary] = []
	for id: String in data["events"]:
		for choice: Dictionary in data["events"][id]["choices"]:
			for effect: Dictionary in [choice["effect"], choice["effect"].get("lose", {})]:
				if effect.has("fight"):
					fights.append(effect["fight"])
	var ok := fights.size() >= 4
	for fight in fights:
		var armies: Array[String] = []
		for steps: int in [2, 6]:
			var run := RunState.new()
			run.start(data, 5)
			for i in steps:
				run.enter(run.reachable()[0])
			run.start_ambush(fight)
			armies.append(run.current_stop()["deck"])
			ok = ok and run.fight_due and not run.enemy_deck().is_empty() and run.tower_config().is_empty()
			var gold := run.gold
			var card := run.resolve_battle(BattleSim.Result.PLAYER, 0)
			ok = ok and run.gold == gold + int(fight["pay"]) and card == fight.has("card") and run.relic_due == fight.has("relic")
			ok = ok and (not card or run.make_offers().size() == 3) and not run.dismissal_due
		ok = ok and armies == Array(fight["decks"], TYPE_STRING, "", null)
	_check("ambushes grow along the map and pay what they promise", ok)


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok    " if ok else "FAILED", what])
	if not ok:
		_failed += 1
