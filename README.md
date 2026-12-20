# Dungeon & Run · The Saltglass Reach

Standalone Godot 4.8 prototype for Windows and Linux. [Design](GAME_DESIGN.md) · [Milestones](DESIGN_PASS.md) · [Art and prompts](docs/ART.md)

Start `build/BrineCells.x86_64` on Linux or `build/BrineCells.exe` on Windows. The builds are self-contained. To play from source, import `project.godot` in Godot 4.8 and press F5.

![Hearthwatch settlement](docs/hearthwatch.png)

## First trip

A new campaign starts with an empty roster. Click the Guild Hall or press **G** to see today’s recruits. The pool always has one adventurer of each class plus one extra, each with a name, race and rolled attributes. Select a recruit to inspect them, then click **Recruit**. Basic recruits are free. Each one takes the next empty place in the party. The Reach map and the party sheet stay closed until all four places are filled.

Any four classes can make a party, including repeats. Combat is built around a balanced group: the Warrior guards, the Rogue and Ranger break guard and hit groups, the Mage breaks guard and reaches the rear rank, and the Cleric heals. Four Warriors will feel the gaps.

Select a hired hero in the Guild Hall to rename them, move them in the marching order, or send them to the bench. Race, portrait, attribute set and three bonus points stay open until that hero’s first expedition. The roster holds eight adventurers. Benched heroes keep their health and can replace anyone in the party between trips. The recruit pool changes whenever a day passes. Press Enter or **Embark** to open the Reach map, then click a location or press its number. A dungeon opens a level picker: click a level or press 1–5. Esc backs out of the picker, then returns to Hearthwatch.

![Saltglass Reach routes](docs/reach-map.png)

![Choosing a level in the Brine Cells](docs/level-picker.png)

Every trip out of Hearthwatch is one outing into one location. A dungeon is a ladder of five levels, and each is its own outing: pick any level you have unlocked, and it is generated fresh every time. Level 1 starts unlocked. Completing a level’s objective unlocks the next one for good. There is no climbing back up and no resuming an unfinished level. Leaving before the objective is a retreat, and walking out after it costs nothing.

Locations open when a location with a path into them has been cleared once. A dungeon counts as cleared only after completing all five levels, including defeating the final boss. Opened locations stay open, so the map never closes behind you and you can revisit anything, in any order. Each location and each dungeon level has a **rating**. Dungeon levels are rated 1–5 by level number. A hero one level above a rating earns half XP there. A hero two or more levels above it refuses to go, and the party cannot set out. Under-levelled heroes may go anywhere that is open.

Chests, fights, objectives, bosses and arena wins pay again on every visit. Only unique rewards pay once per campaign: named relics, the Stranded Crew’s Ranger, the Salt Vault’s gems and the Guild’s building unlocks. Gold found on an outing shows as carried. A fallen party loses half of it, while retreating or returning keeps all of it. XP, relics, metal, gems and draughts are never lost. Ordinary monsters on generated levels have 20% more health and deal 20% more damage for each rating above 1 (provisional numbers).

### Brine Cells

Levels 1–4 are generated as rooms joined by short corridors: an entrance, a quiet room, the rooms on the required route, the objective rooms, optional side rooms, a gate and the stair chamber behind it. Level 1 has 6–7 rooms, growing to 9–10 on level 4, and levels 2 and up add a loop. Each level is a fixed named place with a signature room. Guard groups are posted in rooms, grow from pairs to larger groups on the way down, and the groups on the required route must be fought. Optional side rooms hold a treasure chest and a hidden cell: inspect loose masonry with F, then press F again to search. Reaching the stair and pressing F completes the level.

1. **The Drowned Lock** (flooded lock). Find the brass key in a guarded side room, face the north gate and press F.
2. **The Weigh House** (weighing hall). Find the brass key, or defeat the turnkey, who carries it.
3. **The Sluice Rows** (sluice channels). Turn both sluice wheels in opposite wings to open the gate, or find the brass key.
4. **The Deep Cells** (cell block). Defeat the turnkey, or turn both sluice wheels.
5. **Gaoler’s Vault**, the boss level. Watch the hammer. Guard during the wind-up. The sweep costs the Gaoler half its guard, so break the rest and hit it hard while it is staggered. Collect Breakwater automatically and press X to extract.

