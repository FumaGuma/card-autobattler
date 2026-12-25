extends Control
## One slot of the battle's card queue: token, name and energy gem on a slip of parchment.

const Badge := preload("res://ui/badge.gd")
const InfoPanel := preload("res://ui/info_panel.gd")

## All units, for the details shown on hover. Without it the slot ignores the mouse.
var defs: Dictionary = {}:
	set(value):
		defs = value
		mouse_filter = Control.MOUSE_FILTER_PASS

var _def: Dictionary = {}
var _note := ""
var _side := 0
var _next := false
var _paper := StyleBoxFlat.new()
var _hollow := UiKit.panel_style(Color(0, 0, 0, 0.35), Color(Palette.BRASS, 0.22), 1, 6)
var _gem: Badge


## `next` marks the card that deploys as soon as there is energy for it.
func setup(side: int, next: bool, slot_size: Vector2) -> Control:
	_side = side
	_next = next
	custom_minimum_size = slot_size
	size = slot_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var border: Color = Palette.SIDE[side].darkened(0.1) if next else Palette.INK_SOFT
	_paper = UiKit.panel_style(Palette.PAPER if next else Palette.PAPER_DARK, border, 3 if next else 1, 6)
	_paper.shadow_color = Color(0, 0, 0, 0.45)
	_paper.shadow_size = 3
	_paper.shadow_offset = Vector2(1, 2)
	_gem = Badge.new().setup("gem", "", 25.0)
	_gem.size = Vector2.ONE * 25.0
	_gem.position = Vector2(slot_size.x - 20.0, -6.0)
	_gem.visible = false
	add_child(_gem)
	return self


## Glowing look for a card that is being paid for.
func mark_played() -> void:
	_paper.bg_color = Palette.PAPER_LIGHT
	_paper.border_color = Palette.ENERGY
	_paper.set_border_width_all(3)
	_paper.shadow_color = Color(Palette.ENERGY, 0.5)
	_paper.shadow_size = 8
	_paper.shadow_offset = Vector2.ZERO
	queue_redraw()


## `cost` is what the card costs right now, which relics can change.
func show_card(def: Dictionary, cost: float) -> void:
	if _def == def and _note.is_empty():
		return
	_def = def
	_note = ""
	_gem.visible = true
	_gem.setup("gem", str(int(cost)), 25.0)
	_gem.queue_redraw()
	queue_redraw()


func show_note(text: String) -> void:
	if _def.is_empty() and _note == text:
		return
	_def = {}
	_note = text
	_gem.visible = false
	queue_redraw()


func hover_key() -> String:
	return "" if defs.is_empty() or _def.is_empty() else String(_def["name"])


func hover_panel() -> Control:
	return InfoPanel.new().show_card(_def, defs)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if _def.is_empty():
		draw_style_box(_hollow, rect)
		if not _note.is_empty():
			draw_string(UiKit.heading_font, Vector2(0, size.y * 0.5 + 5.0), _note, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Palette.MUTED)
		return
	draw_style_box(_paper, rect)
	var r := size.y * 0.32
	var center := Vector2(size.y * 0.5 + 1.0, size.y * 0.5)
	var facing := 1 if _side == 0 else -1
	var color: Color = Palette.SIDE[_side]
	UnitShape.draw(self, _def.get("shape", "circle"), center, r, facing, color, color.darkened(0.55))
	UnitShape.draw_emblem(self, _def, center, r, facing, Color(String(_def.get("accent", "#ffffff"))))
	var left := size.y + 3.0
	var width := size.x - left - 5.0
	# Two-word names take two lines.
	var lines := String(_def["name"]).split(" ", true, 1)
	var font := UiKit.heading_font
	var font_size := 16
	for line in lines:
		font_size = mini(font_size, UiKit.fit_font_size(line, 16, width))
	var line_height := font_size * 0.92
	var y := size.y * 0.5 + font_size * 0.33 - line_height * 0.5 * (lines.size() - 1)
	for line in lines:
		draw_string(font, Vector2(left, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.INK)
		y += line_height
