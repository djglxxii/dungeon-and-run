extends Node3D

const Dungeons = preload("res://scripts/dungeons.gd")
const Layout = preload("res://scripts/layout.gd")
const ATLAS = preload("res://assets/stone.png")
const SHEET = preload("res://assets/monsters.png")
const SIDE = 3.6
const HEIGHT = 4.6
var blocked = {}
var fixtures = {}
var floor_state = {}
var plan = [
	"#########",
	"###...###",
	"###.#.###",
	"#.......#",
	"#.##.##.#",
	"#.#...#.#",
	"#.......#",
	"###...###",
	"#########"
]
const DIR = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const AMBER = Color(1.0, 0.36, 0.07)
const SEA = Color(0.08, 0.87, 1.0)
var materials = []
# Wall and floor textures by recipe name, as indexes into materials.
const TEXTURES = {"brick": 0, "flag": 1, "bronze": 2, "wood": 3}
# Tinted copies of those materials, and plain colours for props, made once.
var skins = {}
var paints = {}
var water = {}
# Which room or link each floor tile belongs to, for dressing.
var room_of = {}
var link_of = {}
# Tiles no prop may touch, and tiles floor props leave free around them.
var keep_clear = {}
var keep_floor = {}
# Lamps the room being dressed may still light, of the two it is allowed.
var budget = 0
# What dressing placed, for tests: each prop with its room and tiles, and the
# lamps lit in each room.
var dressed = []
var lamps = {}
var flames = []
var clock = 0.0
var cache
var frames = []
var lamp
var cam = Camera3D.new()


func walkable(p):
	return (
		not blocked.has(p)
		and p.y >= 0
		and p.y < plan.size()
		and p.x >= 0
		and p.x < plan[p.y].length()
		and plan[p.y][p.x] == "."
	)


func world(p):
	return Vector3(p.x * SIDE, 0, p.y * SIDE)


func block(parent, pos, dims, kind = 0):
	var obj = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = dims
	mesh.material = kind if kind is Material else materials[kind]
	obj.mesh = mesh
	parent.add_child(obj)
	obj.position = pos
	return obj


func anchor(pos, angle = 0.0):
	var obj = Node3D.new()
	add_child(obj)
	obj.position = pos
	obj.rotation.y = angle
	return obj


func light_at(pos, col, power, radius, shadows = false):
	var l = OmniLight3D.new()
	add_child(l)
	l.position = pos
	l.light_color = col
	l.light_energy = power
	l.light_specular = .27
	l.omni_range = radius
	l.shadow_enabled = shadows
	l.shadow_bias = .065
	l.omni_attenuation = 1.25
	return l


# A wall torch. Its flame always burns; the light is for the few that stand
# alone, since dressing gives each room a lamp of its own.
func torch(pos, angle, lit = true):
	var a = anchor(pos, angle)
	block(a, Vector3.ZERO, Vector3(.35, .66, .14), 2)
	block(a, Vector3(0, -.15, .25), Vector3(.08, .11, .52), 4)
	block(a, Vector3(0, .05, .45), Vector3(.12, .56, .12), 3)
	for i in 3:
		block(a, Vector3(0, .25 + .08 * i, .45), Vector3(.22 + .05 * i, .06, .22 + .05 * i), 4)
	var l = light_at(a.to_global(Vector3(0, .7, .76)), AMBER, 5, 6.8, flames.size() < 2) if lit else null
	blaze(a, Vector3(0, .42, .45), Vector2(.51, .84), l)


# A flame on a mount, flickering with the others, and the embers rising from it.
func blaze(parent, pos, size, l = null):
	var sparks = Node3D.new()
	parent.add_child(sparks)
	sparks.position = pos
	var fire = MeshInstance3D.new()
	fire.mesh = QuadMesh.new()
	fire.mesh.size = size
	fire.position.y = size.y * .43
	var fx = ShaderMaterial.new()
	fx.shader = preload("res://scripts/fire.gdshader")
	fire.material_override = fx
	sparks.add_child(fire)
	flames.append([l, sparks])
	ember(sparks.global_position)


func arch(pos, angle = 0.0):
	var a = anchor(pos, angle)
	for signum in [-1, 1]:
		var x = signum * 1.59
		block(a, Vector3(x, 1.25, 0), Vector3(.42, 2.5, .5))
		for y in [.2, 2.38]:
			block(a, Vector3(x, y, 0), Vector3(.62, .35, .66), 1)
			block(a, Vector3(x, y + .2, 0), Vector3(.58, .06, .6), 4)
		block(a, Vector3(x, 1.45, .26), Vector3(.36, .5, .05), 2)
	for i in 15:
		var t = PI * (i + .5) / 15
		var b = block(
			a,
			Vector3(1.64 * cos(t), 2.58 + 1.64 * sin(t), 0),
			Vector3(.53, .38, .53),
			1 if i != 7 else 2
		)
		b.rotation.z = t


