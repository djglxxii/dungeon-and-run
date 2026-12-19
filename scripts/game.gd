extends Node3D

const Cells = preload("res://scripts/cells.gd")
const HUD = preload("res://scripts/hud.gd")
const FLASH = preload("res://scripts/flash.gdshader")
var HEROES = ["Brom", "Vera", "Orrin", "Nia"]
const NAMES = ["Crustguard", "Wickling", "Salt Skitter", "Salt Gaoler", "Wick Keeper",
	"Pumpwright", "Glassworker", "Vault Warden", "Bell Diver"]
const DROPS = ["Gold", "Gold", "Gold", "Breakwater", "Sunstring", "Gullhook", "Kilnheart", "Salt Prism", "Tide Crown"]
var HP = [100, 76, 52, 68]
var cells
var expedition = false
var wear = 0
var caller
var hud = HUD.new()
var tile = Vector2i(4, 6)
var facing = 0
var order = [0, 1, 2, 3]
var hp = HP.duplicate()
var energy = [100., 100., 100., 100.]
var cooldown = [0, 0, 0, 0]
var cast_cd = [0, 0, 0, 0, 0]
var hurt = [0., 0., 0., 0.]

var enemies = []
var target
var seen = {}
var engaged = false

var help = false
var done = ""

var shield = 0.0
# Slot of the hero whose Guard is up while shield is set.
var guardian = 0
var message = ""
var notice = 0.
var motion = 0.
var start_pos
var start_angle
var goal_angle = 0.
var time = 0.
var loot = false
var cleared = false
var audio = []
var audio_i = 0
var flash = 0.
var bell_light

# Hero slots are stable when the formation changes. Roster-specific progress
# uses identity() so two heroes never share gear, skill or cooldowns. Class
# tables are indexed by cls(): Warrior, Rogue, Mage, Cleric, Ranger.
const CLASSES = ["Warrior", "Rogue", "Mage", "Cleric", "Ranger"]
const SKILLS = ["Intercept", "Lunge", "Frost", "Mend", "Pierce"]
const WEAPONS = [
	["Axe", "Bow"], ["Daggers", "Sling"], ["Bolt", "Staff"], ["Smite", "Mace"], ["Bow", "Knives"]
]
# A weapon attack is cheap and light: it keeps a hero in the fight while the
# bar recovers. Skills and two-turn abilities do the real damage and take a
# large share of a bar that starts every fight full and barely refills.
const POWER = [[10, 7], [6, 6], [8, 9], [6, 9], [8, 6]]
# Skills and casts are indexed by role(): the Ranger shares the Rogue's.
const SKILL_POWER = [0, 30, 26, 0]
const CAST_POWER = [62, 50, 78, 0]
const COST = [[5, 4], [2, 4], [4, 4], [3, 5], [4, 2]]
const SKILL_COST = [25, 30, 25, 22]
const CAST_COST = [40, 40, 40, 40]
# Share of the bar a hero gets back each round, and the extra for defending.
const REGAIN = .03
const REST = .2
const RECOVERY = [2, 2, 2, 2]
# Monster initiative before the d10: Crustguard, Wickling, Salt Skitter, Salt Gaoler, Wick Keeper.
const QUICKNESS = [7, 11, 13, 9, 12, 10, 12, 5, 11]
const TRAITS = ["Thick guard", "Resists fire", "Weak to magic", "Armored until staggered", "Twin beacons",
	"Flanking call", "Enraged when alone", "Armored until staggered", "Cracked bell"]
# Guard pips: Crustguard, Wickling, Salt Skitter, Salt Gaoler, Wick Keeper. Hits wear guard
# down. At zero the monster staggers.
const POISE = [6, 4, 3, 8, 7, 6, 5, 8, 9]
# Guard broken per hit. Anything unlisted breaks 1.
const BREAK = {
	"Axe": 2, "Mace": 2, "Lunge": 2, "Frost": 3, "Crush": 4, "Volley": 2, "Flare": 3, "Trap": 3
}
# Monster damage by kind, and the heavy sweep.
# Kinds that fight from the rear rank of a group while anything stands in front.
const BACK = [false, true, false, false, false, false, false, false, false]
const BITE = [10, 6, 7, 31, 26, 25, 19, 29, 34]
const SWEEP = 44
# How many steps a patrol strays from where it was posted.
const PATROL = 4
const LORE = [
	"Drowned sentries still standing watch.",
	"A bell bearer that calls the drowned.",
	"Fast scavengers drawn to open wounds.",
	"The last keeper of the submerged prison.",
	"Two flames bring skitters to the stair.",
	"The side pipes carry a summons through the works.",
	"Two faces in one mirror. The survivor strikes harder.",
	"The vault key is buried under plates of salt.",
	"At half strength the Diver cracks the bell and calls the drowned."
]
var fatigue = 0
var mana = [100., 100., 100., 100.]
var alternate = [false, false, false, false, false]
var journal = {}
var history = []
var combat_log = preload("res://scripts/combat_log.gd").new()
var page = ""
var entry = 0
var speed = 1
var spent = {}
var switched = {}
var guarding = {}
var fallen_this_fight = []
var channel = {}
var charges = [0, 0, 5, 5]
var venom = [0., 0., 0., 0.]
var round_no = 0
var enemy_side = false
# Strict initiative. Every hero and every awake monster holds one place in
# queue, sorted by "init". Entries are {"hero": slot} or {"foe": enemy}.
var queue = []
var turn_at = -1
var current
var had_turn = {}
var acting
var acted = false
var wait = 0.
var surprise = 0
var failures = 0
var grace = 0.
var opener = ""
var smoke = 1
var retarget = -1
# "mend" or "grace" while the active healer is choosing an ally.
var ally_pick = ""
# Monsters that share a band share a tile and move as one group.
var bands = 0
# Band → the round it last advanced, so a group moves once a round.
var marched = {}
# Each hero's own choice of target, restored when their turn comes round.
var aims = {}

# Presentation. Actions resolve through timed beats so a hit lands on the frame
# its animation connects, and input waits until the beats run out. Tests turn
# staging off to resolve every action at once.
var staged = true
var beats = []
var freeze = 0.
var shake = 0.
var thud = 0.
var kick = 0.
var pulse = 0.
var turn_clock = 0.
# Short-lived effects for the HUD: dictionaries with "kind", "t" and "len".
var fx = []
var tally = 0
var blow = ""
# The bar as it stood when a button was pressed, kept on screen while it plays out.
var held = []
var pressed = -1
var ghost = [100., 76., 52., 68.]
# Attack looks by weapon, skill or cast: style, wind-up seconds, launch and impact cues.
const LOOKS = {
	"Axe": ["axe", .17, "heave", "chop"],
	"Daggers": ["blade", .11, "swing", "slice"],
	"Knives": ["blade", .11, "swing", "slice"],
	"Mace": ["mace", .17, "heave", "thud"],
	"Staff": ["staff", .14, "swing", "thud"],
	"Bow": ["arrow", .16, "bow", "thunk"],
	"Sling": ["arrow", .16, "bow", "thunk"],
	"Bolt": ["bolt", .2, "zap", "spark"],
	"Smite": ["smite", .22, "zap", "spark"],
	"Lunge": ["thrust", .14, "swing", "slice"],
	"Frost": ["frost", .22, "zap", "shatter"],
	"Crush": ["cleave", .3, "heave", "boom"],
	"Volley": ["rain", .34, "bow", "thunk"],
	"Flare": ["flare", .4, "zap", "boom"],
	"Trap": ["trap", 0., "heave", "slam"]
}
# Synthesised cues: seconds, then layers of [wave, from, to, decay, gain, delay].
# "s" glides a sine between two pitches. "n" is noise through a low-pass that
# opens from one setting to the other. Decay 0 swells and fades over the sound.
const SOUNDS = {
	"swing": [.17, [["n", .08, .55, 0, .32, 0]]],
	"heave": [.26, [["n", .04, .3, 0, .42, 0], ["s", 70, 130, 0, .2, 0]]],
	"whiff": [.2, [["n", .4, .08, 0, .3, 0]]],
	"slice":
	[.2, [["n", .85, .5, 30, .65, 0], ["s", 1900, 800, 34, .16, 0], ["s", 190, 60, 24, .7, 0]]],
	"chop":
	[.32, [["s", 175, 40, 13, 1., 0], ["n", .45, .2, 24, .8, 0], ["s", 720, 300, 42, .2, 0]]],
	"thud": [.34, [["s", 125, 34, 11, 1.1, 0], ["n", .18, .08, 18, .8, 0]]],
	"boom":
	[.62, [["s", 100, 26, 6, 1.2, 0], ["n", .12, .04, 7, 1., 0], ["n", .7, .3, 32, .5, 0]]],
	"crit":
	[
		.5,
		[["s", 1320, 1320, 9, .3, 0], ["s", 1987, 1987, 11, .22, 0], ["s", 2640, 2640, 14, .12, 0]]
	],
	"clang":
	[
		.36,
		[
			["s", 523, 523, 15, .4, 0],
			["s", 1318, 1318, 18, .3, 0],
			["s", 2141, 2141, 22, .2, 0],
			["n", .7, .7, 46, .5, 0]
		]
	],
	"bow": [.22, [["s", 430, 160, 20, .6, 0], ["n", .5, .5, 50, .3, 0]]],
	"thunk": [.24, [["s", 215, 75, 24, .9, 0], ["n", .35, .2, 36, .6, 0]]],
	"zap": [.26, [["s", 280, 1500, 0, .32, 0], ["n", .7, .7, 0, .16, 0]]],
	"spark":
	[.36, [["s", 900, 190, 12, .45, 0], ["n", .6, .3, 16, .5, 0], ["s", 145, 48, 14, .7, 0]]],
	"shatter":
	[
		.42,
		[
			["n", .9, .6, 14, .55, 0],
			["s", 2400, 2100, 18, .14, 0],
			["s", 3150, 2800, 20, .1, .03],
			["s", 165, 55, 16, .6, 0]
		]
	],
	"hurt": [.32, [["s", 108, 36, 12, 1.1, 0], ["n", .22, .1, 20, .7, 0]]],
	"slam":
	[.6, [["s", 86, 24, 6, 1.3, 0], ["n", .16, .05, 8, 1.1, 0], ["s", 300, 120, 30, .3, 0]]],
	"growl": [.24, [["n", .1, .22, 0, .38, 0], ["s", 62, 104, 0, .3, 0]]],
	"die": [.62, [["s", 230, 38, 5, .6, 0], ["n", .3, .05, 6, .7, 0]]],
	"heal":
	[.55, [["s", 660, 660, 7, .32, 0], ["s", 990, 990, 7, .28, .09], ["s", 1320, 1320, 8, .2, .18]]],
	"guard":
	[.3, [["s", 330, 330, 14, .35, 0], ["s", 495, 495, 14, .28, 0], ["n", .3, .3, 30, .3, 0]]],
	"tick": [.09, [["s", 880, 880, 60, .22, 0]]],
	# A soft footfall: heard on every tile, so it stays under everything else.
	"step": [.11, [["n", .07, .025, 34, .13, 0], ["s", 74, 46, 42, .1, 0]]]
}
# Built once and shared: synthesis is too slow to repeat for every new game.
static var bank = {}

