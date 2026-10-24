extends Node
## Persistent state for the current run (hero HP, coins, equipped gear, bag, cantrips,
## evolved abilities, boons, curses) and where the party is on the floor (which step, which
## doors are on offer). Only the host mutates it; every change is pushed to all peers with
## _sync. Players change their bags through request_bag(), which the host validates.

signal changed

var active := false
var floor_num := 1
## [{"id", "owner", "name", "class", "hp", "coins" (in copper), "equipment": {slot: id},
##   "bag": [Data.BAG_SIZE item/gear ids, "" = empty], "cantrips": [], "evolved": {ability: evolved},
##   "boons": [], "curses": []}]
## Abilities aren't stored: two come from the class and two from the equipped weapon (abilities()).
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
		var kit: Array = r.get("kit", cls.kit)
		var h := {
			"id": r.id, "owner": r.owner, "name": r.name, "class": r["class"],
			"hp": 0, "coins": int(Net.args.get("coins", "0")),  # --coins=<copper>: debug money
			"equipment": {"weapon": "", "armor": "", "trinket": ""},
			"bag": [], "cantrips": [], "evolved": {}, "boons": [], "curses": [],
		}
		for i in Data.BAG_SIZE:
			h.bag.append("")
		# The starting kit (Party Setup): the first piece of gear for each slot is worn, the rest
		# goes in the bag.
		for item in kit:
			var slot: String = Data.EQUIPMENT.get(item, {}).get("slot", "")
			if slot != "" and h.equipment[slot] == "":
				h.equipment[slot] = item
			else:
				give_item(h, item)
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


## Class base stats plus equipment, boons and curses, and the derived ATK:
## weapon damage + POW x the weapon's speed factor (bare hands: POW x0.5), plus flat ATK
## bonuses (e.g. Might), times any ATK multiplier (e.g. Withered).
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
	var atk_mult := 1.0
	for m in mods:
		for k in m.get("stat_mult", {}):
			if k == "atk":
				atk_mult *= m.stat_mult[k]  # ATK is derived below
			else:
				s[k] = int(round(s.get(k, 0) * m.stat_mult[k]))
	s.hp = maxi(1, s.hp)
	for k in ["def", "pres", "mres", "pow", "int", "dex"]:
		s[k] = maxi(0, s.get(k, 0))
	s.spd = maxi(1, s.spd)
	var atk_bonus: int = s.get("atk", 0)
	var w: Dictionary = Data.EQUIPMENT.get(h.equipment.get("weapon", ""), {})
	var base: float = s.pow * 0.5 if w.is_empty() else w.dmg + s.pow * Data.WEAPON_SPEEDS[w.speed]
	s.atk = maxi(0, int(round((base + atk_bonus) * atk_mult)))
	return s


func weapon_type(h: Dictionary) -> String:
	return Data.EQUIPMENT.get(h.equipment.get("weapon", ""), {}).get("type", "unarmed")


## Unevolved ability ids: the class's two plus the weapon's two.
func base_abilities(h: Dictionary) -> Array:
	var wt: Dictionary = Data.WEAPON_TYPES.get(weapon_type(h), Data.WEAPON_TYPES.unarmed)
	return Data.CLASSES[h["class"]].abilities + wt.abilities


## Basic abilities that can still evolve (the boss's reward, the Rest Site's Train).
func evolvable_abilities(h: Dictionary) -> Array:
	var evolved: Dictionary = h.get("evolved", {})
	return base_abilities(h).filter(func(s): return Data.action(s).has("evolves") and not evolved.has(s))


## The abilities a hero can use right now, with evolutions applied.
func abilities(h: Dictionary) -> Array:
	return base_abilities(h).map(func(sk): return h.get("evolved", {}).get(sk, sk))


## Consumable items in the bag (combat's "Items" menu).
func items(h: Dictionary) -> Array:
	return h.bag.filter(func(id): return id != "" and not Data.is_gear(id))


func meets(h: Dictionary, req: Dictionary) -> bool:
	return req.is_empty() or stats(h).get(req.stat, 0) >= req.min


## QTE speed multiplier for an event stat check (trap disarm, boon): normal at req.min, each
## point above is Data.STAT_CHECK_STEP slower (easier), each point below faster (harder).
func check_qte_speed(h: Dictionary, req: Dictionary) -> float:
	if req.is_empty():
		return 1.0
	var diff: int = stats(h).get(req.stat, 0) - req.min
	return clampf(1.0 - Data.STAT_CHECK_STEP * diff, 0.4, 2.0)


## QTE speed multiplier from boons/curses (higher = harder).
func qte_speed(hero_id: int) -> float:
	var mult := 1.0
	for m in modifiers(hero(hero_id)):
		mult *= m.get("qte_speed", 1.0)
	return mult


