extends RefCounted
## [b]combat_rules.gd[/b]: Pure combat math, run only on the host (the describe_* and turn order
## helpers also run on clients). Mutates combatant dictionaries in `state` and appends UI events:
## {"type":
## "act"|"strike"|"damage"|"heal"|"mana"|"log"|"down"|"revive"|"status"|"guard"|"miss"|"pause"|"summon",
## ...} Damage: physical = ATK x power, minus half the target's PRES; magic = INT x power, minus
## half its MRES (at least 1). Turn order: each round, the living combatant with the highest current
## SPD who hasn't acted yet goes next, so speed changes mid-round reorder the queue.
##
## [b]Relationships:[/b] extends RefCounted; static helpers used by combat.gd (host rules),
## combat_ui.gd (descriptions, targets, turn order) and the Bag, shop and lobby (tooltips).[br]
## [b]Functions:[/b] find, team, stat, dtype_of_stat, res_key, expected_damage, calc_damage,
## log_event, apply_damage, monster_say, try_evade, heal, restore_mana, effect_turns, effect_amount,
## add_status, _add_stacks, on_struck, tick_turn_start, _by_speed, next_actor, turn_order,
## valid_targets, has_qte, can_use, keeps_turn, resolve_player_action, _restore, is_melee,
## passive_damage_mult, weapon_target_mult, intent_kind, action_beats, action_force, action_stat, roll_intent,
## pick_targets, live_targets, restore_stamina, defense_qte, defense_speed, resolve_enemy_attack,
## roll_rewards, _add_loot, loot_conditions_met, killed_by, _in_range, pct, status_text,
## status_tooltip, describe_action, _effect_line, applies_text, action_tooltip, outcome_text, _effect_words,
## action_rows, gear_tooltip, describe_intent.

# Statuses that hurt whoever has them (Exploit's "suffering a debuff").
const DEBUFFS := ["slow", "weak", "vuln", "poison", "stun", "wound", "disorient", "subtle", "cripple", "bleed", "burn"]
const STATUS_ORDER := ["coated", "atk_up", "rage", "def_up", "haste", "shield", "evade", "slow", "wound", "weak", "disorient",
	"vuln", "poison", "bleed", "burn", "subtle", "cripple", "stun", "steady", "iron_will"]
# Statuses that last one turn longer when applied on a Perfect.
const PERFECT_BONUS_TURN := ["atk_up", "vuln", "poison", "weak", "slow", "haste", "iron_will"]
const INTENT_NAMES := {"attack": "Attack", "multi": "Multi-hit Attack", "aoe": "Area Attack",
	"debuff": "Debuff", "buff": "Buff", "summon": "Summon", "defend": "Defend"}


## [b]find[/b](state: Dictionary, uid: int) -> Dictionary[br]
## A combatant by id.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param uid] (int): the combatant's id[br]
## [b]Outputs:[/b] Dictionary: the combatant, or {}
static func find(state: Dictionary, uid: int) -> Dictionary:
	for c in state.combatants:
		if c.uid == uid:
			return c
	return {}


## [b]team[/b](state: Dictionary, team_name: String, alive_only: bool) -> Array[br]
## A side's combatants.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param team_name] (String): "party" or "enemy"[br]
## - [param alive_only] (bool) (optional, default true): whether to leave out the fallen[br]
## [b]Outputs:[/b] Array: the combatants
static func team(state: Dictionary, team_name: String, alive_only := true) -> Array:
	return state.combatants.filter(func(c): return c.team == team_name and (c.alive or not alive_only))


## [b]stat[/b](c: Dictionary, key: String) -> float[br]
## A stat with statuses applied.[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the combatant[br]
## - [param key] (String): the stat key[br]
## [b]Outputs:[/b] float: the stat after Empowered, Weakened, Hasted, Slowed, Wounded, Fortified and
## the like
static func stat(c: Dictionary, key: String) -> float:
	var v: float = c.get(key, 0)
	var st: Dictionary = c.get("status", {})
	if key == "atk" or key == "int":
		if st.has("atk_up"):
			v *= 1.0 + st.atk_up.amount
		if key == "atk" and st.has("rage"):
			v *= 1.0 + st.rage.amount
	if (key == "pres" or key == "mres") and st.has("def_up"):
		v *= 1.0 + st.def_up.amount
	if key == "def" and st.has("steady"):
		v += st.steady.amount
	if key == "spd":
		if st.has("haste"):
			v *= 1.0 + st.haste.amount
		if st.has("slow"):
			v *= 1.0 - st.slow.amount
		if st.has("wound"):
			v *= 1.0 - st.wound.amount
	return v


## [b]dtype_of_stat[/b](stat_key: String) -> String[br]
## Physical or magic, from the stat an attack uses.[br]
## [b]Inputs:[/b][br]
## - [param stat_key] (String): atk or int[br]
## [b]Outputs:[/b] String: "magic" for int, "physical" otherwise
static func dtype_of_stat(stat_key: String) -> String:
	return "magic" if stat_key == "int" else "physical"


## [b]res_key[/b](dtype: String) -> String[br]
## The resistance against a damage type.[br]
## [b]Inputs:[/b][br]
## - [param dtype] (String): physical or magic[br]
## [b]Outputs:[/b] String: "mres" or "pres"
static func res_key(dtype: String) -> String:
	return "mres" if dtype == "magic" else "pres"


## [b]expected_damage[/b](attacker: Dictionary, defender: Dictionary, stat_key: String, power:
## float, mult: float) -> float[br]
## Damage before randomness: attacker stat x power x mult, Weakened/Vulnerable applied, minus half
## the defender's matching resistance (at least 1).[br]
## [b]Inputs:[/b][br]
## - [param attacker] (Dictionary): the combatant attacking[br]
## - [param defender] (Dictionary): the combatant being hit[br]
## - [param stat_key] (String): the attack stat (atk or int)[br]
## - [param power] (float): the action's power (damage per hit = stat x power)[br]
## - [param mult] (float): an extra damage multiplier (the QTE result, passives)[br]
## [b]Outputs:[/b] float: the damage before randomness
static func expected_damage(attacker: Dictionary, defender: Dictionary, stat_key: String, power: float, mult: float) -> float:
	var raw := stat(attacker, stat_key) * power * mult
	if attacker.get("status", {}).has("weak"):
		raw *= 1.0 - attacker.status.weak.amount
	if attacker.get("status", {}).has("disorient"):
		raw *= 1.0 - attacker.status.disorient.amount
	var dmg := maxf(1.0, raw - stat(defender, res_key(dtype_of_stat(stat_key))) * 0.5)
	if defender.get("status", {}).has("vuln"):
		dmg *= 1.0 + defender.status.vuln.amount
	if defender.get("status", {}).has("iron_will"):
		dmg *= 1.0 - defender.status.iron_will.amount
	if attacker.get("team", "") == "enemy":
		dmg *= Data.ENEMY_DAMAGE_MULT
	return dmg


## [b]calc_damage[/b](attacker: Dictionary, defender: Dictionary, stat_key: String, power: float,
## mult: float) -> int[br]
## Damage for one hit: expected_damage give or take 10%, at least 1.[br]
## [b]Inputs:[/b][br]
## - [param attacker] (Dictionary): the combatant attacking[br]
## - [param defender] (Dictionary): the combatant being hit[br]
## - [param stat_key] (String): the attack stat (atk or int)[br]
## - [param power] (float): the action's power (damage per hit = stat x power)[br]
## - [param mult] (float): an extra damage multiplier (the QTE result, passives)[br]
## [b]Outputs:[/b] int: the damage
static func calc_damage(attacker: Dictionary, defender: Dictionary, stat_key: String, power: float, mult: float) -> int:
	return int(round(maxf(1.0, expected_damage(attacker, defender, stat_key, power, mult) * randf_range(0.9, 1.1))))


## [b]log_event[/b](events: Array, text: String) -> void[br]
## Adds a combat log line to the events.[br]
## [b]Inputs:[/b][br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## - [param text] (String): the line[br]
## [b]Outputs:[/b] none.
static func log_event(events: Array, text: String) -> void:
	events.append({"type": "log", "text": text})


## [b]apply_damage[/b](target: Dictionary, amount: int, events: Array, cause: Dictionary) ->
## void[br]
## Damage a combatant (after its Shield). cause: what dealt it, remembered as target.killed if it
## falls, for conditional loot: {"by": uid, "class", "action", "dtype", "fx", "quality"} for a hit,
## {"dot": status} for damage over time.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the combatant hit[br]
## - [param amount] (int): the damage[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## - [param cause] (Dictionary) (optional, default {}): what dealt it[br]
## [b]Outputs:[/b] none.
static func apply_damage(target: Dictionary, amount: int, events: Array, cause: Dictionary = {}) -> void:
	if not target.alive or amount <= 0:
		return
	if target.status.has("shield"):
		var sh: Dictionary = target.status.shield
		var absorbed := mini(amount, int(sh.amount))
		sh.amount -= absorbed
		amount -= absorbed
		if absorbed > 0:
			events.append({"type": "shield", "uid": target.uid, "amount": absorbed})
		if sh.amount <= 0:
			target.status.erase("shield")
	if amount <= 0:
		return
	target.hp = maxi(0, target.hp - amount)
	events.append({"type": "damage", "uid": target.uid, "amount": amount})
	if target.hp == 0:
		target.alive = false
		target.fell = true
		target.killed = cause
		target.status = {}
		events.append({"type": "down", "uid": target.uid})
		log_event(events, "%s falls!" % target.name)
		monster_say(target, "fall", events)