func _ready():
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("092434")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("99bde6")
	env.ambient_light_energy = .31
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = .82
	env.ssr_enabled = true
	env.ssao_enabled = true
	env.glow_enabled = true
	env.glow_intensity = .89
	env.glow_bloom = .016
	env.fog_enabled = true
	env.fog_light_color = Color("227589")
	env.fog_density = .011
	cam.environment = env
	cam.fov = 62
	add_child(cam)
	cam.current = true
	lamp = light_at(Vector3.ZERO, Color("b7dbff"), 1.0, 6)
	for row in 9:
		frames.append([])
		for col in 3:
			frames[row].append(portrait(row, col))
	var place = floor_state.get("arena", "")
	if place in ["Fog Buoy", "Stranded Crew"]:
		env.fog_enabled = false
		env.glow_enabled = false
		var scene = Sprite3D.new()
		scene.texture = preload("res://assets/fog_buoy.png") if place == "Fog Buoy" else preload("res://assets/stranded_crew.png")
		scene.position.z = -12.
		scene.pixel_size = 24.6 * tan(deg_to_rad(cam.fov / 2)) / scene.texture.get_height()
		cam.add_child(scene)
		return
	var img = ATLAS.get_image()
	if img.is_compressed():
		img.decompress()
	var w = img.get_width() / 2
	for i in 6:
		var m = StandardMaterial3D.new()
		if i < 4:
			var part = img.get_region(Rect2i(i % 2 * w, i / 2 * w, w, w))
			part.resize(256, 256)
			part.generate_mipmaps()
			m.albedo_texture = ImageTexture.create_from_image(part)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			m.roughness = .46 if i == 1 else .76
			if i == 1:
				m.albedo_color = Color("9cacc5")
		elif i == 4:
			m.albedo_color = Color("231c20")
			m.roughness = .26
			m.metallic = .6
		else:
			m.emission_enabled = true
			m.emission = AMBER
			m.emission_energy_multiplier = 3.8
		materials.append(m)
	# A generated level is styled room by room; the vault and the arenas keep
	# the plain stone.
	var styled = floor_state.has("rooms")
	if styled:
		index_rooms()
		# The old scatter of torches lit every corridor; a room's own lamp does
		# not reach as far, so the dim light is raised a little.
		cam.environment.ambient_light_energy = .5
		var mood = Dungeons.ALL[floor_state.place].mood
		cam.environment.ambient_light_color = Color(mood.ambient)
		cam.environment.fog_light_color = Color(mood.fog)
		cam.environment.background_color = Color(mood.sky)
	for y in plan.size():
		for x in plan[y].length():
			var tile = Vector2i(x, y)
			if not walkable(tile):
				continue
			var c = world(tile)
			var floor_kind = 1
			var wall_kind = 0
			if styled:
				var rec = recipe_at(tile)
				floor_kind = skin(rec.get("floor", "flag"), rec.get("floor_tint", "ffffff"))
				wall_kind = skin(rec.get("wall", "brick"), rec.get("tint", "ffffff"))
			block(self, c - Vector3.UP * .1, Vector3(SIDE, .2, SIDE), floor_kind)
			block(self, c + Vector3.UP * (HEIGHT + .1), Vector3(SIDE, .2, SIDE))
			for d in DIR:
				if walkable(tile + d):
					continue
				var edge = c + world(d) * .5
				var a = anchor(edge, -DIR.find(d) * PI / 2)
				block(a, Vector3(0, 2.3, -.1), Vector3(SIDE, HEIGHT, .2), wall_kind)
				for h in [.13, 4.36]:
					block(a, Vector3(0, h, .06), Vector3(SIDE, .25, .22), 1)
				if not styled and (x * 3 + y) % 5 == 0:
					block(a, Vector3(0, 2, .12), Vector3(1.35, 1.35, .2), 2)
	if floor_state:
		decorate()
	else:
		bell_chamber()


static func portrait(row, col = 0):
	if row >= 4:
		row = [1, 0, 1, 0, 3][row - 4]
	var texture = AtlasTexture.new()
	if row == 3:
		var sheet = preload("res://assets/gaoler.png")
		var frame_width = sheet.get_width() / 3
		texture.atlas = sheet
		texture.region = Rect2(frame_width * col, 0, frame_width, sheet.get_height())
	else:
		var edges = [0, 418, 739, 1024]
		texture.atlas = SHEET
		texture.region = Rect2(col * 512, edges[row], 512, edges[row + 1] - edges[row])
	return texture


func bell_chamber():
	var left = world(Vector2i(3, 5)) + Vector3(.51, 0, -.22)
	column(left)
	torch(left + Vector3(0, 2.01, .39), 0)
	column(world(Vector2i(5, 5)) + Vector3(-.51, 0, -.22))
	hang(world(Vector2i(5, 5)) + Vector3(-1.23, 4.6, -.36))
	hang(world(Vector2i(3, 5)) + Vector3(1.35, 4.6, -.36))
	salt(world(Vector2i(4, 4)) + Vector3(1.35, 0, 0))
	torch(world(Vector2i(5, 5)) + Vector3(-.51, 1.49, .17), 0)
	torch(world(Vector2i(1, 4)) + Vector3(-1.8, 1.4, 0), PI / 2)
	torch(world(Vector2i(7, 3)) + Vector3(0, 1.48, -1.8), 0)
	torch(world(Vector2i(4, 7)) + Vector3(0, 1.5, 1.8), PI)
	for y in [1, 3, 4, 6]:
		light_at(world(Vector2i(4, y)) + Vector3.UP * 2.5, SEA, 1.55 if y != 4 else 4.8, 7)
	for p in [Vector2i(4, 5), Vector2i(4, 4), Vector2i(4, 7)]:
		arch(world(p) - Vector3(0, 0, 1.8))
	for x in [2, 6]:
		for y in [3, 6]:
			arch(world(Vector2i(x, y)), PI / 2)
	for x in [3, 5]:
		var pos = world(Vector2i(x, 5)) - Vector3(0, 0, 1.58)
		for i in 7:
			block(self, pos + Vector3((i - 3) * .46, 2.3, 0), Vector3(.12, 4.6, .12), 4)
		for h in [.53, 2.9, 3.3]:
			block(self, pos + Vector3(0, h, 0), Vector3(3.56, .12, .14), 4)
	cache = anchor(world(Vector2i(4, 3)))
	block(cache, Vector3(0, .42, 0), Vector3(1.45, .84, .85), 3)
	block(cache, Vector3(0, .47, .44), Vector3(.45, .45, .05), 2)
	for x in [-.56, .56]:
		block(cache, Vector3(x, .43, 0), Vector3(.095, .88, .9), 4)
	light_at(cache.position + Vector3.UP * 1.1, AMBER, 2, 3)


func monster(kind, at):
	var s = Sprite3D.new()
	add_child(s)
	s.texture = frames[kind][0]
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.pixel_size = [.00645, .0052, .0045, 3.25 / s.texture.get_height(), .009, .0077, .007, .008, 3.6 / s.texture.get_height()][kind]
	s.position = at + Vector3.UP * s.texture.get_height() * s.pixel_size * .5
	var shadow = MeshInstance3D.new()
	var m = SphereMesh.new()
	m.radius = 1.0
	m.height = .024
	var dark = StandardMaterial3D.new()
	dark.albedo_color = Color(0, 0, 0, .77)
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = dark
	shadow.mesh = m
	s.add_child(shadow)
	shadow.position.y = .01 - s.position.y
	shadow.scale = Vector3(1.25 if kind == 0 else .7, 1, .56)
	return s


