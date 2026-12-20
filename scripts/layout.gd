extends RefCounted
# Level generation and checking.
#
# A generated level is built in layers, and the result keeps each of them so
# later stages and tools can read it:
#   1. dungeons.gd  the level's fixed identity: title, size, signature room,
#                   room types, objective pool and monster groups.
#   2. mission.gd   a graph of rooms with roles, shaped by the rolled objective,
#                   with groups posted by role before any geometry exists.
#   3. embed()      the graph on a coarse lattice. Each room takes one cell, or
#                   two for a long signature room, and each link a run of
#                   neighbouring cells, so no two spaces can meet by accident.
#   4. realise()    rooms of their type's size inside their cells, one-tile
#                   corridors between them, then furnish() places the stairs,
#                   gate, objective items, rewards and groups.
# problems() lists everything wrong with a level, and dump() draws one as text.
#
# The last level of a dungeon is the authored VAULT, and arena() builds the
# single-fight locations. Both keep the fixed fifteen-tile positions.

const Dungeons = preload("res://scripts/dungeons.gd")
const Mission = preload("res://scripts/mission.gd")

const START = Vector2i(7, 13)
const GATE = Vector2i(7, 2)
const DOWN = Vector2i(7, 1)
const DIR = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const VAULT = [
	"###############",
	"#####.....#####",
	"#####.....#####",
	"###...#.#...###",
	"###.........###",
	"###...#.#...###",
	"#####.....#####",
	"######...######",
	"#######.#######",
	"######...######",
	"######...######",
	"######...######",
	"#######.#######",
	"#######.#######",
	"###############"
]

# Levels in a dungeon, the last being the boss.
const FLOORS = 5
# No group stands closer to the entrance than this many steps, and groups in
# different rooms keep this far apart so one fight does not pull in the next.
const QUIET = 10
const SPREAD = 5
# Base life of ordinary monsters. The campaign scales it by a level's rating.
const LIFE = [190, 110, 80]
# Provisional: the group carrying the key has this much more life.
const WARDEN = 1.3
# Generation retries with derived seeds this many times before giving up, and
# each lattice search gives up after SEARCH placements: a fresh seed finds a
# layout sooner than deep backtracking does.
const TRIES = 40
const SEARCH = 120
# Signature shapes: the lattice cells they span and their side lengths along
# and across that span. A one-cell shape takes both sides from "long".
const SHAPES = {
	"ring": {"foot": Vector2i(1, 1), "long": [5, 7], "short": [5, 7]},
	"racks": {"foot": Vector2i(1, 1), "long": [7, 7], "short": [7, 7]},
	"hall": {"foot": Vector2i(2, 1), "long": [9, 12], "short": [5, 7]},
	"channels": {"foot": Vector2i(2, 1), "long": [9, 12], "short": [5, 5]},
	"cellblock": {"foot": Vector2i(2, 1), "long": [9, 13], "short": [5, 5]},
	"bays": {"foot": Vector2i(2, 1), "long": [9, 12], "short": [5, 5]}
}
# Owners on the tile grid while a level is laid out.
const CORRIDOR = 1000
const HIDDEN = 2000
# Corridors pay this much extra per turn, so they run straight where they can,
# and are never longer than LONGEST tiles.
const TURN = 3
const LONGEST = 12


static func size(f):
	return f.plan.size()


static func open(plan, p):
	return (
		p.x >= 0
		and p.y >= 0
		and p.y < plan.size()
		and p.x < plan[p.y].length()
		and plan[p.y][p.x] == "."
	)


static func distances(plan, blocked, origin = START):
	var frontier = [origin]
	var dist = {origin: 0}
	for p in frontier:
		for d in DIR:
			var n = p + d
			if n != blocked and open(plan, n) and not dist.has(n):
				frontier.append(n)
				dist[n] = dist[p] + 1
	return dist


# A level of a dungeon, generated from the seed. The same seed always gives
# the same level.
static func make(run_seed, place, depth):
	var def = Dungeons.ALL[place]
	if depth >= FLOORS - 1:
		return vault(def.tower)
	var lv = def.levels[depth]
	var rng = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, place, depth])
	var kind = Mission.pick(lv.objectives, rng)
	var count = rng.randi_range(lv.rooms[0], lv.rooms[1])
	for attempt in TRIES:
		var sub = RandomNumberGenerator.new()
		sub.seed = hash([run_seed, place, depth, attempt])
		var m = Mission.build(lv, kind, count, sub)
		var f = realise(m, sub)
		if f.is_empty():
			continue
		f.merge({
			"place": place, "title": lv.title, "tower": def.tower, "level": depth, "boss": false,
			"words": def.words, "attempt": attempt
		})
		if problems(f).is_empty():
			return f
	push_error("No layout for %s level %d at seed %d after %d tries" % [place, depth + 1, run_seed, TRIES])
	return {}


static func vault(tower):
	var f = {
		"plan": VAULT.duplicate(),
		"tower": tower,
		"level": FLOORS - 1,
		"boss": true,
		"pins": [],
		"marks": {START: "up"},
		"foes": [[3, Vector2i(7, 5), 520]],
		"seen": {},
		"unlocked": false,
		"key": false,
		"secret": false,
		"start": START,
		"heading": 0,
		"gate": GATE,
		"down": DOWN,
		"trap": Vector2i(7, 7),
		"groups": []
	}
	if tower:
		# An open lantern gallery with twin aisles around the central dais.
		f.plan[6] = "###.........###"
		f.plan[7] = "###.###.###.###"
		f.plan[8] = "###.........###"
		f.foes = [[4, Vector2i(7, 5), 600]]
	return f


# ---------------------------------------------------------------------------
# Lattice embedding.

static func footprints(room):
	if room.shape == "plain" or SHAPES[room.shape].foot == Vector2i.ONE:
		return [Vector2i.ONE]
	var f = SHAPES[room.shape].foot
	return [f, Vector2i(f.y, f.x)]


static func other(link, r):
	return link.rooms[1] if link.rooms[0] == r else link.rooms[0]


# Rooms in breadth-first order from the entrance, each placed beside the room
# it was reached from. Every link to a room already placed must find a run
# through at most one free cell, which is how loops close.
static func embed(m, rng):
	var area = 0
	for r in m.rooms:
		area += footprints(r)[0].x * footprints(r)[0].y
	var side = ceili(sqrt(area * 1.7))
	var order = [0]
	var tree = {0: -1}
	for r in order:
		for l in m.rooms[r].links:
			var o = other(m.links[l], r)
			if not tree.has(o):
				tree[o] = l
				order.append(o)
	var ctx = {"m": m, "rng": rng, "side": side, "order": order, "tree": tree, "cell": {}, "cross": {}, "budget": SEARCH}
	ctx.at = []
	ctx.at.resize(m.rooms.size())
	ctx.route = []
	ctx.route.resize(m.links.size())
	if not settle(ctx, 0):
		return {}
	return {"at": ctx.at, "route": ctx.route, "side": side, "order": order}


