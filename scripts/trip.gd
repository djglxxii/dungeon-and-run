extends "res://scripts/game.gd"

const Layout = preload("res://scripts/layout.gd")
const STARTS = ["Brine Cells", "Beacon Stair"]
# Every location on the Reach map, in the order of their number keys.
const PLACES = ["Brine Cells", "Beacon Stair", "Ore Barge", "Fog Buoy", "Stranded Crew", "Pump House", "Glass Kiln", "Salt Vault", "The Tide Bell"]
# The map's connections. Clearing a location once opens every location it
# leads to for the rest of the campaign.
const PATHS = {
	"Brine Cells": ["Ore Barge", "Fog Buoy"],
	"Beacon Stair": ["Fog Buoy", "Stranded Crew"],
	"Fog Buoy": ["Pump House"], "Ore Barge": ["Pump House"], "Stranded Crew": ["Pump House"],
	"Pump House": ["Glass Kiln", "Salt Vault"],
	"Glass Kiln": ["The Tide Bell"], "Salt Vault": ["The Tide Bell"], "The Tide Bell": []
}
const BATTLES = ["Fog Buoy", "Stranded Crew"]
const ARENAS = ["Pump House", "Glass Kiln", "Salt Vault", "The Tide Bell", "Fog Buoy", "Stranded Crew"]
const ZONES = ["Valve Junction", "The Mirror Floor", "Crystal Passage", "Flooded Belfry", "Fog Buoy", "Stranded Crew"]
const GOALS = ["Break the Pumpwright’s call", "Defeat both glassworkers", "Break the Warden’s armor", "Watch the bell for a sweep", "Silence the Wicklings", "Clear the deck to rescue the crew"]

# Difficulty ratings. A dungeon's levels are rated by their number, 1 to 5;
# these are the single-fight locations. The Ore Barge holds no fight.
const RATINGS = {"Fog Buoy": 2, "Stranded Crew": 2, "Pump House": 3, "Glass Kiln": 4, "Salt Vault": 4, "The Tide Bell": 6}
# A hero this many levels above a rating refuses to go. One level above earns
# half XP.
const REFUSE = 2
# Rewards. XP is sized so one full clear of a rated location is worth about
# 200 to 250 XP to a hero at the full rate, so two or three clears earn a
# level. On a dungeon level more than half of it comes from the fights: each
# group pays FIGHT_XP, shared among its members as they fall. Monsters outside
# a level's groups, such as an arena boss's guards, pay FOE_XP each.
const XP_PER_LEVEL = 500
const FIGHT_XP = 30
const FOE_XP = 4
const FOE_GOLD = 8
const CACHE_XP = 10
const CACHE_GOLD = 32
const OBJECTIVE_XP = 70
const OBJECTIVE_GOLD = 20
const ARENA_XP = 220
const ARENA_GOLD = 24
const BOSS_XP = 280
# Gold grows by this share per rating above 1.
const GOLD_STEP = .25
# Provisional: a fallen party loses this share of the gold it found on the
# outing. Only gold is at risk for now; XP, relics, metal, gems and draughts are
# always kept.
const WIPE_LOSS = .5
# Provisional, pending a balance pass: ordinary monsters on generated dungeon
# levels gain this share of life and of damage per rating above 1. Bosses and
# arenas keep their authored stats.
const TOUGHER = .2
const FIERCER = .2

var upgrades = []
var gems = 0
const FILTERS = ["Keep all", "Salvage power 3–4", "Salvage power 3–6", "Salvage all"]
var dungeon = "Brine Cells"
var materials = 0
var salvage = 0
# Deepest unlocked level of each dungeon, counted from 1.
var deepest = {"Brine Cells": 1, "Beacon Stair": 1}
# Locations cleared at least once: a dungeon once its first level's objective
# is done, an arena once its fight is won, the Ore Barge once visited.
var beaten = []
# Once-per-campaign rewards already given: relic sources, the crew and gems.
var claimed = []
# Practice gained per location, level and foe. It does not refill on replays.
var practiced = {}
# The Ore Barge has metal until it is taken, then refills when the party next
# completes a rated objective.
var barge = true
# Every level and arena entered from town is generated fresh from this count.
var outing = 0
# The dungeon whose level picker is open on the Reach map.
var chosen = ""

# Everything a save holds. There is one save format: SAVE_VERSION.
const SAVE_VERSION = 3
const FIELDS = [
	"careers", "party", "recruits", "items", "equipment", "supplies",
	"world_seed", "outing", "depth", "state", "tile", "facing", "order",
	"hp", "energy", "mana", "venom", "cooldown", "cast_cd", "charges", "alternate", "smoke",
	"gold", "carried", "potions", "wear", "bag", "fatigue",
	"won", "home", "shield", "guardian", "day", "report", "journal", "speed",
	"upgrades", "gems", "dungeon", "materials", "salvage",
	"deepest", "beaten", "claimed", "practiced", "barge"
]
const BASE_HP = [100, 76, 52, 68, 74]
const STATS = [
	[51, 36, 48, 31, 35, 34, 35],
	[34, 50, 38, 34, 36, 39, 45],
	[30, 36, 32, 52, 44, 39, 34],
	[35, 34, 40, 42, 51, 38, 37],
	[38, 49, 37, 35, 39, 37, 43]
]
const PRIMARY = [0, 1, 3, 4, 1]
const LEVEL_HP = 10
const LEVEL_POWER = 2
# Every hired adventurer, in hiring order. A career's index is its identity:
# equipment, supplies, alternate and cast_cd are indexed the same way.
var careers = []
# Career index in each of the four party slots, -1 while a slot is empty.
var party = [-1, -1, -1, -1]
# Candidates waiting at the Guild Hall. They change whenever a day passes.
var recruits = []
var items = []
var equipment = []
var sheet = false
var focused = 0
var world_seed = randi_range(10000, 99999)
# Level index within the dungeon, 0 for level 1. Arenas use 0.
var depth = 0
# The level or arena in progress. Empty in town.
var state = {}
var home = true
var won = false
var gold = 40
# Gold found on the current outing, at risk until the party is home.
var carried = 0
const DRAUGHT = "Draught"
const SMOKE = "Smoke"
const SUPPLY_TYPES = [DRAUGHT, SMOKE, ""]
var supplies = []
var used_supplies = {}
var potions = 3
var bag = []
var hazard
var trigger_tile
var day = 1
var report = "Visit the Guild Hall to recruit four adventurers."
var dialog = ""
var seed_text = ""
var full_map = false
const SLOT = "user://campaign"
var slot_path = SLOT
var saving = true