## [b]monster_say[/b](c: Dictionary, key: String, events: Array) -> void[br]
## A line a talking monster says (Data.MONSTERS "speech") as it does something, as a "say" event
## shown beside it: key is an action id (said now and then, Data.SPEECH_CHANCE) or "fall" (always).
## Monsters that don't talk, and heroes, say nothing.[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the combatant[br]
## - [param key] (String): an action id, or "fall"[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func monster_say(c: Dictionary, key: String, events: Array) -> void:
	if c.get("team", "") != "enemy":
		return
	var m: Dictionary = Data.MONSTERS.get(c.kind, {})
	var speech: Dictionary = m.get("speech", {})
	var lines: Array = speech.get("fall", []) if key == "fall" else speech.get("act", {}).get(key, [])
	if lines.is_empty() or (key != "fall" and randf() > Data.SPEECH_CHANCE):
		return
	events.append({"type": "say", "uid": c.uid, "text": lines.pick_random(), "voice": m.get("voice", "goo")})


## [b]try_evade[/b](target: Dictionary, events: Array) -> bool[br]
## Evade negates exactly one hit (the first hit of a multi-hit attack). Returns true if it did.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the combatant being hit[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] bool: true if Evasive stopped the hit
static func try_evade(target: Dictionary, events: Array) -> bool:
	if not target.status.has("evade"):
		return false
	target.status.erase("evade")
	events.append({"type": "guard", "uid": target.uid, "text": "EVADE"})
	log_event(events, "%s evades the hit!" % target.name)
	return true


## [b]heal[/b](target: Dictionary, amount: int, events: Array) -> void[br]
## Heals a combatant (up to their max HP) and shows it.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the combatant[br]
## - [param amount] (int): HP to heal[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func heal(target: Dictionary, amount: int, events: Array) -> void:
	if not target.alive:
		return
	var before: int = target.hp
	target.hp = mini(target.max_hp, target.hp + amount)
	events.append({"type": "heal", "uid": target.uid, "amount": target.hp - before})


## [b]restore_mana[/b](target: Dictionary, amount: int, events: Array) -> void[br]
## Gives a combatant Mana (up to their max) and shows it.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the combatant[br]
## - [param amount] (int): Mana to give[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func restore_mana(target: Dictionary, amount: int, events: Array) -> void:
	if not target.has("max_mana"):
		return
	var before: int = target.mana
	target.mana = mini(target.max_mana, target.mana + amount)
	events.append({"type": "mana", "uid": target.uid, "amount": target.mana - before})


## [b]effect_turns[/b](eff: Dictionary, quality: int) -> int[br]
## How long a status lasts; some last a turn longer on a Perfect (PERFECT_BONUS_TURN).[br]
## [b]Inputs:[/b][br]
## - [param eff] (Dictionary): a status effect ({"type", "turns", "amount", "scale"...})[br]
## - [param quality] (int): the QTE result[br]
## [b]Outputs:[/b] int: the turns
static func effect_turns(eff: Dictionary, quality: int) -> int:
	var turns: int = eff.get("turns", 1)
	if quality == 2 and eff.type in PERFECT_BONUS_TURN:
		turns += 1
	return turns


## [b]effect_amount[/b](eff: Dictionary, source: Dictionary, quality: int) -> float[br]
## How strong a status is: a share of the source's stat for scaled ones (more on a Perfect; monster
## poison doubled), or its fixed amount.[br]
## [b]Inputs:[/b][br]
## - [param eff] (Dictionary): a status effect ({"type", "turns", "amount", "scale"...})[br]
## - [param source] (Dictionary): the combatant who caused it[br]
## - [param quality] (int): the QTE result[br]
## [b]Outputs:[/b] float: the amount
static func effect_amount(eff: Dictionary, source: Dictionary, quality: int) -> float:
	var amount: float = eff.get("amount", 0.0)
	if eff.get("floor", false):
		# Bleed / Burn ticks: a share of the source's ATK or INT, rounded down, at least 1 (any QTE result).
		return maxf(1.0, floorf(amount * stat(source, eff.scale)))
	if eff.has("scale"):
		var mult: float = Data.ENEMY_DAMAGE_MULT if eff.type == "poison" and source.get("team", "") == "enemy" else 1.0
		amount = maxf(1.0, round(amount * stat(source, eff.scale) * Data.OFFENSE_MULT[quality] * mult))
	return amount


## [b]add_status[/b](target: Dictionary, eff: Dictionary, source: Dictionary, quality: int, events:
## Array) -> void[br]
## Puts a status on a combatant (stacking ones add stacks; Rage grows) and logs it.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the combatant[br]
## - [param eff] (Dictionary): a status effect ({"type", "turns", "amount", "scale"...})[br]
## - [param source] (Dictionary): the combatant who caused it[br]
## - [param quality] (int): the QTE result[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func add_status(target: Dictionary, eff: Dictionary, source: Dictionary, quality: int, events: Array) -> void:
	if not target.alive:
		return
	var info: Dictionary = Data.STATUSES.get(eff.type, {})
	if info.has("stacks"):
		_add_stacks(target, eff, info, source, events)
		return
	var amount := effect_amount(eff, source, quality)
	if info.get("stack", false) and target.status.has(eff.type):
		amount += target.status[eff.type].amount
	target.status[eff.type] = {"turns": effect_turns(eff, quality), "amount": amount}
	var name := Data.status_name(eff.type, amount)
	events.append({"type": "status", "uid": target.uid, "status": eff.type, "name": name})
	if info.get("stack", false):
		log_event(events, "%s's {s:%s} %s grows (+%d%%)." % [target.name, eff.type, name.to_lower(), round(amount * 100)])
	else:
		log_event(events, "%s is {s:%s} %s." % [target.name, eff.type, name if info.has("tier") else name.to_lower()])


## [b]_add_stacks[/b](target: Dictionary, eff: Dictionary, info: Dictionary, source: Dictionary,
## events: Array) -> void[br]
## A stacking status (Wound, the poisons...): add eff.stacks (default 1) up to the cap; a new stack
## refreshes the timer unless the status keeps its first timer (Subtle poison's fuse).[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the combatant[br]
## - [param eff] (Dictionary): a status effect ({"type", "turns", "amount", "scale"...})[br]
## - [param info] (Dictionary): the status's Data.STATUSES entry[br]
## - [param source] (Dictionary): the combatant who caused it[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func _add_stacks(target: Dictionary, eff: Dictionary, info: Dictionary, source: Dictionary, events: Array) -> void:
	var prev: Dictionary = target.status.get(eff.type, {})
	var cap: int = info.stacks.max
	var stacks: int = prev.get("stacks", 0) + int(eff.get("stacks", 1))
	if cap > 0:
		stacks = mini(stacks, cap)
	var per: float = eff.get("per", prev.get("per", info.stacks.per))  # evolutions can raise it
	var turns: int = eff.get("turns", 3)
	if info.get("keep_timer", false) and not prev.is_empty() and not eff.get("refresh", false):
		turns = prev.turns
	target.status[eff.type] = {"turns": turns, "amount": stacks * per, "stacks": stacks, "per": per}
	events.append({"type": "status", "uid": target.uid, "status": eff.type, "name": "%s %d" % [info.name, stacks]})
	log_event(events, "%s is {s:%s} %s (%d)." % [target.name, eff.type, info.name.to_lower(), stacks])
	if info.has("stun_at") and stacks >= info.stun_at:
		target.status.erase(eff.type)
		log_event(events, "The %s takes hold!" % info.name.to_lower())
		add_status(target, {"type": "stun", "turns": 1}, source, 1, events)


## [b]on_struck[/b](target: Dictionary, attacker: Dictionary, dtype: String, events: Array) ->
## void[br]
## A monster's passive traits reacting to being hit.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the monster hit[br]
## - [param attacker] (Dictionary): the hero who hit it[br]
## - [param dtype] (String): physical or magic[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func on_struck(target: Dictionary, attacker: Dictionary, dtype: String, events: Array) -> void:
	if target.team != "enemy" or not attacker.alive:
		return
	for pas in Data.MONSTERS.get(target.kind, {}).get("passives", []):
		if pas.trigger == "struck_" + dtype:
			log_event(events, "%s's %s!" % [target.name, pas.name])
			add_status(attacker if pas.target == "attacker" else target, pas.effect, target, 1, events)


