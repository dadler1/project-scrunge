extends Node
## [b]run.gd[/b]: Persistent state for the current run (hero HP, coins, equipped gear, bag,
## cantrips, evolved abilities, boons, curses) and where the party is on the floor (which step,
## which doors are on offer). Only the host mutates it; every change is pushed to all peers with
## _sync. Players change their bags through request_bag(), which the host validates.
##
## [b]Relationships:[/b] extends Node; autoload; started by Net.start_run (host_start); read and
## changed by combat.gd, the rooms (event_base.gd and its subclasses), path.gd and the Bag
## (inventory.gd); synced to every peer.[br]
## [b]Functions:[/b] host_start, end_run, hero, roll_doors, enter_door, enter_room, next_step,
## is_boss_next, room_scene, encounter_kind, _weighted, _shuffle, modifiers, stats, weapon_type,
## base_abilities, evolvable_abilities, abilities, items, meets, check_qte_speed, qte_speed,
## dex_qte_speed, start_mana_fraction, post_combat_heal, _change_max_hp, give_item, add_gear,
## set_items_after_combat, bag_locked, request_bag, _h_bag, equip, add_cantrip, evolve_ability,
## add_boon, add_curse, remove_curse, heal, hurt, roll_item, sync, _sync.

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


## [b]host_start[/b](roster: Array) -> void[br]
## Host: makes the run's heroes from the roster: class, starting kit (first gear per slot worn),
## full HP.[br]
## [b]Inputs:[/b][br]
## - [param roster] (Array): Net.heroes ({"id", "owner", "name", "class", "kit"})[br]
## [b]Outputs:[/b] none.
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


## [b]end_run[/b]() -> void[br]
## Ends the run and clears its heroes and doors.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func end_run() -> void:
	active = false
	heroes.clear()
	doors.clear()


## [b]hero[/b](id: int) -> Dictionary[br]
## A hero by id.[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the hero's id[br]
## [b]Outputs:[/b] Dictionary: their entry, or {} for no such hero
func hero(id: int) -> Dictionary:
	for h in heroes:
		if h.id == id:
			return h
	return {}


# ---------------------------------------------------------------- floor progress

## [b]roll_doors[/b]() -> void[br]
## Host: roll the doors for the next step. The last step before the boss always offers rest.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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


## [b]enter_door[/b](index: int) -> void[br]
## Host: go through one of the offered doors. Unknown doors reveal their room here.[br]
## [b]Inputs:[/b][br]
## - [param index] (int): which of the offered doors[br]
## [b]Outputs:[/b] none.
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


## [b]enter_room[/b](type: String) -> void[br]
## Host: debug jump into a room of a given type.[br]
## [b]Inputs:[/b][br]
## - [param type] (String): a room type (a Data.ROOM_SCENES key)[br]
## [b]Outputs:[/b] none.
func enter_room(type: String) -> void:
	room = type
	floor_step = maxi(floor_step, 1)
	doors = []
	sync()


## [b]next_step[/b]() -> void[br]
## Host: after a room is cleared, offer the next doors.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func next_step() -> void:
	room = ""
	roll_doors()
	sync()


## [b]is_boss_next[/b]() -> bool[br]
## Whether the only door left is the boss.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true when it is
func is_boss_next() -> bool:
	return doors == ["boss"]


## [b]room_scene[/b]() -> String[br]
## The scene for the current room.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] String: its res:// path
func room_scene() -> String:
	return Data.ROOM_SCENES.get(room, Data.ROOM_SCENES.combat)


## [b]encounter_kind[/b]() -> String[br]
## Encounter kind for combat.gd: normal | elite | boss.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] String: "normal", "elite" or "boss"
func encounter_kind() -> String:
	match room:
		"elite": return "elite"
		"boss": return "boss"
	return "normal"


## [b]_weighted[/b](weights: Dictionary) -> String[br]
## A weighted random pick.[br]
## [b]Inputs:[/b][br]
## - [param weights] (Dictionary): {key: weight}[br]
## [b]Outputs:[/b] String: the key picked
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


## [b]_shuffle[/b](arr: Array) -> void[br]
## Shuffles an array in place with the run's random generator.[br]
## [b]Inputs:[/b][br]
## - [param arr] (Array): the array[br]
## [b]Outputs:[/b] none.
func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


