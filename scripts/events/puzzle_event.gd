extends "res://scripts/events/event_base.gd"
## Riddle / logic puzzle: every player answers the same multiple-choice question on their own.
## When all have answered, the host reveals the answer. Right: each of that player's heroes
## gets gold and a random item. Wrong: each of their heroes takes a little damage.
## The answer stays on the host until the reveal. Parts of some questions are written in old
## runes ([[...]] in Data) and stay garbled unless one of your heroes has the MAG to read them.

var _answer := -1  # host only


func host_build() -> Dictionary:
	var p: Dictionary = Data.PUZZLES.pick_random()
	var order := range(p.options.size())
	order.shuffle()
	var options: Array = order.map(func(i): return p.options[i])
	_answer = order.find(p.answer)
	var intro: Dictionary = Data.PUZZLE_INTROS[p.kind]
	return {"title": intro.name, "desc": intro.desc, "art": intro.art, "question": p.q, "req": p.get("req", {}),
		"options": options, "answers": {}, "correct": -1, "results": []}


func host_choice(sender: int, p: Dictionary) -> bool:
	if p.get("action", "") != "answer" or state.correct >= 0 or state.answers.has(sender):
		return false
	var idx := int(p.get("index", -1))
	if idx < 0 or idx >= state.options.size():
		return false
	state.answers[sender] = idx
	_maybe_reveal()
	return true


func host_auto(_h: Dictionary) -> void:
	_maybe_reveal()  # a player leaving may mean everyone left has answered


func _maybe_reveal() -> void:
	if state.correct >= 0:
		return
	for peer in Net.connected_peers():
		if not state.answers.has(peer):
			return
	state.correct = _answer
	for peer in state.answers:
		var right: bool = state.answers[peer] == _answer
		for h in heroes_of(peer):
			if right:
				var item: String = Run.roll_item()
				h.gold += Data.PUZZLE_REWARD_GOLD
				if not Run.give_item(h, item):
					h.gold += Data.sell_price(item)
				state.results.append("%s gains %d gold and a %s." % [h.name, Data.PUZZLE_REWARD_GOLD, Data.ability(item).name])
			else:
				state.results.append("%s is stung for %d damage." % [h.name, Run.hurt(h, Data.PUZZLE_PENALTY_HP)])
	log_auto("answer revealed: " + str(state.results))


func can_continue(_peer: int) -> bool:
	return state.get("correct", -1) >= 0


## Rune text is readable if any of this player's heroes meets the requirement.
func _can_read() -> bool:
	var req: Dictionary = state.get("req", {})
	return req.is_empty() or my_heroes().any(func(h): return Run.meets(h, req))


func _garble(text: String) -> String:
	var out := ""
	for ch in text:
		var c := ch.unicode_at(0)
		if ch >= "a" and ch <= "z":
			out += String.chr(97 + (c - 97 + 13) % 26).to_upper() if c % 3 == 0 else String.chr(97 + (c - 97 + 13) % 26)
		elif ch >= "A" and ch <= "Z":
			out += String.chr(65 + (c - 65 + 7) % 26)
		elif ch >= "0" and ch <= "9":
			out += "#"
		else:
			out += ch
	return out


func _question_text() -> String:
	var q: String = state.question
	var readable := _can_read()
	var re := RegEx.create_from_string("\\[\\[(.*?)\\]\\]")
	var out := q
	for m in re.search_all(q):
		var inner := m.get_string(1)
		out = out.replace(m.get_string(), inner if readable else "<%s>" % _garble(inner))
	return out


func render() -> void:
	add_text(_question_text(), 10, Color("7fd8e8"))
	var req: Dictionary = state.get("req", {})
	if not req.is_empty():
		var readers: Array = my_heroes().filter(func(h): return Run.meets(h, req))
		if readers.is_empty():
			add_text("Part of this is written in old runes. You need %s (%s) to read it - you'll have to guess." % [
				Data.req_text(req), Data.STAT_HINTS.get(req.stat, "")], 8, Color("ff8a80"))
		else:
			add_text("%s reads the old runes (%s %d)." % [readers[0].name, Data.STAT_NAMES[req.stat], Run.stats(readers[0])[req.stat]], 8, Color("7ee081"))
	var me := Net.my_id()
	var mine: int = state.answers.get(me, -1)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)
	for i in state.options.size():
		var b := make_button("%s) %s" % ["ABCD"[i], state.options[i]], send_choice.bind({"action": "answer", "index": i}),
			mine >= 0 or state.correct >= 0, Vector2(290, 22))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if state.correct == i:
			b.add_theme_color_override("font_disabled_color", Color("7ee081"))
			b.text += "   (correct)"
		elif mine == i:
			b.add_theme_color_override("font_disabled_color", Color("ff6b6b") if state.correct >= 0 else Color("f1c40f"))
			b.text += "   (your answer)"
		grid.add_child(b)
	if state.correct >= 0:
		for line in state.results:
			add_text(line, 9, Color("eeeaff"))
	elif mine >= 0:
		var n: int = state.answers.size()
		add_text("Answer locked in. Waiting for the others (%d/%d)..." % [n, state.get("peers", 1)], 9, Color("b0a8e0"))
	else:
		add_text("Right: +%d gold and an item per hero. Wrong: lose %d%% HP." % [Data.PUZZLE_REWARD_GOLD, int(Data.PUZZLE_PENALTY_HP * 100)], 8, Color("b0a8e0"))
		if mine < 0 and not grid.get_children().is_empty():
			grid.get_child(0).grab_focus.call_deferred()


func autoplay() -> void:
	if state.correct < 0 and not state.answers.has(Net.my_id()):
		auto_once("answer", func(): send_choice({"action": "answer", "index": randi() % state.options.size()}), 0.6)
