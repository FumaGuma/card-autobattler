extends CanvasLayer
## "Press back again to leave", shown for a moment after the phone's back button.

const SHOW_TIME := 2.5

var _left := 0.0
var _slip: PanelContainer


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_slip = PanelContainer.new()
	var style := UiKit.panel_style(Palette.PAPER_LIGHT, Palette.BRASS.darkened(0.3), 2, 6)
	style.set_content_margin_all(14)
	_slip.add_theme_stylebox_override("panel", style)
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.add_child(UiKit.label("Press back again to leave. This run will be lost.", 24, Palette.INK))
	add_child(_slip)
	_slip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 40)
	visible = false


func _process(delta: float) -> void:
	_left -= delta
	visible = _left > 0.0


func pop_up() -> void:
	_left = SHOW_TIME


func is_showing() -> bool:
	return _left > 0.0
