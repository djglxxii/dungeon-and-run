extends SceneTree
# Balance report, not a pass/fail test. A scripted party enters single dungeon
# levels fresh at full health and the report prints how often it clears them,
# so tuning can start from measurements. Each level is played by a party at
# the level's rating and by one a level below.
#
#   godot --headless -s tests/balance.gd                  15 runs per level, party and policy
#   BRINE_RUNS=30 godot --headless -s tests/balance.gd    more of them
#
# "basic" only ever uses weapon attacks, plus Mend when someone is badly hurt.
# "smart" also uses skills, two-turn casts and Guard against the sweep, and
# sends ranged heroes after the rear rank. Both drink draughts when hurt.
const Layout = preload("res://scripts/layout.gd")
var g
var fights = []
var dungeon = "Brine Cells"
var policy = "smart"


func advance(seconds):
	for i in ceili(seconds * 10.):
		if not g.home:
			g.tick(.1)


func living():
	var total = 0
	for v in g.hp:
		total += v
	return total


func hurt_most():
	var h = -1
	for i in 4:
		if g.hp[i] > 0 and (h < 0 or g.hp[i] * g.HP[h] < g.hp[h] * g.HP[i]):
			h = i
	return h


# One hero's decision. Returns once the action is spent or nothing was possible.
func decide(h, foe):
	var smart = policy == "smart"
	var weak = hurt_most()
	var low = float(g.hp[weak]) / g.HP[weak]
	if g.channel.has(h):
		g.progress(h)
		if g.channel.has(h) and g.retarget == h:
			g.select_target(foe)
			g.progress(h)
		if g.channel.has(h):
			g.cancel_cast(h)
		else:
			return
	if h == 3 and low < (.6 if smart else .4):
		g.act(7, foe)
		g.pick_ally(weak)
	if g.active_hero() == h and h != 3 and low < .3 and g.potions > 0:
		g.drink()
	if smart and g.active_hero() == h:
		var crowd = g.enemies.filter(func(e): return e.hp > 0 and e.tile == foe.tile).size()
		if h == 0 and foe.kind == 3 and foe.wind:
			g.act(4, foe)
		elif h == 0 and foe.hp > 50 and not foe.wind:
			g.start_cast(0)
		elif h == 1 and crowd > 1 and g.energy[1] >= 70:
			g.start_cast(1)
		elif h == 1:
			g.act(5, foe)
		elif h == 2 and foe.wind:
			g.act(6, foe)
		elif h == 2 and foe.hp > 70 and foe.kind != 1 and (foe.kind >= 3 or g.charges[2] > 2):
			g.start_cast(2)
		elif h == 2:
			g.act(6, foe)
		# Out of breath: defending wins back a fifth of the bar.
		if g.active_hero() == h and h < 2 and g.available(h) and g.energy[h] < g.cost(h):
			g.end_turn()
	if g.active_hero() == h and g.available(h):
		g.act(h, foe)
	if g.engaged and g.active_hero() == h and g.choice():
		g.end_turn()


# Between fights anyone would patch up the worst wounds.
func patch():
	for n in 6:
		var weak = hurt_most()
		if g.home or g.engaged or weak < 0 or g.potions < 1 or g.hp[weak] * 2 > g.HP[weak]:
			return
		g.drink()


# The monster this hero should attack: something they can reach, and for the
# smart party the rear rank whenever a ranged attack can get at it.
func pick(h):
	var ahead = g.enemies.filter(
		func(e): return g.adjacent(e) and e.tile == g.tile + Layout.DIR[g.facing]
	)
	var open = ahead.filter(func(e): return g.reach_error(h, e) == "")
	if open.is_empty():
		return g.facing_target()
	if policy == "smart":
		var back = open.filter(g.rear)
		if not back.is_empty():
			return back[0]
	open.sort_custom(func(a, b): return a.hp < b.hp)
	return open[0]


func fight():
	if not g.engaged or g.home:
		return
	var record = {
		"depth": g.depth,
		"boss": false,
		"actions": 0,
		"taken": 0,
		"staggers": 0,
		"start": float(living()) / (g.HP[0] + g.HP[1] + g.HP[2] + g.HP[3]),
		"foes": "",
		"rounds": 0,
		"won": false
	}
	var last = g.hp.duplicate()
	var reeling = {}
	var met = {}
	for i in 4000:
		for e in g.enemies:
			# Monsters are dictionaries that change, so track them by their sprite.
			var id = e.sprite.get_instance_id()
			if g.engaged and g.adjacent(e):
				met[id] = e.kind
				record.boss = record.boss or e.kind >= 3
			var down = e.get("reel", false)
			if down and not reeling.get(id, false):
				record.staggers += 1
			reeling[id] = down
		for n in 4:
			record.taken += maxi(0, last[n] - g.hp[n])
		last = g.hp.duplicate()
		if not g.engaged or g.home:
			break
		if g.choice():
			var h = g.active_hero()
			var foe = pick(h) if g.facing_target() else null
			record.actions += 1
			if not foe:
				var next = g.enemies.filter(g.adjacent)[0]
				g.move(0, posmod(Layout.DIR.find(next.tile - g.tile) - g.facing, 4))
			else:
				g.target = foe
				decide(h, foe)
		advance(.2)
	var kinds = met.values()
	kinds.sort()
	record.foes = " + ".join(kinds.map(func(k): return g.NAMES[k]))
	record.won = not g.home and not g.engaged
	record.rounds = g.round_no
	record.downs = g.fallen_this_fight.size()
	fights.append(record)
	patch()


