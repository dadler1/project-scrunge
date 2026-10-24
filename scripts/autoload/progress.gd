extends Node
## Lifetime progress saved on this machine (user://progress.cfg): counters such as fights won,
## which cantrips are unlocked and which starting items Party Setup offers. In co-op the host's
## progress decides the cantrip pool; each player's own decides their starting items.

signal unlocked(cantrip_id: String)

const PATH := "user://progress.cfg"

var counters := {}
var unlocked_cantrips: Array = []
var unlocked_items: Array = []


func _ready() -> void:
	var cfg := ConfigFile.new()
	# Autoplay test runs neither read nor write the real save.
	if not Net.autoplay and cfg.load(PATH) == OK:
		counters = cfg.get_value("progress", "counters", {})
		unlocked_cantrips = cfg.get_value("progress", "unlocked", [])
		unlocked_items = cfg.get_value("progress", "items", [])
	for c in Data.STARTER_CANTRIPS:
		if not unlocked_cantrips.has(c):
			unlocked_cantrips.append(c)
	for i in Data.KIT_STARTERS:
		if not unlocked_items.has(i):
			unlocked_items.append(i)
	# Goals met before an unlock existed (or in an older save) count right away.
	for id in Data.KIT_UNLOCKS:
		var u: Dictionary = Data.KIT_UNLOCKS[id]
		if counters.get(u.counter, 0) >= u.need and not unlocked_items.has(id):
			unlocked_items.append(id)


## Cantrips that can show up in drafts, shops and drops this run.
func cantrip_pool() -> Array:
	return Data.CANTRIPS.filter(func(c): return unlocked_cantrips.has(c))


## Items Party Setup offers as starting items, in Data.KIT_POINTS order (cheapest first).
func kit_pool() -> Array:
	return Data.KIT_POINTS.keys().filter(func(i): return unlocked_items.has(i))


## Host: bump a lifetime counter. Returns a line for each cantrip or starting item this unlocked
## ("New cantrip unlocked: Rally").
func add(counter: String, amount := 1) -> Array:
	if not Net.is_host():
		return []
	counters[counter] = counters.get(counter, 0) + amount
	var fresh: Array = []
	for c in Data.UNLOCKS:
		var u: Dictionary = Data.UNLOCKS[c]
		if u.counter == counter and counters[counter] >= u.need and not unlocked_cantrips.has(c):
			unlocked_cantrips.append(c)
			fresh.append("New cantrip unlocked: %s" % Data.action(c).name)
			unlocked.emit(c)
	for id in Data.KIT_UNLOCKS:
		var u: Dictionary = Data.KIT_UNLOCKS[id]
		if u.counter == counter and counters[counter] >= u.need and not unlocked_items.has(id):
			unlocked_items.append(id)
			fresh.append("New starting item unlocked: %s" % Data.item_name(id))
	_save()
	return fresh


func _save() -> void:
	if Net.autoplay:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "counters", counters)
	cfg.set_value("progress", "unlocked", unlocked_cantrips)
	cfg.set_value("progress", "items", unlocked_items)
	cfg.save(PATH)
