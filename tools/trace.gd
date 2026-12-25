extends SceneTree
## Prints a timeline of one battle for debugging behaviors.
## Usage: godot --headless --path . --script res://tools/trace.gd -- --seed=7 --every=40 --enemy=orc_scouts --player-cards=cleric --tower=1


func _init() -> void:
	var args := Args.parse()
	var data := GameData.load_data()
	var player_deck: Array = data["decks"][args.get("player", "player_starter")].duplicate()
	for id in String(args.get("player-cards", "")).split(",", false):
		player_deck.append(id)
	var sim := BattleSim.new()
	sim.setup(data["units"], player_deck, data["decks"][args.get("enemy", "orc_scouts")], int(args.get("seed", "7")), 1.0, 1.0, {}, {}, data["energy_tower"] if args.get("tower", "0") == "1" else {}, data["siege"])
	var every := int(args.get("every", "40"))
	while not sim.is_finished():
		sim.step()
		if sim.tick % every == 0:
			_print_state(sim)
	print("winner=%d at %.1fs" % [sim.winner, sim.elapsed()])
	quit()


func _print_state(sim: BattleSim) -> void:
	print("t=%.1fs  energy=%.1f/%.1f  cards=%d/%d" % [sim.elapsed(), sim.sides[0].energy, sim.sides[1].energy, sim.sides[0].draw_pile.size(), sim.sides[1].draw_pile.size()])
	print("   camps=%d/%d  front=%d" % [sim.camps[0].hp, sim.camps[1].hp, sim.front_x])
	if sim.tower:
		print("   tower owner=%d control=%.2f" % [sim.tower.owner, sim.tower.control])
	for u in sim.units:
		if not u.is_alive():
			continue
		var target := "-"
		if u.target:
			target = "%s#%d" % [u.target.def_id, u.target.uid]
		print("   %s#%d side=%d pos=(%d,%d) hp=%d state=%s target=%s" % [
			u.def_id, u.uid, u.side, int(u.pos.x), int(u.pos.y), int(u.hp), SimUnit.State.keys()[u.state], target])
