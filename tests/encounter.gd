extends SceneTree
var g
var fails = 0


func check(ok, what):
	if not ok:
		fails += 1
		push_error(what)
	else:
		print("PASS ", what)


func advance(seconds):
	for i in ceili(seconds * 30):
		if not g.done:
			g.tick(1. / 30.)


# Fix the initiative order: the listed heroes first, then every awake monster.
func rig(heroes = [0, 1, 2, 3], surprise = 0):
	var entries = []
	var score = 40.
	for h in heroes:
		entries.append({"hero": h, "init": score})
		score -= 1
	for e in g.enemies:
		if e.hp > 0 and e.awake:
			entries.append({"foe": e, "init": score})
			score -= 1
	g.surprise = surprise
	g.arrange(entries)


func fresh(heroes = [0, 1, 2, 3], staged = false):
	if g:
		g.free()
	g = load("res://scripts/game.gd").new()
	g.combat_rng.seed = 42
	# Rules resolve at once here. The staged pacing has its own checks below.
	g.staged = staged
	root.add_child(g)
	g.set_process(false)
	advance(.04)
	if heroes:
		rig(heroes)


# Pass every hero turn with End Turn until it is hero h's turn again.
func until_hero(h):
	for i in 400:
		if not g.engaged or g.active_hero() == h:
			return
		if g.choice():
			g.end_turn()
		else:
			advance(.25)


func sorted(queue):
	for n in queue.size() - 1:
		if queue[n].init < queue[n + 1].init:
			return false
	return true


