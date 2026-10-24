extends Control
## Combat controller. The host runs the turn loop and all rules; every peer (host included)
## renders from the state snapshots the host broadcasts. Players only send their choices
## and QTE results to the host.
##
## Every monster always shows its next action (its intent) so players can plan. Each targeted
## hero defends against an attack with a minigame and sends back a grade for each hit.
##
## Host -> all  : _c_state, _c_turn, _c_intent, _c_victory, _c_end
## Peer -> host : _h_action, _h_defense, _h_reward

const Rules = preload("res://scripts/combat/combat_rules.gd")
const CombatUI = preload("res://scripts/combat/combat_ui.gd")

const TURN_DELAY := 1.2
const ENEMY_WINDUP := 0.6

## Latest snapshot from the host: {"combatants": [...], "round", "active", "phase", "encounter"}
var state := {}
var ui: CombatUI

# ---- host only
var _started := false
var _intent := {}          # current enemy attack waiting for defenses
var _defenses := {}        # target uid -> [defense grade per hit] (0 Miss, 1 Hit, 2 Perfect)
var _intent_serial := 0
var _rewards := {}         # hero id -> loot; erased as players confirm
var _next_enemy_uid := 100
var _perfects := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ui = CombatUI.new()
	ui.combat = self
	add_child(ui)
	ui.action_chosen.connect(_on_local_action)
	ui.defense_chosen.connect(_on_local_defense)
	ui.reward_chosen.connect(_on_local_reward)
	ui.leave_pressed.connect(Net.leave)
	if Net.is_host():
		Net.peer_scene_ready.connect(_on_peer_ready)
	Net.report_scene_ready()


func _on_peer_ready(_id: int) -> void:
	if not _started and Net.all_peers_ready():
		_started = true
		_host_setup()


func _owner_connected(c: Dictionary) -> bool:
	return Net.connected_peers().has(c.get("owner", -1))


func _sleep(seconds: float) -> bool:
	await get_tree().create_timer(seconds).timeout
	return is_inside_tree()


func _send_host(method: StringName, payload: Dictionary) -> void:
	if Net.is_host():
		call(method, payload)
	else:
		rpc_id(1, method, payload)


# ================================================================ host: setup & turn loop

func _host_setup() -> void:
	var cs: Array = []
	for h in Run.heroes:
		var s := Run.stats(h)
		cs.append({
			"uid": h.id, "team": "party", "owner": h.owner, "name": h.name, "kind": h["class"],
			"hp": h.hp, "max_hp": s.hp, "mana": int(round(s.mana * Run.start_mana_fraction(h))), "max_mana": s.mana,
			"stamina": s.stamina, "max_stamina": s.stamina,
			"atk": s.atk, "pow": s.pow, "dex": s.dex, "int": s.int, "def": s.def, "pres": s.pres, "mres": s.mres, "spd": s.spd,
			"alive": h.hp > 0, "revived": false, "status": {},
			"abilities": Run.abilities(h), "cantrips": h.cantrips.duplicate(),
			"items": Run.items(h), "cantrips_used": [],
			"passive": Data.CLASSES[h["class"]].get("passive", {}).get("id", ""),
			"gear": {"weapon": h.equipment.weapon, "armor": h.equipment.armor},
		})
	var kind := Run.encounter_kind()
	var group: Array = Data.FLOOR_ENCOUNTERS[Run.floor_num][kind].pick_random().duplicate()
	var n := Run.heroes.size()
	if kind == "normal" and n >= 3:
		group.append(group.pick_random())
	state = {"combatants": cs, "round": 1, "acted": [], "active": -1, "phase": "start", "encounter": kind}
	for m in group:
		state.combatants.append(_make_enemy(m))
	for e in Rules.team(state, "enemy"):
		Rules.roll_intent(state, e)
	var names := ", ".join(group.map(func(m): return Data.MONSTERS[m].name))
	var title: String = {"elite": "An elite foe appears", "boss": "The floor's guardian awakens"}.get(kind, "Enemies appear")
	_c_state.rpc(state, [{"type": "log", "text": "%s: %s!" % [title, names]}])
	if await _sleep(1.2):
		_next_turn()


func _make_enemy(m: String) -> Dictionary:
	var md: Dictionary = Data.MONSTERS[m]
	var hp := int(round(md.stats.hp * (1.0 + 0.5 * (Run.heroes.size() - 1))))
	var e := {
		"uid": _next_enemy_uid, "team": "enemy", "owner": 0, "name": md.name, "kind": m,
		"hp": hp, "max_hp": hp, "atk": md.stats.atk, "int": md.stats.int,
		"pres": md.stats.pres, "mres": md.stats.mres, "spd": md.stats.spd, "alive": true, "status": {},
		"elite": md.get("elite", false), "boss": md.get("boss", false), "intent": {},
	}
	_next_enemy_uid += 1
	if md.has("pattern"):
		e.pattern_i = 0
	return e