var combat_rng = RandomNumberGenerator.new()


func _ready():
	if not expedition:
		cells = Cells.new()
		add_child(cells)
		cells.cam.position = eye()
		spawn(0, Vector2i(4, 5), 150, -.67)
		spawn(1, Vector2i(4, 5), 60, 1.15)
		target = enemies[0]
		bell_light = cells.light_at(Vector3.ZERO, cells.AMBER, 1, 2.8)
		reveal()
		caller = enemies[1]
	var layer = CanvasLayer.new()
	add_child(layer)
	hud.g = self
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 8:
		var a = AudioStreamPlayer.new()
		add_child(a)
		audio.append(a)
	if bank.is_empty():
		build_sounds()


static func build_sounds():
	for freq in [92, 164, 280, 440, 660, 880]:
		var wave = AudioStreamWAV.new()
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		wave.mix_rate = 22050
		var bytes = PackedByteArray()
		bytes.resize(22050)
		for i in 11025:
			var t = i / 22050.
			var v = sin(TAU * freq * t) + .32 * sin(TAU * freq * 2.014 * t)
			if freq < 200:
				v += randf_range(-1, 1) * exp(-t * 10)
			bytes.encode_s16(i * 2, int(v * 5500 * exp(-t * (15 if freq < 400 else 8))))
		wave.data = bytes
		bank[freq] = wave
	for title in SOUNDS:
		bank[title] = synth(SOUNDS[title])


static func synth(recipe):
	var rate = 22050
	var count = int(recipe[0] * rate)
	var mix = PackedFloat32Array()
	mix.resize(count)
	for layer in recipe[1]:
		var from = int(layer[5] * rate)
		var span = float(count - from)
		var phase = 0.
		var low = 0.
		for n in range(from, count):
			var u = (n - from) / span
			var t = (n - from) / float(rate)
			var level = pow(sin(u * PI), 2.)
			if layer[3]:
				level = exp(-t * layer[3]) * minf(1., t * 600.)
			var v
			if layer[0] == "n":
				var open = lerpf(layer[1], layer[2], u)
				low += (randf_range(-1, 1) - low) * open
				v = low / sqrt(open)
			else:
				# Pitch moves fastest at the start, like a struck drum.
				phase += TAU * lerpf(layer[1], layer[2], 1. - (1. - u) * (1. - u)) / rate
				v = sin(phase)
			mix[n] += v * level * layer[4]
	var bytes = PackedByteArray()
	bytes.resize(count * 2)
	for n in count:
		var tail = minf(1., (count - n) / 300.)
		bytes.encode_s16(n * 2, int(tanh(mix[n] * 1.4) * 12000 * tail))
	var wave = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = rate
	wave.data = bytes
	return wave


# Named cues vary slightly in pitch so repeated blows never sound identical.
func sound(f, pitch = 1.):
	var a = audio[audio_i % audio.size()]
	audio_i += 1
	a.stream = bank[f]
	a.pitch_scale = pitch * (randf_range(.94, 1.06) if f is String else 1.)
	a.play()


func effect(kind, data, seconds):
	data.kind = kind
	data.t = 0.
	data.len = seconds
	fx.append(data)


# Run fn after a delay. Without staging it runs now, in the same order.
func after(delay, fn):
	if not staged or delay <= 0:
		fn.call()
		return
	var at = 0
	while at < beats.size() and beats[at][0] <= delay:
		at += 1
	beats.insert(at, [delay, fn])


func busy():
	return not beats.is_empty()


# A hit-stop holds every due beat so a second blow never lands inside the first.
func run_beats(dt):
	for b in beats:
		b[0] -= dt
	while beats and beats[0][0] <= 0 and freeze <= 0:
		beats.pop_front()[1].call()


# Freeze the action for a moment and shake the camera.
func jolt(stop, amount, punch = 0.):
	if staged:
		freeze = maxf(freeze, stop)
		shake = maxf(shake, amount)
		kick = punch if absf(punch) > absf(kick) else kick


# Hold the turn for a beat so the result can be read before play moves on.
func finish(i, delay):
	after(delay, pass_turn.bind(i))


func pass_turn(i):
	if engaged:
		spend(i)


func eye():
	return cells.world(tile) + Vector3.UP * 1.62 - cells.world(Cells.DIR[facing]) * .13


func reveal():
	seen[tile] = true
	for d in Cells.DIR:
		for n in range(1, 4):
			if not cells.walkable(tile + d * n):
				break
			seen[tile + d * n] = true


# A monster spawned onto an occupied tile joins the group already there.
func spawn(kind, p, life, _x = 0.):
	var sprite = cells.monster(kind, cells.world(p))
	bands += 1
	var band = bands
	for f in enemies:
		if f.hp > 0 and f.tile == p:
			band = f.band
	enemies.append(
		{
			"kind": kind,
			"tile": p,
			"hp": life,
			"max": life,
			"sprite": sprite,
			"pos": sprite.position,
			"wind": 0,
			"phase": false,
			"called": false,
			"dir": 2,
			"alert": false,
			"turns": 0,
			"hit": 0.,
			"jolt": 0.,
			"lunge": -1.,
			"reach": .26,
			"heavy": false,
			"death": 0.,
			"fell": sprite.position,
			"ghost": float(life),
			"step": 1.3,
			"awake": false,
			"guard": POISE[kind],
			"reel": false,
			"band": band,
			"post": p,
			"reward": -1,
			# Damage multiplier. Campaign levels raise it with their rating.
			"might": 1.
		}
	)


func tell(s):
	if engaged:
		log_event(s)
	message = s
	notice = 2.6


func can_see(e):
	if not e or e.hp <= 0:
		return false
	var d = e.tile - tile
	var along = int(Vector2(d).dot(Vector2(Cells.DIR[facing])))
	if along < 1 or along > 5:
		return false
	if abs(Vector2(d).dot(Vector2(Cells.DIR[(facing + 1) % 4]))) > along:
		return false
	for i in range(1, along * 4):
		if not cells.walkable(
			Vector2i(Vector2(tile).lerp(Vector2(e.tile), i / (4. * along)).round())
		):
			return false
	return true


func cycle():
	var choices = enemies.filter(valid)
	if choices.size():
		select_target(choices[(choices.find(target) + 1) % choices.size()])


func occupied(p):
	for e in enemies:
		if e.hp > 0 and e.tile == p:
			return true
	return false


func identity(i):
	return i


# Class of the hero in a slot. Any class can hold any slot, and a party may
# repeat one. The standalone encounter keeps one of each in slot order.
func cls(i):
	return identity(i)


# The Ranger fights with the Rogue's skill and two-turn cast.
func role(i):
	var k = cls(i)
	return 1 if k == 4 else k


# Action codes carry the slot in their low two bits: 0–3 weapon attack, 4–7
# class skill, 8–11 the reach of a two-turn cast. A skill code names one of
# 4 Guard, 5 Lunge or Pierce, 6 Frost, 7 Mend.
func skill_of(a):
	return 4 + role(a - 4) if a >= 4 and a < 8 else -1


# Guard and Mend help the party and need no target.
func support(a):
	return skill_of(a) in [4, 7]


func skill_name(i):
	return SKILLS[cls(i)]


