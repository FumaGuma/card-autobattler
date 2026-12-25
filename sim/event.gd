extends RefCounted
## What the choices of an event on the map do. data/events.json describes the events. No UI, so tools can choose too.
## An effect can hold:
## - "gold", "hp" and "max_hp" (negative to pay)
## - "give": a unit that leaves the deck first, "any" or of that rarity or better. Nothing else happens until it is picked.
## - "swap": true, the unit given comes back as a random other one
## - "add": cards that join the deck, usually weak ones as a price
## - "relic": a pick of three, "good" or "cursed"
## - "card": a card pick of that rarity or better
## - "copy": how many copies of a unit to add
## - "fight": a battle right here, see `RunState.start_ambush`
## - "chance" of the effect in "win", otherwise the one in "lose". "stake_all" bets all gold on it, to double it.


static func choices(run: RunState, id: String) -> Array:
	return run.data["events"][id]["choices"]


## What a choice does, with the numbers of its effect filled in.
static func text_of(choice: Dictionary) -> String:
	return _fill(choice["text"], choice["effect"])


## Numbers of an effect inside another one go by both names, such as {win_gold}.
static func _fill(text: String, effect: Dictionary) -> String:
	var values := {}
	for key: String in effect:
		if effect[key] is float:
			values[key] = str(absi(int(effect[key])))
		elif effect[key] is Dictionary:
			for inner: String in effect[key]:
				if effect[key][inner] is float:
					values["%s_%s" % [key, inner]] = str(absi(int(effect[key][inner])))
	return text.format(values)


## Why a choice can't be made right now, or "" when it can.
static func obstacle(run: RunState, choice: Dictionary) -> String:
	var effect: Dictionary = choice["effect"]
	if run.gold < -int(effect.get("gold", 0)) or (effect.has("stake_all") and run.gold <= 0):
		return "Not enough gold"
	if run.hp <= -int(effect.get("hp", 0)) or run.max_hp <= -int(effect.get("max_hp", 0)):
		return "Not enough HP"
	if effect.has("give"):
		if run.forbids_dismissal():
			return "Your crown lets nobody leave"
		if run.deck.size() <= 1:
			return "Your army is too small"
		if givable(run, choice).is_empty():
			return "You have nobody like that"
	if effect.has("relic") and run.draw_relics(1, [], effect["relic"] == "cursed").is_empty():
		return "You hold them all"
	return ""


## The cards in the deck that a choice accepts as a gift.
static func givable(run: RunState, choice: Dictionary) -> Array[String]:
	var lowest := RunState.RARITY_ORDER.find(choice["effect"]["give"])
	var out: Array[String] = []
	for id in run.deck:
		if RunState.RARITY_ORDER.find(run.data["units"][id].get("rarity", "")) >= lowest:
			out.append(id)
	return out


## Makes the choice and leaves the event. Picks it brings are then due in `run`. One that takes a unit waits in
## `run.gift_due` for `give`, and until then the event can be returned to. Returns what chance brought, or "".
static func choose(run: RunState, choice: Dictionary) -> String:
	if choice["effect"].has("give"):
		run.gift_due = choice
		return ""
	return _make(run, choice, "")


## Hands over the unit that the choice in `run.gift_due` asked for, and then does the rest of it.
static func give(run: RunState, id: String) -> String:
	var choice := run.gift_due
	run.gift_due = {}
	run.deck.erase(id)
	return _make(run, choice, id)


static func _make(run: RunState, choice: Dictionary, given: String) -> String:
	var effect: Dictionary = choice["effect"]
	run.event_due = ""
	var stake := run.gold if effect.has("stake_all") else 0
	_apply(run, effect)
	if effect.has("swap"):
		var id := run.draw_card(RunState.SWAP_WEIGHTS, [given] as Array[String], func(_id: String) -> bool: return true)
		run.deck.append(id)
		return "%s goes in. The kettle burps. %s climbs out, a little confused." % [run.data["units"][given]["name"], run.data["units"][id]["name"]]
	if not effect.has("chance"):
		return ""
	var won := run.rng.randf() < float(effect["chance"])
	run.gold += stake if won else -stake
	_apply(run, effect["win" if won else "lose"])
	return _fill(choice["win_text" if won else "lose_text"], effect)


static func _apply(run: RunState, effect: Dictionary) -> void:
	run.gold += int(effect.get("gold", 0))
	run.max_hp += int(effect.get("max_hp", 0))
	run.hp = mini(run.max_hp, run.hp + int(effect.get("hp", 0)))
	for id: String in effect.get("add", []):
		run.deck.append(id)
	if effect.has("relic"):
		run.relic_due = true
		run.relic_cursed = effect["relic"] == "cursed"
	if effect.has("copy"):
		run.copies_due = int(effect["copy"])
	if effect.has("card"):
		run.card_due = effect["card"]
	if effect.has("fight"):
		run.start_ambush(effect["fight"])
