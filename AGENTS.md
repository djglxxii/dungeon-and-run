# Dungeon & Run: agent guide

This is a Godot 4.8 prototype of a first-person, grid-based dungeon crawler with turn-based combat and a town hub. It targets Windows and Linux. Player-facing behavior is described in `README.md`.

## Design documents: look up sections, don't read whole files

`GAME_DESIGN.md` (about 760 lines) and `DESIGN_PASS.md` (about 220 lines) are long. Never read either one in full, and don't open them at the start of a task. The code and this guide are enough for most work.

Open them only when a task depends on a design rule you can't find in the code, or when the user points you to them. Even then, search the headings first (`grep -n '^#' GAME_DESIGN.md`) or search for a keyword. Then read just the matching section with an offset and a line limit.

## Greenfield project: no legacy support

The game is in greenfield development and has no players to protect.

- Never keep backwards compatibility with old save files. There is one save format, set by `SAVE_VERSION` in `scripts/trip.gd`. When the saved data changes, change `FIELDS` and the code that reads it. Do not add version branches, migrations, fallback defaults for missing keys, or legacy field lists. Bumping `SAVE_VERSION` so old saves are rejected is fine.
- Never keep legacy code paths, compatibility shims, deprecated aliases or "old behavior" flags. When a system is replaced, delete the old one completely, including its UI, save fields, tests and docs.
- If doing a feature right means rewriting a system from scratch, rewrite it. Don't bend the new design around old code.
- Update existing tests to the new behavior instead of keeping the old behavior alive to make them pass.

## Layout

| Path | Contents |
| --- | --- |
| `brine.tscn` | Main scene. A single `Node3D` running `scripts/trip.gd`. |
| `scripts/game.gd` | Base class: exploration, initiative, combat rules, monster AI, effects, audio. Running it alone gives the standalone bell-chamber encounter used as a test fixture. |
| `scripts/trip.gd` | Extends `game.gd` with the campaign: Hearthwatch town, Guild Hall recruiting and roster, Reach map and level picker, ratings, outings, rewards, per-hero levels and perks, saving and loading. |
| `scripts/hud.gd` | Every screen and overlay, drawn immediately in `_draw()`. Clickable areas go into `hits` as `[Rect2, command]`. Town commands are routed to `g.service(cmd)`. |
| `scripts/layout.gd` | Static level geometry, validation and `dump()`, plus authored arenas. It realises the room plan from `mission.gd` on the grid. |
| `scripts/dungeons.gd` | Dungeon and level definitions as data: titles, room counts, signature rooms, monster packs, which objectives a level may roll, and every objective string under `words`. |
| `scripts/mission.gd` | The room plan of a generated level and its three objectives (key, warden, seals). |
| `tools/level_dump.gd` | Prints a generated level as text: `godot --headless -s tools/level_dump.gd -- "Brine Cells" 3 12345`. |
| `scripts/cells.gd` | 3D dungeon geometry, camera, lights and monster sprites. |
| `scripts/combat_log.gd` | Writes one JSON line per fight to `user://combat.jsonl`. `tools/combat_report.py` summarizes that file. |
| `tests/` | `SceneTree` scripts run with `godot -s`. |
| `assets/`, `concepts/` | Sprites and painted backgrounds. `docs/` holds README screenshots and art prompts. |

## Core model

