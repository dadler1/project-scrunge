extends RefCounted
## Pure combat math, run only on the host (the describe_* helpers also run on clients).
## Mutates combatant dictionaries in `state` and appends UI events:
## {"type": "act"|"damage"|"heal"|"sp"|"log"|"down"|"revive"|"status"|"guard"|"pause"|"summon", ...}

const STATUS_ORDER := ["atk_up", "def_up", "shield", "evade", "weak", "vuln", "poison", "stun"]
const INTENT_NAMES := {"attack": "Attack", "multi": "Multi-hit attack", "aoe": "Attack all heroes",
	"debuff": "Debuff", "buff": "Buff", "summon": "Summon", "defend": "Defend"}


static func find(state: Dictionary, uid: int) -> Dictionary:
	for c in state.combatants:
		if c.uid == uid:
			return c
	return {}


static func team(state: Dictionary, team_name: String, alive_only := true) -> Array:
	return state.combatants.filter(func(c): return c.team == team_name and (c.alive or not alive_only))


static func stat(c: Dictionary, key: String) -> float:
	var v: float = c.get(key, 0)
	var st: Dictionary = c.get("status", {})
	if (key == "atk" or key == "mag") and st.has("atk_up"):
		v *= 1.0 + st.atk_up.amount
	if key == "def" and st.has("def_up"):
		v *= 1.0 + st.def_up.amount
	return v


## Damage before randomness: attacker stat x power x mult, Weakened/Vulnerable applied,
## minus half the defender's DEF (at least 1).
static func expected_damage(attacker: Dictionary, defender: Dictionary, stat_key: String, power: float, mult: float) -> float:
	var raw := stat(attacker, stat_key) * power * mult
	if attacker.get("status", {}).has("weak"):
		raw *= 1.0 - attacker.status.weak.amount
	var dmg := maxf(1.0, raw - stat(defender, "def") * 0.5)
	if defender.get("status", {}).has("vuln"):
		dmg *= 1.0 + defender.status.vuln.amount
	return dmg


static func calc_damage(attacker: Dictionary, defender: Dictionary, stat_key: String, power: float, mult: float) -> int:
	return int(round(maxf(1.0, expected_damage(attacker, defender, stat_key, power, mult) * randf_range(0.9, 1.1))))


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


static func effect_turns(eff: Dictionary, quality: int) -> int:
	var turns: int = eff.get("turns", 1)
	if quality == 2 and eff.type in ["atk_up", "def_up", "vuln", "poison", "weak"]:
		turns += 1
	return turns


static func effect_amount(eff: Dictionary, source: Dictionary, quality: int) -> float:
	var amount: float = eff.get("amount", 0.0)
	if eff.has("scale"):
		amount = maxf(1.0, round(amount * stat(source, eff.scale) * Data.OFFENSE_MULT[quality]))
	return amount


static func add_status(target: Dictionary, eff: Dictionary, source: Dictionary, quality: int, events: Array) -> void:
	if not target.alive:
		return
	target.status[eff.type] = {"turns": effect_turns(eff, quality), "amount": effect_amount(eff, source, quality)}
	events.append({"type": "status", "uid": target.uid, "status": eff.type})
	log_event(events, "%s is %s." % [target.name, Data.STATUSES.get(eff.type, {}).get("name", eff.type).to_lower()])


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
		if key == "shield" or key == "evade":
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
			events.append({"type": "act", "uid": actor.uid, "targets": [actor.uid], "fx": "sp"})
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
			events.append({"type": "act", "uid": actor.uid, "targets": [t.uid], "fx": "heal"})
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
			events.append({"type": "act", "uid": actor.uid, "targets": targets, "fx": a.get("fx", "slash")})
			var mult: float = Data.OFFENSE_MULT[q]
			var dealt := 0
			for tid in targets:
				var t := find(state, tid)
				for i in a.get("hits", 1):
					if not t.alive:
						break
					if i > 0:
						events.append({"type": "pause", "t": 0.14})
					var before: int = t.hp
					if a.has("power"):
						apply_damage(t, calc_damage(actor, t, a.stat, a.power, mult), events)
					if a.has("flat"):
						apply_damage(t, int(round(a.flat * mult)), events)
					dealt += before - t.hp
				if a.has("heal"):
					heal(t, int(round(t.max_hp * a.heal * mult)), events)
				if a.has("sp_restore"):
					restore_sp(t, int(round(t.max_sp * a.sp_restore * mult)), events)
				for eff in a.get("effects", []):
					if q >= eff.get("min_quality", 0):
						add_status(t, eff, actor, q, events)
			if a.has("lifesteal") and dealt > 0:
				heal(actor, int(round(dealt * a.lifesteal)), events)
			if a.has("sp_gain"):
				restore_sp(actor, a.sp_gain, events)
			for eff in a.get("self_effects", []):
				add_status(actor, eff, actor, q, events)
			return true
	return false


