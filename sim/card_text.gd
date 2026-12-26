class_name CardText
extends RefCounted
## Card rules text generated from unit data, so the roster always matches what the sim does.

const Factions := preload("res://data/factions.gd")
const UnitStates := preload("res://sim/unit_states.gd")
## Units at or below this speed are called out as slow on their card.
const SLOW_SPEED := 30.0
const TARGETING := {
	"nearest": "Attacks the nearest enemy",
	"weakest": "Hunts the lowest-HP enemy",
	"strongest": "Targets the highest-HP enemy",
	"backline": "Dives ranged and support units",
	"crowd": "Aims at the biggest crowd",
}
const TRIGGERS := {"deploy": "On deploy", "kill": "On kill", "death": "On death"}
## Fields of a unit that are about a state.
const FIELD_STATES := {"brace": "charging", "charge": "charging", "feed": "giant", "breath": "burning", "hurl": "airborne", "rocket": "airborne", "leap": "airborne", "ram": "down", "stampede": "down"}
const RARITY_COLORS := {
	"common": Color(0.42, 0.35, 0.28),
	"uncommon": Color(0.13, 0.38, 0.62),
	"rare": Color(0.68, 0.45, 0.06),
}


static func is_melee(def: Dictionary) -> bool:
	return float(def["range"]) < 40.0


## `speed` is how fast the unit moves right now.
static func speed_text(def: Dictionary, speed: float) -> String:
	if speed <= 0.0:
		return "Never moves"
	var word := "Normal"
	if speed < 45.0:
		word = "Slow"
	elif speed >= 80.0:
		word = "Fast"
	return "%d (%s)" % [roundi(speed), word]


