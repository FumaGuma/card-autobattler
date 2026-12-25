class_name Touch
extends RefCounted
## Whether the game is played with fingers, and how touches differ from mouse clicks.
## Godot turns a finger into mouse events, so most of the UI works without knowing about it.

## A finger that moves further than this is swiping, not tapping.
const SWIPE := 14.0
## Buttons and icons react this far outside their edges.
const REACH := 14.0
## Details are drawn this much larger, because phone screens are small.
const DETAIL_SCALE := 1.45

static var on := false
## The finger on the screen has swiped or opened details, so lifting it picks nothing. Set by hover_info.gd.
static var spent := false


## `--touch=1` tries the touch controls on a computer, with the mouse as the finger.
static func detect(args: Dictionary) -> void:
	on = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or args.has("touch")
	if args.has("touch"):
		Input.emulate_touch_from_mouse = true


## Whether `event`, received by `control`, picks it: a mouse press, or lifting a finger that tapped it.
static func is_pick(event: InputEvent, control: Control) -> bool:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not on:
		return click.pressed
	return not click.pressed and not spent and Rect2(Vector2.ZERO, control.size).has_point(click.position)


## `text` with its keyboard shortcut, which phones don't have.
static func with_key(text: String, key: String) -> String:
	return text if on else "%s  [%s]" % [text, key]


## For `_has_point`: `control` with some room around it for fingers.
static func covers(control: Control, point: Vector2, sideways := REACH) -> bool:
	var area := Rect2(Vector2.ZERO, control.size)
	if on:
		area = area.grow_individual(sideways, REACH, sideways, REACH)
	return area.has_point(point)