func animate(delta):
	clock += delta
	lamp.position = cam.position
	for pair in flames:
		var t = clock * 12 + pair[1].global_position.x
		if pair[0]:
			pair[0].light_energy = 5 + .5 * sin(t) + .33 * sin(t * 2.7)
		pair[1].scale.y = 1 + .19 * sin(t * 1.8)
		pair[1].rotation.z = .13 * cos(t)


# Crystals grow the same way every time a level is drawn: the generator is
# seeded from where the pile sits.
func salt(pos):
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(pos)
	var crystal = StandardMaterial3D.new()
	crystal.albedo_color = Color("9dc4dc")
	crystal.emission_enabled = true
	crystal.emission = Color("134459")
	crystal.emission_energy_multiplier = .33
	for i in 16:
		var b = MeshInstance3D.new()
		var m = CylinderMesh.new()
		m.radial_segments = 5
		m.top_radius = 0
		m.bottom_radius = rng.randf_range(.04, .17)
		m.height = rng.randf_range(.16, .76)
		m.material = crystal
		b.mesh = m
		add_child(b)
		b.position = pos + Vector3(rng.randf_range(-.42, .42), m.height * .34, rng.randf_range(-.28, .28))
		b.rotation.z = rng.randf_range(-.5, .5)


func column(pos, crystals = true):
	var p = anchor(pos)
	for i in 6:
		block(p, Vector3(0, i * .77 + .385, 0), Vector3(.76, .766, .76), 1)
	for h in [.3, .72, 3.45, 3.8, 4.35]:
		block(p, Vector3(0, h, 0), Vector3(1.04, .24, 1.04), 0)
		block(p, Vector3(0, h + .135, 0), Vector3(1.05, .055, 1.05), 4)
	block(p, Vector3(0, 2.25, .391), Vector3(.69, .75, .06), 2)
	if crystals:
		salt(pos + Vector3(0, 0, .53))


func hang(pos, links = 10):
	var chain = anchor(pos)
	for i in links:
		var b = MeshInstance3D.new()
		var m = TorusMesh.new()
		m.rings = 10
		m.ring_segments = 6
		m.inner_radius = .056
		m.outer_radius = .103
		m.material = materials[4]
		b.mesh = m
		chain.add_child(b)
		b.rotation = Vector3(PI / 2, i * PI / 2 + .24, 0)
		b.scale.z = 1.55
		b.position.y = -.21 * i


func ember(pos):
	var node = CPUParticles3D.new()
	add_child(node)
	node.position = pos
	node.amount = 24
	node.lifetime = 1.35
	node.gravity = Vector3(0, .85, 0)
	node.direction = Vector3.UP
	node.initial_velocity_min = .25
	node.initial_velocity_max = .8
	node.spread = 32
	var m = BoxMesh.new()
	m.size = Vector3(.022, .045, .022)
	m.material = materials[5]
	node.mesh = m


# Bronze bells over the approach swing before the Diver's front-row sweep.
var tide_bells = []


func tide_bell(pos):
	var pivot = anchor(pos)
	tide_bells.append(pivot)
	var bronze = StandardMaterial3D.new()
	bronze.albedo_color = Color("cb884c")
	bronze.metallic = .58
	bronze.roughness = .34
	var y = 0.
	for section in [[.1, .1, .3], [.18, .46, .22], [.46, .52, .66], [.52, .75, .32], [.77, .77, .09], [.12, .12, .25]]:
		var part = MeshInstance3D.new()
		var mesh = CylinderMesh.new()
		mesh.top_radius = section[0]
		mesh.bottom_radius = section[1]
		mesh.height = section[2]
		mesh.radial_segments = 16
		mesh.material = bronze
		part.mesh = mesh
		pivot.add_child(part)
		part.position.y = -y - section[2] * .5
		y += section[2]
	light_at(pos + Vector3.DOWN * 2.2, AMBER, 3., 4.)


func bell_warning(wind):
	for bell in tide_bells:
		bell.rotation.z = .5 * sin(clock * 5.) if wind else .035 * sin(clock * 1.3)