func turn(d):
	for step in 30:
		fight()
		if g.home or g.facing == d:
			return
		g.move(0, 1)
		advance(.3)


func walk(dest):
	for step in 1500:
		if g.home:
			return false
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
		if g.home:
			return false
		g.move(0, 0)
		advance(.3)
		fight()
	return false


# A fresh campaign with the classic four at one hero level, at full health.
func setup(n, hero_level):
	g = load("res://scripts/trip.gd").new()
	g.saving = false
	if OS.has_environment("BRINE_LOG_SIM"):
		g.combat_log.path = "user://simulation-" + policy + ".jsonl"
	g.staged = false
	g.world_seed = 20000 + n
	g.combat_rng.seed = n * 7 + 1
	root.add_child(g)
	g.set_process(false)
	g.hire_starters()
	for c in g.careers:
		c.xp = (hero_level - 1) * g.XP_PER_LEVEL
	g.roster()
	g.hp = g.HP.duplicate()
	g.speed = 3


# Fight a group until all of it has fallen, following it if it moves.
func hunt(group):
	for attempt in 30:
		var alive = g.enemies.filter(func(e): return e.reward in group.members and e.hp > 0)
		if alive.is_empty() or g.home:
			break
		walk(alive[0].tile)
		advance(.5)
		fight()
	return not g.home and g.standing(group) == 0


# Play the level in progress to its objective or boss. Returns whether it was
# completed. On a generated level the party does the objective, opens the
# gate, takes the chest on the way and leaves by the way down.
func play_level():
	if g.home:
		return false
	var s = g.state
	if not s.boss:
		match s.objective.kind:
			"key":
				if not walk(s.objective.items[0]):
					return false
			"seals":
				for p in s.objective.items:
					if not walk(p):
						return false
			"warden":
				if not hunt(s.groups[s.objective.warden]):
					return false
		if not s.unlocked:
			if not walk(s.gate_from):
				return false
			turn(s.gate_heading)
			g.interact()
		var chest = s.marks.find_key("chest")
		if chest != null:
			walk(chest)
		if not walk(s.down):
			return false
		g.interact()
	else:
		walk(Vector2i(7, 6))
		for i in 60:
			if g.won or g.home:
				break
			advance(1)
			fight()
	return g.won and not g.home


# A whole dungeon from level 1 to the boss, continuing at every stair.
func play_dungeon():
	g.visit(dungeon, 1)
	for d in Layout.FLOORS:
		if not play_level():
			return false
		if d < Layout.FLOORS - 1:
			g.service("confirm")
	return true


func outcome():
	if g.won and not g.home:
		return "cleared"
	return "wiped" if g.home or g.hp.max() == 0 else "stuck"


# One run of one level, entered fresh from town.
func run_level(n, level, hero_level):
	setup(n, hero_level)
	g.deepest[dungeon] = Layout.FLOORS
	g.visit(dungeon, level)
	var refused = g.home
	play_level()
	var total = 0
	for v in g.HP:
		total += v
	var result = ["refused" if refused else outcome(), float(living()) / total, g.potions]
	g.free()
	return result


func mean(rows, key):
	if rows.is_empty():
		return 0.
	var total = 0.
	for r in rows:
		total += r[key]
	return total / rows.size()


func report(level, hero_level, runs):
	fights = []
	var outcomes = {}
	var health = 0.
	var draughts = 0.
	for n in runs:
		var out = run_level(n, level, hero_level)
		outcomes[out[0]] = outcomes.get(out[0], 0) + 1
		health += out[1]
		draughts += out[2]
	var trash = fights.filter(func(r): return not r.boss)
	var boss = fights.filter(func(r): return r.boss)
	var rows = boss if level == Layout.FLOORS else trash
	print(
		(
			"%-12s L%d  heroes Lv %d  %-5s  cleared %3.0f%%  %-30s  health at end %3.0f%%  draughts left %.1f  fights %.1f  rounds %4.1f  damage taken %5.1f"
			% [
				dungeon, level, hero_level, policy, outcomes.get("cleared", 0) * 100. / runs, str(outcomes),
				health * 100. / runs, draughts / runs, float(rows.size()) / runs, mean(rows, "rounds"), mean(rows, "taken")
			]
		)
	)


func _initialize():
	await process_frame
	var runs = int(OS.get_environment("BRINE_RUNS")) if OS.has_environment("BRINE_RUNS") else 15
	print("\n== Single levels entered fresh at full health, %d runs each ==" % runs)
	for place in ["Brine Cells", "Beacon Stair"]:
		dungeon = place
		for level in range(1, Layout.FLOORS + 1):
			for hero_level in [level, level - 1]:
				if hero_level < 1:
					continue
				for p in ["basic", "smart"]:
					policy = p
					report(level, hero_level, runs)
	# Let the last audio cues finish before tearing down the audio server.
	await create_timer(.8).timeout
	quit()
