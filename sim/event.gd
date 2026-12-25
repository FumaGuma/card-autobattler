extends RefCounted
## What the choices of an event on the map do. data/events.json describes the events. No UI, so tools can choose too.
## An effect can hold "gold" and "hp" (negative to pay), "relic", "dismiss" and "copy" (true for a pick of that
## kind), "card" (a card pick of that rarity or better) and a bet: "stake", "prize" and the "chance" to win it.


static func choices(run: RunState, id: String) -> Array:
	return run.data["events"][id]["choices"]


## What a choice does, with the numbers of its effect filled in.
static func text_of(choice: Dictionary) -> String:
	var values := {}
	for key: String in choice["effect"]:
		if choice["effect"][key] is float:
			values[key] = str(absi(int(choice["effect"][key])))
	return String(choice["text"]).format(values)


## Why a choice can't be made right now, or "" when it can.
static func obstacle(run: RunState, choice: Dictionary) -> String:
	var effect: Dictionary = choice["effect"]
	if run.gold < maxi(-int(effect.get("gold", 0)), int(effect.get("stake", 0))):
		return "Not enough gold"
	if run.hp <= -int(effect.get("hp", 0)):
		return "Not enough HP"
	if effect.has("dismiss") and run.deck.size() <= 1:
		return "Your army is too small"
	if effect.has("relic") and run.draw_relics(1).is_empty():
		return "You hold every relic"
	return ""


## Makes the choice and leaves the event. Picks it brings are then due in `run`. Returns what a bet came to, or "".
static func choose(run: RunState, choice: Dictionary) -> String:
	var effect: Dictionary = choice["effect"]
	run.event_due = ""
	run.gold += int(effect.get("gold", 0))
	run.hp = mini(run.max_hp, run.hp + int(effect.get("hp", 0)))
	run.relic_due = effect.has("relic")
	run.dismissal_due = effect.has("dismiss")
	run.copy_due = effect.has("copy")
	run.card_due = effect.get("card", "")
	if not effect.has("stake"):
		return ""
	run.gold -= int(effect["stake"])
	if run.rng.randf() >= float(effect["chance"]):
		return "The dice are not on your side. You lose %d gold." % int(effect["stake"])
	run.gold += int(effect["prize"])
	return "You win %d gold!" % int(effect["prize"])