## Units that this one brings into play, in card text order.
static func summon_ids(def: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var sources: Array = [
		def.get("on_kill", {}).get("raise", {}), def.get("raise_fallen", {}), def.get("on_deploy", {}).get("summon", {}),
		def.get("on_death", {}).get("summon", {}), def.get("spawner", {}), def.get("hatch", {}), def.get("raise_foes", {}),
	]
	for phase: Dictionary in def.get("phases", []):
		sources.append(phase.get("summon", {}))
		sources.append(phase.get("ward", {}))
	for cfg: Dictionary in sources:
		if cfg.has("unit") and not out.has(cfg["unit"]):
			out.append(cfg["unit"])
	return out


## Everything a card does, in order. `kind` is "keyword" (the card shows only the name, hovering explains it),
## "state" (a state that another rule mentions, only explained on hover),
## "trigger" (something that happens at a moment in TRIGGERS) or "plain". `short` is what the card says for keywords and plain rules.
## Triggers and all details show `title`, which plain rules don't have, and `text`.
static func rules(def: Dictionary, defs: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keywords: Array = def.get("keywords", [])
	if def.has("boss"):
		_keyword(out, "Boss", "can't be scared or pushed")
	if keywords.has("opener"):
		_keyword(out, "Opener", "comes first each time your deck is shuffled")
	if keywords.has("reserve"):
		_keyword(out, "Reserve", "comes last each time your deck is shuffled")
	if def.get("deploy_at", "") == "front":
		_plain(out, "Deploys at the front line")
	if def.has("taunt"):
		_keyword(out, "Taunt", "nearby enemies attack it first")
	if def.has("heal"):
		_plain(out, "Heals the most injured ally")
	elif def.has("flanker"):
		_keyword(out, "Flanker", "runs around the fight to attack ranged units, which take double damage")
	elif def.get("shadowstep", false):
		_keyword(out, "Shadowstep", "teleports behind the enemy the first time it meets a melee unit, then attacks ranged units")
	elif def.get("raider", false):
		_keyword(out, "Raider", "runs around the fight to attack the enemy camp")
	elif float(def.get("damage", 0.0)) > 0.0 and not def.has("ram") and not def.has("stampede"):
		_plain(out, TARGETING.get(def.get("targeting", "nearest"), ""))
	if def.has("leap"):
		_keyword(out, "Leap", "jumps over enemies that block its way")
	match def.get("temperament", "aggressive"):
		"scared":
			_keyword(out, "Scared", "flees enemies within %d" % int(def.get("flee_radius", 0)))
		"berserker":
			_keyword(out, "Berserker", "attacks faster as HP drops")
		"turret":
			_keyword(out, "Turret", "never moves")
	if float(def["speed"]) > 0.0 and float(def["speed"]) <= SLOW_SPEED:
		_keyword(out, "Slow", "moves at a crawl")
	if def.has("splash"):
		_keyword(out, "Splash", "also hits enemies near the target")
	if def.has("sweep"):
		var push := " and pushes them back" if def["sweep"].has("knockback") else ""
		var where := "all around it" if float(def["sweep"]["angle"]) >= 360.0 else "in a wide arc in front"
		_keyword(out, "Sweep", "every blow hits all enemies %s%s" % [where, push])
	if def.has("lifesteal"):
		var share := "%d%%" % _percent(def["lifesteal"])
		_keyword(out, "Lifesteal", "heals itself for %s of the damage it deals" % share, share)
	if def.has("charge"):
		var times := "x%d" % int(def["charge"]["multiplier"])
		_keyword(out, "Charge", "charges after a run-up: it hits for %s damage and sends the target flying" % times, times)
	if def.has("armor"):
		_keyword(out, "Armor", "takes %d less from every hit, but not from poison" % int(def["armor"]), str(int(def["armor"])))
	if def.get("self_destruct", false):
		_plain(out, "Blows itself up when it reaches an enemy")
	if def.has("hatch"):
		_plain(out, "%s a %s after %ss unless destroyed" % [def["hatch"]["verb"], defs[def["hatch"]["unit"]]["name"], _number(def["hatch"]["time"])])
	if def.has("breath"):
		var breath: Dictionary = def["breath"]
		_keyword(out, "Fire breath", "%d damage to everyone in a cone every %ds, and sets them on fire" % [int(breath["damage"]), int(breath["interval"])])
	if def.has("shield_wall"):
		var wall: Dictionary = def["shield_wall"]
		_keyword(out, "Shield wall", "takes %d%% less damage per nearby ally (max %d%%)" % [_percent(wall["per_ally"]), _percent(wall["max"])])
	if def.has("energy"):
		_plain(out, "Gives you +%d energy every %ss" % [int(def["energy"]["amount"]), _number(def["energy"]["interval"])])
	var on_hit: Dictionary = def.get("on_hit", {})
	if on_hit.has("slow"):
		_keyword(out, "Chill", "hits slow enemies, more every time, and the fourth freezes them solid")
	if on_hit.has("poison"):
		var poison: Dictionary = on_hit["poison"]
		var total := int(float(poison["dps"]) * float(poison["duration"]))
		_keyword(out, "Poison", "hits deal %d more over %ds, and stack" % [total, int(poison["duration"])], str(total))
	if on_hit.has("steal"):
		_keyword(out, "Thief", "its first hit steals %d energy" % int(on_hit["steal"]))
	var on_kill: Dictionary = def.get("on_kill", {})
	if on_kill.has("grow"):
		_trigger(out, "kill", "gains %s for the battle" % _growth_text(on_kill["grow"]))
	if on_kill.has("raise"):
		_trigger(out, "kill", "the victim rises as your %s" % _summon_text(on_kill["raise"], defs))
	if def.has("raise_fallen"):
		_plain(out, "When one of your cards dies, raises a %s" % _summon_text(def["raise_fallen"], defs))
	if def.has("raise_foes"):
		_plain(out, "When one of its enemies dies, raises a %s (max %d)" % [_summon_text(def["raise_foes"], defs), int(def["raise_foes"]["max"])])
	var on_deploy: Dictionary = def.get("on_deploy", {})
	if on_deploy.has("summon"):
		_trigger(out, "deploy", "summons %s" % _summon_text(on_deploy["summon"], defs))
	if on_deploy.has("double_next"):
		_trigger(out, "deploy", "your next card deploys twice")
	if on_deploy.has("avenge"):
		_trigger(out, "deploy", "gains %s per unit you lost since your last shuffle" % _growth_text(on_deploy["avenge"]))
	if def.has("snatch"):
		_trigger(out, "kill", "turns into its victim, again and again")
	if def.has("rescue"):
		_plain(out, "Yanks a dying card out of the fight and patches it up, every %ss" % _number(def["rescue"]["interval"]))
	if def.has("fired"):
		_keyword(out, "Catapult", "your camp shoots it over the front line into the biggest crowd, for %d damage where it lands" % int(def["fired"]["damage"]), str(int(def["fired"]["damage"])))
	if def.has("hurl"):
		_plain(out, "Throws nearby allies that cost 2 or less at the enemy back line, for %d damage where they land" % int(def["hurl"]["damage"]))
	if def.has("rocket"):
		_trigger(out, "deploy", "rides a rocket into the biggest crowd and explodes for %d, then fights on as a small goblin" % int(def["rocket"]["damage"]))
	if def.has("bulwark"):
		_plain(out, "Plants a huge shield when enemies come near. It stops all shots at everyone behind it")
	if def.has("puppets"):
		_plain(out, "Every %ss takes over the priciest enemy near it for %ss" % [_number(def["puppets"]["interval"]), _number(def["puppets"]["time"])])
	if def.has("copies"):
		_plain(out, "Makes %d glass copies of the priciest ally near it. They do all it does at half damage, and break at the first hit" % int(def["copies"]["count"]))
	if def.has("bones"):
		var bones: Dictionary = def["bones"]
		_plain(out, "Picks up the bones of all who fall near it: %s each" % _growth_text(bones))
		if bones.has("giant"):
			_plain(out, "At %d bones its blows hit everyone in front of it" % int(bones["giant_at"]))
	if def.has("stampede"):
		_plain(out, "Tramples small enemies on its way to the camp. Big ones stop it")
		_plain(out, "Panics at %d%% HP and runs through your own army, unless a Banner Bearer is near" % _percent(def["stampede"]["panic_at"]))
	if def.has("brace"):
		_plain(out, "Stops charging units dead, for x%s damage" % _number(def["brace"]))
	if def.has("versus"):
		for id: String in def["versus"]:
			_plain(out, "Deals x%s damage to units that are %s" % [_number(def["versus"][id]), String(UnitStates.ALL[id]["name"]).to_lower()])
	if def.has("lob"):
		if def["lob"].has("puddle"):
			_plain(out, "Throws a barrel of tar at the biggest crowd every %ss. Tar burns very well" % _number(def["lob"]["interval"]))
		else:
			_plain(out, "Throws a keg of beer at the biggest crowd every %ss. Everyone there gets drunk" % _number(def["lob"]["interval"]))
	if def.has("feed"):
		_plain(out, "Every %ss feeds a mushroom to the smallest melee ally near it, who is a giant for %ss" % [_number(def["feed"]["interval"]), _number(def["feed"]["time"])])
	if def.has("ram"):
		_plain(out, "Rolls straight at the enemy camp, throwing everyone in its way aside. Only turrets and bosses stop it")
	if def.has("tunnel"):
		_trigger(out, "deploy", "digs under the fight and comes up behind it. Your next %d melee cards take the same tunnel" % int(def["tunnel"]["uses"]))
	if def.has("chain"):
		_plain(out, "Its lightning jumps to %d more enemies standing close together" % int(def["chain"]["jumps"]))
	if def.has("hook"):
		_plain(out, "Hooks a ranged enemy every %ss and drags it into your army, dazed" % _number(def["hook"]["interval"]))
	var on_death: Dictionary = def.get("on_death", {})
	if on_death.has("explode"):
		_trigger(out, "death", "explodes for %d%s" % [int(on_death["explode"]["damage"]), " and leaves a poison puddle" if on_death.has("puddle") else ""])
	if on_death.has("summon"):
		_trigger(out, "death", "summons %s" % _summon_text(on_death["summon"], defs))
	if on_death.has("bless"):
		var bless: Dictionary = on_death["bless"]
		_trigger(out, "death", "nearby allies heal %d and deal +%d%% damage" % [int(bless["heal"]), _percent(bless["damage_bonus"])])
	var pulse: Dictionary = def.get("pulse", {})
	if pulse.has("fear"):
		_keyword(out, "Terror", "scares nearby enemies away every %ds" % int(pulse["interval"]))
	if pulse.has("shield"):
		_plain(out, "Shields nearby allies for %d HP every %ds" % [int(pulse["shield"]), int(pulse["interval"])])
	if pulse.has("hex"):
		_keyword(out, "Hex", "turns your priciest unit into a toad for %ss, every %ds" % [_number(pulse["hex"]), int(pulse["interval"])])
	if pulse.has("sacrifice"):
		_plain(out, "Every %ss sacrifices an ally costing 2 or less for %d energy" % [_number(pulse["interval"]), int(pulse["sacrifice"])])
	if def.has("rampage"):
		_plain(out, "Every enemy death makes your army attack %d%% faster (max %d%%)" % [_percent(def["rampage"]["per_kill"]), _percent(def["rampage"]["max"])])
	if def.has("shatter"):
		_plain(out, "Deals x%s damage to chilled enemies and smashes frozen ones to pieces" % _number(def["shatter"]))
	if pulse.has("devour"):
		_plain(out, "Every %ss eats a %s near it and gains %s" % [_number(pulse["interval"]), defs[pulse["devour"]]["name"], _growth_text(pulse)])
	if def.has("volatile"):
		_plain(out, "Your units explode for %d when they die" % int(def["volatile"]["damage"]))
	if def.has("contagion"):
		_plain(out, "Your poison is x%s and spreads to enemies near the target" % _number(def["contagion"]["power"]))
	if def.has("double_cheap"):
		_plain(out, "Your cards that cost %d or less deploy twice, the second with %d%% HP" % [int(def["double_cheap"]), _percent(def["double_health"])])
	if pulse.has("drum"):
		var beat := "+%d%%" % _percent(pulse["drum"])
		_keyword(out, "War drum", "every %ds its whole army deals %s damage for the battle" % [int(pulse["interval"]), beat], beat)
	if pulse.has("mirror"):
		_keyword(out, "Mirror", "copies your priciest unit at %d%% health every %ds (max %d)" % [_percent(pulse["mirror"]), int(pulse["interval"]), int(pulse["max"])])
	for phase in _phase_lines(def, defs):
		_plain(out, phase)
	var spawner: Dictionary = def.get("spawner", {})
	if not spawner.is_empty():
		_plain(out, "%s a %s every %ds (max %d)" % [spawner.get("verb", "Raises"), defs[spawner["unit"]]["name"], int(spawner["interval"]), int(spawner["max"])])
	var aura: Dictionary = def.get("aura", {})
	if aura.has("twin"):
		_keyword(out, "Aura", "nearby ranged allies shoot twice, at two enemies if they can", "double shot")
	elif aura.has("haste"):
		_keyword(out, "Aura", "nearby %s units attack and build %d%% faster, and can build %d more" % [Factions.all()[aura["faction"]]["name"], _percent(aura["haste"]), int(aura["crew"])], "+%d%% speed" % _percent(aura["haste"]))
		if aura.get("legs", false):
			_plain(out, "Turrets near it grow legs and walk")
	elif aura.has("reflect"):
		_keyword(out, "Aura", "damage that shields and shield walls block for nearby allies is dealt back to the attacker", "retribution")
	elif not aura.is_empty():
		var bonus := "+%d%% damage" % _percent(aura.get("damage_bonus", 0.0))
		var text := "nearby %s deal %s" % [Factions.all()[aura["faction"]]["name"] if aura.has("faction") else "allies", bonus]
		if aura.get("fearless", false):
			text += " and never flee"
		_keyword(out, "Aura", text, bonus)
	for id in state_ids(def):
		out.append({"kind": "state", "title": UnitStates.ALL[id]["name"], "text": UnitStates.ALL[id]["text"]})
	return out


## The states that a card causes, uses or counters, in the order of UnitStates.ALL.
static func state_ids(def: Dictionary) -> Array[String]:
	var named := {}
	for id: String in def.get("versus", {}):
		named[id] = true
	for key: String in FIELD_STATES:
		if def.has(key):
			named[FIELD_STATES[key]] = true
	if def.has("lob"):
		named[def["lob"]["gives"]] = true
	if def.get("on_death", {}).has("explode") or def.has("hurl") or def.has("rocket") or def.has("volatile"):
		named["down"] = true
	if def.get("on_hit", {}).has("slow") or def.has("shatter"):
		named["frozen"] = true
	for id: String in def.get("on_hit", {}).get("states", {}):
		named[id] = true
	var out: Array[String] = []
	for id: String in UnitStates.ALL:
		if named.has(id):
			out.append(id)
	return out


## `amount` is the number that follows the name on the card, as in "Armor 4".
static func _keyword(out: Array[Dictionary], title: String, meaning: String, amount := "") -> void:
	out.append({"kind": "keyword", "short": ("%s %s" % [title, amount]).strip_edges(), "title": title, "text": meaning})


static func _trigger(out: Array[Dictionary], trigger: String, text: String) -> void:
	out.append({"kind": "trigger", "title": TRIGGERS[trigger], "text": text})


static func _plain(out: Array[Dictionary], text: String) -> void:
	out.append({"kind": "plain", "short": text, "title": "", "text": text})


## Phases that do the same thing share a line: "At 66% and 33% HP: ...".
static func _phase_lines(def: Dictionary, defs: Dictionary) -> PackedStringArray:
	var shares := {}
	for phase: Dictionary in def.get("phases", []):
		var text := ""
		if phase.has("summon"):
			text = "summons %s" % _summon_text(phase["summon"], defs)
		elif phase.has("ward"):
			text = "can't be hurt until its %ss are destroyed" % defs[phase["ward"]["unit"]]["name"]
		elif phase.has("fly"):
			text = "flies to your back row and crashes down for %d" % int(phase["fly"]["damage"])
		var list: PackedStringArray = shares.get(text, PackedStringArray())
		list.append("%d%%" % _percent(phase["below"]))
		shares[text] = list
	var lines := PackedStringArray()
	for text: String in shares:
		lines.append("At %s HP: %s" % [" and ".join(shares[text]), text])
	return lines


static func _number(value: float) -> String:
	return str(value).trim_suffix(".0")


static func rarity_color(def: Dictionary) -> Color:
	return RARITY_COLORS.get(def.get("rarity", "common"), RARITY_COLORS["common"])


static func _percent(share: float) -> int:
	return roundi(share * 100.0)


static func _growth_text(cfg: Dictionary) -> String:
	return "+%d HP and +%d damage" % [int(cfg["hp"]), int(cfg["damage"])]


static func _summon_text(cfg: Dictionary, defs: Dictionary) -> String:
	var def: Dictionary = defs[cfg["unit"]]
	var count := int(cfg.get("count", 1))
	if count == 1:
		return def.get("card_name", def["name"])
	return "%d %s" % [count, def.get("plural", def["name"] + "s")]
