extends HBoxContainer
## The relics held in this run, side by side.

const RelicIcon := preload("res://ui/relic_icon.gd")

## Effect key -> the icon that flashes for it, and how often it has gone off so far.
var _icons: Dictionary = {}
var _seen: Dictionary = {}


func setup(relic_defs: Dictionary, ids: Array, diameter: float) -> HBoxContainer:
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id: String in ids:
		var icon := RelicIcon.new()
		icon.setup(relic_defs[id], diameter)
		add_child(icon)
		for key: String in relic_defs[id]["effect"]:
			_icons[key] = icon
	return self


## Flashes the relics that went off since the last call.
func show_triggers(triggers: Dictionary) -> void:
	for key: String in triggers:
		if int(_seen.get(key, 0)) == int(triggers[key]):
			continue
		_seen[key] = triggers[key]
		if _icons.has(key):
			_icons[key].flash()