func _initialize():
	await process_frame
	fresh([])
	var heroes = g.queue.filter(func(x): return x.has("hero"))
	check(
		g.engaged and g.round_no == 1 and g.queue.size() == 6 and heroes.size() == 4 and sorted(g.queue),
		"Contact rolls one initiative order for every combatant"
	)
	var dexterous = true
	var quick = true
	for n in 200:
		var roll = g.initiative({"hero": 0})
		dexterous = dexterous and roll >= 11 and roll < 20.1
		roll = g.initiative({"foe": {"kind": 2}})
		quick = quick and roll >= 14 and roll < 23.1
	check(dexterous and quick, "Initiative is Dexterity / 4 or monster quickness plus d10")

	fresh()
	check(g.active_hero() == 0 and g.choice(), "Highest initiative acts first")
	var life = g.target.hp
	var energy = g.energy[1]
	g.act(1, g.target)
	check(
		g.target.hp == life and g.energy[1] == energy and g.active_hero() == 0,
		"Only the active hero can act"
	)
	g.act(0, g.target)
	check(g.target.hp < life and g.active_hero() == 1, "Acting passes the turn to the next hero")
	var hp = g.hp.duplicate()
	advance(120)
	check(g.hp == hp and g.active_hero() == 1, "Waiting on a decision never advances combat")
	g.move(2, 0)
	check(g.tile == Vector2i(4, 6), "No combat movement")
	g.end_turn()
	check(g.guarding.has(1) and g.active_hero() == 2, "End Turn defends with the active hero only")
	g.move(0, 2)
	advance(.3)
	check(g.facing == 2 and g.active_hero() == 3, "About-face spends the active hero’s action")
	g.act(3, g.enemies[0])
	check(g.active_hero() == 3, "Offensive spells require facing")
	g.end_turn()
	check(g.enemy_side and g.acting == g.enemies[0], "Monsters take their own turns in order")
	advance(4)
	check(g.round_no == 2 and g.active_hero() == 0, "Round two returns to the top of the order")
	check(g.guarding.has(1), "Defend lasts until the hero’s next turn")
	g.move(0, 2)
	advance(.3)
	check(g.active_hero() == 1 and not g.guarding.has(1), "Defend ends when the hero acts again")

	fresh()
	g.swap(0, 2)
	check(
		g.order[0] == 2 and g.energy[0] == 90 and g.energy[2] == 90 and g.active_hero() == 1,
		"Swap spends only the active hero’s action"
	)
	g.swap(2, 3)
	check(g.order[2] == 0 and g.active_hero() == 1, "Swap must include the active hero")
	g.switch_set(2)
	check(g.weapon(2) == "Bolt", "Weapon switches wait for the hero’s turn")
	rig()
	g.act(0, g.target)
	check(g.available(0), "Rear melee blocked")
	g.switch_set(0)
	g.switch_set(0)
	g.act(0, g.target)
	check(g.weapon(0) == "Bow" and g.active_hero() == 1, "One free switch enables rear bow")

	fresh([2, 0, 1, 3])
	g.start_cast(2)
	g.act(4)
	until_hero(2)
	check(
		g.round_no == 2 and g.channel.has(2) and g.ready_for(2) and g.mana[2] == 60,
		"Guard protects a reserved cast until Brom’s next turn"
	)
	g.cancel_cast(2)
	check(
		not g.channel.has(2) and g.active_hero() != 2 and g.mana[2] == 80 and g.charges[2] == 5,
		"Cancel keeps the charge and returns half the mana, but costs the turn"
	)
	until_hero(2)
	g.start_cast(2)
	g.hp[3] = 8
	until_hero(3)
	g.start_cast(3)
	g.pick_ally(3)
	g.damage_enemy(g.enemies[0], 999, 0, "Melee")
	g.damage_enemy(g.enemies[1], 999, 1, "Melee")
	check(
		not g.engaged and g.mana[2] == 100 and g.hp[3] == 68 and g.charges[3] == 4,
		"Victory refunds offense and completes heals"
	)
	check(g.queue.is_empty() and g.active_hero() < 0, "Victory clears the initiative order")
	g.act(0, g.target)
	g.move(0, 0)
	advance(.4)
	g.move(0, 0)
	advance(.4)
	check(g.cleared and g.loot, "Loot after clearing")

	fresh([1, 0, 2, 3])
	g.act(1, g.target)
	check(
		g.energy[1] == 96 and g.spent.has(1) and g.active_hero() == 0,
		"Dual wield spends both costs in one action"
	)
	g.energy[0] = 0
	g.act(0, g.target)
	check(g.spent.has(0) and g.energy[0] == 0, "Low stamina attack still permitted")

	fresh()
	g.failures = 10
	g.cooldown[1] = 2
	g.flee()
	check(not g.engaged and g.grace > 0 and g.cooldown[1] == 2, "Escape preserves cooldowns")
	advance(1)
	check(not g.engaged and g.cooldown[1] == 2, "Escape protection and frozen cooldowns")

	fresh()
	g.failures = -20
	g.flee()
	check(g.engaged and g.failures == -19 and g.active_hero() == 1, "Failed flee spends one action")

	fresh()
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		g.spawn(2, g.tile + d, 42, 0.)
	g.flee()
	check(g.odds() == 0 and g.active_hero() == 0, "Surrounded party cannot flee")

	fresh([])
	rig([0, 1, 2, 3], -1)
	check(g.enemy_side and g.round_no == 1, "Ambushed party loses round one")
	hp = g.hp.duplicate()
	advance(4)
	check(g.round_no == 2 and g.active_hero() == 0 and g.hp != hp, "Party acts from round two")
	fresh([])
	rig([0, 1, 2, 3], 1)
	for h in 4:
		g.end_turn()
	check(
		g.round_no == 2 and g.active_hero() == 0 and g.enemies[0].turns == 0,
		"Surprised monsters lose round one"
	)

	fresh([0, 2, 1, 3])
	g.act(4)
	g.start_cast(2)
	until_hero(0)
	g.end_turn()
	g.end_turn()
	check(
		g.charges[2] == 4 and not g.guarding.has(2) and not g.channel.has(2) and g.active_hero() == 1,
		"End Turn completes a reserved action exactly once"
	)

	fresh()
	check(
		g.rear(g.enemies[1]) and not g.rear(g.enemies[0]) and g.facing_target() == g.enemies[0],
		"A Wickling shelters behind the front rank of its group"
	)
	check(
		g.reach_error(0, g.enemies[1]) != "" and g.reach_error(2, g.enemies[1]) == "",
		"Melee cannot reach the rear rank but ranged attacks can"
	)
	for h in 4:
		g.end_turn()
	advance(3)
	check(
		g.enemies[1].wind == 0 and g.enemies.size() == 2,
		"A guarded Wickling attacks instead of ringing for help"
	)
	fresh()
	g.damage_enemy(g.enemies[0], 999, 0, "Melee", true)
	check(
		not g.rear(g.enemies[1]) and g.reach_error(0, g.enemies[1]) == "",
		"With the front rank dead the rear rank is exposed"
	)
	for i in 400:
		if g.enemies.size() == 4:
			break
		if g.choice():
			g.end_turn()
		else:
			advance(.25)
	check(g.enemies.size() == 4, "An unguarded Wickling calls two guards to its front rank")
	check(
		g.rear(g.enemies[1]) and g.enemies[2].band == g.enemies[1].band,
		"The guards join its group and it steps behind them"
	)
	g.enlist()
	check(
		g.queue.filter(func(x): return x.has("foe")).size() == 3 and sorted(g.queue),
		"Reinforcements roll initiative and join the order"
	)
	until_hero(0)
	var steps = g.enemies[2].tile
	advance(30)
	check(g.enemies[2].tile == steps, "Reinforcements wait while choosing actions")
	var active = g.current
	g.spawn(2, Vector2i(4, 8), 38, 0.)
	g.enemies.back().awake = true
	g.enlist()
	check(sorted(g.queue) and is_same(g.queue[g.turn_at], active), "Joining keeps the active turn")

	fresh([0, 2, 1, 3])
	g.start_cast(0)
	g.disable_cast(0, "Silence")
	check(g.channel.has(0), "Silence leaves physical channeling intact")
	g.disable_cast(0, "Stun")
	check(
		not g.channel.has(0) and g.energy[0] == 60 and g.cooldown[0] == 0,
		"Stun interrupts without a second roll"
	)
	g.start_cast(2)
	g.disable_cast(2, "Silence")
	check(
		not g.channel.has(2) and g.charges[2] == 5 and g.mana[2] == 60,
		"Silence cancels magic without consuming a charge"
	)

	fresh([2, 0, 1, 3])
	g.start_cast(2)
	g.act(4)
	until_hero(2)
	g.move(0, 2)
	advance(.3)
	check(g.channel.has(2) and g.charges[2] == 5 and g.active_hero() == 0, "Turning suspends a cast")
	g.flee(true)
	check(
		not g.channel and g.smoke == 0 and not g.engaged,
		"Smoke consumes a charge and ends channeling"
	)

	fresh([1, 0, 2, 3])
	g.start_cast(1)
	g.act(4)
	until_hero(1)
	var health = g.hp.duplicate()
	g.progress(1)
	var left = g.enemies[0].hp
	check(
		g.hp[0] == health[0] - 5 and left >= 150 - 58 and left <= 150 - 43 and g.enemies[0].guard == 4,
		"Volley hits original tile and adjacent allies"
	)

	fresh([2, 0, 1, 3])
	g.start_cast(2)
	g.act(4)
	until_hero(2)
	g.damage_enemy(g.target, 999, 1, "Melee")
	g.progress(2)
	check(g.retarget == 2 and g.channel.has(2), "Dead target requires a new selection")
	g.select_target(g.enemies[1])
	g.enemies[1].hp = 100
	g.progress(2)
	left = g.enemies[1].hp
	check(
		left >= 100 - 45 and left <= 100 - 33 and g.charges[2] == 4,
		"Retargeted Flare respects fire resistance"
	)

	fresh([3, 0, 1, 2])
	g.hp[0] = 50
	g.hp[1] = 20
	g.act(7)
	check(
		g.ally_pick == "mend" and g.active_hero() == 3 and g.mana[3] == 100,
		"Mend waits for an ally choice"
	)
	g.act(7)
	check(g.ally_pick == "" and g.active_hero() == 3, "Pressing Mend again cancels the choice")
	g.act(7)
	g.pick_ally(2)
	g.hp[3] = 0
	g.pick_ally(3)
	g.hp[3] = 68
	check(
		g.ally_pick == "mend" and g.hp[2] == 52 and g.active_hero() == 3,
		"Mend refuses unhurt and fallen allies"
	)
	g.pick_ally(0)
	check(
		g.hp[0] == 85 and g.hp[1] == 20 and g.mana[3] == 78 and g.active_hero() == 0,
		"Mend heals the chosen ally, not the most wounded"
	)

	fresh([3, 0, 1, 2])
	g.start_cast(3)
	check(g.ally_pick == "grace" and not g.channel.has(3), "Grace waits for an ally choice")
	g.pick_ally(0)
	check(
		g.channel.has(3) and g.channel[3].ally == 0 and g.mana[3] == 60 and g.active_hero() == 0,
		"Grace can reserve a heal for an unhurt ally"
	)
	until_hero(3)
	g.hp[0] = 30
	g.hp[1] = 10
	g.progress(3)
	check(g.hp[0] == 90 and g.hp[1] == 10 and g.charges[3] == 4, "Grace heals its chosen ally")

	fresh([3, 0, 1, 2])
	g.start_cast(3)
	g.pick_ally(1)
	until_hero(3)
	g.hp[1] = 0
	g.hp[0] = 40
	g.end_turn()
	check(
		g.ally_pick == "grace" and g.channel.has(3) and g.active_hero() == 3,
		"Grace asks again when its ally falls"
	)
	g.pick_ally(0)
	check(g.hp[0] == 100 and not g.channel.has(3), "Grace completes on the new ally")

	# Guard and stagger.
	fresh([2, 0, 1, 3])
	var bell = g.enemies[1]
	bell.wind = 1
	check(bell.guard == 4 and not bell.reel, "Monsters start with their guard up")
	bell.guard = 3
	g.act(6, bell)
	check(
		bell.guard == 0 and bell.reel and bell.wind == 0 and bell.called,
		"Breaking a monster’s guard staggers it and cancels its wind-up"
	)
	var span = g.estimate(0, bell)
	check(span == [18, 24], "Every hit on a staggered monster is a critical")
	until_hero(2)
	check(
		not bell.reel and bell.guard == 4 and g.enemies.size() == 2,
		"A staggered monster spends its turn recovering instead of acting"
	)

	fresh()
	var shell = g.enemies[0]
	g.act(0, shell)
	check(shell.guard == 4, "An axe breaks two guard")
	g.act(1, shell)
	check(shell.guard <= 3, "Each dagger strike that lands breaks one")
	shell.guard = 2
	g.energy[2] = 100
	g.act(2, shell)
	check(shell.guard == 1 and not shell.reel, "A bolt breaks one")
	g.hp[0] = 50
	g.act(7)
	g.pick_ally(0)
	until_hero(0)
	shell.guard = 2
	g.energy[0] = 2
	g.act(0, shell)
	check(shell.guard == 2, "An exhausted swing breaks no guard")
	shell.guard = 1
	shell.hp = 96
	g.act(1, shell)
	check(shell.reel, "Guard stays worn down until it breaks")
	g.flee(true)
	check(shell.guard == 6 and not shell.reel, "Guard is restored when the fight ends")

	fresh()
	g.spawn(3, Vector2i(3, 6), 405, 0.)
	var boss = g.enemies.back()
	boss.awake = true
	check(g.armored(boss, 100) == 60, "The Gaoler’s armour blunts hits while its guard holds")
	g.arrive(boss, true)
	check(boss.guard == 4, "A heavy sweep costs the monster guard")
	g.chip(boss, 4)
	check(boss.reel and g.armored(boss, 100) == 100, "A staggered Gaoler loses its armour")

	var clean = true
	var seen_damage = {}
	for attempt in 40:
		fresh()
		g.combat_rng.seed = attempt
		span = g.estimate(0, g.enemies[0])
		life = g.enemies[0].hp
		g.act(0, g.enemies[0])
		var took = life - g.enemies[0].hp
		seen_damage[took] = true
		var normal = took >= span[0] and took <= span[1]
		clean = clean and (normal or (took >= span[0] * 2 and took <= span[1] * 2))
	check(clean, "A rested attack always lands, inside the previewed range or as a critical")
	check(seen_damage.size() >= 5, "Damage varies from hit to hit")
	var struck = true
	for attempt in 30:
		fresh()
		g.combat_rng.seed = attempt
		hp = g.hp.duplicate()
		g.impact(g.enemies[0], false)
		struck = struck and g.hp != hp
	check(struck, "A monster’s blow always lands on a hero who is not defending")

	# Groups: monsters that share a tile fight in two ranks like the party.
	fresh([1, 0, 2, 3])
	var wall = g.enemies[0]
	var ringer = g.enemies[1]
	g.spawn(2, wall.tile, 22)
	var biter = g.enemies[2]
	biter.awake = true
	check(
		biter.band == wall.band and not g.rear(biter) and g.rear(ringer),
		"A monster spawned onto an occupied tile joins that group’s front rank"
	)
	g.select_target(ringer)
	g.start_cast(1)
	until_hero(1)
	var before = [wall.hp, ringer.hp, biter.hp]
	g.progress(1)
	var lost = [before[0] - wall.hp, before[1] - ringer.hp, before[2] - biter.hp]
	check(
		lost[1] >= 39 and lost[1] <= 53 and lost[0] > 0 and lost[0] < lost[1] and lost[2] > 0 and lost[2] < lost[1],
		"Volley lands in full on its target and splashes the rest of the group"
	)

	fresh([2, 0, 1, 3])
	g.select_target(g.enemies[1])
	g.end_turn()
	check(
		g.active_hero() == 0 and g.target == g.enemies[0],
		"A melee hero’s turn moves the target off a monster they cannot reach"
	)
	g.end_turn()
	g.end_turn()
	g.end_turn()
	advance(4)
	until_hero(2)
	check(g.target == g.enemies[1], "Each hero keeps their own choice of target")

	fresh([])
	var from = g.enemies[0].tile
	g.tile = Vector2i(4, 8)
	g.march(g.enemies[0], from + Vector2i.UP)
	check(
		g.enemies[1].tile == from + Vector2i.UP and g.enemies[0].tile == g.enemies[1].tile,
		"A group moves as one"
	)
	var hits = {}
	for attempt in 40:
		fresh()
		g.combat_rng.seed = attempt
		hp = g.hp.duplicate()
		g.impact(g.enemies[1], false)
		for h in 4:
			if g.hp[h] < hp[h]:
				hits[g.order.find(h)] = true
	check(hits.has(2) or hits.has(3), "The rear rank can strike the party’s rear row")
	hits = {}
	for attempt in 40:
		fresh()
		g.combat_rng.seed = attempt
		hp = g.hp.duplicate()
		g.impact(g.enemies[0], false)
		for h in 4:
			if g.hp[h] < hp[h]:
				hits[g.order.find(h)] = true
	check(not hits.has(2) and not hits.has(3), "The front rank can only reach the party’s front row")

	var gen = load("res://scripts/layout.gd")
	var fair = true
	var grouped = 0
	for run in 60:
		for place in gen.Dungeons.ALL:
			for d in 4:
				var by_tile = {}
				for foe in gen.make(run, place, d).foes:
					by_tile[foe[1]] = by_tile.get(foe[1], []) + [foe[0]]
				for kinds in by_tile.values():
					var melee = kinds.filter(func(k): return k != 1).size()
					fair = fair and kinds.size() <= 4 and melee <= 2 and kinds.size() - melee <= 2
					# A Wickling never stands alone: it would have nothing to hide behind.
					fair = fair and (melee > 0 or kinds.size() == 0)
					if kinds.size() > 1:
						grouped += 1
	check(fair, "Generated groups hold at most four, two to a rank, with melee in front")
	check(grouped >= 60 * 2 * 12, "Most generated encounters are groups")

	# The action bar: keys 1–4 follow whatever the bar shows.
	fresh()
	var bar = g.hud.slots()
	var titles = bar.map(func(x): return x.title)
	check(
		titles == ["Axe", "Guard", "Crush", "Defend"],
		"The bar lists the active hero’s attack, skill, cast and defend"
	)
	g.press(0)
	check(g.energy[0] == 95 and g.active_hero() == 1, "Key 1 attacks with the active hero")
	g.press(3)
	check(g.guarding.has(1) and g.active_hero() == 2, "Key 4 defends")
	g.press(2)
	check(g.channel.has(2) and g.active_hero() == 3, "Key 3 starts the cast")
	g.hp[0] = 50
	g.press(1)
	bar = g.hud.slots()
	check(
		g.ally_pick == "mend" and bar.size() == 4 and bar[0].on and not bar[1].on,
		"Choosing a heal turns the bar into the allies it can reach"
	)
	g.press(1)
	check(g.ally_pick == "mend" and g.active_hero() == 3, "An unhurt ally cannot be picked")
	g.press(0)
	check(g.hp[0] == 85 and g.active_hero() != 3, "Keys 1–4 pick the ally")
	until_hero(2)
	bar = g.hud.slots()
	check(
		bar.size() == 2 and bar[0].title == "Release Flare" and bar[1].title == "Cancel",
		"A held cast leaves only release and cancel"
	)
	g.press(1)
	check(not g.channel.has(2) and g.active_hero() != 2, "Key 2 cancels the held cast and ends the turn")
	# Brom's Guard keeps the Wickling from silencing the second attempt.
	until_hero(0)
	g.act(4)
	until_hero(2)
	g.press(2)
	until_hero(2)
	g.press(0)
	check(g.charges[2] == 4 and not g.channel.has(2), "Key 1 releases the held cast")

	fresh([1, 0, 2, 3])
	g.press(1)
	until_hero(1)
	g.press(1)
	check(
		g.active_hero() == 1 and g.message == "Skill recovering" and not g.hud.slots()[1].on,
		"A button that is not ready explains itself and spends nothing"
	)

	fresh()
	check(g.estimate(0, g.enemies[0]) == [9, 12], "The preview gives the range a hit can deal")
	g.spawn(2, Vector2i(3, 6), 22, 0.)
	var skitter = g.enemies.back()
	check(g.estimate(2, skitter) == [7, 9], "Undiscovered weaknesses stay out of the preview")
	g.record(skitter, "traits", g.TRAITS[2])
	check(g.estimate(2, skitter) == [10, 13], "Known weaknesses show in the preview")
	g.energy[0] = 2
	check(g.estimate(0, g.enemies[0]) == [4, 6], "The preview accounts for low stamina")
	check(g.estimate(5, g.enemies[0]) == [26, 35], "Lunge previews its reduced damage")
	check(g.estimate(6, g.enemies[0]) == [22, 30], "Frost previews its reduced damage")
	check(g.cast_estimate(0, g.enemies[0]) == [53, 71], "Crush previews its reduced damage")
	check(g.cast_estimate(1, g.enemies[0]) == [43, 57], "Volley previews its direct hit")
	check(g.cast_estimate(2, g.enemies[0]) == [66, 90], "Flare previews its reduced damage")
	var attack = g.hud.slots()[0]
	check(
		attack.chip == 0 and attack.cost == "Tired",
		"The attack button warns that a tired swing breaks no guard"
	)
	g.energy[0] = 100
	g.enemies[0].guard = 2
	check(g.hud.slots()[0].sub.contains("BREAK"), "The button says when a hit will break guard")

	# Staging: the same rules played out over timed beats.
	fresh([0, 1, 2, 3], true)
	life = g.target.hp
	g.act(0, g.target)
	check(
		g.target.hp == life and g.busy() and not g.choice() and g.active_hero() == 0,
		"A swing winds up before it lands"
	)
	g.act(0, g.target)
	g.end_turn()
	g.move(0, 2)
	check(
		g.energy[0] == 95 and not g.guarding.has(0) and g.facing == 0,
		"Input waits while the swing plays"
	)
	for n in 12:
		if g.freeze > 0 or g.fx.any(func(f): return f.kind == "num"):
			break
		g.tick(1. / 60.)
	var landed = g.fx.any(func(f): return f.kind == "num")
	check(landed and g.active_hero() == 0, "The blow lands before the turn passes")
	if g.freeze > 0:
		var clock = g.time
		g.tick(.01)
		check(g.time == clock and g.target.hit > .3, "A hit holds the frame while the target flashes")
	advance(.7)
	check(g.active_hero() == 1 and g.choice(), "The turn passes after a beat")
	g.act(1, g.target)
	check(g.fx.filter(func(f): return f.kind == "swing").size() == 1, "Daggers open with one swing")
	advance(.26)
	check(
		g.fx.filter(func(f): return f.kind == "swing").size() == 2 and g.active_hero() == 1,
		"The off-hand follows as its own strike"
	)
	advance(.8)
	check(g.active_hero() == 2 and g.choice(), "Both strikes finish before the next turn")
	for h in [2, 3]:
		g.end_turn()
		advance(.4)
	var monster = g.enemies[0]
	hp = g.hp.duplicate()
	for n in 60:
		if monster.lunge >= 0:
			break
		g.tick(1. / 60.)
	check(
		g.acting == monster and monster.lunge >= 0 and g.hp == hp and g.busy(),
		"A monster rears back before it strikes"
	)
	advance(.36)
	var felt = g.fx.any(
		func(f): return f.kind == "card" and (f.text == "Evade" or f.text.begins_with("−"))
	)
	check(felt and monster.lunge >= 0, "Its blow resolves when the lunge connects")
	advance(.5)
	check(monster.lunge < 0 and not g.busy(), "The monster settles back before play moves on")

	fresh([0, 1, 2, 3], true)
	g.damage_enemy(g.enemies[1], 999, 1, "Melee")
	var last = g.enemies[0]
	last.hp = 1
	g.target = last
	for n in 200:
		if not g.engaged:
			break
		if g.choice():
			g.press(0)
		g.tick(1. / 60.)
	check(
		not g.engaged and last.hp == 0 and not g.busy() and last.sprite.visible,
		"A killing blow ends the fight while the monster is still falling"
	)
	advance(1.2)
	check(not last.sprite.visible and g.freeze <= 0, "The fallen monster sinks out of sight")

	fresh()
	var unseen = func(f): return f.kind == "side"
	g.impact(g.enemies[0], false)
	check(not g.fx.any(unseen), "A blow from ahead needs no direction mark")
	g.facing = posmod(g.facing + 1, 4)
	g.impact(g.enemies[0], false)
	check(
		g.fx.filter(unseen).map(func(f): return f.dir) == [3],
		"A blow from outside the view marks the side it came from"
	)
	g.free()
	await create_timer(.6).timeout
	quit(fails)
