extends SceneTree
var g


# The test steps the game itself, so every capture shows an exact moment.
func capture(title):
	for i in 4:
		g.hud.queue_redraw()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cache_dir().path_join(title + ".png"))
	print(OS.get_cache_dir().path_join(title + ".png"))


func run(seconds):
	for j in ceili(seconds * 120):
		g.tick(1. / 120.)


# End turns until this hero may act.
func hero_turn(h):
	for n in 8000:
		if g.choice() and g.active_hero() == h:
			return
		if g.choice():
			g.end_turn()
		g.tick(1. / 120.)


# Stand on a floor tile beside an item and look at it, with its room's
# monsters out of the way.
func view_item(item, title):
	var at = item - g.Cells.DIR[0]
	var heading = 0
	for i in 4:
		var p = item - g.Cells.DIR[i] * 2
		if g.cells.walkable(p) and g.cells.walkable(item - g.Cells.DIR[i]):
			at = p
			heading = i
	g.enter(at, heading)
	for e in g.enemies:
		e.sprite.queue_free()
	g.enemies.clear()
	run(.3)
	await capture(title)


# A generated level of a dungeon, by its seed, ready to be entered.
func load_level(place, level, level_seed):
	g.dungeon = place
	g.depth = level - 1
	g.won = false
	g.dialog = ""
	g.state = g.Layout.make(level_seed, place, level - 1)


# Stand at a tile facing a heading, with every monster out of the way.
func stand(at, heading, title):
	g.enter(at, heading)
	for e in g.enemies:
		e.sprite.queue_free()
	g.enemies.clear()
	g.caller = null
	g.target = null
	g.reset_combat()
	run(.3)
	await capture(title)


# Look into the first room of a type from its far corner, the way a party that
# has crossed the room would see it.
func view_room(title, type):
	var f = g.state
	for room in f.rooms:
		if room.type != type:
			continue
		var door = room.doors[0]
		var best = null
		var top = -1.
		for t in room.tiles:
			if t == f.trap or f.marks.has(t):
				continue
			var shut = []
			for i in 4:
				if not room.tiles.has(t + g.Cells.DIR[i]):
					shut.append(i)
			if shut.size() < 2:
				continue
			for i in 4:
				if i in shut:
					continue
				var run = 0
				var p = t + g.Cells.DIR[i]
				while room.tiles.has(p):
					run += 1
					p += g.Cells.DIR[i]
				var score = run * 3 + Vector2(t).distance_to(Vector2(door))
				if score > top:
					top = score
					best = [t, i]
		await stand(best[0], best[1], title)
		return
	push_error("No %s in %s level %d" % [type, f.place, f.level + 1])
	missing += 1


# Down a corridor towards a doorway: the way on, or a way into a side room.
func view_doorway(title, on_route):
	var f = g.state
	var route = ["entrance", "path", "stair"]
	for link in f.links:
		var both = route.has(f.rooms[link.rooms[0]].role) and route.has(f.rooms[link.rooms[1]].role)
		if both != on_route or link.gate or link.tiles.size() < 2:
			continue
		var heading = g.Cells.DIR.find(link.tiles[0] - link.tiles[1])
		var k = 2 if link.tiles.size() > 2 and link.tiles[1] - link.tiles[2] == link.tiles[0] - link.tiles[1] else 1
		await stand(link.tiles[k], heading, title)
		return
	push_error("No doorway to view in %s level %d" % [f.place, f.level + 1])
	missing += 1


func reveal_all():
	for y in g.state.plan.size():
		for x in g.state.plan.size():
			if g.state.plan[y][x] == ".":
				g.seen[Vector2i(x, y)] = true


# Every room type of a dressed level, then its doorways, items and stair.
func tour(place, level, level_seed, tag, types, items = true):
	load_level(place, level, level_seed)
	for type in types:
		await view_room("dress-%s-%s" % [tag, type.replace(" ", "-").replace("'", "")], type)
	await view_doorway("dress-%s-doorway" % tag, true)
	await view_doorway("dress-%s-side-door" % tag, false)
	if items:
		await view_item(g.state.objective.items[0], "dress-%s-item" % tag)
	await view_item(g.state.down, "dress-%s-stair" % tag)
	reveal_all()
	g.full_map = true
	await capture("dress-%s-map" % tag)
	g.full_map = false
	g.seen.clear()