static func settle(ctx, k):
	if k == ctx.order.size():
		return true
	ctx.budget -= 1
	if ctx.budget < 0:
		return false
	var m = ctx.m
	var r = ctx.order[k]
	for rect in spots(ctx, r):
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				ctx.cell[Vector2i(x, y)] = r
		ctx.at[r] = rect
		var routed = []
		var ok = true
		for l in m.rooms[r].links:
			var o = other(m.links[l], r)
			if ctx.at[o] == null:
				continue
			var path = run(ctx, rect, ctx.at[o], 1)
			if path.is_empty():
				ok = false
				break
			if m.links[l].rooms[0] != r:
				path.reverse()
			claim(ctx, l, path, true)
			routed.append(l)
		if ok and settle(ctx, k + 1):
			return true
		for l in routed:
			claim(ctx, l, ctx.route[l], false)
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				ctx.cell.erase(Vector2i(x, y))
		ctx.at[r] = null
	return false


# Where a room may go: touching the room it hangs from, or one cell away
# with a corridor cell between.
static func spots(ctx, r):
	var side = ctx.side
	var found = []
	var parent = null
	if ctx.tree[r] >= 0:
		parent = ctx.at[other(ctx.m.links[ctx.tree[r]], r)]
	for f in footprints(ctx.m.rooms[r]):
		var lo = Vector2i.ZERO
		var hi = Vector2i(side - f.x, side - f.y)
		if parent != null:
			lo = Vector2i(maxi(0, parent.position.x - f.x - 1), maxi(0, parent.position.y - f.y - 1))
			hi = Vector2i(mini(hi.x, parent.end.x + 1), mini(hi.y, parent.end.y + 1))
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var rect = Rect2i(x, y, f.x, f.y)
				if taken(ctx, rect):
					continue
				var gap = 0 if parent == null else apart(rect, parent)
				if gap > 1:
					continue
				# Rooms that close a loop prefer to sit right beside the room
				# they close it with, keeping the loop's corridor short.
				var closing = 0
				for l in ctx.m.rooms[r].links:
					var o = other(ctx.m.links[l], r)
					if l != ctx.tree[r] and ctx.at[o] != null:
						closing += mini(apart(rect, ctx.at[o]), 3)
				found.append([gap * 2 + closing * 1.5 + ctx.rng.randf() * 1.2, rect])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.slice(0, 7).map(func(e): return e[1])


static func taken(ctx, rect):
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			if ctx.cell.has(Vector2i(x, y)):
				return true
	return false


# Lattice steps between two rects, less one: 0 when they share a side.
static func apart(a, b):
	var best = 99
	for ax in range(a.position.x, a.end.x):
		for ay in range(a.position.y, a.end.y):
			for bx in range(b.position.x, b.end.x):
				for by in range(b.position.y, b.end.y):
					best = mini(best, absi(ax - bx) + absi(ay - by) - 1)
	return best


static func crossing(a, b):
	return Vector4i(a.x, a.y, b.x, b.y) if a < b else Vector4i(b.x, b.y, a.x, a.y)


# The shortest run of cells from rect a to rect b through at most `limit`
# free cells, never crossing a cell boundary another link already uses.
static func run(ctx, a, b, limit):
	var prev = {}
	var depth = {}
	var frontier = []
	for x in range(a.position.x, a.end.x):
		for y in range(a.position.y, a.end.y):
			var c = Vector2i(x, y)
			frontier.append(c)
			prev[c] = null
			depth[c] = 0
	var dirs = DIR.duplicate()
	Mission.shuffle(dirs, ctx.rng)
	var i = 0
	while i < frontier.size():
		var c = frontier[i]
		i += 1
		for d in dirs:
			var n = c + d
			if ctx.cross.has(crossing(c, n)) or a.has_point(n):
				continue
			if b.has_point(n):
				var path = [n, c]
				while prev[path.back()] != null:
					path.append(prev[path.back()])
				path.reverse()
				return path
			if depth[c] >= limit or prev.has(n) or ctx.cell.has(n):
				continue
			if n.x < 0 or n.y < 0 or n.x >= ctx.side or n.y >= ctx.side:
				continue
			prev[n] = c
			depth[n] = depth[c] + 1
			frontier.append(n)
	return []


static func claim(ctx, l, path, on):
	for j in path.size():
		if j > 0 and j < path.size() - 1:
			if on:
				ctx.cell[path[j]] = -1 - l
			else:
				ctx.cell.erase(path[j])
		if j > 0:
			if on:
				ctx.cross[crossing(path[j - 1], path[j])] = l
			else:
				ctx.cross.erase(crossing(path[j - 1], path[j]))
	ctx.route[l] = path if on else null


static func turned(c, t, side):
	var p = c
	if t & 4:
		p = Vector2i(p.y, p.x)
	if t & 1:
		p.x = side - 1 - p.x
	if t & 2:
		p.y = side - 1 - p.y
	return p


static func turned_rect(r, t, side):
	var a = turned(r.position, t, side)
	var b = turned(r.end - Vector2i.ONE, t, side)
	var lo = Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var hi = Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


# Turn the lattice so the stair chamber lies as far north of the entrance as
# it can, then crop it to the cells in use.
static func orient(lat, m, rng):
	var side = lat.side
	var best = []
	var score = 99.
	for t in 8:
		var s = turned_rect(lat.at[m.stair], t, side).get_center().y - turned_rect(lat.at[0], t, side).get_center().y
		if s < score - .01:
			score = s
			best = [t]
		elif absf(s - score) <= .01:
			best.append(t)
	var t = Mission.pick(best, rng)
	var lo = Vector2i(99, 99)
	for i in lat.at.size():
		lat.at[i] = turned_rect(lat.at[i], t, side)
		lo = Vector2i(mini(lo.x, lat.at[i].position.x), mini(lo.y, lat.at[i].position.y))
	for l in lat.route.size():
		lat.route[l] = lat.route[l].map(func(c): return turned(c, t, side))
		for c in lat.route[l]:
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
	var hi = Vector2i.ZERO
	for i in lat.at.size():
		lat.at[i].position -= lo
		hi = Vector2i(maxi(hi.x, lat.at[i].end.x), maxi(hi.y, lat.at[i].end.y))
	for l in lat.route.size():
		lat.route[l] = lat.route[l].map(func(c): return c - lo)
		for c in lat.route[l]:
			hi = Vector2i(maxi(hi.x, c.x + 1), maxi(hi.y, c.y + 1))
	lat.dims = hi


