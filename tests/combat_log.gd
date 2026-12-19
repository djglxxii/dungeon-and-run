extends SceneTree

var g
var path = "user://test-combat-%d.jsonl" % OS.get_process_id()


# Step onto the trap tile beside the floor's watch, a lone Crustguard.
func contact():
	var f = g.state
	g.enter(f.trap, [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT].find(f.foes[0][1] - f.trap))
	assert(g.engaged)
	return g.enemies[0]


func _initialize():
	await process_frame
	g = load("res://scripts/trip.gd").new()
	g.saving = false
	g.staged = false
	g.world_seed = 1701
	g.combat_rng.seed = 142
	root.add_child(g)
	g.set_process(false)
	g.hire_starters()
	assert(g.combat_log.path.is_empty())
	g.combat_log.path = path
	g.build()
	var foe = contact()
	g.hp[1] -= 8
	g.heal(35, 1, "Mend", 3)
	var max_hp = g.HP[1]
	g.venom[1] = 12.
	g.wound(1, 999)
	g.wound(2, 999)
	assert(g.hp[1] == 0 and g.hp[2] == 0 and g.ally_error(1, true))
	g.chip(foe, 6)
	g.blow = "Axe"
	g.damage_enemy(foe, 150, 0, "Melee")
	assert(not g.engaged and g.hp[1] == 1 and g.hp[2] == 1)
	assert(g.venom[1] == 0 and g.HP[1] == max_hp - 10)
	g.heal(100, 1, "Mend", 3)
	assert(g.hp[1] == max_hp - 10)
	contact()
	while not g.choice():
		g.tick(.1)
	g.wound(2, 999)
	g.flee(true)
	assert(not g.engaged and g.hp[2] == 0)
	foe = contact()
	g.damage_enemy(foe, 999, 0, "Melee")
	assert(g.hp[2] == 0)
	contact()
	for i in 4:
		g.wound(i, 999)
	g.tick(.1)
	assert(g.home and g.hp.max() == 0)
	g.rest()
	assert(g.HP[1] == max_hp - 20)
	g.service("heal")
	assert(g.HP[1] == max_hp and g.careers[1].injury == 0)
	g.build()
	contact()
	g.free()

	var file = FileAccess.open(path, FileAccess.READ)
	var rows = []
	while file.get_position() < file.get_length():
		rows.append(JSON.parse_string(file.get_line()))
	file.close()
	DirAccess.remove_absolute(path)
	assert(rows.map(func(r): return r.outcome) == ["victory", "escape", "victory", "defeat", "quit"])
	var first = rows[0]
	assert(first.seed == 1701 and first.floor == 1 and first.dungeon == "Brine Cells")
	assert(first.end_party.Vera.hp == 1 and first.end_party.Vera.career.injury == 10)
	assert(first.events.filter(func(r): return r.type == "revive").size() == 2)
	var hit = first.events.filter(func(r): return r.type == "hit")[0]
	assert(hit.actor == "Brom" and hit.critical and hit.staggered and hit.move == "Axe")
	assert(hit.damage == 300 and hit.hp == 257 and first.foes[hit.target].hp == 257)
	assert(first.events.filter(func(r): return r.type == "heal")[0].hp == 8)
	assert(rows[3].end_party.values().all(func(h): return h.hp == 0))
	print("PASS Victory recovery, venom removal, escape, injury stacking and treatment")
	print("PASS Fight boundaries, append, effective healing, overkill, stagger and outcomes")
	await create_timer(.8).timeout
	quit()
