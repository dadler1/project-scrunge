extends RefCounted
## Pure combat math, run only on the host. Mutates combatant dictionaries in `state`
## and appends UI events: {"type": "damage"|"heal"|"sp"|"log"|"down"|"revive", ...}

const STATUS_TAGS := {
	"atk_up": "ATK+", "def_up": "DEF+", "vuln": "VULN", "poison": "PSN",
	"stun": "STUN", "shield": "SHLD", "evade": "EVADE",
}


static func find(state: Dictionary, uid: int) -> Dictionary:
	for c in state.combatants:
		if c.uid == uid:
			return c
	return {}


static func team(state: Dictionary, team_name: String, alive_only := true) -> Array:
	return state.combatants.filter(func(c): return c.team == team_name and (c.alive or not alive_only))


static func stat(c: Dictionary, key: String) -> float:
	var v: float = c.get(key, 0)
	if (key == "atk" or key == "mag") and c.status.has("atk_up"):
		v *= 1.0 + c.status.atk_up.amount
	if key == "def" and c.status.has("def_up"):
		v *= 1.0 + c.status.def_up.amount
	return v


static func calc_damage(attacker: Dictionary, defender: Dictionary, stat_key: String, power: float, mult: float) -> int:
	var raw := stat(attacker, stat_key) * power * mult * randf_range(0.9, 1.1)
	var dmg := maxf(1.0, raw - stat(defender, "def") * 0.5)
	if defender.status.has("vuln"):
		dmg *= 1.0 + defender.status.vuln.amount
	return int(round(dmg))


static func log_event(events: Array, text: String) -> void:
	events.append({"type": "log", "text": text})


static func apply_damage(target: Dictionary, amount: int, events: Array) -> void:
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
		target.status = {}
		events.append({"type": "down", "uid": target.uid})
		log_event(events, "%s falls!" % target.name)


static func heal(target: Dictionary, amount: int, events: Array) -> void:
	if not target.alive:
		return
	var before: int = target.hp
	target.hp = mini(target.max_hp, target.hp + amount)
	events.append({"type": "heal", "uid": target.uid, "amount": target.hp - before})


static func restore_sp(target: Dictionary, amount: int, events: Array) -> void:
	if not target.has("max_sp"):
		return
	var before: int = target.sp
	target.sp = mini(target.max_sp, target.sp + amount)
	events.append({"type": "sp", "uid": target.uid, "amount": target.sp - before})


static func add_status(target: Dictionary, eff: Dictionary, source: Dictionary, quality: int, events: Array) -> void:
	if not target.alive:
		return
	var turns: int = eff.get("turns", 1)
	if quality == 2 and eff.type in ["atk_up", "def_up", "vuln", "poison"]:
		turns += 1
	var amount: float = eff.get("amount", 0.0)
	if eff.has("scale"):
		amount = maxf(1.0, round(amount * stat(source, eff.scale) * Data.OFFENSE_MULT[quality]))
	target.status[eff.type] = {"turns": turns, "amount": amount}
	events.append({"type": "status", "uid": target.uid, "status": eff.type})
	log_event(events, "%s: %s" % [target.name, STATUS_TAGS.get(eff.type, eff.type)])


## Start of a combatant's own turn. Returns false if they lose the turn (stunned or died).
static func tick_turn_start(c: Dictionary, events: Array) -> bool:
	var can_act := true
	if c.status.has("poison"):
		log_event(events, "%s takes poison damage." % c.name)
		apply_damage(c, int(c.status.poison.amount), events)
		if not c.alive:
			return false
	if c.status.has("stun"):
		log_event(events, "%s is stunned!" % c.name)
		can_act = false
	for key in c.status.keys():
		if key == "shield":
			continue
		c.status[key].turns -= 1
		if c.status[key].turns <= 0:
			c.status.erase(key)
	return can_act


## Which combatants an ability may target (by uid). Used by both host validation and UI.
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


static func can_use(actor: Dictionary, ability_id: String) -> bool:
	var a := Data.ability(ability_id)
	if a.is_empty() or actor.sp < a.cost:
		return false
	match a.kind:
		"skill": return actor.skills.has(ability_id)
		"cantrip": return actor.cantrips.has(ability_id) and not actor.cantrips_used.has(ability_id)
		"item": return actor.items.has(ability_id)
	return false


