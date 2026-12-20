extends SceneTree
# Generated levels over many seeds: every check in Layout.problems() on each
# level, plus determinism, objective coverage, variety and size targets. Prints
# a metrics summary per level so the generator can be judged.
#
#   godot --headless -s tests/layout.gd                    2000 seeds per level
#   BRINE_SEEDS=200 godot --headless -s tests/layout.gd    a quicker pass

const Layout = preload("res://scripts/layout.gd")
# Steps of the shortest walk that completes each level, [least, most].
const WALK = [[30, 85], [35, 95], [40, 140], [40, 160]]
# Required fights per level, [least, most].
const REQUIRED = [[2, 2], [3, 4], [3, 4], [3, 4]]
var fails = 0


func verify(ok, what):
	if not ok:
		fails += 1
		push_error(what)
	return ok


func spread(values):
	var lo = values.min()
	var hi = values.max()
	var total = 0.
	for v in values:
		total += v
	var counts = {}
	for v in values:
		counts[v] = counts.get(v, 0) + 1
	var keys = counts.keys()
	keys.sort()
	var hist = ""
	if keys.size() <= 8:
		hist = "  [" + ", ".join(keys.map(func(k): return "%s:%d" % [k, counts[k]])) + "]"
	return "%s–%s mean %.1f%s" % [lo, hi, total / values.size(), hist]


func _initialize():
	var seeds = int(OS.get_environment("BRINE_SEEDS")) if OS.has_environment("BRINE_SEEDS") else 2000
	var started = Time.get_ticks_msec()
	for place in Layout.Dungeons.ALL:
		var def = Layout.Dungeons.ALL[place]
		var means = []
		for depth in def.levels.size():
			var lv = def.levels[depth]
			var rows = {"rooms": [], "path": [], "loops": [], "dead_ends": [], "required": [], "size": [], "attempt": [], "corridor": []}
			var kinds = {}
			var plans = {}
			var graphs = {}
			var broken = 0
			for s in seeds:
				var f = Layout.make(s, place, depth)
				if f.is_empty():
					broken += 1
					continue
				var trouble = Layout.problems(f)
				if not verify(trouble.is_empty(), "%s level %d seed %d: %s" % [place, depth + 1, s, trouble]):
					continue
				if s < 100:
					verify(f == Layout.make(s, place, depth), "%s level %d seed %d is not deterministic" % [place, depth + 1, s])
				var m = Layout.stats(f)
				for k in m:
					if rows.has(k):
						rows[k].append(m[k])
				for l in f.links:
					rows.corridor.append(l.tiles.size())
				kinds[f.objective.kind] = kinds.get(f.objective.kind, 0) + 1
				plans["\n".join(f.plan)] = true
				graphs[str(f.rooms.map(func(r): return [r.role, r.links.size()]))] = true
				var req = REQUIRED[depth]
				verify(m.required >= req[0] and m.required <= req[1], "%s level %d seed %d: %d required fights" % [place, depth + 1, s, m.required])
				verify(m.path >= WALK[depth][0] and m.path <= WALK[depth][1], "%s level %d seed %d: walk of %d steps" % [place, depth + 1, s, m.path])
				verify(not lv.loop or m.loops >= 1, "%s level %d seed %d has no loop" % [place, depth + 1, s])
				verify(f.groups[0].role == "watch" and f.foes[0][1] == f.groups[0].tile, "%s level %d seed %d: the watch is not the first group" % [place, depth + 1, s])
			var made = seeds - broken
			verify(broken == 0, "%s level %d: %d of %d seeds failed to generate" % [place, depth + 1, broken, seeds])
			for kind in lv.objectives:
				verify(kinds.get(kind, 0) > 0, "%s level %d never rolls %s" % [place, depth + 1, kind])
			verify(plans.size() >= made * .95, "%s level %d: only %d distinct plans" % [place, depth + 1, plans.size()])
			verify(graphs.size() >= 3, "%s level %d: only %d distinct room graphs" % [place, depth + 1, graphs.size()])
			var retries = 0.
			for a in rows.attempt:
				retries += a
			var total_rooms = 0.
			for r in rows.rooms:
				total_rooms += r
			means.append(total_rooms / maxi(1, rows.rooms.size()))
			print("%s level %d  %s  (%d seeds)" % [place, depth + 1, lv.title, made])
			print("   objectives %s   distinct plans %d   distinct room graphs %d   retries per level %.3f   levels needing a retry %d" % [
				kinds, plans.size(), graphs.size(), retries / maxi(1, made), rows.attempt.filter(func(a): return a > 0).size()])
			for k in ["rooms", "path", "loops", "dead_ends", "required", "corridor", "size"]:
				print("   %-10s %s" % [k, spread(rows[k])])
		for i in range(1, means.size()):
			verify(means[i] > means[i - 1], "%s: room counts do not grow with depth %s" % [place, means])
		var boss = Layout.make(1, place, Layout.FLOORS - 1)
		verify(boss.boss and Layout.valid(boss), "%s boss vault" % place)
	print("Took %.1f s" % ((Time.get_ticks_msec() - started) / 1000.))
	if fails == 0:
		print("PASS %d seeds for each generated level of both dungeons: valid, deterministic, varied and in range" % seeds)
	quit(fails)