# Portrait index for the hero in a slot.
func face(i):
	return identity(i)


func attributes(i):
	return [40, 40, 40, 40, 40, 40, 40]


func training(_i):
	return 0


func weapon(i):
	return WEAPONS[cls(i)][int(alternate[identity(i)])]


func max_energy():
	return 100. - fatigue * .4


func adjacent(e):
	return e.hp > 0 and e.tile - tile in Cells.DIR


func valid(e):
	return e and e.hp > 0 and can_see(e) and (not engaged or e.awake)


# The monster straight ahead. In a group, the front rank comes first.
func facing_target():
	var found = null
	for e in enemies:
		if adjacent(e) and e.tile == tile + Cells.DIR[facing]:
			if not rear(e):
				return e
			if not found:
				found = e
	return found


# True for a monster sheltering behind the front rank of its group.
func rear(e):
	if not BACK[e.kind] or e.hp <= 0:
		return false
	for f in enemies:
		if f.hp > 0 and not BACK[f.kind] and f.tile == e.tile:
			return true
	return false


# Living monsters on a tile, front rank first.
func group(p):
	var front = []
	var back = []
	for f in enemies:
		if f.hp > 0 and f.tile == p:
			if rear(f):
				back.append(f)
			else:
				front.append(f)
	return [front, back]


# Where a monster stands within its tile: x across, y away from the party.
# Crustguards are tall enough to hide a Wickling, so they take the left of the
# front rank and the rear rank lines up behind whatever is shorter.
func station(e):
	var ranks = group(e.tile)
	var front = ranks[0].filter(func(f): return f.kind != 2)
	var tall = front.size()
	front += ranks[0].filter(func(f): return f.kind == 2)
	var back = ranks[1]
	var behind = rear(e)
	var row = back if behind else front
	var n = 0
	for k in row.size():
		if is_same(row[k], e):
			n = k
	var screened = tall > 0 and not back.is_empty()
	var xs
	if not behind:
		if front.size() == 1:
			xs = [-.7 if screened else (-.55 if back.size() == 1 else 0.)]
		else:
			xs = [-.95, .6] if screened else [-.8, .8]
	elif tall > 0:
		if front.size() == 1:
			xs = [.95] if back.size() == 1 else [.5, 1.35]
		else:
			xs = [1.25] if back.size() == 1 else [.25, 1.25]
	elif back.size() == 1:
		xs = [1. if front.size() == 1 else 0.]
	else:
		xs = [-.7, .7]
	return Vector2(xs[mini(n, xs.size() - 1)], .9 if behind else 0.)


# Move a monster and the rest of its group to a neighbouring tile.
func march(e, p):
	var from = e.tile
	for f in enemies:
		if f.hp > 0 and f.band == e.band and f.tile == from:
			f.dir = Cells.DIR.find(p - from)
			f.tile = p
			f.pos.x = cells.world(p).x
			f.pos.z = cells.world(p).z


func select_target(e):
	if e and e.hp > 0:
		target = e
		if engaged and active_hero() >= 0:
			aims[active_hero()] = e
		if retarget >= 0 and not reach_error(cast_reach(retarget), e):
			channel[retarget].target = e
			retarget = -1


# Slot of the hero whose turn it is, or -1 during enemy turns and exploration.
func active_hero():
	return current.hero if current and current.has("hero") else -1


func choice():
	return engaged and not done and motion <= 0 and active_hero() >= 0 and not busy()


func ready_for(i):
	return choice() and active_hero() == i and hp[i] > 0


func available(i):
	return ready_for(i) and not channel.has(i)


# Party-wide moves (turning, fleeing) spend the active hero's action.
func has_turn():
	return choice()


func turn_error(i):
	if engaged and choice() and active_hero() != i:
		tell("%s’s turn" % HEROES[active_hero()])


func known(e):
	if not journal.has(e.kind):
		journal[e.kind] = {
			"kills": 0, "max": e.max, "skills": [], "traits": [], "drops": [], "zones": []
		}
	return journal[e.kind]


func record(e, field, value):
	var list = known(e)[field]
	if not list.has(value):
		list.append(value)


func log_event(s):
	history.append(s)
	if history.size() > 30:
		history.pop_front()


func zone():
	return "Bell chamber"


func observe(e):
	record(e, "zones", zone())


func reset_combat():
	engaged = false
	enemy_side = false
	queue.clear()
	turn_at = -1
	current = null
	had_turn.clear()
	acting = null
	acted = false
	spent.clear()
	guarding.clear()
	switched.clear()
	channel.clear()
	retarget = -1
	ally_pick = ""
	beats.clear()
	blow = ""
	held = []
	pressed = -1
	shield = 0
	surprise = 0
	marched.clear()
	aims.clear()
	hud.selected = -1
	for e in enemies:
		e.wind = 0
		e.guard = POISE[e.kind]
		e.reel = false


func line_clear(a, b):
	if a.x != b.x and a.y != b.y:
		return false
	while a != b:
		a += (b - a).sign()
		if not cells.walkable(a):
			return false
	return true


func detect():
	if engaged or grace > 0 or done:
		return
	var close = enemies.filter(adjacent)
	if close.is_empty():
		return
	reset_combat()
	engaged = true
	failures = 0
	var foe = close[0]
	var behind = foe.tile == tile - Cells.DIR[facing]
	var stealth = 0
	var alert = 0
	for i in 4:
		if hp[i] > 0:
			stealth += (attributes(i)[1] - (9 if weapon(i) in ["Axe", "Mace"] else 2))
			alert += attributes(i)[4]
	var edge = stealth / 4 - 37 + (18 if tile == foe.tile - Cells.DIR[foe.dir] else 0)
	edge -= 18 if foe.alert else 0
	var ambush = combat_rng.randi_range(-50, 50) + edge - (26 if behind else 0) + (alert / 4 - 40)
	surprise = 1 if ambush >= 44 else (-1 if ambush <= -44 else 0)
	for e in close:
		e.awake = true
		e.alert = true
		observe(e)
	alert_nearby()
	if not valid(target):
		target = facing_target()
	var entries = []
	for i in 4:
		entries.append({"hero": i})
	for e in enemies:
		if e.hp > 0 and e.awake:
			entries.append({"foe": e})
	for entry in entries:
		entry.init = initiative(entry)
	entries.sort_custom(func(a, b): return a.init > b.init)
	sound(280)
	arrange(entries)
	if engaged:
		opener = (
			"Ambush!   /   Enemies lose round 1"
			if surprise > 0
			else (
				"Ambushed!   /   Party loses round 1"
				if surprise < 0
				else "Contact   /   %s first" % entry_name(current)
			)
		)
		tell(opener)


func initiative(entry):
	var base = (
		QUICKNESS[entry.foe.kind] if entry.has("foe") else attributes(entry.hero)[1] / 4.
	)
	# The fraction only breaks ties.
	return base + combat_rng.randi_range(1, 10) + combat_rng.randf() * .1


func entry_name(entry):
	if not entry:
		return ""
	return HEROES[entry.hero] if entry.has("hero") else NAMES[entry.foe.kind]


# Start round one with a sorted initiative order. Tests use this to fix an order.
func arrange(entries):
	queue = entries
	turn_at = -1
	round_no = 1
	fallen_this_fight.clear()
	combat_log.begin(self, entries)
	spent.clear()
	had_turn.clear()
	next_turn()


func alert_nearby():
	for e in enemies:
		if e.hp <= 0:
			continue
		var dist = e.tile.distance_to(tile)
		if dist <= 2.1 or (dist <= 5 and line_clear(e.tile, tile)):
			e.awake = true
			e.alert = true


# Reinforcements roll initiative when they join. A newcomer that sorts ahead of
# the current turn waits for the next round.
func enlist():
	for e in enemies:
		if e.hp <= 0 or not e.awake:
			continue
		if queue.any(func(x): return x.has("foe") and is_same(x.foe, e)):
			continue
		combat_log.event(self, "join", e)
		var entry = {"foe": e}
		entry.init = initiative(entry)
		var at = 0
		while at < queue.size() and queue[at].init >= entry.init:
			at += 1
		queue.insert(at, entry)
		if at <= turn_at:
			turn_at += 1


func skips(entry):
	if entry.has("hero"):
		return hp[entry.hero] <= 0 or (round_no == 1 and surprise < 0)
	return entry.foe.hp <= 0 or (round_no == 1 and surprise > 0)


func new_round():
	round_no += 1
	surprise = 0
	spent.clear()
	queue = queue.filter(func(x): return x.has("hero") or x.foe.hp > 0)
	turn_at = -1
	alert_nearby()
	enlist()
	turn_at = 0


func next_turn():
	enemy_side = false
	acting = null
	current = null
	ally_pick = ""
	blow = ""
	held = []
	pressed = -1
	turn_clock = 0.
	hud.selected = -1
	if not engaged or done:
		return
	enlist()
	for _n in queue.size() * 2 + 2:
		turn_at += 1
		if turn_at >= queue.size():
			new_round()
		var entry = queue[turn_at]
		if skips(entry):
			continue
		current = entry
		if entry.has("foe"):
			begin_enemy(entry.foe)
			return
		begin_hero(entry.hero)
		if done or not engaged:
			return
		if hp[entry.hero] > 0:
			return
		current = null


