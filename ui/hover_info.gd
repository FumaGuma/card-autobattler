extends CanvasLayer
## Shows details for whatever is under the mouse. A control takes part by having `hover_key()`, which changes
## whenever its details do and is empty for nothing to show, and `hover_panel()`, which builds them.
## With `hover_rect()` the panel opens beside that part of it. Where no control is in the way, the nodes in group "hover_field" are asked through `hover_at(point)`.
## With touch, a tap shows the details until the next tap. Controls whose `tap_picks()` is true show them while held.

const FIELD_GROUP := "hover_field"
## The mouse has to rest this long before the first panel opens. Moving on to a neighbor then switches at once.
const DELAY := 0.15
const GAP := 10.0
const EDGE := 8.0
## Seconds a finger has to stay down to count as holding.
const HOLD := 0.3

var _panel: Control
var _key := ""
var _rest := 0.0
## Finds the details that a finger opened again in every frame, since a unit moves and its numbers change.
var _follow := Callable()
var _open_id := 0
## What the finger on the screen came down on, where, and how long ago. The time is negative without a finger.
var _pressed: Dictionary = {}
var _press_at := Vector2.ZERO
var _press_time := -1.0
## Tapping what is already showing closes it.
var _closing := false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if _press_time >= 0.0:
		_press_time += delta
		if _press_time >= HOLD and not Touch.spent and not _pressed.is_empty():
			Touch.spent = true
			_open(_pressed)
	var found: Dictionary = {}
	if not Touch.on:
		found = _find(get_viewport().gui_get_hovered_control(), get_viewport().get_mouse_position())
	elif _follow.is_valid():
		found = _follow.call()
	if found.is_empty():
		_follow = Callable()
		_rest = 0.0
		_key = ""
		_clear()
		return
	_rest += delta
	if _rest < DELAY and not Touch.on:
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


func _input(event: InputEvent) -> void:
	if not Touch.on:
		return
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_press(click.position)
		elif _press_time >= 0.0:
			_release()
	elif event is InputEventMouseMotion and _press_time >= 0.0 and event.position.distance_to(_press_at) > Touch.SWIPE:
		if not Touch.spent:
			Touch.spent = true
			_pressed = {}


func _press(at: Vector2) -> void:
	Touch.spent = false
	_press_at = at
	_press_time = 0.0
	_pressed = _find(get_viewport().gui_get_hovered_control(), at)
	_closing = _follow.is_valid() and _pressed.get("id", 0) == _open_id
	_follow = Callable()


func _release() -> void:
	_press_time = -1.0
	if _pressed.get("picks", false):
		_follow = Callable()
	elif not Touch.spent and not _closing and not _pressed.is_empty():
		_open(_pressed)
	_pressed = {}
	_lift_finger.call_deferred()


func _open(found: Dictionary) -> void:
	_follow = found["follow"]
	_open_id = found["id"]


## Godot leaves its mouse where the finger was, which would keep whatever is there lit up.
func _lift_finger() -> void:
	if _press_time >= 0.0:
		return
	var away := InputEventMouseMotion.new()
	away.position = Vector2(-1000, -1000)
	away.global_position = away.position
	get_viewport().push_input(away, true)


## What is under the mouse or finger, or empty:
## {"id": int, "key": String, "build": Callable, "rect": Rect2, "follow": Callable that returns this again, "picks": bool}.
func _find(control: Control, point: Vector2) -> Dictionary:
	if control == null:
		for node in get_tree().get_nodes_in_group(FIELD_GROUP):
			var found: Dictionary = node.hover_at(point)
			if not found.is_empty():
				return found
		return {}
	var node: Node = control
	while node is Control:
		if node.has_method("hover_key"):
			return _control_details(node)
		node = node.get_parent()
	return {}


## `node` has no type because the control may be gone by now, together with its screen.
func _control_details(node: Variant) -> Dictionary:
	if not is_instance_valid(node) or not node.is_visible_in_tree():
		return {}
	var key: String = node.hover_key()
	if key.is_empty():
		return {}
	# A control with `hover_rect()` has several parts, each with details of its own.
	var in_parts: bool = node.has_method("hover_rect")
	return {
		"id": hash([node.get_instance_id(), key]) if in_parts else node.get_instance_id(), "key": key, "build": node.hover_panel, "follow": _control_details.bind(node),
		"rect": node.hover_rect() if in_parts else node.get_global_rect(),
		"picks": node.has_method("tap_picks") and node.tap_picks(),
	}


## Below the target if there is room, else above, else beside it, and always fully on screen.
func _place(panel: Control, target: Rect2) -> void:
	panel.reset_size()
	panel.scale = Vector2.ONE * (Touch.DETAIL_SCALE if Touch.on else 1.0)
	var screen := get_viewport().get_visible_rect().grow(-EDGE)
	var extent := panel.size * panel.scale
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
