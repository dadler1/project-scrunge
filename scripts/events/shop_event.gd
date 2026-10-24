extends "res://scripts/events/event_base.gd"
## Shop: spend each hero's own coins on equipment, items and cantrips (each piece sold once),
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
	return {"title": intro.name, "desc": intro.desc, "art": intro.art, "say": intro.get("say", ""), "voice": intro.get("voice", ""), "stock": stock, "log": []}


func _blocked(h: Dictionary, entry: Dictionary) -> String:
	if entry.type != "cleanse" and entry.sold_to != "":
		return "Sold to %s" % entry.sold_to
	if h.coins < entry.price:
		return "Not enough coins"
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
				what += " (forgot %s)" % Data.action(forget).name
	h.coins -= entry.price
	if entry.type != "cleanse":
		entry.sold_to = h.name
	state.log.append("%s bought %s for %s." % [h.name, what, Art.money(entry.price)])
	log_auto(state.log[-1])
	return true


func _entry_name(entry: Dictionary) -> String:
	match entry.type:
		"equipment": return Data.EQUIPMENT[entry.id].name
		"cleanse": return "Cleanse Curse"
	return Data.action(entry.id).name


func _entry_type(entry: Dictionary) -> String:
	match entry.type:
		"equipment": return Data.EQUIPMENT[entry.id].slot.capitalize()
		"item": return "Consumable"
		"cantrip": return "Cantrip"
	return "Service"


func _entry_icon(entry: Dictionary) -> Texture2D:
	match entry.type:
		"equipment", "item": return Art.item_icon(entry.id)
		"cantrip": return Art.action_icon(entry.id)
	return Art.icon("curse")


## The organized details of a piece of stock, shown on hover (RichTip markup). The listing shows
## the price; the tooltip ends with the item's value.
func _entry_tip(entry: Dictionary, buyer: Dictionary, user: Dictionary) -> String:
	match entry.type:
		"item":
			return Rules.action_tooltip(entry.id, user)
		"cantrip":
			return Rules.action_tooltip(entry.id, user) + "\n\nValue: %s" % Art.money(Data.price(entry.id))
		"equipment":
			var slot: String = Data.EQUIPMENT[entry.id].slot
			var cur: String = buyer.equipment.get(slot, "")
			return Rules.gear_tooltip(entry.id) + "\n~" + ("Replaces your %s." % Data.EQUIPMENT[cur].name if cur != "" else "Fills your empty %s slot." % slot)
	return "Cleanse Curse\tService\n~Removes your oldest curse."


func render() -> void:
	var mine := my_heroes()
	if mine.is_empty():
		add_text("Watching the others shop...")
		return
	if not mine.any(func(h): return h.id == _buyer):
		_buyer = mine[0].id
	var buyer := Run.hero(_buyer)
	show_hero(_buyer)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	body.add_child(top)
	top.add_child(Art.label("Buying for:", 9, Color("b0a8e0")))
	for h in mine:
		var b := make_button("%s (%s)" % [h.name, Art.words(Art.money(h.coins))], func():
			_buyer = h.id
			_replacing = -1
			clear_body()
			render(), false, Vector2(110, 20))
		b.toggle_mode = true
		b.button_pressed = h.id == _buyer
		top.add_child(b)
	var sell := make_button("Sell from your Bag", _open_inventory)
	sell.icon = Art.icon("bag")
	sell.tooltip_text = "Open the Bag: select an item and press Sell. The merchant pays %d%% of the price." % int(Data.SELL_RATIO * 100)
	top.add_child(sell)
	if _replacing >= 0:
		var entry: Dictionary = state.stock[_replacing]
		add_text("%s already knows %d cantrips. Forget one to learn %s:" % [buyer.name, Data.MAX_CANTRIPS, Data.action(entry.id).name], 9, Color("7fd8e8"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		body.add_child(row)
		for old in buyer.cantrips:
			row.add_child(make_button("Forget %s" % Data.action(old).name, func():
				var i := _replacing
				_replacing = -1
				send_choice({"action": "buy", "hero": _buyer, "index": i, "replace": old}), false, Vector2(140, 20)))
		row.add_child(make_button("Cancel", func():
			_replacing = -1
			clear_body()
			render(), false, Vector2(80, 20)))
		return
	# Few offers, all on screen at once (no scrolling): each is an icon tile (click to buy) with its
	# name, type and price beside it; the full details are its tooltip.
	(body.get_parent() as ScrollContainer).vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	var user := Run.stats(buyer)
	user.max_hp = user.hp
	user.max_mana = user.mana
	for i in state.stock.size():
		var entry: Dictionary = state.stock[i]
		var why := _blocked(buyer, entry)
		var details := _entry_tip(entry, buyer, user) + ("\n~" + why if why != "" else "")
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.custom_minimum_size = Vector2(196, 0)
		RichTip.attach(cell, details)
		var b := RichTip.tile(_entry_icon(entry), "", details, Vector2(40, 42))
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		b.disabled = why != ""
		b.pressed.connect(_buy.bind(i))
		cell.add_child(b)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_l := Art.label(_entry_name(entry), 9, Color("f1c40f") if why == "" else Color("8a80c0"))
		words.add_child(name_l)
		words.add_child(Art.label(_entry_type(entry), 7, Color("b0a8e0")))
		words.add_child(Art.rich_label(Art.money(entry.price), 9, Color("f1c40f") if why == "" else Color("8a80c0")))
		if why != "":
			words.add_child(Art.rich_label(why, 7, Color("8a80c0")))
		for l in words.get_children():
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(words)
		grid.add_child(cell)
	var log_lines: Array = state.log.slice(maxi(0, state.log.size() - 2))
	add_text("\n".join(log_lines) if not log_lines.is_empty() else "Each hero spends their own coins. Click an icon to buy it.", 8, Color("b0a8e0"))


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