func decorate():
	var beacon = floor_state.tower
	var words = floor_state.get("words", {})
	var place = floor_state.get("arena", "")
	if place:
		var hue = {"Pump House": Color("59f4bd"), "Glass Kiln": Color("ff5820"),
			"Salt Vault": Color("a4cfff"), "The Tide Bell": Color("26d2ff")}[place]
		materials[5].emission = hue
		for y in [4, 7, 10, 12]:
			light_at(world(Vector2i(7, y)) + Vector3.UP * 2.5, hue, 5, 9)
		for side in [-1, 1]:
			for y in range(2, 13):
				var at = world(Vector2i(7, y)) + Vector3(side * 1.56, 0, 0)
				match place:
					"Pump House":
						for h in [.32, 3.8]:
							block(self, at + Vector3.UP * h, Vector3(.25, .25, SIDE), 4)
					"Glass Kiln":
						block(self, at, Vector3(.22, .1, SIDE), 5)
					"Salt Vault":
						if y % 2 == 0:
							salt(at)
					"The Tide Bell":
						if y in [4, 7, 10]:
							tide_bell(at + Vector3.UP * 4.6)
		if place == "The Tide Bell":
			var water = StandardMaterial3D.new()
			water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			water.albedo_color = Color(.02, .34, .44, .46)
			water.roughness = .12
			block(self, world(Vector2i(7, 7)) + Vector3.UP * .06, Vector3(14 * SIDE, .02, 14 * SIDE), 1).material_override = water
	var designed = floor_state.boss
	if floor_state.has("rooms"):
		dress()
	else:
		for y in plan.size():
			for x in plan[y].length():
				var p = Vector2i(x, y)
				if not walkable(p):
					continue
				var pos = world(p)
				if (x + 2 * y) % 7 == 0:
					light_at(pos + Vector3.UP * 2.8, AMBER if beacon else SEA, 2.5, 8)
				if (x * 3 + y) % 8 == 0 or (y == 11 and x == 7):
					for i in 4:
						if not walkable(p + DIR[i]):
							torch(pos + world(DIR[i]) * .5 + Vector3.UP * 1.5, -i * PI / 2)
							break
				if (x + 2 * y) % 11 == 3 and not walkable(p + Vector2i.LEFT):
					salt(pos + Vector3(-1.35, 0, .5))
				if (
					not walkable(p + Vector2i.LEFT)
					and not walkable(p + Vector2i.RIGHT)
					and walkable(p + Vector2i.UP)
					and y % 3 == 0
				):
					arch(pos)
	if designed and not place:
		for x in [6, 8]:
			for y in [3, 5]:
				var c = world(Vector2i(x, y))
				for side in [-1, 1]:
					hang(c + Vector3(side * 1.95, 4.6, 1.75))
				torch(c + Vector3(0, 1.6, 1.8), 0)
		light_at(world(Vector2i(7, 5)) + Vector3.UP * 3, AMBER, 6, 8)
		arch(world(Vector2i(7, 7)))
		block(self, world(Vector2i(7, 1)) + Vector3(0, 2, -1.64), Vector3(3, 3, .2), 2)
	for p in floor_state.marks:
		var kind = floor_state.marks[p]
		var a = anchor(world(p))
		fixtures[p] = a
		if kind == "secret":
			if not floor_state.secret:
				blocked[p] = true
				# A false wall faces the one floor tile beside the cell.
				for i in 4:
					if walkable(p + DIR[i]):
						a.rotation.y = -i * PI / 2
				block(a, Vector3(0, 2.3, -1.75), Vector3(3.6, 4.6, .1))
				block(a, Vector3(0, 1.48, -1.83), Vector3(.32, .32, .08), 2)
				continue
			kind = "chest"
		match kind:
			"up", "down":
				# The entrance's stair rises behind the arriving party; the way
				# on runs into the wall it is set against.
				var toward = (floor_state.heading + 2) % 4 if kind == "up" else floor_state.down_heading
				a.rotation.y = -toward * PI / 2
				var ascending = (kind == "up") != beacon
				for i in 8:
					var h = .08 + .14 * (i if ascending else 7 - i)
					block(a, Vector3(0, h / 2, -.4 - i * .18), Vector3(2.6, h, .18), 1)
				block(a, Vector3(0, 2.3, -1.7), Vector3(2, 1.95, .12), 2)
				stamp(a, "ASCEND" if ascending else "DESCEND", 2.12)
			"key":
				block(a, Vector3(0, .5, 0), Vector3(.75, 1, .75), 1)
				block(a, Vector3(0, 1.35, 0), Vector3(.085, .64, .09), 5)
				block(a, Vector3(.1, 1.1, 0), Vector3(.2, .1, .1), 5)
				var ring = MeshInstance3D.new()
				var m = TorusMesh.new()
				m.inner_radius = .11
				m.outer_radius = .19
				m.material = materials[5]
				ring.mesh = m
				a.add_child(ring)
				ring.rotation.x = PI / 2
				ring.position.y = 1.8
				stamp(a, words.key_label, 2.4)
			"plate":
				if Dungeons.ALL[floor_state.place].seal == "wheel":
					wheel(a)
					stamp(a, words.seal_label, 1.9)
				else:
					block(a, Vector3.UP * .05, Vector3(2.3, .1, 2.3), 2)
					stamp(a, words.seal_label, .8)
			"chest":
				block(a, Vector3.UP * .46, Vector3(1.44, .92, .9), 3)
				for x in [-.56, .56]:
					block(a, Vector3(x, .47, 0), Vector3(.09, .95, .94), 4)
				block(a, Vector3.UP * .62, Vector3(1.5, .07, .94), 5)
				stamp(a, "TREASURE", 1.45)
			"door":
				# The gate's face looks back down the corridor it closes.
				blocked[p] = true
				a.rotation.y = -floor_state.gate_heading * PI / 2
				block(a, Vector3(0, 2.28, 1.6), Vector3(3.6, 4.56, .28), 3)
				block(a, Vector3(0, 1.6, 1.76), Vector3(1.2, 1.2, .05), 2)
				for y in [.3, 2.8, 3.95]:
					block(a, Vector3(0, y, 1.78), Vector3(3.6, .16, .09), 4)
				stamp(a, words.sealed_label if floor_state.objective.kind == "seals" else words.lock_label, 2.5, 1.84)
		a.add_child(_glow(AMBER if kind in ["chest", "key", "door"] else SEA))


# ---------------------------------------------------------------------------
# Dressing. A generated level looks as its rooms are: Dungeons.recipe says what
# each room type wears, and everything below follows from the level's own data
# (never from chance), so a level draws the same way every time, saved or not.

# Props that stand on the floor and so keep clear of marks and doorways. The
# rest hang from the ceiling or the walls, or lie flat.
const FLOORED = ["crate", "barrel", "rack", "weapons", "table", "cot", "pump", "column", "brazier", "salt"]


# The floor of a tile on the plan, ignoring what the party has moved: a gate or
# a hidden cell still counts as open.
func open(p):
	return p.y >= 0 and p.y < plan.size() and p.x >= 0 and p.x < plan[p.y].length() and plan[p.y][p.x] == "."


func index_rooms():
	var f = floor_state
	for r in f.rooms.size():
		for t in f.rooms[r].tiles:
			room_of[t] = r
	for l in f.links.size():
		for t in f.links[l].tiles:
			link_of[t] = l
	# The hidden cell is part of whatever hides it.
	if f.secret_host >= Layout.CORRIDOR:
		link_of[f.hidden] = f.secret_host - Layout.CORRIDOR
	else:
		room_of[f.hidden] = f.secret_host