## [b]tick_turn_start[/b](c: Dictionary, events: Array) -> bool[br]
## Start of a combatant's own turn. Returns false if they lose the turn (stunned or died).[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the combatant whose turn starts[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] bool: false if they lose the turn
static func tick_turn_start(c: Dictionary, events: Array) -> bool:
	var can_act := true
	if c.get("weapon_passive", "") == "channeling" and c.alive and c.mana < c.max_mana:
		restore_mana(c, Data.WEAPON_PASSIVE_SPEC.channeling, events)
	if c.status.has("poison"):
		log_event(events, "%s takes %d {hp} from {s:poison} poison." % [c.name, int(c.status.poison.amount)])
		apply_damage(c, int(c.status.poison.amount), events, {"dot": "poison"})
		if not c.alive:
			return false
	for dot in ["bleed", "burn"]:
		if c.status.has(dot):
			log_event(events, "%s takes %d {hp} from {s:%s} %s." % [c.name, int(c.status[dot].amount), dot,
				"bleeding" if dot == "bleed" else "burning"])
			apply_damage(c, int(c.status[dot].amount), events, {"dot": dot})
			if not c.alive:
				return false
	if c.status.has("stun"):
		log_event(events, "%s is stunned!" % c.name)
		can_act = false
	var bursts: Array = []
	for key in c.status.keys():
		if c.status[key].turns >= 90:
			continue  # lasts until used up (shield, evade) or for the whole fight (rage)
		c.status[key].turns -= 1
		if c.status[key].turns <= 0:
			if Data.STATUSES.get(key, {}).get("burst", false):
				bursts.append([key, int(c.status[key].amount)])
			c.status.erase(key)
	for b in bursts:  # after the loop: a burst can down the target (which clears its statuses)
		log_event(events, "%s's {s:%s} %s bursts for %d {hp}!" % [c.name, b[0], Data.STATUSES[b[0]].name.to_lower(), b[1]])
		apply_damage(c, b[1], events, {"dot": b[0]})
		if not c.alive:
			return false
	return can_act


# ================================================================ turn order

## [b]_by_speed[/b](a: Dictionary, b: Dictionary) -> bool[br]
## Sort order for turns: higher SPD first, then lower id.[br]
## [b]Inputs:[/b][br]
## - [param a] (Dictionary): a combatant[br]
## - [param b] (Dictionary): another[br]
## [b]Outputs:[/b] bool: true if a goes first
static func _by_speed(a: Dictionary, b: Dictionary) -> bool:
	var sa := stat(a, "spd")
	var sb := stat(b, "spd")
	if sa != sb:
		return sa > sb
	return a.uid < b.uid


## [b]next_actor[/b](state: Dictionary) -> Dictionary[br]
## Who acts next this round: the fastest living combatant who hasn't acted yet ({} = round
## over).[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## [b]Outputs:[/b] Dictionary: the next combatant, or {} when the round is over
static func next_actor(state: Dictionary) -> Dictionary:
	var acted: Array = state.get("acted", [])
	var pending: Array = state.combatants.filter(func(c): return c.alive and not acted.has(c.uid))
	if pending.is_empty():
		return {}
	pending.sort_custom(_by_speed)
	return pending[0]


## [b]turn_order[/b](state: Dictionary, rounds: int) -> Array[br]
## Predicted turn order for the UI: [{"uid", "round"}], the rest of this round, then the next.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param rounds] (int) (optional, default 2): how many rounds to predict[br]
## [b]Outputs:[/b] Array: [{"uid", "round"}]
static func turn_order(state: Dictionary, rounds := 2) -> Array:
	var acted: Array = state.get("acted", [])
	var alive: Array = state.combatants.filter(func(c): return c.alive)
	alive.sort_custom(_by_speed)
	var out: Array = []
	var active: int = state.get("active", -1)
	var r: int = state.get("round", 1)
	for c in alive:
		if c.uid == active or not acted.has(c.uid):
			out.append({"uid": c.uid, "round": r})
	for i in rounds - 1:
		for c in alive:
			out.append({"uid": c.uid, "round": r + 1 + i})
	return out


## [b]valid_targets[/b](state: Dictionary, actor: Dictionary, target_kind: String) -> Array[br]
## Which combatants an action may target (by uid). Used by both host validation and UI.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param actor] (Dictionary): the combatant acting[br]
## - [param target_kind] (String): enemy, ally, downed_ally, self, all_enemies or all_allies[br]
## [b]Outputs:[/b] Array: the combatant ids
static func valid_targets(state: Dictionary, actor: Dictionary, target_kind: String) -> Array:
	var foes := "enemy" if actor.team == "party" else "party"
	match target_kind:
		"enemy", "all_enemies":
			return team(state, foes).map(func(c): return c.uid)
		"ally", "all_allies":
			return team(state, actor.team).map(func(c): return c.uid)
		"self":
			return [actor.uid]
		"downed_ally":
			return team(state, actor.team, false).filter(
				func(c): return not c.alive and not c.revived).map(func(c): return c.uid)
	return []


## [b]has_qte[/b](a: Dictionary) -> bool[br]
## Abilities are played with a QTE; cantrips and items aren't (they always land as a Good
## result).[br]
## [b]Inputs:[/b][br]
## - [param a] (Dictionary): the action[br]
## [b]Outputs:[/b] bool: true if it has a QTE
static func has_qte(a: Dictionary) -> bool:
	return a.get("qte", "") != ""


## [b]can_use[/b](actor: Dictionary, action_id: String) -> bool[br]
## Whether a combatant can use an action now: they have it, can pay for it, and (cantrips) haven't
## used it this fight.[br]
## [b]Inputs:[/b][br]
## - [param actor] (Dictionary): the combatant[br]
## - [param action_id] (String): the action[br]
## [b]Outputs:[/b] bool: true if they can
static func can_use(actor: Dictionary, action_id: String) -> bool:
	var a := Data.action(action_id)
	if a.is_empty() or actor.get(Data.cost_res(a), 0) < a.cost:
		return false
	match a.kind:
		"ability": return actor.abilities.has(action_id)
		"cantrip": return actor.cantrips.has(action_id) and not actor.cantrips_used.has(action_id)
		"item": return actor.items.has(action_id)
	return false


## [b]keeps_turn[/b](p: Dictionary) -> bool[br]
## Whether a player's action leaves their turn open: cantrips and items are free actions; only an
## ability, Revive or Wait ends the turn. p: the action payload (see resolve_player_action).[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the payload sent with the choice[br]
## [b]Outputs:[/b] bool: true for cantrips and items
static func keeps_turn(p: Dictionary) -> bool:
	return p.get("action", "") == "use" and Data.action(p.get("use", "")).get("kind", "") in ["cantrip", "item"]