func _ready():
	expedition = true
	if saving and slot_path == SLOT:
		combat_log.path = "user://combat.jsonl"
	# A new campaign starts with an empty roster and a hall full of recruits.
	HEROES = ["", "", "", ""]
	HP = [0, 0, 0, 0]
	hp = [0, 0, 0, 0]
	ghost = [0., 0., 0., 0.]
	charges = [0, 0, 0, 0]
	alternate = []
	cast_cd = []
	if recruits.is_empty():
		refresh_recruits()
	super()
	if saving and FileAccess.file_exists(slot_path + ".auto"):
		load_trip("auto")


func _exit_tree():
	combat_log.finish(self, "quit")


# Generate the current level or arena fresh. Each call draws a new layout.
func build():
	outing += 1
	if dungeon in ARENAS:
		state = Layout.arena(dungeon)
		return Layout.valid(state)
	# Generation retries internally and only comes back empty, with an error
	# already reported, if every retry failed.
	state = Layout.make(world_seed + outing * 100003, dungeon, depth)
	if state.is_empty():
		return false
	if not state.boss:
		for foe in state.foes:
			foe[2] = roundi(foe[2] * (1. + TOUGHER * (rating() - 1)))
	return true


# Damage multiplier for the current level's ordinary monsters.
func might():
	return 1. if final() else 1. + FIERCER * (rating() - 1)


# The rating of a location, or of one of a dungeon's levels.
func rating(place = dungeon, n = depth + 1):
	return n if place in STARTS else RATINGS[place]


# The last stop of an outing: a dungeon's boss level or an arena.
func final():
	return dungeon in ARENAS or state.boss


func open(place):
	return place in STARTS or PATHS.keys().any(func(p): return p in beaten and place in PATHS[p])


func routes():
	return PLACES.filter(open)


func stash():
	if home or state.is_empty():
		return
	state.escape_time = grace
	state.live = []
	for e in enemies:
		var data = {}
		for k in [
			"tile",
			"kind",
			"hp",
			"max",
			"dir",
			"phase",
			"called",
			"alert",
			"turns",
			"step",
			"awake",
			"guard",
			"reel",
			"band",
			"post",
			"reward"
		]:
			data[k] = e[k]
		state.live.append(data)


func dispose():
	combat_log.finish(self, "abandoned")
	if cells and is_instance_valid(cells):
		cells.free()
	cells = null
	fx.clear()
	freeze = 0.
	shake = 0.
	thud = 0.
	kick = 0.
	hud.position = Vector2.ZERO
	enemies.clear()
	caller = null
	target = null
	reset_combat()
	page = ""
	grace = 0.
	hud.selected = -1
	hud.hits.clear()
	start_pos = null
	motion = 0.
	help = false
	full_map = false
	sheet = false
	dialog = ""
	chosen = ""
	done = ""
	notice = 0
	engaged = false


# Keep stair arrivals quiet until the party leaves the landing. Turning,
# opening menus and waiting never consume this protection.
func on_landing():
	if not state.has("landing"):
		return false
	var offset = (tile - state.landing).abs()
	if offset.x + offset.y >= 2:
		state.erase("landing")
		return false
	return true


func detect():
	if not on_landing():
		super()


func roam(dt):
	if not on_landing():
		super(dt)


# A returning patrol can leave a group blocking the only exit from a stair. Move its living members together, keeping HP.
func clear_landing():
	var dist = Layout.distances(state.plan, null if state.unlocked else gate(), tile)
	var moved = {}
	for e in enemies:
		if e.hp <= 0 or dist.get(e.tile, 4) >= 4:
			continue
		if not moved.has(e.tile):
			for p in dist:
				if dist[p] >= 4 and cells.walkable(p) and not occupied(p) and not state.marks.has(p):
					moved[e.tile] = p
					break
		if moved.has(e.tile):
			e.tile = moved[e.tile]
			e.pos = cells.world(e.tile) + Vector3.UP * e.pos.y
			e.sprite.position = e.pos


# Put the party into the current level at p.
func enter(p, orientation):
	dispose()
	home = false
	if p == start() and dungeon not in BATTLES:
		state.landing = p
	tile = p
	facing = orientation
	goal_angle = -facing * PI / 2.
	cells = Cells.new()
	cells.plan = state.plan
	cells.floor_state = state
	add_child(cells)
	cells.cam.position = eye()
	cells.cam.rotation.y = goal_angle
	seen = state.seen
	reveal()
	grace = state.get("escape_time", 0.)
	setup_hazard()
	if state.has("live"):
		for data in state.live:
			spawn(data.kind, data.tile, data.max, 0.)
			var e = enemies.back()
			e.merge(data, true)
			bands = maxi(bands, e.band)
			e.ghost = float(e.hp)
			e.sprite.visible = e.hp > 0
	else:
		for i in state.foes.size():
			var spec = state.foes[i]
			spawn(spec[0], spec[1], spec[2], 0.)
			enemies.back().reward = i
	for e in enemies:
		e.might = might()
	if state.get("landing") == tile:
		clear_landing()
	for e in enemies:
		if e.kind == 1:
			caller = e
			bell_light = cells.light_at(e.pos, Cells.AMBER, 1, 2.8)
	cycle()
	tell(zone() + "   •   " + objective())
	detect()


func refusers(r):
	return party.filter(func(id): return id >= 0 and level_of(careers[id].xp) >= r + REFUSE)


func names(ids):
	return names_of(ids.map(hero_name))


func place_name(place = dungeon, n = depth + 1):
	return "%s level %d" % [place, n] if place in STARTS else place


# Why the party will not set out for a location or level, or "" if it will.
func refusal(place, n = 1):
	if not open(place):
		return "%s is locked   •   Clear a location that leads there" % place
	if place in STARTS and n > deepest[place]:
		return "%s is locked   •   Complete level %d first" % [place_name(place, n), n - 1]
	var who = refusers(rating(place, n))
	if who:
		return "%s %s   •   %s is beneath them" % [names(who), "refuses" if who.size() == 1 else "refuse", place_name(place, n)]
	return ""


# A location picked on the Reach map. Dungeons open the level picker.
func choose(place):
	if not open(place):
		chosen = ""
		return tell(refusal(place))
	if place in STARTS:
		chosen = place
	else:
		chosen = ""
		visit(place)


# From the Reach map. Dungeons take a level, counted from 1.
func visit(place, n = 1):
	if not home or place not in PLACES:
		return
	if place == "Ore Barge":
		return unload()
	if not open(place) or (place in STARTS and n > deepest[place]):
		return tell(refusal(place, n))
	dungeon = place
	depth = n - 1 if place in STARTS else 0
	depart()


func unload():
	if not open("Ore Barge"):
		return tell(refusal("Ore Barge"))
	if "Ore Barge" not in beaten:
		beaten.append("Ore Barge")
	dialog = ""
	chosen = ""
	if barge:
		barge = false
		materials += 8
		report = "Ore Barge   •   +8 metal for repairs"
	else:
		report = "Ore Barge   •   Empty until the party completes a rated objective"
	save_trip("auto")


