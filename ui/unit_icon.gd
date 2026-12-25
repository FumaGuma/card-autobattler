class_name UnitIcon
extends Control
## The unit's battlefield token, drawn at card size.

var _def: Dictionary = {}
var _shape := "circle"
var _accent := Color.WHITE
var _side := 0


func setup(def: Dictionary, side: int) -> UnitIcon:
	_def = def
	_shape = def.get("shape", "circle")
	var accent_code: String = def.get("accent", "#ffffff")
	_accent = Color(accent_code)
	_side = side
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)
	return self


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.36
	var center := size * 0.5
	var color: Color = Palette.SIDE[_side]
	var facing := 1 if _side == 0 else -1
	UnitShape.draw(self, _shape, center, r, facing, color, color.darkened(0.55))
	UnitShape.draw_emblem(self, _def, center, r, facing, _accent)
