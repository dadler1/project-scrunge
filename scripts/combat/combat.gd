extends Control
## [b]combat.gd[/b]: Combat controller. The host runs the turn loop and all rules; every peer (host
## included) renders from the state snapshots the host broadcasts. Players only send their choices
## and QTE results to the host. Every monster always shows its next action (its intent) so players
## can plan. Each targeted hero defends against an attack with a minigame and sends back a grade for
## each hit. Host -> all : _c_state, _c_turn, _c_intent, _c_victory, _c_end Peer -> host :
## _h_action, _h_defense, _h_reward.
##
## [b]Relationships:[/b] extends Control; the combat scene's root (combat.tscn); owns a combat_ui.gd
## that renders it; rules in combat_rules.gd; reads and changes Run (heroes, loot) and Progress;
## RPCs to every peer through Net.[br]
## [b]Functions:[/b] _ready, _on_peer_ready, _owner_connected, _sleep, _send_host, _host_setup,
## _make_enemy, _next_turn, _auto_act, _enemy_act, _self_effects, _summon, _maybe_resolve_intent,
## _check_end, _host_victory, _auto_reward, _h_action, _h_defense, _h_reward,
## _advance_after_victory, _c_state, _c_turn, _c_intent, _c_victory, _c_end, _on_local_action,
## _on_local_defense, _on_local_reward.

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
var _defenses := {}        # target uid -> [defense grade per hit] (0 Miss, 1 Hit, 2 Perfect, 3 Parry)
var _counters := {}        # target uid -> their counter-attack's result after a parry (0 Miss, 1 Good, 2 Perfect)
var _intent_serial := 0
var _rewards := {}         # hero id -> loot; erased as players confirm
var _next_enemy_uid := 100
var _perfects := 0


## [b]_ready[/b]() -> void[br]
## Creates the combat UI and hooks up its choices; the host waits for every player before setting
## the fight up.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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


## [b]_on_peer_ready[/b](_id: int) -> void[br]
## Host: once every player has loaded the fight, sets it up.[br]
## [b]Inputs:[/b][br]
## - [param _id] (int): the player who just arrived (unused)[br]
## [b]Outputs:[/b] none.
func _on_peer_ready(_id: int) -> void:
	if not _started and Net.all_peers_ready():
		_started = true
		_host_setup()


## [b]_owner_connected[/b](c: Dictionary) -> bool[br]
## Whether the combatant's player is still connected (otherwise the host plays them).[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the combatant[br]
## [b]Outputs:[/b] bool: true if they are
func _owner_connected(c: Dictionary) -> bool:
	return Net.connected_peers().has(c.get("owner", -1))


## [b]_sleep[/b](seconds: float) -> bool[br]
## Waits, then says whether the fight is still on screen.[br]
## [b]Inputs:[/b][br]
## - [param seconds] (float): how long to wait[br]
## [b]Outputs:[/b] bool: true if the scene is still there
func _sleep(seconds: float) -> bool:
	await get_tree().create_timer(seconds).timeout
	return is_inside_tree()


## [b]_send_host[/b](method: StringName, payload: Dictionary) -> void[br]
## Calls a host method: directly on the host, as an RPC from clients.[br]
## [b]Inputs:[/b][br]
## - [param method] (StringName): the host method's name[br]
## - [param payload] (Dictionary): what to send it[br]
## [b]Outputs:[/b] none.
func _send_host(method: StringName, payload: Dictionary) -> void:
	if Net.is_host():
		call(method, payload)
	else:
		rpc_id(1, method, payload)


# ================================================================ host: setup & turn loop

## [b]_host_setup[/b]() -> void[br]
## Host: builds the fight: the heroes as combatants, the floor's encounter (one more monster for 3-4
## heroes), their first intents; then starts the turns.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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
			"weapon_passive": Data.WEAPON_TYPES.get(Run.weapon_type(h), {}).get("passive", {}).get("id", ""),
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


## [b]_make_enemy[/b](m: String) -> Dictionary[br]
## Host: a monster combatant, its HP scaled up by party size.[br]
## [b]Inputs:[/b][br]
## - [param m] (String): the monster id (a Data.MONSTERS key)[br]
## [b]Outputs:[/b] Dictionary: the combatant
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


## [b]_next_turn[/b]() -> void[br]
## Host: picks the next combatant by speed (starting a new round when everyone has acted), ticks
## their statuses, then gives a hero their turn or makes a monster act.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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


## [b]_auto_act[/b](c: Dictionary) -> void[br]
## Hero whose player disconnected: basic attack on a random enemy.[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the hero's combatant[br]
## [b]Outputs:[/b] none.
func _auto_act(c: Dictionary) -> void:
	var targets := Rules.valid_targets(state, c, "enemy")
	if targets.is_empty():
		return
	_h_action({"uid": c.uid, "action": "use", "use": c.abilities[0], "target": targets.pick_random(), "quality": 1})


## [b]_enemy_act[/b](c: Dictionary) -> void[br]
## Host: a monster acts: buffs, debuffs and summons happen at once; attacks wait for every targeted
## hero to play their defense.[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the monster[br]
## [b]Outputs:[/b] none.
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
	_counters = {}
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


## [b]_self_effects[/b](c: Dictionary, action: Dictionary, events: Array) -> void[br]
## Buffs a monster gives itself as part of an action (e.g. the Goblin Brute's Rage).[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the monster[br]
## - [param action] (Dictionary): the action it used[br]
## - [param events] (Array): the event list to append to[br]
## [b]Outputs:[/b] none.
func _self_effects(c: Dictionary, action: Dictionary, events: Array) -> void:
	for eff in action.get("self_effects", []):
		Rules.add_status(c, eff, c, 1, events)


