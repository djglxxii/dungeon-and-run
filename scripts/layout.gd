extends RefCounted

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


# Floors in a dungeon, the last being the boss, and how many tiles across a
# generated floor is.
const FLOORS = 5
const SIZE = 27
# Nothing waits closer to the stair than this many steps, and groups keep
# this far from each other so one fight does not pull in the next.
const QUIET = 16
const SPREAD = 7
# Monster groups by floor: 0 Crustguard, 1 Wickling, 2 Salt Skitter. A group
# shares one tile like the party does. Crustguards and Skitters fight in the
# front rank, which holds two, so no group has more. Wicklings stand behind.
const PACKS = [
	[[0], [2, 2], [0, 1], [0, 2]],
	[[2, 2, 1], [0, 2], [0, 1], [0, 0]],
	[[0, 2, 1], [2, 2, 1], [0, 1, 1], [0, 0], [0, 2]],
	[[0, 2, 1, 1], [0, 0, 1], [2, 2, 1, 1], [0, 2, 1], [0, 1, 1]]
]
const BEACON_PACKS = [
	[[2, 1], [2, 2], [0, 1, 1], [0]],
	[[2, 1, 1], [0, 1], [2, 1], [0, 2, 1]],
	[[2, 2, 1], [0, 1, 1], [0, 2], [2, 2, 1, 1], [0, 0]],
	[[0, 2, 1, 1], [2, 2, 1, 1], [0, 0, 1], [0, 1, 1], [0, 2, 1]]
]
# Base life of ordinary monsters. The campaign scales it by a level's rating.
const LIFE = [190, 110, 80]


# Stair, gate and exit of a floor. Boss floors, arenas and floors from older
# saves use the fixed fifteen-tile positions.
static func start(f):
	return f.get("start", START)


static func gate(f):
	return f.get("gate", GATE)


static func down(f):
	return f.get("down", DOWN)


static func size(f):
	return f.plan.size()


# A designed floor: the last of a dungeon, or an arena.
static func boss(f):
	return f.get("boss", false)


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


static func make(run_seed, depth, beacon = false):
	var rng = RandomNumberGenerator.new()
	rng.seed = run_seed * 7919 + depth * 151
	var plan = []
	var f = {
		"plan": plan,
		"beacon": beacon,
		"level": depth,
		"pins": [],
		"marks": {START: "up"},
		"foes": [],
		"seen": {},
		"unlocked": false,
		"key": false,
		"secret": false
	}
	if depth >= FLOORS - 1:
		f.boss = true
		f.plan = VAULT.duplicate()
		f.foes = [[3, Vector2i(7, 5), 520]]
		if beacon:
			# An open lantern gallery with twin aisles around the central dais.
			f.plan[6] = "###.........###"
			f.plan[7] = "###.###.###.###"
			f.plan[8] = "###.........###"
			f.foes = [[4, Vector2i(7, 5), 600]]
		return f
	var n = SIZE
	var mid = n / 2
	var last = n - 2
	var from = Vector2i(mid, last)
	var door = Vector2i(mid, 2)
	var exit = Vector2i(mid, 1)
	f.start = from
	f.gate = door
	f.down = exit
	f.marks = {from: "up"}
	# Carve a spanning tree of odd cells, keeping the top two rows exclusively
	# for the exit and its lock.
	for y in n:
		plan.append("#".repeat(n))
	var stack = [from]
	plan[from.y][from.x] = "."
	while stack:
		var options = []
		var p = stack.back()
		for d in DIR:
			var to = p + d * 2
			if to.y >= 3 and to.y <= last and to.x >= 1 and to.x <= last and not open(plan, to):
				options.append(d)
		if options.is_empty():
			stack.pop_back()
		else:
			var dir = options[rng.randi_range(0, options.size() - 1)]
			for i in 2:
				p += dir
				plan[p.y][p.x] = "."
			stack.append(p)
	# Knock through some walls so the floor loops instead of dead-ending.
	for i in n * 2 / 3:
		var x = rng.randi_range(1, last)
		var y = rng.randi_range(3, last)
		if (x + y) % 2 == 0:
			continue
		var across = Vector2i.RIGHT if x % 2 == 0 else Vector2i.DOWN
		var p = Vector2i(x, y)
		if open(plan, p - across) and open(plan, p + across):
			plan[y][x] = "."
	# Widen junctions into chambers and a few long halls. The first is the
	# landing room beside the stair.
	for i in n * n / 80:
		var wide = 1 + int(rng.randi() % 4 == 0)
		var tall = 1 + int(wide == 1 and rng.randi() % 4 == 0)
		var x = rng.randi_range(1 + wide, last - wide)
		var y = rng.randi_range(3 + tall, last - tall)
		if i == 0:
			wide = 1
			tall = 1
			x = mid - 1
			y = last - 1
		for a in range(y - tall, y + tall + 1):
			for b in range(x - wide, x + wide + 1):
				plan[a][b] = "."
	plan[last - 1][mid] = "."
	plan[2][mid] = "."
	plan[1][mid] = "."
	var dist = distances(plan, door, from)
	var options = dist.keys().filter(func(p): return dist[p] >= 6 and p != Vector2i(mid, 3))
	options.sort_custom(func(a, b): return dist[a] > dist[b])
	var puzzle = options.pop_at(rng.randi_range(0, options.size() / 4))
	var chest = options.pop_at(rng.randi_range(0, options.size() - 1))
	var secret = Vector2i(n - 1 if rng.randi() % 2 else 0, 2 * rng.randi_range(2, mid - 1) + 1)
	plan[secret.y][secret.x] = "."
	f.marks[door] = "door"
	f.marks[exit] = "down"
	f.marks[puzzle] = "key" if depth == 0 and not beacon else "plate"
	f.marks[chest] = "chest"
	f.marks[secret] = "secret"
	# The landing and the halls around it stay empty, so the party has time to
	# find its feet before the first group.
	options = options.filter(func(p): return dist[p] >= QUIET)
	var posts = []
	for pack in (BEACON_PACKS if beacon else PACKS)[depth]:
		var free = options.filter(
			func(p): return posts.all(func(q): return absi(p.x - q.x) + absi(p.y - q.y) >= SPREAD)
		)
		if free.is_empty():
			# No room left to spread out: stay clear of the watch's trap at least.
			free = options.filter(func(p): return absi(p.x - posts[0].x) + absi(p.y - posts[0].y) > 1)
		# The first group keeps the watch nearest the stair.
		var watch = free.filter(func(p): return dist[p] <= QUIET + 8)
		if posts.is_empty() and not watch.is_empty():
			free = watch
		var at = free[rng.randi_range(0, free.size() - 1)]
		options.erase(at)
		posts.append(at)
		for k in pack:
			# A lone sentry is a veteran of its post.
			var life = LIFE[k] * (1.35 if pack.size() == 1 else 1.)
			f.foes.append([k, at, roundi(life)])
	# The floor's trap lies on the watch's side of the approach, where the
	# group steps when it comes for the party.
	for clean in [false, true]:
		for d in DIR:
			var p = posts[0] + d
			if dist.get(p, 999) < dist[posts[0]] and (not clean or not f.marks.has(p)):
				f.trap = p
	return f


static func valid(f):
	var reach = distances(f.plan, gate(f), start(f))
	if boss(f):
		return reach.has(f.foes[0][1])
	if reach.has(down(f)) or not distances(f.plan, null, start(f)).has(down(f)):
		return false
	for p in f.marks:
		if p not in [gate(f), down(f)] and not reach.has(p):
			return false
	for foe in f.foes:
		if not reach.has(foe[1]) or f.marks.has(foe[1]) or reach[foe[1]] < QUIET or f.trap == foe[1]:
			return false
		# The front rank holds two, and so does the rear.
		for rear in [false, true]:
			var rank = f.foes.filter(func(x): return x[1] == foe[1] and (x[0] == 1) == rear)
			if rank.size() > 2:
				return false
	return true


# The upper Reach uses single-floor arenas. Each row describes the east half
# from the centre line. Reflecting it leaves paired approaches around the boss.
static func arena(place):
	var f = make(0, FLOORS - 1)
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
