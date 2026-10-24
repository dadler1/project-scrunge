extends "res://scripts/events/event_base.gd"
## [b]shop_event.gd[/b]: Shop: a bartering stall, seen first-person over the merchant's counter
## (Data.SHOP_INTROS: the hooded merchant's blanket, the goblin's minecart, the ratfolk's crates).
## The merchant brings out offers one at a time (Data.SHOP_OFFERS, then cleansing if anyone is
## cursed, then a special offer if he likes you enough). Players put items from their bag and coins
## from their three stacks on the table (click again to take them back) and make an offer: at or
## over his hidden price he sells, under it he says how much more he wants (pay it with one click).
## Coins count at face value, items at Data.TRADE_VALUE of their price: double for the kind of thing
## he secretly loves this visit, almost nothing for what he hates. Hovering an item shows his
## reaction. Haggling may knock the price down, or annoy him and raise every price. His hidden mood
## (loved goods, generous deals, big bundles up; hated goods, insults, failed haggles down) decides
## the special offer. In co-op everyone shares the table: whoever makes the offer gets the item.
##
## [b]Relationships:[/b] extends res://scripts/events/event_base.gd; a room (extends event_base.gd)
## behind Shop doors; uses full_stage for its counter, SpeechText for the merchant and Run to hand
## over goods; data in Data.SHOP_*, TRADE_* and HAGGLE; holds the inner classes _Stall, _CoinStack
## and _Emote.[br]
## [b]Functions:[/b] host_build, _roll_offers, _offer, _say_line, ask, _taste, _entry_value,
## _table_value, _free_coins, _current, _blocked, host_choice, _deal, _next_offer, can_continue,
## _name, _kind_name, _icon, _tip, render, _build_stall, _show_line, _show_offer, _show_table,
## _show_bag, _show_coins, _show_buttons, _react, _outlined, autoplay.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")

# Stage layout (inside the room panel, 624 x 248).
const MERCHANT_RECT := Rect2(256, 18, 112, 112)
const COUNTER_BACK := 118.0   # the counter's far edge (the merchant stands behind it)...
const COUNTER_FRONT := 196.0  # ...and its near edge; your things lie in front of it
const OFFER_POS := Vector2(294, 121)
const TABLE_Y := 168.0
const BAG_Y := 202.0
const BUTTONS_Y := 224.0
const STACKS_X := 452.0
const COIN_COLORS := {"gold": Color("f1c40f"), "silver": Color("c8d0dc"), "copper": Color("e08a4a")}

var _merchant: TextureRect
var _dyn: Control           # everything that changes with the state, rebuilt on each render
var _speech: Control
var _line_seen := -1
var _forgetting := false    # local: picking a cantrip to forget before buying one
var _replace := ""          # local: the cantrip to forget when this offer goes through
var _reacted := ""          # local: the item the merchant last reacted to


# ================================================================ host

## [b]host_build[/b]() -> Dictionary[br]
## Host: picks the merchant, his secret love and hate, and the visit's offers, and has him greet
## you.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: the room's first state
func host_build() -> Dictionary:
	var intro: Dictionary = Data.SHOP_INTROS.pick_random()
	var tastes: Array = Data.TRADE_CATEGORIES.keys()
	tastes.shuffle()
	var s := {"title": intro.name, "desc": intro.desc, "art": intro.art, "stand": intro.stand, "voice": intro.voice,
		"react_love": intro.love, "react_hate": intro.hate, "love": tastes[0], "hate": tastes[1],
		"mood": 0, "annoyed": 0, "offers": _roll_offers(), "current": 0, "table": [], "counter": 0, "passes": {},
		"extras": [], "done": false, "line": "", "line_n": 0, "log": []}
	_say_line(s, "", intro.say)
	return s


## [b]_roll_offers[/b]() -> Array[br]
## The visit's offers: Data.SHOP_OFFERS different things from gear, consumables and cantrips.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Array: the offers ({"kind", "id", "price", "pushes"})
func _roll_offers() -> Array:
	var pool: Array = []
	for id in Data.LOOT_GEAR:
		pool.append(["gear", id])
	for id in Data.ITEMS:
		pool.append(["item", id])
	for id in Progress.cantrip_pool():
		pool.append(["cantrip", id])
	pool.shuffle()
	var out: Array = []
	for o in pool.slice(0, Data.SHOP_OFFERS):
		out.append(_offer(o[0], o[1], 1.0))
	return out


## [b]_offer[/b](kind: String, id: String, mult: float) -> Dictionary[br]
## An offer with its price (spread a little either way).[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): gear, item, cantrip or cleanse[br]
## - [param id] (String): what's offered[br]
## - [param mult] (float): a price multiplier (the special offer's discount)[br]
## [b]Outputs:[/b] Dictionary: {"kind", "id", "price", "pushes"}
func _offer(kind: String, id: String, mult: float) -> Dictionary:
	var spread := randf_range(1.0 - Data.SHOP_PRICE_SPREAD, 1.0 + Data.SHOP_PRICE_SPREAD)
	var base := Data.SHOP_CLEANSE_PRICE if kind == "cleanse" else Data.price(id)
	return {"kind": kind, "id": id, "price": maxi(1, int(round(base * spread * mult))), "pushes": 0}


## [b]_say_line[/b](s: Dictionary, kind: String, text: String, money: int) -> void[br]
## The merchant says a random line of a kind (Data.SHOP_LINES), or the given text; %s = money.[br]
## [b]Inputs:[/b][br]
## - [param s] (Dictionary): the state to put the line in[br]
## - [param kind] (String): a Data.SHOP_LINES key ("" when text is given)[br]
## - [param text] (String) (optional, default ""): the exact line, or "" for a random one of the
##   kind[br]
## - [param money] (int) (optional, default 0): the amount for a %s in the line[br]
## [b]Outputs:[/b] none.
func _say_line(s: Dictionary, kind: String, text := "", money := 0) -> void:
	if text == "":
		text = Data.SHOP_LINES[kind].pick_random()
		if text.contains("%s"):
			text = text % Art.words(Art.money(money))
	s.line = text
	s.line_n += 1


