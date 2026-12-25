extends RefCounted
## The tower in the middle of some battles. A side takes it by having more fighters near it for a moment, then
## gets energy from it until the other side takes it away. Its numbers are in units.json under "energy_tower".

const NOBODY := -1
## Size of the building itself, which units walk around.
const SIZE := 22.0
## A bigger lead takes the tower faster, up to this many units.
const MAX_LEAD := 3

var pos := Vector2.ZERO
var radius := 0.0
var capture_time := 1.0
var interval := 1.0
var amount := 1.0
var owner := NOBODY
## From 1 (held by side 0) to -1 (held by side 1).
var control := 0.0
var energy_timer := 0.0


func setup(cfg: Dictionary, at: Vector2) -> RefCounted:
	pos = at
	radius = float(cfg["radius"])
	capture_time = float(cfg["capture_time"])
	interval = float(cfg["interval"])
	amount = float(cfg["amount"])
	return self


## Moves control toward the side with more units there. An empty tower stays with whoever holds it.
## Returns true when a side has just taken it, which pays out at once.
func contest(units_a: int, units_b: int, delta: float) -> bool:
	var lead := clampi(units_a - units_b, -MAX_LEAD, MAX_LEAD)
	if lead == 0:
		if units_a == 0:
			control = move_toward(control, _held_control(), delta / capture_time)
		return false
	control = clampf(control + lead * delta / capture_time, -1.0, 1.0)
	if owner != NOBODY and control * _held_control() <= 0.0:
		owner = NOBODY
	var taker := 0 if control > 0.0 else 1
	if absf(control) < 1.0 or owner == taker:
		return false
	owner = taker
	energy_timer = 0.0
	return true


func _held_control() -> float:
	return 0.0 if owner == NOBODY else (1.0 if owner == 0 else -1.0)


## What the tower does, with the numbers from its data.
static func text_of(cfg: Dictionary) -> String:
	return "Have more fighters in the ring to take it. The side that holds it gains %s energy every %s seconds." % [number_text(cfg["amount"]), number_text(cfg["interval"])]


static func number_text(value: float) -> String:
	return str(int(value)) if value == floorf(value) else str(value)