func _next_turn() -> void:
	if _check_end():
		return
	# Speed decides every pick, so haste/slow applied mid-round changes who goes next.
	var c := Rules.next_actor(state)
	if c.is_empty():
		state.round += 1
		state.acted = []
		c = Rules.next_actor(state)
	state.acted.append(c.uid)
	state.active = c.uid
	var events: Array = []
	var can_act := Rules.tick_turn_start(c, events)
	if not can_act:
		if c.team == "enemy" and c.alive:
			Rules.roll_intent(state, c)  # a stunned monster loses this action
		state.phase = "skip"
		_c_state.rpc(state, events)
		if await _sleep(TURN_DELAY):
			_next_turn()
		return
	if c.team == "party":
		state.phase = "player_turn"
		_c_state.rpc(state, events)
		_c_turn.rpc(c.uid)
		if not _owner_connected(c):
			if await _sleep(0.8):
				_auto_act(c)
	else:
		state.phase = "enemy_turn"
		_c_state.rpc(state, events)
		if await _sleep(ENEMY_WINDUP):
			_enemy_act(c)


## Hero whose player disconnected: basic attack on a random enemy.
func _auto_act(c: Dictionary) -> void:
	var targets := Rules.valid_targets(state, c, "enemy")
	if targets.is_empty():
		return
	_h_action({"uid": c.uid, "action": "use", "use": c.abilities[0], "target": targets.pick_random(), "quality": 1})


func _enemy_act(c: Dictionary) -> void:
	var action := Data.monster_action(c.kind, c.intent.get("action", ""))
	var events: Array = []
	if action.has("summon") or action.target == "self" or not action.has("power"):
		Rules.log_event(events, "%s uses %s!" % [c.name, action.name])
		Rules.monster_say(c, action.id, events)
		if action.has("summon"):
			_summon(c, action, events)
		elif action.target == "self":
			events.append({"type": "act", "uid": c.uid, "targets": [c.uid], "fx": action.get("fx", "buff")})
			for eff in action.get("effects", []):
				Rules.add_status(c, eff, c, 1, events)
		else:
			# Pure debuffs can't be defended against.
			var targets := Rules.live_targets(state, action, c.intent)
			events.append({"type": "act", "uid": c.uid, "targets": targets, "fx": action.get("fx", "debuff")})
			for uid in targets:
				for eff in action.get("effects", []):
					Rules.add_status(Rules.find(state, uid), eff, c, 1, events)
		if action.has("telegraph"):
			Rules.log_event(events, action.telegraph)
		_self_effects(c, action, events)
		Rules.roll_intent(state, c)
		state.phase = "resolving"
		_c_state.rpc(state, events)
		if await _sleep(TURN_DELAY):
			_next_turn()
		return
	var targets := Rules.live_targets(state, action, c.intent)
	_intent_serial += 1
	_intent = {"serial": _intent_serial, "attacker": c.uid, "action": action, "targets": targets,
		"beats": Rules.action_beats(action), "force": Rules.action_force(action)}
	_defenses = {}
	state.phase = "enemy_intent"
	var say: Array = []
	Rules.monster_say(c, action.id, say)  # a taunt as it winds up
	_c_state.rpc(state, say)
	_c_intent.rpc(_intent)
	for uid in targets:
		var t := Rules.find(state, uid)
		if not _owner_connected(t):
			_defenses[uid] = _intent.beats.map(func(_b): return 1)  # nobody to play it: a plain Hit
	_maybe_resolve_intent()
	# Safety net so a stalled client can't freeze the fight (co-op only): after the Defend!
	# countdown and a generous minigame, anyone who hasn't answered takes plain Hits.
	if not Net.is_online():
		return
	var serial := _intent_serial
	if await _sleep(Data.DEFENSE_COUNTDOWN + 20.0) and _intent.get("serial", -1) == serial:
		for uid in _intent.targets:
			if not _defenses.has(uid):
				_defenses[uid] = []
		_maybe_resolve_intent()


## Buffs a monster gives itself as part of an action (e.g. the Goblin Brute's Rage).
func _self_effects(c: Dictionary, action: Dictionary, events: Array) -> void:
	for eff in action.get("self_effects", []):
		Rules.add_status(c, eff, c, 1, events)


