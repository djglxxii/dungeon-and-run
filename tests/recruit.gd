extends SceneTree
# A new campaign starts with an empty roster. The party is recruited at the
# Guild Hall, four at a time, before any dungeon opens.
var g
var fails = 0


func check(ok, what):
	if not ok:
		fails += 1
		push_error(what)
	else:
		print("PASS ", what)


func fresh():
	if is_instance_valid(g):
		g.free()
	g = load("res://scripts/trip.gd").new()
	g.saving = false
	g.staged = false
	g.world_seed = 4242
	root.add_child(g)
	g.set_process(false)


func _initialize():
	await process_frame
	fresh()
	check(g.careers.is_empty() and g.party == [-1, -1, -1, -1], "New campaign has an empty roster")
	check(g.recruits.size() == 6, "Guild Hall offers six recruits")
	var classes = g.recruits.map(func(c): return c["class"])
	check(range(5).all(func(k): return k in classes), "Every class is on offer")
	var names = g.recruits.map(func(c): return c.name)
	check(names.size() == names.filter(func(n): return names.count(n) == 1).size(), "Recruit names are distinct")

	g.depart()
	check(g.home, "No departure without a party")
	g.service("map")
	check(g.dialog == "", "Reach map stays closed until the party is full")
	g.visit("Brine Cells")
	check(g.home, "No dungeon visit without a party")

	g.service("guild")
	check(g.dialog == "guild" and g.candidate == 0, "Guild Hall opens on the first recruit")
	var first = g.recruits[0]
	g.service("hire0")
	check(g.careers.size() == 1 and g.party[0] == 0 and g.recruits.size() == 5, "Recruiting fills the first slot")
	check(g.HEROES[0] == first.name and g.hp[0] == g.HP[0] and g.HP[0] == g.BASE_HP[first["class"]], "A recruit arrives at full health")
	g.service("map")
	check(g.dialog == "guild", "Embark refuses an incomplete party")

	# Four of one class: allowed, and the consequences are the player's.
	g.recruits = []
	var rng = RandomNumberGenerator.new()
	for n in 4:
		g.recruits.append(g.new_recruit(rng, 0))
	g.service("hire0")
	g.service("hire0")
	g.service("hire0")
	check(g.party_ready() and g.recruits.size() == 1, "Four recruits fill the party")
	check(g.bench().is_empty(), "No one waits on the bench yet")
	g.service("hire0")
	check(g.careers.size() == 5 and g.bench() == [4], "A fifth recruit waits on the bench")

	# Swap the bench hero in for slot 1, then back out.
	g.service("member4")
	g.service("replace1")
	check(g.party[1] == 4 and 1 in g.bench(), "A bench hero replaces a party member")
	g.service("member4")
	g.service("bench")
	check(g.party[1] == -1 and not g.party_ready(), "Moving to the bench frees the slot")
	g.service("member1")
	g.service("join")
	check(g.party[1] == 1 and g.party_ready(), "A bench hero rejoins an open slot")
	g.service("member0")
	g.service("pos3")
	check(g.order[3] == g.party.find(0), "The marching order changes at the Guild Hall")

	g.service("map")
	check(g.dialog == "map", "A full party embarks to the Reach map")
	g.service("cancel")

	# A party of one class still fights. Two warriors can both Guard.
	g.order = [0, 1, 2, 3]
	g.visit("Brine Cells")
	check(not g.home and g.careers.all(func(c): return c.get("veteran", false) or g.careers.find(c) not in g.party),
		"Departing locks the party's setup")
	var f = g.state
	g.enter(f.trap, g.Cells.DIR.find(f.foes[0][1] - f.trap))
	check(g.engaged, "Contact starts combat")
	var entries = []
	for h in 4:
		entries.append({"hero": h, "init": 50 - h})
	for e in g.enemies:
		if e.hp > 0 and e.awake:
			entries.append({"foe": e, "init": 10})
	g.surprise = 0
	g.arrange(entries)
	check(g.active_hero() == 0 and g.skill_name(1) == "Intercept", "Every warrior has the warrior's skill")
	# Slot 0 is the first recruit from the pool; slots 1–3 are warriors.
	g.defend(0)
	var bar = g.hud.slots()
	check(g.active_hero() == 1 and bar.size() == 4 and bar[1].title == "Guard", "The action bar follows the hero's class")
	g.act(5)
	check(g.shield and g.guardian == 1 and g.active_hero() == 2, "A warrior's Guard covers the party")
	g.act(6)
	check(g.shield and g.guardian == 2 and g.active_hero() == 3, "A second warrior takes over the Guard")
	g.free()

	# A mixed party with two clerics: either one can Mend.
	fresh()
	g.recruits = []
	rng.seed = 7
	for k in [0, 3, 3, 2]:
		g.recruits.append(g.new_recruit(rng, k))
	g.service("guild")
	for n in 4:
		g.service("hire0")
	g.service("cancel")
	check(g.charges == [0, 5, 5, 5], "Casters start with charges")
	g.visit("Brine Cells")
	f = g.state
	g.enter(f.trap, g.Cells.DIR.find(f.foes[0][1] - f.trap))
	entries = []
	for h in [2, 1, 0, 3]:
		entries.append({"hero": h, "init": 50 - entries.size()})
	for e in g.enemies:
		if e.hp > 0 and e.awake:
			entries.append({"foe": e, "init": 10})
	g.surprise = 0
	g.arrange(entries)
	g.hp[0] = 20
	check(g.active_hero() == 2, "The second cleric acts first")
	g.press(1)
	check(g.ally_pick == "mend", "Mend asks for an ally")
	g.press(0)
	check(g.hp[0] == 55 and g.active_hero() == 1, "The second cleric's Mend heals the chosen ally")

	# Saves carry the roster.
	g.leave(true)
	g.slot_path = "user://recruit_test_tmp"
	g.saving = true
	g.save_trip("auto")
	var before = g.careers.map(func(c): return c.name)
	g.careers = []
	g.load_trip("auto")
	check(g.careers.map(func(c): return c.name) == before and g.party_ready(), "The roster survives a reload")
	# Resting saves an autosave too, so saving stops before the file is deleted.
	g.saving = false
	DirAccess.remove_absolute(g.slot_path + ".auto")
	var pool = g.recruits.duplicate(true)
	g.rest()
	check(g.recruits != pool, "Resting brings new recruits")
	g.free()
	await create_timer(.5).timeout
	if fails:
		push_error("%d recruit checks failed" % fails)
	quit(1 if fails else 0)