var missing = 0


func _initialize():
	await process_frame
	g = load("res://scripts/trip.gd").new()
	g.saving = false
	g.combat_rng.seed = 42
	g.world_seed = 75349
	root.add_child(g)
	g.set_process(false)
	await capture("hearthwatch-empty")
	g.service("guild")
	await capture("guild-recruit")
	g.service("hire0")
	g.service("hire0")
	await capture("guild-half")
	g.service("cancel")
	g.free()
	g = load("res://scripts/trip.gd").new()
	g.saving = false
	g.combat_rng.seed = 42
	g.world_seed = 75349
	root.add_child(g)
	g.set_process(false)
	g.hire_starters()
	await capture("hearthwatch-play")
	g.sheet = true
	await capture("supply-sheet")
	g.sheet = false
	g.service("guild")
	await capture("guild-create")
	g.service("cancel")
	g.service("map")
	await capture("reach-map")
	g.service("Brine Cells")
	await capture("level-picker")
	g.service("cancel")
	g.service("cancel")
	g.depart()
	run(.3)
	await capture("cells-play")
	g.full_map = true
	await capture("cells-map")
	# The whole level at once, as if every tile had been seen.
	var seen_before = g.seen.duplicate()
	for y in g.state.plan.size():
		for x in g.state.plan.size():
			if g.state.plan[y][x] == ".":
				g.seen[Vector2i(x, y)] = true
	await capture("cells-map-revealed")
	g.seen.clear()
	g.seen.merge(seen_before)
	g.full_map = false
	# The gate seen from the corridor before it, and the key from beside it.
	g.enter(g.state.gate_from, g.state.gate_heading)
	run(.3)
	await capture("cells-gate")
	g.enter(g.start(), g.state.heading)
	await view_item(g.state.objective.items[0], "cells-key")
	# Step onto the trap tile beside the floor's watch.
	var f = g.state
	g.enter(f.trap, g.Cells.DIR.find(f.foes[0][1] - f.trap))
	run(4)
	hero_turn(0)
	await capture("cells-turn")
	var foe = g.target
	var life = foe.hp
	g.press(0)
	run(.1)
	await capture("cells-swing")
	for n in 200:
		if foe.hp != life:
			break
		g.tick(1. / 120.)
	await capture("cells-impact")
	run(.2)
	await capture("cells-number")
	for n in 4000:
		if g.enemies.any(func(e): return e.lunge > e.reach * .8):
			break
		if g.choice():
			g.end_turn()
		g.tick(1. / 120.)
	await capture("cells-lunge")
	hero_turn(3)
	g.hp[0] = 40
	g.press(1)
	await capture("mend-pick")
	g.ally_pick = ""
	hero_turn(2)
	g.press(2)
	run(.5)
	hero_turn(2)
	await capture("cells-channel")
	g.cancel_cast(2)
	hero_turn(2)
	g.target.hp = 110
	g.target.guard = 3
	g.hud.chip_focus = 3
	g.hud.action_focus = 6
	await capture("cells-break-preview")
	g.press(1)
	run(.75)
	await capture("cells-stagger")
	run(1.5)
	hero_turn(0)
	await capture("cells-staggered")
	# Turn away: the foes are out of view and one of them lands a blow.
	for side in ["left", "rear", "right", ""]:
		g.facing = posmod(g.facing + 1, 4)
		g.goal_angle -= PI / 2
		g.start_pos = null
		g.cells.cam.position = g.eye()
		g.cells.cam.rotation.y = g.goal_angle
		g.fx.clear()
		if side:
			# A defending hero can slip the blow, and then nothing shows.
			g.guarding.clear()
			g.impact(g.enemies.filter(g.adjacent)[0], false)
			g.freeze = 0.
			g.fx = g.fx.filter(func(f): return f.kind == "side")
			await capture("cells-threat-" + side)
			g.fx[0].t = 2.
			await capture("cells-watch-" + side)
	g.help = true
	await capture("cells-help")
	g.help = false
	g.page = "Bestiary"
	await capture("cells-book")
	g.page = ""
	g.hp = g.HP.duplicate()
	await view_item(g.state.down, "cells-stair")
	g.enter(g.state.down, g.state.down_heading)
	g.interact()
	await capture("level-complete")
	g.service("cancel")
	# A level with two seals, seen whole, and one of its seals.
	g.dialog = ""
	g.won = false
	g.depth = 2
	for attempt in 40:
		g.build()
		if g.state.objective.kind == "seals":
			break
	g.enter(g.start(), g.state.heading)
	run(.3)
	await capture("sluice-play")
	for y in g.state.plan.size():
		for x in g.state.plan.size():
			if g.state.plan[y][x] == ".":
				g.seen[Vector2i(x, y)] = true
	g.full_map = true
	await capture("sluice-map-revealed")
	g.full_map = false
	await view_item(g.state.objective.items[0], "sluice-seal")
	g.depth = g.Layout.FLOORS - 1
	g.won = false
	g.build()
	g.enter(Vector2i(7, 6), 0)
	run(3)
	hero_turn(0)
	await capture("gaoler-play")
	g.full_map = true
	await capture("vault-map")
	# Rooms dressed by their type, in both dungeons: each signature room and
	# at least two ordinary types, the doorways, an objective item and the stair.
	await tour("Brine Cells", 1, 2, "cells1", ["flooded lock", "cistern", "guardroom", "landing", "stairwell"])
	await tour("Brine Cells", 2, 1, "cells2", ["weighing hall", "store", "counting room", "cell"])
	await tour("Brine Cells", 3, 1, "cells3", ["sluice channels", "pump room", "store", "cistern"])
	await tour("Brine Cells", 4, 2, "cells4", ["cell block", "oubliette", "cell", "guardroom"], false)
	# The warden's room, lit as an objective room.
	await view_item(g.state.groups[g.state.objective.warden].tile, "dress-cells4-warden")
	await tour("Beacon Stair", 1, 2, "beacon1", ["shutter hall", "lamp store", "watch room", "workshop"])
	await tour("Beacon Stair", 2, 2, "beacon2", ["lantern walk", "gallery", "landing", "stairwell"])
	await tour("Beacon Stair", 3, 1, "beacon3", ["oil store", "cistern", "lamp store", "workshop"])
	await tour("Beacon Stair", 4, 1, "beacon4", ["lens gallery", "keeper's quarters", "gallery", "workshop"])
	# A long purse must still fit the header, in a level and in an arena.
	var purse = [g.gold, g.carried]
	g.gold = 12480
	g.carried = 3620
	g.enter(g.start(), g.state.heading)
	run(.3)
	await capture("dress-header-long")
	g.gold = purse[0]
	g.carried = purse[1]
	g.dispose()
	g.home = true
	g.won = true
	g.beaten = ["Brine Cells", "Ore Barge", "Pump House"]
	g.deepest["Brine Cells"] = 3
	g.barge = false
	g.careers[0].xp = 500
	g.careers[1].xp = 1500
	g.service("guild")
	await capture("guild-perks")
	g.service("cancel")
	g.service("map")
	await capture("upper-reach")
	g.service("Brine Cells")
	await capture("level-picker-refusal")
	g.service("close")
	g.gold = 12480
	g.carried = 3620
	for place in g.ARENAS:
		g.dungeon = place
		g.depth = 0
		g.build()
		g.won = false
		g.enter(Vector2i(7, g.state.foes[0][1].y + 1), 0)
		run(.4)
		await capture("arena-" + str(g.ARENAS.find(place)))
	g.free()
	await create_timer(.65).timeout
	quit(1 if missing else 0)
