extends "res://scripts/events/event_base.gd"
## Trap: every hero plays the trap's QTE. Damage depends on the result (never below 1 HP);
## a Perfect turns up a little gold, and some traps curse heroes who Miss. Heroes with the
## trap's disarm stat (e.g. SPD 8) can disarm it safely instead.

var _pending := {}  # local: hero ids whose QTE is running or queued


func host_build() -> Dictionary:
	var id: String = Data.TRAPS.keys().pick_random()
	var t: Dictionary = Data.TRAPS[id]
	return {"title": t.name, "desc": t.desc, "art": "icon_trap", "trap": id, "results": {}}


func _trap() -> Dictionary:
	return Data.TRAPS[state.trap]


func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(int(p.get("hero", -1)))
	if not may_act(sender, h) or state.results.has(h.id):
		return false
	match p.get("action", ""):
		"qte":
			_resolve(h, clampi(int(p.get("quality", 0)), 0, 2))
			return true
		"disarm":
			if not Run.meets(h, _trap().get("disarm", {})):
				return false
			h.gold += Data.TRAP_PERFECT_GOLD
			state.results[h.id] = {"quality": 2, "damage": 0, "gold": Data.TRAP_PERFECT_GOLD, "curse": "", "disarmed": true}
			log_auto("%s disarms the trap" % h.name)
			return true
	return false


func host_auto(h: Dictionary) -> void:
	if not state.results.has(h.id):
		_resolve(h, 1)


func _disarm_text() -> String:
	var d: Dictionary = _trap().get("disarm", {})
	return "" if d.is_empty() else "%s (needs %s - %s)" % [d.verb, Data.req_text(d), Data.STAT_HINTS.get(d.stat, "")]


func _resolve(h: Dictionary, q: int) -> void:
	var t := _trap()
	var lost := Run.hurt(h, t.damage[q])
	var r := {"quality": q, "damage": lost, "gold": 0, "curse": ""}
	if q == 2:
		h.gold += Data.TRAP_PERFECT_GOLD
		r.gold = Data.TRAP_PERFECT_GOLD
	if q == 0 and t.has("curse_on_miss") and not h.curses.has(t.curse_on_miss):
		Run.add_curse(h.id, t.curse_on_miss)
		r.curse = t.curse_on_miss
	state.results[h.id] = r
	log_auto("%s: %s, -%d HP" % [h.name, Data.QUALITY_NAMES[q], lost])


func can_continue(_peer: int) -> bool:
	return state.get("results", {}).size() >= Run.heroes.size()


func render() -> void:
	var t := _trap()
	var dmg: Array = t.damage.map(func(d): return "%d%%" % int(d * 100))
	add_text("Each hero must react! Damage taken (of max HP): Miss %s, Good %s, Perfect %s." % dmg, 8, Color("b0a8e0"))
	if t.has("disarm"):
		add_text("Disarm: %s. Safe, and you keep the loot." % _disarm_text(), 8, Color("7fd8e8"))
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
			txt += "Unharmed." if r.damage == 0 else "Took %d damage." % r.damage
			if r.gold > 0:
				txt += " Found %d gold!" % r.gold
			if r.curse != "":
				txt += " Cursed: %s!" % Data.CURSES[r.curse].name
			row.add_child(Art.label(txt, 9, [Color("ff6b6b"), Color("7ee081"), Color("f1c40f")][r.quality]))
		elif h.owner == Net.my_id():
			if _pending.has(h.id):
				row.add_child(Art.label("...", 9, Color("b0a8e0")))
			else:
				row.add_child(make_button("%s!" % t.verb, _play.bind(h.id), _qte_busy, Vector2(140, 18)))
				if t.has("disarm"):
					var ok := Run.meets(h, t.disarm)
					var b := make_button("Disarm (%s %d/%d)" % [Data.STAT_NAMES[t.disarm.stat], Run.stats(h)[t.disarm.stat], t.disarm.min],
						send_choice.bind({"action": "disarm", "hero": h.id}), not ok or _qte_busy, Vector2(150, 18))
					b.icon = Art.icon(t.disarm.stat)
					b.tooltip_text = _disarm_text() if ok else "Not enough %s to disarm: %s." % [Data.STAT_HINTS.get(t.disarm.stat, t.disarm.stat), _disarm_text()]
					row.add_child(b)
		else:
			row.add_child(Art.label("Waiting for %s..." % Net.players.get(h.owner, {}).get("name", "their player"), 9, Color("b0a8e0")))


func _play(hero_id: int) -> void:
	if _qte_busy or _pending.has(hero_id):
		return
	_pending[hero_id] = true
	clear_body()
	render()
	var t := _trap()
	var q := await run_qte(t.qte, t.speed, "%s - %s!" % [hero_name(hero_id), t.verb], hero_id)
	send_choice({"action": "qte", "hero": hero_id, "quality": q})


func autoplay() -> void:
	for h in my_heroes():
		if not state.results.has(h.id):
			if Run.meets(h, _trap().get("disarm", {"stat": "hp", "min": 99999})):
				auto_once("qte_%d" % h.id, send_choice.bind({"action": "disarm", "hero": h.id}), 0.4)
			else:
				auto_once("qte_%d" % h.id, func(): _auto_play(h.id), 0.4)


func _auto_play(hero_id: int) -> void:
	while _qte_busy:
		await get_tree().create_timer(0.2).timeout
		if not is_inside_tree():
			return
	_play(hero_id)