# The rescued Ranger signs on with 100 XP. With the roster full, they wait
# among the Guild Hall's recruits instead.
func rescue_crew():
	var rng = RandomNumberGenerator.new()
	rng.seed = hash([world_seed, "crew"])
	var c = new_recruit(rng, 4)
	c.xp = 100
	if careers.size() >= ROSTER_CAP:
		recruits.push_front(c)
		return "%s the Ranger waits at the Guild Hall with 100 XP" % c.name
	var id = sign_on(c)
	return "%s the Ranger joins %s with 100 XP" % [c.name, "the party" if id in party else "the bench"]


# Set out from town into the current dungeon level or arena, generated fresh.
func depart():
	if not home:
		return
	if not party_ready():
		tell(RECRUIT_HINT)
		return
	if hp.max() <= 0:
		tell("Rest at the Inn to recover")
		return
	var reason = refusal(dungeon, depth + 1)
	if reason:
		tell(reason)
		return
	won = false
	cleared = false
	carried = 0
	if not build():
		return
	# Race, portrait and attributes lock once a hero has been on an expedition.
	for id in party:
		careers[id].veteran = true
	enter(Layout.START + Vector2i.UP if dungeon in BATTLES else start(), state.heading)
	save_trip("auto")


# Go on from a completed level into the next one, generated fresh. The party
# keeps its health, bars, cooldowns and supplies, as on any stair.
func onward():
	if home or not won or final():
		return
	dialog = ""
	depth += 1
	won = false
	cleared = false
	if not build():
		return
	enter(start(), state.heading)
	save_trip("auto")


func leave(defeat = false):
	if home:
		return
	if engaged and not defeat:
		return tell("Disengage before leaving")
	if defeat:
		combat_log.finish(self, "defeat")
	var result = state.news if won else "Retreated   •   %s unfinished" % place_name()
	if defeat or not won:
		for i in 4:
			var c = careers[identity(i)]
			c.stress = mini(100, c.stress + (30 if defeat else 12))
		fatigue = min(100, fatigue + (35 if defeat else 15))
		wear = min(100, wear + (38 if defeat else 7))
		if defeat:
			var lost = floori(carried * WIPE_LOSS)
			gold -= lost
			result = "Party fallen" + ("   •   Lost %d gold" % lost if lost else "") + "   •   Recover at the Inn"
		elif dungeon in BATTLES:
			result = "Escaped   •   Retry the fight from the Reach map"
	carried = 0
	day += 1
	refresh_recruits()
	report = result
	dispose()
	home = true
	state = {}
	shield = 0.
	if defeat:
		cooldown.fill(0)
		cast_cd.fill(0)
	save_trip("auto")


func rest():
	smoke = 1
	mana.fill(100.)
	cooldown.fill(0)
	cast_cd.fill(0)
	for i in 4:
		charges[i] = full_charges(i)
	venom.fill(0.)
	hp = HP.duplicate()
	energy.fill(100.)
	for c in careers:
		c.stress = maxi(0, c.stress - 35)
		c.erase("hp")
		c.erase("charges")
	day += 1
	refresh_recruits()
	fatigue = 0
	report = "Party rested   •   Health and energy restored"
	save_trip("auto")


func node_key(place, key):
	return place + "/" + key


# Each settlement upgrade opens after a milestone on the Reach map.
func milestone(n):
	return [
		STARTS.any(func(p): return p in beaten),
		"Pump House" in beaten,
		"Glass Kiln" in beaten or "Salt Vault" in beaten
	][n]


# Share of XP a hero earns at a rating: full up to it, half one level above.
func rate(id, r):
	var over = level_of(careers[id].xp) - r
	return 1. if over <= 0 else (.5 if over < REFUSE else 0.)


# Pay gold and XP, and the relic the first time this source gives one. Every
# visit pays again: levels are generated fresh, so each source pays once a
# visit. Relics never repeat.
func reward(id, coins, points, item = ""):
	var k = node_key(dungeon, "%d/%s" % [depth, id])
	var r = rating()
	coins = roundi(coins * (1. + GOLD_STEP * (r - 1)))
	gold += coins
	carried += coins
	var risen = []
	if 0 in upgrades:
		for bid in bench():
			var reserve = careers[bid]
			var prior = level_of(reserve.xp)
			reserve.xp += roundi(points * .5 * rate(bid, r))
			if reserve.get("hp", 0) > 0:
				reserve.hp += LEVEL_HP * (level_of(reserve.xp) - prior)
	for i in 4:
		var c = careers[identity(i)]
		var before = level_of(c.xp)
		c.xp += roundi(points * rate(identity(i), r))
		var gained = LEVEL_HP * (level_of(c.xp) - before)
		HP[i] += gained
		if hp[i] > 0:
			hp[i] += gained
		if gained:
			risen.append(identity(i))
	if item and item != "Healing draught":
		if k in claimed:
			item = ""
		else:
			claimed.append(k)
			var power = 3 + abs(hash([world_seed, k])) % 5
			if item == "Tide Crown":
				power = 10
			elif item == "Kilnheart":
				power = 8
			if salvage == 3 or power <= [0, 4, 6, 7][salvage]:
				materials += power
				item += " salvaged   +%d metal" % power
			else:
				bag.append(item)
				items.append({"name": item, "power": power, "guard": item in ["Breakwater", "Salt Prism"]})
				for pid in party:
					if equipment[pid] < 0:
						equipment[pid] = items.size() - 1
						break
	tell(("%s   •   " % item if item else "") + "+%d gold   •   +%d XP" % [coins, points])
	if risen:
		var line = "%s %s a new level" % [names(risen), "reaches" if risen.size() == 1 else "reach"]
		log_event(line)
		tell(line + "   •   A perk waits at the Guild")
		sound(880)