func begin_hero(i):
	if had_turn.has(i):
		cooldown[i] = maxi(0, int(cooldown[i]) - 1)
		cast_cd[identity(i)] = maxi(0, cast_cd[identity(i)] - 1)
		var rate = (REGAIN + attributes(i)[2] * .0005) * (1. - fatigue * .005)
		energy[i] = minf(
			max_energy(), energy[i] + max_energy() * (rate + (REST if guarding.has(i) else 0.))
		)
	had_turn[i] = true
	# Defend and Guard last until this hero acts again.
	guarding.erase(i)
	switched.erase(i)
	if i == guardian:
		shield = 0
	tick_venom(i, 4.)
	aim(i)
	sound("tick")


# Point the party's target at something this hero can use. Their own earlier
# choice wins. Otherwise keep the current target unless they cannot reach it.
func aim(i):
	var own = aims.get(i)
	if valid(own):
		target = own
		return
	if valid(target) and not reach_error(i, target):
		return
	var ahead = facing_target()
	if ahead and not reach_error(i, ahead):
		target = ahead
		return
	for e in enemies:
		if valid(e) and not reach_error(i, e):
			target = e
			return
	if not valid(target):
		target = ahead


func begin_enemy(e):
	enemy_side = true
	acting = e
	acted = false
	wait = .36


func spend(i):
	spent[i] = true
	next_turn()


# Space: complete a pending cast, otherwise defend.
func end_turn():
	var i = active_hero()
	if not choice():
		return
	if channel.has(i):
		progress(i)
	else:
		defend(i)


func defend(i):
	turn_error(i)
	if available(i):
		combat_log.event(self, "action", HEROES[i], "", {"move": "Defend"})
		guarding[i] = true
		sound("guard")
		effect("card", {"hero": i, "text": "Defend", "hue": Color("61f4ef"), "small": true}, .8)
		finish(i, .24)


func move(step, turn):
	if motion > 0 or done:
		return
	if engaged:
		if not turn:
			return tell("Engaged   •   Flee to break contact")
		if not has_turn():
			return tell("Turning uses a hero’s action")
	var h = active_hero()
	start_pos = eye()
	start_angle = goal_angle
	if turn:
		facing = posmod(facing + turn, 4)
		goal_angle -= turn * PI / 2
	else:
		var dest = tile + Cells.DIR[(facing + step) % 4]
		if not cells.walkable(dest) or occupied(dest):
			return tell("Passage blocked")
		tile = dest
		sound("step")
		reveal()
	motion = .23
	if engaged:
		combat_log.event(self, "action", HEROES[h], "", {"move": "Turn"})
		spend(h)
	else:
		detect()


func swap(a, b):
	if a == b:
		return
	var i = order[a]
	var j = order[b]
	var h = active_hero()
	if engaged:
		# The active hero trades places with a partner, who keeps their own turn.
		if not available(h) or h not in [i, j]:
			return tell("Swap the active hero with a partner")
		var partner = j if h == i else i
		if hp[partner] <= 0 or channel.has(partner) or min(energy[i], energy[j]) < 10:
			return tell("Swap needs a ready partner and 10 stamina each")
		combat_log.event(self, "action", HEROES[h], HEROES[partner], {"move": "Swap"})
		energy[i] -= 10
		energy[j] -= 10
	order[a] = j
	order[b] = i
	sound(280)
	if engaged:
		finish(h, .22)


func switch_set(i):
	if hp[i] <= 0:
		return
	if engaged and (not ready_for(i) or switched.has(i) or channel.has(i)):
		return tell("Switch free once on this hero’s turn • finish channeling first")
	var id = identity(i)
	alternate[id] = not alternate[id]
	switched[i] = true
	combat_log.event(self, "switch", HEROES[i], "", {"weapon": weapon(i)})
	sound(280)
	tell(HEROES[i] + "   /   " + weapon(i))


func escape_path():
	# Prefer a clear retreat behind the party. Never cross a monster or wall.
	var path = []
	var p = tile
	for n in 3:
		for offset in [2, 1, 3, 0]:
			var dest = p + Cells.DIR[(facing + offset) % 4]
			if dest != tile and not path.has(dest) and cells.walkable(dest) and not occupied(dest):
				path.append(dest)
				p = dest
				break
		if path.size() <= n:
			break
	return path


func odds():
	if escape_path().is_empty():
		return 0
	var score = 28 + failures * 17 - int(fatigue * .3)
	for i in 4:
		score += (
			int(attributes(i)[1] / 4.) - (12 if hp[i] <= 0 else (5 if hp[i] < HP[i] * .4 else 0))
		)
	for e in enemies.filter(adjacent):
		score -= [2, 0, 6, 34, 30, 25, 14, 22, 36][e.kind]
	return clampi(score, 5, 100)


func flee(use_smoke = false):
	var h = active_hero()
	if not has_turn():
		return tell("Flee on a hero’s turn")
	var chance = odds()
	if not chance:
		return tell("Surrounded   •   Clear an exit first")
	if use_smoke:
		if smoke <= 0:
			return tell("No smoke left")
		smoke -= 1
	elif combat_rng.randi_range(1, 100) > chance:
		combat_log.event(self, "action", HEROES[h], "", {"move": "Failed escape"})
		failures += 1
		tell("Escape failed   •   Next attempt %d%%" % odds())
		sound("whiff")
		finish(h, .3)
		return
	var path = escape_path()
	combat_log.event(self, "action", HEROES[h], "", {"move": "Smoke" if use_smoke else "Flee"})
	combat_log.finish(self, "escape")
	reset_combat()
	grace = 3.
	for p in path:
		tile = p
		reveal()
		on_retreat_step(p)
	start_pos = null
	cells.cam.position = eye()
	cells.cam.rotation.y = goal_angle
	tell("Escaped   •   3 seconds to regroup")
	sound(660)


func on_retreat_step(_p):
	pass


func attack_type(a):
	if support(a):
		return "Support"
	if skill_of(a) == 6:
		return "Spell"
	if a >= 8 and role(a - 8):
		# Volley flies and Flare burns wherever the caster can see.
		return "Ranged" if role(a - 8) == 1 else "Spell"
	match weapon(a % 4):
		"Bow", "Sling":
			return "Ranged"
		"Bolt", "Smite":
			return "Spell"
	return "Melee"


func reach_error(a, e):
	if support(a):
		return ""
	if not valid(e):
		return "Face a living target"
	if attack_type(a) == "Melee":
		if order.find(a % 4) > 1:
			return "Rear row   •   Switch to a ranged set"
		if e.tile != tile + Cells.DIR[facing]:
			return "Melee needs a foe directly ahead"
		if rear(e):
			return "The front rank protects this one   •   Use a ranged attack"
	return ""


func dual(i):
	return weapon(i) in ["Knives", "Daggers"]


func cost(a):
	if a >= 4:
		return SKILL_COST[role(a - 4)]
	return COST[cls(a)][int(alternate[identity(a)])] * (2 if dual(a) else 1)


func pay(i, amount, magic):
	if magic:
		mana[i] -= amount
	else:
		energy[i] = maxf(0, energy[i] - amount)


func wounded():
	var h = -1
	for i in 4:
		if hp[i] > 0 and hp[i] < HP[i] and (h < 0 or hp[i] * HP[h] < hp[h] * HP[i]):
			h = i
	return h


func act(a, e = null, ally = -1):
	var i = a % 4
	var s = skill_of(a)
	if s == 7 and ally < 0 and ally_pick == "mend":
		ally_pick = ""
		return tell("Mend cancelled")
	if not engaged:
		return tell("Make contact to attack")
	turn_error(i)
	if not ready_for(i):
		return
	if channel.has(i):
		return progress(i)
	var reason = reach_error(a, e)
	if reason:
		return tell(reason)
	if a >= 4 and cooldown[i] > 0:
		return tell("Skill recovering")
	if s == 7 and wounded() < 0:
		return tell("No wounds to mend")
	var magic = s >= 6
	var low = (mana[i] if magic else energy[i]) < cost(a)
	if low and a >= 4:
		return tell("Insufficient " + ("mana" if magic else "stamina"))
	if s == 7:
		if ally < 0:
			ally_pick = "mend"
			return tell("Mend   •   Choose an ally")
		if ally_error(ally, true):
			return tell(ally_error(ally, true))
	var recipient = HEROES[ally] if s == 7 else ("" if s == 4 else e)
	combat_log.event(self, "action", HEROES[i], recipient, {
		"move": weapon(i) if a < 4 else skill_name(i), "exhausted": low
	})
	pay(i, cost(a), magic)
	if a >= 4:
		cooldown[i] = RECOVERY[role(i)]
	if expedition:
		practice(i, e, a)
	var lead = .1
	match s:
		4:
			shield = 1
			guardian = i
			tell(HEROES[i] + " guards the party")
			sound("guard")
			effect("card", {"hero": i, "text": "Guard", "hue": Color("61f4ef"), "small": true}, .8)
		7:
			heal(35, ally, "Mend", i)
		_:
			var damage = base_damage(a)
			var at = e.sprite.position
			lead = swing(i, at, look(a))
			after(lead, land.bind(i, e, damage, low, false, a))
			if a < 4 and dual(i):
				after(.16, second.bind(i, e, at, look(a)))
				lead += .16
				after(lead, land.bind(i, e, damage, low, true, a))
	finish(i, lead + .32)


