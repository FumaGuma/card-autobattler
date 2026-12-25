class_name SideState
extends RefCounted

const Factions := preload("res://data/factions.gd")

var side := 0
var draw_pile: Array[String] = []
var discard: Array[String] = []
## Every card played in this battle, in order. A card that came back is in it again.
var played: Array[String] = []
## Whether the played cards come back once the pile is empty.
var returns := false
## Cards of the deck that were not drawn for this battle.
var benched: Array[String] = []
var energy := 0.0
var max_energy := 10.0
var regen := 1.0
## How many upcoming cards deploy twice.
var double_next := 0
## Units this side has lost, summons included. When cards return, only those since the last shuffle.
var fallen := 0
## Relic effects active for this side, see data/relics.json. Empty for sides without relics.
var relics: Dictionary = {}
## Effect key -> how often it went off this battle, so the HUD can flash the relic.
var relic_triggers: Dictionary = {}
var haste_left := 0.0
## How much faster the side attacks, from the kills since its Warchief arrived.
var frenzy_bonus := 0.0
var storm_timer := 0.0
var moon_timer := 0.0
## Damage of the Witching Moon, set by the deck.
var moon_damage := 0.0
var risen := 0
var revived := 0
var deck_size := 0


func setup(p_side: int, deck: Array, rng: RandomNumberGenerator, start_energy: float, p_regen: float) -> void:
	side = p_side
	energy = start_energy
	regen = p_regen
	deck_size = deck.size()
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


## Strength of a relic effect, 0 without the relic.
func relic(key: String) -> float:
	return float(relics.get(key, 0.0))


## Whether a relic that names a faction under `key` works on this unit or card.
func relic_covers(key: String, def: Dictionary) -> bool:
	return Factions.of(def).has(relics.get(key, ""))


func note_relic(key: String) -> void:
	relic_triggers[key] = int(relic_triggers.get(key, 0)) + 1


func top() -> String:
	return "" if draw_pile.is_empty() else draw_pile[0]


func peek(count: int) -> Array[String]:
	var out: Array[String] = []
	for i in mini(count, draw_pile.size()):
		out.append(draw_pile[i])
	return out
