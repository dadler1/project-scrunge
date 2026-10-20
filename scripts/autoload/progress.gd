extends Node
## Lifetime progress saved on this machine (user://progress.cfg): counters such as fights won,
## and which cantrips are unlocked. In co-op the host's progress decides the cantrip pool.

signal unlocked(cantrip_id: String)

const PATH := "user://progress.cfg"

var counters := {}
var unlocked_cantrips: Array = []


func _ready() -> void:
	var cfg := ConfigFile.new()
	# Autoplay test runs neither read nor write the real save.
	if not Net.autoplay and cfg.load(PATH) == OK:
		counters = cfg.get_value("progress", "counters", {})
		unlocked_cantrips = cfg.get_value("progress", "unlocked", [])
	for c in Data.STARTER_CANTRIPS:
		if not unlocked_cantrips.has(c):
			unlocked_cantrips.append(c)


## Cantrips that can show up in drafts, shops and drops this run.
func cantrip_pool() -> Array:
	return Data.CANTRIPS.filter(func(c): return unlocked_cantrips.has(c))


## Host: bump a lifetime counter. Returns the names of any cantrips this unlocked.
func add(counter: String, amount := 1) -> Array:
	if not Net.is_host():
		return []
	counters[counter] = counters.get(counter, 0) + amount
	var fresh: Array = []
	for c in Data.UNLOCKS:
		var u: Dictionary = Data.UNLOCKS[c]
		if u.counter == counter and counters[counter] >= u.need and not unlocked_cantrips.has(c):
			unlocked_cantrips.append(c)
			fresh.append(Data.ability(c).name)
			unlocked.emit(c)
	_save()
	return fresh


func _save() -> void:
	if Net.autoplay:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "counters", counters)
	cfg.set_value("progress", "unlocked", unlocked_cantrips)
	cfg.save(PATH)