func base_damage(a):
	var i = a % 4
	# Training and gear count half on a weapon attack and in full on a skill.
	var damage = (
		POWER[cls(i)][int(alternate[identity(i)])] + (attack_bonus(i) + 1) / 2
		if a < 4
		else SKILL_POWER[role(i)] + attack_bonus(i)
	)
	return maxi(1, ceili(damage * (1. - wear * .002)))


# A two-turn ability gets twice what training and gear add to a skill.
func cast_damage(i):
	return maxi(1, ceili((CAST_POWER[role(i)] + 2 * attack_bonus(i)) * (1. - wear * .002)))


func cast_cost(i):
	return CAST_COST[role(i)]


func look(a):
	if skill_of(a) == 6:
		return "Frost"
	if skill_of(a) == 5 and attack_type(a) == "Melee":
		return "Lunge"
	return weapon(a % 4)


# The off-hand follows only if the first strike left something standing.
func second(i, e, at, style):
	if e.hp > 0:
		swing(i, at, style, true)


# Start an attack animation. Returns the seconds until it connects.
func swing(i, at, style, flip = false):
	var spec = LOOKS[style]
	blow = style
	effect(
		"swing",
		{"look": spec[0], "pos": at, "w": spec[1], "flip": flip, "hero": i},
		spec[1] + .24
	)
	sound(spec[2])
	return spec[1]


# The attack connects. Rolling here keeps the result on the frame of impact.
func land(i, e, damage, low, offhand, a):
	if offhand and e.hp <= 0:
		return
	hit_roll(i, e, damage, low, offhand, a)


func knows(e):
	return journal.get(e.kind, {}).get("traits", []).has(TRAITS[e.kind])


# Type matchups. With sure off, only traits the bestiary already lists apply.
func versus(e, damage, spell, sure = true):
	if spell and e.kind == 2 and (sure or knows(e)):
		return ceili(damage * 1.4)
	return damage


func armored(e, damage, sure = true):
	if e.kind not in [3, 7] or e.reel or not (sure or knows(e)):
		return damage
	return ceili(damage * .6)


# Every hit lands within 15% of its listed damage.
func vary(damage):
	return maxi(1, roundi(damage * combat_rng.randf_range(.85, 1.15)))


# Guard an action breaks on a clean hit.
func breaks(a):
	if skill_of(a) == 5:
		return BREAK.Lunge
	if skill_of(a) == 6:
		return BREAK.Frost
	return BREAK.get(weapon(a % 4), 1)


# Lowest and highest damage of a clean main-hand hit, from what the party has
# learned so far. A staggered target takes every hit as a critical.
func estimate(a, e):
	var i = a % 4
	var damage = base_damage(a)
	if a < 4 and energy[i] < cost(a):
		damage = ceili(damage * .45)
	var spell = skill_of(a) == 6 or attack_type(a) == "Spell"
	var span = []
	for f in [.85, 1.15]:
		var d = armored(e, versus(e, maxi(1, roundi(damage * f)), spell, false), false)
		span.append(d * 2 if e.reel else d)
	return span


func cast_estimate(i, e):
	var span = []
	for f in [.85, 1.15]:
		var d = maxi(1, roundi(cast_damage(i) * f))
		if role(i) == 2 and e.kind == 1 and knows(e):
			d = ceili(d * .5)
		d = armored(e, d, false)
		span.append(d * 2 if e.reel else d)
	return span


# Heal the chosen ally. A missing or fallen choice falls back to the most wounded.
func heal(amount, h, title, by):
	if h < 0 or hp[h] <= 0:
		h = wounded()
	if h >= 0:
		var before = hp[h]
		hp[h] = mini(HP[h], hp[h] + amount)
		combat_log.event(self, "heal", HEROES[by], HEROES[h], {"move": title, "hp": hp[h] - before})
		effect(
			"card",
			{"hero": h, "text": "+%d" % (hp[h] - before), "hue": Color.GREEN_YELLOW, "glow": true},
			1.
		)
		tell(title + "   •   " + HEROES[h])
	sound("heal")


func ally_error(h, instant):
	if h < 0 or h > 3 or hp[h] <= 0:
		return "Healing cannot revive the fallen"
	if instant and hp[h] >= HP[h]:
		return HEROES[h] + " is unhurt"
	return ""


# Resolve the pending ally choice for Mend or Grace.
func pick_ally(h):
	var kind = ally_pick
	if not kind or not ready_for(active_hero()):
		return
	var reason = ally_error(h, kind == "mend")
	if reason:
		return tell(reason)
	ally_pick = ""
	var i = active_hero()
	if kind == "mend":
		act(i + 4, null, h)
	elif channel.has(i):
		channel[i].ally = h
		progress(i)
	else:
		start_cast(i, h)


# Attacks land unless the attacker is exhausted or striking with the off hand.
func hit_roll(i, e, damage, low, offhand, a):
	var accuracy = 100
	if low:
		accuracy -= 35
		damage = ceili(damage * .45)
	if offhand:
		accuracy -= maxi(0, 24 - training(i))
		damage = ceili(damage * minf(.95, .52 + training(i) * .02))
	if accuracy < 100 and combat_rng.randi_range(1, 100) > accuracy:
		combat_log.event(self, "miss", HEROES[i], e, {"offhand": offhand})
		tell(HEROES[i] + "   •   Miss")
		tally += 1
		effect("num", {"pos": e.sprite.position, "text": "Miss", "side": tally % 2 * 2 - 1}, .8)
		sound("whiff")
		return
	damage = vary(damage)
	var crit = e.reel or combat_rng.randi_range(1, 100) <= 10
	var changed = versus(e, damage, skill_of(a) == 6 or attack_type(a) == "Spell")
	var mark = ""
	if changed != damage:
		mark = "Weak"
		record(e, "traits", TRAITS[e.kind])
	damage_enemy(e, changed, i, attack_type(a), false, crit, mark, offhand, skill_name(i) if a >= 4 else weapon(i))
	# An exhausted swing has no force behind it.
	if not low:
		chip(e, 1 if offhand else breaks(a))


# Wear down a monster's guard. At zero it staggers: it drops any wind-up, loses
# its next turn, and every hit until it recovers is a critical.
func chip(e, amount):
	if e.hp <= 0 or e.reel or amount <= 0 or not engaged:
		return
	if e.kind == 0:
		record(e, "traits", TRAITS[0])
	var hero = active_hero()
	combat_log.event(self, "guard", HEROES[hero] if hero >= 0 else e, e, {
		"removed": mini(amount, e.guard), "before": e.guard
	})
	e.guard = maxi(0, e.guard - amount)
	if e.guard > 0:
		return
	combat_log.event(self, "stagger", e, "", {"interrupted": bool(e.wind)})
	e.reel = true
	if e.wind:
		e.wind = 0
		e.called = true
	tell(NAMES[e.kind] + " staggers")
	effect("num", {"pos": e.sprite.position, "text": "Staggered", "side": 0, "loud": true}, 1.3)
	sound("clang", .8)
	sound("shatter", .7)
	jolt(.11, .045, .9)


func damage_enemy(e, damage, i, kind, area = false, crit = false, mark = "", offhand = false, move_name = ""):
	if e.kind in [3, 7] and not e.reel:
		mark = "Armored"
		damage = armored(e, damage)
		record(e, "traits", TRAITS[e.kind])
	# A staggered monster cannot protect itself.
	crit = crit or e.reel
	if crit:
		damage *= 2
	var lost = mini(e.hp, damage)
	if not move_name:
		move_name = blow if blow else kind
	combat_log.event(self, "hit", HEROES[i], e, {
		"move": move_name, "damage": damage, "hp": lost, "before": e.hp,
		"critical": crit, "staggered": e.reel, "offhand": offhand, "modifier": mark
	})
	log_event("%s   •   %s   •   %s −%d HP%s" % [
		HEROES[i], move_name, NAMES[e.kind], lost, " (critical)" if crit else ""
	])
	e.hp = maxi(0, e.hp - damage)
	var dead = e.hp <= 0
	var spec = LOOKS.get(blow, LOOKS.Axe)
	# Heavier blows shake harder, pop bigger numbers and hold the frame longer.
	var power = clampf(damage / 40., .3, 1.8) * (1.3 if crit else 1.)
	var at = e.sprite.position
	e.hit = .34
	e.jolt = power
	tally += 1
	effect("burst", {"look": spec[0], "pos": at, "power": power, "crit": crit}, .42)
	effect(
		"num",
		{
			"pos": at,
			"text": str(damage),
			"mark": mark,
			"crit": crit,
			"power": power,
			"hero": i,
			"type": kind,
			"side": tally % 2 * 2 - 1
		},
		1.05
	)
	sound(spec[3])
	if crit:
		sound("crit")
	jolt(.035 + .045 * power + (.08 if dead else 0.), .014 + .03 * power, .5 * power)
	if dead:
		e.death = .6
		e.fell = at
		sound("die")
		effect("burst", {"look": "death", "pos": at, "power": 1.2, "crit": false}, .75)
		known(e).kills += 1
		if expedition:
			on_kill(e)
			if e.reward >= 0:
				record(e, "drops", DROPS[e.kind])
		if target == e:
			target = null
			cycle()
		if not area and not enemies.any(adjacent):
			victory()


