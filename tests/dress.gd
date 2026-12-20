extends SceneTree
# Room dressing keeps its rules on every level of both dungeons: nothing stands
# on a doorway, a mark, a group's post, the trap or the front of the hidden
# cell; no room holds more than two lamps; and a level is dressed the same way
# every time, including once the party has taken its items.

const Cells = preload("res://scripts/cells.gd")
const Layout = preload("res://scripts/layout.gd")
const SEEDS = 12
var passed = 0
var failed = 0


func check(ok, what):
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", what)


func dress(state):
	var c = Cells.new()
	c.plan = state.plan
	c.floor_state = state
	root.add_child(c)
	return c


func _initialize():
	await process_frame
	for place in Layout.Dungeons.ALL:
		for level in range(1, Layout.FLOORS):
			for n in SEEDS:
				var f = Layout.make(n + 1, place, level - 1)
				var tag = "%s level %d seed %d" % [place, level, n + 1]
				var c = dress(f)
				var off = {}
				for p in f.fixed:
					off[p] = true
				for g in f.groups:
					off[g.tile] = true
				off[f.trap] = true
				for link in f.links:
					off[link.tiles[0]] = true
					off[link.tiles[-1]] = true
				for d in Layout.DIR:
					if Layout.open(f.plan, f.hidden + d):
						off[f.hidden + d] = true
				var clean = true
				for item in c.dressed:
					for t in item.tiles:
						if off.has(t):
							clean = false
							print("  %s on %s in room %d" % [item.prop, t, item.room])
				check(clean, tag + ": props keep off doorways, marks, posts and the trap")
				check(c.lamps.values().all(func(k): return k <= 2), tag + ": at most two lamps a room")
				check(c.dressed.size() > f.rooms.size(), tag + ": rooms are furnished")
				var again = dress(f)
				check(c.dressed == again.dressed and c.lamps == again.lamps, tag + ": dressed the same way twice")
				# Taking every item erases its mark; the dressing must not move.
				var taken = f.duplicate(true)
				for p in taken.marks.keys():
					if taken.marks[p] in ["key", "plate", "chest"]:
						taken.marks.erase(p)
				var later = dress(taken)
				check(c.dressed == later.dressed, tag + ": dressing survives taken items")
				for p in c.blocked:
					check(f.marks.has(p), tag + ": only marks block a tile")
				c.free()
				again.free()
				later.free()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
