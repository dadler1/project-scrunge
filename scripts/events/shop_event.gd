extends "res://scripts/events/event_base.gd"
## Shop: spend each hero's own gold on equipment, items and cantrips (each piece sold once),
## or pay to cleanse a curse. Stock is shared by the whole party: first come, first served.

const Rules = preload("res://scripts/combat/combat_rules.gd")

var _buyer := -1  # local: which of my heroes is shopping


func host_build() -> Dictionary:
	var intro: Dictionary = Data.SHOP_INTROS.pick_random()
	var stock: Array = []
	var pools := {
		"equipment": Data.EQUIPMENT.keys(),
		"item": Data.REWARD_ITEMS.duplicate(),
		"cantrip": Data.REWARD_CANTRIPS.duplicate(),
	}
	for type in ["equipment", "item", "cantrip"]:
		var pool: Array = pools[type]
		pool.shuffle()
		for i in mini(Data.SHOP_STOCK[type], pool.size()):
			var p := int(round(Data.price(pool[i]) * randf_range(0.9, 1.1)))
			stock.append({"type": type, "id": pool[i], "price": p, "sold_to": ""})
	stock.append({"type": "cleanse", "id": "cleanse", "price": Data.SHOP_CLEANSE_PRICE, "sold_to": ""})
	return {"title": intro.name, "desc": intro.desc, "art": intro.art, "stock": stock, "log": []}


func _blocked(h: Dictionary, entry: Dictionary) -> String:
	if entry.type != "cleanse" and entry.sold_to != "":
		return "Sold to %s" % entry.sold_to
	if h.gold < entry.price:
		return "Not enough gold"
	match entry.type:
		"equipment":
			if h.equipment.values().has(entry.id):
				return "Already equipped"
		"cantrip":
			if h.cantrips.has(entry.id):
				return "Already known"
		"cleanse":
			if h.curses.is_empty():
				return "Not cursed"
	return ""


func host_choice(sender: int, p: Dictionary) -> bool:
	if p.get("action", "") != "buy":
		return false
	var h := Run.hero(int(p.get("hero", -1)))
	var idx := int(p.get("index", -1))
	if not may_act(sender, h) or idx < 0 or idx >= state.stock.size():
		return false
	var entry: Dictionary = state.stock[idx]
	if _blocked(h, entry) != "":
		return false
	h.gold -= entry.price
	var what := ""
	if entry.type == "cleanse":
		what = "a cleansing (%s lifted)" % Data.CURSES[Run.remove_curse(h.id)].name
	else:
		Run.apply_reward(h.id, {"type": entry.type, "id": entry.id})
		entry.sold_to = h.name
		what = _entry_name(entry)
	state.log.append("%s bought %s for %dg." % [h.name, what, entry.price])
	log_auto(state.log[-1])
	return true


func _entry_name(entry: Dictionary) -> String:
	match entry.type:
		"equipment": return Data.EQUIPMENT[entry.id].name
		"cleanse": return "Cleanse Curse"
	return Data.ability(entry.id).name


func _entry_text(entry: Dictionary) -> String:
	if entry.type == "cleanse":
		return "Cleanse Curse (service)\nRemove your oldest curse."
	return Rules.reward_text(entry)


func render() -> void:
	var mine := my_heroes()
	if mine.is_empty():
		add_text("Watching the others shop...")
		return
	if not mine.any(func(h): return h.id == _buyer):
		_buyer = mine[0].id
	var buyer := Run.hero(_buyer)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	body.add_child(top)
	top.add_child(Art.label("Buying for:", 9, Color("b0a8e0")))
	for h in mine:
		var b := make_button("%s (%dg)" % [h.name, h.gold], func():
			_buyer = h.id
			clear_body()
			render())
		b.toggle_mode = true
		b.button_pressed = h.id == _buyer
		top.add_child(b)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)
	for i in state.stock.size():
		var entry: Dictionary = state.stock[i]
		var why := _blocked(buyer, entry)
		var label := "%s\n%dg%s" % [_entry_text(entry), entry.price, ("  - " + why) if why != "" else ""]
		var b := make_button(label, send_choice.bind({"action": "buy", "hero": _buyer, "index": i}),
			why != "", Vector2(198, 38))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(b)
	var log_lines: Array = state.log.slice(maxi(0, state.log.size() - 2))
	add_text("\n".join(log_lines) if not log_lines.is_empty() else "Each hero spends their own gold.", 8, Color("b0a8e0"))


func autoplay() -> void:
	# Buy one random affordable thing per hero, then leave.
	for h in my_heroes():
		auto_once("buy_%d" % h.id, func():
			var hh := Run.hero(h.id)
			var options: Array = []
			for i in state.stock.size():
				if _blocked(hh, state.stock[i]) == "":
					options.append(i)
			if not options.is_empty():
				send_choice({"action": "buy", "hero": h.id, "index": options.pick_random()}), 0.4)
