extends Control
const ASH = preload("res://assets/ash.png")
const TOWN = preload("res://concepts/hearthwatch.png")
const ART = preload("res://concepts/brine-cells.png")
const GOLD = Color("e7bf79")
const PAPER = Color("fff0ca")
const CYAN = Color("61f4ef")
const DARK = Color("101118f5")
const RED = Color("ef5350")
const DIM = Color("978a79")
const HUES = {
	"axe": Color("ffd98a"),
	"blade": Color("fff0ca"),
	"mace": Color("d9c2ff"),
	"staff": Color("8ff5ee"),
	"thrust": Color("ffb35c"),
	"cleave": Color("ffcf6b"),
	"arrow": Color("fff0ca"),
	"rain": Color("fff0ca"),
	"bolt": Color("61f4ef"),
	"smite": Color("d9c2ff"),
	"frost": Color("b8ecff"),
	"flare": Color("ff8a2a"),
	"trap": Color("ff6a28"),
	"death": Color("ffd9c9")
}
# Melee strokes: start, end and bulge in pixels around the target, then width.
const STROKES = {
	"axe": [Vector2(210, -250), Vector2(-180, 220), 90, 30],
	"blade": [Vector2(-170, -150), Vector2(160, 130), -40, 12],
	"mace": [Vector2(70, -270), Vector2(-20, 70), 40, 40],
	"staff": [Vector2(-240, 40), Vector2(230, -40), -70, 20],
	"thrust": [Vector2(90, 380), Vector2(-10, -40), 0, 16],
	"cleave": [Vector2(40, -400), Vector2(-40, 300), 60, 60]
}
var g
var font = SystemFont.new()
var hits = []
var selected = -1
var tip = ""
var focus_action = -1
var aim_tile
var action_focus = -1
# Guard the hovered action would break, shown on the target's pips.
var focus_chip = 0
var chip_focus = 0


func _ready():
	font.font_names = PackedStringArray(
		["Georgia", "Noto Serif", "DejaVu Serif", "Times New Roman"]
	)
	font.font_weight = 650
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func panel(r, edge = GOLD):
	draw_rect(r.grow(3), Color("100f11"))
	draw_rect(r, DARK)
	draw_rect(r, Color("78523d"), false, 3)
	draw_rect(r.grow(-3), edge, false, 1)
	for x in [r.position.x + 4, r.end.x - 4]:
		for y in [r.position.y + 4, r.end.y - 4]:
			draw_circle(Vector2(x, y), 3, edge)


func label(s, x, y, sz = 18, color = PAPER, center = false):
	var at = Vector2(x, y)
	if center:
		at.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * .5
	var edge = Color(.063, .063, .07, color.a)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, edge)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, color)


func button(rect, cmd, desc):
	hits.append([rect, cmd])
	if rect.has_point(get_local_mouse_position()):
		draw_rect(rect, CYAN, false, 2)
		tip = desc


func art(r, uv, mod = Color.WHITE):
	draw_texture_rect_region(ART, r, uv, mod)


func map_box():
	if g.expedition:
		dungeon_map(false)
		return
	var x = size.x - 194
	panel(Rect2(x, 18, 176, 176))
	var ctr = Vector2(x + 88, 106)
	for p in g.seen:
		var offset = Vector2(p - Vector2i(4, 4)) * 21
		draw_rect(Rect2(ctr + offset - Vector2(10, 10), Vector2(20, 20)), Color("b99969"))
	for e in g.enemies:
		if e.hp > 0 and g.seen.has(e.tile) and e.tile.distance_to(g.tile) < 3:
			draw_circle(ctr + Vector2(e.tile - Vector2i(4, 4)) * 21, 6, Color("ae2625"))
	var mid = ctr + Vector2(g.tile - Vector2i(4, 4)) * 21
	var d = Vector2(g.Cells.DIR[g.facing])
	var side = d.rotated(PI / 2)
	draw_colored_polygon(
		[mid + 12 * d, mid - 8 * d + 8 * side, mid - 5 * d, mid - 8 * d - 8 * side], CYAN
	)
	label(["N", "E", "S", "W"][g.facing], x + 88, 43, 16, PAPER, true)


func chip(r, text, cmd, desc, active = true, ink = GOLD, sz = 14):
	var hover = r.has_point(get_local_mouse_position())
	draw_rect(r, Color("304247") if hover and active else Color("211d20"))
	draw_rect(r, ink if active else Color("564b43"), false, 1)
	var mid = r.get_center()
	label(text, mid.x, mid.y + sz * .36, sz, ink if active else DIM, true)
	if active:
		button(r, cmd, desc)
	elif hover:
		tip = desc


# A chip sized to its text. Returns where the next one starts, in either direction.
func strip(x, y, text, cmd, desc, active = true, ink = GOLD, leftward = false):
	var w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 26
	if leftward:
		x -= w
	chip(Rect2(x, y, w, 30), text, cmd, desc, active, ink)
	return x - 6 if leftward else x + w + 6


func bar_rect():
	var room = size.x - 487.
	var w = minf(1113., room)
	return Rect2(18. + (room - w) * .5, size.y - 168., w, 150.)


func card_rect(slot):
	var height = 128 if g.expedition else 92
	var corner = size - Vector2(451, 2 * height + 23)
	return Rect2(corner + Vector2(slot % 2 * 219, slot / 2 * (height + 5)), Vector2(214, height))


# "22–30 dmg", plus the guard the hit breaks. BREAK replaces the count when the
# hit would stagger the target.
func forecast(span, chip, e):
	var text = "%d–%d dmg" % span
	if e.reel:
		return text + "  •  Critical"
	if chip >= e.guard:
		return text + "  •  ◆ BREAK"
	return text + "  •  ◆%d" % chip


# The active hero's choices in key order. Keys 1–4 and the bar both read this
# list, so a key always does what its button says.
func slots():
	var i = g.active_hero()
	var list = []
	if i < 0:
		return list
	var e = g.target if g.valid(g.target) else null
	if g.ally_pick:
		var instant = g.ally_pick == "mend"
		for h in 4:
			var why = g.ally_error(h, instant)
			list.append(
				{
					"title": g.HEROES[h],
					"sub": "Fallen" if g.hp[h] <= 0 else "%d / %d HP" % [g.hp[h], g.HP[h]],
					"cmd": ["ally", h],
					"on": why == "",
					"tip": why if why else g.ally_pick.capitalize() + " " + g.HEROES[h],
					"ink": Color.GREEN_YELLOW
				}
			)
		return list
	if g.channel.has(i):
		var held = g.channel[i]
		var aim = "Choose a new target"
		var blow = 0
		var r = g.role(i)
		if r == 3:
			aim = "Heal 60  •  " + g.HEROES[held.ally]
		elif r == 1:
			aim = "46–62 dmg + splash on the marked tile"
		elif g.valid(held.target):
			blow = g.BREAK[g.cast_name(i)]
			aim = forecast(g.cast_estimate(i, held.target), blow, held.target)
		list.append(
			{
				"title": "Release " + g.cast_name(i),
				"sub": aim,
				"cmd": ["act", i],
				"on": true,
				"tip": "Complete the cast   •   Space",
				"ink": Color("debaff"),
				"a": -1 if r == 3 else g.cast_reach(i),
				"chip": blow
			}
		)
		list.append(
			{
				"title": "Cancel",
				"sub": "No refund  •  Act again",
				"cmd": ["cast", i],
				"on": true,
				"tip": "Give it up: half the cost comes back, and the turn ends",
				"ink": GOLD
			}
		)
		return list
	# 1: weapon attack.
	var why = g.reach_error(i, g.target)
	var tired = g.energy[i] < g.cost(i)
	var chip = 0 if tired else g.breaks(i) * (2 if g.dual(i) else 1)
	var sub = g.attack_type(i) + " attack"
	var note = "%s   •   %s   •   Breaks %d guard" % [g.weapon(i), g.attack_type(i), chip]
	if e and not why:
		sub = forecast(g.estimate(i, e), chip, e)
		if g.dual(i):
			sub = sub.replace(" dmg", " dmg ×2")
	if g.dual(i):
		note += "   •   Two strikes, the second weaker and less sure"
	if tired:
		note += "   •   Low stamina: may miss, weak, breaks no guard"
	list.append(
		{
			"title": g.weapon(i),
			"sub": sub,
			"cost": "Tired" if tired else "%d STA" % g.cost(i),
			"cmd": ["act", i],
			"on": why == "",
			"tip": why if why else note,
			"ink": PAPER,
			"a": i,
			"chip": chip
		}
	)
	# 2: class skill.
	var a = i + 4
	var role = g.role(i)
	var skill = g.skill_of(a)
	var magic = skill >= 6
	why = g.reach_error(a, g.target)
	chip = g.breaks(a) if skill in [5, 6] else 0
	sub = ["Take the party’s hits", "Power strike", "Guard breaker", "Heal 35"][role]
	note = [
		"Intercept attacks until " + g.HEROES[i] + "’s next turn",
		"A heavy strike   •   Breaks %d guard" % chip,
		"Frost strike   •   Breaks %d guard, the surest way to stop a wind-up" % chip,
		"Heal 35 on a chosen ally"
	][role]
	if skill in [5, 6] and e and not why:
		sub = forecast(g.estimate(a, e), chip, e)
	if g.cooldown[i] > 0:
		why = "Skill recovering"
		sub = "Ready in %d rd" % g.cooldown[i]
	elif (g.mana[i] if magic else g.energy[i]) < g.cost(a):
		why = "Insufficient " + ("mana" if magic else "stamina")
	elif skill == 7 and g.wounded() < 0:
		why = "No wounds to mend"
	list.append(
		{
			"title": "Guard" if skill == 4 else g.skill_name(i),
			"sub": sub,
			"cost": "%d %s" % [g.cost(a), "MP" if magic else "STA"],
			"cmd": ["act", a],
			"on": why == "",
			"tip": why if why else note,
			"ink": CYAN,
			"a": a,
			"chip": chip
		}
	)
	# 3: two-turn cast.
	var price = g.cast_cost(i)
	var reach = g.cast_reach(i)
	var caster = role >= 2
	why = "" if role == 3 else g.reach_error(reach, g.target)
	chip = 0 if role == 3 else g.BREAK[g.cast_name(i)]
	sub = ["55–75 dmg", "46–62 dmg + splash", "73–99 dmg", "Heal 60"][role] + "  •  2 turns"
	note = [
		"A crushing blow next turn   •   Breaks %d guard" % chip,
		"Arrows on the target’s tile and around it   •   Allies in the area lose 5 HP",
		"Fire next turn   •   Breaks %d guard" % chip,
		"Heal 60 on a chosen ally next turn"
	][role]
	if role in [0, 2] and e and not why:
		sub = forecast(g.cast_estimate(i, e), chip, e) + "  •  2 turns"
	if why:
		why = "Face a target within reach"
	if g.cast_cd[g.identity(i)] > 0:
		why = "Skill recovering"
		sub = "Ready in %d rd" % g.cast_cd[g.identity(i)]
	elif caster and g.charges[i] <= 0:
		why = "No charges left until the party rests"
	elif (g.mana[i] if caster else g.energy[i]) < price:
		why = "Insufficient " + ("mana" if caster else "stamina")
	list.append(
		{
			"title": g.cast_name(i) + (" ×%d" % g.charges[i] if caster else ""),
			"sub": sub,
			"cost": "%d %s" % [price, "MP" if caster else "STA"],
			"cmd": ["cast", i],
			"on": why == "",
			"tip": why if why else note,
			"ink": Color("debaff"),
			"a": -1 if role == 3 else reach,
			"aim": role == 1
		}
	)
	# 4: defend.
	list.append(
		{
			"title": "Defend",
			"sub": "Brace  •  Recover stamina",
			"cmd": ["def", i],
			"on": true,
			"tip": "Space   Mitigate damage until next turn and recover extra stamina",
			"ink": GOLD
		}
	)
	return list