![In-engine Salt Gaoler](docs/gaoler.png)

![The Weigh House, level 2 of the Brine Cells](docs/weigh-house.png)

### Beacon Stair

The same room plan applies, climbing instead of descending. The gate is a shutter, opened with the shutter crank, by defeating the lamplighter, who carries the crank, or by pressing both pressure plates in opposite wings.

1. **Shutter Hall** (shutter hall). Find the shutter crank.
2. **The Lantern Walk** (lantern walk). Defeat the lamplighter or find the crank.
3. **The Oil Store** (oil store). Press both pressure plates, or defeat the lamplighter.
4. **The Lens Gallery** (lens gallery). Press both pressure plates, or find the crank.
5. **Twin Lights**, the boss level.

Watch for Wicklings behind the front rank. In Twin Lights, break the Wick Keeper’s guard before it lights the second beacon or two Skitters join the fight. Sunstring boosts bow and sling damage. Equip it on the party sheet and switch to a ranged set.

### Side stops

Clearing Brine Cells opens **Ore Barge** (eight repair metal, taken once, refilled after the party next completes a rated objective) and **Fog Buoy** (a dockside ambush for three draughts). Clearing Beacon Stair opens Fog Buoy and **Stranded Crew**, a shipwreck rescue where a Ranger joins the roster with 100 XP, or waits at the Guild Hall if the roster is full. Both fights begin immediately. Defeat the entire group to win the stop, then press X to return. Any of the three opens Pump House. Escape or defeat ends the outing, and the fight is generated fresh next time. The Ranger comes once per campaign. The fights pay their gold, XP and draughts on every win.

### The upper Reach

Each upper location is a single authored arena. Extract with X after completing each objective. Every one stays open on the map once unlocked.

1. **Pump House.** Follow the pipes to the junction. Stagger the Pumpwright before it finishes calling Skitters into the side passages. The reward is Gullhook.
2. **Glass Kiln or Salt Vault.** The elite Kiln has two Glassworkers. The survivor hits harder. Defeat both to claim Kilnheart (+8 damage). The safer Vault has a slow armored Warden. Break its guard for an opening. Its rewards are a Salt Prism and three gems.
3. **The Tide Bell.** Watch for the front-row sweep in the flooded belfry. At half health, the Bell Diver spends a turn calling Skitters. Defeat the Diver for the Tide Crown (+10 damage). Extract to complete the area.

![The Bell Diver in the flooded belfry](docs/tide-bell.png)

### Guild and upgrades

Press **G** between trips. XP and levels belong to each hero, and every level costs a flat 500 XP. A full clear of a level pays very roughly 200 to 250 XP per hero at the full rate, more than half of it from fights, so two or three clears earn a level. A level adds 10 health and 2 power, and offers three perks with one free reroll. Select a hero to spend a perk. Building access follows the milestones below.

| Milestone | Upgrade | Effect |
| --- | --- | --- |
| Level 1 of either dungeon | Training Grounds, 65 gold | Benched heroes gain half the active XP awards. |
| Pump House | Apothecary, 90 gold | Draughts restore 55 HP. |
| Glass Kiln or Salt Vault | Jeweler, 100 gold | Receive a gem. Spend one gem on a hero’s equipped relic to add two power once. |

![Guild Hall](docs/guild.png)

On the Reach map, press S to cycle automatic salvage. The default keeps all relics. Filters convert new drops up to power 4, up to power 6, or all drops into metal equal to their power. This includes boss drops. Stored and equipped relics stay intact. The Blacksmith spends metal first, repairing five wear per unit, then charges gold for any remainder.

## Contact and turns