# What a tile wears: its room's recipe, or the dungeon's corridor.
func recipe_at(p):
	if room_of.has(p):
		return Dungeons.recipe(floor_state.place, floor_state.rooms[room_of[p]].type)
	return Dungeons.ALL[floor_state.place].dressing.corridor


# A wall or floor texture multiplied by a tint, made once per pair.
func skin(tex, tint):
	var key = tex + tint
	if not skins.has(key):
		var m = materials[TEXTURES[tex]].duplicate()
		m.albedo_color *= Color(tint)
		skins[key] = m
	return skins[key]


# A plain coloured material for props, made once per colour.
func paint(hex, glow = 0., metal = 0., rough = .7):
	var key = "%s%s%s%s" % [hex, glow, metal, rough]
	if not paints.has(key):
		var m = StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.metallic = metal
		m.roughness = rough
		if glow > 0.:
			m.emission_enabled = true
			m.emission = Color(hex)
			m.emission_energy_multiplier = glow
		paints[key] = m
	return paints[key]


func cyl(parent, pos, radius, height, kind, rot = Vector3.ZERO, top = -1.):
	var obj = MeshInstance3D.new()
	var mesh = CylinderMesh.new()
	mesh.top_radius = radius if top < 0. else top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 1
	mesh.material = kind if kind is Material else materials[kind]
	obj.mesh = mesh
	parent.add_child(obj)
	obj.position = pos
	obj.rotation = rot
	return obj


# A joint inside a prop, so that a part can swing or spin about its own origin.
func pivot(parent, pos, rot = Vector3.ZERO):
	var node = Node3D.new()
	parent.add_child(node)
	node.position = pos
	node.rotation = rot
	return node


func crowd(p, n):
	for dy in range(-n, n + 1):
		for dx in range(-n, n + 1):
			keep_floor[p + Vector2i(dx, dy)] = true


# Tiles props must leave alone: what the party meets (marks, groups, the trap,
# the way into the level and the hidden cell) and the ways in and out. Floor
# props also stay a tile away from the ones the party has to reach.
func reserve():
	var f = floor_state
	for p in f.fixed:
		keep_clear[p] = true
		crowd(p, 1)
	for g in f.groups:
		keep_clear[g.tile] = true
	keep_clear[f.trap] = true
	keep_clear[f.start + DIR[f.heading]] = true
	keep_clear[f.gate_from] = true
	for d in DIR:
		if open(f.hidden + d):
			keep_clear[f.hidden + d] = true
			crowd(f.hidden + d, 1)
	for link in f.links:
		for t in [link.tiles[0], link.tiles[-1]]:
			keep_clear[t] = true
			crowd(t, 1)


func dress():
	var f = floor_state
	var look = Dungeons.ALL[f.place].dressing
	reserve()
	for r in f.rooms.size():
		var rec = Dungeons.recipe(f.place, f.rooms[r].type)
		var item = accent_tile(r)
		budget = 2 - light_room(r, rec, item != null)
		if item != null:
			light_at(world(item) + Vector3.UP * 3., Color(look.accent.color), look.accent.energy, 9.)
			budget -= 1
		var used = {}
		for rule in rec.get("props", []):
			apply(r, rule, used)
		lamps[r] = 2 - budget
	doorways()
	var lamp_spec = look.corridor.light
	for link in f.links:
		if link.tiles.size() >= lamp_spec.min:
			var t = link.tiles[link.tiles.size() / 2]
			light_at(world(t) + Vector3.UP * 2.8, Color(lamp_spec.color), lamp_spec.energy, 7.5)


# Where a room holds something that matters: the key or seal lying in it, or the
# warden standing in it. Null when it holds nothing of the kind.
func accent_tile(r):
	var f = floor_state
	for p in f.objective.items:
		if room_of.get(p) == r:
			return p
	if f.objective.warden >= 0 and f.groups[f.objective.warden].room == r:
		return f.groups[f.objective.warden].tile
	return null


# The tile of a room nearest a point, in tile coordinates.
func nearest(room, target):
	var best = room.tiles[0]
	for t in room.tiles:
		if Vector2(t).distance_to(target) < Vector2(best).distance_to(target):
			best = t
	return best


# One lamp for a room, or two along a long one. A room with something that
# matters gets its accent lamp in place of the second.
func light_room(r, rec, accented):
	var spec = rec.get("light")
	if not spec:
		return 0
	var f = floor_state
	var room = f.rooms[r]
	var rect = room.rect
	var long_x = rect.size.x >= rect.size.y
	var mid = Vector2(rect.position) + (Vector2(rect.size) - Vector2.ONE) / 2.
	var at = spec.get("at", "centre")
	var tiles = [nearest(room, mid)]
	if at == "spread" and not accented:
		var off = (Vector2(rect.size.x - 1, 0) if long_x else Vector2(0, rect.size.y - 1)) / 4.
		tiles = [nearest(room, mid - off), nearest(room, mid + off)]
	elif at in ["down", "up"]:
		var mark = f.down if at == "down" else f.start
		if room_of.get(mark) == r:
			tiles = [mark]
	var span = maxi(rect.size.x, rect.size.y) * SIDE
	var reach = spec.get("range", clampf(span * (.55 if tiles.size() == 1 else .34), 8., 14.))
	# A bigger room needs a stronger lamp for the same look: the energy in the
	# recipe is for a room of about sixteen tiles.
	var power = spec.energy * clampf(sqrt(room.tiles.size() / 16.), .85, 2.)
	for t in tiles:
		light_at(world(t) + Vector3.UP * spec.get("height", 3.), Color(spec.color), power, reach)
	return tiles.size()


