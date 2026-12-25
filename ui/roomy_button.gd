extends Button
## A button that is easier to hit with a finger. With a mouse it is an ordinary button.

const TOUCH_HEIGHT := 46.0


func _ready() -> void:
	if Touch.on:
		custom_minimum_size.y = maxf(custom_minimum_size.y, TOUCH_HEIGHT)


func _has_point(point: Vector2) -> bool:
	return Touch.covers(self, point, 2.0)