## [b]ask[/b](o: Dictionary) -> int[br]
## What he wants for an offer right now (his annoyance raises every price).[br]
## [b]Inputs:[/b][br]
## - [param o] (Dictionary): the offer[br]
## [b]Outputs:[/b] int: his price, in copper
func ask(o: Dictionary) -> int:
	return int(round(o.price * pow(1.0 + Data.HAGGLE.annoyed, state.annoyed)))


## [b]_taste[/b](id: String) -> float[br]
## Taste multiplier for an item on the table this visit: loved, hated or neither.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] float: 2.0 if he loves it, 0.2 if he hates it, 1.0 otherwise
func _taste(id: String) -> float:
	var cats := Data.trade_categories(id)
	if cats.has(state.love):
		return Data.TASTE_MULT.love
	if cats.has(state.hate):
		return Data.TASTE_MULT.hate
	return 1.0


## [b]_entry_value[/b](e: Dictionary) -> int[br]
## What one thing on the table is worth to him.[br]
## [b]Inputs:[/b][br]
## - [param e] (Dictionary): a table entry (a coin, a lump of coins or an item)[br]
## [b]Outputs:[/b] int: its worth in copper
func _entry_value(e: Dictionary) -> int:
	if e.has("coin"):
		return Data.COIN_VALUES[e.coin]
	if e.has("lump"):
		return e.lump
	return int(round(Data.trade_value(e.item) * _taste(e.item)))


## [b]_table_value[/b]() -> int[br]
## What everything on the table is worth to him.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] int: the total, in copper
func _table_value() -> int:
	var total := 0
	for e in state.table:
		total += _entry_value(e)
	return total


## [b]_free_coins[/b](h: Dictionary) -> int[br]
## A hero's money not already on the table.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] int: copper they still have off the table
func _free_coins(h: Dictionary) -> int:
	var left: int = h.coins
	for e in state.table:
		if e.hero == h.id and not e.has("item"):
			left -= _entry_value(e)
	return left


## [b]_current[/b]() -> Dictionary[br]
## The offer he's showing now.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: the offer, or {} when he's done
func _current() -> Dictionary:
	return state.offers[state.current] if not state.done and state.current < state.offers.size() else {}


## [b]_blocked[/b](h: Dictionary, o: Dictionary) -> String[br]
## Why this hero can't take the current offer ("" when they can).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero who would buy it[br]
## - [param o] (Dictionary): the offer[br]
## [b]Outputs:[/b] String: the reason, or "" when they can
func _blocked(h: Dictionary, o: Dictionary) -> String:
	if o.is_empty():
		return "Nothing on offer"
	var freed: int = state.table.filter(func(e): return e.hero == h.id and e.has("item")).size()
	var room: int = h.bag.count("") + freed
	match o.kind:
		"item":
			if room <= 0:
				return "Bag full"
		"gear":
			if h.equipment.values().has(o.id) or h.bag.has(o.id):
				return "Already owned"
			if room <= 0 and h.equipment.get(Data.EQUIPMENT[o.id].slot, "") != "":
				return "Bag full"
		"cantrip":
			if h.cantrips.has(o.id):
				return "Already known"
		"cleanse":
			if h.curses.is_empty():
				return "Not cursed"
	return ""


## [b]host_choice[/b](sender: int, p: Dictionary) -> bool[br]
## Host: a player puts something on the table, takes it back, offers, pays the counter, haggles or
## passes.[br]
## [b]Inputs:[/b][br]
## - [param sender] (int): the peer id of the player who sent the choice[br]
## - [param p] (Dictionary): the choice ({"action", ...})[br]
## [b]Outputs:[/b] bool: true if the state changed
func host_choice(sender: int, p: Dictionary) -> bool:
	var action: String = p.get("action", "")
	if state.done and action != "":
		return false
	var h := Run.hero(int(p.get("hero", -1)))
	match action:
		"put":
			if not may_act(sender, h):
				return false
			if p.has("coin"):
				var coin: String = p.coin
				if not Data.COIN_VALUES.has(coin) or _free_coins(h) < Data.COIN_VALUES[coin]:
					return false
				state.table.append({"hero": h.id, "coin": coin})
			else:
				var i := int(p.get("bag", -1))
				if i < 0 or i >= h.bag.size() or h.bag[i] == "":
					return false
				if state.table.any(func(e): return e.hero == h.id and e.get("bag", -1) == i):
					return false
				state.table.append({"hero": h.id, "item": h.bag[i], "bag": i})
			state.counter = 0
		"take":
			var i := int(p.get("index", -1))
			if i < 0 or i >= state.table.size() or not may_act(sender, Run.hero(state.table[i].hero)):
				return false
			state.table.remove_at(i)
			state.counter = 0
		"offer":
			var o := _current()
			if not may_act(sender, h) or _blocked(h, o) != "":
				return false
			var want := ask(o)
			var value := _table_value()
			if value >= want:
				_deal(h, p.get("replace", ""), value, want)
			else:
				state.counter = want - value
				if value < want * Data.SHOP_INSULT and value > 0:
					state.mood -= 1
					_say_line(state, "insult")
				else:
					_say_line(state, "counter", "", state.counter)
		"accept":
			var o := _current()
			if not may_act(sender, h) or state.counter <= 0 or _free_coins(h) < state.counter or _blocked(h, o) != "":
				return false
			state.table.append({"hero": h.id, "lump": state.counter})
			_deal(h, p.get("replace", ""), _table_value(), ask(o))
		"haggle":
			var o := _current()
			if o.is_empty() or not may_act(sender, h):
				return false
			var chance: float = Data.HAGGLE.chance - Data.HAGGLE.per_push * o.pushes
			o.pushes += 1
			state.counter = 0
			if randf() < chance:
				o.price = maxi(1, int(round(o.price * (1.0 - Data.HAGGLE.discount))))
				_say_line(state, "haggle_ok")
			else:
				state.annoyed += 1
				state.mood -= 1
				_say_line(state, "haggle_bad")
		"pass":
			if _current().is_empty():
				return false
			state.passes[str(sender)] = true
			for peer in Net.connected_peers():
				if not state.passes.has(str(peer)):
					return true  # wait for everyone to pass
			_say_line(state, "pass")
			_next_offer()
		_:
			return false
	return true


