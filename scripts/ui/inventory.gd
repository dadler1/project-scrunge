extends Control
## Bag / character screen. Shows a hero wearing their gear, their stats, equipment slots and a
## 12-slot bag, plus their skills, cantrips, boons and curses as icons with tooltips.
## Out of combat you can manage your own heroes' bags:
##   drag between bag slots to rearrange, drag gear onto its equipment slot to equip (or back
##   into the bag to unequip), drag an item onto another hero's tab to give it to them,
##   or click a slot and use the buttons (Equip, Unequip, Give, and Sell at a merchant).
## Every change is a request to the host (Run.request_bag), which validates and syncs it.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")
const SLOT_SIZE := Vector2(30, 30)

## The Bag spells stats out in full (elsewhere they keep their short forms).
const FULL_STAT_NAMES := {"mana": "Mana", "stamina": "Stamina", "dodge": "Dodges", "dex": "Dexterity", "atk": "Attack",
	"matk": "Magic Attack", "def": "Defense", "pres": "Physical Resistance", "mres": "Magic Resistance", "spd": "Speed"}

var _hero_id := -1
var _selected := {}  # {"kind": "bag"|"equip", "index": int, "slot": String}
var _tabs: HBoxContainer
var _left: VBoxContainer
var _mid: VBoxContainer
var _right: VBoxContainer
var _details: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dim)
	var panel := Panel.new()
	panel.position = Vector2(12, 8)
	panel.size = Vector2(616, 344)
	add_child(panel)
	var title := Art.icon_label("i_bag", "Bag", 12, Color("f1c40f"))
	title.position = Vector2(10, 6)
	panel.add_child(title)
	_tabs = HBoxContainer.new()
	_tabs.position = Vector2(66, 5)
	_tabs.add_theme_constant_override("separation", 3)
	panel.add_child(_tabs)
	var close := Button.new()
	close.text = "Close"
	close.position = Vector2(556, 5)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	_left = VBoxContainer.new()
	_left.position = Vector2(10, 30)
	_left.size = Vector2(140, 306)
	_left.add_theme_constant_override("separation", 1)
	panel.add_child(_left)
	_mid = VBoxContainer.new()
	_mid.position = Vector2(158, 30)
	_mid.size = Vector2(226, 306)
	_mid.add_theme_constant_override("separation", 3)
	panel.add_child(_mid)
	_right = VBoxContainer.new()
	_right.position = Vector2(394, 30)
	_right.size = Vector2(212, 306)
	_right.add_theme_constant_override("separation", 3)
	panel.add_child(_right)
	var mine: Array = Run.heroes.filter(func(h): return h.owner == Net.my_id())
	if not Run.heroes.is_empty():
		_hero_id = (mine[0] if not mine.is_empty() else Run.heroes[0]).id
	Run.changed.connect(_refresh)
	_refresh()
	close.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I):
		get_viewport().set_input_as_handled()
		queue_free()


func editable(h: Dictionary) -> bool:
	return not h.is_empty() and h.owner == Net.my_id() and not Run.bag_locked()


func _refresh() -> void:
	if not is_inside_tree():
		return
	for box in [_tabs, _left, _mid, _right]:
		for c in box.get_children():
			c.queue_free()
	var ordered: Array = Run.heroes.filter(func(h): return h.owner == Net.my_id()) + Run.heroes.filter(func(h): return h.owner != Net.my_id())
	for h in ordered:
		var t := HeroTab.new()
		t.inv = self
		t.hero_id = h.id
		t.text = h.name
		t.toggle_mode = true
		t.button_pressed = h.id == _hero_id
		t.add_theme_font_size_override("font_size", 8)
		t.tooltip_text = "Drop an item here to give it to %s." % h.name
		t.pressed.connect(func():
			_hero_id = h.id
			_selected = {}
			_refresh())
		_tabs.add_child(t)
	var h := Run.hero(_hero_id)
	if h.is_empty():
		return
	_build_left(h)
	_build_mid(h)
	_build_right(h)


# ---------------------------------------------------------------- left: look and stats

