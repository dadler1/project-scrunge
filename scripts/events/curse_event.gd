extends "res://scripts/events/event_base.gd"
## Curse: one hero (the least cursed) must bear a lasting curse. Their player picks one of two
## curses and receives the event's gift, or tries to resist with a hard QTE: only a Perfect
## avoids the curse, anything else gets a random one of the two, and resisting forfeits the gift.


func host_build() -> Dictionary:
	var ev: Dictionary = Data.CURSE_EVENTS.pick_random()
	var heroes := Run.heroes.duplicate()
	heroes.shuffle()
	heroes.sort_custom(func(a, b): return a.curses.size() < b.curses.size())
	var victim: Dictionary = heroes[0]
	var pool: Array = Data.CURSES.keys().filter(func(c): return not victim.curses.has(c))
	pool.shuffle()
	return {
		"title": ev.name, "desc": ev.desc % victim.name, "art": ev.art, "say": ev.get("say", ""), "voice": ev.get("voice", ""),
		"event": Data.CURSE_EVENTS.find(ev), "victim": victim.id,
		"options": pool.slice(0, Data.CURSE_CHOICES), "outcome": "",
	}


func _gift_text(ev: Dictionary) -> String:
	if ev.has("gift_coins"):
		return "+" + Art.money(ev.gift_coins)
	if ev.has("gift_item"):
		return "a free %s" % Data.action(ev.gift_item).name
	return "nothing"


func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(state.victim)
	if state.outcome != "" or not may_act(sender, h):
		return false
	match p.get("action", ""):
		"accept":
			var curse: String = p.get("curse", "")
			if not state.options.has(curse) and not (state.options.is_empty() and curse == ""):
				return false
			_accept(h, curse)
			return true
		"resist":
			var q := clampi(int(p.get("quality", 0)), 0, 2)
			if q == 2 or state.options.is_empty():
				state.outcome = "%s resists the curse with a Perfect!" % h.name
			else:
				var curse: String = state.options.pick_random()
				Run.add_curse(h.id, curse)
				state.outcome = "%s fails to resist (%s) and is cursed with %s: %s" % [
					h.name, Data.QUALITY_NAMES[q], Data.CURSES[curse].name, Data.CURSES[curse].desc]
			log_auto(state.outcome)
			return true
	return false


func host_auto(h: Dictionary) -> void:
	if h.id == state.victim and state.outcome == "":
		_accept(h, state.options[0] if not state.options.is_empty() else "")


func _accept(h: Dictionary, curse: String) -> void:
	var ev: Dictionary = Data.CURSE_EVENTS[state.event]
	if curse != "":
		Run.add_curse(h.id, curse)
	if ev.has("gift_coins"):
		h.coins += ev.gift_coins
	if ev.has("gift_item") and not Run.give_item(h, ev.gift_item):
		h.coins += Data.sell_price(ev.gift_item)  # full bag: take the value instead
	if curse != "":
		state.outcome = "%s accepts %s (%s) and receives %s." % [h.name, Data.CURSES[curse].name, Data.CURSES[curse].desc, _gift_text(ev)]
	else:
		state.outcome = "%s is already cursed by everything here, and receives %s." % [h.name, _gift_text(ev)]
	log_auto(state.outcome)


func can_continue(_peer: int) -> bool:
	return state.get("outcome", "") != ""


func render() -> void:
	var h := Run.hero(state.victim)
	if state.outcome != "":
		add_text(state.outcome, 10, Color("c88ae8"))
		add_text("Curses last until cleansed at a shop or rest site.", 8, Color("b0a8e0"))
		return
	if h.owner != Net.my_id():
		add_text("Waiting for %s to choose a curse..." % h.name, 9, Color("b0a8e0"))
		return
	if _qte_busy:
		add_text("Resisting...", 9, Color("b0a8e0"))
		return
	var ev: Dictionary = Data.CURSE_EVENTS[state.event]
	add_text("%s must bear a curse. Choose one (and receive %s):" % [h.name, _gift_text(ev)], 9)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	for c in state.options:
		var cd: Dictionary = Data.CURSES[c]
		row.add_child(make_button("Accept %s\n%s" % [cd.name, cd.desc],
			send_choice.bind({"action": "accept", "curse": c}), false, Vector2(190, 36)))
	if state.options.is_empty():
		row.add_child(make_button("Accept gift", send_choice.bind({"action": "accept", "curse": ""}), false, Vector2(190, 36)))
	row.add_child(make_button("Resist!\nPerfect QTE needed. No gift.", _resist, false, Vector2(190, 36)))


func _resist() -> void:
	if _qte_busy:
		return
	var h := Run.hero(state.victim)
	clear_body()
	_qte_busy = true
	render()
	var q := await run_qte(Data.CURSE_RESIST.qte, Data.CURSE_RESIST.speed, "%s - Resist the curse!" % h.name, h.id)
	send_choice({"action": "resist", "quality": q})


func autoplay() -> void:
	var h := Run.hero(state.victim)
	if state.outcome == "" and h.owner == Net.my_id():
		auto_once("choose", func():
			if randf() < 0.3:
				_resist()
			else:
				send_choice({"action": "accept", "curse": state.options.pick_random() if not state.options.is_empty() else ""}))
