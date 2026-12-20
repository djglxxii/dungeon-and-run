extends SceneTree


func click(p):
	var ev = InputEventMouseButton.new()
	ev.position = p
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_LEFT
	root.push_input(ev, true)
	ev = ev.duplicate()
	ev.pressed = false
	root.push_input(ev, true)


func key(k):
	var ev = InputEventKey.new()
	ev.pressed = true
	ev.keycode = k
	root.push_input(ev, true)
	ev = ev.duplicate()
	ev.pressed = false
	root.push_input(ev, true)


func wait_frames():
	for i in 4:
		await process_frame


func click_command(g, cmd):
	for hit in g.hud.hits:
		if hit[1] == cmd:
			click(hit[0].get_center())
			return
	assert(false, "Missing control " + str(cmd))


func test_slots(g):
	g.set_process(false)
	g.staged = false
	g.hp[0] = 90
	g.hp[1] = 10
	g.hud.queue_redraw()
	await wait_frames()
	click_command(g, ["supply", 0, 0])
	assert(g.hp[0] == 100 and g.hp[1] == 10 and g.potions == 2)
	g.use_supply(0, 0)
	assert(g.potions == 2)
	g.hp[0] = 50
	g.enter(g.state.trap, g.Cells.DIR.find(g.state.foes[0][1] - g.state.trap))
	g.surprise = 0
	g.arrange([{"hero": 0, "init": 99}, {"hero": 1, "init": 98}])
	g.hud.queue_redraw()
	await wait_frames()
	g.use_supply(1, 0)
	assert(g.potions == 2 and g.active_hero() == 0)
	click_command(g, ["supply", 0, 0])
	assert(g.hp[0] == 90 and g.potions == 1 and g.active_hero() == 1)
	assert(g.ready_slot(0, g.DRAUGHT) == -1)
	g.hud.queue_redraw()
	await wait_frames()
	click_command(g, ["supply", 1, 1])
	assert(not g.engaged and g.smoke == 0 and g.ready_slot(0, g.DRAUGHT) == 0)
	print("PASS Card targeting, shared stock, turn limits, smoke and refill")


func _initialize():
	await process_frame
	var g = load("res://scripts/trip.gd").new()
	g.saving = false
	root.add_child(g)
	await wait_frames()
	assert(g.party == [-1, -1, -1, -1])
	key(KEY_ENTER)
	await wait_frames()
	assert(g.dialog == "")
	# The Guild Hall building opens the recruits.
	click(Vector2(424, 250))
	await wait_frames()
	assert(g.dialog == "guild")
	key(KEY_ESCAPE)
	await wait_frames()
	key(KEY_G)
	await wait_frames()
	assert(g.dialog == "guild")
	click_command(g, ["town", "pool2"])
	await wait_frames()
	assert(g.candidate == 2)
	var third = g.recruits[2].name
	click_command(g, ["town", "hire2"])
	await wait_frames()
	assert(g.HEROES[0] == third and g.member == 0)
	click_command(g, ["town", "INT"])
	assert(g.careers[0].bonus == [3])
	click_command(g, ["town", "name"])
	var letter = InputEventKey.new()
	letter.keycode = KEY_T
	letter.unicode = 84
	letter.pressed = true
	root.push_input(letter, true)
	key(KEY_ENTER)
	assert(g.HEROES[0] == "T")
	for n in 3:
		await wait_frames()
		click_command(g, ["town", "hire0"])
	await wait_frames()
	assert(g.party_ready())
	key(KEY_ENTER)
	await wait_frames()
	assert(g.dialog == "map")
	key(KEY_ESCAPE)
	await wait_frames()
	click(Vector2(609, 32))
	assert(g.potions == 4)
	key(KEY_I)
	await wait_frames()
	assert(g.sheet)
	click_command(g, ["focus", 1])
	await wait_frames()
	click_command(g, ["assign", 1, 1])
	assert(g.supplies[g.party[1]] == [g.DRAUGHT, ""] and g.supplies[g.party[0]][1] == g.SMOKE)
	click_command(g, ["assign", 1, 1])
	assert(g.supplies[g.party[1]] == [g.DRAUGHT, g.DRAUGHT])
	key(KEY_I)
	await wait_frames()
	click(Vector2(1440, 845))
	await wait_frames()
	assert(g.dialog == "map")
	# A locked location stays shut. A dungeon opens its level picker.
	click(Vector2(800, 473))
	await wait_frames()
	assert(g.dialog == "map" and g.chosen == "" and g.home)
	click(Vector2(585, 852))
	await wait_frames()
	assert(g.chosen == "Brine Cells")
	key(KEY_ESCAPE)
	await wait_frames()
	assert(g.dialog == "map" and g.chosen == "")
	key(KEY_1)
	await wait_frames()
	assert(g.chosen == "Brine Cells")
	click_command(g, ["town", "level2"])
	await wait_frames()
	assert(g.home and g.chosen == "Brine Cells")
	click_command(g, ["town", "level1"])
	await wait_frames()
	assert(not g.home and g.depth == 0)
	key(KEY_M)
	await wait_frames()
	assert(g.full_map)
	# Click the party's own tile on the full map to pin it.
	var across = g.state.plan.size()
	click(Vector2(800, 450) + Vector2(g.tile - Vector2i(across / 2, across / 2)) * (585 / across))
	assert(g.state.pins == [g.tile])
	key(KEY_ESCAPE)
	key(KEY_X)
	await wait_frames()
	assert(g.dialog == "leave")
	key(KEY_ESCAPE)
	await wait_frames()
	assert(g.dialog == "" and not g.home)
	# The way on completes the level and offers the choice.
	g.tile = g.state.down
	g.interact()
	await wait_frames()
	assert(g.dialog == "onward" and g.won)
	key(KEY_ESCAPE)
	await wait_frames()
	assert(g.dialog == "" and not g.home)
	g.interact()
	await wait_frames()
	click_command(g, ["town", "onward"])
	await wait_frames()
	assert(g.depth == 1 and not g.won and g.dialog == "")
	var stress = g.careers[g.party[0]].stress
	key(KEY_X)
	await wait_frames()
	assert(g.dialog == "leave")
	key(KEY_ENTER)
	await wait_frames()
	assert(g.home and g.careers[g.party[0]].stress == stress + 12)
	click(Vector2(1070, 330))
	await wait_frames()
	assert(g.dialog == "" and g.report.begins_with("Party rested"))
	click(Vector2(120, 855))
	key(KEY_BACKSPACE)
	g.seed_text = "9123"
	key(KEY_ENTER)
	await wait_frames()
	assert(current_scene.world_seed == 9123 and current_scene.careers.is_empty())
	current_scene.hire_starters()
	key(KEY_ENTER)
	await wait_frames()
	key(KEY_2)
	await wait_frames()
	key(KEY_1)
	await wait_frames()
	assert(not current_scene.home and current_scene.dungeon == "Beacon Stair")
	await test_slots(current_scene)
	current_scene.free()
	await create_timer(.8).timeout
	print("PASS New seed and map pin")
	print("PASS Town, recruiting, shop, roster, level picker, depart, map, level choice, retreat, rest")
	quit()