# ---------------------------------------------------------------- stats & modifiers

## [b]modifiers[/b](h: Dictionary) -> Array[br]
## A hero's boons and curses.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] Array: their Data.BOONS / Data.CURSES entries
func modifiers(h: Dictionary) -> Array:
	var out: Array = []
	for id in h.get("boons", []) + h.get("curses", []):
		out.append(Data.modifier(id))
	return out


## [b]stats[/b](h: Dictionary) -> Dictionary[br]
## Class base stats plus equipment, boons and curses, and the derived ATK: weapon damage + POW x the
## weapon's speed factor (bare hands: POW x0.5), plus flat ATK bonuses (e.g. Might), times any ATK
## multiplier (e.g. Withered).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] Dictionary: {"hp", "mana", "stamina", "dex", "pow", "atk", "int", "def", "pres",
## "mres", "spd"}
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


## [b]weapon_type[/b](h: Dictionary) -> String[br]
## The type of the hero's weapon (it decides two of their abilities).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] String: the weapon type (sword, bow, staff, dagger, axe), or unarmed
func weapon_type(h: Dictionary) -> String:
	return Data.EQUIPMENT.get(h.equipment.get("weapon", ""), {}).get("type", "unarmed")


## [b]base_abilities[/b](h: Dictionary) -> Array[br]
## Unevolved ability ids: the class's two plus the weapon's two.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] Array: the four ability ids
func base_abilities(h: Dictionary) -> Array:
	var wt: Dictionary = Data.WEAPON_TYPES.get(weapon_type(h), Data.WEAPON_TYPES.unarmed)
	return Data.CLASSES[h["class"]].abilities + wt.abilities


## [b]evolvable_abilities[/b](h: Dictionary) -> Array[br]
## Basic abilities that can still evolve (the boss's reward, the Rest Site's Train).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] Array: the ability ids
func evolvable_abilities(h: Dictionary) -> Array:
	var evolved: Dictionary = h.get("evolved", {})
	return base_abilities(h).filter(func(s): return Data.action(s).has("evolves") and not evolved.has(s))


## [b]abilities[/b](h: Dictionary) -> Array[br]
## The abilities a hero can use right now, with evolutions applied.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] Array: the four ability ids, evolved where they have been
func abilities(h: Dictionary) -> Array:
	return base_abilities(h).map(func(sk): return h.get("evolved", {}).get(sk, sk))


## [b]items[/b](h: Dictionary) -> Array[br]
## Consumable items in the bag (combat's "Items" menu).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] Array: the consumable ids, in bag order
func items(h: Dictionary) -> Array:
	return h.bag.filter(func(id): return id != "" and not Data.is_gear(id))


## [b]meets[/b](h: Dictionary, req: Dictionary) -> bool[br]
## Whether a hero meets a stat check.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param req] (Dictionary): the check[br]
## [b]Outputs:[/b] bool: true if they do
func meets(h: Dictionary, req: Dictionary) -> bool:
	return req.is_empty() or stats(h).get(req.stat, 0) >= req.min


## [b]check_qte_speed[/b](h: Dictionary, req: Dictionary) -> float[br]
## QTE speed multiplier for an event stat check (trap disarm, boon): normal at req.min, each point
## above is Data.STAT_CHECK_STEP slower (easier), each point below faster (harder).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param req] (Dictionary): the check[br]
## [b]Outputs:[/b] float: the speed multiplier (higher = harder)
func check_qte_speed(h: Dictionary, req: Dictionary) -> float:
	if req.is_empty():
		return 1.0
	var diff: int = stats(h).get(req.stat, 0) - req.min
	return clampf(1.0 - Data.STAT_CHECK_STEP * diff, 0.4, 2.0)


## [b]qte_speed[/b](hero_id: int) -> float[br]
## QTE speed multiplier from boons/curses (higher = harder).[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## [b]Outputs:[/b] float: the speed multiplier
func qte_speed(hero_id: int) -> float:
	var mult := 1.0
	for m in modifiers(hero(hero_id)):
		mult *= m.get("qte_speed", 1.0)
	return mult