## [b]_summon[/b](c: Dictionary, action: Dictionary, events: Array) -> void[br]
## Host: a summoned monster joins (at half HP), unless the field or the summon limit is full.[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the summoner[br]
## - [param action] (Dictionary): its summon action[br]
## - [param events] (Array): the event list to append to[br]
## [b]Outputs:[/b] none.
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


## [b]_maybe_resolve_intent[/b]() -> void[br]
## Host: once every targeted hero has sent their defense, resolves the attack hit by hit and moves
## on.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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
		var perfects := Rules.resolve_enemy_attack(attacker, Rules.find(state, uid), intent.action, _defenses[uid], events,
			_counters.get(uid, 0))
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


## [b]_check_end[/b]() -> bool[br]
## Host: ends the fight when one side is gone (victory or defeat).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true if it ended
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


## [b]_host_victory[/b]() -> void[br]
## Host: the fight is won: heroes who fell get up at 1 HP, coins and loot tables are rolled for each
## hero, lifetime counters go up (and may unlock things).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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


## [b]_auto_reward[/b](hero_id: int) -> Dictionary[br]
## Host: loot choices for a hero whose player left.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## [b]Outputs:[/b] Dictionary: the reward choice (see _h_reward)
func _auto_reward(hero_id: int) -> Dictionary:
	var r: Dictionary = _rewards[hero_id]
	var full: bool = Run.hero(hero_id).cantrips.size() >= Data.MAX_CANTRIPS
	return {"hero": hero_id, "gear": r.gear[0] if not r.gear.is_empty() else "",
		"cantrip": "skip" if full else "take", "evolve": r.evolve.get("options", [""])[0]}


# ================================================================ peer -> host

## [b]_h_action[/b](p: Dictionary) -> void[br]
## Host: a hero's action (an ability, cantrip, item, Revive or Wait); cantrips and items leave the
## turn open.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the action ({"uid", "action", "use", "target", "quality",
##   "variant"})[br]
## [b]Outputs:[/b] none.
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


## [b]_h_defense[/b](p: Dictionary) -> void[br]
## Host: a hero's defense grades for the attack coming at them (3 = parried), and their
## counter-attack's result when they parried.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): {"serial", "uid", "grades", "counter"}[br]
## [b]Outputs:[/b] none.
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
		grades.append(clampi(int(r), 0, 3))  # 3: parried
	_defenses[uid] = grades
	_counters[uid] = clampi(int(p.get("counter", 0)), 0, 2) if grades.has(3) else 0
	_maybe_resolve_intent()


## [b]_h_reward[/b](p: Dictionary) -> void[br]
## p: {"hero", "gear": id or "", "cantrip": "take"|"skip", "replace": cantrip to forget, "evolve":
## id}.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the payload sent with the choice[br]
## [b]Outputs:[/b] none.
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


## [b]_advance_after_victory[/b]() -> void[br]
## Host: once every hero has collected their loot, goes back to the doors (beating the boss wins the
## run for now).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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

## [b]_c_state[/b](s: Dictionary, events: Array) -> void[br]
## Everyone: the latest state and the events to play.[br]
## [b]Inputs:[/b][br]
## - [param s] (Dictionary): the state[br]
## - [param events] (Array): the events to play back[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _c_state(s: Dictionary, events: Array) -> void:
	state = s
	ui.push("on_state", [s, events])


## [b]_c_turn[/b](uid: int) -> void[br]
## Everyone: whose turn it is.[br]
## [b]Inputs:[/b][br]
## - [param uid] (int): the acting hero's combatant id[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _c_turn(uid: int) -> void:
	ui.push("on_turn", [uid])


## [b]_c_intent[/b](intent: Dictionary) -> void[br]
## Everyone: a monster's attack is coming: targeted heroes defend.[br]
## [b]Inputs:[/b][br]
## - [param intent] (Dictionary): {"serial", "attacker", "action", "targets", "beats", "force"}[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _c_intent(intent: Dictionary) -> void:
	ui.push("on_intent", [intent])


## [b]_c_victory[/b](rewards: Dictionary) -> void[br]
## Everyone: the fight is won; shows the loot.[br]
## [b]Inputs:[/b][br]
## - [param rewards] (Dictionary): {hero id: their loot}[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _c_victory(rewards: Dictionary) -> void:
	ui.push("on_victory", [rewards])


## [b]_c_end[/b](won: bool) -> void[br]
## Everyone: the run is over.[br]
## [b]Inputs:[/b][br]
## - [param won] (bool): true for a win, false for a defeat[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _c_end(won: bool) -> void:
	ui.push("on_end", [won])


# ================================================================ local UI -> host

## [b]_on_local_action[/b](payload: Dictionary) -> void[br]
## Sends this player's action to the host.[br]
## [b]Inputs:[/b][br]
## - [param payload] (Dictionary): the choice the local UI made[br]
## [b]Outputs:[/b] none.
func _on_local_action(payload: Dictionary) -> void:
	_send_host(&"_h_action", payload)


## [b]_on_local_defense[/b](payload: Dictionary) -> void[br]
## Sends this player's defense grades to the host.[br]
## [b]Inputs:[/b][br]
## - [param payload] (Dictionary): the choice the local UI made[br]
## [b]Outputs:[/b] none.
func _on_local_defense(payload: Dictionary) -> void:
	_send_host(&"_h_defense", payload)


## [b]_on_local_reward[/b](payload: Dictionary) -> void[br]
## Sends this player's loot choices to the host.[br]
## [b]Inputs:[/b][br]
## - [param payload] (Dictionary): the choice the local UI made[br]
## [b]Outputs:[/b] none.
func _on_local_reward(payload: Dictionary) -> void:
	_send_host(&"_h_reward", payload)
