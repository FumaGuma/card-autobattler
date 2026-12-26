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
var pulse_timer := 0.0
var energy_timer := 0.0
## Damage gained during the battle: flat from growing, and a share from blessings.
var bonus_damage := 0.0
var bless := 0.0
## Absorbs damage before HP does.
var shield := 0.0
## Seconds left of being chilled or panicked.
var slow_left := 0.0
var fear_left := 0.0
## A scared unit that has nowhere left to run: it fights until no enemy is near.
var cornered := false
var slow_factor := 1.0
## Active doses: {"dps": float, "left": float, "source": String}. Doses stack.
var poisons: Array[Dictionary] = []
var poison_timer := 0.0
## Distance walked since the last attack, for charges.
var run_up := 0.0
## The ranged unit that a flanker or shadowstepper is after, and whether the latter has used its step.
var quarry: SimUnit
var stepped := false
## Slips between enemy fighters on the way to its quarry, instead of bumping into them.
var slips := false
## The edge a raider or flanker rides along: -1 for the upper one, 1 for the lower one, 0 before it has chosen.
var wing := 0
## Which way the unit is walking around a turret or the tower (-1 or 1), and when it last touched one.
var detour_side := 0
var detour_tick := 0
## A thief only steals with its first hit, or a few of them would take all the energy a side makes.
var has_stolen := false
var state: State = State.IDLE
var target: SimUnit
var facing := 1
var attack_count := 0
var hurt_count := 0
var heal_count := 0
var death_tick := -1
## Seconds left of being a toad: no attacks, no abilities, just hopping about.
var hex_left := 0.0
## Counts down to the unit turning into something else, for eggs and bone piles.
var hatch_left := 0.0
## How many of the unit's phases have begun.
var phase := 0
## Can't be hurt or targeted while the things that guard it stand.
var warded := false
var warded_at := 0
## A Mirror Queen's copy of another unit.
var mirrored := false
var breath_timer := 0.0
## Seconds until a breath being drawn is let out, and where it will go.
var breath_windup := 0.0
var breath_dir := Vector2.LEFT
## Seconds left in the air, and where the flight started and ends.
var air_left := 0.0
var air_from := Vector2.ZERO
var air_to := Vector2.ZERO
## Why the unit is off the ground: "" for a leap or flight of its own, or what another unit does to it: "held" over
## a hurler's head, "hurled", "dragged" on a hook or "rescued" by a cleric's crook. "fired" is a card that its camp shot over the line.
## "dug" is on its way through a tunnel, "rocket" is riding one, "launched" and "tumbling" have been sent off by a blow.
## `air_time` is how long such a flight takes in all.
var air_kind := ""
var air_time := 0.0
## Who holds, threw or drags the unit, and what it does where it lands: {"damage", "radius", "knockback", "source"}.
var carrier: SimUnit
var landing: Dictionary = {}
## Seconds until the unit's hurl or hook is ready again, and seconds left of getting it off.
var trick_timer := 0.0
var trick_windup := 0.0
## Who the unit is about to hurl, or has on its hook.
var cargo: SimUnit
## A turret that an Overseer has given legs. From then on it walks, and can be pushed and thrown like anybody else.
var legs := false
## Seconds left of standing dazed: no moves, no attacks.
var stun_left := 0.0
## Seconds until the unit dives into the ground, and the tunnel it takes. Null for a new one of its own.
var dive_left := 0.0
var tunnel: RefCounted
## The body a snatcher is about to slip into, where that fell, and how many it has worn. Its `def` is the body's from
## then on, while `def_id` stays its own card.
var next_body: Dictionary = {}
var body_from := Vector2.ZERO
var bodies := 0
## Goes up whenever `def` changes, so that the view knows to look again.
var forms := 0
## Behind a shield that is stuck in the ground, and seconds that nobody has come near it.
var planted := false
var quiet_time := 0.0
## The side the unit's card belongs to, which stays the same while a puppeteer has it fight for the other one.
var home_side := 0
var puppeteer: SimUnit
var puppet_left := 0.0
## A Mirror Witch's copy made of glass: half as strong, and it breaks at the first scratch.
var fake := false
## How many fallen units a Bone Colossus has picked up.
var bones := 0
## Seconds that an elephant still runs through its own army, and whether it has done so because of its wounds.
var panic_left := 0.0
var panicked := false
## What the unit is in right now, by id: {"left", "time", "source", "side"} and what the state itself keeps there. See
## unit_states.gd. `rests` has the tick until which it is safe from getting one again.
var states: Dictionary = {}
var rests: Dictionary = {}
## The way it last walked, and how many times its usual size a giant is.
var heading := Vector2.ZERO
var swell := 1.0
## Cold hits so far, while they last.
var chills := 0
## Whom it has run into since it was pushed, and how many of them fell over.
var bowled: Array[int] = []
var pins := 0
## Seconds until the unit can leap again.
var leap_wait := 0.0


## Whether enemies can target and hurt it right now.
func is_exposed() -> bool:
	return is_alive() and not warded and air_left <= 0.0


## Flying where only shots can reach it.
func is_airborne() -> bool:
	return is_alive() and not warded and air_left > 0.0 and air_kind in ["", "hurled", "fired", "rocket", "launched", "tumbling"]


## Lying down, frozen or dazed.
func is_floored() -> bool:
	return stun_left > 0.0 or states.has("down") or states.has("frozen")


func has_state(id: String) -> bool:
	match id:
		"airborne":
			return is_airborne()
		"chilled":
			return slow_left > 0.0
	return states.has(id)


func is_alive() -> bool:
	return state != State.DEAD


## Which way the unit is drawn. Scared units step back and forth all the time, so they always look at the
## enemy's side instead of flipping. Only for looks: the battle itself uses `facing`.
func look_dir() -> int:
	if def.get("temperament", "") == "scared":
		return 1 if side == 0 else -1
	return facing
