extends "res://scripts/events/event_base.gd"
## Start of a run: each hero picks one starting cantrip from a few drawn out of the unlocked
## pool. Locked cantrips are listed with what unlocks them.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")


func host_build() -> Dictionary:
	var offers := {}
	for h in Run.heroes:
		var pool := Progress.cantrip_pool()
		pool.shuffle()
		offers[h.id] = pool.slice(0, Data.DRAFT_CHOICES)
	var locked: Array = []
	for c in Data.UNLOCKS:
		if not Progress.unlocked_cantrips.has(c):
			var u: Dictionary = Data.UNLOCKS[c]
			locked.append("%s - %s (%d/%d)" % [Data.ability(c).name, u.desc, mini(Progress.counters.get(u.counter, 0), u.need), u.need])
	return {"title": "Choose Your Cantrip", "art": "icon_boon", "offers": offers, "picks": {}, "locked": locked,
		"desc": "Before you descend, each hero picks one cantrip to start with. Cantrips are free and usable once per fight. A hero can hold up to %d; more turn up as loot and in shops." % Data.MAX_CANTRIPS}


func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(int(p.get("hero", -1)))
	var id: String = p.get("cantrip", "")
	if p.get("action", "") != "pick" or not may_act(sender, h) or state.picks.has(h.id) or not state.offers.get(h.id, []).has(id):
		return false
	Run.add_cantrip(h.id, id)
	state.picks[h.id] = id
	log_auto("%s starts with %s" % [h.name, id])
	return true


func host_auto(h: Dictionary) -> void:
	if not state.picks.has(h.id):
		var id: String = state.offers[h.id][0]
		Run.add_cantrip(h.id, id)
		state.picks[h.id] = id


func can_continue(peer: int) -> bool:
	return heroes_of(peer).all(func(h): return state.get("picks", {}).has(h.id))


func render() -> void:
	for h in Run.heroes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		body.add_child(row)
		var name_l := Art.label("%s\n(%s)" % [h.name, Data.CLASSES[h["class"]].name], 8)
		name_l.custom_minimum_size = Vector2(80, 0)
		row.add_child(name_l)
		if state.picks.has(h.id):
			var a := Data.ability(state.picks[h.id])
			var picked := Art.icon_label("i_cantrip", "Starts with %s." % a.name, 9, Color("7fd8e8"))
			picked.get_child(0).texture = Art.ability_icon(state.picks[h.id])
			row.add_child(picked)
		elif h.owner == Net.my_id():
			var user := Run.stats(h)
			user.max_hp = user.hp
			user.max_mana = user.mana
			for id in state.offers.get(h.id, []):
				var b := RichTip.tile(Art.ability_icon(id), Data.ability(id).name, Rules.ability_tooltip(id, user), Vector2(76, 46))
				b.pressed.connect(send_choice.bind({"action": "pick", "hero": h.id, "cantrip": id}))
				row.add_child(b)
		else:
			row.add_child(Art.label("Choosing...", 9, Color("b0a8e0")))
	add_text("Hover a cantrip to see exactly what it does.", 7, Color("8a80c0"))
	if not state.locked.is_empty():
		add_text("Locked: " + ";  ".join(state.locked), 7, Color("8a80c0"))


func autoplay() -> void:
	for h in my_heroes():
		if not state.picks.has(h.id):
			var offer: Array = state.offers.get(h.id, [])
			auto_once("pick_%d" % h.id, send_choice.bind({"action": "pick", "hero": h.id, "cantrip": offer.pick_random()}), 0.4)