func victory():
	# A final volley can also wipe the party with its splash.
	if hp.max() <= 0:
		return
	for i in channel.keys():
		if role(i) == 3:
			heal(60, channel[i].ally, "Grace", i)
			charges[i] -= 1
		elif role(i) < 2:
			energy[i] = minf(max_energy(), energy[i] + channel[i].cost)
		else:
			mana[i] += channel[i].cost
	# Resolve pending heals first. Only heroes lost in this encounter get back up.
	var recovered = []
	for i in fallen_this_fight:
		if hp[i] == 0:
			hp[i] = 1
			venom[i] = 0.
			recovered.append(HEROES[i])
			combat_log.event(self, "revive", HEROES[i], "", {"hp": 1})
	combat_log.finish(self, "victory")
	reset_combat()
	cooldown.fill(0)
	cast_cd.fill(0)
	# Everyone catches their breath: the next fight starts on full bars.
	energy.fill(max_energy())
	mana.fill(100.)
	cleared = cleared or (not expedition and not enemies.any(func(e): return e.hp > 0))
	sound(880)
	if recovered:
		var result = "Victory   •   " + ", ".join(recovered) + "   •   1 HP"
		if expedition:
			result += "   •   Injured"
		log_event(result)
		tell(result)
	else:
		tell("Victory   •   Exploration resumes" if expedition else "Chamber secured")


func cast_name(i):
	return ["Crush", "Volley", "Flare", "Grace"][role(i)]


# The action code whose reach a cast uses. Crush lands with the weapon in hand.
# Volley and Flare go wherever the caster can see, including a rear rank.
func cast_reach(i):
	return 8 + i


func start_cast(i, ally = -1):
	if channel.has(i):
		return cancel_cast(i)
	var healer = role(i) == 3
	var magic = role(i) >= 2
	if healer and ally < 0 and ally_pick == "grace":
		ally_pick = ""
		return tell("Grace cancelled")
	turn_error(i)
	if not available(i):
		return
	var amount = cast_cost(i)
	if (
		(magic and not charges[i])
		or (mana[i] if magic else energy[i]) < amount
		or cast_cd[identity(i)] > 0
	):
		return tell("Need resources, a charge and a ready skill")
	if not healer and reach_error(cast_reach(i), target):
		return tell("Face a target within reach")
	if healer:
		if ally < 0:
			ally_pick = "grace"
			return tell("Grace   •   Choose an ally")
		if ally_error(ally, false):
			return tell(ally_error(ally, false))
	channel[i] = {
		"target": target, "cost": amount, "tile": target.tile if target else tile, "ally": ally
	}
	combat_log.event(self, "action", HEROES[i], "", {"move": "Prepare " + cast_name(i)})
	pay(i, amount, magic)
	if expedition:
		practice(i, target, i + 4 if healer else i)
	var hue = Color("debaff")
	effect("card", {"hero": i, "text": cast_name(i) + "…", "hue": hue, "small": true}, .9)
	sound("zap", .6)
	finish(i, .3)


func cancel_cast(i):
	if ready_for(i) and channel.has(i):
		# Backing out is a sacrifice: half the cost comes back, the turn does not.
		var back = channel[i].cost / 2
		combat_log.event(self, "cancel", HEROES[i], "", {"move": cast_name(i), "refund": back})
		var magic = role(i) >= 2
		if magic:
			mana[i] = minf(100., mana[i] + back)
		else:
			energy[i] = minf(max_energy(), energy[i] + back)
		var title = cast_name(i)
		channel.erase(i)
		retarget = -1
		ally_pick = ""
		tell("%s cancelled   •   +%d %s   •   Turn spent" % [title, back, "mana" if magic else "stamina"])
		sound("whiff")
		finish(i, .3)


# The barrage stays on its original tile even if the chosen enemy dies.
func blast_area(center):
	var area = [center]
	for d in Cells.DIR:
		if cells.walkable(center + d):
			area.append(center + d)
	return area


# Full force on one monster. The rest of its group and the tiles around it take
# the splash.
func volley(center, aimed, by):
	var area = blast_area(center)
	if area.has(tile):
		for i in 4:
			if hp[i] > 0:
				combat_log.event(self, "hurt", HEROES[by], HEROES[i], {"move": "Volley", "hp": mini(5, hp[i])})
				wound(i, 5)
		tell("Volley splash   •   Party −5 HP")
		sound("hurt")
		jolt(.05, .03, -.5)
		thud = 6.
	var main = aimed if aimed and aimed.hp > 0 and aimed.tile == center else null
	if not main:
		var ranks = group(center)
		main = (ranks[0] + ranks[1] + [null])[0]
	var power = vary(cast_damage(by))
	for foe in enemies:
		if foe.hp > 0 and area.has(foe.tile):
			var direct = is_same(foe, main)
			damage_enemy(foe, power if direct else ceili(power * .52), by, "Ranged", true)
			chip(foe, BREAK.Volley if direct else 1)
	if not done and not enemies.any(adjacent):
		victory()


func progress(i):
	if not ready_for(i) or not channel.has(i):
		return
	var e = channel[i].target
	var center = channel[i].tile
	var ally = channel[i].ally
	var r = role(i)
	if r in [0, 2] and reach_error(cast_reach(i), e):
		retarget = i
		return tell("Choose a new target or cancel")
	if r == 3 and hp[ally] <= 0:
		ally_pick = "grace"
		return tell("Grace target fell   •   Choose another ally or cancel")
	combat_log.event(self, "action", HEROES[i], HEROES[ally] if r == 3 else e, {"move": cast_name(i)})
	channel.erase(i)
	retarget = -1
	if r >= 2:
		charges[i] -= 1
	cast_cd[identity(i)] = 3
	var lead = .1
	if r == 3:
		heal(60, ally, "Grace", i)
	else:
		# The barrage has no single target, so it falls on the tile itself.
		var at = cells.world(center) + Vector3.UP * 1.2 if r == 1 else e.sprite.position
		lead = swing(i, at, cast_name(i))
		after(lead, release.bind(i, e, center))
	finish(i, lead + .4)


func release(i, e, center):
	if role(i) == 1:
		volley(center, e, i)
		return
	var damage = vary(cast_damage(i))
	var mark = ""
	if role(i) == 2 and e.kind == 1:
		record(e, "traits", TRAITS[1])
		damage = ceili(damage * .5)
		mark = "Resist"
	damage_enemy(e, damage, i, attack_type(i) if role(i) == 0 else "Spell", false, false, mark)
	chip(e, BREAK[cast_name(i)])


# Step the monster's group one tile along the shortest path to the party.
func pursue(e):
	var frontier = [e.tile]
	var first = {e.tile: e.tile}
	while not frontier.is_empty():
		var p = frontier.pop_front()
		for d in Cells.DIR:
			var n = p + d
			if first.has(n) or not cells.walkable(n) or occupied(n):
				continue
			first[n] = n if p == e.tile else first[p]
			if n == tile:
				march(e, first[n])
				return
			frontier.append(n)


# The monster rears back and lunges. Damage lands when the lunge connects.
func strike(e, heavy = false):
	e.lunge = 0.
	e.reach = .42 if heavy else .26
	e.heavy = heavy
	sound("growl", .75 if heavy else 1.1)
	after(e.reach, arrive.bind(e, heavy))


func arrive(e, heavy):
	impact(e, heavy)
	# A heavy swing leaves the monster off balance.
	if heavy:
		chip(e, 4)