func _build_left(h: Dictionary) -> void:
	var s := Run.stats(h)
	var base: Dictionary = Data.CLASSES[h["class"]].stats
	var portrait := TextureRect.new()
	portrait.texture = Art.hero_sprite(h["class"], h.equipment)
	portrait.custom_minimum_size = Vector2(140, 64)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.flip_h = true
	_left.add_child(portrait)
	_left.add_child(Art.label("%s the %s" % [h.name, Data.CLASSES[h["class"]].name], 9, Color("f1c40f")))
	# HP as a bar, gold, then the stats in a framed table: icon, name, value (and the bonus or
	# penalty from gear, boons and curses), grouped and with alternating row shading.
	var hp := HBoxContainer.new()
	hp.add_theme_constant_override("separation", 4)
	hp.tooltip_text = Data.STAT_DESCS.hp
	hp.add_child(_icon(Art.sprite("i_hp")))
	var bar := Art.bar(Art.HP_COLOR, 6)
	bar.max_value = s.hp
	bar.value = h.hp
	bar.custom_minimum_size = Vector2(70, 6)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	hp.add_child(bar)
	hp.add_child(Art.label("%d / %d" % [h.hp, s.hp], 8, Art.HP_COLOR.lightened(0.3)))
	_left.add_child(hp)
	var gold := Art.icon_label("i_gold", "%d gold" % h.gold, 8, Color("f1c40f"))
	gold.tooltip_text = Data.STAT_DESCS.gold
	_left.add_child(gold)
	var w: Dictionary = Data.EQUIPMENT.get(h.equipment.weapon, {})
	# POW is hidden: the ATK tooltip splits ATK into "weapon" and "strength".
	var from_strength := int(round(s.pow * Data.WEAPON_SPEEDS.get(w.get("speed", ""), 0.5)))
	var formula := "%d from your weapon + %d from strength%s" % [w.get("dmg", 0), from_strength,
		"" if s.atk == w.get("dmg", 0) + from_strength else " (with boons and curses: %d)" % s.atk]
	var icons := {"mana": "i_mana", "stamina": "i_stamina", "dodge": "i_dodges", "dex": "i_dex", "atk": "i_atk", "matk": "i_mag", "def": "i_dodge", "pres": "i_def", "mres": "i_ward", "spd": "i_spd"}
	var table := PanelContainer.new()
	table.add_theme_stylebox_override("panel", Art.box(Color("15122a"), Color("3a3560"), 1, 3))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	table.add_child(rows)
	var n := 0
	for group in [["mana", "stamina", "dodge"], ["dex", "atk", "matk"], ["def", "pres", "mres"], ["spd"]]:
		if n > 0:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 3)
			rows.add_child(gap)
		for k in group:
			var diff: int = s[k] - base[k] if base.has(k) else 0
			var tip: String = Data.STAT_DESCS[k] + ("
You: " + formula if k == "atk" else "")
			var stat_name: String = FULL_STAT_NAMES[k]
			rows.add_child(_stat_row(Art.sprite(icons[k]), stat_name, s[k], diff, tip, n % 2 == 1))
			n += 1
	_left.add_child(table)


## One row of the stat table: icon, name, value right-aligned, then any bonus (+2) or penalty.
func _stat_row(icon: Texture2D, stat_name: String, value: int, diff: int, tip: String, shaded: bool) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", Art.box(Color(1, 1, 1, 0.05) if shaded else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 2))
	row.tooltip_text = tip
	row.mouse_filter = MOUSE_FILTER_STOP
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	row.add_child(hb)
	hb.add_child(_icon(icon))
	var name_l := Art.label(stat_name, 8, Color("b0a8e0"))
	name_l.size_flags_horizontal = SIZE_EXPAND_FILL
	hb.add_child(name_l)
	var val := Art.label(str(value), 8, Color("eeeaff") if diff == 0 else (Color("7ee081") if diff > 0 else Color("ff8a80")))
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(val)
	var bonus := Art.label("" if diff == 0 else "%s%d" % ["+" if diff > 0 else "", diff], 7, Color("7ee081") if diff > 0 else Color("ff8a80"))
	bonus.custom_minimum_size = Vector2(18, 0)  # keeps every value lined up, bonus or not
	bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(bonus)
	return row


func _icon(tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(8, 8)
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	t.mouse_filter = MOUSE_FILTER_IGNORE
	return t


# ---------------------------------------------------------------- middle: gear and bag

func _build_mid(h: Dictionary) -> void:
	var can := editable(h)
	_mid.add_child(Art.label("Equipment", 9, Color("f1c40f")))
	var eq_row := HBoxContainer.new()
	eq_row.add_theme_constant_override("separation", 6)
	_mid.add_child(eq_row)
	for slot in Data.SLOTS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		var sl := Slot.new()
		sl.setup(self, h.id, "equip", -1, slot, h.equipment.get(slot, ""), can)
		col.add_child(sl)
		col.add_child(Art.label(slot.capitalize(), 7, Color("8a80c0")))
		eq_row.add_child(col)
	var used: int = h.bag.filter(func(id): return id != "").size()
	_mid.add_child(Art.label("Inventory", 9, Color("f1c40f")))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	_mid.add_child(grid)
	for i in h.bag.size():
		var sl := Slot.new()
		sl.setup(self, h.id, "bag", i, "", h.bag[i], can)
		grid.add_child(sl)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 2)
	_mid.add_child(_details)
	_show_details(h)


func select(kind: String, index: int, slot: String) -> void:
	_selected = {"kind": kind, "index": index, "slot": slot}
	_refresh()


func _selected_id(h: Dictionary) -> String:
	match _selected.get("kind", ""):
		"bag":
			var i: int = _selected.index
			return h.bag[i] if i >= 0 and i < h.bag.size() else ""
		"equip":
			return h.equipment.get(_selected.slot, "")
	return ""


func _show_details(h: Dictionary) -> void:
	var id := _selected_id(h)
	if id == "":
		var hint := "Click a slot for details. Drag to rearrange, equip, unequip, or onto a hero's tab to give."
		if Run.room == "shop":
			hint += " The merchant buys at %d%% of the price." % int(Data.SELL_RATIO * 100)
		var l := Art.label(hint, 7, Color("8a80c0"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(224, 0)
		_details.add_child(l)
		return
	_details.add_child(RichTip.build(item_tooltip(id, h), 224.0, true))
	if not editable(h):
		return
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 3)
	row.add_theme_constant_override("v_separation", 3)
	_details.add_child(row)
	if _selected.kind == "bag":
		var i: int = _selected.index
		if Data.is_gear(id):
			row.add_child(_btn("Equip", {"action": "equip", "hero": h.id, "from": i}))
		for other in Run.heroes:
			if other.id != h.id:
				row.add_child(_btn("Give to %s" % other.name, {"action": "give", "hero": h.id, "from": i, "to_hero": other.id}))
		if Run.room == "shop":
			row.add_child(_btn("Sell for %dg" % Data.sell_price(id), {"action": "sell", "hero": h.id, "from": i}))
	else:
		row.add_child(_btn("Unequip", {"action": "unequip", "hero": h.id, "slot": _selected.slot}, not h.bag.has("")))


func _btn(text: String, payload: Dictionary, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.add_theme_font_size_override("font_size", 8)
	b.pressed.connect(func():
		if payload.action in ["sell", "give"]:
			_selected = {}
		Run.request_bag(payload))
	return b


func item_name(id: String) -> String:
	if Data.is_gear(id):
		return Data.EQUIPMENT[id].name
	return "%s (%s)" % [Data.ability(id).name, Data.ITEM_RARITY.get(id, "common")]


## Organized tooltip (RichTip markup) for a bag or equipment item.
func item_tooltip(id: String, h: Dictionary) -> String:
	var sells := "\n~A merchant buys it for %d gold." % Data.sell_price(id)
	if Data.is_gear(id):
		return Rules.gear_tooltip(id) + sells
	var user := Run.stats(h)
	user.max_hp = user.hp
	user.max_mana = user.mana
	return Rules.ability_tooltip(id, user) + sells


## Host-side check mirrors these: what a drag from `data` onto a slot would do.
func drop_action(data: Dictionary, target_hero: int, kind: String, index: int, slot: String) -> Dictionary:
	var src := Run.hero(data.hero)
	if not editable(src) or data.hero != target_hero:
		return {}
	if data.kind == "bag" and kind == "bag" and data.index != index:
		return {"action": "swap", "hero": data.hero, "from": data.index, "to": index}
	if data.kind == "bag" and kind == "equip" and Data.is_gear(data.id) and Data.EQUIPMENT[data.id].slot == slot:
		return {"action": "equip", "hero": data.hero, "from": data.index}
	if data.kind == "equip" and kind == "bag" and src.bag[index] == "":
		return {"action": "unequip", "hero": data.hero, "slot": data.slot, "to": index}
	return {}


# ---------------------------------------------------------------- right: skills and cantrips

func _build_right(h: Dictionary) -> void:
	var s := Run.stats(h)
	var user := s.duplicate()
	user.max_hp = s.hp
	user.max_mana = s.mana
	var base := Run.base_skills(h)
	var skills := Run.skills(h)
	var wt: String = Run.weapon_type(h)
	_right.add_child(Art.label("Skills", 9, Color("f1c40f")))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 3)
	_right.add_child(grid)
	for i in skills.size():
		var from: String = ["Class basic", "Class special"][i] if i < 2 else Data.WEAPON_TYPES[wt].name + " skill"
		var evolved: bool = skills[i] != base[i]
		grid.add_child(_ability_tile(skills[i], user, "%s%s" % [from, ", evolved" if evolved else ""]))
	var passive: Dictionary = Data.CLASSES[h["class"]].get("passive", {})
	if not passive.is_empty():
		grid.add_child(_passive_tile(passive))
	_right.add_child(Art.label("Cantrips", 9, Color("f1c40f")))
	var crow := GridContainer.new()
	crow.columns = 2
	crow.add_theme_constant_override("h_separation", 4)
	crow.add_theme_constant_override("v_separation", 3)
	_right.add_child(crow)
	for i in Data.MAX_CANTRIPS:
		if i < h.cantrips.size():
			crow.add_child(_ability_tile(h.cantrips[i], user, "Cantrip"))
		else:
			crow.add_child(Art.label("(empty)", 8, Color("6a6590")))
	if not h.boons.is_empty() or not h.curses.is_empty():
		_right.add_child(Art.label("Boons & curses", 9, Color("f1c40f")))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		_right.add_child(flow)
		for id in h.boons:
			var l := Art.icon_label("i_boon", Data.BOONS[id].name, 8, Color("fff07a"))
			l.tooltip_text = Art.words(Data.BOONS[id].desc)
			l.mouse_filter = MOUSE_FILTER_STOP
			flow.add_child(l)
		for id in h.curses:
			var l := Art.icon_label("i_curse", Data.CURSES[id].name, 8, Color("c88ae8"))
			l.tooltip_text = "Curse: " + Art.words(Data.CURSES[id].desc)
			l.mouse_filter = MOUSE_FILTER_STOP
			flow.add_child(l)


## The class passive, laid out like a skill tile (always on, no cost).
func _passive_tile(p: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.custom_minimum_size = Vector2(102, 24)
	row.mouse_filter = MOUSE_FILTER_STOP
	RichTip.attach(row, "%s\tPassive\n~Always on\n%s" % [p.name, p.desc])
	var frame := PanelContainer.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = Art.sprite("p_" + p.id if Art.SPRITES.has("p_" + p.id) else "s_passive")
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(icon)
	row.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(Art.label(p.name, 8, Color("eeeaff")))
	col.add_child(Art.label("Class passive", 6, Color("8a80c0")))
	for c in col.get_children():
		c.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(col)
	return row


func _ability_tile(id: String, user: Dictionary, tag: String) -> Control:
	var a := Data.ability(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.custom_minimum_size = Vector2(102, 24)
	row.mouse_filter = MOUSE_FILTER_STOP
	RichTip.attach(row, Rules.ability_tooltip(id, user, tag))
	var frame := PanelContainer.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = Art.ability_icon(id)
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(icon)
	row.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	var n := Art.label(a.name, 8, Color("eeeaff"))
	n.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(n)
	var t := Art.rich_label(tag + ("  " + Data.cost_text(a) if a.cost > 0 else ""), 6, Color("8a80c0"))
	col.add_child(t)
	row.add_child(col)
	return row


# ---------------------------------------------------------------- drag and drop widgets

## One bag or equipment slot.
class Slot extends Control:
	var inv  # the inventory screen (untyped: calls its helpers)
	var hero_id := -1
	var kind := "bag"
	var index := -1
	var slot := ""
	var id := ""
	var can_edit := false

	func setup(owner_inv, h: int, k: String, i: int, s: String, item: String, edit: bool) -> void:
		inv = owner_inv
		hero_id = h
		kind = k
		index = i
		slot = s
		id = item
		can_edit = edit
		custom_minimum_size = Vector2(30, 30)
		mouse_filter = MOUSE_FILTER_STOP
		if id != "":
			tooltip_text = inv.item_tooltip(id, Run.hero(h))
		elif kind == "equip":
			tooltip_text = "Empty %s slot" % slot

	func _make_custom_tooltip(for_text: String) -> Object:
		return RichTip.build(for_text) if id != "" else null

	func _selected() -> bool:
		var sel: Dictionary = inv._selected
		return sel.get("kind", "") == kind and sel.get("index", -1) == index and sel.get("slot", "") == slot

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("120f22"))
		var border := Color("f1c40f") if _selected() else (Color("8a80c0") if kind == "equip" else Color("4a4470"))
		draw_rect(r, border, false, 2.0 if _selected() else 1.0)
		if id != "":
			draw_texture_rect(Art.item_icon(id), Rect2(Vector2(7, 7), Vector2(16, 16)), false)
			if not Data.is_gear(id):
				var rc: Color = Art.RARITY_COLORS.get(Data.ITEM_RARITY.get(id, "common"), Color.WHITE)
				draw_rect(Rect2(2, size.y - 4, size.x - 4, 2), rc)
		elif kind == "equip":
			var ghost: String = {"weapon": "i_atk", "armor": "i_def", "trinket": "i_boon"}.get(slot, "")
			draw_texture_rect(Art.sprite(ghost), Rect2(Vector2(11, 11), Vector2(8, 8)), false, Color(1, 1, 1, 0.25))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if event.double_click and can_edit and id != "":
				# Double-click: quick equip / unequip.
				if kind == "bag" and Data.is_gear(id):
					Run.request_bag({"action": "equip", "hero": hero_id, "from": index})
				elif kind == "equip":
					Run.request_bag({"action": "unequip", "hero": hero_id, "slot": slot})
			else:
				inv.select(kind, index, slot)

	func _get_drag_data(_at: Vector2) -> Variant:
		if not can_edit or id == "":
			return null
		var prev := TextureRect.new()
		prev.texture = Art.item_icon(id)
		prev.size = Vector2(24, 24)
		prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		set_drag_preview(prev)
		return {"scrunge_item": true, "hero": hero_id, "kind": kind, "index": index, "slot": slot, "id": id}

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("scrunge_item", false) and not inv.drop_action(data, hero_id, kind, index, slot).is_empty()

	func _drop_data(_at: Vector2, data: Variant) -> void:
		var act: Dictionary = inv.drop_action(data, hero_id, kind, index, slot)
		if not act.is_empty():
			Run.request_bag(act)


## A hero tab that also accepts dropped items (= give to that hero).
class HeroTab extends Button:
	var inv  # the inventory screen
	var hero_id := -1

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("scrunge_item", false) and data.kind == "bag" and data.hero != hero_id \
			and inv.editable(Run.hero(data.hero))

	func _drop_data(_at: Vector2, data: Variant) -> void:
		Run.request_bag({"action": "give", "hero": data.hero, "from": data.index, "to_hero": hero_id})
