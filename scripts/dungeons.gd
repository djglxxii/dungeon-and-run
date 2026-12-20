extends RefCounted
# Dungeon definitions as data. Layout reads these and nothing about a
# particular dungeon is written into the generator: a new dungeon or level is a
# new entry here, and a new objective is a plan_<kind> function in mission.gd
# plus its name in a level's "objectives" and its words below.
#
# A dungeon:
#   "tower"   true when the stairs climb (lighting and stair models follow it)
#   "boss"    title of the last level, an authored vault
#   "words"   every player-facing name and message of its objectives
#   "seal"    the model of a seal item: "plate" or "wheel"
#   "dressing"  how its rooms look in first person, by room type (see below)
#   "mood"    the air of its levels: "ambient" light, "fog" and "sky" colours
#   "levels"  the generated levels 1 to 4, each a fixed identity:
#     "title"       the level's name
#     "rooms"       [least, most] rooms, the stair chamber and entrance included
#     "path"        critical-path rooms after the quiet room; the gate follows
#                   the last of them
#     "loop"        whether the plan holds a deliberate loop
#     "wings"       wing lengths in rooms. The objective decides their use: a
#                   detour or branch for the key or the warden, then a side wing;
#                   for two seals, the two wings joined by the loop
#     "signature"   the level's landmark room: a type name and a shape that
#                   Layout knows how to draw
#     "pool"        room types for every other room
#     "objectives"  objectives a visit may roll
#     "packs"       monster groups by kind: 0 Crustguard, 1 Wickling,
#                   2 Salt Skitter. The first stands watch on the critical path.

# Dressing recipes. A dungeon's "dressing" maps a room type to a recipe, and
# Cells.dress applies it. Two entries are not room types: "corridor" for the
# plain links between rooms, and "default" for any type without a recipe. A
# dungeon's "accent" lights the rooms that hold an objective item or the warden.
#   "wall"    stone texture of the walls: brick, flag, bronze or wood
#   "tint"    colour the wall texture is multiplied by, as hex
#   "floor"   texture of the floor, "floor_tint" its tint
#   "light"   one lamp for the room: "color", "energy", and optionally "at"
#             (centre, spread for two lamps along a long room, or a mark kind
#             such as down), "range" and "height". In a corridor the lamp sits
#             on links of "min" tiles or more.
#   "props"   rules, each building the prop named "prop" (Cells.prop_<name>)
#             at the places picked by "at":
#               walls     the wall faces of the room's tiles
#               corners   the floor corners where two walls meet
#               knots     lattice points inside the room, between four tiles
#               aisle     the knots beside the room's long centre line
#               dead_ends one-tile pockets, at their back wall
#               mouths    the front of a two-deep pocket, for a door frame
#               pool      tiles with no wall beside them
#               floor     every tile of the room
#             and optionally "max", "gap" (least distance between two, in
#             tiles), "step" and "skip" (every nth knot of an aisle), "lit" for
#             a torch that gives light when the room's two lamps allow it, and
#             the prop's own settings such as "style".
# Props are visual only and keep clear of doors, marks and group posts.

# Side lengths, [least, most], of ordinary room types.
const ROOMS = {
	"landing": [3, 4], "stairwell": [3, 4],
	"cell": [3, 4], "guardroom": [4, 5], "cistern": [4, 6], "store": [3, 5],
	"counting room": [4, 5], "pump room": [4, 5], "oubliette": [3, 3],
	"watch room": [4, 5], "lamp store": [3, 5], "workshop": [4, 5],
	"gallery": [4, 6], "keeper's quarters": [4, 5]
}
const MONSTERS = ["Crustguard", "Wickling", "Salt Skitter"]