## [b]_deal[/b](buyer: Dictionary, replace: String, value: int, want: int) -> void[br]
## The offer goes through: everything on the table is spent, the buyer gets the goods, and the deal
## moves his mood (loved goods, a generous price, a big bundle up; hated goods down).[br]
## [b]Inputs:[/b][br]
## - [param buyer] (Dictionary): the hero who made the offer and gets the goods[br]
## - [param replace] (String): the cantrip they forget for a new one ("" for none)[br]
## - [param value] (int): what the table was worth[br]
## - [param want] (int): his price[br]
## [b]Outputs:[/b] none.
func _deal(buyer: Dictionary, replace: String, value: int, want: int) -> void:
	var o := _current()
	var heroes := {}
	var things := 0
	for e in state.table:
		var h := Run.hero(e.hero)
		heroes[e.hero] = true
		things += 1
		if e.has("item"):
			var i: int = e.bag if e.bag < h.bag.size() and h.bag[e.bag] == e.item else h.bag.find(e.item)
			if i >= 0:
				h.bag[i] = ""
			var t := _taste(e.item)
			if t > 1.0:
				state.mood += 1
			elif t < 1.0:
				state.mood -= 1
		else:
			h.coins -= _entry_value(e)
	if value >= want * Data.SHOP_GENEROUS:
		state.mood += 1
	if things >= Data.SHOP_BUNDLE or heroes.size() >= 2:
		state.mood += 1
	var what := _name(o)
	match o.kind:
		"gear":
			what += " (%s)" % Run.add_gear(buyer.id, o.id)
		"item":
			Run.give_item(buyer, o.id)
		"cantrip":
			Run.add_cantrip(buyer.id, o.id, replace)
		"cleanse":
			what = "a cleansing (%s lifted)" % Data.CURSES.get(Run.remove_curse(buyer.id), {}).get("name", "curse")
	state.log.append("%s traded for %s." % [buyer.name, what])
	log_auto(state.log[-1])
	_say_line(state, "deal")
	_next_offer()


## [b]_next_offer[/b]() -> void[br]
## On to the next offer: after the last one, cleansing (if anyone is cursed), then the special offer
## (if his mood is high enough), then he's done.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _next_offer() -> void:
	state.table = []
	state.counter = 0
	state.passes = {}
	state.current += 1
	if state.current < state.offers.size():
		if state.line_n > 0 and not state.line in Data.SHOP_LINES.deal and not state.line in Data.SHOP_LINES.pass:
			_say_line(state, "offer")
		return
	if not state.extras.has("cleanse") and Run.heroes.any(func(h): return not h.curses.is_empty()):
		state.extras.append("cleanse")
		state.offers.append(_offer("cleanse", "cleanse", 1.0))
		_say_line(state, "cleanse")
		return
	if not state.extras.has("special") and state.mood >= Data.SHOP_SPECIAL_MOOD:
		state.extras.append("special")
		var offered: Array = state.offers.map(func(o): return o.id)
		var pool: Array = Data.LOOT_GEAR.filter(func(g): return Data.KIT_POINTS.get(g, 0) >= Data.KIT_POWERFUL and not offered.has(g))
		var special := _offer("gear", pool.pick_random() if not pool.is_empty() else "giants_belt", Data.SHOP_SPECIAL_DISCOUNT)
		special.special = true
		state.offers.append(special)
		_say_line(state, "special")
		return
	state.done = true
	_say_line(state, "done")


## [b]can_continue[/b](_peer: int) -> bool[br]
## Whether this player may leave: always, except autoplay tests, which go through every offer
## first.[br]
## [b]Inputs:[/b][br]
## - [param _peer] (int): the player's peer id (unused)[br]
## [b]Outputs:[/b] bool: true when they may
func can_continue(_peer: int) -> bool:
	return state.get("done", false) or not Net.autoplay  # autoplay tests go through every offer


# ================================================================ shared helpers

## [b]_name[/b](o: Dictionary) -> String[br]
## An offer's name.[br]
## [b]Inputs:[/b][br]
## - [param o] (Dictionary): the offer[br]
## [b]Outputs:[/b] String: its name ("Cleanse Curse" for the service)
func _name(o: Dictionary) -> String:
	match o.get("kind", ""):
		"cleanse": return "Cleanse Curse"
		"gear": return Data.EQUIPMENT[o.id].name
	return Data.action(o.id).name if not o.is_empty() else ""


## [b]_kind_name[/b](o: Dictionary) -> String[br]
## What kind of thing an offer is.[br]
## [b]Inputs:[/b][br]
## - [param o] (Dictionary): the offer[br]
## [b]Outputs:[/b] String: the gear slot, "Consumable", "Cantrip" or "Service"
func _kind_name(o: Dictionary) -> String:
	match o.kind:
		"gear": return Data.EQUIPMENT[o.id].slot.capitalize()
		"item": return "Consumable"
		"cantrip": return "Cantrip"
	return "Service"