func impact(e, heavy):
	var dir = posmod(Cells.DIR.find(e.tile - tile) - facing, 4)
	var slots = [[0, 1], [1, 3], [2, 3], [0, 2]][dir]
	# From the rear rank a monster throws over its own line and can pick anyone.
	if rear(e):
		slots = [0, 1, 2, 3]
	var choices = []
	for s in slots:
		if hp[order[s]] > 0:
			choices.append(order[s])
	if choices.is_empty():
		choices = order.filter(func(i): return hp[i] > 0)
	if choices.is_empty():
		return
	var who = choices[combat_rng.randi_range(0, choices.size() - 1)]
	if e.kind == 2:
		for j in choices:
			if hp[j] < hp[who]:
				who = j
	var victims = choices if heavy else [who]
	var covered = shield and hp[guardian] > 0
	if covered:
		victims = [guardian]
	var worst = 0
	var blocked = false
	for h in victims:
		var power = roundi((SWEEP if heavy else BITE[e.kind]) * e.might)
		if e.kind == 6 and not enemies.any(func(f): return f.kind == 6 and f.hp > 0 and not is_same(e, f)):
			power += 13
			record(e, "traits", TRAITS[6])
		var damage = vary(power + (6 if dir else 0))
		# Only a defending hero can slip a blow.
		var accuracy = 100
		if guarding.has(h):
			accuracy -= 12
			damage = maxi(1, ceili(damage * .65) - 3)
			if combat_rng.randi_range(1, 100) <= 18:
				damage = ceili(damage * .35)
		if accuracy < 100 and combat_rng.randi_range(1, 100) > accuracy:
			combat_log.event(self, "miss", e, HEROES[h])
			tell(HEROES[h] + " evaded")
			effect("card", {"hero": h, "text": "Evade", "hue": Color("fff0ca"), "small": true}, .8)
			continue
		var critical = combat_rng.randi_range(1, 100) <= 5
		if critical:
			damage = ceili(damage * 1.5)
		if covered:
			damage = ceili(damage * .4)
		if weapon(h) == "Axe":
			damage -= 2
		if e.kind == 2:
			venom[h] = 12.
		if heavy and channel.has(h) and combat_rng.randi_range(1, 100) > attributes(h)[2]:
			disable_cast(h, "Stun")
			record(e, "skills", "Stunning blow")
		damage = reduce_damage(h, maxi(1, damage))
		blocked = blocked or guarding.has(h) or (covered and h == guardian)
		worst = maxi(worst, damage)
		combat_log.event(self, "hurt", e, HEROES[h], {
			"move": "Sweep" if heavy else ("Venom bite" if e.kind == 2 else ("Knell" if rear(e) else "Strike")),
			"hp": mini(damage, hp[h]),
			"before": hp[h], "damage": damage, "critical": critical,
			"defending": guarding.has(h), "intercepted": covered and h == guardian
		})
		wound(h, damage)
		tell("%s  •  %s −%d" % [NAMES[e.kind], HEROES[h], damage])
	if not worst:
		sound("whiff")
		return
	sound("slam" if heavy else "hurt")
	if blocked:
		sound("clang")
	# A blow from outside the view shows where it came from.
	if dir:
		effect("side", {"dir": dir, "heavy": heavy}, 1.1)
	jolt(.13 if heavy else .07, (.03 + worst / 320.) * (1.5 if heavy else 1.), -.8)
	thud = minf(16., 4. + worst * .3) * (1.4 if heavy else 1.)


func disable_cast(i, effect):
	# The roll for landing a disabling effect has already succeeded.
	if not channel.has(i) or (effect == "Silence" and role(i) < 2):
		return
	combat_log.event(self, "interrupt", HEROES[i], "", {"reason": effect})
	channel.erase(i)
	if retarget == i:
		retarget = -1
	tell(HEROES[i] + "   •   " + effect + " cancelled channeling")


func wound(i, amount, hue = Color("ff6b5e")):
	if hp[i] <= 0:
		return
	hp[i] = maxi(0, hp[i] - amount)
	hurt[i] = .35
	flash = maxf(flash, clampf(.12 + amount / 110., .16, .42))
	effect("card", {"hero": i, "text": "−%d" % amount, "hue": hue}, .95)
	if hp[i] == 0:
		if engaged:
			fallen_this_fight.append(i)
			combat_log.event(self, "fall", HEROES[i])
		disable_cast(i, "Fallen")
		fallen(i)
	if hp.max() == 0:
		done = "Party fallen"


func tick_venom(h, dt):
	if venom[h] > 0 and hp[h] > 0:
		var old = ceil(venom[h] / 4.)
		venom[h] = maxf(0, venom[h] - dt)
		if ceil(venom[h] / 4.) < old:
			combat_log.event(self, "hurt", "Venom", HEROES[h], {"hp": mini(2, hp[h])})
			wound(h, 2, Color.GREEN_YELLOW)


func summon(e):
	combat_log.event(self, "summon", e)
	record(e, "skills", "Call Skitters")
	# A Wickling calls guards into the empty rank in front of it. The Gaoler's
	# come out of the dark around the party.
	var spots = [e.tile, e.tile] if e.kind == 1 else summon_tiles()
	if e.kind == 1:
		# Only as many as the front rank has room for.
		var guards = group(e.tile)[0].filter(func(f): return not BACK[f.kind])
		spots = spots.slice(0, maxi(0, 2 - guards.size()))
	for p in spots:
		if e.kind == 1 or (cells.walkable(p) and p != tile and not occupied(p)):
			spawn(2, p, 40)
			enemies.back().might = e.might
			enemies.back().awake = true
			enemies.back().alert = true
	sound(880)
	tell("Skitters answer the call")


func enemy_action(e):
	combat_log.event(self, "enemy_turn", e, "", {"staggered": e.reel, "winding_up": bool(e.wind)})
	if e.reel:
		# A staggered monster spends its turn finding its feet.
		e.reel = false
		e.guard = POISE[e.kind]
		tell(NAMES[e.kind] + " recovers")
		effect("num", {"pos": e.sprite.position, "text": "Recovers", "side": 0}, 1.)
		sound("guard", .7)
		return
	if not adjacent(e):
		# A group advances together, once a round.
		if marched.get(e.band, 0) != round_no:
			marched[e.band] = round_no
			pursue(e)
		if adjacent(e):
			observe(e)
		return
	observe(e)
	e.turns += 1
	if e.kind == 8 and not e.phase and e.hp <= e.max / 2:
		e.phase = true
		e.wind = 0
		record(e, "traits", TRAITS[8])
		summon(e)
		tell("The bell cracks   •   Skitters in the side aisles!")
		return
	if e.kind == 5 and not e.called:
		if e.wind:
			e.wind = 0
			e.called = true
			record(e, "traits", TRAITS[5])
			summon(e)
		else:
			e.wind = 1
			combat_log.event(self, "prepare", e, "", {"move": "Flanking call"})
			tell("Pipes rattle on both sides   •   Break the call!")
		return
	if e.kind == 4 and not e.called:
		if e.wind:
			e.wind = 0
			e.called = true
			summon(e)
			return
		if not e.phase or e.turns % 2 == 1:
			e.phase = true
			e.wind = 1
			combat_log.event(self, "prepare", e, "", {"move": "Second beacon"})
			record(e, "traits", TRAITS[4])
			record(e, "skills", "Light beacon")
			tell("One beacon lit   •   Break guard before the second!")
			sound(880)
			return
	if e.wind:
		e.wind = 0
		if e.kind == 1:
			e.called = true
			summon(e)
		else:
			record(e, "skills", "Hammer sweep")
			strike(e, true)
		return
	if e.kind == 3 and not e.phase and e.hp <= e.max * .55:
		e.phase = true
		summon(e)
		return
	# A Wickling rings for help only when nothing stands in front of it.
	var alone = e.kind == 1 and not e.called and not rear(e)
	if alone or (e.kind in [3, 7, 8] and e.turns % 2 == 1):
		e.wind = 1
		combat_log.event(self, "prepare", e, "", {"move": "Call Skitters" if alone else "Sweep"})
		sound(880 if e.kind == 1 else 164)
		tell("Bell tilts   •   Front row sweep incoming" if e.kind == 8 else NAMES[e.kind] + " is preparing an ability")
		return
	if e.kind in [0, 1]:
		for i in channel.keys():
			if hp[i] > 0 and not shield and (e.kind == 1 or order.find(i) < 2):
				var effect = "Silence" if e.kind == 1 else "Stun"
				if effect == "Silence" and role(i) < 2:
					continue
				record(e, "skills", effect)
				if (
					combat_rng.randi_range(1, 100)
					<= clampi(65 - int(attributes(i)[4] * .6), 10, 90)
				):
					disable_cast(i, effect)
				else:
					tell(HEROES[i] + " resisted disruption")
				return
	record(e, "skills", "Venom bite" if e.kind == 2 else ("Knell" if rear(e) else "Strike"))
	strike(e)


# Each monster acts alone on its own initiative.
func run_enemies(dt):
	if motion > 0 or busy():
		return
	wait -= dt * speed
	if wait > 0:
		return
	if not acted:
		acted = true
		enemy_action(acting)
		wait = .45
		return
	next_turn()


func roam(dt):
	grace = maxf(0, grace - dt)
	detect()
	if engaged or grace > 0:
		return
	var led = {}
	for e in enemies:
		# The first living member leads its group.
		if e.hp <= 0 or led.has(e.band):
			continue
		led[e.band] = true
		# Hold the junction and belfry until the party enters the chamber.
		if e.kind in [5, 8] and not e.alert:
			continue
		e.step -= dt
		if e.step > 0:
			continue
		var mates = enemies.filter(func(f): return f.hp > 0 and f.band == e.band)
		e.step = 1.55 if mates.any(func(f): return f.kind != 2) else 1.18
		var dist = e.tile.distance_to(tile)
		if e.awake or dist <= 2.1 or (dist <= 6 and line_clear(e.tile, tile)):
			for f in mates:
				f.alert = true
				f.awake = true
			pursue(e)
		elif mates.size() > 1 and not mates.any(func(f): return BACK[f.kind]):
			# Lone sentries and groups with a bell bearer hold their post. The
			# rest patrol the halls around theirs and never wander off to
			# find the party.
			for d in [e.dir, (e.dir + 1) % 4, (e.dir + 3) % 4, (e.dir + 2) % 4]:
				var p = e.tile + Cells.DIR[d]
				var away = absi(p.x - e.post.x) + absi(p.y - e.post.y)
				if cells.walkable(p) and not occupied(p) and p != tile and away <= PATROL:
					march(e, p)
					break
		detect()
		if engaged:
			return


