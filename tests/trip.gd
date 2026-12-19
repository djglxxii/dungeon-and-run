extends SceneTree
var g
var fails = 0
const Layout = preload("res://scripts/layout.gd")


func verify(ok, what):
	if not ok:
		fails += 1
		push_error(what)
	else:
		print("PASS ", what)


func advance(s):
	for i in ceili(s * 30.):
		if not g.home:
			g.tick(1. / 30.)


func turn(d):
	for step in 30:
		fight()
		if g.home or g.facing == d:
			return
		g.move(0, 1)
		advance(.27)


# Wait for a hero's turn in the current encounter.
func party_turn():
	for i in 400:
		if g.choice() or not g.engaged or g.home:
			return
		advance(.1)


# Simple autopilot: each hero takes one action on their own turn.
func fight():
	for i in 2000:
		if not g.engaged or g.home:
			return
		if g.choice():
			var h = g.active_hero()
			var foe = g.facing_target()
			if not foe:
				var next = g.enemies.filter(g.adjacent)[0]
				g.move(0, posmod(Layout.DIR.find(next.tile - g.tile) - g.facing, 4))
			else:
				g.target = foe
				var hurt = g.wounded()
				if h == 3 and hurt >= 0 and g.hp[hurt] < g.HP[hurt] - 20:
					g.act(7, g.target)
					g.pick_ally(hurt)
				if g.active_hero() == h and h == 0 and foe.kind == 3 and foe.wind:
					g.act(4, g.target)
				if g.active_hero() == h and (h == 1 or (h == 2 and foe.wind)):
					g.act(h + 4, g.target)
				if g.active_hero() == h and g.available(h):
					g.act(h, g.target)
				if g.engaged and g.active_hero() == h:
					g.end_turn()
		advance(.2)
	verify(false, "Combat ended")


func walk(dest):
	for step in 2000:
		if g.tile == dest:
			return true
		var from = {g.tile: g.tile}
		var frontier = [g.tile]
		for at in frontier:
			for d in Layout.DIR:
				var n = at + d
				if not from.has(n) and g.cells.walkable(n):
					from[n] = at
					frontier.append(n)
		if not from.has(dest):
			return false
		var next = dest
		while from[next] != g.tile:
			next = from[next]
		turn(Layout.DIR.find(next - g.tile))
		fight()
		if g.home:
			return false
		g.move(0, 0)
		advance(.3)
		fight()
		if g.home:
			return false
	return false


# Stand where the level's watch will come over its trap, and let it come. A
# loose approach only needs the fight to start.
func approach_guard(loose = false):
	var dist = Layout.distances(g.state.plan, null, Layout.start(g.state))
	var trap = g.state.trap
	var stand = trap
	for d in Layout.DIR:
		if dist.get(trap + d, 999) < dist[trap]:
			stand = trap + d
	g.enter(stand, Layout.DIR.find(trap - stand))
	advance(6)
	if loose:
		verify(g.engaged, "The watch comes for the party")
	else:
		verify(g.engaged and g.occupied(trap), "The watch crosses its trap to reach the party")