## [b]resolve_player_action[/b](state: Dictionary, actor: Dictionary, p: Dictionary, events: Array)
## -> bool[br]
## Applies a hero's action: pays its cost, hits, heals, applies statuses, revives or waits, and logs
## it all. payload: {"uid", "action": use, revive or wait, "use", "target", "quality"}.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param actor] (Dictionary): the acting hero[br]
## - [param p] (Dictionary): the action[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] bool: false if the action wasn't valid
static func resolve_player_action(state: Dictionary, actor: Dictionary, p: Dictionary, events: Array) -> bool:
	var q := clampi(int(p.get("quality", 0)), 0, 2)
	var qname: String = Data.QUALITY_NAMES[q]
	match p.get("action", ""):
		"wait":
			# Only offered when nothing else can be used (out of Stamina and Mana, no items...).
			log_event(events, "%s waits." % actor.name)
			return true
		"revive":
			var t := find(state, int(p.get("target", -1)))
			if t.is_empty() or t.team != actor.team or t.alive or t.revived:
				return false
			if q == 0:
				log_event(events, "%s fumbles reviving %s!" % [actor.name, t.name])
				return true
			events.append({"type": "act", "uid": actor.uid, "targets": [t.uid], "fx": "heal"})
			t.alive = true
			t.revived = true
			t.hp = 1
			events.append({"type": "revive", "uid": t.uid})
			log_event(events, "%s revives %s with 1 {hp}!" % [actor.name, t.name])
			return true
		"use":
			var id: String = p.get("use", "")
			if not can_use(actor, id):
				return false
			var a := Data.action(id)
			if not has_qte(a):
				q = 1
			var targets: Array
			if a.target.begins_with("all_") or a.target == "self":
				targets = valid_targets(state, actor, a.target)
			else:
				var tid := int(p.get("target", -1))
				if not valid_targets(state, actor, a.target).has(tid):
					return false
				targets = [tid]
			if targets.is_empty():
				return false
			actor[Data.cost_res(a)] -= a.cost
			if a.kind == "cantrip":
				actor.cantrips_used.append(id)
			elif a.kind == "item":
				actor.items.erase(id)
			var spent := " -" + Data.cost_text(a) if a.cost > 0 else ""
			if q == 0:
				# A missed QTE does nothing at all (the Stamina or Mana, item or cantrip is still spent).
				log_event(events, "%s uses %s... and misses!%s" % [actor.name, a.name, spent])
				events.append({"type": "miss", "uid": actor.uid})
				return true
			log_event(events, ("%s uses %s (%s).%s" % [actor.name, a.name, qname, spent]) if has_qte(a) else "%s uses %s.%s" % [actor.name, a.name, spent])
			if a.has("coat"):
				# Apply Poison: coat the weapon with the chosen poison (replacing any other coat).
				var poison: String = p.get("variant", a.coat[0])
				if not a.coat.has(poison):
					poison = a.coat[0]
				events.append({"type": "act", "uid": actor.uid, "targets": [actor.uid], "fx": a.get("fx", "poison"), "hits": 0})
				actor.status.coated = {"turns": 99, "amount": 0.0, "poison": poison}
				events.append({"type": "status", "uid": actor.uid, "status": "coated", "name": Data.STATUSES[poison].coat})
				log_event(events, "%s coats their weapon with {s:%s} %s." % [actor.name, poison, Data.STATUSES[poison].coat.to_lower()])
				return true
			var fx: String = a.get("fx", "slash")
			var hits: int = a.get("hits", 1)
			var damaging := a.has("power") or a.has("flat")
			events.append({"type": "act", "uid": actor.uid, "targets": targets, "fx": fx, "hits": hits if damaging else 0})
			var mult: float = Data.OFFENSE_MULT[q] * passive_damage_mult(state, actor, targets)
			var dealt := 0
			var coat: String = actor.status.get("coated", {}).get("poison", "")
			# Opportunist: each melee hit adds a stack of the coated poison (Poison Blade adds its own).
			var opportunist: bool = actor.get("passive", "") == "opportunist" and coat != "" and is_melee(a) and not a.has("use_coat")
			var dtype := dtype_of_stat(a.get("stat", "atk"))
			var cause := {"by": actor.uid, "class": actor.kind if actor.team == "party" else "", "action": id, "dtype": dtype,
				"fx": fx, "quality": q}
			var rent := {}  # targets Rend has already made bleed this action
			for i in (hits if damaging else 1):
				if i > 0:
					events.append({"type": "pause", "t": 0.1})
				if damaging:
					# One strike animation per hit, hitting every target at once.
					events.append({"type": "strike", "uid": actor.uid, "targets": targets, "fx": fx, "hit": i})
				for tid in targets:
					var t := find(state, tid)
					if not t.alive or not damaging:
						continue
					if try_evade(t, events):
						continue
					var before: int = t.hp
					var tmult := mult * weapon_target_mult(actor, t)
					if a.has("power"):
						apply_damage(t, calc_damage(actor, t, a.stat, a.power, tmult), events, cause)
						on_struck(t, actor, dtype, events)
					if a.has("flat"):
						apply_damage(t, int(round(a.flat * tmult)), events, cause)
					dealt += before - t.hp
					if opportunist and t.alive:
						add_status(t, {"type": coat, "turns": 3}, actor, q, events)
					# Rend (axes): a Perfect hit that draws blood leaves the target bleeding (once per target).
					if actor.get("weapon_passive", "") == "rend" and q == 2 and t.alive and t.hp < before and not rent.has(tid):
						rent[tid] = true
						add_status(t, Data.WEAPON_PASSIVE_SPEC.rend, actor, 1, events)
			for tid in targets:
				var t := find(state, tid)
				if a.has("heal"):
					heal(t, int(round(t.max_hp * a.heal * (1.0 if a.get("heal_fixed", false) else mult))), events)
				if a.has("mana_restore"):
					restore_mana(t, int(round(t.max_mana * a.mana_restore * mult)), events)
				for eff in a.get("effects", []):
					if q >= eff.get("min_quality", 0) and q <= eff.get("max_quality", 2):
						add_status(t, eff, actor, q, events)
			if a.has("lifesteal") and dealt > 0:
				heal(actor, int(round(dealt * a.lifesteal)), events)
			if a.has("mana_gain"):
				restore_mana(actor, a.mana_gain, events)
			for eff in a.get("self_effects", []):
				add_status(actor, eff, actor, q, events)
			if a.has("use_coat") and coat != "":
				# Poison Blade: drive the coating in (stacks + a fresh timer), then it wears off.
				for tid in targets:
					var t := find(state, tid)
					if t.alive:
						add_status(t, {"type": coat, "turns": 3, "stacks": a.use_coat, "refresh": true}, actor, q, events)
				actor.status.erase("coated")
			if a.has("restore"):
				_restore(actor, Data.cost_res(a), a.restore, events)  # a free basic gives back its pool on a hit
			if actor.get("weapon_passive", "") == "follow_through" and q == 2 and dealt > 0:
				restore_stamina(actor, Data.WEAPON_PASSIVE_SPEC.follow_through, events)
				log_event(events, "Follow Through restores %d {sta}." % Data.WEAPON_PASSIVE_SPEC.follow_through)
			if actor.get("passive", "") == "arcane_flow" and q == 2 and a.cost > 0 and Data.cost_res(a) == "mana":
				restore_mana(actor, a.cost / 2, events)
				log_event(events, "Arcane Flow refunds %d {mana}." % (a.cost / 2))
			return true
	return false


## [b]_restore[/b](c: Dictionary, res: String, amount: int, events: Array) -> void[br]
## Gives Stamina or Mana back.[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the combatant[br]
## - [param res] (String): "stamina" or "mana"[br]
## - [param amount] (int): how much[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func _restore(c: Dictionary, res: String, amount: int, events: Array) -> void:
	if res == "stamina":
		restore_stamina(c, amount, events)
	else:
		restore_mana(c, amount, events)


## [b]is_melee[/b](a: Dictionary) -> bool[br]
## Melee abilities (Opportunist): swings and stabs, not shots or spells.[br]
## [b]Inputs:[/b][br]
## - [param a] (Dictionary): the action[br]
## [b]Outputs:[/b] bool: true for melee
static func is_melee(a: Dictionary) -> bool:
	return a.get("melee", a.get("fx", "") in ["slash", "smash"])


## [b]passive_damage_mult[/b](state: Dictionary, actor: Dictionary, targets: Array) -> float[br]
## Damage multiplier from the attacker's class passive. Keen Eye (Hunter): +5% per SPD point over
## the targets' average SPD (max +30%), a flat -10% when slower.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param actor] (Dictionary): the attacker[br]
## - [param targets] (Array): the target ids[br]
## [b]Outputs:[/b] float: the multiplier
static func passive_damage_mult(state: Dictionary, actor: Dictionary, targets: Array) -> float:
	if actor.get("passive", "") != "keen_eye" or targets.is_empty():
		return 1.0
	var total := 0.0
	for tid in targets:
		total += stat(find(state, tid), "spd")
	var diff := stat(actor, "spd") - total / targets.size()
	if diff > 0.0:
		return 1.0 + minf(0.3, 0.05 * floorf(diff))
	return 0.9 if diff < 0.0 else 1.0


## [b]weapon_target_mult[/b](actor: Dictionary, t: Dictionary) -> float[br]
## Damage multiplier from the attacker's weapon passive against one target: Steady Aim (bows)
## +15% while the target is at full HP, Exploit (daggers) +20% while it suffers a debuff.[br]
## [b]Inputs:[/b][br]
## - [param actor] (Dictionary): the attacker[br]
## - [param t] (Dictionary): the target[br]
## [b]Outputs:[/b] float: the multiplier
static func weapon_target_mult(actor: Dictionary, t: Dictionary) -> float:
	match actor.get("weapon_passive", ""):
		"steady_aim":
			if t.hp >= t.max_hp:
				return 1.0 + Data.WEAPON_PASSIVE_SPEC.steady_aim
		"exploit":
			if t.status.keys().any(func(k): return DEBUFFS.has(k)):
				return 1.0 + Data.WEAPON_PASSIVE_SPEC.exploit
	return 1.0


# ================================================================ monsters

## [b]intent_kind[/b](action: Dictionary) -> String[br]
## What a monster action looks like on its intent icon.[br]
## [b]Inputs:[/b][br]
## - [param action] (Dictionary): the monster action[br]
## [b]Outputs:[/b] String: attack, multi, area, debuff, buff, defend or summon
static func intent_kind(action: Dictionary) -> String:
	if action.has("summon"):
		return "summon"
	if action.target == "self":
		return "defend" if action.get("effects", []).any(func(e): return e.type in ["shield", "evade"]) else "buff"
	if not action.has("power"):
		return "debuff"
	if action.target == "all":
		return "aoe"
	if action.get("hits", 1) > 1:
		return "multi"
	return "attack"


## [b]action_beats[/b](action: Dictionary) -> Array[br]
## When each hit of a monster attack lands (its beats, or one every 0.3 s).[br]
## [b]Inputs:[/b][br]
## - [param action] (Dictionary): the monster action[br]
## [b]Outputs:[/b] Array: the beat times, in seconds
static func action_beats(action: Dictionary) -> Array:
	var hits: int = action.get("hits", 1)
	if action.has("beats"):
		return action.beats
	var out: Array = []
	for i in hits:
		out.append(1.0 + i * 0.3)
	return out


## [b]action_force[/b](action: Dictionary) -> String[br]
## How heavy a monster attack is (its force, or light for multi-hits).[br]
## [b]Inputs:[/b][br]
## - [param action] (Dictionary): the monster action[br]
## [b]Outputs:[/b] String: light, normal or heavy
static func action_force(action: Dictionary) -> String:
	if action.has("force"):
		return action.force
	return "light" if action.get("hits", 1) > 1 else "normal"


## [b]action_stat[/b](action: Dictionary) -> String[br]
## Attack stat a monster action uses.[br]
## [b]Inputs:[/b][br]
## - [param action] (Dictionary): the monster action[br]
## [b]Outputs:[/b] String: "atk" or "int"
static func action_stat(action: Dictionary) -> String:
	return "int" if action.get("dtype", "physical") == "magic" else "atk"


## [b]roll_intent[/b](state: Dictionary, monster: Dictionary) -> void[br]
## Pick a monster's next action and its targets (shown to everyone as its intent).[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param monster] (Dictionary): the monster[br]
## [b]Outputs:[/b] none.
static func roll_intent(state: Dictionary, monster: Dictionary) -> void:
	var md: Dictionary = Data.MONSTERS[monster.kind]
	var action: Dictionary
	if md.has("pattern"):
		var i: int = monster.get("pattern_i", 0)
		action = Data.monster_action(monster.kind, md.pattern[i % md.pattern.size()])
		monster.pattern_i = i + 1
	else:
		var room: bool = team(state, "enemy").size() < Data.MAX_ENEMIES and state.get("summons", 0) < Data.MAX_SUMMONS 			and not monster.get("summoned", false)
		var actions: Array = md.actions.filter(func(a):
			if a.has("summon"):
				return room
			# Skip self-buffs that are already active.
			return a.target != "self" or a.get("effects", []).any(func(e): return not monster.status.has(e.type)))
		var total := 0
		for a in actions:
			total += a.weight
		var roll := randi() % maxi(1, total)
		action = actions[0]
		for a in actions:
			roll -= a.weight
			if roll < 0:
				action = a
				break
	monster.intent = {"action": action.id, "targets": pick_targets(state, action)}


## [b]pick_targets[/b](state: Dictionary, action: Dictionary) -> Array[br]
## Who a monster action goes for: everyone, or one hero (usually random, sometimes the weakest).[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param action] (Dictionary): the monster action[br]
## [b]Outputs:[/b] Array: the hero ids
static func pick_targets(state: Dictionary, action: Dictionary) -> Array:
	var party := team(state, "party")
	if action.target == "self" or party.is_empty():
		return []
	if action.target == "all":
		return party.map(func(c): return c.uid)
	# Mostly random, sometimes go for the weakest hero.
	if randf() < 0.3:
		party.sort_custom(func(a, b): return a.hp < b.hp)
		return [party[0].uid]
	return [party.pick_random().uid]


## [b]live_targets[/b](state: Dictionary, action: Dictionary, intent: Dictionary) -> Array[br]
## Targets of an intent that are still valid when the monster acts (re-picked if needed).[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param action] (Dictionary): the monster action[br]
## - [param intent] (Dictionary): the intent picked earlier[br]
## [b]Outputs:[/b] Array: the hero ids
static func live_targets(state: Dictionary, action: Dictionary, intent: Dictionary) -> Array:
	if action.target == "all":
		return pick_targets(state, action)
	var alive: Array = intent.get("targets", []).filter(func(uid): return find(state, uid).get("alive", false))
	return alive if not alive.is_empty() else pick_targets(state, action)


## [b]restore_stamina[/b](target: Dictionary, amount: int, events: Array) -> void[br]
## Gives a combatant Stamina (up to their max) and shows it.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the combatant[br]
## - [param amount] (int): Stamina to give[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## [b]Outputs:[/b] none.
static func restore_stamina(target: Dictionary, amount: int, events: Array) -> void:
	if not target.has("max_stamina"):
		return
	var before: int = target.stamina
	target.stamina = clampi(target.stamina + amount, 0, target.max_stamina)
	events.append({"type": "stamina", "uid": target.uid, "amount": target.stamina - before})


## [b]defense_qte[/b](action: Dictionary) -> String[br]
## The defense minigame for an attack, from its style (checked in this order): several hits are a
## rhythm (one note per hit), a smash is mashed to brace, a spit or spray (poison) is a direction to
## sidestep, other magic a key sequence, and a single slash or bite a timing bar.[br]
## [b]Inputs:[/b][br]
## - [param action] (Dictionary): the monster action[br]
## [b]Outputs:[/b] String: the QTE kind
static func defense_qte(action: Dictionary) -> String:
	if action.get("hits", 1) > 1:
		return "rhythm"
	var fx: String = action.get("fx", "slash")
	if fx == "smash":
		return "mash"
	if fx == "poison":
		return "direction"
	if action.get("dtype", "physical") == "magic":
		return "sequence"
	return "timing"


## [b]defense_speed[/b](action: Dictionary, def_stat: float) -> float[br]
## How hard a defense minigame plays (its QTE speed; higher is harder): the attack's own speed,
## light attacks faster and heavy ones slower (Data.DEFENSE_FORCE_WINDOW), and every point of the
## hero's DEF a little slower (Data.DEF_WINDOW_BONUS).[br]
## [b]Inputs:[/b][br]
## - [param action] (Dictionary): the monster action[br]
## - [param def_stat] (float): the defending hero's DEF[br]
## [b]Outputs:[/b] float: the QTE speed
static func defense_speed(action: Dictionary, def_stat: float) -> float:
	var force: float = Data.DEFENSE_FORCE_WINDOW.get(action_force(action), 1.0)
	return action.get("speed", 1.0) / force / (1.0 + def_stat * Data.DEF_WINDOW_BONUS)


## [b]resolve_enemy_attack[/b](attacker: Dictionary, target: Dictionary, action: Dictionary, grades:
## Array, events: Array) -> int[br]
## Resolve one monster attack against one hero, hit by hit, after their defense minigame. grades:
## the defense grade of each hit (0 Miss, 1 Hit, 2 Perfect, 3 Parry; a hit with none counts as a
## Hit). Each hit deals its damage after PRES / MRES times Data.DEFENSE_MULT[grade]; a parried hit
## deals none, and what it would have dealt (as a Hit) goes back to the attacker by the counter's
## result (Data.COUNTER_MULT). The attack's effects land if any hit that dealt damage had a grade in
## the action's effect_on. Returns the number of Perfect (or parried) hits.[br]
## [b]Inputs:[/b][br]
## - [param attacker] (Dictionary): the monster attacking[br]
## - [param target] (Dictionary): the hero defending[br]
## - [param action] (Dictionary): the monster action[br]
## - [param grades] (Array): the defense grade of each hit[br]
## - [param events] (Array): the event list to append to (the UI plays it back)[br]
## - [param counter] (int) (optional, default 0): the counter-attack's result after a parry (0 Miss,
##   1 Good, 2 Perfect)[br]
## [b]Outputs:[/b] int: the number of Perfect or parried hits
static func resolve_enemy_attack(attacker: Dictionary, target: Dictionary, action: Dictionary,
		grades: Array, events: Array, counter := 0) -> int:
	if not target.alive:
		return 0
	var hits: int = action.get("hits", 1)
	var key := action_stat(action)
	var effect_on: Array = action.get("effect_on", ["miss", "hit", "perfect"])
	var perfects := 0
	var names: Array = []
	var took := 0
	var parried := 0  # what the parried hits would have dealt
	var effect_lands := false
	for i in hits:
		if not target.alive:
			break
		if i > 0:
			events.append({"type": "pause", "t": 0.14})
		events.append({"type": "strike", "uid": attacker.uid, "targets": [target.uid], "fx": action.get("fx", "slash"), "hit": i,
			"heavy": action_force(action) == "heavy"})
		if try_evade(target, events):
			continue
		var q: int = clampi(int(grades[i]) if i < grades.size() else 1, 0, 3)
		names.append(Data.DEFENSE_GRADES[q])
		if q >= 2:
			perfects += 1
		var base := calc_damage(attacker, target, key, action.get("power", 1.0), 1.0)
		if q == 3:
			# Parried: no damage at all; the blow is turned back by the counter-attack below.
			events.append({"type": "guard", "uid": target.uid, "text": "PARRY!"})
			parried += base
			continue
		var dmg := maxi(1, int(round(base * Data.DEFENSE_MULT[q])))
		if q != 1:  # a popup over the hero for the grades that change the damage
			events.append({"type": "guard", "uid": target.uid, "text": "CAUGHT!" if q == 0 else "PERFECT!"})
		var before: int = target.hp
		apply_damage(target, dmg, events)
		took += before - target.hp
		if Data.DEFENSE_GRADES[q].to_lower() in effect_on:
			effect_lands = true
		if target.get("passive", "") == "combat_rage" and target.alive:
			restore_stamina(target, 1, events)  # Combat Rage: every hit taken gives Stamina
	var result := "-%d {hp}" % took if took > 0 else "no damage"
	if names.is_empty():
		log_event(events, "%s avoids %s. %s" % [target.name, action.name, result])
	else:
		log_event(events, "%s defends against %s: %s. %s" % [target.name, action.name, ", ".join(names), result])
	if took > 0 and effect_lands:
		for eff in action.get("effects", []):
			add_status(target, eff, attacker, 1, events)
	if parried > 0 and attacker.alive and target.alive:
		var back := int(round(parried * Data.COUNTER_MULT[clampi(counter, 0, 2)]))
		if back > 0:
			events.append({"type": "strike", "uid": target.uid, "targets": [attacker.uid], "fx": "slash", "hit": 0})
			log_event(events, "%s counter-attacks %s for %d {hp}%s" % [target.name, attacker.name, back,
				" (Perfect)!" if counter == 2 else "."])
			apply_damage(attacker, back, events, {"by": target.uid, "class": target.kind, "action": "counter", "dtype": "physical",
				"fx": "slash", "quality": counter})
		else:
			log_event(events, "%s's counter-attack misses." % target.name)
	return perfects


# ================================================================ rewards

## [b]roll_rewards[/b](state: Dictionary, h: Dictionary, kind: String) -> Dictionary[br]
## Per-hero loot after a win: this hero rolls the loot table (Data.LOOT_BASE + the monster's own
## "loot") of every monster that fell, except summoned ones. kind: normal | elite | boss. {"items":
## [ids], "cantrip": id or "", "gear": [ids to choose from], "coins": extra copper, "evolve":
## {"ability", "options"}}.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param h] (Dictionary): the hero[br]
## - [param kind] (String): normal, elite or boss[br]
## [b]Outputs:[/b] Dictionary: {"items", "cantrip", "gear", "coins", "evolve"}
static func roll_rewards(state: Dictionary, h: Dictionary, kind: String) -> Dictionary:
	var r := {"items": [], "cantrip": "", "gear": [], "coins": 0, "evolve": {}}
	for e in team(state, "enemy", false):
		if e.alive or e.get("summoned", false):
			continue
		for entry in Data.LOOT_BASE + Data.MONSTERS[e.kind].get("loot", []):
			if loot_conditions_met(entry.get("if", {}), state, h, e) and randf() < entry.get("chance", 1.0):
				_add_loot(r, entry, h)
	if kind == "boss":
		var evolvable := Run.evolvable_abilities(h)
		if not evolvable.is_empty():
			var ability: String = evolvable.pick_random()
			r.evolve = {"ability": ability, "options": Data.action(ability).evolves}
	return r


## [b]_add_loot[/b](r: Dictionary, entry: Dictionary, h: Dictionary) -> void[br]
## One loot entry that dropped, added to the hero's rewards r (see Data.LOOT_BASE for the
## kinds).[br]
## [b]Inputs:[/b][br]
## - [param r] (Dictionary): the rewards so far[br]
## - [param entry] (Dictionary): the loot entry[br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
static func _add_loot(r: Dictionary, entry: Dictionary, h: Dictionary) -> void:
	if entry.has("item"):
		r.items.append(Run.roll_item() if entry.item == "random" else entry.item)
	elif entry.has("pick"):
		r.items.append(entry.pick.pick_random())
	elif entry.has("cantrip") and r.cantrip == "":
		var pool: Array = Progress.cantrip_pool().filter(func(c): return not h.cantrips.has(c))
		if not pool.is_empty():
			r.cantrip = pool.pick_random()
	elif entry.has("gear_choice") and r.gear.is_empty():
		var owned: Array = h.equipment.values() + h.bag
		var eq_pool: Array = Data.LOOT_GEAR.filter(func(g): return not owned.has(g))
		eq_pool.shuffle()
		r.gear = eq_pool.slice(0, entry.gear_choice)
	elif entry.has("coins"):
		r.coins += randi_range(entry.coins[0], entry.coins[1])


## [b]loot_conditions_met[/b](cond: Dictionary, state: Dictionary, h: Dictionary, e: Dictionary) ->
## bool[br]
## Whether a loot entry's "if" conditions all hold for this hero, this fight and this fallen monster
## e (see Data.LOOT_BASE for the conditions).[br]
## [b]Inputs:[/b][br]
## - [param cond] (Dictionary): the entry's conditions[br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param h] (Dictionary): the hero rolling[br]
## - [param e] (Dictionary): the fallen monster[br]
## [b]Outputs:[/b] bool: true if they all hold
static func loot_conditions_met(cond: Dictionary, state: Dictionary, h: Dictionary, e: Dictionary) -> bool:
	var party: Array = team(state, "party", false)
	var cause: Dictionary = e.get("killed", {})
	for k in cond:
		var want = cond[k]
		match k:
			"killed_by":
				if not killed_by(cause, want):
					return false
			"perfect_kill":
				if (cause.get("quality", -1) == 2) != want:
					return false
			"no_hero_fell":
				if party.any(func(c): return c.get("fell", false)) == want:
					return false
			"max_rounds":
				if state.round > want:
					return false
			"all_perfect_defense":
				var beats: int = state.get("def_beats", 0)
				if (beats > 0 and state.get("def_perfects", 0) >= beats) != want:
					return false
			"solo":
				if (party.size() == 1) != want:
					return false
			"floor":
				if not _in_range(Run.floor_num, want):
					return false
			"party_size":
				if not _in_range(party.size(), want):
					return false
			"carries":
				if not (h.equipment.values() + h.bag).has(want):
					return false
			"boon":
				if not h.boons.has(want):
					return false
			"curse":
				if not h.curses.has(want):
					return false
			_:
				push_warning("Unknown loot condition: %s" % k)
				return false
	return true


## [b]killed_by[/b](cause: Dictionary, what: String) -> bool[br]
## Whether a death's cause (Rules.apply_damage) matches what: "fire" (fire attacks, Burn), "poison"
## (poison attacks and every poison status), "bleed", "physical", "magic", an action id or a class
## id.[br]
## [b]Inputs:[/b][br]
## - [param cause] (Dictionary): the death's cause[br]
## - [param what] (String): what to match[br]
## [b]Outputs:[/b] bool: true if it matches
static func killed_by(cause: Dictionary, what: String) -> bool:
	var dot: String = cause.get("dot", "")
	match what:
		"fire":
			return cause.get("fx", "") == "fire" or dot == "burn"
		"poison":
			return cause.get("fx", "") == "poison" or dot in ["poison", "subtle", "disorient", "cripple"]
		"bleed":
			return dot == "bleed"
		"physical", "magic":
			return cause.get("dtype", "") == what
	return cause.get("action", "") == what or cause.get("class", "") == what


## [b]_in_range[/b](n: int, want: Variant) -> bool[br]
## Whether n is want (a number) or within want ([min, max]).[br]
## [b]Inputs:[/b][br]
## - [param n] (int): the number[br]
## - [param want] (Variant): a number or [min, max][br]
## [b]Outputs:[/b] bool: true if it matches
static func _in_range(n: int, want) -> bool:
	return n >= want[0] and n <= want[1] if want is Array else n == int(want)


# ================================================================ descriptions

## [b]pct[/b](x: float) -> String[br]
## A fraction as a percentage.[br]
## [b]Inputs:[/b][br]
## - [param x] (float): the fraction (0.3)[br]
## [b]Outputs:[/b] String: e.g. "30%"
static func pct(x: float) -> String:
	return "%d%%" % int(round(x * 100))


## [b]status_text[/b](type: String, amount: float, turns: int, st: Dictionary) -> String[br]
## Status effect in words, e.g. "Vulnerable (+30% damage taken) for 3 turns". st: the live status
## (its stacks, a coating's poison), when there is one.[br]
## [b]Inputs:[/b][br]
## - [param type] (String): the status id[br]
## - [param amount] (float): its amount[br]
## - [param turns] (int): how long (90+: until used or the whole fight)[br]
## - [param st] (Dictionary) (optional, default {}): the live status[br]
## [b]Outputs:[/b] String: the text
static func status_text(type: String, amount: float, turns: int, st: Dictionary = {}) -> String:
	var s: Dictionary = Data.STATUSES.get(type, {"name": type, "desc": ""})
	var desc: String = s.desc.replace("{pct}", str(int(round(amount * 100)))).replace("{amt}", str(int(amount)))
	desc = desc.replace("{stacks}", str(st.get("stacks", 1)))
	desc = desc.replace("{poison}", Data.STATUSES.get(st.get("poison", ""), {}).get("coat", "poison"))
	var t := ""
	if turns < 90:
		t = " for %d turn%s" % [turns, "" if turns == 1 else "s"]
	return "%s (%s)%s" % [Data.status_name(type, amount), desc.trim_suffix(""), t]


## [b]status_tooltip[/b](type: String, st: Dictionary) -> String[br]
## A live status's text for its icon's tooltip.[br]
## [b]Inputs:[/b][br]
## - [param type] (String): the status id[br]
## - [param st] (Dictionary): the live status[br]
## [b]Outputs:[/b] String: the text
static func status_tooltip(type: String, st: Dictionary) -> String:
	return status_text(type, st.get("amount", 0.0), st.get("turns", 1), st)


