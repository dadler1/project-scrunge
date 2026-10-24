extends "res://scripts/events/event_base.gd"
## [b]boon_event.gd[/b]: Boon: each hero picks one of a few blessings that last the whole run.
## Anyone can pick any of them, but some come with a stat check (e.g. Might: ATK 8): picking one
## starts a QTE that's easier the higher that stat. Good or Perfect grants it; a Miss fizzles and
## brings a mishap instead (Data.BOON_MISHAPS: smitten, hit by a rock, cursed, robbed...).
##
## [b]Relationships:[/b] extends res://scripts/events/event_base.gd; a room (extends event_base.gd)
## for Unknown doors; blessings in Data.BOONS, mishaps in Data.BOON_MISHAPS.[br]
## [b]Functions:[/b] host_build, host_choice, host_auto, _pick, _mishap, can_continue, render,
## _choose, autoplay, _auto_pick.

var _pending := {}  # local: hero ids whose QTE is running


## [b]host_build[/b]() -> Dictionary[br]
## Host: offers each hero Data.BOON_CHOICES blessings they don't have yet.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: the room's first state
func host_build() -> Dictionary:
	var ev: Dictionary = Data.BOON_EVENTS.pick_random()
	var offers := {}
	for h in Run.heroes:
		var pool: Array = Data.BOONS.keys().filter(func(b): return not h.boons.has(b))
		pool.shuffle()
		offers[h.id] = pool.slice(0, Data.BOON_CHOICES)
	return {"title": ev.name, "desc": ev.desc, "art": ev.art, "say": ev.get("say", ""), "voice": ev.get("voice", ""), "offers": offers, "picks": {}, "results": {}}


## [b]host_choice[/b](sender: int, p: Dictionary) -> bool[br]
## Host: a hero picks one of their offered blessings (with its stat check's result).[br]
## [b]Inputs:[/b][br]
## - [param sender] (int): the peer id of the player who sent the choice[br]
## - [param p] (Dictionary): the choice ({"action", ...})[br]
## [b]Outputs:[/b] bool: true if it was a valid pick
func host_choice(sender: int, p: Dictionary) -> bool:
	if p.get("action", "") != "pick":
		return false
	var h := Run.hero(int(p.get("hero", -1)))
	var boon: String = p.get("boon", "")
	var offer: Array = state.offers.get(h.id, [])
	if not may_act(sender, h) or state.picks.has(h.id) or not (offer.has(boon) or (boon == "" and offer.is_empty())):
		return false
	_pick(h, boon, clampi(int(p.get("quality", 1)), 0, 2))
	return true


## [b]host_auto[/b](h: Dictionary) -> void[br]
## Host: picks the first offered blessing for a hero whose player left.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero (a Run.heroes entry)[br]
## [b]Outputs:[/b] none.
func host_auto(h: Dictionary) -> void:
	if not state.picks.has(h.id):
		var offer: Array = state.offers.get(h.id, [])
		_pick(h, offer[0] if not offer.is_empty() else "", 1)


## [b]_pick[/b](h: Dictionary, boon: String, q: int) -> void[br]
## Host: grants the blessing, or for a failed stat check brings a mishap instead. q: the stat-check
## QTE result (ignored for boons without a check).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero (a Run.heroes entry)[br]
## - [param boon] (String): the blessing ("" when there was nothing left to offer)[br]
## - [param q] (int): the stat check's result[br]
## [b]Outputs:[/b] none.
func _pick(h: Dictionary, boon: String, q: int) -> void:
	state.picks[h.id] = boon
	if boon == "":
		state.results[h.id] = {"ok": true, "text": "Has every blessing already."}
	elif Data.BOONS[boon].has("req") and q == 0:
		state.results[h.id] = {"ok": false, "text": "%s fizzles. %s" % [Data.BOONS[boon].name, _mishap(h)]}
	else:
		Run.add_boon(h.id, boon)
		state.results[h.id] = {"ok": true, "text": "Blessed with %s: %s" % [Data.BOONS[boon].name, Data.BOONS[boon].desc]}
	log_auto("%s: %s" % [h.name, state.results[h.id].text])


## [b]_mishap[/b](h: Dictionary) -> String[br]
## Host: a random mishap strikes the hero. Returns what happened.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] String: what happened, as a line of text
func _mishap(h: Dictionary) -> String:
	var m: Dictionary = Data.BOON_MISHAPS.pick_random()
	var parts: Array = [m.text % h.name]
	if m.has("hurt"):
		parts.append("-%d HP." % Run.hurt(h, m.hurt))
	if m.has("coins"):
		var lost := mini(h.coins, int(m.coins))
		h.coins -= lost
		parts.append("-%s." % Art.money(lost))
	if m.get("curse", false):
		var pool: Array = Data.CURSES.keys().filter(func(c): return not h.curses.has(c))
		if pool.is_empty():
			parts.append("-%d HP." % Run.hurt(h, 0.1))
		else:
			var c: String = pool.pick_random()
			Run.add_curse(h.id, c)
			parts.append("Cursed with %s: %s" % [Data.CURSES[c].name, Data.CURSES[c].desc])
	if m.get("steal", false):
		var items: Array = Run.items(h)
		if items.is_empty():
			parts.append("...but finds nothing worth taking.")
		else:
			var it: String = items.pick_random()
			h.bag[h.bag.find(it)] = ""
			parts.append("Lost: %s." % Data.action(it).name)
	return " ".join(parts)


## [b]can_continue[/b](peer: int) -> bool[br]
## Whether this player's heroes have all picked.[br]
## [b]Inputs:[/b][br]
## - [param peer] (int): the player's peer id[br]
## [b]Outputs:[/b] bool: true when they may move on
func can_continue(peer: int) -> bool:
	return heroes_of(peer).all(func(h): return state.get("picks", {}).has(h.id))


## [b]render[/b]() -> void[br]
## Shows each hero's blessings to pick (with their stat checks) or what they got.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func render() -> void:
	add_text("Each hero chooses one blessing. Boons last for the rest of the run. Some must be earned with a QTE: the higher the stat, the easier it is, but fail and something goes wrong.", 8, Color("b0a8e0"))
	for h in Run.heroes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		body.add_child(row)
		var name_l := Art.label(h.name, 9)
		name_l.custom_minimum_size = Vector2(100, 0)
		row.add_child(name_l)
		if state.results.has(h.id):
			var r: Dictionary = state.results[h.id]
			var l := Art.rich_label(r.text, 9, Color("fff07a") if r.ok else Color("ff8a80"))
			l.custom_minimum_size = Vector2(480, 0)
			row.add_child(l)
		elif h.owner == Net.my_id() and _pending.has(h.id):
			row.add_child(Art.label("...", 9, Color("b0a8e0")))
		elif h.owner == Net.my_id():
			var offer: Array = state.offers.get(h.id, [])
			for b in offer:
				var req: Dictionary = Data.BOONS[b].get("req", {})
				var label := "%s\n%s" % [Data.BOONS[b].name, Data.BOONS[b].desc]
				if not req.is_empty():
					label += "  (%s check)" % Data.STAT_NAMES[req.stat]
				var btn := make_button(label, _choose.bind(h.id, b), _qte_busy, Vector2(160, 32))
				if not req.is_empty():
					btn.tooltip_text = "A %s check (%s): a QTE that's easier the more %s you have (yours: %d, the check is %d). Fail it and the blessing fizzles, and something bad happens." % [
						Data.STAT_NAMES[req.stat], Data.STAT_HINTS.get(req.stat, ""), Data.STAT_NAMES[req.stat], Run.stats(h)[req.stat], req.min]
				row.add_child(btn)
			if offer.is_empty():
				row.add_child(make_button("Nothing left to receive", send_choice.bind({"action": "pick", "hero": h.id, "boon": ""})))
		else:
			row.add_child(Art.label("Choosing...", 9, Color("b0a8e0")))


## [b]_choose[/b](hero_id: int, boon: String) -> void[br]
## Local: pick a boon; boons with a stat check play its QTE first.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param boon] (String): the blessing picked[br]
## [b]Outputs:[/b] none.
func _choose(hero_id: int, boon: String) -> void:
	if _qte_busy or _pending.has(hero_id):
		return
	var req: Dictionary = Data.BOONS[boon].get("req", {})
	if req.is_empty():
		send_choice({"action": "pick", "hero": hero_id, "boon": boon})
		return
	_pending[hero_id] = true
	clear_body()
	render()
	var kind: String = Data.STAT_CHECK_QTE.get(req.stat, "timing")
	var spd := Run.check_qte_speed(Run.hero(hero_id), req)
	var q := await run_qte(kind, spd, "%s - Earn %s!" % [hero_name(hero_id), Data.BOONS[boon].name], hero_id)
	send_choice({"action": "pick", "hero": hero_id, "boon": boon, "quality": q})


## [b]autoplay[/b]() -> void[br]
## Autoplay tests: picks for each of my heroes.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func autoplay() -> void:
	for h in my_heroes():
		if not state.picks.has(h.id) and not _pending.has(h.id):
			auto_once("pick_%d" % h.id, _auto_pick.bind(h.id), 0.4)


## [b]_auto_pick[/b](hero_id: int) -> void[br]
## Autoplay tests: picks a random offered blessing.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## [b]Outputs:[/b] none.
func _auto_pick(hero_id: int) -> void:
	var offer: Array = state.offers.get(hero_id, [])
	if offer.is_empty():
		send_choice({"action": "pick", "hero": hero_id, "boon": ""})
	else:
		_choose(hero_id, offer.pick_random())
