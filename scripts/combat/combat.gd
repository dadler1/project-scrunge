extends Control
## Combat controller. The host runs the turn loop and all rules; every peer (host included)
## renders from the state snapshots the host broadcasts. Players only send their choices
## and QTE results to the host.
##
## Host -> all  : _c_state, _c_turn, _c_intent, _c_victory, _c_end
## Peer -> host : _h_action, _h_defense, _h_reward

const Rules = preload("res://scripts/combat/combat_rules.gd")
const CombatUI = preload("res://scripts/combat/combat_ui.gd")

const TURN_DELAY := 1.1
const ENEMY_WINDUP := 0.6

## Latest snapshot from the host: {"combatants": [...], "round", "active", "phase", "encounter"}
var state := {}
var ui: CombatUI

# ---- host only
var _started := false
var _queue: Array = []
var _intent := {}          # current enemy attack waiting for defenses
var _defenses := {}        # target uid -> {"defense", "quality"}
var _intent_serial := 0
var _rewards := {}         # hero id -> {"gold", "options"}; erased as players choose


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


func is_mine(c: Dictionary) -> bool:
	return c.get("owner", -1) == Net.my_id()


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
		var cls: Dictionary = Data.CLASSES[h["class"]]
		cs.append({
			"uid": h.id, "team": "party", "owner": h.owner, "name": h.name, "kind": h["class"],
			"hp": h.hp, "max_hp": s.hp, "sp": int(round(s.sp * Run.start_sp_fraction(h))), "max_sp": s.sp,
			"atk": s.atk, "mag": s.mag, "def": s.def, "spd": s.spd,
			"alive": h.hp > 0, "revived": false, "status": {},
			"skills": cls.skills.duplicate(), "cantrips": h.cantrips.duplicate(),
			"items": h.items.duplicate(), "cantrips_used": [],
		})
	var kind := Run.encounter_kind()
	var group: Array = Data.FLOOR_ENCOUNTERS[Run.floor_num][kind].pick_random().duplicate()
	var n := Run.heroes.size()
	if kind == "normal" and n >= 3:
		group.append(group.pick_random())
	var hp_scale := 1.0 + 0.5 * (n - 1)
	var counts := {}
	for i in group.size():
		var m: String = group[i]
		var md: Dictionary = Data.MONSTERS[m]
		counts[m] = counts.get(m, 0) + 1
		var display_name: String = md.name
		if group.count(m) > 1:
			display_name += " " + "ABCD"[counts[m] - 1]
		var hp := int(round(md.stats.hp * hp_scale))
		var e := {
			"uid": 100 + i, "team": "enemy", "owner": 0, "name": display_name, "kind": m,
			"hp": hp, "max_hp": hp, "atk": md.stats.atk, "mag": md.stats.mag,
			"def": md.stats.def, "spd": md.stats.spd, "alive": true, "status": {},
			"elite": md.get("elite", false), "boss": md.get("boss", false),
		}
		if md.has("pattern"):
			e.pattern_i = 0
			e.next = Rules.peek_pattern_action(e).name
		cs.append(e)
	state = {"combatants": cs, "round": 0, "active": -1, "phase": "start", "encounter": kind}
	var names := ", ".join(group.map(func(m): return Data.MONSTERS[m].name))
	var title: String = {"elite": "An elite foe appears", "boss": "The floor's guardian awakens"}.get(kind, "Enemies appear")
	_c_state.rpc(state, [{"type": "log", "text": "%s: %s!" % [title, names]}])
	if await _sleep(1.2):
		_next_turn()


func _next_turn() -> void:
	if _check_end():
		return
	var c := {}
	while c.is_empty():
		if _queue.is_empty():
			state.round += 1
			var alive: Array = state.combatants.filter(func(x): return x.alive)
			alive.shuffle()  # random tie-break before the stable sort on speed
			alive.sort_custom(func(a, b): return Rules.stat(a, "spd") > Rules.stat(b, "spd"))
			_queue = alive.map(func(x): return x.uid)
		var candidate := Rules.find(state, _queue.pop_front())
		if not candidate.is_empty() and candidate.alive:
			c = candidate
	state.active = c.uid
	var events: Array = []
	var can_act := Rules.tick_turn_start(c, events)
	if not can_act:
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
	_h_action({"uid": c.uid, "action": "ability", "ability": c.skills[0], "target": targets.pick_random(), "quality": 1})


