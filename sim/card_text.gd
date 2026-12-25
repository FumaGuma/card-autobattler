class_name CardText
extends RefCounted
## Card rules text generated from unit data, so the roster always matches what the sim does.

const Factions := preload("res://data/factions.gd")
## Units at or below this speed are called out as slow on their card.
const SLOW_SPEED := 30.0
const TARGETING := {
	"nearest": "Attacks the nearest enemy",
	"weakest": "Hunts the lowest-HP enemy",
	"strongest": "Targets the highest-HP enemy",
	"backline": "Dives ranged and support units",
	"crowd": "Aims at the biggest crowd",
}
const RARITY_COLORS := {
	"common": Color(0.42, 0.35, 0.28),
	"uncommon": Color(0.13, 0.38, 0.62),
	"rare": Color(0.68, 0.45, 0.06),
}


static func is_melee(def: Dictionary) -> bool:
	return float(def["range"]) < 40.0


## `speed` is how fast the unit moves right now.
static func speed_text(def: Dictionary, speed: float) -> String:
	if float(def["speed"]) <= 0.0:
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


static func ability_lines(def: Dictionary, defs: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var keywords: Array = def.get("keywords", [])
	if def.has("boss"):
		lines.append("Boss: can't be scared or pushed")
	if keywords.has("opener"):
		lines.append("Opener: always deployed first")
	if keywords.has("reserve"):
		lines.append("Reserve: always deployed last")
	if def.get("deploy_at", "") == "front":
		lines.append("Deploys at the front line")
	if def.has("taunt"):
		lines.append("Taunt: nearby enemies attack it first")
	if def.has("heal"):
		lines.append("Heals the most injured ally")
	elif def.get("temperament", "") == "escort":
		lines.append("Stays behind its allies")
	elif float(def.get("damage", 0.0)) > 0.0:
		lines.append(TARGETING.get(def.get("targeting", "nearest"), ""))
	match def.get("temperament", "aggressive"):
		"scared":
			lines.append("Scared: flees enemies within %d" % int(def.get("flee_radius", 0)))
		"guardian":
			lines.append("Guardian: shields your priciest unit")
		"berserker":
			lines.append("Berserker: attacks faster as HP drops")
		"turret":
			lines.append("Turret: never moves")
	if float(def["speed"]) > 0.0 and float(def["speed"]) <= SLOW_SPEED:
		lines.append("Slow: moves at a crawl")
	if def.has("splash"):
		lines.append("Splash: also hits enemies near the target")
	if def.has("lifesteal"):
		lines.append("Lifesteal %d%%" % int(float(def["lifesteal"]) * 100.0))
	if def.has("charge"):
		lines.append("Charge: hits for x%d damage and knocks back after a run-up" % int(def["charge"]["multiplier"]))
	if def.has("armor"):
		lines.append("Armor: takes %d less from every hit, but not from poison" % int(def["armor"]))
	if def.get("self_destruct", false):
		lines.append("Blows itself up when it reaches an enemy")
	if def.has("hatch"):
		lines.append("%s a %s after %ss unless destroyed" % [def["hatch"]["verb"], defs[def["hatch"]["unit"]]["name"], _number(def["hatch"]["time"])])
	if def.has("breath"):
		var breath: Dictionary = def["breath"]
		lines.append("Fire breath: %d damage to everyone in a cone every %ds" % [int(breath["damage"]), int(breath["interval"])])
	if def.has("shield_wall"):
		var wall: Dictionary = def["shield_wall"]
		lines.append("Shield wall: takes %d%% less damage per nearby ally (max %d%%)" % [_percent(wall["per_ally"]), _percent(wall["max"])])
	if def.has("energy"):
		lines.append("Gives you +%d energy every %ss" % [int(def["energy"]["amount"]), str(def["energy"]["interval"]).trim_suffix(".0")])
	var on_hit: Dictionary = def.get("on_hit", {})
	if on_hit.has("slow"):
		lines.append("Chill: hits slow enemies by %d%%" % _percent(1.0 - float(on_hit["slow"]["factor"])))
	if on_hit.has("poison"):
		var poison: Dictionary = on_hit["poison"]
		lines.append("Poison: hits deal %d more over %ds, and stack" % [int(float(poison["dps"]) * float(poison["duration"])), int(poison["duration"])])
	if on_hit.has("steal"):
		lines.append("Thief: hits steal %d energy" % int(on_hit["steal"]))
	var on_kill: Dictionary = def.get("on_kill", {})
	if on_kill.has("grow"):
		lines.append("Kill: gains %s for the battle" % _growth_text(on_kill["grow"]))
	if on_kill.has("raise"):
		lines.append("Kill: the victim rises as your %s" % _summon_text(on_kill["raise"], defs))
	if def.has("raise_fallen"):
		lines.append("When one of your cards dies, raises a %s" % _summon_text(def["raise_fallen"], defs))
	if def.has("raise_foes"):
		lines.append("When one of its enemies dies, raises a %s (max %d)" % [_summon_text(def["raise_foes"], defs), int(def["raise_foes"]["max"])])
	var on_deploy: Dictionary = def.get("on_deploy", {})
	if on_deploy.has("summon"):
		lines.append("Deploy: summons %s" % _summon_text(on_deploy["summon"], defs))
	if on_deploy.has("double_next"):
		lines.append("Deploy: your next card deploys twice")
	if on_deploy.has("avenge"):
		lines.append("Deploy: gains %s per unit you have lost" % _growth_text(on_deploy["avenge"]))
	var on_death: Dictionary = def.get("on_death", {})
	if on_death.has("explode"):
		lines.append("Last breath: explodes for %d" % int(on_death["explode"]["damage"]))
	if on_death.has("summon"):
		lines.append("Last breath: summons %s" % _summon_text(on_death["summon"], defs))
	if on_death.has("bless"):
		var bless: Dictionary = on_death["bless"]
		lines.append("Last breath: nearby allies heal %d and deal +%d%% damage" % [int(bless["heal"]), _percent(bless["damage_bonus"])])
	var pulse: Dictionary = def.get("pulse", {})
	if pulse.has("fear"):
		lines.append("Terror: scares nearby enemies away every %ds" % int(pulse["interval"]))
	if pulse.has("shield"):
		lines.append("Shields nearby allies for %d HP every %ds" % [int(pulse["shield"]), int(pulse["interval"])])
	if pulse.has("hex"):
		lines.append("Hex: turns your priciest unit into a toad for %ss, every %ds" % [_number(pulse["hex"]), int(pulse["interval"])])
	if pulse.has("drum"):
		lines.append("War drum: every %ds its whole army deals +%d%% damage for the battle" % [int(pulse["interval"]), _percent(pulse["drum"])])
	if pulse.has("mirror"):
		lines.append("Mirror: copies your priciest unit at %d%% health every %ds (max %d)" % [_percent(pulse["mirror"]), int(pulse["interval"]), int(pulse["max"])])
	for phase in _phase_lines(def, defs):
		lines.append(phase)
	var spawner: Dictionary = def.get("spawner", {})
	if not spawner.is_empty():
		lines.append("%s a %s every %ds (max %d)" % [spawner.get("verb", "Raises"), defs[spawner["unit"]]["name"], int(spawner["interval"]), int(spawner["max"])])
	var aura: Dictionary = def.get("aura", {})
	if not aura.is_empty():
		var text := "Aura: nearby %s deal +%d%% damage" % [Factions.all()[aura["faction"]]["name"] if aura.has("faction") else "allies", _percent(aura.get("damage_bonus", 0.0))]
		if aura.get("fearless", false):
			text += " and never flee"
		lines.append(text)
	return lines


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