# ---------------------------------------------------------------------------
# Tiles.

# A room's size, given the lattice cells it spans.
static func measure(room, foot, rng):
	if room.shape == "plain":
		var span = Dungeons.ROOMS[room.type]
		return Vector2i(rng.randi_range(span[0], span[1]), rng.randi_range(span[0], span[1]))
	var s = SHAPES[room.shape]
	if foot.x == foot.y:
		return Vector2i(rng.randi_range(s.long[0], s.long[1]), rng.randi_range(s.long[0], s.long[1]))
	var along = rng.randi_range(s.long[0], s.long[1])
	if room.shape == "cellblock" and along % 2 == 0:
		along -= 1
	var across = rng.randi_range(s.short[0], s.short[1])
	return Vector2i(along, across) if foot.x > foot.y else Vector2i(across, along)


# Floor tiles of a room shape, as offsets inside its rect.
static func mask(shape, dims, rng):
	var tiles = []
	var wide = dims.x >= dims.y
	var length = dims.x if wide else dims.y
	var depth = dims.y if wide else dims.x
	var far = 0 if rng.randf() < .5 else length - 1
	var ring = 1 if mini(dims.x, dims.y) <= 5 else rng.randi_range(1, 2)
	for y in dims.y:
		for x in dims.x:
			var u = x if wide else y
			var v = y if wide else x
			var keep = true
			match shape:
				"ring":
					keep = x < ring or y < ring or x >= dims.x - ring or y >= dims.y - ring
				"racks":
					keep = not (x % 2 == 0 and x >= 2 and x <= dims.x - 3 and y >= 2 and y <= dims.y - 3)
				"channels":
					# Two channels, two tiles wide, joined only at the far end.
					keep = v != depth / 2 or u == far
				"cellblock":
					# A corridor down the middle lined with two-deep cells.
					keep = v == depth / 2 or u % 2 == 0
				"bays":
					# A hall with shuttered bays along both long walls.
					keep = (v > 0 and v < depth - 1) or u % 2 == 1
			if keep:
				tiles.append(Vector2i(x, y))
	return tiles


static func idx(g, p):
	return p.y * g.n + p.x


static func owner(g, p):
	if p.x < 0 or p.y < 0 or p.x >= g.n or p.y >= g.n:
		return -1
	return g.occ[p.y * g.n + p.x]


# Nothing but the given owner within one tile, diagonals included.
static func clear(g, p, mine = -1):
	if p.x < 1 or p.y < 1 or p.x > g.n - 2 or p.y > g.n - 2 or owner(g, p) != -1:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var o = g.occ[(p.y + dy) * g.n + p.x + dx]
			if o != -1 and o != mine:
				return false
	return true


# Along-side coordinates where a room could take a doorway on side d inside
# one cell, ignoring other spaces. Placement uses it to line rooms up.
static func door_line(tiles, rect, d, cell):
	var line = []
	var axis = 1 if d.x != 0 else 0
	for t in tiles:
		var door = t + d
		if rect.has_point(door) or not cell.has_point(door):
			continue
		var corner = (t.x == rect.position.x or t.x == rect.end.x - 1) and (t.y == rect.position.y or t.y == rect.end.y - 1)
		if not corner:
			line.append(t[axis])
	return line


# Doorways out of room r towards side d, inside the tile rect of one cell.
# A doorway sits in the wall beside a floor tile on the room's edge, away from
# the rect's corners.
static func doorways(g, r, d, cell):
	var rect = g.rects[r]
	var found = []
	for t in g.tiles[r]:
		var on_edge = (
			(d == Vector2i.RIGHT and t.x == rect.end.x - 1) or (d == Vector2i.LEFT and t.x == rect.position.x)
			or (d == Vector2i.DOWN and t.y == rect.end.y - 1) or (d == Vector2i.UP and t.y == rect.position.y)
		)
		if not on_edge:
			continue
		var corner = (t.x == rect.position.x or t.x == rect.end.x - 1) and (t.y == rect.position.y or t.y == rect.end.y - 1)
		if corner:
			continue
		var door = t + d
		if cell.has_point(door) and clear(g, door, r):
			found.append(door)
	return found


# Dig the corridor of link l along its lattice cells: a cheapest path, paying
# extra for turns, that keeps a wall tile between itself and every other
# space. Returns the tiles from the first room's doorway to the second's.
static func dig(g, l, a, b, cells):
	var area = cells.map(func(c): return g.cell_rect.call(c))
	var starts = doorways(g, a, cells[1] - cells[0], area[0])
	var goal = doorways(g, b, cells[-2] - cells[-1], area[-1])
	if starts.is_empty() or goal.is_empty():
		return []
	var n = g.n
	# Where the corridor may run: the tiles of its cells.
	var zone = PackedByteArray()
	zone.resize(n * n)
	for r in area:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				zone[y * n + x] = 1
	for t in goal:
		zone[t.y * n + t.x] = 2
	# States are tile * 4 + heading.
	var cost = PackedInt32Array()
	cost.resize(n * n * 4)
	cost.fill(1 << 30)
	var prev = PackedInt32Array()
	prev.resize(n * n * 4)
	prev.fill(-1)
	var buckets = [[]]
	var first = DIR.find(cells[1] - cells[0])
	for t in starts:
		var st = (t.y * n + t.x) * 4 + first
		cost[st] = 0
		buckets[0].append(st)
	var steps = [-n, 1, n, -1]
	var c = 0
	while c < buckets.size():
		for st in buckets[c]:
			if cost[st] != c:
				continue
			var i = st / 4
			var d = st % 4
			if zone[i] == 2:
				var path = []
				var at = st
				while at >= 0:
					path.append(Vector2i(at / 4 % n, at / 4 / n))
					at = prev[at]
				path.reverse()
				return path if path.size() <= LONGEST else []
			for e in 4:
				if e == (d + 2) % 4:
					continue
				var j = i + steps[e]
				if zone[j] == 0:
					continue
				if zone[j] == 1 and not clear(g, Vector2i(j % n, j / n)):
					continue
				var ns = j * 4 + e
				var nc = c + 1 + (TURN if e != d else 0)
				if cost[ns] <= nc:
					continue
				cost[ns] = nc
				prev[ns] = st
				while buckets.size() <= nc:
					buckets.append([])
				buckets[nc].append(ns)
		c += 1
	return []