func _initialize():
	await process_frame
	g = load("res://scripts/trip.gd").new()
	g.slot_path = "user://test_trip_tmp"
	g.saving = false
	root.add_child(g)
	g.set_process(false)
	g.hire_starters()
	g.saving = true
	g.combat_rng.seed = 42
	g.world_seed = (
		int(OS.get_environment("BRINE_TEST_SEED"))
		if OS.has_environment("BRINE_TEST_SEED")
		else 75349
	)
	g.depart()
	verify(g.depth == 0 and not g.home and g.outing == 1, "Enter a generated level 1")
	verify(g.carried == 0, "Nothing is carried when the party departs")
	var first = g.state.plan.duplicate()
	g.combat_rng.seed = 42
	advance(30)
	turn(1)
	turn(0)
	verify(not g.engaged and g.hp == g.HP, "Waiting and looking around are safe")
	for step in 6:
		g.move(0, 0)
		advance(1.5)
	verify(not g.engaged and g.tile != Layout.start(g.state), "Nothing waits near the stair")
	approach_guard()
	party_turn()
	var operator = g.active_hero()
	g.interact()
	var caught = g.target
	var trap_hp = caught.hp
	g.interact()
	verify(g.active_hero() == operator and not g.choice(), "Input waits while the trap fires")
	advance(.6)
	verify(g.active_hero() != operator, "The turn passes once the trap has landed")
	party_turn()
	g.interact()
	verify(
		g.state.sprung and g.active_hero() != operator and trap_hp == 177 and caught.hp == trap_hp,
		"Floor trap spends the active hero’s action and fires once"
	)
	g.act(2, g.target)
	advance(.4)
	g.end_turn()
	advance(5)

	g.flee(true)
	verify(not g.engaged and g.grace > 0, "Disengage before retreat")
	var wounded = g.enemies[0].hp
	var before = g.gold
	g.reward("purse", 30, 0)
	var found = g.gold - before
	verify(found > 0 and g.carried == found, "Gold from a payout is carried as well as kept")
	g.save_trip("quick")
	g.journal.clear()
	g.carried = 0
	g.load_trip("quick")
	verify(
		g.journal.has(0) and g.state.sprung and g.smoke == 0 and g.grace > 0 and g.enemies[0].hp == wounded,
		"Mid-level quicksave restores hazard, smoke, escape, foes and bestiary"
	)
	verify(g.carried == found, "Mid-level quicksave restores the gold carried")
	var stress = g.careers[0].stress
	var wear = g.wear
	g.leave()
	verify(g.gold == before + found and g.carried == 0, "Retreating keeps all gold and clears the carried amount")
	verify(
		g.home and g.state.is_empty() and g.careers[0].stress == stress + 12 and g.wear == wear + 7 and g.fatigue >= 15
			and g.report.begins_with("Retreated"),
		"Leaving before the objective is a retreat with penalties"
	)
	# Ash: a Ranger at the class's base attributes.
	g.recruits = [{"class": 4, "name": "Ash", "xp": 0, "stress": 0, "injury": 0, "practice": 0}]
	g.service("guild")
	g.service("hire0")
	g.service("replace1")
	g.service("cancel")
	g.service("buy")
	g.depart()
	verify(
		(
			not g.engaged
			and g.outing == 2
			and g.state.plan != first
			and g.enemies[0].hp == 257
			and not g.state.get("sprung", false)
			and g.cls(1) == 4
			and g.potions == 4
		),
		"Retreat, recruit, supply, and the next visit is a fresh level"
	)
	approach_guard(true)
	fight()
	for attempt in 6:
		if g.enemies[0].hp <= 0:
			break
		advance(5)
		fight()
	var kills = g.enemies.filter(func(e): return e.hp <= 0 and e.reward >= 0).size()
	verify(g.enemies[0].hp <= 0 and g.careers[0].xp == g.FOE_XP * kills, "Each ordinary kill pays its XP")
	for d in Layout.FLOORS - 1:
		var item = g.state.marks.find_key("key" if d == 0 else "plate")
		verify(walk(item), "Reach puzzle item")
		if d == 0:
			verify(walk(Layout.gate(g.state) + Vector2i.DOWN), "Reach gate")
			turn(0)
			g.interact()
		verify(g.state.unlocked and not g.cells.blocked.has(Layout.gate(g.state)), "Open gate")
		var room = g.state.marks.find_key("secret")
		verify(walk(Vector2i(clampi(room.x, 1, Layout.size(g.state) - 2), room.y)), "Reach hidden room")
		turn(Layout.DIR.find(room - g.tile))
		g.interact()
		g.interact()
		verify(g.state.secret and not g.state.marks.has(room), "Open and loot secret")
		if g.state.marks.values().has("chest"):
			walk(g.state.marks.find_key("chest"))
		verify(
			g.potions == 5 + d + (d + 2) / 2 and not g.state.marks.values().has("chest"),
			"Collect potion exactly once"
		)
		var stair = Layout.down(g.state)
		verify(walk(stair) and not g.won, "Reach stairs")
		g.state.pins.append(stair)
		g.save_trip("quick")
		var gold = g.gold
		var xp = g.careers[0].xp
		var purse = g.carried
		g.interact()
		var paid = roundi(g.OBJECTIVE_GOLD * (1. + g.GOLD_STEP * d))
		verify(
			g.dialog == "onward" and g.won and g.gold == gold + paid and g.careers[0].xp == xp + g.OBJECTIVE_XP
				and g.deepest["Brine Cells"] == d + 2 and "Brine Cells" in g.beaten,
			"Completing level %d pays, unlocks the next and offers the choice" % (d + 1)
		)
		verify(
			g.carried == purse + paid and g.state.fresh and ("unlocked" in g.state.news or "Training" in g.state.news),
			"Level %d adds its payout to the carried gold and announces the first unlock" % (d + 1)
		)
		g.service("cancel")
		verify(g.dialog == "" and not g.home and g.depth == d, "The choice can be put off")
		g.interact()
		verify(g.dialog == "onward" and g.gold == gold + paid, "Coming back to the stair pays nothing more")
		var carried = [g.hp.duplicate(), g.energy.duplicate(), g.mana.duplicate(), g.potions, g.supplies.duplicate(true)]
		var outing = g.outing
		g.service("confirm")
		verify(
			g.depth == d + 1 and not g.won and g.outing == outing + 1 and g.dialog == ""
				and [g.hp, g.energy, g.mana, g.potions, g.supplies] == carried,
			"Continuing generates level %d and carries the party over" % (d + 2)
		)
		verify(g.carried == purse + paid, "Continuing to level %d keeps the carried gold" % (d + 2))
		advance(15)
		verify(not g.engaged, "Quiet landing after the stair")
		if not Layout.boss(g.state):
			g.interact()
			verify(g.depth == d + 1, "There is no way back up")
		g.load_trip("quick")
		verify(
			(
				g.depth == d
				and g.tile == stair
				and g.state.secret
				and g.state.pins.has(stair)
				and not g.won
			),
			"Restore quicksave"
		)
		verify(g.carried == purse, "Restoring the quicksave restores the carried gold")
		# The save predates the unlock, so mark the next level open to make this a replay.
		g.deepest["Brine Cells"] = d + 2
		g.interact()
		verify(
			g.dialog == "onward" and not g.state.fresh and not g.state.news.contains("unlocked"),
			"Completing a level whose next level is already open announces no unlock"
		)
		g.service("confirm")
		verify(g.depth == d + 1, "Continue after restoring")
	verify(walk(Vector2i(7, 8)), "Approach Gaoler")
	var gold = g.gold
	var xp = g.careers[0].xp
	advance(4)
	fight()
	verify(g.won and g.bag.has("Breakwater") and g.careers[0].xp >= xp + g.BOSS_XP, "Kill Salt Gaoler")
	print("Boss level paid %d gold and %d XP" % [g.gold - gold, g.careers[0].xp - xp])
	stress = g.careers[0].stress
	var tired = g.fatigue
	wear = g.wear
	var held = g.gold
	verify(g.carried > 0, "The outing's gold is carried on the boss level")
	g.leave()
	verify(g.gold == held and g.carried == 0, "Returning after completion keeps all gold and clears the carried amount")
	verify(
		g.home and g.careers[0].stress == stress and g.fatigue == tired and g.wear == wear
			and g.report.begins_with("Brine Cells level 5 complete"),
		"Returning after the objective carries no penalty"
	)
	g.free()
	g = load("res://scripts/trip.gd").new()
	g.slot_path = "user://test_trip_tmp"
	root.add_child(g)
	g.set_process(false)
	verify(g.home and g.deepest["Brine Cells"] == 5 and g.gold > 100, "Extract and restore town checkpoint")
	verify(
		g.items.size() == 3 and g.careers[0].xp > 0, "Relic inventory and hero XP survive restart"
	)
	g.load_trip("quick")
	g.interact()
	g.service("confirm")
	verify(g.depth == Layout.FLOORS - 1, "Into the boss level for the wipe test")
	g.hp = [1, 1, 1, 1]
	stress = g.careers[g.party[0]].stress
	for i in 5:
		g.move(0, 0)
		advance(.3)
	advance(2)
	verify(g.engaged, "Approach for wipe test")
	for wave in 2000:
		if g.home:
			break
		if g.choice():
			g.end_turn()
		else:
			advance(.25)
	verify(
		g.home and g.hp.max() == 0 and g.careers[g.party[0]].stress == mini(100, stress + 30),
		"Defeated party returns to town with the wipe penalties"
	)
	verify(g.carried == 0 and g.report.begins_with("Party fallen"), "A wipe clears the carried amount")
	g.gold = 0
	g.rest()
	verify(g.hp.min() > 0 and g.state.is_empty(), "Recover at zero gold")
	# A wipe costs part of the gold found on the outing and nothing else.
	g.depth = 0
	g.gold = 100
	g.depart()
	verify(not g.home and g.carried == 0, "Depart again for the wipe loss test")
	g.reward("purse", 31, 40)
	var xp_held = g.careers[g.party[0]].xp
	var gold_held = g.gold
	var lost = floori(g.carried * g.WIPE_LOSS)
	verify(lost > 0 and gold_held > 100, "The outing has gold to lose")
	g.leave(true)
	verify(
		g.home and g.gold == gold_held - lost and g.carried == 0 and g.careers[g.party[0]].xp == xp_held
			and g.report == "Party fallen   •   Lost %d gold   •   Recover at the Inn" % lost,
		"A wipe loses its share of the carried gold, keeps XP and says so in the report"
	)
	g.rest()
	g.depart()
	g.leave(true)
	verify(
		g.gold == gold_held - lost and g.report == "Party fallen   •   Recover at the Inn",
		"A wipe with nothing carried loses nothing and leaves out the amount"
	)
	g.rest()
	g.depth = 1
	g.build()
	g.enter(Layout.start(g.state), 0)
	approach_guard()
	party_turn()
	operator = g.active_hero()
	g.interact()
	# The gate lands on the whole group, so the hit-stop runs longer.
	advance(2)
	verify(
		g.state.sprung and g.active_hero() != operator, "Portcullis spends an action on level two"
	)
	g.depth = 0
	g.build()
	var landing = Layout.start(g.state)
	g.state.foes[0][1] = landing + Vector2i.UP * 2
	g.enter(landing, 0)
	advance(20)
	verify(not g.engaged and g.enemies[0].tile.distance_to(landing) > 2, "A guard on the landing is moved off it")
	for name in ["auto", "quick"]:
		DirAccess.remove_absolute(g.slot_path + "." + name)
	g.free()
	await create_timer(.8).timeout
	quit(fails)
