extends "res://scripts/events/event_base.gd"
## [b]puzzle_event.gd[/b]: Riddle / logic puzzle: every player answers the same multiple-choice
## question on their own. When all have answered, the host reveals the answer. Right: each of that
## player's heroes gets coins and a random item. Wrong: each of their heroes takes a little damage.
## The answer stays on the host until the reveal. Parts of some questions are written in old runes
## ([[...]] in Data). Each player rolls once to read them, helped by their best hero's INT: a low
## roll reads nothing, a middling one some of the words, a great one all of it.
##
## [b]Relationships:[/b] extends res://scripts/events/event_base.gd; a room (extends event_base.gd)
## for Unknown doors; questions and rewards in Data.PUZZLES.[br]
## [b]Functions:[/b] host_build, _roll_reading, host_choice, host_auto, _maybe_reveal, can_continue,
## _my_reading, _read_runes, _garble, _question_text, render, autoplay.

var _answer := -1  # host only


## [b]host_build[/b]() -> Dictionary[br]
## Host: picks a question, shuffles its options (remembering the answer), and rolls each player's
## rune reading.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: the room's first state
func host_build() -> Dictionary:
	var p: Dictionary = Data.PUZZLES.pick_random()
	var order := range(p.options.size())
	order.shuffle()
	var options: Array = order.map(func(i): return p.options[i])
	_answer = order.find(p.answer)
	var intro: Dictionary = Data.PUZZLE_INTROS[p.kind]
	var req: Dictionary = p.get("req", {})
	var reading := {}
	if not req.is_empty():
		for peer in Net.connected_peers():
			reading[peer] = _roll_reading(peer, req)
	return {"title": intro.name, "desc": intro.desc, "art": intro.art, "say": intro.get("say", ""), "voice": intro.get("voice", ""), "question": p.q, "req": req,
		"reading": reading, "options": options, "answers": {}, "correct": -1, "results": []}


## [b]_roll_reading[/b](peer: int, req: Dictionary) -> Dictionary[br]
## Host: one player's attempt at the runes, with their best hero for the stat. level 0 = nothing, 1
## = some words, 2 = all of it.[br]
## [b]Inputs:[/b][br]
## - [param peer] (int): the player's peer id[br]
## - [param req] (Dictionary): the question's rune check ({"stat", "min"})[br]
## [b]Outputs:[/b] Dictionary: {"level", "seed", "reader", "stat"}
func _roll_reading(peer: int, req: Dictionary) -> Dictionary:
	var best := {}
	for h in heroes_of(peer):
		if best.is_empty() or Run.stats(h)[req.stat] > Run.stats(best)[req.stat]:
			best = h
	if best.is_empty():
		return {"level": 0, "seed": 0, "reader": ""}
	var roll: float = randf() + Data.RUNE_ROLL_STEP * (Run.stats(best)[req.stat] - req.min)
	var level: int = 2 if roll >= Data.RUNE_FULL else (1 if roll >= Data.RUNE_PARTIAL else 0)
	return {"level": level, "seed": randi(), "reader": best.name, "stat": Run.stats(best)[req.stat]}


## [b]host_choice[/b](sender: int, p: Dictionary) -> bool[br]
## Host: records a player's answer (once each) and reveals when everyone has answered.[br]
## [b]Inputs:[/b][br]
## - [param sender] (int): the peer id of the player who sent the choice[br]
## - [param p] (Dictionary): the choice ({"action", ...})[br]
## [b]Outputs:[/b] bool: true if it was a new answer
func host_choice(sender: int, p: Dictionary) -> bool:
	if p.get("action", "") != "answer" or state.correct >= 0 or state.answers.has(sender):
		return false
	var idx := int(p.get("index", -1))
	if idx < 0 or idx >= state.options.size():
		return false
	state.answers[sender] = idx
	_maybe_reveal()
	return true


## [b]host_auto[/b](_h: Dictionary) -> void[br]
## Host: a player left, so everyone left may have answered.[br]
## [b]Inputs:[/b][br]
## - [param _h] (Dictionary): a hero whose player left (unused)[br]
## [b]Outputs:[/b] none.
func host_auto(_h: Dictionary) -> void:
	_maybe_reveal()  # a player leaving may mean everyone left has answered


