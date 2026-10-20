extends Node
## Persistent state for the current run (hero HP, gold, gear, items, cantrips, boons, curses,
## the floor map and where the party is on it).
## Only the host mutates it; every change is pushed to all peers with _sync.

signal changed

const MapGen = preload("res://scripts/map/map_gen.gd")

var active := false
var floor_num := 1
## [{"id", "owner", "name", "class", "hp", "gold", "equipment": {slot: id}, "items": [],
##   "cantrips": [], "boons": [], "curses": []}]
var heroes: Array = []
## Floor map nodes: [{"id", "row", "col", "x", "y", "type", "next": [ids]}] (see map_gen.gd)
var map: Array = []
## Node the party is standing on (-1 = floor entrance, before the first room).
var map_node := -1
var visited: Array = []


func host_start(roster: Array) -> void:
	heroes.clear()
	for r in roster:
		var cls: Dictionary = Data.CLASSES[r["class"]]
		var h := {
			"id": r.id, "owner": r.owner, "name": r.name, "class": r["class"],
			"hp": 0, "gold": 0,
			"equipment": {"weapon": "", "armor": "", "trinket": ""},
			"items": cls.items.duplicate(), "cantrips": cls.cantrips.duplicate(),
			"boons": [], "curses": [],
		}
		h.hp = stats(h).hp
		heroes.append(h)
	floor_num = 1
	_new_floor()
	active = true
	sync()


func _new_floor() -> void:
	var rng := RandomNumberGenerator.new()
	if Net.args.has("seed"):
		rng.seed = int(Net.args["seed"]) + floor_num
	else:
		rng.randomize()
	map = MapGen.generate(floor_num, rng)
	map_node = -1
	visited = []


func end_run() -> void:
	active = false
	heroes.clear()
	map.clear()


func hero(id: int) -> Dictionary:
	for h in heroes:
		if h.id == id:
			return h
	return {}


# ---------------------------------------------------------------- map

func node(id: int) -> Dictionary:
	for n in map:
		if n.id == id:
			return n
	return {}


func current_node() -> Dictionary:
	return node(map_node)


func current_node_type() -> String:
	return current_node().get("type", "combat")


## Node ids the party can move to next.
func reachable() -> Array:
	if map_node < 0:
		return map.filter(func(n): return n.row == 0).map(func(n): return n.id)
	return current_node().get("next", [])


## Encounter kind for combat.gd: normal | elite | boss.
func encounter_kind() -> String:
	match current_node_type():
		"elite": return "elite"
		"boss": return "boss"
	return "normal"


## Host: move the party onto a node. The caller then sends everyone to its scene.
func enter_node(id: int) -> void:
	map_node = id
	visited.append(id)
	sync()


func node_scene() -> String:
	return Data.node_type(current_node_type()).scene


# ---------------------------------------------------------------- stats & modifiers

func modifiers(h: Dictionary) -> Array:
	var out: Array = []
	for id in h.get("boons", []) + h.get("curses", []):
		out.append(Data.modifier(id))
	return out


## Class base stats plus equipment, boons and curses.
func stats(h: Dictionary) -> Dictionary:
	var s: Dictionary = Data.CLASSES[h["class"]].stats.duplicate()
	for slot in h.equipment:
		var eq_id: String = h.equipment[slot]
		if eq_id != "":
			var bonus: Dictionary = Data.EQUIPMENT[eq_id].stats
			for k in bonus:
				s[k] = s.get(k, 0) + bonus[k]
	var mods := modifiers(h)
	for m in mods:
		for k in m.get("stats", {}):
			s[k] = s.get(k, 0) + m.stats[k]
	for m in mods:
		for k in m.get("stat_mult", {}):
			s[k] = int(round(s.get(k, 0) * m.stat_mult[k]))
	s.hp = maxi(1, s.hp)
	s.def = maxi(0, s.def)
	s.spd = maxi(1, s.spd)
	return s


## QTE speed multiplier from boons/curses (higher = harder).
func qte_speed(hero_id: int) -> float:
	var mult := 1.0
	for m in modifiers(hero(hero_id)):
		mult *= m.get("qte_speed", 1.0)
	return mult


func start_sp_fraction(h: Dictionary) -> float:
	var f := 1.0
	for m in modifiers(h):
		f = minf(f, m.get("start_sp", 1.0))
	return f


func post_combat_heal(h: Dictionary) -> float:
	var f := 0.0
	for m in modifiers(h):
		f += m.get("post_combat_heal", 0.0)
	return f


## Change gear/modifiers while keeping HP sensible: max HP gains also heal, losses clamp.
func _change_max_hp(h: Dictionary, change: Callable) -> void:
	var old_max: int = stats(h).hp
	change.call()
	var new_max: int = stats(h).hp
	h.hp = clampi(h.hp + maxi(0, new_max - old_max), 1, new_max)


## Host: apply a reward the player picked. reward = {"type": equipment|item|cantrip, "id": String}
func apply_reward(hero_id: int, reward: Dictionary) -> void:
	var h := hero(hero_id)
	if h.is_empty():
		return
	match reward.get("type", ""):
		"equipment":
			var eq: Dictionary = Data.EQUIPMENT[reward.id]
			_change_max_hp(h, func(): h.equipment[eq.slot] = reward.id)
		"item":
			h.items.append(reward.id)
		"cantrip":
			if not h.cantrips.has(reward.id):
				h.cantrips.append(reward.id)


func add_boon(hero_id: int, id: String) -> void:
	var h := hero(hero_id)
	if not h.is_empty() and Data.BOONS.has(id) and not h.boons.has(id):
		_change_max_hp(h, func(): h.boons.append(id))


func add_curse(hero_id: int, id: String) -> void:
	var h := hero(hero_id)
	if not h.is_empty() and Data.CURSES.has(id) and not h.curses.has(id):
		_change_max_hp(h, func(): h.curses.append(id))


## Removes a curse (the oldest one if id is empty). Returns the removed id, or "".
func remove_curse(hero_id: int, id := "") -> String:
	var h := hero(hero_id)
	if h.is_empty() or h.curses.is_empty():
		return ""
	if id == "":
		id = h.curses[0]
	if not h.curses.has(id):
		return ""
	_change_max_hp(h, func(): h.curses.erase(id))
	return id


## Heal a fraction of max HP. Returns HP actually gained.
func heal(h: Dictionary, fraction: float) -> int:
	var max_hp: int = stats(h).hp
	var before: int = h.hp
	h.hp = mini(max_hp, h.hp + int(round(max_hp * fraction)))
	return h.hp - before


## Non-lethal damage from events (never below 1 HP). Returns HP actually lost.
func hurt(h: Dictionary, fraction: float) -> int:
	var before: int = h.hp
	h.hp = maxi(1, h.hp - int(round(stats(h).hp * fraction)))
	return before - h.hp


func sync() -> void:
	if Net.is_host():
		_sync.rpc(heroes, floor_num, map, map_node, visited, active)


@rpc("authority", "call_local", "reliable")
func _sync(h: Array, f: int, m: Array, at: int, v: Array, is_active: bool) -> void:
	heroes = h
	floor_num = f
	map = m
	map_node = at
	visited = v
	active = is_active
	changed.emit()