## payload: {"uid", "action": ability|meditate|revive, "ability", "target", "quality"}
static func resolve_player_action(state: Dictionary, actor: Dictionary, p: Dictionary, events: Array) -> bool:
	var q := clampi(int(p.get("quality", 0)), 0, 2)
	var qname: String = Data.QUALITY_NAMES[q]
	match p.get("action", ""):
		"meditate":
			log_event(events, "%s meditates (%s)." % [actor.name, qname])
			restore_sp(actor, int(round(actor.max_sp * Data.MEDITATE_SP[q])), events)
			return true
		"revive":
			var t := find(state, int(p.get("target", -1)))
			if t.is_empty() or t.team != actor.team or t.alive or t.revived:
				return false
			if q == 0:
				log_event(events, "%s fumbles reviving %s!" % [actor.name, t.name])
				return true
			t.alive = true
			t.revived = true
			t.hp = 1
			events.append({"type": "revive", "uid": t.uid})
			log_event(events, "%s revives %s with 1 HP!" % [actor.name, t.name])
			return true
		"ability":
			var id: String = p.get("ability", "")
			if not can_use(actor, id):
				return false
			var a := Data.ability(id)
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
			actor.sp -= a.cost
			if a.kind == "cantrip":
				actor.cantrips_used.append(id)
			elif a.kind == "item":
				actor.items.erase(id)
			log_event(events, "%s uses %s (%s)." % [actor.name, a.name, qname])
			var mult: float = Data.OFFENSE_MULT[q]
			for tid in targets:
				var t := find(state, tid)
				if a.has("power"):
					apply_damage(t, calc_damage(actor, t, a.stat, a.power, mult), events)
				if a.has("flat"):
					apply_damage(t, int(round(a.flat * mult)), events)
				if a.has("heal"):
					heal(t, int(round(t.max_hp * a.heal * mult)), events)
				if a.has("sp_restore"):
					restore_sp(t, int(round(t.max_sp * a.sp_restore * mult)), events)
				for eff in a.get("effects", []):
					if q >= eff.get("min_quality", 0):
						add_status(t, eff, actor, q, events)
			return true
	return false


## Bosses: the action their fixed pattern will use next.
static func peek_pattern_action(monster: Dictionary) -> Dictionary:
	var md: Dictionary = Data.MONSTERS[monster.kind]
	var id: String = md.pattern[monster.pattern_i % md.pattern.size()]
	for a in md.actions:
		if a.id == id:
			return a
	return md.actions[0]


static func pick_enemy_action(monster: Dictionary) -> Dictionary:
	if monster.has("pattern_i"):
		var a := peek_pattern_action(monster)
		monster.pattern_i += 1
		monster.next = peek_pattern_action(monster).name
		return a
	# Skip self-buffs that are already active.
	var actions: Array = Data.MONSTERS[monster.kind].actions.filter(func(a):
		return a.target != "self" or a.get("effects", []).any(func(e): return not monster.status.has(e.type)))
	var total := 0
	for a in actions:
		total += a.weight
	var roll := randi() % total
	for a in actions:
		roll -= a.weight
		if roll < 0:
			return a
	return actions[0]


static func pick_enemy_targets(state: Dictionary, action: Dictionary) -> Array:
	var party := team(state, "party")
	if party.is_empty():
		return []
	if action.target == "all":
		return party.map(func(c): return c.uid)
	# Mostly random, sometimes go for the weakest hero.
	if randf() < 0.3:
		party.sort_custom(func(a, b): return a.hp < b.hp)
		return [party[0].uid]
	return [party.pick_random().uid]


## Resolve one monster attack against one hero after their defensive reaction.
static func resolve_enemy_hit(attacker: Dictionary, target: Dictionary, action: Dictionary,
		defense: String, q: int, events: Array) -> void:
	if not target.alive:
		return
	if target.status.has("evade"):
		target.status.erase("evade")
		log_event(events, "%s vanishes in smoke and evades %s!" % [target.name, action.name])
		events.append({"type": "evade", "uid": target.uid})
		return
	var base := calc_damage(attacker, target, "atk", action.get("power", 1.0), 1.0)
	var d: Dictionary = Data.DEFENSES.get(defense, {})
	var dmg := base
	if d.is_empty():
		log_event(events, "%s braces for %s." % [target.name, action.name])
	else:
		dmg = int(round(base * d.mult[q]))
		log_event(events, "%s tries to %s: %s!" % [target.name, d.name.to_lower(), Data.QUALITY_NAMES[q]])
	if dmg > 0:
		apply_damage(target, dmg, events)
		for eff in action.get("effects", []):
			add_status(target, eff, attacker, 1, events)
	else:
		events.append({"type": "evade", "uid": target.uid})
	if defense == "parry" and q == 2:
		restore_sp(target, d.sp_on_perfect, events)
	if defense == "counter" and q > 0 and target.alive and attacker.alive:
		var power: float = d.counter[q]
		var key := "atk" if target.atk >= target.mag else "mag"
		log_event(events, "%s counters!" % target.name)
		apply_damage(attacker, calc_damage(target, attacker, key, power, 1.0), events)


static func roll_rewards(hero: Dictionary, elite: bool) -> Array:
	var opts: Array = []
	var equipped: Array = hero.equipment.values()
	var eq_pool := Data.EQUIPMENT.keys().filter(func(e): return not equipped.has(e))
	eq_pool.shuffle()
	var eq_count := 2 if elite else 1
	for i in mini(eq_count, eq_pool.size()):
		opts.append({"type": "equipment", "id": eq_pool[i]})
	opts.append({"type": "item", "id": Data.REWARD_ITEMS.pick_random()})
	var c_pool := Data.REWARD_CANTRIPS.filter(func(c): return not hero.cantrips.has(c))
	if not c_pool.is_empty():
		opts.append({"type": "cantrip", "id": c_pool.pick_random()})
	else:
		opts.append({"type": "item", "id": Data.REWARD_ITEMS.pick_random()})
	return opts


static func reward_text(r: Dictionary) -> String:
	match r.type:
		"equipment":
			var e: Dictionary = Data.EQUIPMENT[r.id]
			return "%s (%s)\n%s" % [e.name, e.slot, e.desc]
		"item", "cantrip":
			var a := Data.ability(r.id)
			return "%s (%s)\n%s" % [a.name, r.type, a.desc]
	return "?"
