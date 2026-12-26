# Card Autobattler

A roguelike deck-building autobattler prototype in Godot 4.4 (GDScript, Compatibility renderer).

The player drafts unit cards Slay the Spire–style (pick 1 of 3 at the start of a run and after each win) and collects relics, bonuses that last the whole run. In battle, each deck is shuffled again and again and cards deploy automatically as energy regenerates, until one side's camp falls. Units then fight on their own according to their targeting rule and temperament. The player makes no decisions during battle; all decisions happen between fights.

## Running

Godot is on PATH as `godot` (`C:\Work\godot\godot.exe`).

```powershell
godot --path .                      # play
godot --path . --editor             # open editor
godot --headless --path . --import  # rebuild class cache after adding a class_name script or an asset
```

The game opens fullscreen, and Esc quits it (with the deck viewer open, Esc closes the viewer first). Runs with `--screenshot` use a 1280x720 window instead.

Debug args go after a bare `--`: `--run-seed=N`, `--debug-deck=id,id`, `--debug-relics=id,id`, `--tower=1|0` (an energy tower in every battle, or in none), `--encounter=deck` (starts the run right before that battle, for example `ashwing`), `--gold=N`, `--steps=N` (starts N stops into the map), `--shop=kind` and `--event=id` (for those screens), `--combo=id` and `--trial=battle` and `--trial-deck=combo|no_key|rival` (what the testing ground starts with; `--screen=battle` then fights it), `--screen=start|trial|relic|run|battle|draft|dismiss|shop|event|deck|end`, `--hover=x,y` (puts the mouse there), `--touch=1` (touch controls, with the mouse as the finger), `--screenshot=path.png` (saves a frame and quits; `--screenshot-at=<seconds>` says when, in sim seconds for battles, and `--screenshot-on=hurled|dragged|snatch|...` then waits for that flight or effect).

### Branch Player

`tools/branch_player` is a small app of its own that lists `main` and the unmerged branches and plays any of them with one click. It looks for new branches and commits every few seconds and stays in the tray when its window is closed. It plays the latest commit of a branch from a copy in `build/branches`, so it never changes what is checked out here.

It runs from a copy in `build`, which stays put when branches are switched. Install or update that copy with the commands below, then double-click `build/branch_player/Branch Player.cmd`. Quit it from the tray before updating.

```powershell
git archive -o build/player.zip main tools/branch_player
tar -xf build/player.zip --strip-components=1 -C build
```

### On an Android phone

```powershell
godot --headless --path . --export-debug "Android"   # writes build/card-autobattler.apk
```

Copy the .apk to the phone and open it there, or with the phone plugged in and USB debugging on, run `adb install -r build/card-autobattler.apk`. Create the `build` folder first. The export needs Godot's 4.4 Android export templates, plus the Java and Android SDK paths under Editor Settings > Export > Android. Android Studio brings both: its `jbr` folder and `%LOCALAPPDATA%\Android\Sdk`. Updates only install over an app signed with the same debug keystore.

### Touch controls

`util/touch.gd` decides whether the game is played with fingers. With touch, a tap on a unit, relic or card opens its details until the next tap. Cards and relics on offer are picked with a tap, and holding a card shows its details instead. The deck scrolls with a swipe, battles get a deck button, and Android's back button closes the deck or asks before leaving. A control whose tap does something needs `tap_picks()` returning true for its details to wait for a hold. Check it all with:

```powershell
godot --headless --path . --script res://tools/touch_check.gd -- --touch=1 --run-seed=1 --tower=1 --debug-relics=<any relic id>
```

Leave out `--headless` to also check that the longest cards fit in the shop. In a window the two checks for the hints on the map fail, because the game reads the real mouse there.

## Layout

