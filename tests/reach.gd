extends "res://tests/balance.gd"

const Trip = preload("res://scripts/trip.gd")


# A whole Reach route with real fights: a dungeon to its boss, then a stop and
# the arenas to the Tide Bell.
func actual_route(start, branch):
	dungeon = start
	policy = "smart"
	fights = []
	setup(1, 1)
	assert(play_dungeon(), start + " played to its boss")
	g.leave()
	assert(g.deepest[start] == 5 and start in g.beaten)
	g.service("guild")
	g.service("hire0")
	assert(g.bench() == [4])
	g.service("build0")
	g.service("cancel")
	assert(0 in g.upgrades)
	g.rest()
	g.visit("Fog Buoy" if start == "Brine Cells" else "Stranded Crew")
	assert(g.engaged)
	fight()
	assert(g.won)
	print("PASS ", g.dungeon, " ", fights.back())
	g.leave()
	for place in ["Pump House", branch, "The Tide Bell"]:
		assert(place in g.routes())
		g.rest()
		g.service("repair")
		g.visit(place)
		assert(not g.home and g.state.has("arena"), place + " entered")
		walk(Vector2i(7, 5))
		for i in 20:
			if g.home or g.won:
				break
			advance(1)
			fight()
		assert(g.won and not g.home, place)
		g.leave()
	assert(g.routes().size() == 8 and "The Tide Bell" in g.beaten)
	assert(g.careers[4].xp > 0)
	if start == "Beacon Stair":
		assert(g.careers[5]["class"] == 4 and g.careers[5].xp > 100 and g.bench() == [4, 5])
	var levels = g.party.map(func(id): return g.level_of(g.careers[id].xp))
	print("PASS ", start, " / ", branch, " to Tide Bell   actions=", int(mean(fights, "actions") * fights.size()), " levels=", levels, " reserve=", g.careers[4].xp, " relics=", g.bag)
	g.free()


func clear_node(place):
	g.visit(place)
	assert(not g.home, place + " entered")
	if place in g.STARTS:
		for n in range(1, Layout.FLOORS):
			g.tile = g.down()
			g.interact()
			assert(g.won and g.dialog == "onward")
			assert(place not in g.beaten and g.routes() == g.STARTS)
			assert(g.deepest[place] == n + 1 and g.milestone(0))
			g.service("return")
			g.load_trip("auto")
			assert(place not in g.beaten and g.routes() == g.STARTS)
			g.visit(place, n + 1)
		assert(g.state.boss and not g.won)
		g.leave()
		assert(place not in g.beaten and g.routes() == g.STARTS)
		g.visit(place, Layout.FLOORS)
	for e in g.enemies:
		if e.kind < 3 and place not in g.BATTLES:
			continue
		g.damage_enemy(e, 9999, 0, "Melee", true)
		if e.kind == 6 and e == g.enemies[0]:
			assert(not g.won)
	g.victory()
	assert(g.won)
	g.leave()


func _initialize():
	await process_frame
	g = Trip.new()
	g.saving = false
	g.slot_path = "user://test_reach_%d" % OS.get_process_id()
	root.add_child(g)
	g.set_process(false)
	g.staged = false
	g.world_seed = 7614
	g.combat_rng.seed = 71
	for place in g.ARENAS:
		var f = Layout.arena(place)
		var reached = Layout.distances(f.plan, null)
		for foe in f.foes:
			assert(reached.has(foe[1]))
			assert(place in g.BATTLES or reached[foe[1]] >= 4)
	g.hire_starters()
	var rng = RandomNumberGenerator.new()
	var ranger = g.new_recruit(rng, 4)
	ranger.race = 0
	g.recruits = [ranger]
	g.service("guild")
	g.service("hire0")
	assert(g.bench() == [4])
	g.service("replace1")
	assert(g.party[1] == 4 and g.bench() == [1] and g.cls(1) == 4)
	g.service("race")
	g.service("roll1")
	for j in 4:
		g.service("DEX")
	assert(g.careers[4].bonus.size() == 3 and g.stats(4)[1] == g.stat_roll(g.careers[4], 1)[1] + 7)
	g.service("cancel")
	g.saving = true
	g.save_trip("start")
	for start in g.STARTS:
		for stop in g.PATHS[start]:
			for branch in g.PATHS["Pump House"]:
				g.load_trip("start")
				assert(g.routes() == g.STARTS)
				clear_node(start)
				assert(g.routes() == g.STARTS + g.PATHS[start])
				if stop in g.BATTLES:
					clear_node(stop)
				else:
					g.visit(stop)
				assert("Pump House" in g.routes() and "Pump House" not in g.beaten)
				clear_node("Pump House")
				assert("Glass Kiln" in g.routes() and "Salt Vault" in g.routes())
				g.visit(branch)
				g.leave()
				assert(branch not in g.beaten and "The Tide Bell" not in g.routes())
				clear_node(branch)
				assert("The Tide Bell" in g.routes())
				g.load_trip("auto")
				assert(g.gems == (3 if branch == "Salt Vault" else 0))
				clear_node("The Tide Bell")
				assert(g.items.back().power == 10)
				# Every location on the way stays open.
				for place in [start, stop, "Pump House", branch, "The Tide Bell"]:
					assert(place in g.routes() and place in g.beaten)
				assert(g.routes().size() == 8)
				g.visit(start, Layout.FLOORS)
				assert(not g.home, "A cleared dungeon can be visited again")
				g.leave()
	print("PASS Eight routes, unlocks by path, elite pair, extraction and saves")
	g.service("guild")
	g.service("member0")
	assert(g.pending_perk(0))
	var offered = g.offers(0)
	g.service("reroll")
	assert(g.offers(0) != offered)
	g.service(g.offers(0)[0])
	for n in 3:
		g.service("build" + str(n))
	var old = g.items[0].power
	g.service("socket")
	g.service("cancel")
	g.load_trip("auto")
	assert(g.upgrades.size() == 3 and g.draught_power() == 55)
	assert(g.items[0].power == old + 2 and g.careers[0].perks.size() == 1)
	assert(g.careers[4].bonus.size() == 3)
	print("PASS Creation, perks, upgrades and socket persistence")
	g.load_trip("start")
	g.saving = false
	g.beaten = ["Brine Cells", "Ore Barge", "Pump House", "Salt Vault"]
	g.visit("The Tide Bell")
	g.tile = Vector2i(7, 6)
	g.detect()
	var diver = g.enemies[0]
	g.enemy_action(diver)
	assert(diver.wind)
	diver.hp = 250
	g.enemy_action(diver)
	assert(diver.phase and not diver.wind and g.enemies.size() == 3)
	for e in g.enemies.slice(1):
		assert(not g.adjacent(e) and e.reward == -1)
	g.gold = 0
	g.leave(true)
	g.rest()
	assert("The Tide Bell" in g.routes())
	g.visit("The Tide Bell")
	assert(g.enemies[0].hp == 585)
	print("PASS Bell transition, free recovery, arena reset")
	for slot in ["start", "auto"]:
		DirAccess.remove_absolute(g.slot_path + "." + slot)
	g.free()
	actual_route("Brine Cells", "Salt Vault")
	actual_route("Beacon Stair", "Glass Kiln")
	await create_timer(.8).timeout
	quit()