Guard groups are posted in rooms, and the entrance and the room after it are quiet. Lone sentries and groups with a Wickling hold their posts. Other groups patrol the halls around theirs. Any of them pursues in real time once it notices the party, even if you stand still. A hostile creature on an adjacent cardinal tile starts combat. Every hero and monster rolls initiative once, from Dexterity or the monster’s quickness plus a d10, and everyone acts one at a time in that order each round. The strip at the top of the screen shows the order. If either side is surprised, everyone on that side loses round one. Reinforcements roll when they join. You can take as long as you like on each hero’s turn. When the last adjacent enemy falls, exploration resumes immediately. Watch for reinforcements.

The party only sees ahead. An amber arc and arrow in the middle of the view point at any foe standing beside or behind it, with its name. The mark turns orange and pulses faster while that foe acts or prepares something, and a red flare bursts from that side when its blow lands.

![Turn-based encounter in the Brine Cells](docs/combat.png)

Pick a foe in the world or on the turn strip, then choose an action from the bar at the bottom of the screen. The bar always belongs to the hero whose turn it is, and keys 1–4 match its four buttons: weapon attack, skill, two-turn cast, and Defend. Each button shows its cost and the damage it expects against the selected foe, based on what the bestiary knows. That hero gets one action, then the turn passes. Hover over buttons for details and over enemies for known traits. The party cards beside the bar show status, weapon sets and two consumable slots per hero.

Attacks take a moment to land. A swing winds up, connects, and leaves a beat before the next turn, and input waits while it plays. Monsters rear back before they lunge. A rested hero’s attack always lands, within 15% of the damage on its button, and one hit in ten is a critical for double. Short melee attacks require a front position and an adjacent target directly ahead. Change weapon sets for free once on each hero’s own turn. To swap positions, click the active hero’s portrait and a partner’s. The swap spends the active hero’s action and 10 stamina from each hero. The partner keeps their turn.

- **Monster groups** share one tile and fight in two ranks, as the party does. Crustguards and Skitters hold the front rank, two at most. Wicklings stand behind them, where melee cannot reach until the front rank is dead, and strike any hero from there. Bows, slings, bolts, Smite, Frost, Volley and Flare reach the rear rank. Each hero remembers their own target, and a melee hero’s turn never starts aimed at a monster they cannot reach. A Wickling left without a front rank rings its bell and calls two Skitters to stand in front of it.
- **Guard pips** sit under every monster’s health bar. Each hit breaks some: one for most weapons, two for an axe, mace or Lunge, three for Frost or Flare, four for Crush. Buttons show the amount as ◆ and say BREAK when the hit will finish the job. At zero the monster is **staggered**: it drops whatever it was preparing, loses its next turn, and takes every hit as a critical until it recovers with its guard restored. An exhausted swing breaks no guard.
- **Defend** reduces incoming damage and restores extra stamina until that hero’s next turn. Space ends the turn: it completes the active hero’s pending cast, or otherwise has them defend.
- **Guard** lets a Warrior intercept attacks until that Warrior’s next turn. **Frost** breaks three guard, the surest way to stop a monster that is preparing something. Enemy windups conceal the exact move.
- **Crush, Volley, Flare, and Grace** use two actions across two turns. While a cast is held, the bar offers only Release and Cancel. Cancelling returns half the cost and ends that hero’s turn. Being interrupted costs it all. Both preserve charges. Volley lands in full on its target, wherever Vera can see it, and splashes the rest of that group and the four neighboring tiles, including the party if in range. Check the orange preview on the minimap. Flare and Grace each have three uses per rest.
- **Mend and Grace** ask you to choose an ally. The bar turns into the four heroes. Click one, click a highlighted card, or press 1–4. Press Escape or the skill again to cancel. Mend cannot target an unhurt ally. Grace can be reserved for anyone conscious and asks again if that ally falls before it completes. Neither revives the fallen. Victory completes a pending Grace on its chosen ally.
- **The bestiary** fills in as you fight, and damage previews use what it has recorded. Use the arrow keys to browse.
- **Hazards** cost the active hero’s action. Face an enemy standing on a floor trap, or beneath the portcullis on levels 2 and 4, and press F.
- **Turning and fleeing** spend the active hero’s action. To flee you need a clear route. Failed attempts improve your odds. One smoke charge per rest guarantees success with a clear path. A successful escape buys three seconds of protection. Press X again in exploration to return home.
- **Injured.** Heroes who fall during a fight return with 1 HP if the party wins it. Recovery clears their venom. Each fall costs 10 maximum HP, up to 30 total, until the Infirmary treats the injury. Hover over the portrait or open the party sheet to see the penalty. Escape and defeat grant no recovery.
- **Stamina and mana** start every fight full. A weapon attack costs 2–5 and hits lightly. Skills cost 22–30 and two-turn casts 40, and they do the real damage. A hero gets back only about 5% a round, or about 25% on a round spent defending, so a fight is a budget: decide where the big hits go. Fatigue lowers the size of the bar.
- **Recovery** uses combat rounds for skills. Venom continues in real time. Victory clears cooldowns, refunds incomplete offensive casts, and completes pending heals. Escape preserves cooldowns for the next encounter.