# Realise a mission plan on the tile grid. Returns {} when this attempt
# cannot be laid out; make() then tries again with a new seed.
static func realise(m, rng):
	var lat = embed(m, rng)
	if lat.is_empty():
		return {}
	orient(lat, m, rng)
	var n_rooms = m.rooms.size()
	var dims = []
	for r in n_rooms:
		dims.append(measure(m.rooms[r], lat.at[r].size, rng))
	var widths = []
	var heights = []
	widths.resize(lat.dims.x)
	widths.fill(3)
	heights.resize(lat.dims.y)
	heights.fill(3)
	var room_cols = {}
	var room_rows = {}
	for r in n_rooms:
		var at = lat.at[r]
		for x in range(at.position.x, at.end.x):
			room_cols[x] = true
		for y in range(at.position.y, at.end.y):
			room_rows[y] = true
		if at.size.x == 1:
			widths[at.position.x] = maxi(widths[at.position.x], dims[r].x + 2)
		if at.size.y == 1:
			heights[at.position.y] = maxi(heights[at.position.y], dims[r].y + 2)
	for x in widths.size():
		widths[x] += rng.randi_range(0, 2) if room_cols.has(x) else 0
	for y in heights.size():
		heights[y] += rng.randi_range(0, 2) if room_rows.has(y) else 0
	for r in n_rooms:
		var at = lat.at[r]
		var i = 0
		while sum(widths, at.position.x, at.end.x) < dims[r].x + 2:
			widths[at.position.x + i % at.size.x] += 1
			i += 1
		i = 0
		while sum(heights, at.position.y, at.end.y) < dims[r].y + 2:
			heights[at.position.y + i % at.size.y] += 1
			i += 1
	var w = sum(widths, 0, widths.size()) + 2
	var h = sum(heights, 0, heights.size()) + 2
	var n = maxi(w, h)
	var cols = [1 + (n - w) / 2]
	for x in widths:
		cols.append(cols.back() + x)
	var rows = [1 + (n - h) / 2]
	for y in heights:
		rows.append(rows.back() + y)
	var g = {"n": n, "rects": [], "tiles": []}
	g.cell_rect = func(c): return Rect2i(cols[c.x], rows[c.y], widths[c.x], heights[c.y])
	var corridors = range(m.links.size())
	corridors.sort_custom(func(a, b): return lat.route[a].size() < lat.route[b].size() or (lat.route[a].size() == lat.route[b].size() and a < b))
	for tries in 4:
		g.occ = PackedInt32Array()
		g.occ.resize(n * n)
		g.occ.fill(-1)
		g.rects = []
		g.tiles = []
		g.rects.resize(n_rooms)
		g.tiles.resize(n_rooms)
		for r in lat.order:
			var region = Rect2i(cols[lat.at[r].position.x], rows[lat.at[r].position.y],
				sum(widths, lat.at[r].position.x, lat.at[r].end.x), sum(heights, lat.at[r].position.y, lat.at[r].end.y)).grow(-1)
			var shape = mask(m.rooms[r].shape, dims[r], rng)
			g.rects[r] = place(g, m, lat, r, region, dims[r], shape, rng)
			g.tiles[r] = shape.map(func(t): return t + g.rects[r].position)
			for t in g.tiles[r]:
				g.occ[idx(g, t)] = r
		var dug = []
		dug.resize(m.links.size())
		var ok = true
		for l in corridors:
			var path = dig(g, l, m.links[l].rooms[0], m.links[l].rooms[1], lat.route[l])
			if path.is_empty():
				ok = false
				break
			for t in path:
				g.occ[idx(g, t)] = CORRIDOR + l
			dug[l] = path
		if ok:
			return furnish(m, g, dug, rng)
	return {}


static func sum(list, from, to):
	var total = 0
	for i in range(from, to):
		total += list[i]
	return total


# A room's rect inside its region, lined up where it can be with the rooms it
# links to straight across a cell boundary, so most corridors run straight.
static func place(g, m, lat, r, region, dims, shape, rng):
	var best = null
	var top = -(1 << 30)
	for i in 16:
		var pos = region.position + Vector2i(
			rng.randi_range(0, maxi(0, region.size.x - dims.x)), rng.randi_range(0, maxi(0, region.size.y - dims.y))
		)
		var rect = Rect2i(pos, dims)
		var score = 0
		for l in m.rooms[r].links:
			var o = other(m.links[l], r)
			var them = g.rects[o]
			if them == null:
				continue
			# Closer is better, and lined up across a shared boundary better still.
			score -= maxi(0, maxi(them.position.x - rect.end.x, rect.position.x - them.end.x))
			score -= maxi(0, maxi(them.position.y - rect.end.y, rect.position.y - them.end.y))
			var route = lat.route[l]
			if route.size() != 2:
				continue
			# Doorways must face each other inside the two cells the link crosses.
			var mine = route[0] if m.links[l].rooms[0] == r else route[1]
			var theirs = route[1] if m.links[l].rooms[0] == r else route[0]
			var d = theirs - mine
			var here = door_line(shape.map(func(t): return t + pos), rect, d, g.cell_rect.call(mine))
			var there = door_line(g.tiles[o], them, -d, g.cell_rect.call(theirs))
			if here.any(func(v): return v in there):
				score += 20
		if score > top:
			top = score
			best = rect
	return best


# ---------------------------------------------------------------------------
# Furnishing: the semantic model, the plan, marks and groups.