# The doorway of each link where it meets a room. The way on, between the
# entrance, the path rooms and the stair, wears an arch with torches; a way
# into a side room only a plain frame. The gate keeps its own model.
func doorways():
	var f = floor_state
	var route = ["entrance", "path", "stair"]
	for link in f.links:
		var needed = route.has(f.rooms[link.rooms[0]].role) and route.has(f.rooms[link.rooms[1]].role)
		for end in 2:
			var t = link.tiles[0] if end == 0 else link.tiles[-1]
			var r = link.rooms[end]
			if t == f.gate:
				continue
			for i in 4:
				if not f.rooms[r].tiles.has(t + DIR[i]):
					continue
				var pos = world(t) + world(DIR[i]) * .5
				var angle = -i * PI / 2
				if needed:
					arch(pos, angle)
					for x in [-1.6, 1.6]:
						torch(pos + Vector3(x, 1.64, -.27).rotated(Vector3.UP, angle), angle + PI, false)
				else:
					frame(pos, angle)


func frame(pos, angle):
	var a = anchor(pos, angle)
	for x in [-1.64, 1.64]:
		block(a, Vector3(x, 1.6, 0), Vector3(.3, 3.2, .34), 1)
	block(a, Vector3(0, 3.35, 0), Vector3(3.6, .3, .38), 1)


# A place for a prop: the tiles it stands on, where, which way its local +z
# faces (into the room) and a key that stops two props taking the same place.
# "back" is how far the place sits from the wall behind it, when there is one.
func spot(tiles, pos, angle, key, back = -1.):
	return {"tiles": tiles, "tile": tiles[0], "pos": pos, "angle": angle, "key": key, "back": back}


func spots(r, at):
	var room = floor_state.rooms[r]
	var own = {}
	for t in room.tiles:
		own[t] = true
	var found = []
	var rect = room.rect
	var long_x = rect.size.x >= rect.size.y
	var mid = Vector2(rect.position) + (Vector2(rect.size) - Vector2.ONE) / 2.
	for t in room.tiles:
		var shut = []
		for i in 4:
			if not open(t + DIR[i]):
				shut.append(i)
		match at:
			"walls":
				for i in shut:
					found.append(spot([t], world(t) + world(DIR[i]) * .5, -i * PI / 2, "w%s%d" % [t, i], 0.))
			"corners":
				for i in shut:
					var j = (i + 1) % 4
					if j in shut:
						var d = DIR[i] + DIR[j]
						var s = spot([t], world(t) + Vector3(d.x, 0, d.y) * 1.2, -i * PI / 2, "c%s%d" % [t, i], .6)
						s.edges = ["w%s%d" % [t, i], "w%s%d" % [t, j]]
						found.append(s)
			"knots", "aisle":
				var ring = [t, t + Vector2i.RIGHT, t + Vector2i.DOWN, t + Vector2i.ONE]
				if not ring.all(func(q): return own.has(q)):
					continue
				var knot = Vector2(t) + Vector2(.5, .5)
				var across = knot.y - mid.y if long_x else knot.x - mid.x
				if at == "aisle" and absf(across) > .51:
					continue
				var s = spot(ring, world(t) + Vector3(SIDE, 0, SIDE) * .5, 0. if long_x else PI / 2, "k%s" % t)
				s.idx = roundi((knot.x - rect.position.x if long_x else knot.y - rect.position.y) - .5)
				found.append(s)
			"dead_ends", "mouths":
				if shut.size() != 3:
					continue
				var o = [0, 1, 2, 3].filter(func(i): return i not in shut)[0]
				if at == "dead_ends":
					var back = (o + 2) % 4
					found.append(spot([t], world(t) + world(DIR[back]) * .5, -back * PI / 2, "w%s%d" % [t, back], 0.))
				else:
					# The pocket's front tile, with a wall each side, and the way
					# out one tile further on.
					var n = t + DIR[o]
					if (
						own.has(n) and open(n + DIR[o])
						and not open(n + DIR[(o + 1) % 4]) and not open(n + DIR[(o + 3) % 4])
					):
						found.append(spot([n], world(n) + world(DIR[o]) * .5, -o * PI / 2, "m%s" % n))
			"pool", "floor":
				if at == "floor" or DIR.all(func(d): return own.has(t + d)):
					found.append(spot([t], world(t), 0., "t%s" % t))
	return found


func apply(r, rule, used):
	var found = spots(r, rule.at)
	# Pick in an order that depends only on where the places are, so that a room
	# with room to spare is not always filled from its top left corner.
	if not rule.has("step"):
		found.sort_custom(func(a, b): return (a.key + rule.prop).hash() < (b.key + rule.prop).hash())
	var low = rule.prop in FLOORED
	var placed = []
	for s in found:
		if placed.size() >= rule.get("max", 999):
			break
		if rule.has("step") and s.idx % rule.step != rule.get("skip", 0):
			continue
		if s.tiles.any(func(t): return keep_clear.has(t) or (low and keep_floor.has(t))):
			continue
		var keys = [s.key] + s.get("edges", [])
		if keys.any(func(k): return used.has(k)):
			continue
		if placed.any(func(q): return q.pos.distance_to(s.pos) < rule.get("gap", 0) * SIDE):
			continue
		for k in keys:
			used[k] = true
		placed.append(s)
		dressed.append({"room": r, "prop": rule.prop, "tiles": s.tiles, "pos": s.pos})
		call("prop_" + rule.prop, s, rule)


# Where a prop of the given depth stands: flush with the wall behind its place
# when it has one, otherwise on the place itself.
func at(s, depth = 0.):
	if s.back < 0.:
		return s.pos
	return s.pos + Vector3(0, 0, depth - s.back).rotated(Vector3.UP, s.angle)


func foot(s, depth = 0.):
	return anchor(at(s, depth), s.angle)


# A torch always burns; it gives light only when its rule says "lit" and the
# room still has a lamp to spare, so a room never holds more than two.
func prop_torch(s, rule):
	var lit = rule.get("lit", false) and budget > 0
	if lit:
		budget -= 1
	torch(s.pos + Vector3.UP * 1.5, s.angle, lit)


func prop_salt(s, _rule):
	salt(at(s, .5))


func prop_column(s, rule):
	column(at(s, .75), rule.get("salt", false))


func prop_chain(s, _rule):
	var p = at(s, .5)
	hang(Vector3(p.x, HEIGHT, p.z))


func prop_plaque(s, _rule):
	block(foot(s), Vector3(0, 2, .12), Vector3(1.35, 1.35, .2), 2)


