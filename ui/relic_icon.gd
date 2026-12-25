extends Control
## A relic as a brass medallion. Hovering shows its name and text; `flash` marks it going off in battle.

const FLASH_TIME := 0.45

var _def: Dictionary = {}
var _accent := Color.WHITE
var _glow := 0.0
var _flash: Tween


## `with_tooltip` is off where the relic's text is already on screen.
func setup(def: Dictionary, diameter: float, with_tooltip := true) -> Control:
	_def = def
	_accent = Color(String(def["accent"]))
	custom_minimum_size = Vector2.ONE * diameter
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if with_tooltip:
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = text_of(def)
	return self


## Rules text with the effect's own numbers filled in, so it always matches what the sim does.
static func text_of(def: Dictionary) -> String:
	var values := {}
	for key: String in def["effect"]:
		var value := float(def["effect"][key])
		values[key] = str(int(value)) if value == floorf(value) else str(value)
		values[key + "_pct"] = str(roundi(value * 100.0))
	return String(def["text"]).format(values)


func flash() -> void:
	if _flash:
		_flash.kill()
	pivot_offset = size * 0.5
	_flash = create_tween()
	_flash.tween_method(_set_glow, 1.0, 0.0, FLASH_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _set_glow(value: float) -> void:
	_glow = value
	scale = Vector2.ONE * (1.0 + 0.3 * value)
	queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	if _glow > 0.0:
		draw_circle(c, r * (1.15 + 0.3 * _glow), Color(_accent, 0.55 * _glow), true, -1.0, true)
	draw_circle(c + Vector2(r * 0.05, r * 0.1), r, Color(0, 0, 0, 0.4), true, -1.0, true)
	draw_circle(c, r, Palette.BRASS.darkened(0.15), true, -1.0, true)
	draw_arc(c, r * 0.94, PI * 0.95, PI * 1.75, 24, Palette.BRASS.lightened(0.35), maxf(1.0, r * 0.07), true)
	draw_circle(c, r * 0.84, Palette.LEATHER.lerp(Color.WHITE, 0.5 * _glow), true, -1.0, true)
	draw_arc(c, r * 0.84, 0, TAU, 40, Palette.BRASS.darkened(0.55), maxf(1.0, r * 0.05), true)
	var icon := IconLibrary.get_icon(_def["icon"])
	if icon:
		var half := r * 0.66
		draw_texture_rect(icon, Rect2(c - Vector2.ONE * half, Vector2.ONE * half * 2.0), false, _accent)


func _make_custom_tooltip(for_text: String) -> Object:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(Palette.PAPER, Palette.BRASS.darkened(0.3), 2, 6))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)
	column.add_child(UiKit.heading(_def["name"], 20, Palette.INK))
	var body := UiKit.label(for_text, 17, Palette.INK_SOFT)
	body.add_theme_font_override("font", UiKit.text_font)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 280
	column.add_child(body)
	return panel
