class_name RunState
extends RefCounted
## Roguelike run progress: deck, relics, HP, floor and rewards. No UI, so tools can drive whole runs headless.

const RARITY_ORDER := ["common", "uncommon", "rare"]
const RARITY_WEIGHTS := {"common": 60.0, "uncommon": 30.0, "rare": 10.0}
const RARE_PITY_STEP := 5.0
const OFFER_SIZE := 3
const RELIC_OFFER_SIZE := 3
const SKIP_HEAL := 5
const DRAW_DAMAGE := 3

var data: Dictionary = {}
var rng := RandomNumberGenerator.new()
var seed_value := 0
var deck: Array[String] = []
var relics: Array[String] = []
## True while a relic pick is waiting: at the start of a run and after winning an encounter marked "relic".
var relic_due := false
var hp := 0
var max_hp := 0
var floor_index := 0
var defeated := false
## Damage taken in the most recent battle, 0 after a win.
var last_damage := 0
var _rare_pity := 0.0
var _reward_min_rarity := "common"


func start(p_data: Dictionary, p_seed: int) -> void:
	data = p_data
	seed_value = p_seed
	rng.seed = p_seed
	var config: Dictionary = data["run"]
	max_hp = int(config["start_hp"])
	hp = max_hp
	for id in data["decks"][config["start_deck"]]:
		deck.append(String(id))
	relic_due = true


func encounters() -> Array:
	return data["encounters"]


func floor_count() -> int:
	return encounters().size()


func current_encounter() -> Dictionary:
	return encounters()[floor_index]


func enemy_deck() -> Array:
	return data["decks"][current_encounter()["deck"]]


func enemy_regen() -> float:
	return float(current_encounter().get("regen", 1.0))


func battle_seed() -> int:
	return hash("%d:%d" % [seed_value, floor_index])


func is_finished() -> bool:
	return defeated or floor_index >= floor_count()


func is_victory() -> bool:
	return not defeated and floor_index >= floor_count()


func reward_min_rarity() -> String:
	return _reward_min_rarity


## Applies a battle outcome and advances the floor. Returns true when the player earned a card reward.
func resolve_battle(winner: int, enemy_value: int) -> bool:
	var kind: String = current_encounter().get("kind", "normal")
	var guards_relic: bool = current_encounter().get("relic", false)
	last_damage = 0
	if winner == BattleSim.Result.ENEMY:
		last_damage = maxi(1, enemy_value)
	elif winner == BattleSim.Result.DRAW:
		last_damage = DRAW_DAMAGE
	hp -= last_damage
	if hp <= 0:
		hp = 0
		defeated = true
	if kind == "boss" and winner != BattleSim.Result.PLAYER:
		defeated = true
	floor_index += 1
	_reward_min_rarity = "uncommon" if kind == "elite" else "common"
	var earned := winner == BattleSim.Result.PLAYER and not is_finished()
	relic_due = earned and guards_relic
	return earned


func make_offers() -> Array[String]:
	var offers: Array[String] = []
	var got_rare := false
	var effects := relic_effects()
	var sure_rare := effects.has("draft_size")
	for i in int(effects.get("draft_size", OFFER_SIZE)):
		var rarity := "rare" if sure_rare and i == 0 else _roll_rarity()
		var pool := _pool(rarity, offers)
		if pool.is_empty():
			pool = _pool("", offers)
		if pool.is_empty():
			break
		offers.append(pool[rng.randi_range(0, pool.size() - 1)])
		got_rare = got_rare or rarity == "rare"
	_rare_pity = 0.0 if got_rare else _rare_pity + RARE_PITY_STEP
	return offers


func take_card(id: String) -> void:
	for i in int(relic_effects().get("draft_copies", 1)):
		deck.append(id)


## Up to three relics the run doesn't have yet.
func make_relic_offers() -> Array[String]:
	var pool: Array[String] = []
	for id: String in data["relics"]:
		if not relics.has(id):
			pool.append(id)
	var offers: Array[String] = []
	while offers.size() < RELIC_OFFER_SIZE and not pool.is_empty():
		offers.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return offers


func take_relic(id: String) -> void:
	relics.append(id)
	relic_due = false


## The effects of every relic held, in one dictionary. Each relic uses effect keys of its own.
func relic_effects() -> Dictionary:
	return merge_effects(data["relics"], relics)


static func merge_effects(relic_defs: Dictionary, ids: Array) -> Dictionary:
	var effects := {}
	for id in ids:
		effects.merge(relic_defs[id]["effect"])
	return effects


func skip_reward() -> void:
	hp = mini(max_hp, hp + SKIP_HEAL)


func _roll_rarity() -> String:
	var weights := {}
	var total := 0.0
	for i in range(RARITY_ORDER.find(_reward_min_rarity), RARITY_ORDER.size()):
		var rarity: String = RARITY_ORDER[i]
		var weight: float = RARITY_WEIGHTS[rarity]
		if rarity == "rare":
			weight += _rare_pity
		weights[rarity] = weight
		total += weight
	var roll := rng.randf() * total
	for rarity: String in weights:
		roll -= weights[rarity]
		if roll <= 0.0:
			return rarity
	return RARITY_ORDER[-1]


## Draftable card ids of a rarity ("" = any rarity), excluding ones already offered.
func _pool(rarity: String, exclude: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id: String in data["units"]:
		var card_rarity: String = data["units"][id].get("rarity", "")
		if card_rarity.is_empty() or exclude.has(id):
			continue
		if rarity.is_empty() or card_rarity == rarity:
			out.append(id)
	return out