## [b]describe_action[/b](id: String, user: Dictionary) -> String[br]
## Full description of an action with real numbers for this user (stats: atk, int, max_hp,
## max_mana).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## - [param user] (Dictionary): the user's stats[br]
## [b]Outputs:[/b] String: the description
static func describe_action(id: String, user: Dictionary) -> String:
	var a := Data.action(id)
	if a.is_empty():
		return ""
	var lines: Array = []
	var qte := has_qte(a)
	var who: String = {"enemy": "an enemy", "all_enemies": "every enemy", "ally": "an ally",
		"all_allies": "the whole party", "self": "yourself"}.get(a.target, "a target")
	if a.has("power"):
		var base: float = user.get(a.stat, 0) * a.power
		var hits: int = a.get("hits", 1)
		var kind := "magic" if a.stat == "int" else "physical"
		var res := "MRES" if a.stat == "int" else "PRES"
		var amounts := "%d (Perfect %d)" % [round(base), round(base * 1.5)] if qte else "%d" % round(base)
		if hits > 1:
			lines.append("Hits %s %d times for %s %s damage each (%s of %s), minus half its %s." % [who, hits, amounts, kind, pct(a.power), Data.STAT_NAMES[a.stat], res])
		else:
			lines.append("Deals %s %s damage to %s (%s of %s), minus half its %s." % [amounts, kind, who, pct(a.power), Data.STAT_NAMES[a.stat], res])
	if a.has("flat"):
		lines.append("Deals %d damage to %s%s. Ignores resistance." % [a.flat, who, " (Perfect %d)" % round(a.flat * 1.5) if qte else ""])
	if a.has("heal"):
		var hp_txt := ""
		if a.target == "self" and user.has("max_hp"):
			hp_txt = " (~%d HP)" % round(user.max_hp * a.heal)
		if a.get("heal_fixed", false) or not qte:
			lines.append("Heals %s for %s of max HP%s." % [who, pct(a.heal), hp_txt])
		else:
			lines.append("Heals %s for %s of max HP%s (Perfect %s)." % [who, pct(a.heal), hp_txt, pct(a.heal * 1.5)])
	if a.has("mana_restore"):
		lines.append("Restores %s of max Mana%s." % [pct(a.mana_restore), " (Perfect %s)" % pct(a.mana_restore * 1.5) if qte else ""])
	if a.has("lifesteal"):
		lines.append("Heals you for %s of the damage dealt." % pct(a.lifesteal))
	if a.has("mana_gain"):
		lines.append("Restores %d Mana to you." % a.mana_gain)
	for eff in a.get("effects", []):
		if qte or eff.get("min_quality", 0) < 2:  # without a QTE, Perfect-only effects never happen
			lines.append(_effect_line(eff, user, who, qte))
	for eff in a.get("self_effects", []):
		lines.append(_effect_line(eff, user, "yourself", qte))
	var meta: Array = []
	if a.cost > 0:
		meta.append("Costs %s." % Data.cost_text(a))
	match a.kind:
		"cantrip": meta.append("Once per combat. Doesn't end your turn.")
		"item": meta.append("Single use. Doesn't end your turn.")
	if qte:
		var kind: String = {"timing": "timing bar", "sequence": "arrow sequence", "mash": "button mash", "direction": "reaction arrow"}.get(a.qte, a.qte)
		meta.append("QTE: %s%s. A Miss does nothing." % [kind, " (harder)" if a.get("qte_speed", 1.0) > 1.0 else ""])
	return " ".join(lines) + "\n" + " ".join(meta)


## [b]_effect_line[/b](eff: Dictionary, user: Dictionary, who: String, qte: bool) -> String[br]
## One status an action applies, as a line of its description (with when it applies and its Perfect
## bonus).[br]
## [b]Inputs:[/b][br]
## - [param eff] (Dictionary): the effect[br]
## - [param user] (Dictionary): the user's stats[br]
## - [param who] (String): who gets it ("the target", "yourself"...)[br]
## - [param qte] (bool) (optional, default true): whether the action has a QTE[br]
## [b]Outputs:[/b] String: the line
static func _effect_line(eff: Dictionary, user: Dictionary, who: String, qte := true) -> String:
	var when: String = ["", "", "On Perfect: "][eff.get("min_quality", 0)]
	if eff.get("max_quality", 2) == 1:
		when = "On Good: "
	var amount: float = eff.get("amount", 0.0)
	var amount_txt := ""
	if eff.has("scale"):
		var base: float = amount * user.get(eff.scale, 0)
		amount = maxf(1.0, round(base))
		amount_txt = " (Perfect %d)" % maxf(1.0, round(base * 1.5)) if qte else ""
	var bonus := ""
	if qte and eff.type in PERFECT_BONUS_TURN and eff.get("min_quality", 0) < 2:
		bonus = ", +1 turn on Perfect"
	return "%s%s%s." % [when, applies_text(eff.type, amount, eff.get("turns", 1), who, amount_txt), bonus]


## [b]applies_text[/b](type: String, amount: float, turns: int, who: String, extra: String) -> String[br]
## A status an action puts on someone, as "Applies <effect> to <target> for <duration>", e.g.
## "Applies Vulnerable (+30% damage taken) to an enemy for 3 turns".[br]
## [b]Inputs:[/b][br]
## - [param type] (String): the status id[br]
## - [param amount] (float): its amount[br]
## - [param turns] (int): how long (90+: until used or the whole fight)[br]
## - [param who] (String): who gets it ("an enemy", "yourself"...)[br]
## - [param extra] (String) (optional, default ""): text right after the effect (its Perfect amount)[br]
## [b]Outputs:[/b] String: the text
static func applies_text(type: String, amount: float, turns: int, who: String, extra := "") -> String:
	var t := ""
	if turns < 90:
		t = " for %d turn%s" % [turns, "" if turns == 1 else "s"]
	return "Applies %s%s to %s%s" % [status_text(type, amount, 99), extra, who, t]


# ================================================================ organized tooltips
# These use RichTip's markup (scripts/ui/rich_tip.gd): "Name<TAB>Type" header, "~muted", "#Heading".

const OUTCOME_NAMES := ["On Miss", "On Success", "On Perfect"]


## [b]action_tooltip[/b](id: String, user: Dictionary, type_label: String) -> String[br]
## Tooltip for an ability, cantrip or consumable: cost and what each QTE result does with this
## user's numbers (stats: atk, int, max_hp, max_mana). type_label overrides the header type.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## - [param user] (Dictionary): the user's stats[br]
## - [param type_label] (String) (optional, default ""): replaces the header's type ("" to keep
##   it)[br]
## [b]Outputs:[/b] String: the tooltip (RichTip markup)
static func action_tooltip(id: String, user: Dictionary, type_label := "") -> String:
	var a := Data.action(id)
	if a.is_empty():
		return ""
	if type_label == "":
		type_label = {"ability": "Ability", "cantrip": "Cantrip", "item": "Consumable"}.get(a.kind, "")
	var lines: Array = ["%s\t%s" % [a.name, type_label]]
	match a.kind:
		"item":
			lines.append("~%s item, single use, doesn't end your turn" % Data.ITEM_RARITY.get(id, "common").capitalize())
		"cantrip":
			lines.append("~Free, once per combat, doesn't end your turn")
	if a.kind == "ability":
		lines.append("Cost: %s" % (Data.cost_text(a) if a.cost > 0 else "free"))
	if a.has("power"):
		var res := "MRES" if a.stat == "int" else "PRES"
		lines.append("Damage: %s of %s, minus half the target's %s" % [pct(a.power), Data.STAT_NAMES[a.stat], res])
	lines.append("")
	if has_qte(a):
		for q in 3:
			lines.append("%s: %s" % [OUTCOME_NAMES[q], outcome_text(id, user, q)])
	else:
		lines.append("Effect: %s" % outcome_text(id, user, 1))
	if a.kind == "item":
		lines.append("")
		lines.append("Value: %s" % Art.money(Data.price(id)))
	return "\n".join(lines)


