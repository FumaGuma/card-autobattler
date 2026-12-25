extends HBoxContainer
## A unit's main numbers on one line, each behind its symbol: heart, sword (or mending heart), bow for ranged units.

## Symbol and its color on parchment.
const LOOKS := {
	"hp": ["hearts", Color(0.66, 0.13, 0.11)],
	"damage": ["broadsword", Palette.INK],
	"heal": ["heart-plus", Color(0.16, 0.42, 0.16)],
	"range": ["high-shot", Palette.INK_SOFT],
	"pace": ["stopwatch", Palette.INK_SOFT],
	"speed": ["run", Palette.INK_SOFT],
}


func setup(def: Dictionary, font_size: int) -> HBoxContainer:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 3)
	var stats := {"hp": def["hp"]}
	if def.has("heal"):
		stats["heal"] = def["heal"]
	else:
		stats["damage"] = def["damage"]
	if not CardText.is_melee(def):
		stats["range"] = def["range"]
	for kind: String in stats:
		if get_child_count() > 0:
			add_child(UiKit.gap(font_size * 0.35))
		add_child(symbol(kind, font_size * 1.15))
		add_child(UiKit.number(str(int(stats[kind])), font_size))
	return self


static func symbol(kind: String, side_length: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = IconLibrary.get_icon(LOOKS[kind][0])
	icon.modulate = LOOKS[kind][1]
	icon.custom_minimum_size = Vector2.ONE * side_length
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon
