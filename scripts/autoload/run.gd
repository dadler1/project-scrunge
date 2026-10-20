extends Node
## Persistent state for the current run (hero HP, gold, gear, skills, items, cantrips, boons,
## curses) and where the party is on the floor (which step, which doors are on offer).
## Only the host mutates it; every change is pushed to all peers with _sync.

signal changed

var active := false
var floor_num := 1
## [{"id", "owner", "name", "class", "hp", "gold", "equipment": {slot: id}, "skills": [],
##   "items": [], "cantrips": [], "boons": [], "curses": []}]
var heroes: Array = []
## Rooms entered so far this floor (0 = at the floor entrance).
var floor_step := 0
## Kinds of door offered for the next step (see Data.DOORS). Unknown doors stay unknown.
var doors: Array = []
## The room the party is in now (combat, elite, boss, shop, rest, trap, curse, boon, puzzle).
var room := ""
## Short notes shown on the next door screen, e.g. newly unlocked cantrips.
var news: Array = []

var _rng := RandomNumberGenerator.new()


func host_start(roster: Array) -> void:
	heroes.clear()
	for r in roster:
		var cls: Dictionary = Data.CLASSES[r["class"]]
		var h := {
			"id": r.id, "owner": r.owner, "name": r.name, "class": r["class"],
			"hp": 0, "gold": 0,
			"equipment": {"weapon": "", "armor": "", "trinket": ""},
			"skills": cls.skills.duplicate(), "items": cls.items.duplicate(), "cantrips": [],
			"boons": [], "curses": [],
		}
		h.hp = stats(h).hp
		heroes.append(h)
	if Net.args.has("seed"):
		_rng.seed = int(Net.args["seed"])
	else:
		_rng.randomize()
	floor_num = 1
	floor_step = 0
	room = ""
	news = []
	roll_doors()
	active = true
	sync()


func end_run() -> void:
	active = false
	heroes.clear()
	doors.clear()


func hero(id: int) -> Dictionary:
	for h in heroes:
		if h.id == id:
			return h
	return {}


# ---------------------------------------------------------------- floor progress

## Host: roll the doors for the next step. The last step before the boss always offers rest.
func roll_doors() -> void:
	var step := floor_step + 1
	if step > Data.FLOOR_STEPS:
		doors = ["boss"]
		return
	var count := 2 if step == 1 else _rng.randi_range(2, 3)
	var pool := {}
	for k in Data.DOOR_WEIGHTS:
		if step >= Data.DOOR_MIN_STEP.get(k, 1):
			pool[k] = Data.DOOR_WEIGHTS[k]
	doors = []
	if step == Data.FLOOR_STEPS:
		doors.append("rest")
		pool.erase("rest")
	while doors.size() < count and not pool.is_empty():
		var k := _weighted(pool)
		doors.append(k)
		pool.erase(k)
	_shuffle(doors)


## Host: go through one of the offered doors. Unknown doors reveal their room here.
func enter_door(index: int) -> void:
	var kind: String = doors[index]
	room = kind
	if kind == "unknown":
		room = _weighted(Data.UNKNOWN_TYPES)
		Progress.add("unknown_rooms")
	if kind != "boss":
		floor_step += 1
	doors = []
	sync()


## Host: debug jump into a room of a given type.
func enter_room(type: String) -> void:
	room = type
	floor_step = maxi(floor_step, 1)
	doors = []
	sync()


## Host: after a room is cleared, offer the next doors.
func next_step() -> void:
	room = ""
	roll_doors()
	sync()


func is_boss_next() -> bool:
	return doors == ["boss"]


func room_scene() -> String:
	return Data.ROOM_SCENES.get(room, Data.ROOM_SCENES.combat)


## Encounter kind for combat.gd: normal | elite | boss.
func encounter_kind() -> String:
	match room:
		"elite": return "elite"
		"boss": return "boss"
	return "normal"


func _weighted(weights: Dictionary) -> String:
	var total := 0
	for k in weights:
		total += weights[k]
	var roll := _rng.randi_range(0, total - 1)
	for k in weights:
		roll -= weights[k]
		if roll < 0:
			return k
	return weights.keys()[0]


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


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


func meets(h: Dictionary, req: Dictionary) -> bool:
	return req.is_empty() or stats(h).get(req.stat, 0) >= req.min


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


func equip(hero_id: int, eq_id: String) -> void:
	var h := hero(hero_id)
	if not h.is_empty() and Data.EQUIPMENT.has(eq_id):
		_change_max_hp(h, func(): h.equipment[Data.EQUIPMENT[eq_id].slot] = eq_id)


## Learn a cantrip. Heroes hold at most Data.MAX_CANTRIPS: when full, `replace` names the one
## to forget. Returns false if it couldn't be learned.
func add_cantrip(hero_id: int, id: String, replace := "") -> bool:
	var h := hero(hero_id)
	if h.is_empty() or not Data.CANTRIPS.has(id) or h.cantrips.has(id):
		return false
	if h.cantrips.size() >= Data.MAX_CANTRIPS:
		if not h.cantrips.has(replace):
			return false
		h.cantrips[h.cantrips.find(replace)] = id
	else:
		h.cantrips.append(id)
	return true


## Replace a basic skill with one of its evolutions.
func evolve_skill(hero_id: int, from: String, to: String) -> bool:
	var h := hero(hero_id)
	if h.is_empty() or not h.skills.has(from) or not Data.ability(from).get("evolves", []).has(to):
		return false
	h.skills[h.skills.find(from)] = to
	return true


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


## Weighted random item id (common > uncommon > rare).
func roll_item() -> String:
	var rarity := _weighted(Data.RARITY_WEIGHTS)
	var pool: Array = Data.ITEMS.filter(func(i): return Data.ITEM_RARITY[i] == rarity)
	return pool[_rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else Data.ITEMS[0]


func sync() -> void:
	if Net.is_host():
		_sync.rpc(heroes, floor_num, floor_step, doors, room, news, active)


@rpc("authority", "call_local", "reliable")
func _sync(h: Array, f: int, step: int, d: Array, r: String, n: Array, is_active: bool) -> void:
	heroes = h
	floor_num = f
	floor_step = step
	doors = d
	room = r
	news = n
	active = is_active
	changed.emit()