func _summon(c: Dictionary, action: Dictionary, events: Array) -> void:
	if Rules.team(state, "enemy").size() >= Data.MAX_ENEMIES or state.get("summons", 0) >= Data.MAX_SUMMONS:
		Rules.log_event(events, "...but nothing answers.")
		return
	state.summons = state.get("summons", 0) + 1
	var e := _make_enemy(action.summon)
	e.summoned = true
	# Summoned monsters come in at half health.
	e.hp = int(ceil(e.max_hp * 0.5))
	state.combatants.append(e)
	Rules.roll_intent(state, e)
	events.append({"type": "act", "uid": c.uid, "targets": [e.uid], "fx": "summon"})
	events.append({"type": "summon", "uid": e.uid})
	Rules.log_event(events, "A %s joins the fight!" % e.name)


func _maybe_resolve_intent() -> void:
	if _intent.is_empty():
		return
	for uid in _intent.targets:
		if not _defenses.has(uid):
			return
	var intent := _intent
	_intent = {}
	var attacker := Rules.find(state, intent.attacker)
	var events: Array = []
	Rules.log_event(events, "%s uses %s!" % [attacker.name, intent.action.name])
	events.append({"type": "act", "uid": attacker.uid, "targets": intent.targets, "fx": intent.action.get("fx", "slash"),
		"hits": intent.beats.size(), "heavy": intent.force == "heavy"})
	for uid in intent.targets:
		var perfects := Rules.resolve_enemy_attack(attacker, Rules.find(state, uid), intent.action, _defenses[uid], events)
		_perfects += perfects
		# For loot that needs every defended beat to be a Perfect.
		state.def_beats = state.get("def_beats", 0) + intent.beats.size()
		state.def_perfects = state.get("def_perfects", 0) + perfects
	if attacker.alive:
		_self_effects(attacker, intent.action, events)
		Rules.roll_intent(state, attacker)
	state.phase = "resolving"
	_c_state.rpc(state, events)
	if await _sleep(TURN_DELAY + 0.4):
		_next_turn()


func _check_end() -> bool:
	if Rules.team(state, "enemy").is_empty():
		_host_victory()
		return true
	if Rules.team(state, "party").is_empty():
		state.phase = "defeat"
		_c_state.rpc(state, [{"type": "log", "text": "The party has fallen..."}])
		Progress.add("perfect_defenses", _perfects)
		Run.active = false
		Run.sync()
		_c_end.rpc(false)
		return true
	return false


func _host_victory() -> void:
	state.phase = "victory"
	var kind: String = state.encounter
	var gold := 0
	for e in Rules.team(state, "enemy", false):
		var g: Array = Data.MONSTERS[e.kind].coins
		gold += randi_range(g[0], g[1])
	var events: Array = [{"type": "log", "text": "Victory! Each hero gains %s." % Art.money(gold)}]
	_rewards = {}
	for c in Rules.team(state, "party", false):
		var h := Run.hero(c.uid)
		# Heroes who are down get back up with 1 HP after the fight.
		h.hp = c.hp if c.alive else 1
		Run.set_items_after_combat(h, c.items)
		h.coins += gold
		var regen := Run.post_combat_heal(h)
		if regen > 0.0:
			Rules.log_event(events, "%s regenerates %d {hp}." % [h.name, Run.heal(h, regen)])
		var loot := Rules.roll_rewards(state, h, kind)
		h.coins += loot.coins
		if loot.coins > 0:
			Rules.log_event(events, "%s finds %s more." % [h.name, Art.money(loot.coins)])
		loot.coins += gold
		for item in loot.items:
			if Data.is_gear(item):
				Rules.log_event(events, "%s: %s" % [h.name, Run.add_gear(h.id, item)])
			elif not Run.give_item(h, item):
				h.coins += Data.sell_price(item)
				Rules.log_event(events, "%s's bag is full: %s sold for %s." % [h.name, Data.action(item).name, Art.money(Data.sell_price(item))])
		_rewards[h.id] = loot
	var unlocked: Array = Progress.add("combats_won")
	unlocked += Progress.add("perfect_defenses", _perfects)
	if kind == "elite":
		unlocked += Progress.add("elites_won")
	if kind == "boss":
		unlocked += Progress.add("bosses_won")
		unlocked += Progress.add("runs_won")
	for line in unlocked:
		Run.news.append(line)
		Rules.log_event(events, "[color=#7fd8e8]%s![/color]" % line)
	Run.sync()
	_c_state.rpc(state, events)
	_c_victory.rpc(_rewards)
	for h in Run.heroes:
		if not Net.connected_peers().has(h.owner):
			_h_reward(_auto_reward(h.id))


func _auto_reward(hero_id: int) -> Dictionary:
	var r: Dictionary = _rewards[hero_id]
	var full: bool = Run.hero(hero_id).cantrips.size() >= Data.MAX_CANTRIPS
	return {"hero": hero_id, "gear": r.gear[0] if not r.gear.is_empty() else "",
		"cantrip": "skip" if full else "take", "evolve": r.evolve.get("options", [""])[0]}