static func furnish(m, g, dug, rng):
	var n = g.n
	var f = {
		"pins": [], "marks": {}, "foes": [], "seen": {}, "unlocked": false, "key": false, "secret": false,
		"seals": 0, "rooms": [], "links": [], "groups": []
	}
	for r in m.rooms.size():
		var room = m.rooms[r]
		f.rooms.append({
			"role": room.role, "type": room.type, "shape": room.shape, "rect": g.rects[r], "tiles": g.tiles[r],
			"links": room.links.duplicate(), "doors": [], "holds": room.holds.duplicate()
		})
	for l in m.links.size():
		var tiles = dug[l]
		f.links.append({
			"rooms": m.links[l].rooms.duplicate(), "tiles": tiles, "doors": [tiles[0], tiles[-1]],
			"loop": m.links[l].loop, "gate": m.links[l].gate
		})
		f.rooms[m.links[l].rooms[0]].doors.append(tiles[0])
		f.rooms[m.links[l].rooms[1]].doors.append(tiles[-1])
	var sets = []
	for r in f.rooms:
		var s = {}
		for t in r.tiles:
			s[t] = true
		sets.append(s)
	var taken = {}
	# The entrance: against a wall, facing into the room, far from its door.
	var spot = stair_spot(f, g, sets, 0, rng)
	if spot == null:
		return {}
	f.start = spot[0]
	f.heading = (spot[1] + 2) % 4
	f.marks[f.start] = "up"
	taken[f.start] = true
	taken[f.start + DIR[f.heading]] = true
	spot = stair_spot(f, g, sets, m.stair, rng)
	if spot == null:
		return {}
	f.down = spot[0]
	f.down_heading = spot[1]
	f.marks[f.down] = "down"
	taken[f.down] = true
	for l in f.links:
		if l.gate:
			f.gate = l.tiles[-1]
			f.gate_from = l.tiles[-2]
			f.gate_heading = DIR.find(f.gate - f.gate_from)
			f.marks[f.gate] = "door"
	var items = {}
	for r in f.rooms.size():
		for thing in f.rooms[r].holds:
			if thing in ["key", "seal", "chest"]:
				var p = far_spot(f, sets, r, taken, rng)
				if p == null:
					return {}
				items[thing + str(r)] = p
				taken[p] = true
				f.marks[p] = {"key": "key", "seal": "plate", "chest": "chest"}[thing]
	# Groups, in the plan's order: the watch first.
	var posts = []
	for i in m.posts.size():
		var post = m.posts[i]
		var r = post.room
		var p = null
		var path = []
		if post.role in ["watch", "gate"]:
			path = crossing_path(f, sets, r, link_between(f, post.from, r), link_between(f, r, post.to))
			p = path[path.size() / 2]
		elif post.role in ["key", "seal"]:
			p = beside(f, sets, r, items[post.role + str(r)], taken)
		elif post.role == "optional" and f.rooms[r].holds.has("chest"):
			p = beside(f, sets, r, items["chest" + str(r)], taken)
		var crowd = posts.filter(func(q): return f.groups[posts.find(q)].room == r)
		if p == null or taken.has(p) or crowd.any(func(q): return absi(q.x - p.x) + absi(q.y - p.y) < 3):
			p = central(f, sets, r, taken, crowd, rng)
		if p == null:
			return {}
		taken[p] = true
		posts.append(p)
		var group = {
			"room": r, "tile": p, "members": [], "required": post.required, "role": post.role, "guards": [],
			"pack": post.pack
		}
		for k in post.pack:
			var life = LIFE[k] * (1.35 if post.pack.size() == 1 else 1.) * (WARDEN if post.role == "warden" else 1.)
			f.foes.append([k, p, roundi(life)])
			group.members.append(f.foes.size() - 1)
		f.groups.append(group)
		if post.role == "watch":
			# The trap lies one step short of the watch on the way in.
			var entry = link_between(f, post.from, r)
			var steps = room_steps(sets, r, [inside(f, sets, r, entry)])
			f.trap = null
			for d in DIR:
				if steps.get(p + d, -1) == steps[p] - 1 and not taken.has(p + d):
					f.trap = p + d
			if steps[p] == 0:
				var link = f.links[entry]
				f.trap = link.tiles[-1] if link.rooms[1] == r else link.tiles[0]
			if f.trap == null or f.marks.has(f.trap):
				return {}
			taken[f.trap] = true
	var objective = {"kind": m.kind, "items": [], "needs": 2 if m.kind == "seals" else 1, "warden": -1, "rooms": []}
	for r in f.rooms.size():
		if f.rooms[r].role == "objective":
			objective.rooms.append(r)
	for key in items:
		if not key.begins_with("chest"):
			objective.items.append(items[key])
	for i in f.groups.size():
		if f.groups[i].role == "warden":
			objective.warden = i
	f.objective = objective
	var prize = objective.items + ([f.groups[objective.warden].tile] if objective.warden >= 0 else [])
	for group in f.groups:
		match group.role:
			"watch":
				group.guards = [f.down] + prize
			"gate":
				group.guards = [f.down]
			"key", "seal":
				group.guards = objective.items.filter(func(p): return sets[group.room].has(p))
			"warden":
				group.guards = [group.tile]
	# The hidden cell, in the wall of its room or failing that any corridor.
	g.occ[idx(g, f.start + DIR[(f.heading + 2) % 4])] = HIDDEN
	g.occ[idx(g, f.down + DIR[f.down_heading])] = HIDDEN
	var hosts = [m.secret] + range(f.rooms.size()).filter(func(r): return r != m.secret and r != 0)
	for l in f.links.size():
		hosts.append(CORRIDOR + l)
	var cell = null
	for host in hosts:
		cell = hideaway(f, g, host, rng)
		if cell != null:
			f.secret_host = host
			break
	g.occ[idx(g, f.start + DIR[(f.heading + 2) % 4])] = -1
	g.occ[idx(g, f.down + DIR[f.down_heading])] = -1
	if cell == null:
		return {}
	g.occ[idx(g, cell)] = HIDDEN
	f.marks[cell] = "secret"
	f.hidden = cell
	# Where every mark was when the level was made. Marks are erased as the party
	# takes them, and dressing must not move when a saved level is drawn again.
	f.fixed = f.marks.keys()
	f.plan = []
	for y in n:
		var row = ""
		for x in n:
			row += "#" if g.occ[y * n + x] == -1 else "."
		f.plan.append(row)
	return f


static func link_between(f, a, b):
	for l in f.links.size():
		if f.links[l].rooms.has(a) and f.links[l].rooms.has(b):
			return l
	return -1


# The floor tile of room r just inside the doorway of link l.
static func inside(f, sets, r, l):
	var link = f.links[l]
	var door = link.tiles[0] if link.rooms[0] == r else link.tiles[-1]
	for d in DIR:
		if sets[r].has(door + d):
			return door + d
	return null


# Steps from the given tiles within one room.
static func room_steps(sets, r, from):
	var dist = {}
	var frontier = []
	for p in from:
		dist[p] = 0
		frontier.append(p)
	var i = 0
	while i < frontier.size():
		var p = frontier[i]
		i += 1
		for d in DIR:
			var q = p + d
			if sets[r].has(q) and not dist.has(q):
				dist[q] = dist[p] + 1
				frontier.append(q)
	return dist


static func door_tiles(f, sets, r):
	return f.rooms[r].links.map(func(l): return inside(f, sets, r, l))