func big(r, n, slot, open):
	var on = slot.on and open
	var lit = g.pressed == n and g.busy()
	var hover = r.has_point(get_local_mouse_position())
	var ink = slot.ink if on or lit else Color("564b43")
	var fill = Color("17161c")
	if lit:
		fill = Color("5a4a2c")
	elif on:
		fill = Color("34444a") if hover else Color("262329")
	draw_rect(r, fill)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), ink * Color(1, 1, 1, .55))
	draw_rect(r, ink, false, 2 if on or lit else 1)
	var key = Rect2(r.position + Vector2(9, 9), Vector2(24, 24))
	draw_rect(key, ink)
	var digit = str(n + 1)
	var dx = font.get_string_size(digit, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x * .5
	draw_string(
		font,
		key.get_center() + Vector2(-dx, 6),
		digit,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		17,
		Color("15141a")
	)
	label(slot.title, r.position.x + 43, r.position.y + 28, 21, PAPER if on or lit else DIM)
	label(slot.sub, r.position.x + 11, r.position.y + 53, 14, ink if on or lit else Color("7d7468"))
	var price = slot.get("cost", "")
	if price:
		var pw = font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		label(price, r.end.x - 10 - pw, r.position.y + 26, 14, GOLD if on or lit else DIM)
	if on:
		button(r, ["press", n], slot.tip)
		if hover:
			focus_action = slot.get("a", -1)
			focus_chip = slot.get("chip", 0)
			if slot.get("aim", false) and g.valid(g.target):
				aim_tile = g.target.tile
	elif hover:
		tip = slot.tip


# One bar for whoever's turn it is: four large actions, then party-wide moves.
func action_bar():
	var r = bar_rect()
	var p = r.position
	var i = g.active_hero()
	var foe = i < 0
	var fresh = clampf(1. - g.turn_clock / .2, 0., 1.)
	panel(r, RED if foe else CYAN.lerp(Color.WHITE, fresh))
	var title = "ENEMY TURN" if foe else g.HEROES[i].to_upper() + "’S TURN"
	label(title, p.x + 16, p.y + 27, 19, RED if foe else CYAN)
	var w = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	label("Round %d" % g.round_no, p.x + 36 + w, p.y + 26, 14, GOLD)
	var dirs = []
	for e in g.enemies.filter(g.adjacent):
		var dir = posmod(g.Cells.DIR.find(e.tile - g.tile) - g.facing, 4)
		var side = ["Front", "Right", "Rear", "Left"][dir]
		if not dirs.has(side):
			dirs.append(side)
	var threat = "Threat   " + "  ·  ".join(dirs)
	w = font.get_string_size(threat, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	label(threat, r.end.x - 74 - w, p.y + 26, 14, GOLD if dirs.size() < 2 else RED)
	chip(
		Rect2(r.end.x - 58, p.y + 8, 46, 23), "%d×" % g.speed, ["speed"], "V   Enemy animation speed"
	)
	if foe:
		label(g.entry_name(g.current) + " is acting", r.get_center().x, p.y + 88, 24, RED, true)
		return
	# While an action plays out, keep showing the bar it was chosen from.
	var list = g.held if g.busy() and g.held else slots()
	var open = g.choice()
	var bw = (r.size.x - 48) / 4.
	for n in list.size():
		big(Rect2(p.x + 12 + n * (bw + 8), p.y + 38 + 8 * fresh, bw, 64), n, list[n], open)
	var y = p.y + 110
	if g.ally_pick:
		strip(p.x + 12, y, "Esc   Cancel", ["unpick"], "Choose a different action")
		return
	var id = g.identity(i)
	var other = g.WEAPONS[g.cls(i)][int(not g.alternate[id])]
	strip(
		p.x + 12,
		y,
		"5   Switch to " + other,
		["set", i],
		"Switch weapon set   •   Free once per turn",
		open and not g.switched.has(i) and not g.channel.has(i)
	)
	var odds = g.odds()
	var x = strip(
		r.end.x - 12,
		y,
		"X   Flee %d%%" % odds if odds else "Trapped",
		["flee"],
		"Attempt escape   •   Uses the active hero’s action" if odds else "No open retreat route",
		open and odds > 0,
		GOLD,
		true
	)
	if g.expedition and g.dungeon in g.BATTLES:
		return
	for v in [[1, "E   Turn right"], [2, "R   About-face"], [-1, "Q   Turn left"]]:
		x = strip(
			x,
			y,
			v[1],
			["turn", v[0]],
			"Turn the party   •   Uses the active hero’s action",
			open,
			GOLD,
			true
		)


# Initiative strip for the current round. Acted entries dim; the active one glows.
func turn_order():
	var shown = []
	for n in g.queue.size():
		var entry = g.queue[n]
		var down = g.hp[entry.hero] <= 0 if entry.has("hero") else entry.foe.hp <= 0
		if not down:
			shown.append([n, entry])
	var widths = []
	var total = -6.
	for item in shown:
		var w = font.get_string_size(g.entry_name(item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 22
		widths.append(w)
		total += w + 6
	var x = (size.x - total) * .5
	for k in shown.size():
		var n = shown[k][0]
		var entry = shown[k][1]
		var r = Rect2(x, 60, widths[k], 26)
		var hero = entry.has("hero")
		var ink = CYAN if hero else RED
		var now = g.current and is_same(g.current, entry)
		var skipped = g.skips(entry)
		var past = n < g.turn_at or skipped
		draw_rect(r.grow(2), Color("100f11"))
		draw_rect(r, Color("3a3020") if now else DARK)
		var edge = PAPER if now else ink * Color(1, 1, 1, .45 if past else .9)
		draw_rect(r, edge, false, 2 if now else 1)
		label(
			g.entry_name(entry),
			r.get_center().x,
			r.position.y + 18,
			14,
			PAPER if now else (Color("7d7468") if past else ink),
			true
		)
		var desc = "Initiative %d" % int(entry.init)
		if not hero and is_same(entry.foe, g.target):
			# Tells the targeted monster from others of its kind.
			draw_rect(Rect2(r.position.x + 4, r.end.y + 3, r.size.x - 8, 2), CYAN)
		if not hero and entry.foe.reel:
			# A staggered monster will spend this turn recovering.
			draw_line(
				r.position + Vector2(5, 13), Vector2(r.end.x - 5, r.position.y + 13), CYAN, 2
			)
			desc += "   •   Staggered, loses this turn"
		elif not hero and entry.foe.wind:
			draw_rect(r.grow(2), Color(GOLD, .5 + .5 * sin(g.pulse * 9.)), false, 2)
			desc += "   •   Preparing an ability"
		if skipped:
			desc += "   •   Surprised, skips round 1"
		elif past:
			desc += "   •   Acted this round"
		if hero:
			button(r, ["noop"], desc)
		else:
			desc = g.NAMES[entry.foe.kind] + "   •   " + desc + "   •   Click to target"
			button(r, ["target", entry.foe], desc)
		x += widths[k] + 6


const FLASK = [
	"..ggg..", "...w...", "..www..", ".w...w.", "wrrrrrw", "wwrrrrw", "wrrrrrw", ".wrrrw.", "..www.."
]
const BOMB = [
	".....g.", "....g..", "..ggg..", ".wwwww.", "wbbbbbw", "wwbbbbw", "wbbbbbw", ".wbbbw.", "..www.."
]


func supply_button(pos, i, slot):
	var item = g.supplies[g.identity(i)][slot]
	var r = Rect2(pos + Vector2(7 + slot * 102, 88), Vector2(98, 32))
	var reason = g.supply_error(i, slot)
	var used = g.used_supplies.has(Vector2i(i, slot))
	var heal = item == g.DRAUGHT
	var stock = g.potions if heal else g.smoke
	var ink = RED if heal else Color("b5adff")
	var hover = r.has_point(get_local_mouse_position())
	var live = reason.is_empty()
	draw_rect(r, Color("323139") if hover and live else Color("1c191b"))
	draw_rect(r, ink if live else Color("69584c"), false, 1)
	if item:
		var pixels = FLASK if heal else BOMB
		var palette = {"w": PAPER, "g": GOLD, "r": RED, "b": ink}
		for y in pixels.size():
			for x in pixels[y].length():
				var key = pixels[y][x]
				if key != ".":
					var color = palette[key]
					if used or not stock:
						color = color.darkened(.65)
					draw_rect(Rect2(r.position + Vector2(8 + x * 2, 7 + y * 2), Vector2(2, 2)), color)
	var title = item if item else "+ Assign"
	if used:
		title = "Used"
	elif item and not stock:
		title = item + " ×0"
	label(title, r.position.x + (59 if item else 49), r.position.y + 21, 13, PAPER if live else DIM, true)
	if live:
		var desc = ("Heal %s for %d HP" % [g.HEROES[i], g.draught_power()]) if heal else "Smoke   •   Guaranteed escape"
		button(r, ["supply", i, slot], "%s   •   %d shared   •   I to equip" % [desc, stock])
	elif not item and not g.engaged:
		button(r, ["equip", i], reason)
	elif hover:
		tip = reason


# Status cards in formation: front row on top, rear row below.
func party():
	if g.engaged:
		action_bar()
	for slot in 4:
		var i = g.order[slot]
		var r = card_rect(slot)
		var wince = clampf(g.hurt[i] / .35, 0., 1.)
		if wince > 0:
			r.position += Vector2(sin(g.pulse * 90.), cos(g.pulse * 70.)) * 5. * wince
		var active = g.active_hero() == i
		var casting = g.channel.has(i)
		var color = Color("c9a4ff") if casting else (CYAN if active else GOLD)
		# The hero whose turn it is steps forward: the card rises, a soft halo
		# breathes behind it and the others fall back.
		var arrive = smoothstep(0., 1., g.turn_clock / .16) if active else 0.
		if active:
			r.position.y -= 5. * arrive
			var breath = .5 + .5 * sin(g.pulse * 3.)
			for ring in 4:
				var halo = Color(CYAN, (.2 - ring * .045) * (.7 + .3 * breath) * arrive)
				draw_rect(r.grow(3 + ring * 3), halo, false, 3)
		var p = r.position
		panel(r, color if not g.engaged or casting or active else Color("795d49"))
		if active:
			draw_rect(r.grow(-4), Color(CYAN, .07))
			# A flash on arrival, then a steady frame.
			var flare = clampf(1. - g.turn_clock / .3, 0., 1.)
			draw_rect(r.grow(-2), CYAN.lerp(Color.WHITE, flare), false, 2)
		if selected == slot:
			draw_rect(r.grow(-2), PAPER, false, 2)
		var portrait = Rect2(p + Vector2(7, 8), Vector2(66, 76))
		var tint = Color.WHITE if g.hp[i] else Color(.35, .35, .35)
		hero_art(portrait, g.face(i), tint)
		if wince > 0:
			draw_rect(portrait, Color(1, .1, .05, .5 * wince))
		var injury = g.careers[g.identity(i)].injury if g.expedition else 0
		button(
			portrait,
			["slot", slot],
			("Injured   •   −%d max HP until Infirmary treatment   •   Click to swap" % injury)
			if injury else "Select two portraits to swap   •   In combat, the active hero swaps with a partner"
		)
		if active:
			# A lit name plate marks the turn even at a glance.
			var plate = font.get_string_size(g.HEROES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			draw_rect(Rect2(p.x + 76, p.y + 8, plate + 9, 21), Color(CYAN, .9 * arrive))
			draw_string(
				font,
				Vector2(p.x + 80, p.y + 24),
				g.HEROES[i],
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				17,
				Color("15141a")
			)
		else:
			label(g.HEROES[i], p.x + 80, p.y + 24, 17, PAPER)
		var state = ""
		if g.hp[i] <= 0:
			state = "Fallen"
		elif g.engaged and g.round_no == 1 and g.surprise < 0:
			state = "Surprised"
		elif casting:
			state = "Casting"
		elif g.guarding.has(i):
			state = "Defend"
		elif i == g.guardian and g.shield:
			state = "Guard"
		elif injury:
			state = "Injured"
		if state:
			draw_rect(Rect2(p + Vector2(7, 66), Vector2(66, 18)), Color(.06, .06, .08, .86))
			label(state, p.x + 40, p.y + 80, 12, GOLD if state == "Injured" else color, true)
		if g.venom[i] > 0:
			label("Venom", p.x + 40, p.y + 24, 12, Color.GREEN_YELLOW, true)
		var id = g.identity(i)
		chip(
			Rect2(p + Vector2(141, 9), Vector2(66, 19)),
			g.weapon(i),
			["set", i],
			(
				"%s   •   %s   •   Click to switch to %s"
				% [g.weapon(i), g.attack_type(i), g.WEAPONS[g.cls(i)][int(not g.alternate[id])]]
			),
			(
				g.hp[i] > 0
				and (not g.engaged or (g.ready_for(i) and not g.switched.has(i) and not casting))
			),
			GOLD,
			12
		)
		for j in 3 if g.role(i) >= 2 else 2:
			var bp = p + Vector2(80, 33 + j * 17)
			var n = [g.hp[i], g.energy[i], g.mana[i]][j]
			var total = float([g.HP[i], g.max_energy(), 100][j])
			draw_rect(Rect2(bp, Vector2(127, 14)), Color("382629"))
			if j == 0:
				# The pale trail shows what the last hit took.
				draw_rect(
					Rect2(bp, Vector2(127. * clampf(g.ghost[i] / total, 0., 1.), 14)), Color("f2e3c4")
				)
			draw_rect(
				Rect2(bp, Vector2(127. * clampf(n / total, 0., 1.), 14)),
				[Color("ba3439"), Color("548434"), Color("2960ad")][j]
			)
			label(
				["HP", "STA", "MP"][j] + "   %d / %d" % [n, total], bp.x + 63, bp.y + 11, 11, PAPER, true
			)
		if g.expedition:
			for pocket in 2:
				supply_button(p, i, pocket)
		if g.channel.values().any(func(c): return c.ally == i):
			draw_rect(Rect2(p + Vector2(78, 31), Vector2(131, 18)), Color("debaff"), false, 2)
		if g.ally_pick and g.ally_error(i, g.ally_pick == "mend") == "":
			draw_rect(r.grow(-1), Color.GREEN_YELLOW, false, 3)
			button(
				r,
				["ally", i],
				"%s %s   •   %d / %d HP" % [g.ally_pick.capitalize(), g.HEROES[i], g.hp[i], g.HP[i]]
			)
		if g.active_hero() >= 0 and not active and not g.ally_pick:
			draw_rect(r.grow(2), Color(.03, .03, .05, .36))
		if wince > 0:
			draw_rect(r, RED, false, 4)
		for f in g.fx:
			if f.kind == "card" and f.hero == i:
				var u = f.t / f.len
				var hue = f.hue
				hue.a = clampf((1. - u) / .3, 0., 1.)
				if f.get("glow", false):
					draw_rect(r.grow(2), Color(hue, hue.a * .8), false, 4)
				var sz = (17 if f.get("small", false) else 26) * (1. + .7 * maxf(0., 1. - f.t / .12))
				label(f.text, p.x + 144, p.y + 30 - 46 * (1. - pow(1. - u, 3.)), int(sz), hue, true)


func screen(pos):
	return g.cells.cam.unproject_position(pos) * size / get_viewport_rect().size


func enemies():
	# Rear ranks first, so the front rank's bars and click areas sit on top.
	var list = g.enemies.filter(g.rear) + g.enemies.filter(func(e): return not g.rear(e))
	for e in list:
		if not g.can_see(e) or g.cells.cam.is_position_behind(e.sprite.position):
			continue
		var ctr = screen(e.sprite.position)
		var half = ctr.y - screen(e.sprite.position + Vector3.UP * e.sprite.position.y).y
		var y = clamp(ctr.y - half - 23, 100, size.y - 310)
		var active = is_same(e, g.target)
		# Bars narrow in a crowd so neighbours stay apart.
		var ranks = g.group(e.tile)
		var w = [162., 162., 136., 112., 112.][mini(4, ranks[0].size() + ranks[1].size())]
		# Down a corridor the sprites are small, and so are their bars.
		var far = not g.adjacent(e)
		if far:
			w *= .5
		var r = Rect2(ctr.x - w * .5, y, w, 12)
		draw_rect(r.grow(3), Color.BLACK)
		draw_rect(r, Color("471b1d"))
		draw_rect(Rect2(r.position, Vector2(w * e.ghost / e.max, 12)), Color("f2e3c4"))
		draw_rect(Rect2(r.position, Vector2(w * e.hp / e.max, 12)), Color("d32c28"))
		draw_rect(r.grow(1), CYAN if active else GOLD, false, 2)
		# Guard pips. The ones the hovered action would break blink.
		var pips = g.POISE[e.kind]
		var doomed = chip_focus if active and action_focus >= 0 else 0
		var step = 9. if far else 17.
		var px = ctr.x - (pips * step - 3) * .5
		for n in pips:
			var pip = Rect2(px + n * step, y + 18, step - 3, 5 if far else 7)
			var ink = Color("8fd8ff") if n < e.guard else Color("2b3440")
			if n < e.guard and n >= e.guard - doomed:
				ink = ink.lerp(Color.WHITE, .5 + .5 * sin(g.pulse * 12.))
			draw_rect(pip.grow(1), Color.BLACK)
			draw_rect(pip, ink)
		var state = "Preparing…" if e.wind else ("Staggered" if e.reel else "")
		if e.kind == 8 and e.wind:
			state = "Front sweep"
		if e.kind == 4 and e.wind:
			state = "Beacon 1 / 2"
		if state:
			var beat = int(17 + 2 * sin(g.pulse * 9.)) if e.wind else 17
			label(state, ctr.x, y - 8, beat, CYAN if e.reel else GOLD, true)
		if is_same(e, g.acting):
			draw_rect(r.grow(5), PAPER, false, 2)
		if action_focus >= 0 and not g.support(action_focus) and not g.reach_error(action_focus, e):
			draw_rect(r.grow(6), Color.GREEN_YELLOW, false, 2)
		var reach = half * (.76 if w > 140 else .5)
		var hitbox = Rect2(ctr.x - reach, y - 28, 2 * reach, 2 * half + 40)
		hits.append([hitbox, ["target", e]])
		if hitbox.has_point(get_local_mouse_position()):
			var info = g.journal.get(e.kind, {})
			var traits = "  •  ".join(info.get("traits", []))
			tip = (
				"%s    Lv %d    %d / %d HP   %s   %s"
				% [g.NAMES[e.kind], e.kind + 1, e.hp, e.max, state, traits]
			)


# Swings, impacts and floating numbers over the dungeon view.
func effects():
	var k = size.y / 900.
	for f in g.fx:
		if f.kind in ["card", "side"] or g.cells.cam.is_position_behind(f.pos):
			continue
		var p = screen(f.pos)
		var u = f.t / f.len
		match f.kind:
			"swing":
				swing(f, p, k)
			"burst":
				burst(f, p, u, k)
			"num":
				number(f, p, u, k)


# A tapered brush stroke along a curve. It grows from its tail to its head,
# then the tail catches up as it fades.
func stroke(a, b, bulge, width, hue, head, fade):
	var mid = (a + b) * .5 + (b - a).orthogonal().normalized() * bulge
	var from = int(20 * fade)
	var to = int(20 * head)
	for n in range(from, to):
		var f0 = n / 20.
		var f1 = (n + 1) / 20.
		var p0 = a.lerp(mid, f0).lerp(mid.lerp(b, f0), f0)
		var p1 = a.lerp(mid, f1).lerp(mid.lerp(b, f1), f1)
		var w = width * pow(sin(PI * (f0 + f1) * .5), .7)
		draw_line(p0, p1, Color(hue, .85 * (1. - fade)), w, true)
		draw_line(p0, p1, Color(1, 1, 1, 1. - fade), maxf(1., w * .34), true)


func swing(f, p, k):
	var head = clampf(f.t / maxf(.01, f.w), 0., 1.)
	var fade = clampf((f.t - f.w) / .24, 0., 1.)
	var hue = HUES[f.look]
	if STROKES.has(f.look):
		var spec = STROKES[f.look]
		var mirror = Vector2(-1 if f.flip else 1, 1)
		stroke(
			p + spec[0] * mirror * k,
			p + spec[1] * mirror * k,
			spec[2] * mirror.x * k,
			spec[3] * k,
			hue,
			pow(head, 1.6),
			fade
		)
		return
	if fade > 0 or f.look == "trap":
		return
	var reach = head * head
	if f.look == "smite":
		var top = p - Vector2(0, 640 * k)
		draw_line(top, top.lerp(p, reach), Color(hue, .8), 16 * k, true)
		draw_line(top, top.lerp(p, reach), Color.WHITE, 5 * k, true)
		return
	if f.look == "rain":
		for n in 6:
			var end = p + Vector2(n * 54 - 135, n % 2 * 46 - 20) * k
			var start = end + Vector2(-220, -640) * k
			var at = start.lerp(end, clampf(reach * 1.3 - n * .05, 0., 1.))
			draw_line(at - (end - start).normalized() * 70 * k, at, hue, 3 * k, true)
		return
	var origin = Vector2(size.x * (.38 if f.hero % 2 == 0 else .52), size.y - 190)
	var at = origin.lerp(p, reach)
	var back = (origin - p).normalized()
	if f.look == "arrow":
		draw_line(at + back * 150 * k, at, Color(hue, .35), 2 * k, true)
		draw_line(at + back * 62 * k, at, hue, 4 * k, true)
		return
	var radius = (12 + (26 * head if f.look == "flare" else 0.)) * k
	draw_line(origin.lerp(p, maxf(0., reach - .3)), at, Color(hue, .45), radius * .8, true)
	draw_circle(at, radius * 2., Color(hue, .28))
	draw_circle(at, radius, hue)
	draw_circle(at, radius * .5, Color.WHITE)
	if f.look == "frost":
		for n in 4:
			var spike = Vector2.from_angle(n * TAU / 4 + g.pulse * 9.) * radius * 2.2
			draw_line(at - spike, at + spike, Color(hue, .8), 2 * k, true)


func burst(f, p, u, k):
	var power = f.power
	var hue = HUES[f.look]
	var out = 1. - pow(1. - u, 3.)
	var big = f.look in ["cleave", "flare", "trap", "death"]
	if u < .3:
		var glow = 1. - u / .3
		var radius = (36 + 90 * u / .3) * power * k * (1.5 if big else 1.)
		draw_circle(p, radius, Color(1, 1, 1, .45 * glow))
	draw_arc(p, (26 + 190 * out) * power * k, 0, TAU, 48, Color(hue, 1. - u), 1. + 6. * (1. - u), true)
	if f.crit or big:
		draw_arc(p, (40 + 300 * out) * power * k, 0, TAU, 48, Color(1, 1, 1, .7 * (1. - u)), 2., true)
	var count = int(9 + 7 * power) + (8 if f.crit else 0)
	for n in count:
		# The golden angle spreads sparks evenly without a random source.
		var ray = Vector2.from_angle(n * 2.39996 + f.pos.x)
		var far = (30 + (120 + n % 5 * 26) * out) * power * k
		var tip_at = p + ray * far
		if f.look == "death":
			tip_at.y += 190 * u * u * k
		if f.look in ["frost", "death"]:
			# A raw triangle: shards shrink to nothing, which a polygon cannot.
			var side = ray.orthogonal() * 7 * k * (1. - u)
			var ink = Color(hue, 1. - u)
			draw_primitive(
				[tip_at + ray * 22 * k * (1. - u), tip_at + side, tip_at - side],
				[ink, ink, ink],
				PackedVector2Array()
			)
		else:
			draw_line(tip_at, tip_at + ray * 30 * k * (1. - u), Color(hue, 1. - u), 3 * k, true)
	if f.crit:
		for n in 4:
			var ray = Vector2.from_angle(n * PI * .5 + PI * .25)
			draw_line(
				p + ray * 30 * k,
				p + ray * (60 + 240 * out) * k,
				Color(1, .95, .6, 1. - u),
				5 * k * (1. - u),
				true
			)


func number(f, p, u, k):
	var power = f.get("power", .5)
	var crit = f.get("crit", false)
	var plain = not f.has("hero")
	var sz = (22. if plain else 30. + 20. * minf(power, 1.6)) * (1.3 if crit else 1.) * k
	if f.get("loud", false):
		sz = 40. * k
	sz *= 1. + .9 * maxf(0., 1. - f.t / .13)
	var hue = PAPER if plain else (GOLD if f.hero < 2 else CYAN)
	if f.get("loud", false):
		hue = Color("8fd8ff")
	if crit:
		hue = Color("fff3a8")
	hue.a = clampf((1. - u) / .3, 0., 1.)
	var at = p + Vector2(f.side * 76, -70 - 150 * (1. - pow(1. - u, 3.))) * k
	if f.get("loud", false):
		# Announcements hold over the monster, clear of the damage numbers.
		at = p + Vector2(0, 60 - 40 * (1. - pow(1. - u, 3.))) * k
	if crit:
		label("CRITICAL", at.x, at.y - sz * .95, int(17 * k), hue, true)
	label(f.text + ("!" if crit else ""), at.x, at.y, int(sz), hue, true)
	var mark = f.get("mark", "")
	if mark:
		var ink = Color.GREEN_YELLOW if mark == "Weak" else Color("a9b6c9")
		ink.a = hue.a
		label(mark, at.x, at.y + 22 * k, int(16 * k), ink, true)


# Red closes in from the screen edges when the party is hurt.
func vignette(strength):
	var c = Color(.85, .04, .02, minf(.75, strength * 1.6))
	var z = Color(c, 0.)
	var d = size.y * .26
	var w = size.x
	var h = size.y
	for quad in [
		[Vector2.ZERO, Vector2(w, 0), Vector2(w, d), Vector2(0, d)],
		[Vector2(0, h), Vector2(w, h), Vector2(w, h - d), Vector2(0, h - d)],
		[Vector2.ZERO, Vector2(0, h), Vector2(d, h), Vector2(d, 0)],
		[Vector2(w, 0), Vector2(w, h), Vector2(w - d, h), Vector2(w - d, 0)]
	]:
		draw_polygon(quad, [c, c, z, z])


# A lens-shaped band on a circle around ctr, thickest at angle. A fading band
# is solid on its inner edge and clear on its outer one.
func arc(ctr, radius, angle, spread, depth, ink, fade):
	var steps = 16
	var inner = []
	var outer = []
	var tones = []
	for i in steps + 1:
		var u = i / float(steps)
		var out = Vector2.from_angle(angle + (u * 2. - 1.) * spread)
		var swell = sin(u * PI)
		inner.append(ctr + out * radius)
		outer.append(ctr + out * (radius + depth * (.1 + .9 * swell)))
		tones.append(Color(ink, ink.a * (swell if fade else 1.)))
	var clear = Color(ink, 0.)
	for i in steps:
		var far = [clear, clear] if fade else [tones[i + 1], tones[i]]
		draw_polygon(
			[inner[i], inner[i + 1], outer[i + 1], outer[i]], [tones[i], tones[i + 1]] + far
		)


# The party only sees ahead. Marks around the middle of the view point at foes
# beside and behind it: amber while one stands there, hotter as it moves to
# strike, and a red flare from that side when its blow lands.
func threats():
	var k = size.y / 900.
	var ctr = Vector2(size.x * .5, size.y * .42)
	var radius = 230. * k
	for dir in [1, 2, 3]:
		var angle = (dir - 1) * PI * .5
		var out = Vector2.from_angle(angle)
		var hit = 0.
		for f in g.fx:
			if f.kind == "side" and f.dir == dir:
				hit = maxf(hit, (1. - f.t / f.len) * (1.4 if f.heavy else 1.))
		if hit > 0:
			arc(ctr, radius, angle, .8, 180. * k, Color(1., .16, .08, minf(1., hit * 1.3)), true)
		if not g.engaged:
			continue
		var foes = g.enemies.filter(
			func(e):
				return g.adjacent(e) and posmod(g.Cells.DIR.find(e.tile - g.tile) - g.facing, 4) == dir
		)
		if foes.is_empty():
			continue
		var urgent = foes.any(func(e): return e.wind or (g.enemy_side and is_same(e, g.acting)))
		var beat = .5 + .5 * sin(g.pulse * (10. if urgent else 3.))
		var ink = Color("ff7a33") if urgent else GOLD
		ink.a = .8 + .2 * beat if urgent else .5 + .25 * beat
		arc(ctr, radius - 2 * k, angle, .36, 15. * k, Color(0, 0, 0, ink.a * .6), false)
		arc(ctr, radius, angle, .34, 11. * k, ink, false)
		var side = out.orthogonal()
		var base = ctr + out * (radius + 20. * k)
		var tip_at = ctr + out * (radius + (40. + 5. * beat) * k)
		draw_colored_polygon([tip_at, base + side * 15. * k, base - side * 15. * k], ink)
		var text = g.NAMES[foes[0].kind] if foes.size() == 1 else "%d foes" % foes.size()
		var at = ctr + out * (radius + (64. if dir == 2 else 104.) * k)
		label(text, at.x, at.y + 5, 15, Color(ink, 1.), true)


# A centred box with a title and rows of text, `extra` pixels taller than its
# text needs. Returns the box.
func overlay(title, rows, extra = 0):
	var w = 780
	var h = 148 + rows.size() * 41 + extra
	var p = (size - Vector2(w, h)) * .5
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, .62))
	panel(Rect2(p, Vector2(w, h)))
	label(title, size.x * .5, p.y + 60, 34, GOLD, true)
	for i in rows.size():
		label(rows[i], size.x * .5, p.y + 116 + i * 41, 20, PAPER, true)
	return Rect2(p, Vector2(w, h))


func _draw():
	hits.clear()
	tip = ""
	aim_tile = null
	if g.page:
		book()
		return
	if g.expedition and g.sheet:
		draw_sheet()
		return
	if g.expedition and g.home:
		if g.dialog == "guild":
			guild()
			return
		if g.dialog == "map":
			reach_map()
			return
		settlement()
		if g.dialog:
			confirm_box()
		return
	if g.flash > 0:
		vignette(g.flash)
	enemies()
	effects()
	threats()
	if g.expedition:
		var battle = g.dungeon in g.BATTLES
		var purse = "%d gold" % g.gold + ("   •   %d carried" % g.carried if g.carried > 0 else "")
		var status = "Rating %d   •   Party Lv %s   •   %s" % [g.rating(), party_levels(), purse]
		# The backdrop grows with the status line, whatever the purse holds.
		var wide = font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 28
		draw_rect(Rect2(12, 90, maxf(348, wide), 123), Color(0, 0, 0, .68))
		panel(Rect2(16, 16, 343, 72))
		label("%s   /   Level %d" % [g.dungeon, g.depth + 1] if g.dungeon in g.STARTS else g.dungeon, 36, 47, 23)
		var zone = g.zone()
		if g.room_name():
			zone += "   •   " + g.room_name()
		label(g.objective() if battle else zone, 36, 72, 16, GOLD)
		label(status, 20, 119)
		label("P   Draughts × %d     Smoke × %d" % [g.potions, g.smoke], 20, 146, 17, CYAN)
		button(
			Rect2(18, 125, 181, 28),
			["drink"],
			"Heal most wounded hero for %d   •   Uses the active hero’s action" % g.draught_power()
		)
		label((" " if battle else "M   Map     ") + "I   Party     B   Bestiary", 20, 173, 16)
		label("L   Log     H   Help     X   " + ("Flee" if g.engaged else "Leave"), 20, 199, 16)
		if g.engaged and g.hazard_ready():
			chip(
				Rect2(20, 220, 230, 40),
				"F   " + ("Slam gate" if g.portcullis() else "Spring floor trap"),
				["hazard"],
				"The active hero operates it   •   Uses their action",
				g.choice()
			)
	else:
		art(Rect2(16, 16, 340, 56), Rect2(9, 8, 360, 60))
	party()
	for h in g.channel:
		if g.role(h) == 1:
			aim_tile = g.channel[h].tile
	if not g.expedition or g.dungeon not in g.BATTLES:
		map_box()
	if aim_tile != null and g.tile in g.blast_area(aim_tile):
		label("Volley   /   All allies at risk", size.x - 234, size.y - 296, 16, RED, true)
	var mid = size.x * .5
	var text = "WASD   Move      Q / E   Turn      H   Guide"
	if g.expedition:
		text = g.hint()
	if g.engaged:
		text = "Enemy turn   •   %s" % g.entry_name(g.current)
		if g.active_hero() >= 0:
			text = "Keys 1–4 choose an action   •   Tab or click to target"
		turn_order()
		if g.round_no == 1:
			label(g.opener, mid, 48, 18, GOLD, true)
	if g.grace > 0:
		text = "Safe retreat   •   %.1f s" % g.grace
	elif g.notice > 0:
		text = g.message
	if tip and not g.enemy_side:
		text = tip
	if g.retarget >= 0:
		text = "Choose another target and complete, or cancel for half the cost back and lose the turn"
	if g.ally_pick and not tip:
		text = "%s   •   Click an ally or press 1–4   •   Esc cancels" % g.ally_pick.capitalize()
	var at = (size.x - 451) * .5
	label(text, at, size.y - (184 if g.engaged else 38), 18, PAPER, true)
	action_focus = focus_action
	focus_action = -1
	chip_focus = focus_chip
	focus_chip = 0
	if g.done:
		overlay(
			g.done,
			[
				"Brine Cells   •   The bell encounter",
				"Breakwater recovered" if g.loot else "No treasure recovered",
				"R   Play again"
			]
		)
	if g.help:
		overlay(
			g.dungeon if g.expedition else "Brine Cells",
			[
				"WASD   Step and strafe      Q / E   Turn      R   Turn around",
				"In combat the bar shows the active hero’s actions. Keys match its buttons.",
				"1   Attack     2   Skill     3   Cast     4 or Space   Defend     5   Switch weapon",
				"Holding a cast: 1 or Space releases, 2 cancels and ends the turn     •     Heals: 1–4 picks the ally",
				"◆ Break a monster’s guard to stagger it: it loses a turn and takes criticals",
				"Groups fight in two ranks: melee reaches the front, ranged and magic both",
				"Tab or click   Choose a target     •     Click two portraits to swap places",
				"Click a weapon name to switch sets   •   V  Enemy speed   •   B  Bestiary",
				"F   Use stairs, locks, loose walls   •   M   Map   •   P   Potion",
				"X   Disengage in combat or leave outside combat   •   F5   Save   •   F9   Load",
				"H or Esc   Close this guide"
			]
		)

	if g.expedition:
		if g.full_map:
			dungeon_map(true)
		if g.dialog == "onward":
			onward_box()
		elif g.dialog:
			confirm_box()


func _gui_input(event):
	if g.page:
		return
	if g.expedition and g.sheet:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for hit in hits:
				if hit[0].has_point(event.position):
					var cmd = hit[1]
					if cmd[0] == "focus":
						g.focused = cmd[1]
					elif cmd[0] == "assign":
						g.cycle_supply(cmd[1], cmd[2])
					return
		return
	if (
		g.expedition
		and g.full_map
		and event is InputEventMouseButton
		and event.pressed
		and event.button_index == MOUSE_BUTTON_LEFT
	):
		var across = g.state.plan.size()
		var p = Vector2i(((event.position - size * .5) / float(585 / across)).round()) + Vector2i(across / 2, across / 2)
		if g.seen.has(p):
			if g.state.pins.has(p):
				g.state.pins.erase(p)
			else:
				g.state.pins.append(p)
		return
	if (
		g.help
		or (g.expedition and (g.full_map or g.sheet))
		or g.done
		or not event is InputEventMouseButton
		or event.button_index != MOUSE_BUTTON_LEFT
		or not event.pressed
	):
		return
	for idx in range(hits.size() - 1, -1, -1):
		if not hits[idx][0].has_point(event.position):
			continue
		var cmd = hits[idx][1]
		if g.expedition and (g.dialog or g.home) and cmd[0] != "town":
			return
		match cmd[0]:
			"town":
				g.service(cmd[1])
			"target":
				g.select_target(cmd[1])
			"turn":
				g.move(0, cmd[1])
			"speed":
				g.speed = 1 if g.speed == 3 else g.speed + 1
			"press":
				g.press(cmd[1])
			"unpick":
				g.ally_pick = ""
			"flee":
				g.flee()
			"supply":
				g.use_supply(cmd[1], cmd[2])
			"equip":
				g.focused = cmd[1]
				g.sheet = true
			"set":
				g.switch_set(cmd[1])
			"hazard":
				g.interact()
			"drink":
				g.drink()
			"ally":
				g.pick_ally(cmd[1])
			"slot":
				if g.ally_pick:
					g.pick_ally(g.order[cmd[1]])
				elif selected < 0:
					selected = cmd[1]
				else:
					g.swap(selected, cmd[1])
					selected = -1
		return


func book():
	if g.page == "Battle log":
		var lines = g.history.slice(-12)
		lines.append("L   Close")
		overlay(g.page, lines)
		return
	var i = g.entry
	var data = g.journal.get(i, {})
	var c = size * .5
	draw_rect(Rect2(Vector2.ZERO, size), Color("09090cef"))
	panel(Rect2(c - Vector2(470, 270), Vector2(940, 540)))
	label("BESTIARY     /     %02d" % [i + 1], c.x, c.y - 218, 20, GOLD, true)
	if data:
		label(g.NAMES[i], c.x, c.y - 147, 34, PAPER, true)
		var image = g.Cells.portrait(i)
		if image:
			var dims = image.get_size()
			dims *= minf(270. / dims.x, 290. / dims.y)
			draw_texture_rect(image, Rect2(c + Vector2(-280, 24) - dims * .5, dims), false)
		var rows = ["Level %d     •     HP %d     •     Kills %d" % [i + 1, data.max, data.kills]]
		for pair in [
			["Habitat", "zones"], ["Abilities", "skills"], ["Traits", "traits"], ["Loot", "drops"]
		]:
			var list = data[pair[1]]
			rows.append(pair[0] + "    /    " + (", ".join(list) if list else "Unknown"))
		for j in rows.size():
			label(rows[j], c.x - 104, c.y - 84 + j * 46, 16, PAPER if j else CYAN)
		label(g.LORE[i] if data.kills else "Lore unknown", c.x - 104, c.y + 158, 17, GOLD)
	else:
		label("Undiscovered", c.x, c.y, 29, PAPER, true)
	label("← / →    Browse          B    Close", c.x, c.y + 228, 18, CYAN, true)


func town_button(r, title, cmd, desc = "", color = GOLD):
	panel(r, color)
	label(title, r.get_center().x, r.get_center().y + 7, 19, PAPER, true)
	button(r, ["town", cmd], desc)


const REACH = preload("res://concepts/saltglass-reach.png")


const MAP_POINTS = {
	"Brine Cells": Vector2(585, 852), "Beacon Stair": Vector2(1000, 852),
	"Ore Barge": Vector2(447, 632), "Fog Buoy": Vector2(800, 632),
	"Stranded Crew": Vector2(1180, 632), "Pump House": Vector2(800, 473),
	"Glass Kiln": Vector2(540, 330), "Salt Vault": Vector2(1100, 330),
	"The Tide Bell": Vector2(800, 190)
}
const REWARDS = {
	"Fog Buoy": "3 draughts", "Stranded Crew": "A Ranger joins",
	"Pump House": "Gullhook", "Glass Kiln": "Elite   •   +8 relic",
	"Salt Vault": "Armor   •   3 gems", "The Tide Bell": "Area boss   •   +10 relic"
}


# The party's hero levels, as one number or a range.
func party_levels():
	var levels = g.party.filter(func(id): return id >= 0).map(func(id): return g.level_of(g.careers[id].xp))
	if levels.is_empty():
		return "–"
	return str(levels.min()) if levels.min() == levels.max() else "%d–%d" % [levels.min(), levels.max()]


func place_status(place):
	var span = "1–5" if place in g.STARTS else str(g.RATINGS.get(place, ""))
	if not g.open(place):
		return "Locked" if place == "Ore Barge" else "Locked   •   Rating " + span
	if place == "Ore Barge":
		return "8 metal" if g.barge else "Empty   •   Refills after a rated clear"
	if place in g.STARTS:
		var deepest = g.deepest[place]
		return "Rating %s   •   %s open" % [span, "Level 1" if deepest == 1 else "Levels 1–%d" % deepest]
	return "Rating %s   •   %s" % [span, "Cleared" if place in g.beaten else REWARDS[place]]


func reach_map():
	var z = minf(size.x / 1600., size.y / 900.)
	var offset = (size - Vector2(1600, 900) * z) * .5
	draw_rect(Rect2(Vector2.ZERO, size), DARK)
	draw_set_transform(offset, 0, Vector2(z, z))
	draw_texture_rect(REACH, Rect2(0, 0, 1600, 900), false)
	for place in MAP_POINTS:
		var pos = MAP_POINTS[place]
		var live = g.open(place)
		var done = place in g.beaten
		var hue = CYAN if done else (GOLD if live else DIM)
		var r = Rect2(pos - Vector2(150, 30), Vector2(300, 65))
		if live and not done:
			draw_rect(r.grow(6), Color(1, .78, .31, .32 + .15 * sin(Time.get_ticks_msec() * .004)))
		panel(r, hue)
		label("[%d]   %s" % [g.PLACES.find(place) + 1, place], pos.x, pos.y - 2, 20, PAPER if live else DIM, true)
		label(place_status(place), pos.x, pos.y + 22, 15, hue, true)
		button(r.expand(pos - Vector2(0, 118)), ["town", place], "")
	panel(Rect2(18, 123, 325, 144))
	label("REACH    /    %d OF %d OPEN" % [g.routes().size(), g.PLACES.size()], 180, 158, 19, GOLD, true)
	var note = "Pick a location or press its number."
	if g.hp.max() <= 0:
		note = "Rest at the Inn before leaving."
	label(note, 180, 196, 16, PAPER, true)
	label("Every visit is generated fresh.", 180, 232, 15, CYAN, true)
	panel(Rect2(1238, 16, 346, 158))
	label("AUTO SALVAGE   /   %d metal" % g.materials, 1411, 50, 17, GOLD, true)
	town_button(Rect2(1256, 66, 310, 50), "S   /   " + g.FILTERS[g.salvage], "salvage")
	label("New drops including boss loot", 1411, 147, 15, PAPER, true)
	town_button(Rect2(12, 820, 270, 68), "Esc   /   Hearthwatch", "close")
	panel(Rect2(1290, 822, 300, 66))
	label("Day %d   •   %d gold" % [g.day, g.gold], 1440, 862, 20, GOLD, true)
	if g.chosen:
		level_picker(g.chosen)
	if g.notice > 0:
		panel(Rect2(300, 826, 975, 58))
		label(g.message, 787, 862, 18, PAPER, true)
	draw_set_transform(Vector2.ZERO)
	for h in hits:
		h[0] = Rect2(offset + h[0].position * z, h[0].size * z)


# A dungeon's levels: rating, lock, and who in the party would refuse.
func level_picker(place):
	draw_rect(Rect2(0, 0, 1600, 900), Color(0, 0, 0, .6))
	# Clicking outside the picker closes it.
	button(Rect2(0, 0, 1600, 900), ["town", "cancel"], "")
	panel(Rect2(450, 170, 700, 520))
	label(place.to_upper() + "     /     CHOOSE A LEVEL", 800, 224, 22, GOLD, true)
	for n in range(1, g.Layout.FLOORS + 1):
		var r = Rect2(480, 186 + n * 72, 640, 62)
		var rating = g.rating(place, n)
		var open = n <= g.deepest[place]
		var refused = g.refusers(rating)
		var half = g.party.filter(func(id): return id >= 0 and g.rate(id, rating) == .5)
		var ready = open and refused.is_empty()
		var hue = GOLD if ready else (RED if open else DIM)
		var status = "Rating %d" % rating
		if n == g.Layout.FLOORS:
			status += "   •   Boss"
		if not open:
			status += "   •   Locked until level %d is complete" % (n - 1)
		elif refused:
			status += "   •   Refused by " + g.names(refused)
		elif half:
			status += "   •   Half XP for " + g.names(half)
		else:
			status += "   •   Full XP"
		var hover = r.has_point(get_local_mouse_position())
		draw_rect(r, Color("304247") if hover and ready else Color("211d20"))
		draw_rect(r, hue, false, 1)
		label("[%d]   Level %d   •   %s" % [n, n, g.title(place, n)], r.position.x + 22, r.position.y + 27, 19, PAPER if ready else DIM)
		label(status, r.position.x + 22, r.position.y + 50, 15, hue)
		button(r, ["town", "level%d" % n], "")
	label("1–5   Choose a level     •     Esc   Back to the map", 800, 662, 16, CYAN, true)


# The stair of a completed level: go on, return, or keep exploring.
func onward_box():
	hits.clear()
	var n = g.depth + 1
	var risk = ""
	if g.carried > 0:
		risk = "%d gold carried   •   A fallen party loses %d%% of it" % [g.carried, roundi(g.WIPE_LOSS * 100)]
	# The last row is the risk, and the buttons sit well clear below it.
	var box = overlay(
		"Level %d complete" % n,
		[
			"Level %d is unlocked for every future visit." % (n + 1) if g.state.fresh else "Level %d is open." % (n + 1),
			"Go on as you stand, or return to Hearthwatch without penalty.",
			risk
		],
		78
	)
	var top = box.position.y + box.size.y - 52 - 40
	town_button(
		Rect2(size.x * .5 - 345, top, 210, 52), "Stay   •   Esc", "cancel",
		"Keep exploring this level   •   Come back to the stair to choose"
	)
	town_button(
		Rect2(size.x * .5 - 105, top, 210, 52), "Return   •   X", "return",
		"Back to Hearthwatch   •   No retreat penalty"
	)
	town_button(
		Rect2(size.x * .5 + 135, top, 210, 52), "Level %d   •   Enter" % (n + 1), "onward",
		"Level %d is generated fresh   •   Health, bars and supplies carry over" % (n + 1), CYAN
	)


func hero_art(r, face, tint = Color.WHITE):
	if face == 4:
		draw_texture_rect(ASH, r, false, tint)
	else:
		var uv = Vector2(1146 + face % 2 * 258, 625 + face / 2 * 150)
		art(r, Rect2(uv, Vector2(104, 118)), tint)


# What each class brings, so a player can see the gaps in a party.
const CLASS_NOTES = [
	"Front line   •   Axe and Bow   •   Guard takes the party’s blows   •   Crush",
	"Skirmisher   •   Daggers and Sling   •   Lunge breaks guard   •   Volley hits a group",
	"Caster   •   Bolt and Staff   •   Frost breaks guard   •   Flare burns the rear rank",
	"Healer   •   Smite and Mace   •   Mend heals 35   •   Grace heals 60",
	"Archer   •   Bow and Knives   •   Pierce   •   Volley hits a group"
]
const RACE_NOTES = ["Human • balanced", "Elf • +4 DEX, −2 STR", "Dwarf • +4 CON, −2 STR", "Halfling • +4 LCK, −2 STR"]
const SPOTS = ["Front left", "Front right", "Rear left", "Rear right"]


func guild():
	var z = minf(size.x / 1600., size.y / 900.)
	var offset = (size - Vector2(1600, 900) * z) * .5
	draw_rect(Rect2(Vector2.ZERO, size), DARK)
	draw_set_transform(offset, 0, Vector2(z, z))
	draw_texture_rect(TOWN, Rect2(0, 0, 1600, 900), false, Color(.42, .42, .47))
	panel(Rect2(80, 36, 1440, 827))
	label("HEARTHWATCH    /    GUILD HALL", 120, 97, 28, GOLD)
	label(
		"%d gold     •     %d gems     •     Roster %d / %d" % [g.gold, g.gems, g.careers.size(), g.ROSTER_CAP],
		890, 95, 18, PAPER, true
	)
	town_button(Rect2(1240, 58, 232, 52), "Esc   /   Return", "cancel")
	guild_party()
	guild_lists()
	if g.candidate >= 0:
		guild_recruit(g.recruits[g.candidate])
	elif g.member >= 0:
		guild_hero(g.member)
	guild_upgrades()
	var ready = g.party_ready()
	var note = "Changes save automatically"
	if not ready:
		note = "Recruit %d more to fill the party" % g.party.count(-1)
	label(g.message if g.notice > 0 else note, 800, 843, 17, CYAN, true)
	draw_set_transform(Vector2.ZERO)
	for h in hits:
		h[0] = Rect2(offset + h[0].position * z, h[0].size * z)


# Four places in marching order. The front pair takes most blows and the only
# ones short melee weapons can strike from.
func guild_party():
	var filled = 4 - g.party.count(-1)
	label("PARTY    /    %d OF 4" % filled, 122, 150, 19, GOLD)
	for pos in 4:
		var slot = g.order[pos]
		var id = g.party[slot]
		var at = Vector2(120 + pos * 300, 166)
		var r = Rect2(at, Vector2(284, 92))
		var picked = id >= 0 and id == g.member
		label(SPOTS[pos], at.x + 6, at.y + 112, 14, DIM)
		if id < 0:
			draw_rect(r, Color(0, 0, 0, .35))
			draw_rect(r, DIM, false, 1)
			label("Empty", r.get_center().x, at.y + 42, 19, DIM, true)
			label("Recruit below", r.get_center().x, at.y + 66, 14, DIM, true)
			continue
		var c = g.careers[id]
		panel(r, CYAN if picked else GOLD)
		hero_art(Rect2(at + Vector2(9, 8), Vector2(66, 76)), g.portrait_of(c))
		label(g.hero_name(id), at.x + 86, at.y + 30, 18)
		label("%s   •   Lv %d" % [g.CLASSES[c["class"]], g.level_of(c.xp)], at.x + 86, at.y + 55, 15, GOLD)
		var status = "%d / %d HP" % [g.hp[slot], g.HP[slot]]
		label("Perk ready" if g.pending_perk(id) else status, at.x + 86, at.y + 79, 14, CYAN)
		button(r, ["town", "member" + str(id)], "")
	var ready = g.party_ready()
	town_button(
		Rect2(1340, 166, 140, 92), "Embark" if ready else "%d / 4" % filled, "map",
		"Enter   •   Open the Reach map" if ready else "Fill all four places before leaving", CYAN if ready else DIM
	)


func guild_row(r, face, title, sub, cmd, picked, desc):
	panel(r, CYAN if picked else DIM)
	hero_art(Rect2(r.position + Vector2(8, 6), Vector2(40, r.size.y - 12)), face)
	label(title, r.position.x + 60, r.position.y + 24, 17)
	label(sub, r.position.x + 60, r.position.y + 45, 14, GOLD)
	button(r, ["town", cmd], desc)


# Today's recruits, then anyone hired but sitting out.
func guild_lists():
	label("RECRUITS    /    NEW FACES EACH DAY", 122, 310, 17, GOLD)
	if not g.recruits:
		label("No one else is looking for work today", 122, 345, 15, DIM)
	var full = g.careers.size() >= g.ROSTER_CAP
	for n in g.recruits.size():
		var c = g.recruits[n]
		var r = Rect2(120, 322 + n * 58, 470, 52)
		guild_row(
			r, g.portrait_of(c), c.name, "%s   •   %s" % [g.CLASSES[c["class"]], g.RACES[c.race]],
			"pool" + str(n), n == g.candidate, "Inspect " + c.name
		)
		chip(
			Rect2(r.end.x - 112, r.position.y + 11, 100, 30), "Recruit", ["town", "hire" + str(n)],
			"Hire %s for free" % c.name, not full, CYAN, 15
		)
	var bench = g.bench()
	if not bench:
		return
	var y = 322 + maxi(1, g.recruits.size()) * 58 + 18
	label("BENCH", 122, y, 17, GOLD)
	for k in bench.size():
		var id = bench[k]
		var c = g.careers[id]
		var r = Rect2(120 + k % 2 * 240, y + 12 + k / 2 * 56, 230, 50)
		guild_row(
			r, g.portrait_of(c), g.hero_name(id), "%s   •   Lv %d" % [g.CLASSES[c["class"]], g.level_of(c.xp)],
			"member" + str(id), id == g.member, "Manage " + g.hero_name(id)
		)


func attribute_row(values, primary, y, edit):
	for k in 7:
		var r = Rect2(630 + 113 * k, y, 105, 44)
		var text = "%s  %d" % [g.ATTRS[k], values[k]]
		if edit:
			town_button(r, text, g.ATTRS[k], "Spend a point", CYAN if k == primary else GOLD)
		else:
			panel(r, CYAN if k == primary else DIM)
			label(text, r.get_center().x, r.position.y + 29, 17, CYAN if k == primary else PAPER, true)


func detail_head(c, title, line):
	panel(Rect2(610, 296, 882, 360), DIM)
	hero_art(Rect2(630, 314, 104, 118), g.portrait_of(c))
	label(title, 752, 344, 26)
	label(line, 752, 374, 17, GOLD)
	label(CLASS_NOTES[c["class"]], 752, 404, 15, PAPER)


func guild_recruit(c):
	var hp = g.vitality(c)
	detail_head(c, c.name, "%s %s   •   %d HP   •   Level 1" % [g.RACES[c.race], g.CLASSES[c["class"]], hp])
	label(RACE_NOTES[c.race] + "   •   Cyan marks the primary attribute", 752, 428, 14, DIM)
	attribute_row(g.profile(c), g.PRIMARY[c["class"]], 452, false)
	var room = g.careers.size() < g.ROSTER_CAP
	var spot = g.party.find(-1)
	var where = "Joins the party, " + SPOTS[g.order.find(spot)].to_lower() if spot >= 0 else "Waits on the bench"
	label(where if room else "Roster full", 630, 540, 16, PAPER)
	town_button(
		Rect2(630, 568, 300, 64), "Recruit " + c.name, "hire" + str(g.candidate),
		"Basic recruits are free", CYAN if room else DIM
	)


func guild_hero(id):
	var c = g.careers[id]
	var slot = g.party.find(id)
	var edit = g.editable(id)
	var where = SPOTS[g.order.find(slot)] if slot >= 0 else "Bench"
	detail_head(
		c, g.draft_name + "_" if g.editing_name else g.hero_name(id),
		"%s %s   •   Lv %d   •   %d XP   •   %s" % [g.RACES[c.get("race", 0)], g.CLASSES[c["class"]], g.level_of(c.xp), c.xp, where]
	)
	var note = "Practice %d   •   Perks   /   %s" % [c.practice, ", ".join(c.perks) if c.get("perks", []) else "None yet"]
	if edit:
		note = "%s   •   Set locks on first expedition   •   %d points left" % [RACE_NOTES[c.get("race", 0)], 3 - c.get("bonus", []).size()]
	if g.editing_name:
		note = "Type a short name, then Enter to keep it or Esc to cancel"
	label(note, 752, 428, 14, DIM if not g.editing_name else CYAN)
	attribute_row(g.stats(id), g.PRIMARY[c["class"]], 446, edit)
	var y = 502
	if g.pending_perk(id):
		for j in 3:
			var perk = g.offers(id)[j]
			town_button(Rect2(630 + j * 214, y, 206, 50), perk, perk, g.PERKS[perk])
		if not c.get("rerolled", false):
			town_button(Rect2(1272, y, 200, 50), "Reroll once", "reroll")
	else:
		var x = 630
		for b in [["Rename", "name", "Type a new name"]] + ([
			["Race", "race", "Cycle race"], ["Portrait", "portrait", "Next portrait"],
			["Set 1", "roll0", ""], ["Set 2", "roll1", ""], ["Set 3", "roll2", ""], ["Reset", "refund", "Refund attribute points"]
		] if edit else []):
			var picked = b[1] == "roll%d" % c.get("roll", 0)
			town_button(Rect2(x, y, 113 if edit else 160, 50), b[0], b[1], b[2], CYAN if picked else GOLD)
			x += (113 if edit else 160) + 6
		if not edit:
			label("Next perk at level %d   •   %d XP to go" % [2 + c.get("perks", []).size(), g.to_next(c.xp)], 812, 533, 16, DIM)
	y = 576
	if slot >= 0:
		label("Move to", 630, y + 34, 16, PAPER)
		for pos in 4:
			var here = g.order[pos] == slot
			chip(Rect2(712 + pos * 140, y + 9, 132, 38), SPOTS[pos], ["town", "pos" + str(pos)],
				"Trade places in the marching order", not here, CYAN if here else GOLD, 15)
		chip(Rect2(1290, y + 9, 182, 38), "Move to bench", ["town", "bench"], "Free this place for someone else", true, GOLD, 15)
	elif not g.party_ready():
		town_button(Rect2(630, y, 300, 58), "Join the party", "join", "", CYAN)
	else:
		label("Replace", 630, y + 34, 16, PAPER)
		for pos in 4:
			var other = g.party[g.order[pos]]
			chip(Rect2(712 + pos * 190, y + 9, 182, 38), g.hero_name(other), ["town", "replace" + str(g.order[pos])],
				"%s takes %s’s place" % [g.hero_name(id), g.hero_name(other)], true, GOLD, 15)


func guild_upgrades():
	label("SETTLEMENT UPGRADES", 612, 690, 17, GOLD)
	for n in 3:
		var x = 610 + n * 297
		var unlocked = g.milestone(n)
		panel(Rect2(x, 702, 288, 116), CYAN if n in g.upgrades else DIM)
		label(g.BUILDINGS[n], x + 144, 730, 18, PAPER, true)
		label(["Bench earns 50% XP", "Draughts restore 55 HP", "A gem, sockets for +2"][n], x + 144, 754, 14, GOLD, true)
		var r = Rect2(x + 16, 766, 256, 40)
		if n == 2 and n in g.upgrades:
			town_button(r, "Socket selected relic", "socket")
		elif n in g.upgrades or not unlocked:
			label("Active" if unlocked else "Opens after " + ["a dungeon’s level 1", "Pump House", "Kiln or Vault"][n], x + 144, 792, 14, CYAN if unlocked else DIM, true)
		else:
			town_button(r, "Upgrade   •   %d gold" % g.PRICES[n], "build" + str(n))


func settlement():
	var frame = Vector2(1600, 900)
	var z = minf(size.x / frame.x, size.y / frame.y)
	var offset = (size - frame * z) * .5
	draw_rect(Rect2(Vector2.ZERO, size), DARK)
	draw_set_transform(offset, 0, Vector2(z, z))
	draw_texture_rect(TOWN, Rect2(Vector2.ZERO, frame), false)
	panel(Rect2(8, 8, 435, 60))
	label("Hearthwatch", 27, 48, 30)
	label("Day " + str(g.day), 336, 46, 21, GOLD)
	panel(Rect2(1158, 8, 436, 60))
	label(
		"Seed %d     •     %d gold     •     %d draughts" % [g.world_seed, g.gold, g.potions],
		1376,
		46,
		18,
		PAPER,
		true
	)
	var buildings = [
		[Rect2(145, 113, 577, 296), "guild", "Guild Hall   •   Recruit adventurers and manage the party"],
		[Rect2(940, 166, 399, 344), "rest", "Inn   •   Free rest restores health, energy and stress"],
		[Rect2(1074, 535, 469, 206), "repair", "Blacksmith   •   %d metal available   •   Repair for %d gold after metal" % [g.materials, maxi(0, g.wear - 5 * g.materials)]]
	]
	for b in buildings:
		button(b[0], ["town", b[1]], b[2])
	town_button(Rect2(520, 15, 263, 45), "General Store   •   10g", "buy", "Buy a healing draught")
	town_button(
		Rect2(798, 15, 251, 45),
		"Infirmary   •   15g",
		"heal",
		"Heal the active party and clear injuries without resting"
	)
	var guild_title = "G   /   Guild Hall"
	if not g.party_ready():
		guild_title = "G   /   Recruit party   •   %d / 4" % (4 - g.party.count(-1))
	elif range(g.careers.size()).any(g.pending_perk):
		guild_title = "G   /   Choose perks"
	town_button(Rect2(579, 736, 442, 49), guild_title, "guild", "Recruits, party, perks and settlement upgrades", CYAN)
	panel(Rect2(524, 548, 552, 181))
	label(
		"SALTGLASS REACH     /     %d OF %d OPEN" % [g.routes().size(), g.PLACES.size()],
		800,
		581,
		19,
		CYAN,
		true
	)
	for i in 4:
		var pos = Vector2(544 + i * 130, 596)
		if g.party[i] < 0:
			draw_rect(Rect2(pos, Vector2(53, 60)), DIM, false, 1)
			label("Empty", pos.x + 61, pos.y + 34, 16, DIM)
			continue
		hero_art(Rect2(pos, Vector2(53, 60)), g.face(i))
		label(g.HEROES[i], pos.x + 61, pos.y + 21, 16)
		label(
			str(g.hp[i]) + "/" + str(g.HP[i]), pos.x + 61, pos.y + 47, 15, CYAN if g.hp[i] else RED
		)
	label(
		(
			"Party Lv %s    •    Fatigue %d%%    •    Gear %d%%"
			% [party_levels(), g.fatigue, 100 - g.wear]
		),
		800,
		686,
		16,
		GOLD,
		true
	)
	var bench = g.bench().map(g.hero_name)
	var reserve = "Recruit four adventurers at the Guild Hall"
	if g.party_ready():
		reserve = ("Bench   •   " + ", ".join(bench)) if bench else "Roster %d / %d" % [g.careers.size(), g.ROSTER_CAP]
	label(reserve, 800, 713, 16, PAPER if g.party_ready() else GOLD, true)
	panel(Rect2(5, 793, 1590, 103))
	town_button(Rect2(22, 815, 194, 60), "New seed", "seed", "Start a new expedition")
	label(tip if tip else (g.message if g.notice > 0 else g.report), 764, 838, 20, PAPER, true)
	label(
		(
			"I   Party    /    F5   Save    /    F9   Load        •        "
			+ ("No relics yet" if not g.bag else ", ".join(g.bag))
		),
		764,
		872,
		16,
		GOLD,
		true
	)
	var ready = g.party_ready()
	town_button(
		Rect2(1288, 815, 278, 60), "Reach map" if ready else "Party not ready",
		"map", "Enter   •   Choose a location and set automatic salvage" if ready else g.RECRUIT_HINT, CYAN if ready else DIM
	)
	draw_set_transform(Vector2.ZERO)
	# The settlement is authored against a fixed aspect ratio.
	for h in hits:
		h[0] = Rect2(offset + h[0].position * z, h[0].size * z)


func confirm_box():
	hits.clear()
	var lines = []
	match g.dialog:
		"leave":
			lines = [
				"Retreat to Hearthwatch?",
				"%s is unfinished. Gain stress, fatigue and gear wear." % g.place_name(),
				"Keep what you found. The next visit is generated fresh."
			]
		"seed":
			lines = [
				"Start a new expedition?",
				"Replace current progress. Type a seed or keep this one.",
				"Seed    " + g.seed_text + "▏"
			]
	overlay(lines[0], [lines[1], lines[2], "", ""])
	town_button(
		Rect2(size * .5 + Vector2(-230, 55), Vector2(210, 52)), "Cancel   •   Esc", "cancel"
	)
	town_button(
		Rect2(size * .5 + Vector2(20, 55), Vector2(210, 52)),
		"Confirm   •   Enter",
		"confirm",
		"",
		CYAN
	)


func dungeon_map(big):
	var across = g.state.plan.size()
	var scale_px = 585 / across if big else 13
	var c = size * .5 if big else Vector2(size.x - 126, 139)
	var span = scale_px * 15
	if big:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, .76))
		panel(Rect2(c - Vector2(450, 392), Vector2(900, 784)))
		label(("Level %d   /   " % (g.depth + 1) if g.dungeon in g.STARTS else "") + g.zone(), c.x, c.y - 339, 28, GOLD, true)
		# Generated levels name their objective items in their dungeon's words.
		# Authored vaults and arenas have none to show.
		var items = ""
		if g.state.has("words"):
			items = "K %s    P %s    × Gate    " % [g.state.words.key_mark, g.state.words.seal_mark]
		label(
			"▲ Entrance    ▼ Stair on    ◆ Treasure    " + items + "• Enemy",
			c.x,
			c.y + 329,
			18,
			PAPER,
			true
		)
		label("Click a tile to mark it    /    M   Close map", c.x, c.y + 368, 18, CYAN, true)
	else:
		panel(Rect2(c - Vector2.ONE * (span / 2. + 9), Vector2.ONE * (span + 18)))
	# The corner map follows the party. The full map shows the whole floor.
	var center = Vector2i(across / 2, across / 2)
	if not big and across > 15:
		center = g.tile.clamp(Vector2i(7, 7), Vector2i(across - 8, across - 8))
	var window = Rect2i(center - Vector2i(7, 7), Vector2i(15, 15)) if not big else Rect2i(0, 0, across, across)
	var symbols = {
		"key": "K", "plate": "P", "door": "×", "up": "▲", "down": "▼", "chest": "◆", "secret": "◆"
	}
	for p in g.seen:
		if not window.has_point(p):
			continue
		var pt = c + Vector2(p - center) * scale_px
		# Corridors read darker than the rooms they join.
		draw_rect(
			Rect2(pt - Vector2.ONE * (scale_px * .5), Vector2.ONE * (scale_px - 1)),
			Color("54402f") if g.cells.link_of.has(p) else Color("79604b")
		)
		if g.state.pins.has(p):
			draw_rect(
				Rect2(pt - Vector2.ONE * scale_px * .48, Vector2.ONE * (scale_px - 1)),
				CYAN,
				false,
				2
			)
		var mark = g.state.marks.get(p, "")
		if g.dungeon == "Beacon Stair" and mark in ["up", "down"]:
			mark = "up" if mark == "down" else "down"
		if mark and (mark != "secret" or g.state.secret):
			label(symbols[mark], pt.x, pt.y + (scale_px * .19 if big else 5), maxi(13, scale_px * .56), GOLD, true)
	if aim_tile != null:
		for p in g.blast_area(aim_tile).filter(window.has_point):
			var point = c + Vector2(p - center) * scale_px
			draw_rect(
				Rect2(point - Vector2.ONE * scale_px * .5, Vector2.ONE * scale_px),
				Color(1, .45, .1, .85)
			)
	for e in g.enemies:
		if e.hp > 0 and g.seen.has(e.tile) and e.tile.distance_to(g.tile) < 4 and window.has_point(e.tile):
			draw_circle(c + Vector2(e.tile - center) * scale_px, scale_px * .33, RED)
	var pt = c + Vector2(g.tile - center) * scale_px
	var d = Vector2(g.Cells.DIR[g.facing]) * scale_px * .57
	var side = d.rotated(PI / 2) * .7
	draw_colored_polygon([pt + d, pt - d + side, pt - d * .45, pt - d - side], CYAN)


func draw_sheet():
	var c = size * .5
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, .82))
	panel(Rect2(c - Vector2(527, 345), Vector2(1054, 690)))
	label("Expedition roster", c.x, c.y - 285, 32, GOLD, true)
	label(
		(
			"Fatigue %d%%    •    Gear %d%%    •    %d draughts    •    %d smoke    •    %d gold"
			% [g.fatigue, 100 - g.wear, g.potions, g.smoke, g.gold]
		),
		c.x,
		c.y - 238,
		19,
		PAPER,
		true
	)
	for i in 4:
		var id = g.identity(i)
		var career = g.careers[id]
		var y = c.y - 196 + i * 78
		var idx = g.equipment[id]
		var st = g.stats(id)
		var r = Rect2(c.x - 490, y, 980, 69)
		panel(r, CYAN if i == g.focused else Color("855939"))
		button(r, ["focus", i], "Select " + g.HEROES[i])
		label(
			(
				"%d   %s    /    %s    •    Lv %d    •    %d XP"
				% [i + 1, g.HEROES[i], g.CLASSES[career["class"]], g.level_of(career.xp), career.xp]
			),
			c.x - 470,
			y + 26,
			19
		)
		label(
			(
				"Practice %d     Stress %d     " % [career.practice, career.stress]
				+ ("Injury −%d max HP" % career.injury if career.injury else "Healthy")
			),
			c.x - 470,
			y + 52,
			16,
			GOLD
		)
		label("STR %d  DEX %d  CON %d  INT %d  WIS %d  CHA %d  LCK %d" % st, c.x - 38, y + 25, 15)
		label(item_name(idx), c.x - 38, y + 53, 17, CYAN)
	label(
		"Relics   /   " + ("None collected" if g.items.is_empty() else "      ".join(g.bag)),
		c.x,
		c.y + 163,
		20,
		GOLD,
		true
	)
	var belt = g.supplies[g.identity(g.focused)]
	label(g.HEROES[g.focused] + "   /   Consumables", c.x - 251, c.y + 220, 18, GOLD, true)
	for slot in 2:
		var item = belt[slot] if belt[slot] else "Empty"
		chip(
			Rect2(c + Vector2(-108 + slot * 211, 190), Vector2(199, 46)),
			"%d    %s" % [slot + 1, item], ["assign", g.focused, slot],
			"Click to change assignment", not g.engaged, CYAN, 17
		)
	label("Equipment locked in combat" if g.engaged else "Click a slot to cycle Draught, Smoke or Empty   •   Supplies are shared",
		c.x, c.y + 268, 16, PAPER, true)
	label("1–4   Select hero     •     Enter   Cycle relic     •     I   Close", c.x, c.y + 311, 17, CYAN, true)


func item_name(idx):
	if idx < 0:
		return "No relic"
	var item = g.items[idx]
	return "%s   +%d %s" % [item.name, item.power, "armor" if item.guard else ("bow/sling" if item.name == "Sunstring" else "damage")]
