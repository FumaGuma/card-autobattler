extends TextureRect
## Holds things that lie on the map and the table and rarely change. They are painted into a texture only when
## `refresh` is called, so a battlefield full of marks costs no more to show than an empty one.

const SCREEN := Vector2i(1280, 720)
## Painted larger than the window so it stays sharp when the game is scaled up.
const DETAIL := 2

var _port := SubViewport.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -9
	size = SCREEN
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_port.size = SCREEN * DETAIL
	_port.size_2d_override = SCREEN
	_port.size_2d_override_stretch = true
	_port.transparent_bg = true
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	# What is painted already has its transparency worked in.
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = blend


func _ready() -> void:
	add_child(_port)
	texture = _port.get_texture()


func add_item(item: CanvasItem) -> void:
	_port.add_child(item)


func refresh() -> void:
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE
