extends RefCounted
# The mission plan of a generated level: a small graph of rooms with roles,
# built before any geometry. Layout realises it on the grid afterwards.
#
# Every plan starts from the same spine: entrance, a quiet room, the level's
# critical-path rooms, then the stair chamber behind the gate. The rolled
# objective's plan_<kind> function hangs its rooms off that spine, and then
# groups are posted by role:
#   watch      the first path room after the quiet one. Everything lies past it.
#   gate       the last path room, when the path has more than one. The gate
#              and stair lie past it.
#   key, seal  in the room holding that item.
#   warden     in the signature room; it carries the key.
#   optional   in side rooms, guarding the chest and the hidden cell.
#
# A room: {"role", "type", "shape", "holds": [], "links": []}. Roles are
# entrance, path, objective, loop, wing, side and stair.
# A link: {"rooms": [a, b], "loop": bool, "gate": bool}. "loop" marks the link
# that closes a cycle.
# A post: {"room", "role", "required", "from", "to", "pack"}. A path group
# stands across its room's way from the "from" room to the "to" room. Layout
# works out the tiles each required group guards from its role.

const SCRIPT = preload("res://scripts/mission.gd")


static func build(lv, kind, count, rng):
	var m = {"rooms": [], "links": [], "posts": [], "path": [], "kind": kind, "signature": -1, "chest": -1, "secret": -1}
	var e = room(m, "entrance", "landing")
	var q = room(m, "path", pick(lv.pool, rng))
	link(m, e, q)
	m.quiet = q
	var last = q
	for i in lv.path:
		var p = room(m, "path", pick(lv.pool, rng))
		link(m, last, p)
		m.path.append(p)
		last = p
	m.stair = room(m, "stair", "stairwell")
	link(m, last, m.stair).gate = true
	var after = m.path[1] if m.path.size() > 1 else m.stair
	post(m, m.path[0], "watch", q, after)
	Callable(SCRIPT, "plan_" + kind).call(m, lv, rng)
	if m.path.size() > 1:
		post(m, m.path.back(), "gate", m.path[-2], m.stair)
	var sig = m.rooms[m.signature]
	sig.type = lv.signature.type
	sig.shape = lv.signature.shape
	# Side rooms fill the plan to its rolled size. They hang off rooms that
	# have links to spare, the signature room first, never off the entrance,
	# the quiet room or the stair chamber.
	while m.rooms.size() < count:
		var hosts = range(m.rooms.size()).filter(
			func(r): return m.rooms[r].role not in ["entrance", "stair"] and r != q and m.rooms[r].links.size() < 3
		)
		if hosts.is_empty():
			break
		var host = m.signature if m.signature in hosts and rng.randf() < .5 else pick(hosts, rng)
		link(m, host, room(m, "side", pick(lv.pool, rng)))
	for r in m.rooms:
		if not r.type:
			r.type = pick(lv.pool, rng)
	reward_rooms(m, rng)
	# Remaining groups guard the optional rewards, then any other optional room.
	var spare = lv.packs.size() - m.posts.size()
	var optional = range(m.rooms.size()).filter(func(r): return m.rooms[r].role in ["side", "loop", "wing"])
	optional.sort_custom(func(a, b): return rank(m, a) < rank(m, b))
	for i in spare:
		if optional.is_empty():
			break
		post(m, optional[i % optional.size()], "optional", -1, -1)
	# Packs: the watch keeps the first, and the larger of the rest go to the
	# groups the party must fight.
	var order = range(1, lv.packs.size())
	order.sort_custom(func(a, b): return lv.packs[a].size() > lv.packs[b].size() or (lv.packs[a].size() == lv.packs[b].size() and a < b))
	order.push_front(0)
	for i in m.posts.size():
		m.posts[i].pack = lv.packs[order[i]]
	return m