func _enemy_act(c: Dictionary) -> void:
	var action := Rules.pick_enemy_action(c)
	if action.target == "self":
		var events: Array = []
		Rules.log_event(events, "%s uses %s!" % [c.name, action.name])
		for eff in action.get("effects", []):
			Rules.add_status(c, eff, c, 1, events)
		if action.has("telegraph"):
			Rules.log_event(events, action.telegraph)
		state.phase = "resolving"
		_c_state.rpc(state, events)
		if await _sleep(TURN_DELAY):
			_next_turn()
		return
	var targets := Rules.pick_enemy_targets(state, action)
	_intent_serial += 1
	_intent = {"serial": _intent_serial, "attacker": c.uid, "action": action, "targets": targets}
	_defenses = {}
	state.phase = "enemy_intent"
	_c_state.rpc(state, [])
	_c_intent.rpc(_intent)
	for uid in targets:
		var t := Rules.find(state, uid)
		if not _owner_connected(t):
			_defenses[uid] = {"defense": "block", "quality": 1}
	_maybe_resolve_intent()
	# Safety net so a stalled client can't freeze the fight.
	var serial := _intent_serial
	if await _sleep(Data.DEFENSE_CHOICE_TIME + 10.0) and _intent.get("serial", -1) == serial:
		for uid in _intent.targets:
			if not _defenses.has(uid):
				_defenses[uid] = {"defense": "none", "quality": 0}
		_maybe_resolve_intent()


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
	for uid in intent.targets:
		var d: Dictionary = _defenses[uid]
		Rules.resolve_enemy_hit(attacker, Rules.find(state, uid), intent.action, d.defense, d.quality, events)
	state.phase = "resolving"
	_c_state.rpc(state, events)
	if await _sleep(TURN_DELAY + 0.3):
		_next_turn()


func _check_end() -> bool:
	if Rules.team(state, "enemy").is_empty():
		_host_victory()
		return true
	if Rules.team(state, "party").is_empty():
		state.phase = "defeat"
		_c_state.rpc(state, [{"type": "log", "text": "The party has fallen..."}])
		Run.active = false
		Run.sync()
		_c_end.rpc(false)
		return true
	return false


func _host_victory() -> void:
	state.phase = "victory"
	var elite: bool = state.encounter != "normal"
	var gold := 0
	for e in Rules.team(state, "enemy", false):
		var g: Array = Data.MONSTERS[e.kind].gold
		gold += randi_range(g[0], g[1])
	# Persist HP/items. Heroes who are down get back up with 1 HP after the fight.
	var events: Array = [{"type": "log", "text": "Victory! Each hero gains %d gold." % gold}]
	for c in Rules.team(state, "party", false):
		var h := Run.hero(c.uid)
		h.hp = c.hp if c.alive else 1
		h.items = c.items.duplicate()
		h.gold += gold
		var regen := Run.post_combat_heal(h)
		if regen > 0.0:
			Rules.log_event(events, "%s regenerates %d HP." % [h.name, Run.heal(h, regen)])
	if state.encounter == "boss":
		_c_state.rpc(state, events)
		_host_boss_defeated()
		return
	_rewards = {}
	for h in Run.heroes:
		_rewards[h.id] = {"gold": gold, "options": Rules.roll_rewards(h, elite)}
	Run.sync()
	_c_state.rpc(state, events)
	_c_victory.rpc(_rewards)
	for h in Run.heroes:
		if not Net.connected_peers().has(h.owner):
			_h_reward({"hero": h.id, "index": 0})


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
		_next_turn()


@rpc("any_peer", "reliable")
func _h_defense(p: Dictionary) -> void:
	if not Net.is_host() or _intent.is_empty() or int(p.get("serial", -1)) != _intent.serial:
		return
	var uid := int(p.get("uid", -1))
	var t := Rules.find(state, uid)
	if t.is_empty() or not _intent.targets.has(uid) or _defenses.has(uid) or t.owner != Net.sender_id():
		return
	var defense: String = p.get("defense", "none")
	if not Data.DEFENSES.has(defense):
		defense = "none"
	_defenses[uid] = {"defense": defense, "quality": clampi(int(p.get("quality", 0)), 0, 2)}
	_maybe_resolve_intent()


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
	var opts: Array = _rewards[hero_id].options
	var idx := int(p.get("index", -1))
	if idx >= 0 and idx < opts.size():
		Run.apply_reward(hero_id, opts[idx])
	_rewards.erase(hero_id)
	Run.sync()
	if _rewards.is_empty():
		_advance_after_victory()


func _advance_after_victory() -> void:
	if not await _sleep(0.6):
		return
	Run.sync()
	Net.goto_scene(Net.MAP_SCENE)


## Beating the floor boss. Floors 2-4 come later, so for now this wins the run.
func _host_boss_defeated() -> void:
	Run.active = false
	Run.sync()
	if await _sleep(1.5):
		_c_end.rpc(true)


# ================================================================ host -> all

@rpc("authority", "call_local", "reliable")
func _c_state(s: Dictionary, events: Array) -> void:
	state = s
	ui.on_state(state, events)


@rpc("authority", "call_local", "reliable")
func _c_turn(uid: int) -> void:
	ui.on_turn(uid)


@rpc("authority", "call_local", "reliable")
func _c_intent(intent: Dictionary) -> void:
	ui.on_intent(intent)


@rpc("authority", "call_local", "reliable")
func _c_victory(rewards: Dictionary) -> void:
	ui.on_victory(rewards)


@rpc("authority", "call_local", "reliable")
func _c_end(won: bool) -> void:
	ui.on_end(won)


# ================================================================ local UI -> host

func _on_local_action(payload: Dictionary) -> void:
	_send_host(&"_h_action", payload)


func _on_local_defense(payload: Dictionary) -> void:
	_send_host(&"_h_defense", payload)


func _on_local_reward(payload: Dictionary) -> void:
	_send_host(&"_h_reward", payload)