func tick(dt):
	pulse += dt
	rumble(dt)
	# Hit-stop: the world holds still for a few frames while the camera shakes.
	if freeze > 0:
		freeze -= dt
		return
	time += dt
	turn_clock += dt
	motion = max(0, motion - dt)
	if start_pos != null:
		var u = smoothstep(0., 1., 1. - motion / .23)
		cells.cam.position = start_pos.lerp(eye(), u) + Vector3.UP * sin(u * PI) * .045
		cells.cam.rotation.y = lerpf(start_angle, goal_angle, u)
	cells.animate(dt)
	if cells.tide_bells:
		cells.bell_warning(enemies.any(func(e): return e.kind == 8 and e.wind and e.hp > 0))
	notice -= dt
	flash -= dt
	for f in fx:
		f.t += dt
	fx = fx.filter(func(f): return f.t < f.len)
	for i in 4:
		hurt[i] -= dt
		# The pale trail on a health bar drains a moment after the hit.
		if ghost[i] < hp[i]:
			ghost[i] = hp[i]
		elif hurt[i] < .1:
			ghost[i] = maxf(hp[i], ghost[i] - dt * HP[i] * .8)
		if not engaged:
			tick_venom(i, dt)
			energy[i] = minf(max_energy(), energy[i] + dt * 7)
			mana[i] = minf(100., mana[i] + dt * 7)
	run_beats(dt * (speed if enemy_side else 1))
	if engaged:
		if enemy_side:
			run_enemies(dt)
	else:
		roam(dt)
	for e in enemies:
		pose(e, dt)
	if not target or target.hp <= 0:
		cycle()
	if caller:
		bell_light.visible = caller.hp > 0
		bell_light.position = caller.sprite.position + Vector3(-.65, .25, 0)
		bell_light.light_energy = 2. + sin(time * 12) if caller.wind else .6
	if not expedition and cleared and not loot and tile.distance_to(Vector2i(4, 3)) <= 1:
		loot = true
		cells.cache.hide()
		sound(880)


func rumble(dt):
	shake = maxf(0., shake - dt * (.09 + shake * 5.))
	thud = maxf(0., thud - dt * (14. + thud * 6.))
	kick = lerpf(kick, 0., minf(1., dt * 11.))
	var cam = cells.cam
	cam.h_offset = shake * sin(pulse * 91.)
	cam.v_offset = shake * .8 * sin(pulse * 113. + 2.)
	cam.rotation.z = shake * .3 * sin(pulse * 71. + 1.)
	cam.fov = 62. - 2.4 * kick
	hud.position = Vector2(sin(pulse * 83.), sin(pulse * 101. + 1.)) * thud


# An additive overlay on the sprite. Sprite tints cannot go brighter than the art.
func glow(e, amount, hue = Color(1., .95, .85)):
	if amount <= 0:
		e.sprite.material_overlay = null
		return
	if not e.has("aura"):
		e.aura = ShaderMaterial.new()
		e.aura.shader = FLASH
		# Draw after the sprite it covers.
		e.aura.render_priority = 1
	e.aura.set_shader_parameter("sheet", e.sprite.texture.atlas)
	e.aura.set_shader_parameter("tint", hue)
	e.aura.set_shader_parameter("amount", amount)
	e.sprite.material_overlay = e.aura


# Place and tint one monster: idle bob, wind-up, lunge, recoil and death.
func pose(e, dt):
	var sprite = e.sprite
	if e.hp <= 0:
		if e.death > 0:
			# It flares, then sinks and fades.
			e.death -= dt
			var k = 1. - maxf(0., e.death) / .6
			sprite.position = e.fell + Vector3.DOWN * k * k * 1.3
			sprite.modulate = Color(1., 1. - .5 * k, 1. - .55 * k, 1. - k * k)
			glow(e, 1.5 * (1. - k * 4.))
			if e.death <= 0:
				sprite.hide()
		return
	e.hit -= dt
	if e.ghost < e.hp:
		e.ghost = e.hp
	elif e.hit < .1:
		e.ghost = maxf(e.hp, e.ghost - dt * e.max * .8)
	var lunging = e.lunge >= 0
	var frame = 1 if e.wind else 0
	if (e.reel and e.kind == 3) or (lunging and e.lunge > e.reach * .5):
		frame = 2
	sprite.texture = cells.frames[e.kind][frame]
	# White-hot on contact, then red while it reels.
	sprite.modulate = Color.WHITE.lerp(Color(1, .32, .28), clampf(e.hit / .27, 0., 1.))
	if e.kind >= 4:
		sprite.modulate *= [Color(1.45, 1.12, .65), Color(.65, 1.4, 1.2), Color(1.6, .68, .46), Color(.78, 1.15, 1.6), Color(.58, 1.35, 1.65)][e.kind - 4]
	if e.hit > .3:
		glow(e, 1.2)
	elif e.reel:
		sprite.modulate = sprite.modulate.lerp(Color(.62, .72, .86), .7)
		glow(e, 0.)
	elif e.wind:
		# The overlay adds light before tone mapping, so a little goes a long way.
		glow(e, .05 + .035 * sin(time * 11.), Color(1., .5, .16))
	else:
		glow(e, .018 if e == acting else 0., Color(1., .85, .5))
	var at = e.pos + Vector3.UP * .025 * sin(time * 3 + e.kind)
	# Its place in the group, laid out to face the party.
	var spot = station(e)
	var right = cells.cam.global_basis.x
	var away = -cells.cam.global_basis.z
	right.y = 0
	away.y = 0
	at += right.normalized() * spot.x + away.normalized() * spot.y
	if e.reel:
		# Staggered: slumped and swaying.
		at += Vector3(.07 * sin(time * 5.), -.14, 0)
	var toward = at.direction_to(eye())
	var snap = false
	if lunging:
		# Rear back, drive forward to connect, then settle.
		snap = true
		e.lunge += dt * speed
		var u = e.lunge / e.reach
		var d
		if u < .6:
			d = -.24 * sin(u / .6 * PI * .5)
		elif u < 1:
			d = lerpf(-.24, 1., pow((u - .6) / .4, 2.))
		else:
			var back = (e.lunge - e.reach) / .32
			d = 1. - smoothstep(0., 1., back)
			if back >= 1:
				e.lunge = -1.
		at += toward * d * (1.05 if e.heavy else (.3 if spot.y > 0 else .72))
	if e.hit > 0:
		snap = true
		var k = e.hit / .34
		toward.y = 0
		at -= toward * .42 * e.jolt * k * k
		at.x += .05 * e.jolt * k * sin(pulse * 95.)
	sprite.position = at if snap else sprite.position.lerp(at, min(1., dt * 10))


func _process(delta):
	if not help and not done and not page:
		tick(min(delta, .1))
	else:
		# A pause must not leave the interface stuck mid-shake.
		hud.position = Vector2.ZERO
	hud.queue_redraw()


func menus(k):
	if page:
		if k in [KEY_B, KEY_L, KEY_ESCAPE]:
			page = ""
		elif k in [KEY_LEFT, KEY_RIGHT]:
			entry = posmod(entry + (1 if k == KEY_RIGHT else -1), NAMES.size())
		return true
	if k in [KEY_B, KEY_L]:
		page = "Bestiary" if k == KEY_B else "Battle log"
		return true
	return false


func _input(event):
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var k = event.keycode
	if not expedition and menus(k):
		return
	if ally_pick and k == KEY_ESCAPE:
		ally_pick = ""
		return tell("Heal cancelled")
	if k in [KEY_H, KEY_F1, KEY_ESCAPE]:
		help = not help
		return
	if help:
		return
	if not expedition and k == KEY_R and done:
		get_tree().reload_current_scene()
	if done:
		return
	# A swing in progress owns the moment. Only targeting and speed stay live.
	if engaged and busy() and k not in [KEY_TAB, KEY_V]:
		return
	match k:
		KEY_SPACE:
			end_turn()
		KEY_TAB:
			cycle()
		KEY_Q:
			move(0, -1)
		KEY_E:
			move(0, 1)
		KEY_R:
			move(0, 2)
		KEY_X:
			if engaged:
				flee()
			elif cleared:
				done = "Extracted"
		KEY_V:
			speed = 1 if speed == 3 else speed + 1
		KEY_5:
			if active_hero() >= 0:
				switch_set(active_hero())
	for i in 4:
		if k == [KEY_W, KEY_D, KEY_S, KEY_A][i]:
			move(i, 0)
		if k == KEY_1 + i:
			if event.ctrl_pressed:
				switch_set(i)
			elif engaged:
				press(i)


# Keys 1–4 and the action bar read one list, so a key always does what its
# button says: the active hero's actions, or the allies to choose between.
func press(n):
	var list = hud.slots()
	if not choice() or n >= list.size():
		return
	var slot = list[n]
	if not slot.on:
		return tell(slot.tip)
	held = list
	pressed = n
	match slot.cmd[0]:
		"act":
			act(slot.cmd[1], target)
		"cast":
			start_cast(slot.cmd[1])
		"def":
			defend(slot.cmd[1])
		"ally":
			pick_ally(slot.cmd[1])


func on_kill(_enemy):
	pass


func summon_tiles():
	return [Vector2i(2, 6), Vector2i(6, 6)]


func attack_bonus(_i):
	return 0


func reduce_damage(_h, amount):
	return amount


func fallen(_i):
	pass


func practice(_i, _enemy, _a):
	pass