## Consumable slots

Each hero starts with **Draught** and **Smoke** on their card. The party shares three draughts and one smoke charge at the start. Assignments do not add supplies. The upper-left counts show the remaining party stock.

- Click **Draught** to heal the card’s owner for up to 40 HP, or 55 after the Apothecary upgrade. Press **P** to help the most wounded conscious hero instead.
- Click **Smoke** during combat to escape through an open path. Rest at the Inn to replenish smoke.
- Press **I** outside combat, select a hero, then click either slot to cycle through Draught, Smoke and Empty. Every hero, benched or not, remembers their own assignments.

During combat only the active hero can spend a slot. Each slot works once per fight, including when using P. Equipping two draughts allows two uses on separate turns while supplies last. Slots refill automatically outside combat if the party has stock.

## Controls

| Input | Action |
| --- | --- |
| WASD | Move or strafe during exploration |
| Q / E / R | Turn left, right, or around |
| Tab or click a foe | Select target |
| 1 / 2 / 3 / 4 | Active hero’s attack / skill / two-turn cast / Defend, matching the action bar |
| 1 / 2 with a cast held | Release the cast / cancel it and end the turn |
| 1–4 while choosing a heal | Pick the hero in party place 1–4 |
| 5 or click a weapon name | Switch the active hero’s weapon set. Ctrl + 1–4 switches any hero’s set outside combat |
| Space | End the turn: the active hero defends or completes a cast |
| Click two portraits | Swap positions. In combat one must be the active hero. |
| V or speed button | Cycle enemy turn speed from 1× to 3× |
| B / L | Bestiary / battle log |
| H or Escape | Dungeon guide or close overlay |
| F | Interact, use a combat hazard, take the stair |
| P | Use a draught on the most wounded conscious adventurer. In combat the active hero gives it and spends their action. |
| M | Toggle map. Click explored tiles to toggle markers |
| I | Party sheet. Select 1–4, then click consumable slots or press Enter to cycle relics outside combat |
| X | Disengage in combat, retreat or extract during exploration |
| F5 / F9 | Quicksave outside combat / restore quicksave |

## Recover and retry

Nothing in town resumes a level, because each visit starts fresh. Shopping, repairing at the Blacksmith, paying for Infirmary treatment and changing the party at the Guild Hall are always safe between outings. Retreating before the objective adds stress, fatigue and wear. Returning after the objective costs nothing. The Inn restores the party for free, with no confirmation. Injuries reduce maximum health until treated. Chest, fight and objective rewards pay again on every visit, while practice does not refill and relics are unique to the campaign.

At the stair of a completed level, choose **Stay** (Esc) to keep exploring, **Return** (X) to go home, or **Level N** (Enter) to go on into a freshly generated next level, carrying current health, bars and supplies. The boss level has no way on: extract with X.

