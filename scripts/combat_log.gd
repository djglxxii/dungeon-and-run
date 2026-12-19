extends RefCounted

# One JSON line per fight. Keep only values here, never live combat objects.
var path = ""
var fight = {}
var ids = {}


func party(g):
	var snapshot = {}
	for i in 4:
		var id = g.identity(i)
		var item = g.equipment[id]
		snapshot[g.HEROES[i]] = {
			"hp": g.hp[i], "max": g.HP[i], "mana": g.mana[i], "stamina": g.energy[i],
			"weapon": g.weapon(i), "slot": g.order.find(i), "bonus": g.attack_bonus(i),
			"relic": g.items[item] if item >= 0 else null,
			"slots": g.supplies[id].duplicate(),
			"career": g.careers[id].duplicate()
		}
	return snapshot


func begin(g, entries):
	if path.is_empty():
		return
	ids.clear()
	fight = {
		"version": 1, "utc": Time.get_datetime_string_from_system(true) + "Z",
		"seed": g.world_seed, "outing": g.outing, "day": g.day,
		"dungeon": g.dungeon, "floor": g.depth + 1, "zone": g.zone(),
		"tile": [g.tile.x, g.tile.y], "surprise": g.surprise,
		"wear": g.wear, "fatigue": g.fatigue, "potions": g.potions,
		"party": party(g), "foes": {}, "initiative": [], "events": []
	}
	for entry in entries:
		fight.initiative.append(name_of(g, entry.foe) if entry.has("foe") else g.HEROES[entry.hero])


# Number monsters separately even when several of one kind share a tile.
func name_of(g, unit):
	if unit is String:
		return unit
	var id = unit.sprite.get_instance_id()
	if not ids.has(id):
		var kind = g.NAMES[unit.kind]
		var key = "%s #%d" % [kind, ids.size() + 1]
		ids[id] = key
		fight.foes[key] = {
			"kind": kind, "hp": unit.hp, "max": unit.max, "guard": unit.guard,
			"joined": g.round_no, "summoned": unit.reward < 0
		}
	return ids[id]


func event(g, type, actor, target = "", details = {}):
	if fight.is_empty():
		return
	var row = {"round": g.round_no, "type": type, "actor": name_of(g, actor)}
	if target:
		row.target = name_of(g, target)
	row.merge(details)
	fight.events.append(row)


func finish(g, outcome):
	if fight.is_empty():
		return
	fight.outcome = outcome
	fight.rounds = g.round_no
	fight.end_party = party(g)
	fight.potions_used = fight.potions - g.potions
	var file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file:
		file.seek_end()
		file.store_line(JSON.stringify(fight))
		file.flush()
	if not file or file.get_error() != OK:
		push_warning("Could not write combat log to " + path)
	fight = {}
	ids.clear()