## [b]_maybe_reveal[/b]() -> void[br]
## Host: once every player has answered, reveals the answer and rewards or hurts each player's
## heroes.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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
				h.coins += Data.PUZZLE_REWARD_COINS
				if not Run.give_item(h, item):
					h.coins += Data.sell_price(item)
				state.results.append("%s gains %s and a %s." % [h.name, Art.money(Data.PUZZLE_REWARD_COINS), Data.action(item).name])
			else:
				state.results.append("%s is stung for %d damage." % [h.name, Run.hurt(h, Data.PUZZLE_PENALTY_HP)])
	log_auto("answer revealed: " + str(state.results))


## [b]can_continue[/b](_peer: int) -> bool[br]
## Whether the answer has been revealed.[br]
## [b]Inputs:[/b][br]
## - [param _peer] (int): the player's peer id (unused)[br]
## [b]Outputs:[/b] bool: true after the reveal
func can_continue(_peer: int) -> bool:
	return state.get("correct", -1) >= 0


## [b]_my_reading[/b]() -> Dictionary[br]
## How much of the runes this player read: 0 nothing, 1 some words, 2 all.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: {"level", ...} for this player
func _my_reading() -> Dictionary:
	if state.get("req", {}).is_empty():
		return {"level": 2}
	return state.get("reading", {}).get(Net.my_id(), {"level": 0, "seed": 0, "reader": ""})


## [b]_read_runes[/b](inner: String, reading: Dictionary, part: int) -> String[br]
## Rune text as this player sees it: some words readable on a partial reading (at least one readable
## and one garbled when there are several words).[br]
## [b]Inputs:[/b][br]
## - [param inner] (String): the rune text[br]
## - [param reading] (Dictionary): this player's reading[br]
## - [param part] (int): which rune passage it is in the question[br]
## [b]Outputs:[/b] String: the text as this player sees it
func _read_runes(inner: String, reading: Dictionary, part: int) -> String:
	match int(reading.get("level", 0)):
		2:
			return inner
		0:
			return "<%s>" % _garble(inner)
	var words := inner.split(" ")
	var rng := RandomNumberGenerator.new()
	rng.seed = int(reading.get("seed", 0)) + part
	var shown: Array = []
	for w in words:
		shown.append(rng.randf() < 0.5)
	if words.size() > 1:
		if not shown.has(true):
			shown[rng.randi() % words.size()] = true
		if not shown.has(false):
			shown[rng.randi() % words.size()] = false
	var out: Array = []
	for i in words.size():
		out.append(words[i] if shown[i] else "<%s>" % _garble(words[i]))
	return " ".join(out)


## [b]_garble[/b](text: String) -> String[br]
## Turns words into unreadable rune gibberish (the same each time).[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the words[br]
## [b]Outputs:[/b] String: the garbled text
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


## [b]_question_text[/b]() -> String[br]
## The question as this player sees it, runes read or garbled.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] String: the question text
func _question_text() -> String:
	var q: String = state.question
	var reading := _my_reading()
	var re := RegEx.create_from_string("\\[\\[(.*?)\\]\\]")
	var out := q
	var part := 0
	for m in re.search_all(q):
		out = out.replace(m.get_string(), _read_runes(m.get_string(1), reading, part))
		part += 1
	return out


## [b]render[/b]() -> void[br]
## Shows the question, how well your hero read the runes, the options (or the answer and results
## after the reveal).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func render() -> void:
	add_text(_question_text(), 10, Color("7fd8e8"))
	var req: Dictionary = state.get("req", {})
	if not req.is_empty():
		var r := _my_reading()
		var who: String = r.get("reader", "")
		var stat := "%s %d" % [Data.STAT_NAMES[req.stat], r.get("stat", 0)]
		match int(r.level):
			2:
				add_text("Part of this is written in old runes. %s reads all of it (%s)." % [who, stat], 8, Color("7ee081"))
			1:
				add_text("Part of this is written in old runes. %s makes out some of the words (%s)." % [who, stat], 8, Color("f1c40f"))
			_:
				add_text("Part of this is written in old runes. %s can't make out a single word (%s) - you'll have to guess." % [who, stat], 8, Color("ff8a80"))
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
		add_text("Right: +%s and an item per hero. Wrong: lose %d%% HP." % [Art.money(Data.PUZZLE_REWARD_COINS), int(Data.PUZZLE_PENALTY_HP * 100)], 8, Color("b0a8e0"))
		if mine < 0 and not grid.get_children().is_empty():
			grid.get_child(0).grab_focus.call_deferred()


## [b]autoplay[/b]() -> void[br]
## Autoplay tests: answers at random.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func autoplay() -> void:
	if state.correct < 0 and not state.answers.has(Net.my_id()):
		auto_once("answer", func(): send_choice({"action": "answer", "index": randi() % state.options.size()}), 0.6)