## [b]dex_qte_speed[/b](hero_id: int) -> float[br]
## QTE speed multiplier from DEX, for the hero's own ability, Revive and trap-disarm QTEs (not
## defenses): each point above Data.DEX_BASE is DEX_QTE_STEP slower, below is faster.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## [b]Outputs:[/b] float: the speed multiplier
func dex_qte_speed(hero_id: int) -> float:
	var h := hero(hero_id)
	if h.is_empty():
		return 1.0
	var dex: int = stats(h).get("dex", Data.DEX_BASE)
	return clampf(1.0 - Data.DEX_QTE_STEP * (dex - Data.DEX_BASE), 0.5, 1.5)


## [b]start_mana_fraction[/b](h: Dictionary) -> float[br]
## How much of their Mana a hero starts each fight with (curses like Drained lower it).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] float: the fraction, 1.0 for full
func start_mana_fraction(h: Dictionary) -> float:
	var f := 1.0
	for m in modifiers(h):
		f = minf(f, m.get("start_mana", 1.0))
	return f


## [b]post_combat_heal[/b](h: Dictionary) -> float[br]
## How much a hero heals after every fight (boons like Regeneration).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] float: the fraction of max HP
func post_combat_heal(h: Dictionary) -> float:
	var f := 0.0
	for m in modifiers(h):
		f += m.get("post_combat_heal", 0.0)
	return f


## [b]_change_max_hp[/b](h: Dictionary, change: Callable) -> void[br]
## Change gear/modifiers while keeping HP sensible: max HP gains also heal, losses clamp.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param change] (Callable): does the change (gear, boon or curse)[br]
## [b]Outputs:[/b] none.
func _change_max_hp(h: Dictionary, change: Callable) -> void:
	var old_max: int = stats(h).hp
	change.call()
	var new_max: int = stats(h).hp
	h.hp = clampi(h.hp + maxi(0, new_max - old_max), 1, new_max)


## [b]give_item[/b](h: Dictionary, id: String) -> bool[br]
## Put an item or piece of gear into the first free bag slot. Returns false if the bag is full.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param id] (String): the item or gear id[br]
## [b]Outputs:[/b] bool: true if it fit
func give_item(h: Dictionary, id: String) -> bool:
	var i: int = h.bag.find("")
	if i < 0:
		return false
	h.bag[i] = id
	return true


## [b]add_gear[/b](hero_id: int, eq_id: String) -> String[br]
## New gear (loot, shop): wear it if that slot is free, otherwise it goes in the bag. A full bag
## sells it on the spot. Returns a short note for logs.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param eq_id] (String): the gear id[br]
## [b]Outputs:[/b] String: what happened: "equipped", "in the bag" or "bag full, sold for ..."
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
	return "bag full, sold for %s" % Art.money(Data.sell_price(eq_id))


## [b]set_items_after_combat[/b](h: Dictionary, remaining: Array) -> void[br]
## After a fight: keep only the consumables that weren't used.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param remaining] (Array): the consumable ids left after the fight[br]
## [b]Outputs:[/b] none.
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

## [b]bag_locked[/b]() -> bool[br]
## Whether bags can't change right now (during a fight).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true in combat
func bag_locked() -> bool:
	return room in ["combat", "elite", "boss"]


## [b]request_bag[/b](p: Dictionary) -> void[br]
## Any peer: ask the host to change a bag. p: {"action": "swap"|"equip"|"unequip"|"give", "hero",
## "from", "to", "slot", "to_hero"}.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the change[br]
## [b]Outputs:[/b] none.
func request_bag(p: Dictionary) -> void:
	if Net.is_host():
		_h_bag(p)
	else:
		_h_bag.rpc_id(1, p)


## [b]_h_bag[/b](p: Dictionary) -> void[br]
## Host: checks and applies a bag change, then syncs.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the change ({"action", "hero", "from", "to", "slot", "to_hero"})[br]
## [b]Outputs:[/b] none.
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
		_:
			return
	sync()


## [b]equip[/b](hero_id: int, eq_id: String) -> void[br]
## Wears a piece of gear (see add_gear).[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param eq_id] (String): the gear id[br]
## [b]Outputs:[/b] none.
func equip(hero_id: int, eq_id: String) -> void:
	add_gear(hero_id, eq_id)


