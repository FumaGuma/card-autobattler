extends Control
## Burns a card away: takes a picture of it from the screen and lets fire eat it. Frees itself when it is done.

signal done

const SHADER := preload("res://ui/burn.gdshader")
const TIME := 1.0
const ROOM := 24.0

var _picture: Texture2D
var _rect: Rect2
var _paint := ShaderMaterial.new()
var _age := 0.0
var _embers: Array[Dictionary] = []
var _front := Node2D.new()


func start(card: Control, gem_size: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Nothing else can be pressed while it burns.
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 5
	var box := card.get_global_rect()
	_rect = box.grow(ROOM)
	var screen := get_viewport().get_texture().get_image()
	if screen:
		var there := get_viewport().get_final_transform() * _rect
		# Transparent where the picture reaches past the screen.
		var part := Image.create_empty(int(there.size.x), int(there.size.y), false, screen.get_format())
		part.blit_rect(screen, Rect2i(there), Vector2i(maxi(0, -int(there.position.x)), maxi(0, -int(there.position.y))))
		_picture = ImageTexture.create_from_image(part)
	var gem := gem_size * card.scale.x
	var gem_at := Vector2(ROOM, ROOM) + Vector2(box.size.x - gem * 0.28, gem * 0.2)
	_paint.shader = SHADER
	_paint.set_shader_parameter("size", _rect.size)
	_paint.set_shader_parameter("card", box.size)
	_paint.set_shader_parameter("gem", Vector3(gem_at.x, gem_at.y, gem * 0.5))
	material = _paint
	_front.draw.connect(_draw_embers)
	add_child(_front)
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	var burnt := _age / TIME
	_paint.set_shader_parameter("burnt", clampf(burnt, 0.0, 1.0))
	if burnt < 0.9 and randf() < delta * 70.0:
		_add_ember(burnt)
	for ember in _embers:
		ember["age"] += delta
		ember["pos"] += ember["velocity"] * delta
	_embers = _embers.filter(func(e: Dictionary) -> bool: return e["age"] < e["life"])
	_front.queue_redraw()
	if burnt >= 1.15:
		set_process(false)
		done.emit()
		queue_free()


func _add_ember(burnt: float) -> void:
	# Along the shader's burning edge.
	var x := randf_range(ROOM, _rect.size.x - ROOM)
	var climb := lerpf(-10.0, _rect.size.y + _rect.size.x * 0.3 + 10.0, burnt) - x * 0.3
	var at := _rect.position + Vector2(x, _rect.size.y - climb)
	if not _rect.grow(-ROOM).has_point(at):
		return
	_embers.append({"pos": at, "velocity": Vector2(randf_range(-25, 25), randf_range(-130, -50)), "age": 0.0, "life": randf_range(0.4, 0.8)})


func _draw() -> void:
	if _picture:
		draw_texture_rect(_picture, _rect, false)


func _draw_embers() -> void:
	for ember in _embers:
		var left: float = 1.0 - ember["age"] / ember["life"]
		_front.draw_circle(ember["pos"], 1.0 + 1.6 * left, Color(1.0, 0.45 + 0.4 * left, 0.15, left), true, -1.0, true)