| Path | Contents |
|---|---|
| `data/units.json` | All content: units, decks, encounters, run settings |
| `data/factions.json` | The five factions: name, icon, color and motto. `factions.gd` reads them |
| `data/relics.json` | Relics: name, icon, text and effect numbers |
| `data/shops.json` | Gold from battles, prices, and what each kind of shop stocks |
| `data/map.json` | What each column of the map holds, and how often each kind of shop is on it |
| `data/events.json` | Events on the map: text, choices and their effects |
| `sim/` | Pure logic, no rendering: `battle_sim.gd` (deterministic battle), `unit_states.gd` (charging, burning, drunk and the other states, and puddles), `energy_tower.gd` (who holds the tower), `run_map.gd` (draws the map of a run), `run_state.gd` (HP, the way through the map, deck, relics, offers), `event.gd` (what the choices of an event do), `shop.gd` (one shop visit: stock, prices, buying), `card_text.gd` (rules text generated from data) |
| `view/` | Battlefield drawing: `battle_view.gd` (steps the sim, hit-stop), `battlefield.gd` (scenery), `piece.gdshader` (paint, frost, poison and ash on the pieces), `ground_view.gd` (tunnels, mounds and puddles), `burst.gd` (shader effects: explosions, waves, wards, ripples in the paper), `table_life.gd` (candles, and coins and dice that jump), `map_marks.gd` (crosses, burns and cracks that stay on the map), `table_layer.gd` (paints those into a texture only when they change), `boss_entrance.gd`, `battle_mood.gd` (weather and light per battle, by its name), `map_light.gd` (light that effects throw on the map), `tower_view.gd` (the energy tower), `unit_radii.gd` (rings for ranges and zones), `battle_fx.gd` (swings, particles, damage numbers), `unit_view.gd`, `state_look.gd` (flames, ice, tar and mugs on units in a state), `name_tag.gd` (a name as its unit arrives; bosses keep theirs), `unit_shape.gd`, `icon_library.gd`, `palette.gd` |
| `ui/` | Screens and widgets built in code: run screen (`route_map.gd` draws the map, `stop_preview.gd` the strip under it), event, draft, relic pick, shop, deck viewer (D key), end screen, battle HUD, card widget. `hover_info.gd` shows details (`info_panel.gd`) for whatever is under the mouse: a control takes part by having `hover_key()` and `hover_panel()`. `card_deal.gd` deals, flips and seals cards on offer. `card_surface.gd` (paper grain, gold leaf, light under the mouse), `ink_print.gd` (faction mark) and `card_burn.gd` (dismissed cards) are the card shaders. `ui_kit.gd` holds the shared look: fonts, buttons, parchment and the war table backdrop |
| `game/game.gd` | Screen flow: starting card pick → map → a stop on it (battle → draft → relic → dismissal, or shop, or event → its picks) → map … → end |
| `tools/` | Headless balance tools (see below) |
| `assets/icons/` | SVGs from game-icons.net (CC BY 3.0, see `CREDITS.md`) |
| `assets/fonts/` | Alegreya SC (headings) and Alegreya Sans (text), both under the SIL Open Font License |

## Art rules