# The current level's objective, boss or fight is done. Pays the completion
# reward once this visit, unlocks what it opens, and grants any
# once-per-campaign reward still unclaimed.
func complete(kind = -1):
	if won:
		return
	won = true
	cleared = true
	barge = true
	var was_open = routes()
	var first = dungeon not in beaten
	if first:
		beaten.append(dungeon)
	var news = "%s complete" % place_name()
	if dungeon in BATTLES:
		reward("battle", ARENA_GOLD, ARENA_XP)
		if dungeon == "Stranded Crew":
			news = "Crew rescued"
			if "crew" not in claimed:
				claimed.append("crew")
				news += "   •   " + rescue_crew()
		else:
			potions += 3
			news = "Fog Buoy secured   •   +3 draughts"
	elif kind >= 0:
		var elite = kind in [6, 8]
		var points = BOSS_XP if dungeon in STARTS or dungeon == "The Tide Bell" else ARENA_XP
		reward("boss", 180 if elite else 125, points, DROPS[kind])
		if kind == 7 and "gems" not in claimed:
			claimed.append("gems")
			gems += 3
			news += "   •   +3 gems"
		if dungeon == "The Tide Bell" and first:
			news = "Bell Diver defeated   •   Saltglass Reach complete"
		elif dungeon == "Pump House" and first:
			news += "   •   Apothecary available at the Guild"
		elif dungeon in ["Glass Kiln", "Salt Vault"] and first and not ("Glass Kiln" in beaten and "Salt Vault" in beaten):
			news += "   •   Jeweler available at the Guild"
	else:
		reward("objective", OBJECTIVE_GOLD, OBJECTIVE_XP)
		# A replay finds the next level already open and announces nothing.
		state.fresh = deepest[dungeon] < depth + 2
		deepest[dungeon] = maxi(deepest[dungeon], depth + 2)
		if first and STARTS.all(func(p): return p == dungeon or p not in beaten):
			news += "   •   Training Grounds available at the Guild"
		elif state.fresh:
			news += "   •   Level %d unlocked" % (depth + 2)
	var opened = routes().filter(func(p): return p not in was_open)
	if opened:
		news += "   •   " + names_of(opened) + (" opens" if opened.size() == 1 else " open")
	state.news = news


func names_of(list):
	if list.size() < 2:
		return "".join(list)
	return ", ".join(list.slice(0, -1)) + " and " + list.back()


func victory():
	super()
	fatigue = mini(100, fatigue + 2)
	if dungeon in BATTLES and not won and hp.max() > 0 and not enemies.any(func(e): return e.hp > 0):
		complete()
		tell("Victory   •   X to return to Hearthwatch")


func on_kill(e):
	if dungeon in BATTLES:
		return
	if e.kind >= 3:
		if e.kind == 6 and enemies.any(func(f): return f.kind == 6 and f.hp > 0):
			tell("The surviving glassworker burns brighter   •   +13 damage")
			return
		complete(e.kind)
		sound(880)
	elif e.reward >= 0:
		var group = squad(e.reward)
		if group == null:
			reward(str(e.reward), FOE_GOLD, FOE_XP)
		else:
			# The group's XP is shared among its members; the last to fall
			# brings the remainder.
			var left = standing(group)
			var share = FIGHT_XP / group.members.size() + (FIGHT_XP % group.members.size() if left == 0 else 0)
			reward(str(e.reward), FOE_GOLD, share)
			if left == 0 and not state.key and state.groups.find(group) == state.objective.warden:
				state.key = true
				tell(state.words.took_warden)
				sound(660)
	wear = min(100, wear + 1)


# The group a level's monster belongs to, by its place in the level's foes.
func squad(i):
	for group in state.groups:
		if i in group.members:
			return group
	return null


func standing(group):
	return enemies.filter(func(f): return f.reward in group.members and f.hp > 0).size()


func summon_tiles():
	var options = []
	for p in Layout.distances(state.plan, gate() if not state.unlocked else null, tile):
		if p != tile and not occupied(p) and cells.walkable(p) and tile.distance_to(p) <= 3:
			options.append(p)
	if dungeon in ["Pump House", "The Tide Bell"]:
		var flanks = []
		for side in [-1, 1]:
			var wing = options.filter(func(p): return (p.x - tile.x) * side > 0 and tile.distance_to(p) >= 2)
			if wing:
				wing.sort_custom(func(a, b): return abs(a.y - tile.y) < abs(b.y - tile.y))
				flanks.append(wing[0])
		if flanks.size() == 2:
			return flanks
	options.sort_custom(func(a, b): return tile.distance_to(a) < tile.distance_to(b))
	return options.slice(0, 2)


func remove_mark(p):
	state.marks.erase(p)
	cells.blocked.erase(p)
	cells.fixtures[p].hide()


func objective():
	if won and final():
		return "X   Return to Hearthwatch"
	if won:
		return "Level complete   •   F at the stair to go on   •   X to return"
	if dungeon in ARENAS:
		return GOALS[ARENAS.find(dungeon)]
	if state.boss:
		return "Break guard before the second light" if dungeon == "Beacon Stair" else "Guard the swing, then attack"
	var words = state.words
	if state.unlocked:
		return words.find_stair
	match state.objective.kind:
		"seals":
			return "%s   •   %d of %d" % [
				words.seals if state.seals == 0 else words.seal_last, state.seals, state.objective.needs
			]
		"warden":
			if not state.key:
				return words.hunt
	return words.open_gate if state.key else words.find_key


func reveal():
	super()
	for d in Cells.DIR:
		for n in range(1, 4):
			var p = tile + d * n
			if p == gate() and state.marks.get(p) == "door":
				seen[p] = true
			if not cells.walkable(p):
				break


func hint():
	var p = tile + Cells.DIR[facing]
	var kind = state.marks.get(p, "")
	if state.marks.get(tile) == "chest":
		return "F   Open chest"
	if kind == "secret" and not state.secret:
		return "F   Inspect loose masonry"
	if kind == "door":
		return state.words.test_gate
	if kind == "chest" or kind == "secret":
		return "F   Open chest"
	if tile == down() and not final():
		return "F   Go on to level %d or return" % (depth + 2) if won else "F   Take the stair   •   Completes level %d" % (depth + 1)
	return objective()


func interact():
	if engaged:
		return trigger_hazard()
	if state.marks.get(tile) == "chest":
		return collect(tile)
	if motion > 0:
		return
	var p = tile + Cells.DIR[facing]
	var kind = state.marks.get(p, "")
	if kind == "secret" and not state.secret:
		state.secret = true
		cells.blocked.erase(p)
		cells.fixtures[p].hide()
		var room = cells.anchor(cells.world(p))
		cells.fixtures[p] = room
		cells.block(room, Vector3.UP * .46, Vector3(1.44, .92, .9), 3)
		cells.block(room, Vector3.UP * .62, Vector3(1.5, .07, .94), 5)
		cells.stamp(room, "HIDDEN CACHE", 1.5)
		reveal()
		sound(280)
		tell("A hidden cell!   •   F to search")
	elif kind == "door":
		if state.key:
			unseal()
		else:
			tell(objective())
	elif kind in ["chest", "secret"]:
		collect(p)
	elif tile == down() and not final():
		# Reaching the way on completes the level. The choice can be put off
		# and taken up again here without a second payout.
		complete()
		dialog = "onward"
	else:
		tell(hint())


func unseal():
	state.unlocked = true
	remove_mark(gate())
	reveal()
	tell(state.words.opened)
	sound(164)