- **Party slots and identities.** Combat arrays (`hp`, `HP`, `energy`, `mana`, `cooldown`, `charges`, `venom`, `HEROES`) are indexed by party slot 0–3. `party[slot]` holds a career index into `careers`, and `identity(slot)` returns it. Per-hero data that persists outside combat (`equipment`, `supplies`, `alternate`, `cast_cd`, career XP, perks and injuries) is indexed by career index. `order` is the marching order: the first two positions are the front row.
- **Classes.** `CLASSES` is Warrior, Rogue, Mage, Cleric, Ranger. A party can hold any four, including repeats. Use `cls(slot)` for the class and `role(slot)` for skill and cast tables. The Ranger shares the Rogue's role. Never infer a hero's class from their slot number.
- **Action codes.** 0–3 are weapon attacks, 4–7 class skills and 8–11 cast reach. The slot is `a % 4`. `skill_of(a)` returns the skill (4 Guard, 5 Lunge or Pierce, 6 Frost, 7 Mend). `support(a)` is true for Guard and Mend.
- **Roster.** A new campaign starts with an empty roster. The Guild Hall offers a daily pool of `recruits`, and the party must have four members before any dungeon opens. Benched heroes keep their health in their career entry. The roster cap is `ROSTER_CAP`.
- **Outings and levels.** Each dungeon level (1 to 5, the last a boss) and each arena is a separate outing, generated fresh from `world_seed` and `outing` on every visit. `deepest` holds the highest unlocked level per dungeon, `beaten` the locations cleared once, and `claimed` the once-per-campaign rewards. Locations open through `PATHS` and stay open. XP and level are per hero (`level_of(xp)`, a flat `XP_PER_LEVEL`). A location's `rating()` sets XP share and refusal. Level definitions live in `scripts/dungeons.gd`, and `Layout.make` builds the room plan from `mission.gd`.
- **Staged combat.** Actions resolve through timed beats (`after`, `finish`). Tests set `staged = false` so actions resolve immediately.

## Commands

Use Godot 4.8. If `godot` isn't on PATH, call your local Godot 4.8 binary directly.

```sh
godot --path .                                     # play
godot --headless --import                          # reimport assets after adding files
godot --headless -s tests/layout.gd                # headless tests:
godot --headless -s tests/encounter.gd             #   encounter, combat_log, trip,
godot --headless -s tests/combat_log.gd            #   fork, reach, recruit, dress
godot --headless -s tests/trip.gd
godot --headless -s tests/fork.gd
godot --headless -s tests/reach.gd
godot --headless -s tests/recruit.gd
godot --headless -s tests/dress.gd
godot --audio-driver Dummy -s tests/input.gd       # these need a display
godot --audio-driver Dummy -s tests/town.gd
godot --audio-driver Dummy -s tests/view.gd        # writes screenshots to the user cache dir
godot --headless -s tests/balance.gd               # simulation report, not a pass/fail test
godot --headless --check-only -s scripts/trip.gd   # quick parse check
```

- Wrap window tests in `timeout`. A failed `assert` leaves the window open and the process hangs.
- Some tests report failures with `push_error` and still exit 0. Check the output for `ERROR` and `SCRIPT ERROR` as well as the exit code.
- `tests/layout.gd` generates 2,000 seeds per level and takes about five minutes. Run it under a generous timeout (`timeout 900`), or set `BRINE_SEEDS=200` for a quick pass. `tests/balance.gd` reads `BRINE_RUNS`.
- Run the full suite after any change to `game.gd`, `trip.gd` or `hud.gd`. After UI changes, run `view.gd` and look at the screenshots.

## Writing tests

- Create the node, set `saving = false` (and a unique `slot_path` if the test saves), `add_child` it, then call `set_process(false)`. A node's `_process` is re-enabled when it enters the tree, so the order matters.
- `trip.gd` starts with an empty roster. Call `g.hire_starters()` for the classic Warrior, Rogue, Mage, Cleric party at base attributes, or recruit through `g.service("guild")` followed by `g.service("hireN")`.
- Use `arrange(entries)` to fix the initiative order. Set `combat_rng.seed` for deterministic rolls.
- Delete any save files the test creates.

## Conventions

- GDScript with tabs, short names and mostly untyped variables, matching the existing files. Comments explain why, in full sentences.
- Keep player-facing text consistent with the HUD: sentence case, and `   •   ` or `   /   ` as separators.
- When behavior changes, update README.md and any affected screenshots in `docs/`. Treat `GAME_DESIGN.md` as the owner's design document: if you find a conflict with it, point it out, but don't rewrite it unless asked. Don't scan it for conflicts by default.
- Don't commit, push or build exports unless asked. Never commit `.serena/`, `.godot/` or `build/`.