# ================================================================ monsters

## What a monster action looks like on its intent icon.
static func intent_kind(action: Dictionary) -> String:
	if action.has("summon"):
		return "summon"
	if action.target == "self":
		return "defend" if action.get("effects", []).any(func(e): return e.type == "shield") else "buff"
	if not action.has("power"):
		return "debuff"
	if action.target == "all":
		return "aoe"
	if action.get("hits", 1) > 1:
		return "multi"
	return "attack"


static func action_beats(action: Dictionary) -> Array:
	var hits: int = action.get("hits", 1)
	if action.has("beats"):
		return action.beats
	var out: Array = []
	for i in hits:
		out.append(1.0 + i * 0.3)
	return out


## Pick a monster's next action and its targets (shown to everyone as its intent).
static func roll_intent(state: Dictionary, monster: Dictionary) -> void:
	var md: Dictionary = Data.MONSTERS[monster.kind]
	var action: Dictionary
	if md.has("pattern"):
		var i: int = monster.get("pattern_i", 0)
		action = Data.monster_action(monster.kind, md.pattern[i % md.pattern.size()])
		monster.pattern_i = i + 1
	else:
		var room := team(state, "enemy").size() < Data.MAX_ENEMIES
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


## Targets of an intent that are still valid when the monster acts (re-picked if needed).
static func live_targets(state: Dictionary, action: Dictionary, intent: Dictionary) -> Array:
	if action.target == "all":
		return pick_targets(state, action)
	var alive: Array = intent.get("targets", []).filter(func(uid): return find(state, uid).get("alive", false))
	return alive if not alive.is_empty() else pick_targets(state, action)


## Resolve one monster attack against one hero, hit by hit, after their defense.
## results: QTE quality for each hit (0 Miss, 1 Good, 2 Perfect). defense "none" = braced.
static func resolve_enemy_attack(attacker: Dictionary, target: Dictionary, action: Dictionary,
		defense: String, results: Array, events: Array) -> int:
	if not target.alive:
		return 0
	if target.status.has("evade"):
		target.status.erase("evade")
		log_event(events, "%s vanishes in smoke and evades %s!" % [target.name, action.name])
		events.append({"type": "guard", "uid": target.uid, "text": "EVADE"})
		return 0
	var d: Dictionary = Data.DEFENSES.get(defense, {})
	var hits: int = action.get("hits", 1)
	var took := 0
	var counter_power := 0.0
	var perfects := 0
	var names: Array = []
	for i in hits:
		if not target.alive:
			break
		if i > 0:
			events.append({"type": "pause", "t": 0.16})
		var q: int = clampi(int(results[i]) if i < results.size() else 0, 0, 2)
		var base := calc_damage(attacker, target, "atk", action.get("power", 1.0), 1.0)
		var dmg := base
		var guard := ""
		match defense:
			"dodge":
				if i == 0:
					dmg = 0 if q > 0 else int(round(base * 1.25))
					guard = "DODGE" if q > 0 else ""
			"block":
				dmg = maxi(0, base - int(round(stat(target, "def") * d.reduce[q])))
				guard = "BLOCK" if q > 0 else ""
			"parry":
				dmg = int(round(base * d.mult[q]))
				guard = "PARRY" if q == 2 else ""
			"counter":
				dmg = int(round(base * d.mult[q]))
				counter_power += d.counter[q]
		if defense != "none" and not (defense == "dodge" and i > 0):
			names.append(Data.QUALITY_NAMES[q])
			if q == 2:
				perfects += 1
		if guard != "":
			events.append({"type": "guard", "uid": target.uid, "text": guard})
		if dmg > 0:
			var before: int = target.hp
			apply_damage(target, dmg, events)
			took += before - target.hp
	if d.is_empty():
		log_event(events, "%s braces for %s." % [target.name, action.name])
	else:
		log_event(events, "%s tries to %s: %s." % [target.name, d.name.to_lower(), ", ".join(names)])
	if took > 0:
		for eff in action.get("effects", []):
			add_status(target, eff, attacker, 1, events)
	if defense == "parry" and perfects == hits and target.alive:
		restore_sp(target, d.sp_on_perfect, events)
	if defense == "counter" and counter_power > 0.0 and target.alive and attacker.alive:
		var key := "atk" if target.atk >= target.mag else "mag"
		log_event(events, "%s counters!" % target.name)
		events.append({"type": "act", "uid": target.uid, "targets": [attacker.uid], "fx": "slash"})
		apply_damage(attacker, calc_damage(target, attacker, key, counter_power, 1.0), events)
	return perfects


