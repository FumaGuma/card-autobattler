extends HBoxContainer
## How many cards of each faction a deck holds, as colored tags. Hovering one explains the faction.

const Factions := preload("res://data/factions.gd")
const InfoPanel := preload("res://ui/info_panel.gd")


func setup(deck: Array, defs: Dictionary, height := 32.0) -> HBoxContainer:
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var counts := Factions.count(deck, defs)
	var ids := counts.keys()
	# The sort is not stable, so equal counts fall back to display order.
	var order := Factions.all().keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return counts[a] > counts[b] if counts[a] != counts[b] else order.find(a) < order.find(b))
	for id: String in ids:
		add_child(FactionTag.new().setup(id, counts[id], height))
	return self


class FactionTag:
	extends PanelContainer

	var _id := ""
	var _count := 0

	func setup(id: String, count: int, height: float) -> PanelContainer:
		_id = id
		_count = count
		custom_minimum_size.y = height
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style := UiKit.panel_style(Factions.color(id), Palette.BRASS.darkened(0.2), 2, 5)
		style.set_content_margin_all(2)
		style.content_margin_left = 6
		style.content_margin_right = 8
		add_theme_stylebox_override("panel", style)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 5)
		add_child(row)
		var icon := TextureRect.new()
		icon.texture = IconLibrary.get_icon(Factions.all()[id]["icon"])
		icon.modulate = Palette.CREAM
		icon.custom_minimum_size = Vector2.ONE * height * 0.62
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		row.add_child(UiKit.number(str(count), roundi(height * 0.6), Palette.CREAM))
		return self

	func _has_point(point: Vector2) -> bool:
		return Touch.covers(self, point, 3.0)

	func hover_key() -> String:
		return "faction " + _id

	func hover_panel() -> Control:
		var faction: Dictionary = Factions.all()[_id]
		var cards := "1 card" if _count == 1 else "%d cards" % _count
		return InfoPanel.new().show_note("%s: %s" % [faction["name"], cards], faction["motto"])