func collect(p):
	var kind = state.marks.get(p, "")
	if kind == "key":
		state.key = true
		remove_mark(p)
		tell(state.words.took_key)
		sound(660)
	elif kind == "plate":
		# Every seal must be set before the gate opens.
		remove_mark(p)
		state.seals += 1
		if state.seals >= state.objective.needs:
			unseal()
		else:
			tell(state.words.set_seal)
			sound(440)
	elif kind in ["chest", "secret"]:
		remove_mark(p)
		reward(
			kind,
			CACHE_GOLD,
			CACHE_XP,
			# Every other level hides a relic. The rest hide a second draught.
			["Tideglass", "Copper seal"][depth / 2 % 2] if kind == "secret" and depth % 2 else "Healing draught"
		)
		if kind == "chest" or depth % 2 == 0:
			potions += 1
		sound(880)


func move(step, turn):
	if dungeon in BATTLES:
		return tell(objective())
	var old = tile
	super(step, turn)
	if old != tile:
		if not engaged or state.marks.get(tile) in ["key", "plate"]:
			collect(tile)
		if not state.has("steps"):
			state.steps = 0
		state.steps += 1
		if state.steps % 50 == 0:
			fatigue = mini(100, fatigue + 1)


func tick(dt):
	super(dt)
	if done:
		leave(true)
		return
	for i in 4:
		energy[i] = min(energy[i], max_energy())


# Assignments belong to roster identities, including the reserve. The party
# spends from one shared stock, so assigning a slot never duplicates an item.
func cycle_supply(i, slot):
	if engaged or identity(i) < 0:
		return
	var belt = supplies[identity(i)]
	belt[slot] = SUPPLY_TYPES[(SUPPLY_TYPES.find(belt[slot]) + 1) % SUPPLY_TYPES.size()]
	if home:
		save_trip("auto")


func reset_combat():
	super()
	used_supplies.clear()


func ready_slot(i, item):
	for slot in 2:
		if supplies[identity(i)][slot] == item and not used_supplies.has(Vector2i(i, slot)):
			return slot
	return -1


func supply_error(i, slot):
	var item = supplies[identity(i)][slot]
	if not item:
		return "Empty   •   Open I to assign a consumable"
	if hp[i] <= 0:
		return "Fallen heroes cannot use supplies"
	if engaged and (not available(i) or ally_pick):
		return "Requires " + HEROES[i] + "’s turn and a free action"
	if used_supplies.has(Vector2i(i, slot)):
		return "Used   •   Refills after combat if in stock"
	if item == DRAUGHT:
		if potions < 1:
			return "No draughts left"
		if hp[i] >= HP[i]:
			return HEROES[i] + " is at full health"
	else:
		if not smoke:
			return "No smoke left   •   Rest at the Inn"
		if not engaged:
			return "Smoke   •   Escape during combat with a clear path"
		if not odds():
			return "Smoke needs an open escape route"
	return ""


func use_supply(i, slot):
	var reason = supply_error(i, slot)
	if reason:
		return tell(reason)
	if supplies[identity(i)][slot] == DRAUGHT:
		drink(i, slot)
	else:
		flee(true)


func flee(use_smoke = false):
	if use_smoke and has_turn():
		var h = active_hero()
		if ready_slot(h, SMOKE) < 0:
			return tell("No smoke equipped")
		if not available(h) or ally_pick:
			return tell("Finish or cancel the current action first")
	var in_battle = engaged and dungeon in BATTLES
	super(use_smoke)
	if in_battle and not engaged:
		leave()


# P gives a draught to the most wounded ally. Card clicks target the owner.
func draught_power():
	return 55 if 1 in upgrades else 40


func drink(who = -1, slot = -1):
	if potions < 1:
		return tell("No draughts left")
	var giver = active_hero()
	if engaged:
		if not available(giver) or ally_pick:
			return tell("A ready hero must give the draught")
		if slot < 0:
			slot = ready_slot(giver, DRAUGHT)
		if slot < 0:
			return tell("No ready draught slot on " + HEROES[giver])
	if who < 0:
		for i in 4:
			if hp[i] > 0 and hp[i] < HP[i] and (who < 0 or HP[i] - hp[i] > HP[who] - hp[who]):
				who = i
	if who < 0 or hp[who] <= 0 or hp[who] >= HP[who]:
		return tell("No wounds to mend")
	if engaged:
		used_supplies[Vector2i(giver, slot)] = true
	else:
		giver = who
	combat_log.event(self, "action", HEROES[giver], HEROES[who], {"move": "Draught", "slot": slot + 1})
	potions -= 1
	var before = hp[who]
	hp[who] = min(HP[who], hp[who] + draught_power())
	combat_log.event(self, "heal", HEROES[giver], HEROES[who], {"move": "Draught", "hp": hp[who] - before})
	sound("heal")
	effect(
		"card",
		{"hero": who, "text": "+%d" % (hp[who] - before), "hue": Color.GREEN_YELLOW, "glow": true},
		1.
	)
	tell("Draught   •   " + HEROES[who])
	if engaged:
		finish(giver, .35)


const DEFAULT_NAMES = ["Brom", "Vera", "Orrin", "Nia", "Ash"]
# Total adventurers on the books, party and bench together.
const ROSTER_CAP = 8
const RECRUIT_NAMES = [
	"Brom", "Vera", "Orrin", "Nia", "Ash", "Edda", "Corin", "Hale", "Wren", "Mira",
	"Silas", "Bryn", "Odo", "Kael", "Ilsa", "Rook", "Fenn", "Talia", "Garth", "Petra",
	"Iven", "Sela", "Doran", "Quill", "Maren", "Tove", "Arlo", "Rhea", "Bram", "Lune"
]
const RECRUIT_HINT = "Recruit four adventurers at the Guild Hall"
const RACES = ["Human", "Elf", "Dwarf", "Halfling"]
const ATTRS = ["STR", "DEX", "CON", "INT", "WIS", "CHA", "LCK"]
const PERKS = {
	"Vigor": "+12 max HP", "Precision": "+2 damage", "Iron skin": "−2 incoming damage",
	"Quick hands": "+8 DEX", "Discipline": "+7 primary", "Resilience": "+9 CON"
}
const BUILDINGS = ["Training Grounds", "Apothecary", "Jeweler"]
const PRICES = [65, 90, 100]
# Guild Hall selection: a hired hero by career index, or a recruit by place in
# the pool. At most one is set.
var member = -1
var candidate = -1
var editing_name = false
var draft_name = ""


func hero_name(id):
	return careers[id].get("name", DEFAULT_NAMES[id % DEFAULT_NAMES.size()])


func party_ready():
	return not party.has(-1)


# Hired heroes outside the party.
func bench():
	return range(careers.size()).filter(func(id): return id not in party)


# Race, portrait and attributes stay open until a hero's first expedition.
func editable(id):
	return id >= 0 and not careers[id].get("veteran", false)


func portrait_of(c):
	return c.get("face", c["class"])


func face(i):
	return portrait_of(careers[party[i]])


func cls(i):
	return careers[party[i]]["class"]


func full_charges(i):
	return 5 if party[i] >= 0 and role(i) >= 2 else 0


