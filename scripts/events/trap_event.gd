extends "res://scripts/events/event_base.gd"
## [b]trap_event.gd[/b]: Trap: every hero either reacts (the trap's QTE: damage depends on the
## result, never below 1 HP; a Perfect turns up a few coins; some traps curse heroes who Miss) or
## tries to disarm it. Disarming is the same kind of QTE, easier the higher the trap's stat (e.g.
## DEX for the spike pit) and the hero's DEX: Good or Perfect is safe and keeps the loot, a Miss
## takes the trap's Miss damage. Nothing is ever locked behind a stat.
##
## [b]Relationships:[/b] extends res://scripts/events/event_base.gd; a room (extends event_base.gd)
## for Unknown doors; traps in Data.TRAPS.[br]
## [b]Functions:[/b] host_build, _trap, host_choice, host_auto, _resolve, can_continue, _odds,
## render, _play, autoplay, _auto_play.

var _pending := {}  # local: hero ids whose QTE is running or queued


## [b]host_build[/b]() -> Dictionary[br]
## Host: picks a trap.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: the room's first state
func host_build() -> Dictionary:
	var id: String = Data.TRAPS.keys().pick_random()
	var t: Dictionary = Data.TRAPS[id]
	return {"title": t.name, "desc": t.desc, "art": t.get("art", "icon_trap"), "trap": id, "results": {}}


## [b]_trap[/b]() -> Dictionary[br]
## The room's trap.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: its Data.TRAPS entry
func _trap() -> Dictionary:
	return Data.TRAPS[state.trap]


## [b]host_choice[/b](sender: int, p: Dictionary) -> bool[br]
## Host: a hero's reaction or disarm result.[br]
## [b]Inputs:[/b][br]
## - [param sender] (int): the peer id of the player who sent the choice[br]
## - [param p] (Dictionary): the choice ({"action", ...})[br]
## [b]Outputs:[/b] bool: true if it was a new result
func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(int(p.get("hero", -1)))
	if not may_act(sender, h) or state.results.has(h.id):
		return false
	var q := clampi(int(p.get("quality", 0)), 0, 2)
	match p.get("action", ""):
		"qte":
			_resolve(h, q)
			return true
		"disarm":
			if not _trap().has("disarm"):
				return false
			if q == 0:
				_resolve(h, 0)
				state.results[h.id].failed_disarm = true
				return true
			h.coins += Data.TRAP_PERFECT_COINS
			state.results[h.id] = {"quality": q, "damage": 0, "coins": Data.TRAP_PERFECT_COINS, "curse": "", "disarmed": true}
			log_auto("%s disarms the trap" % h.name)
			return true
	return false


## [b]host_auto[/b](h: Dictionary) -> void[br]
## Host: a Good reaction for a hero whose player left.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero (a Run.heroes entry)[br]
## [b]Outputs:[/b] none.
func host_auto(h: Dictionary) -> void:
	if not state.results.has(h.id):
		_resolve(h, 1)


## [b]_resolve[/b](h: Dictionary, q: int) -> void[br]
## Host: a hero reacted: they take the trap's damage for the result; a Perfect finds coins, a Miss
## may curse them.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero (a Run.heroes entry)[br]
## - [param q] (int): the QTE result[br]
## [b]Outputs:[/b] none.
func _resolve(h: Dictionary, q: int) -> void:
	var t := _trap()
	var lost := Run.hurt(h, t.damage[q])
	var r := {"quality": q, "damage": lost, "coins": 0, "curse": ""}
	if q == 2:
		h.coins += Data.TRAP_PERFECT_COINS
		r.coins = Data.TRAP_PERFECT_COINS
	if q == 0 and t.has("curse_on_miss") and not h.curses.has(t.curse_on_miss):
		Run.add_curse(h.id, t.curse_on_miss)
		r.curse = t.curse_on_miss
	state.results[h.id] = r
	log_auto("%s: %s, -%d HP" % [h.name, Data.QUALITY_NAMES[q], lost])


## [b]can_continue[/b](_peer: int) -> bool[br]
## Whether every hero has dealt with the trap.[br]
## [b]Inputs:[/b][br]
## - [param _peer] (int): the player's peer id (unused)[br]
## [b]Outputs:[/b] bool: true once all have
func can_continue(_peer: int) -> bool:
	return state.get("results", {}).size() >= Run.heroes.size()


