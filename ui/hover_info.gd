extends CanvasLayer
## Shows details for whatever is under the mouse. A control takes part by having `hover_key()`, which changes
## whenever its details do and is empty for nothing to show, and `hover_panel()`, which builds them.
## With `hover_rect()` the panel opens beside that part of it. Where no control is in the way, the nodes in group "hover_field" are asked through `hover_at(point)`.

const FIELD_GROUP := "hover_field"
## The mouse has to rest this long before the first panel opens. Moving on to a neighbor then switches at once.
const DELAY := 0.15
const GAP := 10.0
const EDGE := 8.0

var _panel: Control
var _key := ""
var _rest := 0.0


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	var found := _find()
	if found.is_empty():
		_rest = 0.0
		_key = ""
		_clear()
		return
	_rest += delta
	if _rest < DELAY:
		return
	if _panel == null or found["key"] != _key:
		_key = found["key"]
		_clear()
		_panel = found["build"].call()
		_ignore_mouse(_panel)
		_panel.modulate.a = 0.0
		add_child(_panel)
		# Wrapped text only knows its height after a layout pass, so show the panel once it is in place.
		_reveal.call_deferred(_panel, found["rect"])
	else:
		_place(_panel, found["rect"])


func _reveal(panel: Control, target: Rect2) -> void:
	if is_instance_valid(panel):
		_place(panel, target)
		panel.modulate.a = 1.0


## What is under the mouse: {"key": String, "build": Callable, "rect": Rect2}, or empty.
func _find() -> Dictionary:
	var control := get_viewport().gui_get_hovered_control()
	if control == null:
		var point := get_viewport().get_mouse_position()
		for node in get_tree().get_nodes_in_group(FIELD_GROUP):
			var found: Dictionary = node.hover_at(point)
			if not found.is_empty():
				return found
		return {}
	var node: Node = control
	while node is Control:
		if node.has_method("hover_key"):
			var key: String = node.hover_key()
			return {} if key.is_empty() else {"key": key, "build": node.hover_panel, "rect": node.hover_rect() if node.has_method("hover_rect") else node.get_global_rect()}
		node = node.get_parent()
	return {}


## Below the target if there is room, else above, else beside it, and always fully on screen.
func _place(panel: Control, target: Rect2) -> void:
	panel.reset_size()
	var screen := get_viewport().get_visible_rect().grow(-EDGE)
	var extent := panel.size
	var at := Vector2(target.get_center().x - extent.x * 0.5, target.end.y + GAP)
	if at.y + extent.y > screen.end.y:
		at.y = target.position.y - GAP - extent.y
	if at.y < screen.position.y:
		at = Vector2(target.end.x + GAP, target.position.y)
		if at.x + extent.x > screen.end.x:
			at.x = target.position.x - GAP - extent.x
	panel.position = at.clamp(screen.position, (screen.end - extent).max(screen.position))


func _clear() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null


func _ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			_ignore_mouse(child)