const ALL = {
	"Brine Cells": {
		"tower": false,
		"boss": "Gaoler’s Vault",
		"seal": "wheel",
		"mood": {"ambient": "99bde6", "fog": "227589", "sky": "092434"},
		"dressing": {
			"accent": {"color": "c46bff", "energy": 9.0},
			"corridor": {"wall": "brick", "tint": "9aa6bf", "floor_tint": "9aa3b8",
				"light": {"color": "3a8fb0", "energy": 2.2, "min": 5}},
			"default": {"wall": "brick", "tint": "d8e4f5",
				"light": {"color": "2fb8e0", "energy": 8.4},
				"props": [{"prop": "torch", "lit": true, "at": "walls", "gap": 4, "max": 3}]},
			"landing": {"wall": "brick", "tint": "e6efff",
				"light": {"color": "9fd2f0", "energy": 7.0},
				"props": [{"prop": "torch", "lit": true, "at": "walls", "gap": 4, "max": 2},
					{"prop": "salt", "at": "corners", "max": 2}]},
			"stairwell": {"wall": "flag", "tint": "fffbe8", "floor_tint": "fff4d8",
				"light": {"color": "fff2c4", "energy": 11.0, "at": "down", "range": 11},
				"props": [{"prop": "torch", "lit": true, "at": "walls", "gap": 2, "max": 3}]},
			"guardroom": {"wall": "flag", "tint": "ffd9b0", "floor": "wood", "floor_tint": "9a8068",
				"light": {"color": "ff9a48", "energy": 11.2},
				"props": [{"prop": "weapons", "at": "walls", "gap": 3, "max": 3},
					{"prop": "table", "at": "knots", "max": 1},
					{"prop": "torch", "lit": true, "at": "walls", "gap": 4, "max": 2}]},
			"cell": {"wall": "brick", "tint": "9ea3b8",
				"light": {"color": "4a86a8", "energy": 9.0},
				"props": [{"prop": "cot", "at": "corners", "max": 1, "style": "iron"},
					{"prop": "chain", "at": "knots", "max": 2}]},
			"cistern": {"wall": "brick", "tint": "a8f0dc", "floor_tint": "8ad0c0",
				"light": {"color": "1fd6c8", "energy": 11.2},
				"props": [{"prop": "water", "at": "pool", "style": "sea"},
					{"prop": "salt", "at": "corners", "max": 3}]},
			"store": {"wall": "wood", "tint": "e8c9a0", "floor": "wood", "floor_tint": "b09070",
				"light": {"color": "ffa050", "energy": 11.9},
				"props": [{"prop": "crate", "at": "corners", "max": 3},
					{"prop": "barrel", "at": "walls", "gap": 3, "max": 3}]},
			"counting room": {"wall": "bronze", "tint": "d8e8b8", "floor": "wood", "floor_tint": "a08868",
				"light": {"color": "ffcc55", "energy": 9.8},
				"props": [{"prop": "table", "at": "knots", "max": 2, "gap": 2, "style": "coins"},
					{"prop": "lamp", "at": "corners", "max": 2}]},
			"pump room": {"wall": "brick", "tint": "a8c4d2", "floor_tint": "9aaab6",
				"light": {"color": "4dff9a", "energy": 11.2},
				"props": [{"prop": "pump", "at": "knots", "max": 1},
					{"prop": "pipe", "at": "walls", "gap": 1, "max": 14}]},
			"oubliette": {"wall": "brick", "tint": "9a9cae", "floor_tint": "9a9cb0",
				"light": {"color": "e0502a", "energy": 5.6},
				"props": [{"prop": "chain", "at": "knots", "max": 2},
					{"prop": "salt", "at": "corners", "max": 2}]},
			"flooded lock": {"wall": "bronze", "tint": "8fd8c8", "floor_tint": "6fa8a8",
				"light": {"color": "18d8ff", "energy": 14.0},
				"props": [{"prop": "water", "at": "floor", "style": "sea"},
					{"prop": "chain", "at": "corners", "max": 4},
					{"prop": "torch", "lit": true, "at": "walls", "gap": 5, "max": 3}]},
			"weighing hall": {"wall": "flag", "tint": "ffd890", "floor": "wood", "floor_tint": "8a7a68",
				"light": {"color": "ffb84a", "energy": 11.2, "at": "spread"},
				"props": [{"prop": "column", "at": "aisle", "step": 2},
					{"prop": "scale", "at": "aisle", "step": 2, "skip": 1},
					{"prop": "torch", "lit": true, "at": "walls", "gap": 5, "max": 3}]},
			"sluice channels": {"wall": "brick", "tint": "8fc8d8", "floor_tint": "6f98a8",
				"light": {"color": "22c8ff", "energy": 12.6, "at": "spread"},
				"props": [{"prop": "water", "at": "floor", "style": "sea"},
					{"prop": "pipe", "at": "walls", "gap": 1, "max": 18}]},
			"cell block": {"wall": "brick", "tint": "a8aac0", "floor_tint": "9a9cb2",
				"light": {"color": "ff5a30", "energy": 10.5, "at": "spread"},
				"props": [{"prop": "cell_door", "at": "mouths"},
					{"prop": "cot", "at": "dead_ends", "max": 8, "style": "iron"}]}
		},
		"words": {
			"find_key": "Find the brass key",
			"open_gate": "Unlock the north gate",
			"hunt": "Defeat the turnkey   •   He carries the brass key",
			"seals": "Turn both sluice wheels",
			"seal_last": "Turn the last sluice wheel",
			"find_stair": "Find the north stair",
			"test_gate": "F   Test the gate",
			"took_key": "Brass key   •   Face the north gate and press F",
			"took_warden": "The turnkey falls   •   Brass key taken   •   Face the north gate and press F",
			"set_seal": "Sluice wheel turned   •   One more opens the north gate",
			"opened": "The north gate opens",
			"key_label": "BRASS KEY", "seal_label": "SLUICE WHEEL",
			"lock_label": "KEY REQUIRED", "sealed_label": "SEALED",
			"key_mark": "Key", "seal_mark": "Wheel"
		},
		"levels": [
			{
				"title": "The Drowned Lock", "rooms": [6, 7], "path": 1, "loop": false, "wings": [1],
				"signature": {"type": "flooded lock", "shape": "ring"},
				"pool": ["cell", "guardroom", "cistern"],
				"objectives": ["key"],
				"packs": [[0], [2, 2], [0, 1], [0, 2]]
			},
			{
				"title": "The Weigh House", "rooms": [7, 8], "path": 2, "loop": true, "wings": [1, 1],
				"signature": {"type": "weighing hall", "shape": "hall"},
				"pool": ["counting room", "store", "cell"],
				"objectives": ["key", "warden"],
				"packs": [[2, 2, 1], [0, 2], [0, 1], [0, 0]]
			},
			{
				"title": "The Sluice Rows", "rooms": [8, 9], "path": 2, "loop": true, "wings": [1, 2],
				"signature": {"type": "sluice channels", "shape": "channels"},
				"pool": ["cistern", "pump room", "store"],
				"objectives": ["seals", "key"],
				"packs": [[0, 2, 1], [2, 2, 1], [0, 1, 1], [0, 0], [0, 2]]
			},
			{
				"title": "The Deep Cells", "rooms": [9, 10], "path": 2, "loop": true, "wings": [2, 2],
				"signature": {"type": "cell block", "shape": "cellblock"},
				"pool": ["cell", "guardroom", "oubliette"],
				"objectives": ["warden", "seals"],
				"packs": [[0, 2, 1, 1], [0, 0, 1], [2, 2, 1, 1], [0, 2, 1], [0, 1, 1]]
			}
		]
	},
	"Beacon Stair": {
		"tower": true,
		"boss": "Twin Lights",
		"seal": "plate",
		"mood": {"ambient": "ffdcb4", "fog": "6a4426", "sky": "24140a"},
		"dressing": {
			"accent": {"color": "62b4ff", "energy": 9.0},
			"corridor": {"wall": "brick", "tint": "b8a088", "floor_tint": "b8a48c",
				"light": {"color": "c0803a", "energy": 2.2, "min": 5}},
			"default": {"wall": "brick", "tint": "f0d8b8",
				"light": {"color": "ffa850", "energy": 9.1},
				"props": [{"prop": "torch", "lit": true, "at": "walls", "gap": 4, "max": 3}]},
			"landing": {"wall": "brick", "tint": "f8e4c8",
				"light": {"color": "ffd29a", "energy": 7.7},
				"props": [{"prop": "torch", "lit": true, "at": "walls", "gap": 4, "max": 2},
					{"prop": "lamp", "at": "corners", "max": 1}]},
			"stairwell": {"wall": "flag", "tint": "fffbe8", "floor_tint": "fff4d8",
				"light": {"color": "fff6d0", "energy": 11.5, "at": "down", "range": 11},
				"props": [{"prop": "torch", "lit": true, "at": "walls", "gap": 2, "max": 3}]},
			"watch room": {"wall": "flag", "tint": "ffe0c0", "floor_tint": "d0c0a8",
				"light": {"color": "ff9a3a", "energy": 17.0},
				"props": [{"prop": "brazier", "at": "corners", "max": 2},
					{"prop": "weapons", "at": "walls", "gap": 3, "max": 2},
					{"prop": "table", "at": "knots", "max": 1}]},
			"lamp store": {"wall": "wood", "tint": "f0c890", "floor": "wood", "floor_tint": "b89870",
				"light": {"color": "ffa844", "energy": 11.2},
				"props": [{"prop": "rack", "at": "walls", "gap": 2, "max": 4},
					{"prop": "lamp", "at": "knots", "max": 2},
					{"prop": "barrel", "at": "corners", "max": 2}]},
			"workshop": {"wall": "flag", "tint": "e0d0c0", "floor_tint": "c0b0a0",
				"light": {"color": "ff7a30", "energy": 16.0},
				"props": [{"prop": "table", "at": "knots", "max": 2, "gap": 2, "style": "bench"},
					{"prop": "weapons", "at": "walls", "gap": 3, "max": 2, "style": "tools"},
					{"prop": "barrel", "at": "corners", "max": 2}]},
			"gallery": {"wall": "flag", "tint": "dce4f4", "floor_tint": "c0c8d8",
				"light": {"color": "b4d0ff", "energy": 11.2},
				"props": [{"prop": "column", "at": "corners", "max": 4},
					{"prop": "lamp", "at": "knots", "max": 2}]},
			"keeper's quarters": {"wall": "wood", "tint": "d8b088", "floor": "wood", "floor_tint": "a88868",
				"light": {"color": "ffb878", "energy": 9.1},
				"props": [{"prop": "cot", "at": "corners", "max": 2, "style": "bed"},
					{"prop": "table", "at": "knots", "max": 1},
					{"prop": "lamp", "at": "corners", "max": 1}]},
			"cistern": {"wall": "brick", "tint": "9a8478", "floor_tint": "8c7c70",
				"light": {"color": "e8802a", "energy": 9.1},
				"props": [{"prop": "water", "at": "pool", "style": "oil"},
					{"prop": "pipe", "at": "walls", "gap": 2, "max": 8}]},
			"shutter hall": {"wall": "wood", "tint": "e8c090", "floor": "wood", "floor_tint": "a88a68",
				"light": {"color": "ffa238", "energy": 12.6, "at": "spread"},
				"props": [{"prop": "shutter", "at": "dead_ends", "max": 8},
					{"prop": "torch", "lit": true, "at": "walls", "gap": 5, "max": 3}]},
			"lantern walk": {"wall": "flag", "tint": "fff0d0", "floor_tint": "e8dcc0",
				"light": {"color": "fff0c0", "energy": 7.5, "height": 3.9},
				"props": [{"prop": "lamp", "at": "walls", "gap": 2, "max": 9},
					{"prop": "column", "at": "corners", "max": 4}]},
			"oil store": {"wall": "wood", "tint": "e8b070", "floor": "wood", "floor_tint": "a07850",
				"light": {"color": "ff8a28", "energy": 12.6},
				"props": [{"prop": "rack", "at": "walls", "gap": 1, "max": 16},
					{"prop": "barrel", "at": "corners", "max": 4}]},
			"lens gallery": {"wall": "flag", "tint": "d0e0ff", "floor_tint": "b8c8e0",
				"light": {"color": "e8f2ff", "energy": 9.0, "at": "spread"},
				"props": [{"prop": "lens", "at": "walls", "gap": 3, "max": 6},
					{"prop": "column", "at": "aisle", "step": 4}]}
		},
		"words": {
			"find_key": "Find the shutter crank",
			"open_gate": "Crank open the shutter",
			"hunt": "Defeat the lamplighter   •   She carries the shutter crank",
			"seals": "Press both pressure plates",
			"seal_last": "Press the last pressure plate",
			"find_stair": "Find the upper stair",
			"test_gate": "F   Test the shutter",
			"took_key": "Shutter crank   •   Face the shutter and press F",
			"took_warden": "The lamplighter falls   •   Shutter crank taken   •   Face the shutter and press F",
			"set_seal": "Pressure plate set   •   One more lifts the shutter",
			"opened": "The shutter lifts",
			"key_label": "SHUTTER CRANK", "seal_label": "PRESSURE PLATE",
			"lock_label": "SHUTTER", "sealed_label": "SHUTTER",
			"key_mark": "Crank", "seal_mark": "Plate"
		},
		"levels": [
			{
				"title": "Shutter Hall", "rooms": [6, 7], "path": 1, "loop": false, "wings": [1],
				"signature": {"type": "shutter hall", "shape": "bays"},
				"pool": ["watch room", "lamp store", "workshop"],
				"objectives": ["key"],
				"packs": [[2, 1], [2, 2], [0, 1, 1], [0]]
			},
			{
				"title": "The Lantern Walk", "rooms": [7, 8], "path": 2, "loop": true, "wings": [1, 1],
				"signature": {"type": "lantern walk", "shape": "ring"},
				"pool": ["gallery", "watch room", "lamp store"],
				"objectives": ["warden", "key"],
				"packs": [[2, 1, 1], [0, 1], [2, 1], [0, 2, 1]]
			},
			{
				"title": "The Oil Store", "rooms": [8, 9], "path": 2, "loop": true, "wings": [1, 2],
				"signature": {"type": "oil store", "shape": "racks"},
				"pool": ["lamp store", "workshop", "cistern"],
				"objectives": ["seals", "warden"],
				"packs": [[2, 2, 1], [0, 1, 1], [0, 2], [2, 2, 1, 1], [0, 0]]
			},
			{
				"title": "The Lens Gallery", "rooms": [9, 10], "path": 2, "loop": true, "wings": [2, 2],
				"signature": {"type": "lens gallery", "shape": "channels"},
				"pool": ["gallery", "keeper's quarters", "workshop"],
				"objectives": ["seals", "key"],
				"packs": [[0, 2, 1, 1], [2, 2, 1, 1], [0, 0, 1], [0, 1, 1], [0, 2, 1]]
			}
		]
	}
}


static func title(place, n):
	var def = ALL[place]
	return def.boss if n > def.levels.size() else def.levels[n - 1].title


# The recipe for a room type, or the dungeon's default.
static func recipe(place, type):
	var set = ALL[place].dressing
	return set.get(type, set.default)
