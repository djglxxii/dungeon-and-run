extends SceneTree
# Campaign rules around the Reach map: replays, once-per-campaign rewards,
# XP rates and refusal, unlocking by path, the Ore Barge and the arenas.

const Layout = preload("res://scripts/layout.gd")
var g
var fails = 0


func verify(ok, what):
	if not ok:
		fails += 1
		push_error(what)
	else:
		print("PASS ", what)


# Complete the level's objective on the spot: take the key, set every seal or
# strike down the warden's group, then open the gate.
func open_gate():
	var s = g.state
	if s.objective.kind == "warden":
		for e in g.enemies:
			if e.reward in s.groups[s.objective.warden].members:
				g.damage_enemy(e, 9999, 0, "Melee", true)
		if g.engaged:
			g.victory()
	else:
		for p in s.objective.items:
			g.collect(p)
	if not s.unlocked:
		g.tile = s.gate_from
		g.facing = s.gate_heading
		g.interact()
	return s.unlocked and not g.cells.blocked.has(s.gate)


# Walk a dungeon from level 1 to its boss through the stairs, continuing at
# each one, and stand before the boss.
func boss(place):
	g.visit(place)
	for d in Layout.FLOORS - 1:
		verify(open_gate(), "The %s objective opens the gate" % g.state.objective.kind)
		g.tile = g.down()
		g.interact()
		g.service("confirm")
	verify(g.depth == Layout.FLOORS - 1 and g.deepest[place] == Layout.FLOORS, "Stairs lead to the boss level")
	g.tile = Vector2i(7, 6)
	g.detect()
	verify(g.engaged, "The boss engages")
	return g.enemies[0]


func kill_all():
	for e in g.enemies:
		if e.hp > 0:
			g.damage_enemy(e, 9999, 0, "Melee", true)
	if g.engaged:
		g.victory()


# Everything a level offers: every foe, the chest, the hidden cache and the
# objective. Returns the gold and XP one hero earned.
func full_clear(place, n):
	var gold = g.gold
	var xp = g.careers[0].xp
	g.visit(place, n)
	kill_all()
	if not g.state.boss:
		open_gate()
		for kind in ["chest", "secret"]:
			g.collect(g.state.marks.find_key(kind))
		g.tile = g.down()
		g.interact()
	verify(g.won, "%s level %d cleared" % [place, n])
	var result = [g.gold - gold, g.careers[0].xp - xp]
	print("MEASURE %s level %d full clear: %d gold, %d XP per hero" % [place, n, result[0], result[1]])
	if g.dialog == "onward":
		g.service("return")
	else:
		g.leave()
	return result