# Key and gate: the key lies in a room off the critical path with a group in
# it. With a loop, that room sits on a detour that rejoins the path, so
# fetching the key does not mean walking back.
static func plan_key(m, lv, rng):
	var wing = branch(m, lv, rng)
	var k = wing[rng.randi_range(0, wing.size() - 1)] if lv.loop else wing.back()
	m.rooms[k].role = "objective"
	m.rooms[k].holds.append("key")
	post(m, k, "key", -1, -1)
	m.signature = m.path[0]
	side_wing(m, lv, rng)


# The warden: one group carries the key. It waits in the signature room, which
# sits where the key room would.
static func plan_warden(m, lv, rng):
	var wing = branch(m, lv, rng)
	var w = wing[rng.randi_range(0, wing.size() - 1)] if lv.loop else wing.back()
	m.rooms[w].role = "objective"
	m.signature = w
	post(m, w, "warden", -1, -1)
	side_wing(m, lv, rng)


# Two seals: a wing on each side of the hub, a seal at the end of each, and the
# loop joining the two ends so the party comes back round to the hub.
static func plan_seals(m, lv, rng):
	var hub = m.path[0]
	var ends = []
	for w in 2:
		var wing = chain(m, hub, lv.wings[w], "wing", rng)
		var s = wing.back()
		m.rooms[s].role = "objective"
		m.rooms[s].holds.append("seal")
		post(m, s, "seal", -1, -1)
		ends.append(s)
	link(m, ends[0], ends[1]).loop = true
	m.signature = hub


# The first wing for the key or the warden: a detour from the first path room
# to the second when the level loops, otherwise a branch off the last path room.
static func branch(m, lv, rng):
	if lv.loop:
		var wing = chain(m, m.path[0], lv.wings[0], "loop", rng)
		link(m, wing.back(), m.path[1]).loop = true
		return wing
	return chain(m, m.path.back(), lv.wings[0], "side", rng)


# The second wing, when the level has one: a dead-end branch off a path room
# that holds optional rewards.
static func side_wing(m, lv, rng):
	if lv.wings.size() > 1:
		chain(m, m.path[rng.randi_range(0, m.path.size() - 1)], lv.wings[1], "wing", rng)


static func chain(m, from, length, role, rng):
	var rooms = []
	var last = from
	for i in length:
		var r = room(m, role, "")
		link(m, last, r)
		rooms.append(r)
		last = r
	return rooms


# The chest goes in a dead-end optional room, the hidden cell off another.
static func reward_rooms(m, rng):
	var ends = range(m.rooms.size()).filter(
		func(r): return m.rooms[r].role in ["side", "wing"] and m.rooms[r].links.size() == 1
	)
	var loose = range(m.rooms.size()).filter(func(r): return m.rooms[r].role in ["side", "wing", "loop"] and r not in ends)
	shuffle(ends, rng)
	shuffle(loose, rng)
	var choices = ends + loose
	if choices.is_empty():
		choices = m.path.duplicate()
	m.chest = choices[0]
	m.rooms[m.chest].holds.append("chest")
	m.secret = choices[1] if choices.size() > 1 else m.path.back()
	m.rooms[m.secret].holds.append("secret")


# Optional groups prefer the chest room, then the hidden cell's room, then the
# rest.
static func rank(m, r):
	return 0 if r == m.chest else (1 if r == m.secret else 2)


static func room(m, role, type):
	m.rooms.append({"role": role, "type": type, "shape": "plain", "holds": [], "links": []})
	return m.rooms.size() - 1


static func link(m, a, b):
	var l = {"rooms": [a, b], "loop": false, "gate": false}
	m.links.append(l)
	m.rooms[a].links.append(m.links.size() - 1)
	m.rooms[b].links.append(m.links.size() - 1)
	return l


static func post(m, r, role, from, to):
	m.posts.append({"room": r, "role": role, "required": role != "optional", "from": from, "to": to})


static func pick(list, rng):
	return list[rng.randi_range(0, list.size() - 1)]


# Fisher–Yates with the level's own generator, so plans stay deterministic.
static func shuffle(list, rng):
	for i in range(list.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var t = list[i]
		list[i] = list[j]
		list[j] = t