## [b]_odds[/b](h: Dictionary) -> String[br]
## How a hero's stat compares with the disarm check, in words.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] String: "easy", "fair" or "hard"
func _odds(h: Dictionary) -> String:
	var d: Dictionary = _trap().disarm
	var diff: int = Run.stats(h)[d.stat] - d.min
	if diff >= 3:
		return "easy"
	if diff >= 0:
		return "fair"
	if diff >= -3:
		return "hard"
	return "very hard"


## [b]render[/b]() -> void[br]
## Shows the trap's rules and, per hero, React and Disarm buttons or their result.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func render() -> void:
	var t := _trap()
	var dmg: Array = t.damage.map(func(d): return "%d%%" % int(d * 100))
	add_text("React: avoid the trap. Damage taken (of max HP): Miss %s, Good %s, Perfect %s." % dmg, 8, Color("b0a8e0"))
	if t.has("disarm"):
		add_text("Disarm: %s. A QTE that's easier with more %s (%s). Good or Perfect: no damage and you keep the loot. Miss: %s damage." % [
			t.disarm.verb.to_lower(), Data.STAT_NAMES[t.disarm.stat], Data.STAT_HINTS.get(t.disarm.stat, ""), dmg[0]], 8, Color("7fd8e8"))
	for h in Run.heroes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		body.add_child(row)
		var name_l := Art.label(h.name, 9)
		name_l.custom_minimum_size = Vector2(110, 0)
		row.add_child(name_l)
		if state.results.has(h.id):
			var r: Dictionary = state.results[h.id]
			var txt := "%s! " % Data.QUALITY_NAMES[r.quality]
			if r.get("disarmed", false):
				txt = "Disarmed it! "
			elif r.get("failed_disarm", false):
				txt = "The disarm went wrong! "
			txt += "Unharmed." if r.damage == 0 else "Took %d damage." % r.damage
			if r.coins > 0:
				txt += " Found %s!" % Art.money(r.coins)
			if r.curse != "":
				txt += " Cursed: %s!" % Data.CURSES[r.curse].name
			row.add_child(Art.rich_label(txt, 9, [Color("ff6b6b"), Color("7ee081"), Color("f1c40f")][r.quality]))
		elif h.owner == Net.my_id():
			if _pending.has(h.id):
				row.add_child(Art.label("...", 9, Color("b0a8e0")))
			else:
				row.add_child(make_button("%s!" % t.verb, _play.bind(h.id, false), _qte_busy, Vector2(150, 18)))
				if t.has("disarm"):
					var stat: String = t.disarm.stat
					var b := make_button("Disarm (%s: %s)" % [Data.STAT_NAMES[stat], _odds(h)], _play.bind(h.id, true), _qte_busy, Vector2(150, 18))
					b.tooltip_text = "%s. Your %s is %d (the check is %d): the more you have, the slower and easier the QTE." % [
						t.disarm.verb, Data.STAT_NAMES[stat], Run.stats(h)[stat], t.disarm.min]
					row.add_child(b)
		else:
			row.add_child(Art.label("Waiting for %s..." % Net.players.get(h.owner, {}).get("name", "their player"), 9, Color("b0a8e0")))


## [b]_play[/b](hero_id: int, disarm: bool) -> void[br]
## Plays a hero's reaction or disarm QTE and sends the result.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param disarm] (bool): true to disarm, false to react[br]
## [b]Outputs:[/b] none.
func _play(hero_id: int, disarm: bool) -> void:
	if _qte_busy or _pending.has(hero_id):
		return
	_pending[hero_id] = true
	clear_body()
	render()
	var t := _trap()
	var q: int
	if disarm:
		var spd: float = t.speed * Run.check_qte_speed(Run.hero(hero_id), t.disarm)
		q = await run_qte(t.qte, spd, "%s - %s!" % [hero_name(hero_id), t.disarm.verb], hero_id, true)
	else:
		q = await run_qte(t.qte, t.speed, "%s - %s!" % [hero_name(hero_id), t.verb], hero_id)
	send_choice({"action": "disarm" if disarm else "qte", "hero": hero_id, "quality": q})


## [b]autoplay[/b]() -> void[br]
## Autoplay tests: plays each of my heroes' turns.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func autoplay() -> void:
	for h in my_heroes():
		if not state.results.has(h.id):
			auto_once("qte_%d" % h.id, func(): _auto_play(h.id), 0.4)


## [b]_auto_play[/b](hero_id: int) -> void[br]
## Autoplay tests: once no QTE is running, reacts or disarms at random.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## [b]Outputs:[/b] none.
func _auto_play(hero_id: int) -> void:
	while _qte_busy:
		await get_tree().create_timer(0.2).timeout
		if not is_inside_tree():
			return
	_play(hero_id, _trap().has("disarm") and randf() < 0.5)