func prop_water(s, rule):
	var style = rule.get("style", "sea")
	if not water.has(style):
		var m = StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = {"sea": Color(.04, .42, .52, .55), "oil": Color(.1, .05, .02, .8)}[style]
		m.roughness = .45
		m.metallic_specular = .15
		m.emission_enabled = true
		m.emission = Color(.02, .16, .2) if style == "sea" else Color(.12, .05, .0)
		water[style] = m
	block(self, s.pos + Vector3.UP * .05, Vector3(SIDE, .02, SIDE), water[style])


func prop_crate(s, _rule):
	var a = foot(s, .5)
	a.rotation.y += (hash(s.tile) % 5 - 2) * .06
	block(a, Vector3(0, .4, 0), Vector3(.9, .8, .9), 3)
	for y in [.1, .7]:
		block(a, Vector3(0, y, 0), Vector3(.95, .1, .95), 4)
	if hash(s.tile) % 2 == 0:
		block(a, Vector3(.08, 1.05, -.04), Vector3(.62, .6, .62), 3).rotation.y = .4


func prop_barrel(s, _rule):
	var a = foot(s, .45)
	cyl(a, Vector3(0, .45, 0), .38, .9, 3, Vector3.ZERO, .34)
	for y in [.2, .7]:
		cyl(a, Vector3(0, y, 0), .4, .06, 4)


func prop_rack(s, _rule):
	var a = foot(s)
	for x in [-1.5, 1.5]:
		block(a, Vector3(x, 1.2, .52), Vector3(.12, 2.4, .12), 3)
		block(a, Vector3(x, 1.2, .08), Vector3(.12, 2.4, .12), 3)
	for i in 3:
		var y = .5 + i * .7
		block(a, Vector3(0, y, .3), Vector3(3.2, .07, .6), 3)
		for k in 5:
			var x = -1.2 + k * .6 + (hash([s.tile, i]) % 3) * .05
			if (k + i + hash(s.tile)) % 3 == 0:
				block(a, Vector3(x, y + .2, .3), Vector3(.3, .34, .3), paint("ffb455", 1.4))
			else:
				cyl(a, Vector3(x, y + .22, .3), .2, .38, 4)


# A board on the wall with its spears, or its tools.
func prop_weapons(s, rule):
	var a = foot(s)
	block(a, Vector3(0, 1.5, .08), Vector3(2.2, 1.8, .1), 3)
	block(a, Vector3(0, .62, .14), Vector3(2.2, .1, .14), 4)
	for k in 4:
		var x = -.8 + k * .53
		if rule.get("style", "spears") == "spears":
			cyl(a, Vector3(x, 1.45, .2), .035, 2.0, 4)
			cyl(a, Vector3(x, 2.5, .2), .07, .3, 4, Vector3.ZERO, .0)
		else:
			cyl(a, Vector3(x, 1.4, .2), .04, 1.2, 3)
			block(a, Vector3(x, 2.05, .2), Vector3(.34, .16, .1), 4)


func prop_table(s, rule):
	var a = anchor(s.pos, s.angle)
	block(a, Vector3(0, .88, 0), Vector3(1.7, .1, .9), 3)
	for x in [-.75, .75]:
		for z in [-.35, .35]:
			block(a, Vector3(x, .42, z), Vector3(.1, .84, .1), 3)
	match rule.get("style", ""):
		"coins":
			for k in 4:
				cyl(a, Vector3(-.6 + k * .32, .97 + k % 2 * .04, .1 - k % 2 * .2), .12, .08 + (k % 3) * .05, paint("e8b84a", 0., .8, .3))
			block(a, Vector3(.6, 1.02, .0), Vector3(.5, .2, .3), 4)
		"bench":
			block(a, Vector3(-.4, 1.05, 0), Vector3(.5, .26, .3), 4)
			block(a, Vector3(-.4, .94, 0), Vector3(.3, .12, .5), 4)
			block(a, Vector3(.5, .98, .1), Vector3(.5, .06, .3), 4)
		_:
			block(a, Vector3(-.3, .96, .05), Vector3(.5, .05, .36), paint("d9cfae"))
			cyl(a, Vector3(.45, 1.05, -.1), .09, .22, 4)


func prop_cot(s, rule):
	var a = foot(s, .8)
	var bed = rule.get("style", "iron") == "bed"
	var frame_kind = 3 if bed else 4
	block(a, Vector3(0, .34, 0), Vector3(.92, .1, 1.6), frame_kind)
	for x in [-.4, .4]:
		for z in [-.7, .7]:
			block(a, Vector3(x, .15, z), Vector3(.08, .3, .08), frame_kind)
	block(a, Vector3(0, .45, .05), Vector3(.84, .13, 1.4), paint("8a2f34" if bed else "6a6c78", 0., 0., .9))
	block(a, Vector3(0, .55, -.62), Vector3(.5, .12, .3), paint("d8d0c0", 0., 0., .9))
	block(a, Vector3(0, .65, -.78), Vector3(.92, .6, .07), frame_kind)


# A pipe along the wall, with a flange at each joint.
func prop_pipe(s, _rule):
	var a = foot(s)
	cyl(a, Vector3(0, 3.4, .24), .15, SIDE, 4, Vector3(0, 0, PI / 2))
	for x in [-1.7, 0, 1.7]:
		cyl(a, Vector3(x, 3.4, .24), .21, .12, 4, Vector3(0, 0, PI / 2))
	if hash(s.tile) % 3 == 0:
		cyl(a, Vector3(0, 2.4, .24), .12, 2.0, 4)
		block(a, Vector3(0, 1.3, .24), Vector3(.5, .5, .4), 4)


func prop_pump(s, _rule):
	var a = anchor(s.pos)
	cyl(a, Vector3(0, .25, 0), .62, .5, 4)
	cyl(a, Vector3(0, 1.2, 0), .46, 1.5, paint("3c4a52", 0., .7, .35))
	cyl(a, Vector3(0, 2.05, 0), .5, .18, 2)
	cyl(a, Vector3(0, 3.3, 0), .17, 2.6, 4)
	block(a, Vector3(.0, 1.5, .47), Vector3(.28, .28, .06), 5)
	for x in [-.6, .6]:
		cyl(a, Vector3(x, .75, 0), .08, 1.0, 4, Vector3(0, 0, .6 * -signf(x)))