func new_recruit(rng, k, taken = []):
	taken = taken + careers.map(func(c): return c.name) + recruits.map(func(c): return c.name)
	var names = RECRUIT_NAMES.filter(func(n): return n not in taken)
	return {
		"class": k,
		"name": names[rng.randi_range(0, names.size() - 1)],
		"race": rng.randi_range(0, RACES.size() - 1),
		"face": k,
		"seed": rng.randi(),
		"xp": 0,
		"stress": 0,
		"injury": 0,
		"practice": 0
	}


# A fresh pool every day. It always holds one of each class plus one more, so a
# balanced party is always on offer, but duplicates are the player's call.
func refresh_recruits():
	var rng = RandomNumberGenerator.new()
	rng.seed = hash([world_seed, day, "recruits"])
	var classes = range(CLASSES.size())
	classes.append(rng.randi_range(0, CLASSES.size() - 1))
	recruits = []
	var taken = []
	while classes:
		var c = new_recruit(rng, classes.pop_at(rng.randi_range(0, classes.size() - 1)), taken)
		taken.append(c.name)
		recruits.append(c)
	candidate = -1


# Add a hero to the roster and give them the first empty party slot, if any.
func sign_on(c):
	c = c.duplicate(true)
	careers.append(c)
	equipment.append(-1)
	supplies.append([DRAUGHT, SMOKE])
	alternate.append(false)
	cast_cd.append(0)
	var id = careers.size() - 1
	var slot = party.find(-1)
	if slot >= 0:
		seat(id, slot)
	return id


# The classic four at their classes' base attributes. Tests and balance runs
# start here instead of recruiting.
func hire_starters():
	for k in 4:
		sign_on({"class": k, "name": DEFAULT_NAMES[k], "xp": 0, "stress": 0, "injury": 0, "practice": 0})


func hire(n):
	if n < 0 or n >= recruits.size():
		return
	if careers.size() >= ROSTER_CAP:
		return tell("Roster full   •   %d adventurers" % ROSTER_CAP)
	var c = recruits.pop_at(n)
	var id = sign_on(c)
	member = id
	candidate = -1
	report = "%s the %s %s" % [c.name, CLASSES[c["class"]], "joins the party" if id in party else "waits on the bench"]
	tell(("Party complete   •   Embark from the Reach map" if party_ready() and id in party else report))


# Put a hired hero into a party slot. Whoever held it moves to the bench and
# keeps their health and charges there.
func seat(id, slot):
	if party[slot] >= 0:
		unseat(slot)
	party[slot] = id
	var c = careers[id]
	roster()
	hp[slot] = mini(c.get("hp", HP[slot]), HP[slot])
	ghost[slot] = hp[slot]
	energy[slot] = max_energy()
	mana[slot] = 100.
	cooldown[slot] = 0
	venom[slot] = 0.
	charges[slot] = c.get("charges", full_charges(slot))
	c.erase("hp")
	c.erase("charges")


func unseat(slot):
	var c = careers[party[slot]]
	c.hp = hp[slot]
	c.charges = charges[slot]
	party[slot] = -1
	hp[slot] = 0
	ghost[slot] = 0.
	charges[slot] = 0
	roster()


func stat_roll(c, roll):
	var values = STATS[c["class"]].duplicate()
	# Recruits carry their own seed, so no two roll alike. Heroes from older
	# saves keep their class's base set.
	if roll > 0 or c.has("seed"):
		var rng = RandomNumberGenerator.new()
		rng.seed = hash([c.seed, roll]) if c.has("seed") else hash([world_seed, c["class"], roll])
		for n in values.size():
			values[n] += rng.randi_range(-4, 4)
	return values


# Every level takes the same XP_PER_LEVEL.
static func level_of(points):
	return 1 + points / XP_PER_LEVEL


# XP still needed for the next level.
static func to_next(points):
	return XP_PER_LEVEL - points % XP_PER_LEVEL


func pending_perk(id):
	var c = careers[id]
	return level_of(c.xp) - 1 > c.get("perks", []).size()


func offers(id):
	var c = careers[id]
	var chosen = c.get("perks", [])
	var pool = PERKS.keys().filter(func(k): return k not in chosen)
	var rng = RandomNumberGenerator.new()
	rng.seed = hash([world_seed, id, chosen.size()])
	var result = []
	while pool:
		result.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	if c.get("rerolled", false):
		result.reverse()
	return result.slice(0, 3)


func guild_action(cmd):
	var c = careers[member] if member >= 0 else {}
	editing_name = false
	if cmd.begins_with("member"):
		member = int(cmd.substr(6))
		candidate = -1
	elif cmd.begins_with("pool"):
		candidate = int(cmd.substr(4))
		member = -1
	elif cmd.begins_with("hire"):
		hire(int(cmd.substr(4)))
	elif cmd == "map":
		if not party_ready():
			return tell(RECRUIT_HINT)
		editing_name = false
		dialog = "map"
		return
	elif cmd == "bench" and member in party:
		unseat(party.find(member))
		tell(hero_name(member) + " moves to the bench")
	elif cmd == "join" and member >= 0 and member not in party:
		if party_ready():
			return tell("Party full   •   Choose who to replace")
		seat(member, party.find(-1))
		tell(hero_name(member) + " joins the party")
	elif cmd.begins_with("replace") and member >= 0 and member not in party:
		var slot = int(cmd.substr(7))
		var out = hero_name(party[slot])
		seat(member, slot)
		tell("%s replaces %s" % [hero_name(member), out])
	elif cmd.begins_with("pos") and member in party:
		var at = order.find(party.find(member))
		var to = int(cmd.substr(3))
		var other = order[to]
		order[to] = order[at]
		order[at] = other
	elif cmd.begins_with("build"):
		var n = int(cmd.right(1))
		if not milestone(n) or n in upgrades:
			return
		if gold < PRICES[n]:
			return tell("Not enough gold")
		gold -= PRICES[n]
		upgrades.append(n)
		if n == 2:
			gems += 1
		tell(BUILDINGS[n] + " upgraded")
	elif cmd == "socket" and 2 in upgrades:
		if member < 0:
			return tell("Select a hero first")
		var item = equipment[member]
		if item < 0 or gems < 1 or items[item].get("socket", false):
			return tell("Equip an unsocketed relic and bring one gem")
		gems -= 1
		items[item].power += 2
		items[item].socket = true
		tell(items[item].name + "   •   +2 power")
	elif member < 0:
		pass
	elif cmd == "reroll" and pending_perk(member) and not c.get("rerolled", false):
		c.rerolled = true
	elif cmd in PERKS and pending_perk(member) and cmd in offers(member):
		c.perks = c.get("perks", []) + [cmd]
		c.rerolled = false
		if cmd == "Vigor":
			var slot = party.find(member)
			roster()
			if slot >= 0:
				if hp[slot] > 0:
					hp[slot] += 12
			elif c.has("hp") and c.hp > 0:
				c.hp += 12
	elif cmd == "name":
		editing_name = true
		draft_name = ""
	elif editable(member):
		if cmd == "portrait":
			c.face = (portrait_of(c) + 1) % 5
		elif cmd == "race":
			c.race = (c.get("race", 0) + 1) % RACES.size()
		elif cmd.begins_with("roll"):
			c.roll = int(cmd.right(1))
		elif cmd == "refund":
			c.bonus = []
		elif cmd in ATTRS and c.get("bonus", []).size() < 3:
			c.bonus = c.get("bonus", []) + [ATTRS.find(cmd)]
	save_trip("auto")