## [b]_icon[/b](kind: String, id: String) -> Texture2D[br]
## An offer's icon.[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): gear, item, cantrip or cleanse[br]
## - [param id] (String): what's offered[br]
## [b]Outputs:[/b] Texture2D: the icon
func _icon(kind: String, id: String) -> Texture2D:
	match kind:
		"cantrip": return Art.action_icon(id)
		"cleanse": return Art.icon("curse")
	return Art.item_icon(id)


## [b]_tip[/b](o: Dictionary, user: Dictionary) -> String[br]
## An offer's card.[br]
## [b]Inputs:[/b][br]
## - [param o] (Dictionary): the offer[br]
## - [param user] (Dictionary): the buyer's stats[br]
## [b]Outputs:[/b] String: the tooltip (RichTip markup)
func _tip(o: Dictionary, user: Dictionary) -> String:
	match o.kind:
		"gear": return Rules.gear_tooltip(o.id)
		"cleanse": return "Cleanse Curse\tService\n~Lifts the buyer's oldest curse."
	return Rules.action_tooltip(o.id, user)


# ================================================================ local view

## [b]render[/b]() -> void[br]
## Builds the stall the first time, then redraws everything that changes: his latest line, the
## offer, the table, your bag, your coin stacks and the buttons.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func render() -> void:
	var mine := my_heroes()
	var buyer: Dictionary = mine[0] if not mine.is_empty() else {}
	if not buyer.is_empty():
		show_hero(buyer.id)
	if _dyn == null:
		_build_stall()
	for c in _dyn.get_children():
		_dyn.remove_child(c)
		c.queue_free()
	if state.line_n != _line_seen:
		_line_seen = state.line_n
		_show_line(state.line)
	_show_offer()
	_show_table()
	if buyer.is_empty():
		return
	_show_bag(buyer)
	_show_coins(buyer)
	_show_buttons(buyer)


## [b]_build_stall[/b]() -> void[br]
## The fixed parts: the back of the stall, the merchant, the counter in front of them.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _build_stall() -> void:
	var stage := full_stage()
	var back := _Stall.new()
	back.stand = state.stand
	back.front = false
	back.size = stage.size
	stage.add_child(back)
	_merchant = TextureRect.new()
	_merchant.texture = Art.sprite(state.art)
	_merchant.position = MERCHANT_RECT.position
	_merchant.size = MERCHANT_RECT.size
	_merchant.pivot_offset = MERCHANT_RECT.size * Vector2(0.5, 1.0)
	_merchant.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_merchant.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_merchant.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(_merchant)
	var front := _Stall.new()
	front.stand = state.stand
	front.front = true
	front.size = stage.size
	stage.add_child(front)
	_dyn = Control.new()
	_dyn.size = stage.size
	_dyn.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(_dyn)
	# The merchant's name on a small sign, so it reads over a striped canopy too.
	var sign := PanelContainer.new()
	sign.position = Vector2(6, 4)
	sign.add_theme_stylebox_override("panel", Art.box(Color(0.1, 0.086, 0.15, 0.92), Color("f1c40f").darkened(0.4), 1, 3))
	sign.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(sign)
	var title := Art.label(state.title, 12, Color("f1c40f"))
	sign.add_child(title)


## [b]_show_line[/b](text: String) -> void[br]
## What the merchant just said, beside him (replacing his last line).[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the line[br]
## [b]Outputs:[/b] none.
func _show_line(text: String) -> void:
	if text == "":
		return
	if is_instance_valid(_speech):
		_speech.queue_free()
	var s := SpeechText.new()
	full_stage().add_child(s)
	s.say(text, state.get("voice", "goo"), 4.5, 190.0)
	s.position = Vector2(MERCHANT_RECT.end.x + 4, MERCHANT_RECT.position.y + 8)
	_speech = s


## [b]_show_offer[/b]() -> void[br]
## The offer on his side of the counter: its icon (details on hover), name and kind, and pips for
## how many offers are left.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _show_offer() -> void:
	var o := _current()
	if o.is_empty():
		var l := Art.label("Sold out", 10, Color("b0a8e0"))
		l.position = OFFER_POS + Vector2(-8, 8)
		_dyn.add_child(l)
		return
	var mine := my_heroes()
	var user: Dictionary = Run.stats(mine[0]) if not mine.is_empty() else {}
	user.max_hp = user.get("hp", 1)
	user.max_mana = user.get("mana", 1)
	var holder := PanelContainer.new()
	holder.position = OFFER_POS
	holder.custom_minimum_size = Vector2(36, 36)
	holder.mouse_filter = MOUSE_FILTER_STOP
	if o.get("special", false):
		holder.self_modulate = Color(1.6, 1.4, 0.6)
	RichTip.attach(holder, _tip(o, user))
	var icon := TextureRect.new()
	icon.texture = _icon(o.kind, o.id)
	icon.custom_minimum_size = Vector2(28, 28)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(icon)
	_dyn.add_child(holder)
	var words := VBoxContainer.new()
	words.position = OFFER_POS + Vector2(42, 2)
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.add_child(_outlined(_name(o), 9, Color("f1c40f")))
	words.add_child(_outlined(("Special offer!" if o.get("special", false) else _kind_name(o)), 7, Color("e0d8ff")))
	_dyn.add_child(words)
	# One pip per offer of the visit, lit for those still to come.
	var pips := HBoxContainer.new()
	pips.position = OFFER_POS + Vector2(-12 - 6 * state.offers.size(), 14)
	pips.add_theme_constant_override("separation", 2)
	for i in state.offers.size():
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(4, 4)
		r.color = Color("f1c40f") if i >= state.current else Color("3a3358")
		r.mouse_filter = MOUSE_FILTER_IGNORE
		pips.add_child(r)
	_dyn.add_child(pips)


## [b]_show_table[/b]() -> void[br]
## The table: everything offered so far, in the middle of the counter. Click your own to take it
## back. In co-op each thing is underlined in its player's colour.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _show_table() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	_dyn.add_child(row)
	for i in state.table.size():
		var e: Dictionary = state.table[i]
		var h := Run.hero(e.hero)
		var b := TextureButton.new()
		# Coins lie flat on the table; items stand on it.
		b.texture_normal = Art.sprite(Art.COIN_FLAT_ICONS[e.coin]) if e.has("coin") else (Art.item_icon(e.item) if e.has("item") else Art.sprite("i_gold"))
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT if e.has("coin") else TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(16, 16)
		if e.has("coin"):
			b.size_flags_vertical = SIZE_SHRINK_END
			b.custom_minimum_size = Vector2(16, 8)
		b.tooltip_text = "%s (click to take back)" % (Data.item_name(e.item) if e.has("item") else "coins")
		b.disabled = not may_act(Net.my_id(), h)
		b.pressed.connect(func(): send_choice({"action": "take", "index": i}))
		if Net.is_online():
			var line := ColorRect.new()
			line.color = Net.peer_color(h.owner)
			line.position = Vector2(2, b.custom_minimum_size.y)
			line.size = Vector2(12, 2)
			line.mouse_filter = MOUSE_FILTER_IGNORE
			b.add_child(line)
		row.add_child(b)
	row.reset_size()
	row.position = Vector2((_dyn.size.x - row.get_combined_minimum_size().x) / 2.0, TABLE_Y)


## [b]_show_bag[/b](h: Dictionary) -> void[br]
## Your bag along your side of the counter: click to put a thing on the table; hovering it shows the
## merchant's reaction.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): my hero[br]
## [b]Outputs:[/b] none.
func _show_bag(h: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(8, BAG_Y)
	row.add_theme_constant_override("separation", 3)
	_dyn.add_child(row)
	var user := Run.stats(h)
	user.max_hp = user.hp
	user.max_mana = user.mana
	for i in h.bag.size():
		var id: String = h.bag[i]
		if id == "" or state.table.any(func(e): return e.hero == h.id and e.get("bag", -1) == i):
			continue
		var b := TextureButton.new()
		b.texture_normal = Art.item_icon(id)
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(18, 18)
		RichTip.attach(b, (Rules.gear_tooltip(id) if Data.is_gear(id) else Rules.action_tooltip(id, user)) + "\n~Click to put it on the table.")
		b.disabled = state.done
		b.pressed.connect(func(): send_choice({"action": "put", "hero": h.id, "bag": i}))
		b.mouse_entered.connect(_react.bind(id))
		row.add_child(b)
	if row.get_child_count() == 0:
		row.add_child(_outlined("Your bag is empty.", 7, Color("8a80c0")))


## [b]_show_coins[/b](h: Dictionary) -> void[br]
## Your money as three stacks (copper, silver, gold): click a stack to put one of its coins on the
## table.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): my hero[br]
## [b]Outputs:[/b] none.
func _show_coins(h: Dictionary) -> void:
	var left := _free_coins(h)
	var counts := {"gold": 0, "silver": 0, "copper": 0}
	for c in Art.coins(left):
		counts[c[0]] = c[1]
	var x := STACKS_X
	for coin in ["copper", "silver", "gold"]:
		var stack := _CoinStack.new()
		stack.coin = coin
		stack.count = counts[coin]
		stack.position = Vector2(x, BAG_Y - 2)
		stack.size = Vector2(44, 42)
		stack.can_take = left >= Data.COIN_VALUES[coin] and not state.done
		stack.tooltip_text = "Put a %s coin on the table" % coin
		stack.picked.connect(func(): send_choice({"action": "put", "hero": h.id, "coin": coin}))
		_dyn.add_child(stack)
		x += 54


## [b]_show_buttons[/b](h: Dictionary) -> void[br]
## The buttons: Offer, Pay (after a counter), Haggle and Pass, or the cantrip to forget first, and
## why you can't buy when you can't.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): my hero[br]
## [b]Outputs:[/b] none.
func _show_buttons(h: Dictionary) -> void:
	var o := _current()
	var row := HBoxContainer.new()
	row.position = Vector2(8, BUTTONS_Y)
	row.add_theme_constant_override("separation", 4)
	_dyn.add_child(row)
	if o.is_empty():
		row.add_child(_outlined("He's packing up. Move on when you're ready.", 8, Color("b0a8e0")))
		return
	var why := _blocked(h, o)
	if _forgetting:
		row.add_child(_outlined("Forget a cantrip to learn %s:" % _name(o), 8, Color("7fd8e8")))
		for old in h.cantrips:
			row.add_child(make_button(Data.action(old).name, func():
				_forgetting = false
				_replace = old
				send_choice({"action": "accept" if state.counter > 0 else "offer", "hero": h.id, "replace": old}), false, Vector2(70, 18)))
		row.add_child(make_button("Cancel", func():
			_forgetting = false
			clear_body()
			render(), false, Vector2(50, 18)))
		return
	var full: bool = o.kind == "cantrip" and h.cantrips.size() >= Data.MAX_CANTRIPS
	var offer := make_button("Offer", func():
		if full and _replace == "":
			_forgetting = true
			render()
		else:
			send_choice({"action": "offer", "hero": h.id, "replace": _replace}), why != "", Vector2(56, 18))
	offer.tooltip_text = "Offer what's on the table for it." if why == "" else why
	row.add_child(offer)
	if state.counter > 0:
		var pay := make_button("Pay %s more" % Art.money(state.counter), func():
			if full and _replace == "":
				_forgetting = true
				render()
			else:
				send_choice({"action": "accept", "hero": h.id, "replace": _replace}),
			why != "" or _free_coins(h) < state.counter, Vector2(96, 18))
		pay.tooltip_text = "Add what he asks for and take it."
		row.add_child(pay)
	var haggle := make_button("Haggle", func(): send_choice({"action": "haggle", "hero": h.id}), false, Vector2(56, 18))
	haggle.tooltip_text = "Push for a lower price. It might work... or annoy him."
	row.add_child(haggle)
	var passed: bool = state.passes.has(str(Net.my_id()))
	var pass_b := make_button("Pass", func(): send_choice({"action": "pass"}), passed, Vector2(48, 18))
	pass_b.tooltip_text = "Skip this one (everyone has to pass)." if Net.is_online() else "Skip this one."
	row.add_child(pass_b)
	if why != "":
		row.add_child(_outlined(why, 7, Color("ff8a80")))


## [b]_react[/b](id: String) -> void[br]
## The merchant's reaction to an item hovered over the counter: delight for what he loves, disdain
## for what he hates, nothing for the rest. Each merchant shows it his own way.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the hovered item[br]
## [b]Outputs:[/b] none.
func _react(id: String) -> void:
	if id == _reacted or not is_instance_valid(_merchant):
		return
	_reacted = id
	var t := _taste(id)
	if t == 1.0:
		return
	var love := t > 1.0
	var how: String = state.react_love if love else state.react_hate
	var tw := _merchant.create_tween()
	match how:
		"hop":
			for i in 2:
				tw.tween_property(_merchant, "position:y", MERCHANT_RECT.position.y - 8, 0.08)
				tw.tween_property(_merchant, "position:y", MERCHANT_RECT.position.y, 0.1)
		"squeak":
			tw.tween_property(_merchant, "scale", Vector2(1.12, 0.9), 0.06)
			tw.tween_property(_merchant, "scale", Vector2.ONE, 0.14)
		"sparkle":
			tw.tween_property(_merchant, "scale", Vector2(1.05, 1.05), 0.12)
			tw.tween_property(_merchant, "scale", Vector2.ONE, 0.2)
		"eyeroll":
			tw.tween_property(_merchant, "rotation", -0.08, 0.25)
			tw.tween_property(_merchant, "rotation", 0.0, 0.3)
		"tongue":
			for i in 3:
				tw.tween_property(_merchant, "position:x", MERCHANT_RECT.position.x - 3, 0.04)
				tw.tween_property(_merchant, "position:x", MERCHANT_RECT.position.x + 3, 0.04)
			tw.tween_property(_merchant, "position:x", MERCHANT_RECT.position.x, 0.04)
		"tail":
			for i in 3:
				tw.tween_property(_merchant, "rotation", 0.06, 0.05)
				tw.tween_property(_merchant, "rotation", -0.06, 0.05)
			tw.tween_property(_merchant, "rotation", 0.0, 0.05)
	Sfx.play("squeak" if how == "squeak" else ("buff" if love else "hmph"))
	var e := _Emote.new()
	e.kind = "dots" if how == "eyeroll" else ("heart" if love else "cloud")
	e.sparkly = how == "sparkle"
	e.position = MERCHANT_RECT.position + Vector2(MERCHANT_RECT.size.x * 0.7, 6)
	full_stage().add_child(e)


## [b]_outlined[/b](text: String, size: int, color: Color) -> Label[br]
## A small label with a dark outline, readable over the stall.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text[br]
## - [param size] (int): the font size[br]
## - [param color] (Color): the text colour[br]
## [b]Outputs:[/b] Label: the label
func _outlined(text: String, size: int, color: Color) -> Label:
	var l := Art.label(text, size, color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	return l


## [b]autoplay[/b]() -> void[br]
## Autoplay tests: asks the price with an empty table, pays the counter when it can, haggles now and
## then, otherwise passes.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func autoplay() -> void:
	# Ask for the price with an empty table, pay the counter when the hero can, haggle now and then,
	# otherwise pass; then leave.
	var mine := my_heroes()
	var o := _current()
	if mine.is_empty() or o.is_empty():
		return
	var h: Dictionary = mine[0]
	var n: int = state.current
	if _blocked(h, o) != "":
		auto_once("pass_%d" % n, func(): send_choice({"action": "pass"}), 0.4)
		return
	auto_once("haggle_%d" % n, func():
		if randf() < 0.3:
			send_choice({"action": "haggle", "hero": h.id}), 0.3)
	if state.counter <= 0:
		auto_once("offer_%d_%d" % [n, state.line_n], func():
			send_choice({"action": "offer", "hero": h.id, "replace": h.cantrips.pick_random() if h.cantrips.size() >= Data.MAX_CANTRIPS else ""}), 0.5)
	elif _free_coins(h) >= state.counter:
		auto_once("accept_%d" % n, func():
			send_choice({"action": "accept", "hero": h.id, "replace": h.cantrips.pick_random() if h.cantrips.size() >= Data.MAX_CANTRIPS else ""}), 0.5)
	else:
		auto_once("pass_%d" % n, func(): send_choice({"action": "pass"}), 0.5)


# ================================================================ drawing

## [b]_Stall[/b]: The stall, drawn in chunky pixels: the back (the wall and whatever stands behind
## the merchant) or the front (the counter the merchant stands behind, then your side). stand:
## blanket, minecart or crates.
##
## [b]Relationships:[/b] extends Control; two of them frame the merchant: the back one behind him,
## the front one (the counter) over his feet.[br]
## [b]Functions:[/b] _ready, _draw, _box, _back, _crate, _counter.
class _Stall extends Control:
	var stand := "blanket"
	var front := false
	const P := 2.0  # one art pixel

	## [b]_ready[/b]() -> void[br]
	## Ignores the mouse.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	## [b]_draw[/b]() -> void[br]
	## Draws its half of the stall.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		if front:
			_counter()
		else:
			_back()

	## [b]_box[/b](x: float, y: float, w: float, h: float, c: Color) -> void[br]
	## A filled rectangle.[br]
	## [b]Inputs:[/b][br]
	## - [param x] (float): its left[br]
	## - [param y] (float): its top[br]
	## - [param w] (float): its width[br]
	## - [param h] (float): its height[br]
	## - [param c] (Color): its colour[br]
	## [b]Outputs:[/b] none.
	func _box(x: float, y: float, w: float, h: float, c: Color) -> void:
		draw_rect(Rect2(x, y, w, h), c)

	## [b]_back[/b]() -> void[br]
	## Draws the wall and the stall's back: a striped canopy on poles, rails and a lantern, or
	## stacked crates.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _back() -> void:
		var wall := Color("221d33")
		_box(0, 0, size.x, COUNTER_BACK + 4, wall)
		for y in range(0, int(COUNTER_BACK), 16):  # dim brick rows
			_box(0, y, size.x, 1, Color("2b2540"))
		match stand:
			"blanket":
				# A striped canopy on two poles.
				for x in range(0, int(size.x), 24):
					_box(x, 0, 12, 18, Color("c0392b"))
					_box(x + 12, 0, 12, 18, Color("f1c40f"))
					_box(x + 4, 18, 4, 4, Color("c0392b"))
					_box(x + 16, 18, 4, 4, Color("f1c40f"))
				_box(150, 18, 6, COUNTER_BACK - 18, Color("5a3a1a"))
				_box(468, 18, 6, COUNTER_BACK - 18, Color("5a3a1a"))
			"minecart":
				# Rails behind the cart and a hanging lantern.
				_box(0, COUNTER_BACK - 14, size.x, 3, Color("5d6475"))
				_box(0, COUNTER_BACK - 6, size.x, 3, Color("5d6475"))
				for x in range(0, int(size.x), 20):
					_box(x, COUNTER_BACK - 16, 6, 14, Color("5a3a1a"))
				_box(470, 0, 2, 30, Color("3a3346"))
				_box(464, 30, 14, 14, Color("e67e22"))
				_box(466, 32, 10, 10, Color("f1c40f"))
			"crates":
				# Crates stacked on both sides of the merchant.
				for spot in [Vector2(60, 58), Vector2(110, 82), Vector2(60, 82), Vector2(470, 70), Vector2(520, 70), Vector2(496, 46)]:
					_crate(spot.x, spot.y, 44, 36)

	## [b]_crate[/b](x: float, y: float, w: float, h: float) -> void[br]
	## Draws a wooden crate.[br]
	## [b]Inputs:[/b][br]
	## - [param x] (float): its left[br]
	## - [param y] (float): its top[br]
	## - [param w] (float): its width[br]
	## - [param h] (float): its height[br]
	## [b]Outputs:[/b] none.
	func _crate(x: float, y: float, w: float, h: float) -> void:
		_box(x, y, w, h, Color("1a1626"))
		_box(x + P, y + P, w - 2 * P, h - 2 * P, Color("8a5a2b"))
		_box(x + P, y + P, w - 2 * P, P, Color("b07a45"))
		for k in range(1, 3):
			_box(x + P, y + k * h / 3.0, w - 2 * P, P, Color("5a3a1a"))
		_box(x + w / 2.0 - P / 2.0, y + P, P, h - 2 * P, Color("5a3a1a"))

	## [b]_counter[/b]() -> void[br]
	## Draws the counter (cloth, riveted metal or planks), its near lip, your side, and the cart's
	## wheels.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _counter() -> void:
		var back_l := 60.0
		var back_r := size.x - 60.0
		var poly := PackedVector2Array([Vector2(back_l, COUNTER_BACK), Vector2(back_r, COUNTER_BACK),
			Vector2(size.x - 8, COUNTER_FRONT), Vector2(8, COUNTER_FRONT)])
		var top: Color = {"blanket": Color("a33a5a"), "minecart": Color("6b7385"), "crates": Color("8a5a2b")}[stand]
		var edge: Color = {"blanket": Color("f1c40f"), "minecart": Color("3e4352"), "crates": Color("5a3a1a")}[stand]
		draw_colored_polygon(poly, top)
		# The surface's look: a patterned cloth, riveted metal, or planks.
		match stand:
			"blanket":
				for y in range(int(COUNTER_BACK) + 10, int(COUNTER_FRONT) - 4, 14):
					var t := (y - COUNTER_BACK) / (COUNTER_FRONT - COUNTER_BACK)
					var l := lerpf(back_l, 8, t)
					var r := lerpf(back_r, size.x - 8, t)
					for x in range(int(l) + 8, int(r) - 8, 16):
						_box(x, y, 4, 2, Color("d0607f"))
				_box(8, COUNTER_FRONT - 6, size.x - 16, 2, edge)
				for x in range(8, int(size.x) - 8, 8):
					_box(x, COUNTER_FRONT - 4, 4, 2, edge)
			"minecart":
				for x in range(16, int(size.x) - 16, 24):
					_box(x, COUNTER_FRONT - 6, 3, 3, Color("a7b0c0"))
				_box(140, COUNTER_BACK + 20, 30, 3, Color("e67e22", 0.6))
				_box(420, COUNTER_BACK + 34, 22, 3, Color("e67e22", 0.6))
			"crates":
				for y in range(int(COUNTER_BACK) + 12, int(COUNTER_FRONT), 12):
					var t := (y - COUNTER_BACK) / (COUNTER_FRONT - COUNTER_BACK)
					_box(lerpf(back_l, 8, t), y, lerpf(back_r, size.x - 8, t) - lerpf(back_l, 8, t), P, Color("5a3a1a"))
		draw_polyline(PackedVector2Array([Vector2(back_l, COUNTER_BACK), Vector2(back_r, COUNTER_BACK)]), Color(top, 1.0).lightened(0.3), P)
		# The near lip of the stall, then your side of it.
		_box(4, COUNTER_FRONT, size.x - 8, 6, edge.darkened(0.3))
		_box(0, COUNTER_FRONT + 6, size.x, size.y - COUNTER_FRONT - 6, Color("17131f"))
		if stand == "minecart":
			for x in [40.0, size.x - 40.0]:
				draw_circle(Vector2(x, COUNTER_FRONT + 6), 12, Color("1a1626"))
				draw_circle(Vector2(x, COUNTER_FRONT + 6), 9, Color("5d6475"))
				draw_circle(Vector2(x, COUNTER_FRONT + 6), 3, Color("a7b0c0"))


## [b]_CoinStack[/b]: A stack of one kind of coin: as many coins as you hold (a few at most), and
## the count.
##
## [b]Relationships:[/b] extends Control; three per screen, one per coin; its picked signal puts a
## coin on the table.[br]
## [b]Functions:[/b] _ready, _gui_input, _draw.
class _CoinStack extends Control:
	signal picked
	var coin := "copper"
	var count := 0
	var can_take := false
	var _hover := false

	## [b]_ready[/b]() -> void[br]
	## Lights the stack up on hover.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_STOP
		mouse_entered.connect(func(): _hover = true; queue_redraw())
		mouse_exited.connect(func(): _hover = false; queue_redraw())

	## [b]_gui_input[/b](event: InputEvent) -> void[br]
	## A left click takes a coin from the stack (when you have enough money).[br]
	## [b]Inputs:[/b][br]
	## - [param event] (InputEvent): the input event[br]
	## [b]Outputs:[/b] none.
	func _gui_input(event: InputEvent) -> void:
		if can_take and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			picked.emit()
			accept_event()

	## [b]_draw[/b]() -> void[br]
	## Draws up to eight coins lying flat in a stack, and the count under them.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		var tex := Art.sprite(Art.COIN_FLAT_ICONS[coin])
		var shown := mini(count, 8)
		var base := Vector2((size.x - 16) / 2.0, size.y - 20)  # the bottom coin
		if shown == 0:
			draw_texture_rect(tex, Rect2(base, Vector2(16, 8)), false, Color(1, 1, 1, 0.25))
		for i in shown:
			draw_texture_rect(tex, Rect2(base - Vector2(0, i * 3), Vector2(16, 8)), false,
				Color(1.3, 1.3, 1.3) if _hover and can_take else Color.WHITE)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, size.y - 1), str(count), HORIZONTAL_ALIGNMENT_CENTER, size.x, 8,
			COIN_COLORS[coin] if can_take else Color("6a6080"))