# ================================================================ rewards

## Per-hero loot after a win. kind: normal | elite | boss.
## {"item": id or "", "cantrip": id or "", "gear": [ids], "evolve": {"skill", "options"}}
static func roll_rewards(h: Dictionary, kind: String) -> Dictionary:
	var d: Dictionary = Data.DROPS[kind]
	var r := {"item": "", "cantrip": "", "gear": [], "evolve": {}}
	if randf() < d.get("item", 0.0):
		r.item = Run.roll_item()
	if randf() < d.get("cantrip", 0.0):
		var pool: Array = Progress.cantrip_pool().filter(func(c): return not h.cantrips.has(c))
		if not pool.is_empty():
			r.cantrip = pool.pick_random()
	if d.has("gear"):
		var equipped: Array = h.equipment.values()
		var eq_pool: Array = Data.EQUIPMENT.keys().filter(func(e): return not equipped.has(e))
		eq_pool.shuffle()
		r.gear = eq_pool.slice(0, d.gear)
	if kind == "boss":
		var evolvable: Array = h.skills.filter(func(s): return Data.ability(s).has("evolves"))
		if not evolvable.is_empty():
			var skill: String = evolvable.pick_random()
			r.evolve = {"skill": skill, "options": Data.ability(skill).evolves}
	return r


# ================================================================ descriptions

static func pct(x: float) -> String:
	return "%d%%" % int(round(x * 100))


## Status effect in words, e.g. "Vulnerable (+30% damage taken) for 3 turns".
static func status_text(type: String, amount: float, turns: int) -> String:
	var s: Dictionary = Data.STATUSES.get(type, {"name": type, "desc": ""})
	var desc: String = s.desc.replace("{pct}", str(int(round(amount * 100)))).replace("{amt}", str(int(amount)))
	var t := ""
	if type not in ["shield", "evade"] and turns < 90:
		t = " for %d turn%s" % [turns, "" if turns == 1 else "s"]
	return "%s (%s)%s" % [s.name, desc.trim_suffix("."), t]


static func status_tooltip(type: String, st: Dictionary) -> String:
	return status_text(type, st.get("amount", 0.0), st.get("turns", 1))


## Full description of an ability with real numbers for this user (stats: atk, mag, max_hp, max_sp).
static func describe_ability(id: String, user: Dictionary) -> String:
	var a := Data.ability(id)
	if a.is_empty():
		return ""
	var lines: Array = []
	var who: String = {"enemy": "an enemy", "all_enemies": "every enemy", "ally": "an ally",
		"all_allies": "the whole party", "self": "yourself"}.get(a.target, "a target")
	if a.has("power"):
		var base: float = user.get(a.stat, 0) * a.power
		var hits: int = a.get("hits", 1)
		var amounts := "%d (Miss %d, Perfect %d)" % [round(base), round(base * 0.5), round(base * 1.5)]
		if hits > 1:
			lines.append("Hits %s %d times for %s each, minus half its DEF." % [who, hits, amounts])
		else:
			lines.append("Deals %s damage to %s, minus half its DEF." % [amounts, who])
	if a.has("flat"):
		lines.append("Deals %d damage to %s (Miss %d, Perfect %d). Ignores DEF." % [a.flat, who, round(a.flat * 0.5), round(a.flat * 1.5)])
	if a.has("heal"):
		var hp_txt := ""
		if a.target == "self" and user.has("max_hp"):
			hp_txt = " (~%d HP)" % round(user.max_hp * a.heal)
		lines.append("Heals %s for %s of max HP%s (Miss %s, Perfect %s)." % [who, pct(a.heal), hp_txt, pct(a.heal * 0.5), pct(a.heal * 1.5)])
	if a.has("sp_restore"):
		lines.append("Restores %s of max SP (Miss %s, Perfect %s)." % [pct(a.sp_restore), pct(a.sp_restore * 0.5), pct(a.sp_restore * 1.5)])
	if a.has("lifesteal"):
		lines.append("Heals you for %s of the damage dealt." % pct(a.lifesteal))
	if a.has("sp_gain"):
		lines.append("Restores %d SP to you." % a.sp_gain)
	for eff in a.get("effects", []):
		lines.append(_effect_line(eff, user, who))
	for eff in a.get("self_effects", []):
		lines.append(_effect_line(eff, user, "yourself"))
	var meta: Array = []
	if a.cost > 0:
		meta.append("Costs %d SP." % a.cost)
	match a.kind:
		"cantrip": meta.append("Once per combat.")
		"item": meta.append("Single use.")
	var qte: String = {"timing": "timing bar", "sequence": "arrow sequence", "mash": "button mash", "direction": "reaction arrow"}.get(a.qte, a.qte)
	meta.append("QTE: %s%s." % [qte, " (harder)" if a.get("qte_speed", 1.0) > 1.0 else ""])
	return " ".join(lines) + "\n" + " ".join(meta)