# ================================================================ peer -> host

@rpc("any_peer", "reliable")
func _h_action(p: Dictionary) -> void:
	if not Net.is_host() or state.get("phase") != "player_turn":
		return
	var c := Rules.find(state, int(p.get("uid", -1)))
	if c.is_empty() or state.active != c.uid:
		return
	var sender := Net.sender_id()
	if c.owner != sender and not (sender == Net.my_id() and not _owner_connected(c)):
		return
	var events: Array = []
	if not Rules.resolve_player_action(state, c, p, events):
		_c_turn.rpc(c.uid)  # invalid choice; ask again
		return
	state.phase = "resolving"
	_c_state.rpc(state, events)
	if await _sleep(TURN_DELAY):
		# Cantrips and items are free actions: the same hero keeps their turn until they use an
		# ability (or Revive / Wait).
		var fight_on := not Rules.team(state, "enemy").is_empty() and not Rules.team(state, "party").is_empty()
		if Rules.keeps_turn(p) and c.alive and fight_on:
			state.phase = "player_turn"
			_c_state.rpc(state, [])
			_c_turn.rpc(c.uid)
			if not _owner_connected(c):
				if await _sleep(0.8):
					_auto_act(c)
		else:
			_next_turn()


@rpc("any_peer", "reliable")
func _h_defense(p: Dictionary) -> void:
	if not Net.is_host() or _intent.is_empty() or int(p.get("serial", -1)) != _intent.serial:
		return
	var uid := int(p.get("uid", -1))
	var t := Rules.find(state, uid)
	if t.is_empty() or not _intent.targets.has(uid) or _defenses.has(uid) or t.owner != Net.sender_id():
		return
	var grades: Array = []
	for r in p.get("grades", []).slice(0, _intent.beats.size()):
		grades.append(clampi(int(r), 0, 2))
	_defenses[uid] = grades
	_maybe_resolve_intent()


## p: {"hero", "gear": id or "", "cantrip": "take"|"skip", "replace": cantrip to forget, "evolve": id}
@rpc("any_peer", "reliable")
func _h_reward(p: Dictionary) -> void:
	if not Net.is_host():
		return
	var hero_id := int(p.get("hero", -1))
	if not _rewards.has(hero_id):
		return
	var h := Run.hero(hero_id)
	var sender := Net.sender_id()
	if h.owner != sender and Net.connected_peers().has(h.owner):
		return
	var r: Dictionary = _rewards[hero_id]
	if r.gear.has(p.get("gear", "")):
		Run.add_gear(hero_id, p.gear)
	if r.cantrip != "" and p.get("cantrip", "skip") == "take":
		Run.add_cantrip(hero_id, r.cantrip, p.get("replace", ""))
	if not r.evolve.is_empty():
		var to: String = p.get("evolve", "")
		if not r.evolve.options.has(to):
			to = r.evolve.options[0]
		Run.evolve_ability(hero_id, r.evolve.ability, to)
	_rewards.erase(hero_id)
	Run.sync()
	if _rewards.is_empty():
		_advance_after_victory()


func _advance_after_victory() -> void:
	if not await _sleep(0.6):
		return
	if state.encounter == "boss":
		# Beating the floor boss. Floors 2-4 come later, so for now this wins the run.
		Run.active = false
		Run.sync()
		_c_end.rpc(true)
		return
	Run.next_step()
	Net.goto_scene(Net.PATH_SCENE)


# ================================================================ host -> all

@rpc("authority", "call_local", "reliable")
func _c_state(s: Dictionary, events: Array) -> void:
	state = s
	ui.push("on_state", [s, events])


@rpc("authority", "call_local", "reliable")
func _c_turn(uid: int) -> void:
	ui.push("on_turn", [uid])


@rpc("authority", "call_local", "reliable")
func _c_intent(intent: Dictionary) -> void:
	ui.push("on_intent", [intent])


@rpc("authority", "call_local", "reliable")
func _c_victory(rewards: Dictionary) -> void:
	ui.push("on_victory", [rewards])


@rpc("authority", "call_local", "reliable")
func _c_end(won: bool) -> void:
	ui.push("on_end", [won])


# ================================================================ local UI -> host

func _on_local_action(payload: Dictionary) -> void:
	_send_host(&"_h_action", payload)


func _on_local_defense(payload: Dictionary) -> void:
	_send_host(&"_h_defense", payload)


func _on_local_reward(payload: Dictionary) -> void:
	_send_host(&"_h_reward", payload)
