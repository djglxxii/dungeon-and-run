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
	g.full_map = false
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
	g.enter(g.state.down, 0)
	g.interact()
	await capture("level-complete")
	g.service("cancel")
	g.depth = g.Layout.FLOORS - 1
	g.won = false
	g.build()
	g.enter(Vector2i(7, 6), 0)
	run(3)
	hero_turn(0)
	await capture("gaoler-play")
	g.full_map = true
	await capture("vault-map")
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
	quit()
