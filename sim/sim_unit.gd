class_name SimUnit
extends RefCounted

enum State { IDLE, MOVE, ATTACK, FLEE, DEAD }

var uid := 0
var def_id := ""
var def: Dictionary = {}
var side := 0
## uid of the unit that summoned this one, 0 if deployed from a card.
var owner_uid := 0
var pos := Vector2.ZERO
var prev_pos := Vector2.ZERO
var hp := 1.0
var max_hp := 1.0
## Multiplies damage and healing. Relics raise it.
var power := 1.0
var radius := 12.0
var cooldown := 0.0
var spawn_timer := 0.0
var state: State = State.IDLE
var target: SimUnit
var facing := 1
var attack_count := 0
var hurt_count := 0
var heal_count := 0
var death_tick := -1


func is_alive() -> bool:
	return state != State.DEAD