The latest automatic checkpoint loads at startup. Checkpoints occur on departure, going on to the next level, return and settlement transactions. Saves from earlier versions of the game are rejected. F5 and F9 use a separate quicksave. Saves live under Godot’s user data directory for Dungeon & Run. New seed replaces the active campaign after confirmation. Every visit draws a new layout from the campaign seed and the number of outings so far, so entering the same numeric seed and making the same visits in the same order replays the layouts.

## Combat logs

Press **L** to review recent messages. The game also appends one JSON line per encounter to `combat.jsonl` in the Godot user data directory. The file stays on this computer and survives new seeds and save restores. A normal quit or reload during combat records a partial fight. A crash can lose the active fight.

- Linux uses `~/.local/share/godot/app_userdata/Dungeon & Run/` by default.
- Windows uses `%APPDATA%\Godot\app_userdata\Dungeon & Run\`.

Each record includes UTC time, dungeon, floor, seed, formation, party stats and gear, enemy identities, initiative, round events, outcome and final party condition. The report counts victories, wipes and escapes. It skips partial fights. Run from the repository with Python 3.

```sh
python3 tools/combat_report.py
python3 tools/combat_report.py --last 20 --dungeon "Beacon Stair" --floor 1
python3 tools/combat_report.py --seed 75349
```

Downs count falls even when the hero returns at victory. Revivals are recorded separately from healing. Hero damage uses HP actually removed. Per-action values include support and preparation turns. The move table counts individual hits, including off-hand and splash hits. Rolled damage includes overkill. One-hit kills start at maximum enemy HP. HP lost includes venom and friendly fire, which are separate from direct enemy strikes. Enemy counts include alerted reinforcements even if combat ends before they act.

Tests and simulations leave the player log alone. Set `BRINE_LOG_SIM=1` when running the balance simulator to append to `simulation-basic.jsonl` and `simulation-smart.jsonl` in the same directory. Pass either file path as the report's first argument. Move or rename a log between sessions to archive it.

## Prototype boundaries

This build covers one complete area: two five-level dungeons and the upper Reach locations they lead to, all open for revisits. Later biomes and campaign carryover remain future milestones. The upper bosses use variants of the existing monster art. Recruiting uses five fixed class kits, one portrait per class, four active positions, an eight-hero roster, two preset weapon sets and one relic slot per adventurer, seeded relic strength, party-wide fatigue and gear condition, and simplified individual practice, XP, injuries and stress. Fallen heroes can recover. Permanent death, afflictions, full equipment slots and advanced class promotions are outside this build. The settlement uses a static illustration with clickable services.

## Development

Run with Godot 4.8 on PATH. Input, town and view need a graphical display. The trip and fork tests use separate temporary saves.

```sh
godot --headless --import
timeout 900 godot --headless -s tests/layout.gd   # 2,000 seeds per level, about five minutes
godot --headless -s tests/encounter.gd
godot --headless -s tests/combat_log.gd
godot --headless -s tests/trip.gd
godot --headless -s tests/fork.gd
godot --headless -s tests/reach.gd
godot --headless -s tests/dress.gd   # room decoration: props, lamps, repeatability
godot --audio-driver Dummy -s tests/input.gd
godot --audio-driver Dummy -s tests/town.gd
godot --headless -s tests/balance.gd   # not a test: plays 15 runs per level, party and policy
```

`BRINE_SEEDS=200` makes the layout test a quicker pass, and `BRINE_RUNS=30` gives the balance report more runs. To print a generated level as text, pass the dungeon, level 1–4 and seed:

```sh
godot --headless -s tools/level_dump.gd -- "Brine Cells" 3 12345
```

The earlier bell encounter remains a turn-based test fixture. Run `godot --audio-driver Dummy -s tests/view.gd` to capture interface screenshots in the Godot cache directory. To export, install matching engine templates, create a build directory containing an empty .gdignore file and run

```sh
godot --headless --export-release Linux
godot --headless --export-release Windows
```
