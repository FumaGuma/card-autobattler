class_name CardText
extends RefCounted
## Card rules text generated from unit data, so the roster always matches what the sim does.

const TARGETING := {
	"nearest": "Attacks the nearest enemy",
	"weakest": "Hunts the lowest-HP enemy",
	"strongest": "Targets the highest-HP enemy",
	"backline": "Dives ranged and support units",
}
const RARITY_COLORS := {
	"common": Color(0.42, 0.35, 0.28),
	"uncommon": Color(0.13, 0.38, 0.62),
	"rare": Color(0.68, 0.45, 0.06),
}


static func stat_line(def: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append("HP %d" % int(def["hp"]))
	if def.has("heal"):
		parts.append("HEAL %d" % int(def["heal"]))
	else:
		parts.append("DMG %d" % int(def["damage"]))
	var reach := float(def["range"])
	parts.append("Melee" if reach < 40.0 else "Range %d" % int(reach))
	return "  ·  ".join(parts)


static func ability_lines(def: Dictionary, defs: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var keywords: Array = def.get("keywords", [])
	if keywords.has("opener"):
		lines.append("Opener: always deployed first")
	if keywords.has("reserve"):
		lines.append("Reserve: always deployed last")
	if def.has("heal"):
		lines.append("Heals the most injured ally")
	else:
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
	if def.has("splash"):
		lines.append("Splash: also hits enemies near the target")
	if def.has("lifesteal"):
		lines.append("Lifesteal %d%%" % int(float(def["lifesteal"]) * 100.0))
	var on_deploy: Dictionary = def.get("on_deploy", {})
	if on_deploy.has("summon"):
		lines.append("Deploy: summons %s" % _summon_text(on_deploy["summon"], defs))
	var on_death: Dictionary = def.get("on_death", {})
	if on_death.has("explode"):
		lines.append("Last breath: explodes for %d" % int(on_death["explode"]["damage"]))
	if on_death.has("summon"):
		lines.append("Last breath: summons %s" % _summon_text(on_death["summon"], defs))
	var spawner: Dictionary = def.get("spawner", {})
	if not spawner.is_empty():
		lines.append("Raises a %s every %ds (max %d)" % [defs[spawner["unit"]]["name"], int(spawner["interval"]), int(spawner["max"])])
	var aura: Dictionary = def.get("aura", {})
	if not aura.is_empty():
		var text := "Aura: nearby allies deal +%d%% damage" % int(float(aura.get("damage_bonus", 0.0)) * 100.0)
		if aura.get("fearless", false):
			text += " and never flee"
		lines.append(text)
	return lines


static func rarity_color(def: Dictionary) -> Color:
	return RARITY_COLORS.get(def.get("rarity", "common"), RARITY_COLORS["common"])


static func _summon_text(cfg: Dictionary, defs: Dictionary) -> String:
	var def: Dictionary = defs[cfg["unit"]]
	var count := int(cfg.get("count", 1))
	if count == 1:
		return def["name"]
	return "%d %s" % [count, def.get("plural", def["name"] + "s")]