# A door frame in iron at the mouth of a cell, its barred leaf swung open.
func prop_cell_door(s, _rule):
	var a = anchor(s.pos, s.angle)
	var iron = paint("2b2830", 0., .7, .4)
	for x in [-1.62, 1.62]:
		block(a, Vector3(x, 1.5, 0), Vector3(.22, 3.0, .3), iron)
	block(a, Vector3(0, 3.05, 0), Vector3(3.5, .26, .34), iron)
	for k in 7:
		cyl(a, Vector3(-1.5 + k * .5, 3.45, 0), .035, .8, iron)
	var leaf = pivot(a, Vector3(-1.45, 0, 0), Vector3(0, -1.15, 0))
	for y in [.35, 2.55]:
		block(leaf, Vector3(.7, y, 0), Vector3(1.4, .1, .08), iron)
	for k in 6:
		cyl(leaf, Vector3(.12 + k * .25, 1.45, 0), .03, 2.2, iron)


func prop_scale(s, _rule):
	var a = anchor(Vector3(s.pos.x, 0, s.pos.z), s.angle)
	hang(Vector3(s.pos.x, HEIGHT, s.pos.z), 3)
	block(a, Vector3(0, 3.95, 0), Vector3(1.9, .1, .1), 4)
	for x in [-.85, .85]:
		var top = a.to_global(Vector3(x, 3.95, 0))
		hang(top, 7)
		cyl(a, Vector3(x, 2.6, 0), .45, .07, 4, Vector3.ZERO, .3)
	block(a, Vector3(-.85, 2.72, 0), Vector3(.26, .2, .26), 2)


func prop_lamp(s, _rule):
	var p = at(s, .55)
	hang(Vector3(p.x, HEIGHT, p.z), 5)
	var a = anchor(Vector3(p.x, 0, p.z), s.angle)
	block(a, Vector3(0, 3.6, 0), Vector3(.5, .1, .5), 4)
	block(a, Vector3(0, 3.3, 0), Vector3(.34, .5, .34), paint("ffb455", 2.2))
	block(a, Vector3(0, 2.98, 0), Vector3(.44, .08, .44), 4)


func prop_brazier(s, _rule):
	var a = anchor(at(s, .62), s.angle)
	for k in 3:
		var leg = pivot(a, Vector3.ZERO, Vector3(0, k * TAU / 3, 0))
		block(leg, Vector3(.3, .5, 0), Vector3(.08, 1.0, .08), 4).rotation.z = -.28
	cyl(a, Vector3(0, 1.0, 0), .5, .3, 4, Vector3.ZERO, .62)
	cyl(a, Vector3(0, 1.17, 0), .44, .03, 5)
	blaze(a, Vector3(0, 1.17, 0), Vector2(.8, 1.2))


# A shuttered bay: slats with the lamp light showing between them.
func prop_shutter(s, _rule):
	var a = foot(s)
	block(a, Vector3(0, 2.2, .05), Vector3(2.8, 2.9, .08), paint("ffb04a", 2.6))
	for i in 6:
		block(a, Vector3(0, 1.0 + i * .42, .12), Vector3(2.8, .3, .1), 3)
	for x in [-1.45, 1.45]:
		block(a, Vector3(x, 2.2, .12), Vector3(.14, 3.1, .16), 4)


# A lens on the wall: a bronze ring round pale glass.
func prop_lens(s, _rule):
	var a = foot(s)
	var ring = MeshInstance3D.new()
	var m = TorusMesh.new()
	m.inner_radius = .78
	m.outer_radius = .96
	m.material = paint("b98c4a", 0., .8, .35)
	ring.mesh = m
	a.add_child(ring)
	ring.position = Vector3(0, 2.3, .14)
	ring.rotation.x = PI / 2
	cyl(a, Vector3(0, 2.3, .1), .8, .08, paint("e6f0ff", 1.5, 0., .1), Vector3(PI / 2, 0, 0))
	for k in 3:
		block(a, Vector3(0, 2.3, .16), Vector3(1.6, .05, .05), 4).rotation.z = k * PI / 3
	cyl(a, Vector3(0, 2.3, .2), .12, .12, paint("b98c4a", 0., .8, .35), Vector3(PI / 2, 0, 0))


# A valve wheel lying flat on a low stand, so that it reads from every side as
# the party looks down on it: the Brine Cells seal.
func wheel(a):
	var bronze = paint("d0a050", .5, .3, .4)
	block(a, Vector3(0, .3, 0), Vector3(1.0, .6, 1.0), 1)
	block(a, Vector3(0, .35, .51), Vector3(.34, .14, .04), 5)
	cyl(a, Vector3(0, .72, 0), .14, .3, bronze)
	var w = pivot(a, Vector3(0, .88, 0))
	var rim = MeshInstance3D.new()
	var m = TorusMesh.new()
	m.inner_radius = .78
	m.outer_radius = 1.02
	m.material = bronze
	rim.mesh = m
	w.add_child(rim)
	for k in 3:
		block(w, Vector3.ZERO, Vector3(2.0, .1, .1), bronze).rotation.y = k * PI / 3
	cyl(w, Vector3.ZERO, .22, .26, bronze)
	for k in 6:
		cyl(w, Vector3(sin(k * PI / 3) * .9, .14, cos(k * PI / 3) * .9), .06, .28, bronze)


func _glow(col):
	var light = OmniLight3D.new()
	light.light_color = col
	light.light_energy = 2.8
	light.omni_range = 4
	light.position = Vector3(0, 1.8, .9)
	return light


func stamp(a, caption, h, z = 0.):
	var text = Label3D.new()
	a.add_child(text)
	text.text = caption
	text.position = Vector3(0, h, z)
	text.font_size = 46
	text.pixel_size = .005
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	text.modulate = Color("ffe5a1")
