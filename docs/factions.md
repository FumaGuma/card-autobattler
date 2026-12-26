# Factions and focused drafts

Goal: rewards show cards from many factions, and a player who wants to focus on one strategy still can. Changing course mid-run should be possible too.

## The five factions

| Faction | Idea | Main home of | Second home of | Missing on purpose |
|---|---|---|---|---|
| **Undead** | Death is a resource | Swarm | Casters, returning fallen cards to the queue | Burst damage |
| **Kingdom** | Hold formation | Card order, shields and banners | Swarm (militia), plain archers | Reach: no premium archers, weak to divers |
| **Warband** | Speed and momentum | Energy, big monsters, the mighty archers | Snowballing from kills | A real wall |
| **Workshop** | Build and defend | Area damage, turrets | Slow energy generators, big siege machines | Speed |
| **Coven** | Wear them down | Casters, poison, slow, fear, curses | Area damage | A strong front line |

Rules for new cards:

- No faction gets both the best version of a strategy and the best answer to that strategy's weakness. This is why the premium archers live in Warband and the shield walls in Kingdom.
- **Neutral** cards are simple and fit any deck.
- **Bridge** cards belong to two factions and count for both. They are the doors for changing course, so keep them few and good in either deck.
- Strong payoffs should ask for about 4 cards of a faction. A focused deck has about 6 by the boss.

## Where the current cards belong

| Group | Common | Uncommon | Rare |
|---|---|---|---|
| Undead | Grave Digger | Bone Rattler | Necromancer, Vampire Lord, Gravelord, Bone Colossus |
| Kingdom | Militia Band, Phalanx | Tower Shield, Rearguard Captain | Banner Bearer, Herald, Oathkeeper |
| Warband | | Berserker, Packmaster, Plunderer, Cavalry, Outrider, Fire Breather | Warchief, Ogre Hurler, War Elephant |
| Workshop | | Bombardier, Engineer, Tunneler, Tar Slinger | Ballista, Demolitionist, Overseer |
| Coven | Poisoner | Frost Mage, Frost Reaper | Coven Mother, Body Snatcher, Storm Witch, Puppeteer, Mirror Witch, Mushroom Cook |
| Neutral | Swordsman, Archer, Pikeman | Veteran, Cleric | |

Set aside for now, with `"unused": true` in the data: Shieldbearer, Hunter, Spotter, Shield Priest, Lich and Ringleader.

| Bridge | Factions | Why |
|---|---|---|
| Martyr | Kingdom, Undead | Blesses the line by dying |
| Blood Priest | Kingdom, Undead | Turns cheap units into energy |
| Squire | Kingdom, Warband | Grows with every kill |
| Plague Zombie | Undead, Workshop | A walking bomb |
| Dread Knight | Undead, Coven | Fear |
| Reaper | Undead, Warband | Cuts through crowds. Orc armies field it too |
| Scarecrow | Workshop, Coven | Buys time for turrets and casters |
| Rocket Goblin | Warband, Workshop | Flies into a crowd, then fights on foot |
| Battering Ram | Warband, Workshop | Rolls through the line to the camp |
| Hookman | Kingdom, Workshop | Drags archers into the line, or in front of the turrets |
| Shadow Blade | Coven, Warband | Teleports past the front line to hunt archers |
| Brewer | Kingdom, Coven | Beer for the front line, and trouble for everyone near it |

Every pair of factions has a bridge now.

The Archer is neutral because the starter deck has two of them. It still serves as Kingdom's plain archer.

"Undead" used to be a separate tag. It is now simply the faction, so Bone Rattler also boosts Grave Digger, Martyr and other cards with the Undead band.

## How rewards work

- **First pick:** three cards from three different factions.
- **Every later pick:** three offers, each labeled with its reason.
  1. **For your faction:** from the faction with the most cards added during the run. Starter cards don't count. On a tie, the faction picked last leads, so the offers follow a change of plan.
  2. **Flexible:** a neutral or bridge card.
  3. **Wild card:** a card from any faction.
- **After an elite:** dismiss one card from the deck, or keep them all.
- Rarity is rolled first, as before. If a faction has no card left of that rarity, another rarity that fits takes its place. Recruiter's Ledger adds a second wild card.

The rules are in `sim/run_state.gd`. In a check of 3000 runs, a player who sticks with the faction of their first card was offered it in 97% of later picks, against 57% when all three offers are random.

## Ideas for new cards (not built)

Warband, Workshop and Coven come first, since they have the fewest cards or no commons.

**Warband**
- **Raider** (common): fast, and gives 1 energy for each kill.
- **Outrider** (common): a mounted skirmisher who shoots on the move.
- **Hill Giant** (rare, cost 8): enormous, and costs 1 less for every enemy your army has killed.
- **Great Bow** (rare): the mighty archer. Every kill makes its next shot pierce further.
- *Payoff:* **Warchief**: with 4 Warband cards, each kill speeds up the whole army for a moment.

**Workshop**
- **Sapper** (common): plants a mine at the front, then fights.
- **Windmill** (common): a building that gives energy slowly, but more the longer it stands.
- **Catapult** (uncommon): slow, very long range, large splash.
- **Siege Golem** (rare, cost 7): a walking wall that throws boulders.
- *Payoff:* **Master Builder**: with 4 Workshop cards, turrets and buildings deploy with a second barrel.

**Coven**
- **Hexer** (common): cursed enemies take more damage from everything.
- **Crow Swarm** (common): weak flock that spreads fear when it lands.
- **Plague Doctor** (uncommon): poison jumps to a neighbor when its victim dies.
- *Payoff:* **Coven Mother**: with 4 Coven cards, poisoned enemies take double damage.

**Undead and Kingdom**
- **Gravekeeper** (Undead, uncommon): the first card you lose each battle returns to the queue.
- **Quartermaster** (Kingdom, uncommon): your next two cards cost 1 less.
- **Standard Guard** (Kingdom, common): deploys right after your most expensive card.

**New bridges**
- **Ghoul Pack** (Undead, Warband): grows by eating the fallen of both sides.
- **Goblin Tinker** (Warband, Workshop): straps rockets to the next card you deploy, so it charges in.
- **Runesmith** (Kingdom, Workshop): shields turrets and shield walls alike.

## Later

- Rerolling an offer. A version that cost 2 HP was taken out, because the role of health in a run is still open.
- A branching map could show which faction a battle rewards, so the path itself becomes a way to focus.
- Relics for Undead, Kingdom and Workshop, and one for having many different factions. Warband has Vampire Fang and Coven has the Witching Moon.
