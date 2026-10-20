extends Node
## Persistent state for the current run (hero HP, gold, gear, items, cantrips, progress).
## Only the host mutates it; every change is pushed to all peers with _sync.

signal changed

var active := false
var floor_num := 1
var encounter_index := 0
## [{"id", "owner", "name", "class", "hp", "gold", "equipment": {slot: id}, "items": [], "cantrips": []}]
var heroes: Array = []


func host_start(roster: Array) -> void:
	heroes.clear()
	for r in roster:
		var cls: Dictionary = Data.CLASSES[r["class"]]
		var h := {
			"id": r.id, "owner": r.owner, "name": r.name, "class": r["class"],
			"hp": 0, "gold": 0,
			"equipment": {"weapon": "", "armor": "", "trinket": ""},
			"items": cls.items.duplicate(), "cantrips": cls.cantrips.duplicate(),
		}
		h.hp = stats(h).hp
		heroes.append(h)
	floor_num = 1
	encounter_index = 0
	active = true
	sync()


func end_run() -> void:
	active = false
	heroes.clear()


func hero(id: int) -> Dictionary:
	for h in heroes:
		if h.id == id:
			return h
	return {}


## Class base stats plus equipment bonuses.
func stats(h: Dictionary) -> Dictionary:
	var s: Dictionary = Data.CLASSES[h["class"]].stats.duplicate()
	for slot in h.equipment:
		var eq_id: String = h.equipment[slot]
		if eq_id != "":
			var bonus: Dictionary = Data.EQUIPMENT[eq_id].stats
			for k in bonus:
				s[k] = s.get(k, 0) + bonus[k]
	return s


func current_encounter_kind() -> String:
	return Data.SLICE_SEQUENCE[mini(encounter_index, Data.SLICE_SEQUENCE.size() - 1)]


func is_last_encounter() -> bool:
	return encounter_index >= Data.SLICE_SEQUENCE.size() - 1


## Host: apply a reward the player picked. reward = {"type": equipment|item|cantrip, "id": String}
func apply_reward(hero_id: int, reward: Dictionary) -> void:
	var h := hero(hero_id)
	if h.is_empty():
		return
	match reward.get("type", ""):
		"equipment":
			var eq: Dictionary = Data.EQUIPMENT[reward.id]
			var old_max: int = stats(h).hp
			h.equipment[eq.slot] = reward.id
			var new_max: int = stats(h).hp
			h.hp = clampi(h.hp + maxi(0, new_max - old_max), 1, new_max)
		"item":
			h.items.append(reward.id)
		"cantrip":
			if not h.cantrips.has(reward.id):
				h.cantrips.append(reward.id)


func sync() -> void:
	if Net.is_host():
		_sync.rpc(heroes, floor_num, encounter_index, active)


@rpc("authority", "call_local", "reliable")
func _sync(h: Array, f: int, idx: int, is_active: bool) -> void:
	heroes = h
	floor_num = f
	encounter_index = idx
	active = is_active
	changed.emit()