func _initialize():
	await process_frame
	g = load("res://scripts/trip.gd").new()
	g.saving = false
	g.slot_path = "user://fork_test_tmp"
	root.add_child(g)
	g.set_process(false)
	g.staged = false
	g.saving = true
	g.world_seed = 1729
	g.hire_starters()
	g.save_trip("start")
	g.cycle_supply(0, 0)
	g.save_trip("belt")
	g.cycle_supply(0, 0)
	g.load_trip("belt")
	verify(g.supplies[0] == [g.SMOKE, g.SMOKE], "Belt survives a reload")
	g.load_trip("start")
	verify(g.supplies.all(func(b): return b == [g.DRAUGHT, g.SMOKE]), "Saves are independent")

	g.visit("Fog Buoy")
	verify(g.home and g.message.contains("locked") and g.routes() == g.STARTS, "Only the two dungeons open at first")
	g.visit("Brine Cells", 2)
	verify(g.home and g.message.contains("locked"), "Level 2 is locked until level 1 is complete")

	# Replays pay again. Practice and relics do not refill.
	for place in g.STARTS:
		g.visit(place)
		g.on_kill(g.enemies[0])
		for i in 12:
			g.practice(0, g.enemies[0], 0)
		g.reward("secret", 32, 10, "Tideglass")
		g.leave()
		verify(g.routes() == g.STARTS, "A retreat opens nothing")
		g.salvage = 3
	# The watch's share: the first of its group to fall.
	var both = 2 * g.CACHE_XP
	for place in g.STARTS:
		both += g.FIGHT_XP / Layout.make(0, place, 0).groups[0].members.size()
	verify(g.careers[0].xp == both and g.careers[0].practice == 20, "Each dungeon pays and trains")
	verify(g.items.size() == 1 and g.equipment[0] == 0 and g.materials >= 3, "First relic kept, second salvaged")
	var metal = g.materials
	for place in g.STARTS:
		g.visit(place)
		g.on_kill(g.enemies[0])
		g.practice(0, g.enemies[0], 0)
		g.reward("secret", 32, 10, "Tideglass")
		g.leave()
	verify(g.careers[0].xp == 2 * both and g.gold == 40 + 4 * (g.FOE_GOLD + g.CACHE_GOLD), "A replay pays gold and XP again")
	verify(g.careers[0].practice == 20, "Practice does not refill on a replay")
	verify(g.items.size() == 1 and g.materials == metal, "A relic is granted once per campaign")
	g.rest()
	g.wear = 10
	g.service("repair")
	verify(g.materials == metal - 2 and g.wear == 0, "Repair spends metal first")
	g.save_trip("switched")

	var keeper = boss("Beacon Stair")
	g.enemy_action(keeper)
	verify(keeper.wind and keeper.phase, "Keeper winds up")
	g.enemy_action(keeper)
	verify(g.enemies.size() == 3 and g.enemies[1].reward == -1, "Keeper lights the beacons")
	g.load_trip("switched")
	verify(g.salvage == 3 and g.materials == metal - 2 and g.home, "Load returns to town")
	g.salvage = 0
	keeper = boss("Beacon Stair")
	g.enemy_action(keeper)
	g.chip(keeper, 7)
	g.enemy_action(keeper)
	verify(not keeper.wind and g.enemies.size() == 1, "A break interrupts the beacons")
	g.damage_enemy(keeper, 999, 0, "Melee")
	verify(g.won and g.bag.has("Sunstring"), "Keeper drops Sunstring")
	g.leave()
	g.load_trip("auto")
	verify(g.routes() == ["Brine Cells", "Beacon Stair", "Fog Buoy", "Stranded Crew"], "Clearing Beacon Stair opens its paths")
	verify(g.deepest["Beacon Stair"] == 5 and g.deepest["Brine Cells"] == 1, "Each dungeon keeps its own deepest level")
	var gold = g.gold
	g.visit("Beacon Stair", 5)
	g.tile = Vector2i(7, 6)
	g.detect()
	g.damage_enemy(g.enemies[0], 999, 0, "Melee")
	verify(g.won and g.bag.count("Sunstring") == 1 and g.gold == gold + 250, "A boss pays again but its relic does not repeat")
	g.leave()
	g.visit("Ore Barge")
	verify(g.home and "Ore Barge" not in g.beaten and g.materials == metal - 2, "Ore Barge stays locked")
	g.save_trip("clear")

	g.visit("Stranded Crew")
	verify(g.engaged and g.careers.size() == 4, "Stranded Crew fight starts")
	kill_all()
	verify(g.won, "Crew deck cleared")
	g.leave()
	g.load_trip("auto")
	var crew = g.careers[4]
	verify(crew["class"] == 4 and crew.xp == 100 and g.bench() == [4], "The rescued Ranger joins the bench")
	verify("Pump House" in g.routes() and "Stranded Crew" in g.routes(), "Locations stay open after a clear")
	gold = g.gold
	g.visit("Stranded Crew")
	kill_all()
	g.leave()
	verify(g.careers.size() == 5 and g.gold == gold + roundi(g.ARENA_GOLD * 1.25), "A second rescue pays but brings no second Ranger")

	g.load_trip("clear")
	var stock = g.potions
	g.visit("Fog Buoy")
	verify(g.engaged and g.potions == stock, "Fog Buoy fight starts")
	for tick in 600:
		if g.has_turn():
			break
		g.tick(.05)
	var stress = g.careers[0].stress
	g.flee(true)
	verify(g.home and g.state.is_empty() and g.potions == stock and g.careers[0].stress == stress + 12, "Escaping the buoy is a retreat")
	g.visit("Fog Buoy")
	verify(g.engaged and g.enemies.all(func(e): return e.hp == e.max), "A retry starts fresh")
	g.leave(true)
	verify(g.home and g.state.is_empty(), "A wipe returns to town")
	g.rest()
	g.visit("Fog Buoy")
	g.load_trip("auto")
	verify(g.engaged and not g.home, "An arena restores mid-fight")
	kill_all()
	g.leave()
	verify(g.potions == stock + 3 and "Fog Buoy" in g.beaten, "Fog Buoy pays its draughts")
	g.visit("Fog Buoy")
	kill_all()
	g.leave()
	verify(g.potions == stock + 6, "Fog Buoy pays its draughts on every clear")

	# The Ore Barge empties and refills after a rated objective.
	g.load_trip("start")
	g.salvage = 3
	var gaoler = boss("Brine Cells")
	g.damage_enemy(gaoler, 999, 0, "Melee")
	g.leave()
	verify(g.routes() == ["Brine Cells", "Beacon Stair", "Ore Barge", "Fog Buoy"] and not g.bag, "Brine Cells opens the barge, boss relic salvaged")
	metal = g.materials
	g.visit("Ore Barge")
	verify(g.materials == metal + 8 and not g.barge and "Ore Barge" in g.beaten, "The barge pays its metal")
	verify("Pump House" in g.routes(), "Visiting the barge opens the Pump House")
	g.visit("Ore Barge")
	verify(g.materials == metal + 8 and g.report.contains("Empty"), "An empty barge pays nothing")
	g.visit("Brine Cells", 1)
	g.tile = g.down()
	g.interact()
	g.service("return")
	verify(g.barge and g.home, "Completing a rated objective refills the barge")
	g.visit("Ore Barge")
	verify(g.materials == metal + 16, "The refilled barge pays again")

	# XP rates and refusal by hero level against the rating.
	g.load_trip("start")
	g.saving = false
	g.careers[0].xp = g.XP_PER_LEVEL
	g.careers[1].xp = 2 * g.XP_PER_LEVEL
	g.visit("Brine Cells", 1)
	verify(g.home and g.message.begins_with("Vera refuses") and g.message.contains("beneath them"), "A hero two levels above refuses")
	g.careers[1].xp = 0
	g.careers[2].xp = 2 * g.XP_PER_LEVEL
	g.careers[3].xp = 3 * g.XP_PER_LEVEL
	g.deepest["Brine Cells"] = 2
	verify(g.refusal("Brine Cells", 1).begins_with("Orrin and Nia refuse") and g.refusal("Brine Cells", 2).begins_with("Nia refuses"), "The refusal names who refuses")
	g.careers[2].xp = 0
	g.careers[3].xp = 0
	var rng = RandomNumberGenerator.new()
	var reserve = g.sign_on(g.new_recruit(rng, 4))
	g.careers[reserve].xp = g.XP_PER_LEVEL
	g.upgrades.append(0)
	g.visit("Brine Cells", 1)
	verify(not g.home, "Under-levelled and one-above heroes may go")
	g.reward("test", 0, 100)
	verify(
		g.careers[0].xp == g.XP_PER_LEVEL + 50 and g.careers[2].xp == 100 and g.careers[reserve].xp == g.XP_PER_LEVEL + 25,
		"Half XP one level above the rating, for the party and the bench"
	)
	g.leave()

	# Measured rewards for a party at the rating.
	g.load_trip("start")
	g.saving = false
	for place in g.STARTS:
		full_clear(place, 1)
		for c in g.careers:
			c.xp = 0
		g.deepest[place] = 5
		for n in [4, 5]:
			full_clear(place, n)
			for c in g.careers:
				c.xp = 0
		for c in g.careers:
			c.xp = 0
	for slot in ["start", "belt", "switched", "clear", "auto"]:
		DirAccess.remove_absolute(g.slot_path + "." + slot)
	g.free()
	await create_timer(.8).timeout
	quit(fails)