func guild_key(ev):
	if not editing_name:
		if ev.keycode == KEY_ESCAPE:
			service("cancel")
		elif ev.keycode == KEY_ENTER:
			service("map")
		return
	if ev.keycode == KEY_ESCAPE:
		editing_name = false
	elif ev.keycode == KEY_ENTER and draft_name:
		for id in careers.size():
			if id != member and hero_name(id).to_lower() == draft_name.to_lower():
				return tell("That name is taken")
		careers[member].name = draft_name
		editing_name = false
		roster()
		save_trip("auto")
	elif ev.keycode == KEY_BACKSPACE:
		draft_name = draft_name.left(-1)
	elif ev.unicode >= 32 and draft_name.length() < 6:
		var next = draft_name + String.chr(ev.unicode)
		if next.is_valid_identifier() and hud.font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= 57:
			draft_name = next


func roster():
	for i in 4:
		var id = party[i]
		HEROES[i] = hero_name(id) if id >= 0 else ""
		HP[i] = capacity(id) if id >= 0 else 0


func service(cmd):
	if dialog == "guild" and cmd != "cancel":
		return guild_action(cmd)
	if dialog == "map":
		if cmd in PLACES:
			return choose(cmd)
		if cmd.begins_with("level") and chosen:
			return visit(chosen, int(cmd.substr(5)))
	match cmd:
		"guild":
			editing_name = false
			dialog = "guild"
			if member >= careers.size():
				member = -1
			if candidate >= recruits.size():
				candidate = -1
			if member < 0 and candidate < 0:
				if party_ready() or not recruits:
					member = party[order[0]]
				else:
					candidate = 0
		"map":
			if not party_ready():
				return tell(RECRUIT_HINT)
			chosen = ""
			dialog = "map"
		"salvage":
			salvage = (salvage + 1) % FILTERS.size()
			save_trip("auto")
		"rest":
			rest()
		"confirm":
			var action = dialog
			dialog = ""
			if action == "onward":
				onward()
			elif action == "leave":
				leave()
			elif action == "seed" and seed_text:
				var replacement = get_script().new()
				replacement.world_seed = int(seed_text)
				replacement.saving = false
				get_tree().root.add_child(replacement)
				get_tree().current_scene = replacement
				replacement.combat_log.path = combat_log.path
				replacement.slot_path = slot_path
				replacement.saving = saving
				replacement.save_trip("auto")
				queue_free()
		"cancel":
			# Esc on the Reach map closes the level picker first.
			if dialog == "map" and chosen:
				chosen = ""
			else:
				dialog = ""
		"close":
			chosen = ""
			dialog = ""
		"onward":
			onward()
		"return":
			dialog = ""
			leave()
		"seed":
			seed_text = str(randi_range(10000, 99999))
			dialog = "seed"
		"repair":
			if wear == 0:
				return tell("Gear is fully repaired")
			var metal = mini(materials, ceili(wear / 5.0))
			var cost = maxi(0, wear - metal * 5)
			if gold < cost:
				return tell("Not enough gold")
			materials -= metal
			gold -= cost
			wear = 0
			report = "Equipment repaired"
		"buy":
			if gold < 10:
				return tell("Draughts cost 10 gold")
			potions += 1
			gold -= 10
			report = "Healing draught purchased"
		"heal":
			if gold < 15:
				return tell("Treatment costs 15 gold")
			if hp == HP and not careers.any(func(c): return c.injury > 0):
				return tell("Party at full health")
			for c in careers:
				c.injury = 0
			roster()
			for id in bench():
				careers[id].erase("hp")
			gold -= 15
			hp = HP.duplicate()
			report = "Party treated"
	if home and not dialog and not is_queued_for_deletion():
		save_trip("auto")


func save_trip(slot):
	if not saving:
		return
	if engaged and slot != "auto":
		return tell("Cannot save during combat")
	stash()
	var data = {"version": SAVE_VERSION}
	for key in FIELDS:
		data[key] = get(key)
	var path = slot_path + "." + slot
	var file = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return tell("Save failed")
	file.store_var(data)
	file.flush()
	var ok = file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		return tell("Save failed")
	if slot != "auto":
		tell("Game saved")


func load_trip(slot):
	var file = FileAccess.open(slot_path + "." + slot, FileAccess.READ)
	if not file:
		return tell("No save in this slot")
	var data = file.get_var(false)
	if not data is Dictionary or data.get("version") != SAVE_VERSION or not data.has_all(FIELDS):
		return tell("Invalid save")
	combat_log.finish(self, "reload")
	dispose()
	for key in FIELDS:
		set(key, data[key])
	member = -1
	candidate = -1
	roster()
	cleared = won
	if not home:
		enter(tile, facing)
	tell("Game restored")


func _process(dt):
	if home:
		notice -= dt
	if not home and not dialog and not full_map and not sheet and not page and not help:
		tick(min(dt, .1))
	else:
		hud.position = Vector2.ZERO
	hud.queue_redraw()


func _input(ev):
	if not ev is InputEventKey or not ev.pressed or ev.echo:
		return
	var k = ev.keycode
	if dialog == "guild":
		return guild_key(ev)
	if dialog:
		if k == KEY_ESCAPE:
			service("cancel")
		elif dialog == "map":
			if k == KEY_S:
				service("salvage")
			elif chosen and k >= KEY_1 and k < KEY_1 + Layout.FLOORS:
				service("level%d" % (k - KEY_0))
			elif not chosen and k >= KEY_1 and k < KEY_1 + PLACES.size():
				service(PLACES[k - KEY_1])
		elif dialog == "onward" and k == KEY_X:
			service("return")
		elif k == KEY_ENTER:
			service("confirm")
		elif dialog == "seed":
			if k == KEY_BACKSPACE:
				seed_text = seed_text.left(-1)
			elif k >= KEY_0 and k <= KEY_9 and seed_text.length() < 9:
				seed_text += str(k - KEY_0)
		return
	if sheet:
		if k in [KEY_I, KEY_ESCAPE]:
			sheet = false
		if k >= KEY_1 and k <= KEY_4:
			focused = k - KEY_1
		if k == KEY_ENTER and not engaged:
			cycle_item()
		return
	if page:
		menus(k)
		return
	if k == KEY_I and not full_map and not help:
		if not party_ready():
			return tell(RECRUIT_HINT)
		sheet = true
		return
	if full_map:
		if k in [KEY_M, KEY_ESCAPE]:
			full_map = false
		return
	if not help and menus(k):
		return
	if k == KEY_F9:
		return load_trip("quick")
	if k == KEY_F5:
		return save_trip("quick")
	if home:
		if k == KEY_G:
			service("guild")
		if k in [KEY_ENTER, KEY_M]:
			service("map")
		return
	if not help:
		if k == KEY_X:
			if engaged:
				return flee()
			if won:
				leave()
			else:
				dialog = "leave"
			return
		if k == KEY_M and dungeon not in BATTLES:
			full_map = true
		if k == KEY_F:
			interact()
		if k == KEY_P:
			drink()
	super(ev)


