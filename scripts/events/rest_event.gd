extends "res://scripts/events/event_base.gd"
## Rest site: each hero either rests (heal a share of max HP) or cleanses their oldest curse.


func host_build() -> Dictionary:
	return {"title": "Campfire", "art": "icon_rest", "choices": {},
		"desc": "A quiet alcove with a crackling fire. The monsters keep their distance. Each hero can rest or purge a curse."}


func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(int(p.get("hero", -1)))
	if not may_act(sender, h) or state.choices.has(h.id):
		return false
	match p.get("action", ""):
		"rest":
			state.choices[h.id] = "Rested and recovered %d HP." % Run.heal(h, Data.REST_HEAL)
		"cleanse":
			var removed := Run.remove_curse(h.id)
			if removed == "":
				return false
			state.choices[h.id] = "Purged the %s curse." % Data.CURSES[removed].name
		_:
			return false
	log_auto("%s: %s" % [h.name, state.choices[h.id]])
	return true


func host_auto(h: Dictionary) -> void:
	if not state.choices.has(h.id):
		state.choices[h.id] = "Rested and recovered %d HP." % Run.heal(h, Data.REST_HEAL)


func can_continue(peer: int) -> bool:
	return heroes_of(peer).all(func(h): return state.get("choices", {}).has(h.id))


func render() -> void:
	for h in Run.heroes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		body.add_child(row)
		var name_l := Art.label(h.name, 9)
		name_l.custom_minimum_size = Vector2(110, 0)
		row.add_child(name_l)
		if state.choices.has(h.id):
			row.add_child(Art.label(state.choices[h.id], 9, Color("7ee081")))
		elif h.owner == Net.my_id():
			var max_hp: int = Run.stats(h).hp
			var gain := mini(max_hp - h.hp, int(round(max_hp * Data.REST_HEAL)))
			row.add_child(make_button("Rest (+%d HP)" % gain, send_choice.bind({"action": "rest", "hero": h.id}), false, Vector2(120, 20)))
			var cleanse := "Cleanse %s" % Data.CURSES[h.curses[0]].name if not h.curses.is_empty() else "Cleanse (no curse)"
			row.add_child(make_button(cleanse, send_choice.bind({"action": "cleanse", "hero": h.id}), h.curses.is_empty(), Vector2(140, 20)))
		else:
			row.add_child(Art.label("Deciding...", 9, Color("b0a8e0")))


func autoplay() -> void:
	for h in my_heroes():
		if not state.choices.has(h.id):
			var cleanse: bool = not h.curses.is_empty() and h.hp > Run.stats(h).hp / 2
			auto_once("rest_%d" % h.id, send_choice.bind({"action": "cleanse" if cleanse else "rest", "hero": h.id}), 0.4)
