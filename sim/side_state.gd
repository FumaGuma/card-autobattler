class_name SideState
extends RefCounted

var side := 0
var draw_pile: Array[String] = []
var discard: Array[String] = []
var energy := 0.0
var max_energy := 10.0
var regen := 1.0
## How many upcoming cards deploy twice.
var double_next := 0
## Units this side has lost in the battle, summons included.
var fallen := 0


func setup(p_side: int, deck: Array, rng: RandomNumberGenerator, start_energy: float, p_regen: float) -> void:
	side = p_side
	energy = start_energy
	regen = p_regen
	for id in deck:
		discard.append(String(id))
	reshuffle(rng)


func reshuffle(rng: RandomNumberGenerator) -> void:
	draw_pile.append_array(discard)
	discard.clear()
	for i in range(draw_pile.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := draw_pile[i]
		draw_pile[i] = draw_pile[j]
		draw_pile[j] = tmp


func top() -> String:
	return "" if draw_pile.is_empty() else draw_pile[0]


func peek(count: int) -> Array[String]:
	var out: Array[String] = []
	for i in mini(count, draw_pile.size()):
		out.append(draw_pile[i])
	return out