# A tile against the room's wall, facing out, as far from its doors as the
# room allows. Returns [tile, outward direction].
static func stair_spot(f, g, sets, r, rng):
	var doors = door_tiles(f, sets, r)
	var dist = room_steps(sets, r, doors)
	var best = []
	var top = -1000
	for t in f.rooms[r].tiles:
		if t in doors:
			continue
		for d in 4:
			var back = t + DIR[d]
			if sets[r].has(back) or owner(g, back) != -1 or not sets[r].has(t - DIR[d]):
				continue
			# Keep stairs off doorway walls.
			if DIR.any(func(e): return owner(g, back + e) >= CORRIDOR):
				continue
			# Corners crowd the stair against a side wall.
			var rect = f.rooms[r].rect
			var corner = (t.x == rect.position.x or t.x == rect.end.x - 1) and (t.y == rect.position.y or t.y == rect.end.y - 1)
			var v = dist.get(t, 0) - (100 if corner else 0)
			if v > top:
				top = v
				best = []
			if v == top:
				best.append([t, d])
	return null if best.is_empty() else Mission.pick(best, rng)


static func far_spot(f, sets, r, taken, rng):
	var doors = door_tiles(f, sets, r)
	var dist = room_steps(sets, r, doors)
	var best = []
	var top = -1
	for t in f.rooms[r].tiles:
		if taken.has(t) or t in doors:
			continue
		if dist[t] > top:
			top = dist[t]
			best = []
		if dist[t] == top:
			best.append(t)
	return null if best.is_empty() else Mission.pick(best, rng)


# The way across a path room from the doorway it is entered by to the one it
# is left by.
static func crossing_path(f, sets, r, from, to):
	var a = inside(f, sets, r, from)
	var b = inside(f, sets, r, to)
	var prev = {a: null}
	var frontier = [a]
	var i = 0
	while i < frontier.size():
		var p = frontier[i]
		i += 1
		if p == b:
			break
		for d in DIR:
			var q = p + d
			if sets[r].has(q) and not prev.has(q):
				prev[q] = p
				frontier.append(q)
	var path = [b]
	while prev[path.back()] != null:
		path.append(prev[path.back()])
	path.reverse()
	return path


# A tile next to an item, on the side of the room's doors.
static func beside(f, sets, r, item, taken):
	var dist = room_steps(sets, r, door_tiles(f, sets, r))
	var best = null
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p = item + Vector2i(dx, dy)
			if p != item and sets[r].has(p) and not taken.has(p) and (best == null or dist[p] < dist[best]):
				best = p
	return best


static func central(f, sets, r, taken, crowd, rng):
	var mid = Vector2.ZERO
	for t in f.rooms[r].tiles:
		mid += Vector2(t)
	mid /= f.rooms[r].tiles.size()
	var best = null
	var top = -INF
	for t in f.rooms[r].tiles:
		if taken.has(t):
			continue
		var v = -Vector2(t).distance_to(mid) + rng.randf() * .3
		for q in crowd:
			v += mini(absi(q.x - t.x) + absi(q.y - t.y), 6) * 2
		if v > top:
			top = v
			best = t
	return best


# A wall tile beside exactly one floor tile of the host, with nothing else
# within a step, outside every room's rect.
static func hideaway(f, g, host, rng):
	var spots = []
	var tiles = f.rooms[host].tiles if host < CORRIDOR else f.links[host - CORRIDOR].tiles
	for t in tiles:
		for d in DIR:
			var s = t + d
			if owner(g, s) != -1 or s.x < 1 or s.y < 1 or s.x > g.n - 2 or s.y > g.n - 2:
				continue
			if f.rooms.any(func(r): return r.rect.has_point(s)):
				continue
			var ok = true
			var touching = 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var o = owner(g, s + Vector2i(dx, dy))
					if o == -1:
						continue
					if o != host:
						ok = false
					elif dx == 0 or dy == 0:
						touching += 1
			if ok and touching == 1 and s not in spots:
				spots.append(s)
	return null if spots.is_empty() else Mission.pick(spots, rng)


# ---------------------------------------------------------------------------
# Checking.

static func valid(f):
	return problems(f).is_empty()


static func walkable(f):
	var n = f.plan.size()
	var grid = PackedByteArray()
	grid.resize(n * n)
	for y in n:
		var row = f.plan[y]
		for x in n:
			grid[y * n + x] = 1 if row[x] == "." else 0
	return grid


# Steps from a tile over the walkable grid, -1 where unreachable. Tiles set in
# `blocked` are impassable.
static func flood(grid, n, blocked, from):
	var dist = PackedInt32Array()
	dist.resize(n * n)
	dist.fill(-1)
	var queue = PackedInt32Array([from.y * n + from.x])
	dist[queue[0]] = 0
	var head = 0
	while head < queue.size():
		var i = queue[head]
		head += 1
		for j in [i - n, i + 1, i + n, i - 1]:
			if j >= 0 and j < n * n and grid[j] == 1 and dist[j] < 0 and (blocked.is_empty() or blocked[j] == 0):
				dist[j] = dist[i] + 1
				queue.append(j)
	return dist


static func at(dist, n, p):
	return dist[p.y * n + p.x]