static func _effect_line(eff: Dictionary, user: Dictionary, who: String) -> String:
	var when: String = ["", "On Good or Perfect: ", "On Perfect: "][eff.get("min_quality", 0)]
	var amount: float = eff.get("amount", 0.0)
	var amount_txt := ""
	if eff.has("scale"):
		var base: float = amount * user.get(eff.scale, 0)
		amount = maxf(1.0, round(base))
		amount_txt = " (Miss %d, Perfect %d)" % [maxf(1.0, round(base * 0.5)), maxf(1.0, round(base * 1.5))]
	var text := status_text(eff.type, amount, eff.get("turns", 1))
	var bonus := ""
	if eff.type in ["atk_up", "def_up", "vuln", "poison", "weak"] and eff.get("min_quality", 0) < 2:
		bonus = ", +1 turn on Perfect"
	return "%s%s: %s%s%s." % [when, who.left(1).to_upper() + who.substr(1), text, amount_txt, bonus]


## What a monster will do next, for its intent tooltip: {"kind", "value", "text"}.
static func describe_intent(state: Dictionary, m: Dictionary) -> Dictionary:
	var intent: Dictionary = m.get("intent", {})
	if intent.is_empty():
		return {}
	var action := Data.monster_action(m.kind, intent.action)
	var kind := intent_kind(action)
	var lines: Array = ["%s - %s" % [action.name, INTENT_NAMES[kind]]]
	var value := ""
	var targets: Array = intent.get("targets", []).map(func(uid): return find(state, uid)).filter(func(c): return not c.is_empty())
	var names := ", ".join(targets.map(func(c): return c.name)) if action.target != "all" else "every hero"
	if action.has("power"):
		var hits: int = action.get("hits", 1)
		var per := []
		for t in (targets if action.target != "all" else team(state, "party")):
			per.append("%d to %s" % [round(expected_damage(m, t, "atk", action.power, 1.0)), t.name])
		var raw := int(round(stat(m, "atk") * action.power * (1.0 - m.status.get("weak", {}).get("amount", 0.0))))
		value = "%d" % raw if hits == 1 else "%dx%d" % [raw, hits]
		lines.append("%s %s: %d power per hit%s." % [
			"Hits" if hits == 1 else "Hits %d times," % hits, names, raw,
			"" if hits == 1 else " (%d total)" % (raw * hits)])
		lines.append("After DEF, about %s per hit." % ", ".join(per))
		var beats: Array = action_beats(action)
		lines.append("Rhythm: %d %snote%s%s." % [beats.size(), "big slow " if action.get("heavy", false) else "",
			"" if beats.size() == 1 else "s", " - Block shines" if hits > 1 else (" - Dodge shines" if action.get("heavy", false) else "")])
	for eff in action.get("effects", []):
		var amount := effect_amount(eff, m, 1)
		var on := "itself" if action.target == "self" else names
		var cond := " if the hit lands" if action.has("power") else ""
		lines.append("Applies %s to %s%s." % [status_text(eff.type, amount, eff.get("turns", 1)), on, cond])
	if action.has("summon"):
		lines.append("Calls a %s into the fight." % Data.MONSTERS[action.summon].name)
	return {"kind": kind, "value": value, "text": "\n".join(lines)}