## [b]_Emote[/b]: A little sign of the merchant's mood over his head: a heart, a grumpy cloud or
## "...", which floats up and fades.
##
## [b]Relationships:[/b] extends Control; spawned by _react over the merchant's head.[br]
## [b]Functions:[/b] _ready, _process, _draw.
class _Emote extends Control:
	var kind := "heart"
	var sparkly := false
	var _t := 0.0

	## [b]_ready[/b]() -> void[br]
	## Ignores the mouse and sizes itself.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		size = Vector2(24, 20)

	## [b]_process[/b](delta: float) -> void[br]
	## Floats up and fades, then goes away.[br]
	## [b]Inputs:[/b][br]
	## - [param delta] (float): seconds since the last frame[br]
	## [b]Outputs:[/b] none.
	func _process(delta: float) -> void:
		_t += delta
		position.y -= delta * 10.0
		modulate.a = clampf(1.6 - _t, 0.0, 1.0)
		queue_redraw()
		if _t > 1.6:
			queue_free()

	## [b]_draw[/b]() -> void[br]
	## Draws the heart, cloud or dots (with sparkles for the hooded merchant).[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		var p := 2.0
		match kind:
			"heart":
				var pink := Color("ff7eb6")
				for r in [[1, 0, 2], [5, 0, 2], [0, 1, 8], [0, 2, 8], [1, 3, 6], [2, 4, 4], [3, 5, 2]]:
					draw_rect(Rect2(r[0] * p, r[1] * p, r[2] * p, p), pink)
				draw_rect(Rect2(p * 1, p * 1, p, p), Color.WHITE)
			"cloud":
				var grey := Color("6a6080")
				for r in [[2, 0, 4], [0, 1, 9], [0, 2, 10], [1, 3, 8]]:
					draw_rect(Rect2(r[0] * p, r[1] * p, r[2] * p, p), grey)
				draw_rect(Rect2(2 * p, 4.5 * p, p, 2 * p), Color("3a3358"))
				draw_rect(Rect2(6 * p, 4.5 * p, p, 2 * p), Color("3a3358"))
			"dots":
				for i in 3:
					draw_rect(Rect2(i * 3 * p, 3 * p, p * 2, p * 2), Color("d0c8f0"))
		if sparkly:
			for i in 4:
				var a := _t * 4.0 + i * TAU / 4.0
				draw_rect(Rect2(Vector2(8, 6) + Vector2(cos(a), sin(a)) * 12.0, Vector2(2, 2)), Color("fff4c0"))