# Everything wrong with a level, as readable lines. Empty means valid.
static func problems(f):
	var out = []
	if f.boss:
		var reach = distances(f.plan, f.gate, f.start)
		return [] if reach.has(f.foes[0][1]) else ["The boss cannot be reached"]
	var lv = Dungeons.ALL[f.place].levels[f.level]
	var n = f.plan.size()
	for row in f.plan:
		if row.length() != n:
			return ["The plan is not square"]
	var grid = walkable(f)
	for i in n:
		if grid[i] or grid[(n - 1) * n + i] or grid[i * n] or grid[i * n + n - 1]:
			return ["Floor on the map's edge"]
	out.append_array(topology(f, grid, n))
	if not out.is_empty():
		return out
	# Size and shape of the plan.
	var count = f.rooms.size()
	if count < lv.rooms[0] or count > lv.rooms[1]:
		out.append("%d rooms, outside %s" % [count, lv.rooms])
	if lv.loop and f.links.size() - count + 1 < 1:
		out.append("No loop")
	for r in count:
		var room = f.rooms[r]
		if room.links.size() == 1 and r != 0 and room.role != "stair" and not holds_something(f, r):
			out.append("Room %d is an empty dead end" % r)
	# Stairs and gate.
	if f.marks.get(f.start) != "up" or f.marks.get(f.down) != "down" or f.marks.get(f.gate) != "door":
		out.append("Stairs or gate unmarked")
	if not open(f.plan, f.start + DIR[f.heading]) or open(f.plan, f.start - DIR[f.heading]):
		out.append("The entrance faces a wall")
	if open(f.plan, f.down + DIR[f.down_heading]):
		out.append("The stair down has no wall behind it")
	if f.gate_from + DIR[f.gate_heading] != f.gate:
		out.append("The gate is approached from the wrong side")
	# Reachability with the gate shut, then open.
	var shut = PackedByteArray()
	shut.resize(n * n)
	shut[f.gate.y * n + f.gate.x] = 1
	var closed = flood(grid, n, shut, f.start)
	var opened = flood(grid, n, PackedByteArray(), f.start)
	if at(closed, n, f.down) >= 0:
		out.append("The stair is reachable past a shut gate")
	if at(opened, n, f.down) < 0:
		out.append("The stair is unreachable")
	if at(closed, n, f.gate_from) < 0:
		out.append("The gate cannot be approached")
	for p in f.marks:
		if f.marks[p] in ["key", "plate", "chest", "secret"] and at(closed, n, p) < 0:
			out.append("%s at %s unreachable" % [f.marks[p], p])
	var items = f.objective.items
	if f.objective.kind == "seals" and (items.size() != 2 or items.any(func(p): return f.marks.get(p) != "plate")):
		out.append("Two seals expected")
	if f.objective.kind == "key" and (items.size() != 1 or f.marks.get(items[0]) != "key"):
		out.append("One key expected")
	if f.objective.kind == "warden" and (not items.is_empty() or f.objective.warden < 0 or "key" in f.marks.values()):
		out.append("The warden carries the only key")
	# Groups.
	var near = {}
	for l in f.rooms[0].links:
		near[other(f.links[l], 0)] = true
	var posts = []
	for i in f.groups.size():
		var group = f.groups[i]
		var p = group.tile
		if f.marks.has(p) or p == f.trap or posts.has(p):
			out.append("Group %d stands on a mark, the trap or another group" % i)
		posts.append(p)
		if group.room == 0 or near.has(group.room):
			out.append("Group %d is in or beside the entrance room" % i)
		if not f.rooms[group.room].tiles.has(p):
			out.append("Group %d is outside its room" % i)
		var d = at(closed, n, p)
		if d < QUIET:
			out.append("Group %d is %d steps from the entrance" % [i, d])
		for rear in [false, true]:
			if group.pack.filter(func(k): return (k == 1) == rear).size() > 2:
				out.append("Group %d has more than two in a rank" % i)
		for j in i:
			var q = f.groups[j]
			if q.room != group.room and absi(q.tile.x - p.x) + absi(q.tile.y - p.y) < SPREAD:
				out.append("Groups %d and %d stand too close" % [j, i])
		# Required means structural: with the group's room impassable, what it
		# guards is out of reach. Optional groups guard nothing on the way.
		var wall = PackedByteArray()
		wall.resize(n * n)
		for t in f.rooms[group.room].tiles:
			wall[t.y * n + t.x] = 1
		var around = flood(grid, n, wall, f.start)
		if group.required:
			if group.guards.is_empty():
				out.append("Required group %d guards nothing" % i)
			for t in group.guards:
				if at(around, n, t) >= 0:
					out.append("Required group %d can be walked around to %s" % [i, t])
		else:
			for t in [f.down] + items:
				if at(around, n, t) < 0:
					out.append("Optional group %d blocks the way to %s" % [i, t])
	var watch = f.groups[0]
	if watch.role != "watch" or absi(f.trap.x - watch.tile.x) + absi(f.trap.y - watch.tile.y) != 1:
		out.append("The trap is not beside the watch")
	elif at(closed, n, f.trap) != at(closed, n, watch.tile) - 1:
		out.append("The trap is not on the watch's approach")
	return out


static func holds_something(f, r):
	if f.secret_host == r or f.groups.any(func(g): return g.room == r and g.role == "warden"):
		return true
	return f.rooms[r].tiles.any(func(t): return f.marks.get(t, "") in ["key", "plate", "chest"])


# The walkable plan matches the room graph exactly: every floor tile belongs
# to one room or corridor, corridors are simple paths that open into their
# two rooms through one doorway each, and nothing else touches, diagonals
# included.
static func topology(f, grid, n):
	var out = []
	var own = PackedInt32Array()
	own.resize(n * n)
	own.fill(-1)
	for r in f.rooms.size():
		for t in f.rooms[r].tiles:
			if own[t.y * n + t.x] != -1 or not grid[t.y * n + t.x]:
				out.append("Room %d tile %s overlaps or is not floor" % [r, t])
			own[t.y * n + t.x] = r
	for l in f.links.size():
		for t in f.links[l].tiles:
			if own[t.y * n + t.x] != -1 or not grid[t.y * n + t.x]:
				out.append("Corridor %d tile %s overlaps or is not floor" % [l, t])
			own[t.y * n + t.x] = CORRIDOR + l
	if own[f.hidden.y * n + f.hidden.x] != -1:
		out.append("The hidden cell overlaps")
	own[f.hidden.y * n + f.hidden.x] = HIDDEN
	if not out.is_empty():
		return out
	for i in n * n:
		if grid[i] and own[i] == -1:
			out.append("Stray floor at %s" % Vector2i(i % n, i / n))
	# Rooms are connected inside.
	for r in f.rooms.size():
		var sets = [{}]
		for t in f.rooms[r].tiles:
			sets[0][t] = true
		if room_steps(sets, 0, [f.rooms[r].tiles[0]]).size() != f.rooms[r].tiles.size():
			out.append("Room %d is in pieces" % r)
	for l in f.links.size():
		var tiles = f.links[l].tiles
		if tiles.size() > LONGEST:
			out.append("Corridor %d is %d tiles long" % [l, tiles.size()])
		for j in range(1, tiles.size()):
			if absi(tiles[j].x - tiles[j - 1].x) + absi(tiles[j].y - tiles[j - 1].y) != 1:
				out.append("Corridor %d is broken" % l)
		for end in [0, 1]:
			var door = tiles[0] if end == 0 else tiles[-1]
			var r = f.links[l].rooms[end]
			var touching = DIR.filter(func(d): return f.rooms[r].tiles.has(door + d)).size()
			if touching != 1:
				out.append("Corridor %d opens into room %d through %d tiles" % [l, r, touching])
	if DIR.filter(func(d): return open(f.plan, f.hidden + d)).size() != 1:
		out.append("The hidden cell opens more than one way")
	# Nothing touches across owners except a doorway and its own room, and the
	# hidden cell and its host.
	for y in range(1, n - 1):
		for x in range(1, n - 1):
			var a = own[y * n + x]
			if a == -1:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
				var q = Vector2i(x, y) + d
				var b = own[q.y * n + q.x]
				if b == -1 or b == a:
					continue
				if not touch_allowed(f, Vector2i(x, y), a, q, b) and not touch_allowed(f, q, b, Vector2i(x, y), a):
					out.append("Spaces %d and %d touch at %s" % [a, b, Vector2i(x, y)])
	return out