func attributes(i):
	return stats(identity(i))


func training(i):
	return mini(24, careers[identity(i)].practice / 2)


func zone():
	if dungeon in ARENAS:
		return ZONES[ARENAS.find(dungeon)]
	return title(dungeon, depth + 1)


# The type of the room the party stands in, in sentence case. Empty in a
# corridor and in the vault and arenas, which have no rooms.
func room_name():
	var r = cells.room_of.get(tile, -1)
	if r < 0:
		return ""
	var type = state.rooms[r].type
	return type[0].to_upper() + type.substr(1)


# A dungeon level's name, counted from 1.
func title(place, n):
	return Layout.Dungeons.title(place, n)


func on_retreat_step(p):
	if state.marks.get(p) in ["plate", "key"]:
		collect(p)


func start():
	return state.start


func gate():
	return state.gate


func down():
	return state.down


# Odd levels hang a portcullis over the landing room. The rest hide a floor trap.
func portcullis():
	return depth % 2 == 1


func setup_hazard():
	trigger_tile = state.trap
	hazard = cells.anchor(cells.world(trigger_tile))
	if state.get("sprung", false):
		return
	if portcullis():
		# The gate hangs across the way the watch comes.
		if state.foes[0][1].y == trigger_tile.y:
			hazard.rotation.y = PI / 2
		cells.arch(hazard.position, hazard.rotation.y)
		for n in range(-4, 5):
			cells.block(hazard, Vector3(n * .34, 3.36, 0), Vector3(.09, 1.5, .1), 4)
	else:
		var iron = cells.materials[4].duplicate()
		iron.albedo_color = Color("653829")
		var ember = cells.materials[5].duplicate()
		ember.emission_energy_multiplier = .64
		for n in range(-2, 3):
			var bar = cells.block(hazard, Vector3(0, .045, n * .35), Vector3(2.2, .06, .13), 4)
			bar.material_override = iron
			for x in [-.94, .94]:
				var mark = cells.block(hazard, Vector3(x, .08, n * .35), Vector3(.13, .02, .09), 5)
				mark.material_override = ember
	cells.light_at(hazard.position + Vector3.UP * .35, Color("ff6a28"), 2., 2.1)


func hazard_ready():
	return (
		not state.get("sprung", false)
		and occupied(trigger_tile)
		and tile + Cells.DIR[facing] == trigger_tile
	)


func trigger_hazard():
	if not choice() or not hazard_ready():
		return tell("Face an occupied trap to trigger it")
	var i = active_hero()
	if not available(i):
		return tell("Finish or cancel the cast first")
	combat_log.event(self, "action", HEROES[i], "", {"move": "Trap"})
	state.sprung = true
	var tween = hazard.create_tween()
	if portcullis():
		tween.tween_property(hazard, "position:y", -1.9, .14)
		tween.tween_property(hazard, "position:y", 0., .55)
	else:
		tween.tween_property(hazard, "position:y", .85, .11)
		tween.tween_property(hazard, "position:y", -.2, .35)
	blow = "Trap"
	for e in enemies:
		if e.tile == trigger_tile and e.hp > 0:
			damage_enemy(e, 80, i, "Trap")
			chip(e, BREAK.Trap)
	finish(i, .45)


func identity(i):
	return party[i]


func capacity(id):
	return vitality(careers[id])


func vitality(c):
	return BASE_HP[c["class"]] + LEVEL_HP * (level_of(c.xp) - 1) - c.injury + (12 if "Vigor" in c.get("perks", []) else 0)


func fallen(i):
	var c = careers[identity(i)]
	c.injury = mini(30, c.injury + 10)
	HP[i] = capacity(identity(i))
	hp[i] = mini(hp[i], HP[i])


func stats(id):
	return profile(careers[id])


func profile(c):
	var primary = PRIMARY[c["class"]]
	var result = stat_roll(c, c.get("roll", 0))
	var race = c.get("race", 0)
	if race:
		result[[0, 1, 2, 6][race]] += 4
		result[0] -= 2
	for n in c.get("bonus", []):
		result[n] += 1
	var perks = c.get("perks", [])
	if "Quick hands" in perks:
		result[1] += 8
	if "Discipline" in perks:
		result[primary] += 7
	if "Resilience" in perks:
		result[2] += 9
	result[primary] += c.practice / 4
	return result


func attack_bonus(i):
	var id = identity(i)
	var c = careers[id]
	var item = equipment[id]
	var bonus = items[item].power if item >= 0 and not items[item].guard and wear < 100 else 0
	if item >= 0 and items[item].name == "Sunstring" and weapon(i) not in ["Bow", "Sling"]:
		bonus = 0
	if "Precision" in c.get("perks", []):
		bonus += 2
	return bonus + LEVEL_POWER * (level_of(c.xp) - 1) + (stats(id)[PRIMARY[c["class"]]] - 45) / 3 - c.stress / 25


func reduce_damage(i, amount):
	var id = identity(i)
	var item = equipment[id]
	var armor = items[item].power if item >= 0 and items[item].guard and wear < 100 else 0
	if "Iron skin" in careers[id].get("perks", []):
		armor += 2
	return maxi(1, amount - armor - (stats(id)[2] - 35) / 6)


func practice(i, enemy, a):
	var c = careers[identity(i)]
	if not support(a) and enemy and enemy.reward >= 0:
		var key = node_key(dungeon, "skill/%d/%d" % [depth, enemy.reward])
		if practiced.get(key, 0) < 10:
			practiced[key] = practiced.get(key, 0) + 1
			c.practice += 1


func cycle_item():
	var id = identity(focused)
	if items.is_empty() or id < 0:
		return
	var next = (equipment[id] + 2) % (items.size() + 1) - 1
	if next >= 0:
		var prev = equipment.find(next)
		if prev >= 0:
			equipment[prev] = -1
	equipment[id] = next
	if home:
		save_trip("auto")