## QTE speed multiplier from DEX, for the hero's own ability, Revive and trap-disarm
## QTEs (not defenses): each point above Data.DEX_BASE is DEX_QTE_STEP slower, below is faster.
func dex_qte_speed(hero_id: int) -> float:
	var h := hero(hero_id)
	if h.is_empty():
		return 1.0
	var dex: int = stats(h).get("dex", Data.DEX_BASE)
	return clampf(1.0 - Data.DEX_QTE_STEP * (dex - Data.DEX_BASE), 0.5, 1.5)


func start_mana_fraction(h: Dictionary) -> float:
	var f := 1.0
	for m in modifiers(h):
		f = minf(f, m.get("start_mana", 1.0))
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


## Put an item or piece of gear into the first free bag slot. Returns false if the bag is full.
func give_item(h: Dictionary, id: String) -> bool:
	var i: int = h.bag.find("")
	if i < 0:
		return false
	h.bag[i] = id
	return true


## New gear (loot, shop): wear it if that slot is free, otherwise it goes in the bag. A full bag
## sells it on the spot. Returns a short note for logs.
func add_gear(hero_id: int, eq_id: String) -> String:
	var h := hero(hero_id)
	if h.is_empty() or not Data.EQUIPMENT.has(eq_id):
		return ""
	var slot: String = Data.EQUIPMENT[eq_id].slot
	if h.equipment.get(slot, "") == "":
		_change_max_hp(h, func(): h.equipment[slot] = eq_id)
		return "equipped"
	if give_item(h, eq_id):
		return "in the bag"
	h.coins += Data.sell_price(eq_id)
	return "bag full, sold for %dg" % Data.sell_price(eq_id)


## After a fight: keep only the consumables that weren't used.
func set_items_after_combat(h: Dictionary, remaining: Array) -> void:
	var left := remaining.duplicate()
	for i in h.bag.size():
		var id: String = h.bag[i]
		if id == "" or Data.is_gear(id):
			continue
		if left.has(id):
			left.erase(id)
		else:
			h.bag[i] = ""


# ---------------------------------------------------------------- bag management (host)

func bag_locked() -> bool:
	return room in ["combat", "elite", "boss"]


## Any peer: ask the host to change a bag.
## p: {"action": "swap"|"equip"|"unequip"|"give"|"sell", "hero", "from", "to", "slot", "to_hero"}
func request_bag(p: Dictionary) -> void:
	if Net.is_host():
		_h_bag(p)
	else:
		_h_bag.rpc_id(1, p)


@rpc("any_peer", "reliable")
func _h_bag(p: Dictionary) -> void:
	if not Net.is_host() or bag_locked():
		return
	var h := hero(int(p.get("hero", -1)))
	var sender := Net.sender_id()
	if h.is_empty() or (h.owner != sender and Net.connected_peers().has(h.owner)):
		return
	var from := int(p.get("from", -1))
	var valid_from: bool = from >= 0 and from < h.bag.size()
	match p.get("action", ""):
		"swap":
			var to := int(p.get("to", -1))
			if not valid_from or to < 0 or to >= h.bag.size():
				return
			var t: String = h.bag[to]
			h.bag[to] = h.bag[from]
			h.bag[from] = t
		"equip":
			if not valid_from or not Data.is_gear(h.bag[from]):
				return
			var id: String = h.bag[from]
			var slot: String = Data.EQUIPMENT[id].slot
			_change_max_hp(h, func():
				h.bag[from] = h.equipment.get(slot, "")
				h.equipment[slot] = id)
		"unequip":
			var slot: String = p.get("slot", "")
			if h.equipment.get(slot, "") == "":
				return
			var to := int(p.get("to", -1))
			if to < 0 or to >= h.bag.size() or h.bag[to] != "":
				to = h.bag.find("")
			if to < 0:
				return
			_change_max_hp(h, func():
				h.bag[to] = h.equipment[slot]
				h.equipment[slot] = "")
		"give":
			var other := hero(int(p.get("to_hero", -1)))
			if not valid_from or h.bag[from] == "" or other.is_empty() or other == h:
				return
			if give_item(other, h.bag[from]):
				h.bag[from] = ""
		"sell":
			if room != "shop" or not valid_from or h.bag[from] == "":
				return
			h.coins += Data.sell_price(h.bag[from])
			h.bag[from] = ""
		_:
			return
	sync()


func equip(hero_id: int, eq_id: String) -> void:
	add_gear(hero_id, eq_id)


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


## Evolve a basic ability. Remembered per ability, so an evolved weapon ability returns whenever a
## weapon of that type is equipped again.
func evolve_ability(hero_id: int, from: String, to: String) -> bool:
	var h := hero(hero_id)
	if h.is_empty() or not base_abilities(h).has(from) or not Data.action(from).get("evolves", []).has(to):
		return false
	h.evolved[from] = to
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