## [b]outcome_text[/b](id: String, user: Dictionary, q: int, short: bool) -> String[br]
## What an action does on one QTE result, with real numbers. short: one compact line for the hover
## box.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## - [param user] (Dictionary): the user's stats[br]
## - [param q] (int): the QTE result[br]
## - [param short] (bool) (optional, default false): true for the compact line[br]
## [b]Outputs:[/b] String: the text
static func outcome_text(id: String, user: Dictionary, q: int, short := false) -> String:
	#if q == 0:
		#return "Nothing happens."
	var a := Data.action(id)
	var who: String = {"enemy": "an enemy",
	"all_enemies": "every enemy",
	"ally": "an ally", 
	"all_allies": "the whole party", 
	"self": "yourself"}.get(a.target, "a target")
	var mult: float = Data.OFFENSE_MULT[q]
	var parts: Array = []
	if a.has("power"):
		var dmg := int(round(user.get(a.stat, 0) * a.power * mult))
		var kind := "magic" if a.stat == "int" else "physical"
		var hits: int = a.get("hits", 1)
		if hits > 1:
			parts.append("Deals %d hits of %d %s damage to %s\n" % [hits, dmg, kind, who])
		else:
			parts.append("Deals %d %s damage to %s\n" % [dmg, kind, who])
	if a.has("flat"):
		parts.append("Deals %d damage to %s, ignoring resistances\n" % [round(a.flat * mult), who])
	if a.has("heal"):
		var share: float = a.heal * (1.0 if a.get("heal_fixed", false) else mult)
		var hp_txt := ""
		if a.target == "self" and user.has("max_hp"):
			hp_txt = " (~%d HP)" % round(user.max_hp * share)
		parts.append("Heals %s for %s of max HP%s\n" % [who, pct(share), hp_txt])
	if a.has("mana_restore"):
		parts.append("Restores %s of max {mana}\n" % pct(a.mana_restore * mult))
	if a.has("lifesteal"):
		parts.append("You heal %s of the damage dealt\n" % pct(a.lifesteal))
	if a.has("mana_gain"):
		parts.append("Restores %d {mana} to you\n" % a.mana_gain)
	if a.has("restore"):
		parts.append("Restores %d %s to you\n" % [a.restore, "{sta}" if Data.cost_res(a) == "stamina" else "{mana}"])
	if a.has("use_coat"):
		parts.append("Applies %d stacks of your coated poison\n Removes coat from your weapon.\n" % a.use_coat)
	if a.has("coat"):
		parts.append("Coats your weapon with Subtle, Disorienting or Crippling poison (your choice)\n")
	for eff in a.get("effects", []):
		if q >= eff.get("min_quality", 0) and q <= eff.get("max_quality", 2):
			parts.append(_effect_words(eff, user, q, short, who) + "\n")
	for eff in a.get("self_effects", []):
		parts.append(_effect_words(eff, user, q, short, "yourself") + "\n")
	if parts.is_empty():
		return "No effect."
	var text: String = "".join(parts).strip_edges(false, true)
	return text.left(1).to_upper() + text.substr(1)


## [b]_effect_words[/b](eff: Dictionary, user: Dictionary, q: int, short: bool, who: String) -> String[br]
## One status an action applies on a QTE result, in words.[br]
## [b]Inputs:[/b][br]
## - [param eff] (Dictionary): the effect[br]
## - [param user] (Dictionary): the user's stats[br]
## - [param q] (int): the QTE result[br]
## - [param short] (bool): true for the compact form (the status's name, no description)[br]
## - [param who] (String) (optional, default "the target"): who gets it[br]
## [b]Outputs:[/b] String: the words, "Applies <effect> to <who> for <duration>"
static func _effect_words(eff: Dictionary, user: Dictionary, q: int, short: bool, who := "the target") -> String:
	var amount := effect_amount(eff, user, q)
	var turns := effect_turns(eff, q)
	if not short:
		return applies_text(eff.type, amount, turns, who)
	var t := " for %d turn%s" % [turns, "" if turns == 1 else "s"] if turns < 90 else ""
	return "Applies %s to %s%s" % [Data.status_name(eff.type, amount), who, t]


## [b]action_rows[/b](id: String, user: Dictionary) -> Array[br]
## A few short [label, text] rows for the combat menu's hover box (the full text is the
## tooltip).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## - [param user] (Dictionary): the user's stats[br]
## [b]Outputs:[/b] Array: [[label, text], ...]
static func action_rows(id: String, user: Dictionary) -> Array:
	var a := Data.action(id)
	var rows: Array = []
	if has_qte(a):
		rows.append(["Hit", outcome_text(id, user, 1, true)])
		rows.append(["Perfect", outcome_text(id, user, 2, true)])
		if a.cost > 0:
			rows.append(["Cost", Data.cost_text(a)])
		rows.append(["QTE", {"timing": "timing bar", "sequence": "arrow sequence", "mash": "button mash",
			"direction": "reaction arrow"}.get(a.qte, a.qte) + (" (harder)" if a.get("qte_speed", 1.0) > 1.0 else "")])
	else:
		rows.append(["Effect", outcome_text(id, user, 1, true)])
		rows.append(["Use", "once per fight" if a.kind == "cantrip" else "single use"])
	return rows


## [b]gear_tooltip[/b](id: String) -> String[br]
## Tooltip for a piece of gear: type, stats, passives and abilities (when it has any), value.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the gear id[br]
## [b]Outputs:[/b] String: the tooltip (RichTip markup)
static func gear_tooltip(id: String) -> String:
	var e: Dictionary = Data.EQUIPMENT.get(id, {})
	if e.is_empty():
		return ""
	var lines: Array = ["%s\t%s" % [e.name, e.slot.capitalize()]]
	var wt: Dictionary = Data.WEAPON_TYPES.get(e.get("type", ""), {})
	if e.slot == "weapon":
		lines.append("~%s, %s (%s of strength)" % [wt.name, e.speed, pct(Data.WEAPON_SPEEDS[e.speed])])
	elif e.slot == "trinket":
		lines.append("~Not visible on the hero")
	lines.append("")
	if e.slot == "weapon":
		lines.append("Damage: %d" % e.dmg)
	for k in e.stats:
		lines.append("%s %s%d" % [Data.stat_label(k), "+" if e.stats[k] > 0 else "", e.stats[k]])
	if not e.get("passives", []).is_empty():
		lines.append("")
		lines.append("#Passives")
		for p in e.passives:
			lines.append("%s: %s" % [p.name, p.desc])
	if e.slot == "weapon":
		lines.append("")
		lines.append("#Abilities")
		for s in wt.abilities:
			var sk := Data.action(s)
			lines.append("%s: %s" % [sk.name, Data.cost_text(sk) if sk.cost > 0 else "free"])
	lines.append("")
	lines.append("Value: %s" % Art.money(Data.price(id)))
	return "\n".join(lines)


## [b]describe_intent[/b](state: Dictionary, m: Dictionary, viewer_uid: int) -> Dictionary[br]
## What a monster will do next, for its intent icon and tooltip: {"kind", "value", "text"}. Compact,
## in a fixed order: name, type, target, damage type (attacks only), then one short description
## line. Damage is after the target's PRES/MRES: against the targeted hero, or for attacks that hit
## everyone, against `viewer_uid` (the hero this player controls) when given.[br]
## [b]Inputs:[/b][br]
## - [param state] (Dictionary): the fight's state (combatants, round, phase...)[br]
## - [param m] (Dictionary): the monster[br]
## - [param viewer_uid] (int) (optional, default -1): the hero looking (damage after their
##   resistance)[br]
## [b]Outputs:[/b] Dictionary: {"kind", "value", "text"}
static func describe_intent(state: Dictionary, m: Dictionary, viewer_uid := -1) -> Dictionary:
	var intent: Dictionary = m.get("intent", {})
	if intent.is_empty():
		return {}
	var action := Data.monster_action(m.kind, intent.action)
	var kind := intent_kind(action)
	var targets: Array = intent.get("targets", []).map(func(uid): return find(state, uid)).filter(func(c): return not c.is_empty())
	var target_text: String
	match action.target:
		"self":
			target_text = "Itself"
		"all":
			target_text = "Every hero"
		_:
			target_text = ", ".join(targets.map(func(c): return c.name)) if not targets.is_empty() else "A hero"
	var lines: Array = [action.name, INTENT_NAMES[kind], "Target: " + target_text]
	var value := ""
	var desc: Array = []
	if action.has("power"):
		var dtype: String = action.get("dtype", "physical")
		lines.append("Damage Type: " + ("Magical" if dtype == "magic" else "Physical"))
		# Whose resistance the number uses.
		var victim := {}
		if action.target == "all":
			victim = find(state, viewer_uid)
			if victim.is_empty() or not victim.alive:
				var party := team(state, "party")
				victim = party[0] if not party.is_empty() else {}
		elif not targets.is_empty():
			victim = targets[0]
		var hits: int = action.get("hits", 1)
		var per := 0
		if victim.is_empty():
			per = int(round(stat(m, action_stat(action)) * action.power))
		else:
			per = int(round(expected_damage(m, victim, action_stat(action), action.power, 1.0)))
		value = str(per) if hits == 1 else "%dx%d" % [per, hits]
		var who := "every hero" if action.target == "all" else ("you" if victim.get("uid", -2) == viewer_uid else target_text)
		desc.append("Hits %s for %d damage%s." % [who, per, "" if hits == 1 else ", %d times" % hits])
	var eff_who := "itself" if action.target == "self" else ("every hero" if action.target == "all" else target_text)
	if targets.size() == 1 and targets[0].get("uid", -2) == viewer_uid and action.target != "self":
		eff_who = "you"
	for eff in action.get("effects", []):
		desc.append(applies_text(eff.type, effect_amount(eff, m, 1), eff.get("turns", 1), eff_who) + ".")
	for eff in action.get("self_effects", []):
		desc.append(applies_text(eff.type, effect_amount(eff, m, 1), eff.get("turns", 1), "itself") + ".")
	if action.has("summon"):
		desc.append("Calls a %s into the fight." % Data.MONSTERS[action.summon].name)
	if not desc.is_empty():
		lines.append(" ".join(desc))
	return {"kind": kind, "value": value, "text": "\n".join(lines)}