static func touch_allowed(f, p, a, q, b):
	if a == HIDDEN:
		return b == f.secret_host
	if a < CORRIDOR or a >= HIDDEN:
		return false
	var link = f.links[a - CORRIDOR]
	return (p == link.tiles[0] and b == link.rooms[0]) or (p == link.tiles[-1] and b == link.rooms[1])


# ---------------------------------------------------------------------------
# Measures, for tests and tuning.

# Steps of the shortest walk that completes the level: every objective item,
# or the warden's post, in the best order, then the gate and the stair.
static func walk_length(f):
	var n = f.plan.size()
	var grid = walkable(f)
	var shut = PackedByteArray()
	shut.resize(n * n)
	shut[f.gate.y * n + f.gate.x] = 1
	var stops = f.objective.items.duplicate()
	if f.objective.warden >= 0:
		stops.append(f.groups[f.objective.warden].tile)
	var orders = [stops] if stops.size() < 2 else [stops, [stops[1], stops[0]]]
	var best = 1 << 30
	for order in orders:
		var total = 0
		var from = f.start
		for p in order:
			total += at(flood(grid, n, shut, from), n, p)
			from = p
		total += at(flood(grid, n, PackedByteArray(), from), n, f.down)
		best = mini(best, total)
	return best


static func stats(f):
	var dead = 0
	for r in f.rooms:
		if r.links.size() == 1:
			dead += 1
	return {
		"rooms": f.rooms.size(),
		"loops": f.links.size() - f.rooms.size() + 1,
		"dead_ends": dead,
		"required": f.groups.filter(func(g): return g.required).size(),
		"path": walk_length(f),
		"size": f.plan.size(),
		"attempt": f.attempt
	}


# ---------------------------------------------------------------------------
# Debug dump: the level as text. Room floors show their room's letter, marks
# and group posts draw over them, and a legend follows.

const SIGNS = {"up": "<", "down": ">", "door": "G", "key": "K", "plate": "S", "chest": "$", "secret": "?"}


static func dump(f):
	var n = f.plan.size()
	var rows = []
	for y in n:
		var row = ""
		for x in n:
			row += "#" if f.plan[y][x] == "#" else "."
		rows.append(row)
	for r in f.rooms.size():
		for t in f.rooms[r].tiles:
			rows[t.y][t.x] = char(97 + r)
	if f.has("trap"):
		rows[f.trap.y][f.trap.x] = "^"
	for p in f.marks:
		rows[p.y][p.x] = SIGNS[f.marks[p]]
	for i in f.groups.size():
		var p = f.groups[i].tile
		rows[p.y][p.x] = str(i)
	var lines = ["%s level %d   %s   seed attempt %d   objective %s   %dx%d" % [
		f.place, f.level + 1, f.title, f.attempt, f.objective.kind, n, n]]
	lines.append_array(rows)
	lines.append("< entrance  > stair  G gate  K key  S seal  $ chest  ? hidden cell  ^ trap  0-9 groups  . corridor")
	for r in f.rooms.size():
		var room = f.rooms[r]
		var to = room.links.map(func(l): return char(97 + other(f.links[l], r)) + ("*" if f.links[l].loop else "") + ("!" if f.links[l].gate else ""))
		lines.append("%s  %-9s %-16s %dx%d  to %s%s" % [
			char(97 + r), room.role, room.type, room.rect.size.x, room.rect.size.y, ",".join(to),
			("  holds " + ",".join(room.holds)) if room.holds else ""])
	for i in f.groups.size():
		var g = f.groups[i]
		lines.append("%d  %-8s %s  in %s  %s" % [
			i, g.role, "required" if g.required else "optional", char(97 + g.room),
			" + ".join(g.pack.map(func(k): return Dungeons.MONSTERS[k]))])
	lines.append("links: * closes a loop, ! gated   walk to complete: %d steps" % walk_length(f))
	return "\n".join(lines)


# The upper Reach uses single-floor arenas. Each row describes the east half
# from the centre line. Reflecting it leaves paired approaches around the boss.
static func arena(place):
	var f = vault(false)
	f.marks = {}
	f.unlocked = true
	f.arena = place
	var rows = []
	match place:
		"Fog Buoy", "Stranded Crew":
			rows.resize(10)
			rows.fill("########")
			rows.append_array([".#######", ".#######", ".#######"])
			f.sprung = true
			var deck = START + Vector2i.UP * 2
			if place == "Fog Buoy":
				f.foes = [[0, deck, 195], [1, deck, 110], [1, deck, 110]]
			else:
				f.foes = [[0, deck, 190], [2, deck, 115], [1, deck, 100]]
		"Pump House":
			rows = ["..######", "..##..##", "...#..##", "......##", "..##..##", ".###..##", "......##", ".###..##", "..##..##", "......##", "...#####", "..######", ".#######"]
			f.foes = [[5, Vector2i(7, 6), 310], [0, Vector2i(7, 9), 100], [1, Vector2i(7, 9), 52]]
		"Glass Kiln":
			rows = ["...#####", ".....###", ".#.#.###", ".....###", ".#.#.###", ".....###", "..#..###", ".....###", ".###.###", "...#.###", ".....###", "..######", ".#######"]
			f.foes = [[6, Vector2i(7, 5), 230], [6, Vector2i(7, 5), 230], [2, Vector2i(7, 9), 34], [1, Vector2i(7, 9), 55]]
		"Salt Vault":
			rows = ["..######", "....####", ".##.####", "....####", ".##.####", "....####", "..######", ".#######", "...#####", ".#.#####", "...#####", ".#######", ".#######"]
			f.foes = [[7, Vector2i(7, 5), 365], [0, Vector2i(7, 9), 120]]
		"The Tide Bell":
			rows = ["...#####", ".....###", ".#.#.###", ".....###", ".#.#.###", ".....###", ".....###", ".....###", "..#..###", ".....###", ".....###", "...#####", ".#######"]
			f.foes = [[8, Vector2i(7, 5), 585]]
	var plan = ["###############"]
	for row in rows:
		plan.append(row.reverse() + row.substr(1))
	plan.append("###############")
	f.plan = plan
	return f