## [b]add_cantrip[/b](hero_id: int, id: String, replace: String) -> bool[br]
## Learn a cantrip. Heroes hold at most Data.MAX_CANTRIPS: when full, `replace` names the one to
## forget. Returns false if it couldn't be learned.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param id] (String): the cantrip id[br]
## - [param replace] (String) (optional, default ""): the cantrip to forget when full ("" for
##   none)[br]
## [b]Outputs:[/b] bool: true if it was learned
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


## [b]evolve_ability[/b](hero_id: int, from: String, to: String) -> bool[br]
## Evolve a basic ability. Remembered per ability, so an evolved weapon ability returns whenever a
## weapon of that type is equipped again.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param from] (String): the basic ability's id[br]
## - [param to] (String): the evolution's id[br]
## [b]Outputs:[/b] bool: true if it evolved
func evolve_ability(hero_id: int, from: String, to: String) -> bool:
	var h := hero(hero_id)
	if h.is_empty() or not base_abilities(h).has(from) or not Data.action(from).get("evolves", []).has(to):
		return false
	h.evolved[from] = to
	return true


## [b]add_boon[/b](hero_id: int, id: String) -> void[br]
## Gives a hero a blessing (once).[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param id] (String): the boon id[br]
## [b]Outputs:[/b] none.
func add_boon(hero_id: int, id: String) -> void:
	var h := hero(hero_id)
	if not h.is_empty() and Data.BOONS.has(id) and not h.boons.has(id):
		_change_max_hp(h, func(): h.boons.append(id))


## [b]add_curse[/b](hero_id: int, id: String) -> void[br]
## Puts a curse on a hero (once).[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param id] (String): the curse id[br]
## [b]Outputs:[/b] none.
func add_curse(hero_id: int, id: String) -> void:
	var h := hero(hero_id)
	if not h.is_empty() and Data.CURSES.has(id) and not h.curses.has(id):
		_change_max_hp(h, func(): h.curses.append(id))


## [b]remove_curse[/b](hero_id: int, id: String) -> String[br]
## Removes a curse (the oldest one if id is empty). Returns the removed id, or "".[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param id] (String) (optional, default ""): the curse to remove ("" for the oldest)[br]
## [b]Outputs:[/b] String: the removed curse's id, or ""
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


## [b]heal[/b](h: Dictionary, fraction: float) -> int[br]
## Heal a fraction of max HP. Returns HP actually gained.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param fraction] (float): the share of max HP[br]
## [b]Outputs:[/b] int: HP gained
func heal(h: Dictionary, fraction: float) -> int:
	var max_hp: int = stats(h).hp
	var before: int = h.hp
	h.hp = mini(max_hp, h.hp + int(round(max_hp * fraction)))
	return h.hp - before


## [b]hurt[/b](h: Dictionary, fraction: float) -> int[br]
## Non-lethal damage from events (never below 1 HP). Returns HP actually lost.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param fraction] (float): the share of max HP[br]
## [b]Outputs:[/b] int: HP lost
func hurt(h: Dictionary, fraction: float) -> int:
	var before: int = h.hp
	h.hp = maxi(1, h.hp - int(round(stats(h).hp * fraction)))
	return before - h.hp


## [b]roll_item[/b]() -> String[br]
## Weighted random item id (common > uncommon > rare).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] String: the item id
func roll_item() -> String:
	var rarity := _weighted(Data.RARITY_WEIGHTS)
	var pool: Array = Data.ITEMS.filter(func(i): return Data.ITEM_RARITY[i] == rarity)
	return pool[_rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else Data.ITEMS[0]


## [b]sync[/b]() -> void[br]
## Host: sends the whole run to every peer.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func sync() -> void:
	if Net.is_host():
		_sync.rpc(heroes, floor_num, floor_step, doors, room, news, active)


## [b]_sync[/b](h: Array, f: int, step: int, d: Array, r: String, n: Array, is_active: bool) ->
## void[br]
## Everyone: the latest run (then emits changed).[br]
## [b]Inputs:[/b][br]
## - [param h] (Array): the heroes[br]
## - [param f] (int): the floor[br]
## - [param step] (int): the floor step[br]
## - [param d] (Array): the doors on offer[br]
## - [param r] (String): the current room[br]
## - [param n] (Array): news lines to show[br]
## - [param is_active] (bool): whether a run is going[br]
## [b]Outputs:[/b] none.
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
