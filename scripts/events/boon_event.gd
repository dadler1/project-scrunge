extends "res://scripts/events/event_base.gd"
## Boon: each hero picks one of a few blessings that last the whole run. Some blessings need
## a stat to receive (e.g. Might needs ATK 7); every hero is offered at least one they can take.


func host_build() -> Dictionary:
	var ev: Dictionary = Data.BOON_EVENTS.pick_random()
	var offers := {}
	for h in Run.heroes:
		var pool: Array = Data.BOONS.keys().filter(func(b): return not h.boons.has(b))
		pool.shuffle()
		var offer: Array = pool.slice(0, Data.BOON_CHOICES)
		if not offer.is_empty() and not offer.any(func(b): return Run.meets(h, Data.BOONS[b].get("req", {}))):
			var open: Array = pool.filter(func(b): return Run.meets(h, Data.BOONS[b].get("req", {})))
			if not open.is_empty():
				offer[0] = open[0]
		offers[h.id] = offer
	return {"title": ev.name, "desc": ev.desc, "art": ev.art, "offers": offers, "picks": {}}


func host_choice(sender: int, p: Dictionary) -> bool:
	if p.get("action", "") != "pick":
		return false
	var h := Run.hero(int(p.get("hero", -1)))
	var boon: String = p.get("boon", "")
	var offer: Array = state.offers.get(h.id, [])
	var open: Array = offer.filter(func(b): return Run.meets(h, Data.BOONS[b].get("req", {})))
	if not may_act(sender, h) or state.picks.has(h.id) or not (open.has(boon) or (boon == "" and open.is_empty())):
		return false
	_pick(h, boon)
	return true


func host_auto(h: Dictionary) -> void:
	if not state.picks.has(h.id):
		var offer: Array = state.offers.get(h.id, []).filter(func(b): return Run.meets(h, Data.BOONS[b].get("req", {})))
		_pick(h, offer[0] if not offer.is_empty() else "")


func _pick(h: Dictionary, boon: String) -> void:
	if boon != "":
		Run.add_boon(h.id, boon)
	state.picks[h.id] = boon
	log_auto("%s takes %s" % [h.name, boon])


func can_continue(peer: int) -> bool:
	return heroes_of(peer).all(func(h): return state.get("picks", {}).has(h.id))


func render() -> void:
	add_text("Each hero chooses one blessing. Boons last for the rest of the run.", 8, Color("b0a8e0"))
	for h in Run.heroes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		body.add_child(row)
		var name_l := Art.label(h.name, 9)
		name_l.custom_minimum_size = Vector2(100, 0)
		row.add_child(name_l)
		if state.picks.has(h.id):
			var b: String = state.picks[h.id]
			var txt := "Blessed with %s: %s" % [Data.BOONS[b].name, Data.BOONS[b].desc] if b != "" else "Has every blessing already."
			row.add_child(Art.rich_label(txt, 9, Color("fff07a")))
		elif h.owner == Net.my_id():
			var offer: Array = state.offers.get(h.id, [])
			for b in offer:
				var req: Dictionary = Data.BOONS[b].get("req", {})
				var ok := Run.meets(h, req)
				var label := "%s\n%s" % [Data.BOONS[b].name, Data.BOONS[b].desc]
				if not req.is_empty():
					label += "  (%s%s)" % ["" if ok else "needs ", Data.req_text(req)]
				var btn := make_button(label, send_choice.bind({"action": "pick", "hero": h.id, "boon": b}), not ok, Vector2(160, 32))
				if not req.is_empty():
					btn.tooltip_text = "Requires %s (%s). %s has %d." % [Data.req_text(req), Data.STAT_HINTS.get(req.stat, ""), h.name, Run.stats(h)[req.stat]]
				row.add_child(btn)
			if not offer.any(func(b): return Run.meets(h, Data.BOONS[b].get("req", {}))):
				row.add_child(make_button("Nothing you can take", send_choice.bind({"action": "pick", "hero": h.id, "boon": ""})))
		else:
			row.add_child(Art.label("Choosing...", 9, Color("b0a8e0")))


func autoplay() -> void:
	for h in my_heroes():
		if not state.picks.has(h.id):
			var offer: Array = state.offers.get(h.id, []).filter(func(b): return Run.meets(h, Data.BOONS[b].get("req", {})))
			auto_once("pick_%d" % h.id, send_choice.bind(
				{"action": "pick", "hero": h.id, "boon": offer.pick_random() if not offer.is_empty() else ""}), 0.4)
