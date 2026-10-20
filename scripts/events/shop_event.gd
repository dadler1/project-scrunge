extends "res://scripts/events/event_base.gd"
## Shop: spend each hero's own gold on equipment, items and cantrips (each piece sold once),
## or pay to cleanse a curse. Stock is shared by the whole party: first come, first served.
## A hero already holding the maximum number of cantrips must forget one to learn another.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")

var _buyer := -1     # local: which of my heroes is shopping
var _replacing := -1 # local: stock index waiting for "which cantrip to forget?"


func host_build() -> Dictionary:
	var intro: Dictionary = Data.SHOP_INTROS.pick_random()
	var stock: Array = []
	var pools := {
		"equipment": Data.LOOT_GEAR.duplicate(),
		"item": Data.ITEMS.duplicate(),
		"cantrip": Progress.cantrip_pool(),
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
	if entry.type == "item" and not h.bag.has(""):
		return "Bag full"
	if entry.type == "equipment" and not h.bag.has("") and h.equipment.get(Data.EQUIPMENT[entry.id].slot, "") != "":
		return "Bag full"
	match entry.type:
		"equipment":
			if h.equipment.values().has(entry.id) or h.bag.has(entry.id):
				return "Already owned"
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
	var what := _entry_name(entry)
	match entry.type:
		"cleanse":
			what = "a cleansing (%s lifted)" % Data.CURSES[Run.remove_curse(h.id)].name
		"equipment":
			what += " (%s)" % Run.add_gear(h.id, entry.id)
		"item":
			Run.give_item(h, entry.id)
		"cantrip":
			var forget: String = p.get("replace", "")
			if not Run.add_cantrip(h.id, entry.id, forget):
				return false
			if forget != "":
				what += " (forgot %s)" % Data.ability(forget).name
	h.gold -= entry.price
	if entry.type != "cleanse":
		entry.sold_to = h.name
	state.log.append("%s bought %s for %dg." % [h.name, what, entry.price])
	log_auto(state.log[-1])
	return true


func _entry_name(entry: Dictionary) -> String:
	match entry.type:
		"equipment": return Data.EQUIPMENT[entry.id].name
		"cleanse": return "Cleanse Curse"
	return Data.ability(entry.id).name


func _entry_text(entry: Dictionary, user: Dictionary) -> String:
	if entry.type in ["item", "cantrip"]:
		# First sentence of the generated description: the real numbers.
		var effect: String = Rules.describe_ability(entry.id, user).get_slice("\n", 0).get_slice(". ", 0).trim_suffix(".")
		var kind: String = "%s item" % Data.ITEM_RARITY.get(entry.id, "common") if entry.type == "item" else "cantrip"
		return "%s (%s)\n%s." % [Data.ability(entry.id).name, kind, effect]
	match entry.type:
		"cleanse":
			return "Cleanse Curse (service)\nRemove your oldest curse."
		"equipment":
			var e: Dictionary = Data.EQUIPMENT[entry.id]
			return "%s (%s)\n%s" % [e.name, e.slot, Data.equip_desc(entry.id)]
		"item":
			return "%s (%s item)\n%s" % [Data.ability(entry.id).name, Data.ITEM_RARITY.get(entry.id, "common"), Data.ability(entry.id).desc]
	return "%s (cantrip)\n%s" % [Data.ability(entry.id).name, Data.ability(entry.id).desc]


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
			_replacing = -1
			clear_body()
			render())
		b.toggle_mode = true
		b.button_pressed = h.id == _buyer
		b.icon = Art.icon("gold")
		top.add_child(b)
	var sell := make_button("Sell from your Bag", _open_inventory)
	sell.icon = Art.icon("bag")
	sell.tooltip_text = "Open the Bag: select an item and press Sell. The merchant pays %d%% of the price." % int(Data.SELL_RATIO * 100)
	top.add_child(sell)
	if _replacing >= 0:
		var entry: Dictionary = state.stock[_replacing]
		add_text("%s already knows %d cantrips. Forget one to learn %s:" % [buyer.name, Data.MAX_CANTRIPS, Data.ability(entry.id).name], 9, Color("7fd8e8"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		body.add_child(row)
		for old in buyer.cantrips:
			row.add_child(make_button("Forget %s" % Data.ability(old).name, func():
				var i := _replacing
				_replacing = -1
				send_choice({"action": "buy", "hero": _buyer, "index": i, "replace": old}), false, Vector2(140, 20)))
		row.add_child(make_button("Cancel", func():
			_replacing = -1
			clear_body()
			render(), false, Vector2(80, 20)))
		return
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)
	var user := Run.stats(buyer)
	user.max_hp = user.hp
	user.max_sp = user.sp
	for i in state.stock.size():
		var entry: Dictionary = state.stock[i]
		var why := _blocked(buyer, entry)
		var label := "%s\n%dg%s" % [_entry_text(entry, user), entry.price, ("  - " + why) if why != "" else ""]
		var b := make_button(label, _buy.bind(i), why != "", Vector2(198, 46))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD
		b.add_theme_font_size_override("font_size", 7)
		if entry.type in ["item", "cantrip"]:
			RichTip.attach(b, Rules.ability_tooltip(entry.id, user))
		elif entry.type == "equipment":
			var slot: String = Data.EQUIPMENT[entry.id].slot
			var cur: String = buyer.equipment.get(slot, "")
			RichTip.attach(b, Rules.gear_tooltip(entry.id) + "\n~" + ("Replaces your %s." % Data.EQUIPMENT[cur].name if cur != "" else "Fills your empty %s slot." % slot))
		grid.add_child(b)
	var log_lines: Array = state.log.slice(maxi(0, state.log.size() - 2))
	add_text("\n".join(log_lines) if not log_lines.is_empty() else "Each hero spends their own gold. Hover an item for exact numbers.", 8, Color("b0a8e0"))


func _buy(i: int) -> void:
	var entry: Dictionary = state.stock[i]
	if entry.type == "cantrip" and Run.hero(_buyer).cantrips.size() >= Data.MAX_CANTRIPS:
		_replacing = i
		clear_body()
		render()
		return
	send_choice({"action": "buy", "hero": _buyer, "index": i})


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
				var i: int = options.pick_random()
				var forget := ""
				if state.stock[i].type == "cantrip" and hh.cantrips.size() >= Data.MAX_CANTRIPS:
					forget = hh.cantrips.pick_random()
				send_choice({"action": "buy", "hero": h.id, "index": i, "replace": forget}), 0.4)