- **No AI-generated art.** Nothing in the game may come from an image generator: no generated pictures, icons, textures or backgrounds.
- **Allowed:** art drawn by code, such as shaders, `_draw()` shapes and particles, also when an AI assistant writes that code. This is how the cards, banners, map and battle effects are made.
- **Allowed:** art made by people, with a license that lets us use it. List it with its author, as in `assets/icons/CREDITS.md`.
- **Icons come from [game-icons.net](https://game-icons.net)**, so that they share one style. Don't draw them in code. Take the SVG from the [game-icons repository](https://github.com/game-icons/icons), remove its black background and add its author to `CREDITS.md`.

## Core rules

- **Battle (prototype):** both decks are shuffled and played over and over; only bosses come once. Each side has a camp along its edge of the field that never heals, and the side whose camp falls loses. Units with nobody near walk straight at the enemy's camp. At half health a camp sounds its alarm once: attackers are thrown back and its side gains energy. The line between the armies follows their foremost fighters. Late in the battle the camp with less ground in front of it burns, faster and faster. At the time limit the healthier camp wins, and a tie goes to the enemy. Losing costs more run HP the better the enemy's camp still stands. A side has a limit on units on the field: cards wait for room, and summons that find none don't come. All numbers are in `units.json` under `siege`. The sim still plays the old rules when it gets no siege, for `--rules=old` in `tools/siege_check.gd`.
- **Run:** starts with a pick of 1 from 3 cards, added to the starter deck (it cannot be skipped), then leads over a map to the boss. Some wins also bring a card, a pick of 3 by rarity weight with rare pity, all from the fight's theme (`loot`). A floor's `card_chance` sets how often, rolled from the run's seed, and the map shows it beforehand. An elite's cards are uncommon or better, as far as the theme has them. The card can be skipped. Beating an elite also lets the player dismiss a card. Losing to the boss ends the run.
- **Map:** ten columns of up to three stops, drawn from the run's seed, with roads that never cross. Each step goes to a stop in the next column that a road leads to. A stop is a battle, an elite, a shop, an event or the boss, and all of them are visible from the start. `floors` in the JSON holds the pools of encounters, from easy to hard, that the battles are drawn from.
- **Events:** a short text and a choice with a trade-off: gold, HP, weak cards that fatten the deck, a gamble, or an ambush for a bigger reward. No event makes a clean deck cheap: dismissing a unit always costs something.
- **Weak cards:** Refugee, Deserter, Restless Bones and Toad only come from events. They have no rarity, so nothing else offers them.
- **Gold and shops:** every battle pays gold, elites more and losses only a little. Shops are stops on the map. Some sell a bit of everything, others only one faction, ranged units, units that summon, only better cards, or only relics. A shop rerolls the whole stock for a price that rises within the visit, and dismisses cards for a price that rises over the run.
- **Factions:** every card is neutral, in one faction, or a bridge between two. The design, the card list and ideas for new cards are in [docs/factions.md](docs/factions.md).
- **Relics:** a run starts without any. Beating an elite always gives one random relic. A floor's `relic_chance` sets how often its battles give one, rolled from the run's seed, and the map marks it beforehand. All other relics come from shops and events. Cursed relics have a drawback too, and only events that ask for them offer them. Free relics can't be skipped and never repeat within a run.
- **Energy tower:** some battles have one in the middle of the field, and the map marks them beforehand. The side with more fighters in its ring takes it, gets energy at once and then keeps getting it until the other side takes it. Melee fighters walk to a tower their side doesn't hold when no enemy is near; archers, bosses and back row hunters ignore it. Its numbers are in `units.json` under `energy_tower`, and `run.tower_chance` sets how often it appears, rolled per battle from the run's seed.
- **Determinism:** the same defs, decks and seed always produce the same battle. Keep all randomness on the sim's `rng`, and never let the view write sim state.

## Unit data fields

`units.json` → `units.<id>`:

- **Stats:** `cost`, `hp`, `damage` or `heal`, `attack_cooldown`, `range` (gap between edges; under 40 counts as melee), `speed`, `aggro`.
- **Behavior:** `targeting` is one of `nearest`, `weakest`, `strongest`, `backline`, `crowd`. Melee units always use `nearest`: with anything else they wander around. Only units that shoot pick their targets. `temperament` is one of `aggressive`, `scared` (with `flee_radius`; stops running a quarter of the field in from its own side and fights there), `berserker`, `turret`.
- **Abilities:**
  - Attacks: `projectile` (`arrow`, `spear`, `bomb`, `bolt`, `frost`, `poison`), `splash`, `lifesteal`, `charge` (after a run-up the unit is Charging), `on_hit.slow` / `on_hit.poison`, `on_kill.grow` / `on_kill.raise`.
  - Defense: `shield_wall` (less damage per nearby ally), `taunt` (radius in which enemies must attack it).
  - Deploy and death: `deploy_at: front`, `on_deploy.summon` / `.double_next` (next card deploys twice) / `.avenge` (grows per unit lost), `on_death.explode` / `.summon` / `.bless`, `raise_fallen` (summons when one of your cards dies; summoned units don't count).
  - Over time: `spawner`, `energy` (extra energy while alive), `pulse` with `fear` or `shield`.
  - Support: `aura` (`damage_bonus`, `fearless`, and `faction` to cover only that faction), `keywords` (`opener` / `reserve`).
  - Combo cards: `volatile` (your units explode when they die), `contagion` (your poison is `power` times as strong and also gets on everyone in `radius` of the target), `double_cheap` (your cards up to this cost deploy twice, the second with `double_health` of its HP), `rampage` (every enemy death makes your army attack faster), `shatter` (damage factor against chilled enemies; frozen ones are smashed), `pulse` with `sacrifice` (kills a cheap ally for energy), `aura` with `twin` (ranged allies shoot twice), `haste` and `crew` (faster attacks and building, more builds) or `reflect` (blocked damage goes back) and `pulse` with `devour` (eats an ally of that kind and grows).
  - Enemy tricks: `armor` (less damage from every hit, not from poison), `self_destruct` (dies when it reaches an enemy, for `on_death.explode`), `on_hit.steal` (the first hit takes energy), `hatch` (turns into another unit after `time`; eggs and bone piles), `raise_foes` (raises enemies that die), `targeting: crowd`, and `pulse` with `hex` (toad), `drum` (lasting damage for the whole side) or `mirror` (copies the priciest enemy). `first` in a pulse is the wait before it first goes off.
  - Ways past a front line: `raider` (rides around the fight to the enemy's camp, stopping only for a taunt and for unprotected shooters), `flanker` (rides around the fight to a ranged unit and stays on it, and multiplies its damage to ranged units), `shadowstep` (the first time an enemy fighter is in its face, it teleports behind the nearest ranged unit), `leap` (jumps over an enemy that blocks the way to its target, up to `distance`, then waits `cooldown` seconds).
  - Signature moves: `hurl` (every `interval` seconds picks up an ally of cost 2 or less within `reach` and throws it at the back line; whoever explodes on death does so on landing), `hook` (drags the nearest ranged enemy within `range` into its own army and dazes it for `stun` seconds), `snatch` (turns into every unit it kills, at `health` of its HP or its own if that is more, but never into bosses, turrets or decoys), `ram` (rolls straight at the camp and throws whoever it touches aside; turrets and bosses stop it), `tunnel` (digs under the fight, and the next `uses` melee cards follow), `chain` (its attack jumps to up to `jumps` enemies, each within `radius` of the last), `rocket` (flies into the biggest crowd and goes on as `pilot`), `bulwark` (plants a shield that stops shots along `width`), `puppets` (an enemy changes sides for `time` seconds; `home_side` stays), `copies` (`count` glass copies of the priciest ally, `fake` in the sim: half damage, broken by any hit, and not counted by anything that counts the dead), `bones` (picks up `remains` and grows, and turns into `giant` with `giant_at` of them), `stampede` (walks over enemies up to radius `small`, and at `panic_at` of its HP over its own army, unless an aura keeps it `fearless`), `rescue` (every `interval` seconds pulls a card within `range` out of the fight at the moment it would die and heals it by `patch` of its HP; cards with `on_death` are left to die), `fired` (its camp shoots the card over the front line into the biggest crowd, and what it summons comes out where it lands), and `legs` in an aura (turrets near it walk from then on, `legs` in the sim, and can be pushed and thrown). A unit that is thrown, dragged or held is in flight (`air_kind` in `sim_unit.gd`), so only shots can hit it, and they deal 50% more (nothing can hit whoever is held, dragged, rescued or underground). Bosses and turrets without legs are never moved.
- **States:** a unit can be `charging`, `airborne`, `down`, `burning`, `tarred`, `drunk`, `giant`, `chilled` or `frozen`. `ALL` in `sim/unit_states.gd` holds their names and hover texts, and any card can cause, use or counter any of them:
  - Causing: `lob` (every `interval` seconds throws a barrel into the biggest crowd: `gives` a state and leaves a `puddle`), `feed` (turns a small melee ally into a giant for `time` seconds), `states` in `hurl` and `rocket` (seconds per state for whoever is hit), `on_hit.slow` (chills; the fourth hit freezes), `breath` (sets alight).
  - Using: `versus` (damage factor per state of the target), `shatter`.
  - Countering: `brace` (stops a charging unit dead for this many times the damage), `immune` (a list of states).
  - Puddles: `on_death.puddle` or a `lob` leave `tar`, `poison`, `fire` or `ice` on the ground, for both sides. Fire lights tar and thaws ice.
  - Whoever is pushed far enough tumbles and knocks over everyone it hits, friend or foe.
  - A `rescue` ends every state, but nobody is pulled out of a block of ice, and a cleric who is down, frozen or on fire can't save anyone. A turret without legs can burn or freeze where it stands but never falls, grows or panics; on legs it does all of that. `fired` cards are airborne on the way and knock down whoever they land on (`states`).
  - After being knocked down, burning or frozen, a unit is safe from that state for a few seconds, and fire is only passed on twice. Bosses can't be knocked down, frozen or turned into giants, and burn half as long.
  - Crowd cutters: `sweep` (every blow hits all enemies within `angle` degrees at full damage, with an optional `knockback`).
  - Bosses: `boss` (immune to fear, pushing, hexes and mirrors), `breath` (a cone after a `windup`), and `phases`, a list that starts at HP share `below` and does one of `summon`, `ward` (untouchable until the summoned guards die) or `fly` (lands on the farthest enemy). `shout` is the text shown.
- **Meta:** `factions` (none for neutral, two for a bridge card), `rarity` (only cards with a rarity can be drafted), `unused` (set aside: `true` keeps a card, relic or testing ground combo in the data and working, but the game never offers it; delete the word to bring it back), `token` (summons only), `plural`.
- **Look:** `shape` (shows role), `icon` (file name in `assets/icons`), `glyph` (fallback letter), `accent`, `scale`.

Card text is generated from these fields, so adding a mechanic means updating both `battle_sim.gd` and `card_text.gd`. A card shows only the names of its keywords (such as "Armor 4"), and hovering, tapping or holding it explains them; `CardText.rules()` holds both. If it has a radius, add its ring in `unit_radii.gd` too: `zones` for ones that always show (or, with `flash`, only when they go off), `_draw_details` for ones that show on hover. Stat symbols are listed in `ui/stat_line.gd`.

## Run data fields

`units.json` → `run` has `start_hp`, `start_deck`, `tower_chance`, `health` (a factor on the HP of every unit but bosses, applied on loading, so cards show the result) and optionally `field_cards`: how many random cards of the deck are drawn for each battle. Without it, or at 0, the whole deck fights.

Energy comes in at `siege.energy_rate` points per second, so that a deck comes around a few times in a battle. Weak cards cost tempo every time around.

## Encounter data fields

`units.json` → `floors[]` has `kind` (`normal`, `elite`, `boss`), `might` (optional, extra HP and damage for its enemies as a share: 0.1 is 10% more), `relic_chance` and `card_chance` (optional) and `encounters`. Each encounter has a `name`, a `deck`, a `hint` for the player, a `loot` theme (not for bosses), and optionally `leader` (the unit shown on the map, by default the priciest), `regen`, `effects` (the same keys as relic effects, for the enemy side) and `copies` (also fields that many of the player's most expensive cards).

`units.json` → `loot.<theme>` has the `name` shown to the player and lists its cards by `factions`, by `cards`, or both. Give a theme at least four cards, since the Recruiter's Ledger shows that many.

## Shop data fields

`shops.json` holds `gold` (paid per battle kind, plus `start` and `loss`), `prices` and `kinds`. `map.json` puts them on the map:

- `name`, `icon` and `about`: the title, and what the map shows.
- `slots`: one entry per card, `faction` (the deck's strongest), `flexible` (neutral or a bridge), `wild` (any faction) or `any` (neutral ones too).
- `weights`: how often each rarity shows up. A rarity left out is never sold.
- `relics`: how many relics it sells.
- `factions` (optional): sells only cards of these factions.
- `theme` (optional): `ranged` or `summons`. Other themes go in `_stocks()` in `sim/shop.gd`.

## Map and event data fields

`map.json` → `columns[]` has `stops`, a list of `battle`, `elite`, `shop`, `event` or `boss` in any order, and `tier`, the index in `floors` that its battles come from. `shops` says how many of each kind go into the bag that shops are drawn from, so none repeats before the others have been on the map. `fork_chance` sets how often a stop has two roads out.

`events.json` → `<id>` has `name`, `icon`, `about` (for the map), `text` and `choices`. A choice has a `title`, a `text` that fills in numbers from `{key}`, and an `effect`, described at the top of `sim/event.gd`. Give every event a choice that an army without gold can make. A choice left to chance needs `win_text` and `lose_text`, and one that takes a unit can have a `pick_title` and `pick_text`. A `fight` has the encounter fields plus `decks` (one for the first half of the map, one for the second), `pay` (gold), and optionally `relic`, `card` and `min_rarity`.

## Relic data fields

`relics.json` → `relics.<id>`: `name`, `icon`, `accent` (icon color), `text`, `effect`, and `cursed` for one that only events offer.

- `effect` holds numbers under keys that no other relic uses. A relic can also name a faction there (`"fang_faction": "warband"`), which the sim checks with `SideState.relic_covers("key", def)`. A run merges them into one dictionary (`RunState.relic_effects`). Battle effects are read in `battle_sim.gd` through `SideState.relic("key")`, which is 0 without the relic; card reward effects are read in `run_state.gd`.
- `text` fills in effect numbers from `{key}`, or `{key_pct}` for a share shown as a percentage.
- Call `state.note_relic("key")` when an effect goes off, and its icon flashes in battle.
- The sim takes effects for either side, so enemies could carry relics too.

## Testing ground

The first card pick has a "Testing ground" button. There you pick a ready-made combo deck and a battle, watch the fight and see which units did the damage. Each combo can be compared with the same deck without its key card, and with a plain rival: as many cards, as much energy and as many relics, but no synergy (`sim/trial.gd`). Every fight brings another rival. Combos, test battles and the late battles on offer are in `data/combos.json`; every combo joins the starter deck. Esc leaves a test fight.

`--mode=combos` of the build lab fights the same battles many times: `godot --headless --path . --script res://tools/build_lab.gd -- --mode=combos --games=6 --only=rampage --decks=combo,rival`. A combo works when it wins clearly more late fights than its rival.

## Balance tools

`tools/build_lab.gd` compares whole decks, single cards or relics against a set of battles; the builds it knows are in `tools/builds.json` and its options are at the top of the script. Split it over processes with `--part=0/8`.

`tools/siege_check.gd` checks the battle rules: whether a lean deck beats the same deck with weak cards added, how long battles last and how often the side with less ground comes back. Its options are at the top of the script.

`tools/tricks_check.gd` fights with the units that throw, hook and steal bodies, counts how often each move goes off and checks its rules. Run its combos side by side with `--only=`. `tools/states_check.gd` does the same for unit states, and checks that nobody is helpless for long.

`tools/shop_check.gd` checks the shop's rules and `tools/map_check.gd` the map and its events, each in a few seconds. `tools/play_check.gd` plays 12 runs through the real screens, with made-up battle results. Run them like this: `godot --headless --path . --script res://tools/shop_check.gd`.

```powershell
godot --headless --path . --script res://tools/sim_runner.gd -- --games=200 --enemy=orc_warband --player-cards=ballista --set="archer.range=150"
godot --headless --path . --script res://tools/run_sim.gd -- --runs=80              # whole runs with skip/random/rarity/focus drafting bots, random relics; --relics=none or --relics=id,id; --from=N to split a batch over processes
godot --headless --path . --script res://tools/trace.gd -- --seed=7 --enemy=orc_scouts   # one battle timeline
```

Current targets, from before relics were added (check them with `--relics=none`):

- The starter deck beats floor 1 about 70% of the time.
- Drafting must matter: the skip bot should clearly lose to the random bot, which should lose to the rarity bot.
- A well-drafted deck should beat the boss about 45% of the time.
- In the "starter deck plus one card vs `orc_warband`" test (baseline about 8%), commons should land around 12–15%, uncommons 15–22%, and rares 20–30%.

`sim_runner` and `trace` take `--tower=1` for a battle with the energy tower, and `run_sim` takes `--tower-chance=0` (or any other share).

## Gotchas

- When building UI in code, use `set_anchors_and_offsets_preset`. Plain `set_anchors_preset` on a node already in the tree keeps its size at zero.
- GDScript: `var x := dict["k"]` fails to infer a type, so write `var x: T = ...`. Assigning an untyped `Array` to an `Array[T]` variable errors at runtime.
- The deck viewer pauses the tree; its CanvasLayer uses `PROCESS_MODE_ALWAYS`.

## Git workflow

`main` is the version that works. Simple changes go straight into it. Bigger ones get their own branch, so they can be tried first, and are then merged into `main` locally. There are no pull requests for now.

```powershell
git switch -c feature/damage-numbers main   # a branch for a bigger change
git add -A; git commit -m "Add floating damage numbers"
git switch main; git merge feature/damage-numbers
git push                                    # back up main to GitHub
```

- Branch names: `feature/` for new things, `fix/` for bugs, `balance/` for changes to card numbers, `docs/` for text.
- Commit the `.uid` and `.import` files that Godot makes. `.godot/` is a local cache and is ignored.

## Status and next ideas

Working: the battle sim, 43 draftable cards, 5 tokens, 17 encounters including 4 bosses, the run loop, drafting, 17 relics, the deck viewer, icon art, and battle effects (particles, damage numbers, hit-stop).

Next candidates:

- Battle effects: deploy slide-in.
- New faction cards, see [docs/factions.md](docs/factions.md).
- New card themes:
  - Deploy order and energy: Quartermaster, Scout, Trumpeter.
  - Fear: Drummer, Skirmisher.
  - Snowballing: Mercenary.
- Run features: a pre-battle peek at the first cards, card upgrades, and an in-game credits screen.
