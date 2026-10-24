extends Control
## [b]inventory.gd[/b]: Bag / character screen. Left: the hero's name, HP, coins and stats. Middle:
## the hero wearing their gear with the equipment slots around them (weapon by the hand, armor by
## the body, trinket at the neck), the 8-slot bag and the selected item's card in a box. Right:
## their abilities in two columns (class: 4 and a passive; weapon: 4 and a passive; empty slots are
## greyed-out boxes), cantrips, boons and curses. Out of combat you can manage your own heroes'
## bags: drag between bag slots to rearrange, drag gear onto its own equipment slot to equip (or
## back into the bag to unequip), drag an item onto another hero's tab to give it to them, or click
## a slot and use the buttons (Equip, Unequip, Give). Every change is a request to the host
## (Run.request_bag), which validates and syncs it.
##
## [b]Relationships:[/b] extends Control; opened by event_base.gd, path.gd and combat_ui.gd (the Bag
## button or I); changes go through Run.request_bag; uses Rules tooltips, RichTip and CloseX; holds the
## inner classes Slot and HeroTab.[br]
## [b]Functions:[/b] _ready, _unhandled_input, editable, _refresh, _build_left, _stat_row, _icon,
## _build_mid, _equip_slot, select, _selected_id, _show_details, _btn, item_name, item_tooltip,
## drop_action, _build_right, _heading, _empty_tile, _passive_tile, _action_tile.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")
const CloseX = preload("res://scripts/ui/close_x.gd")
const SLOT_SIZE := Vector2(30, 30)
const TILE_SIZE := Vector2(104, 24)  # an ability, passive or cantrip tile
const ABILITY_SLOTS := 4  # per column (class, weapon), then that column's passive
const DOLL_SIZE := Vector2(200, 82)  # the hero with the equipment slots around them
const AVATAR := 64.0

## The Bag spells stats out in full (elsewhere they keep their short forms).
const FULL_STAT_NAMES := {"mana": "Mana", "stamina": "Stamina", "dex": "Dexterity", "atk": "Attack",
	"int": "Intellect", "def": "Defense", "pres": "Physical Resistance", "mres": "Magic Resistance", "spd": "Speed"}

var _hero_id := -1
var _selected := {}  # {"kind": "bag"|"equip", "index": int, "slot": String}
var _tabs: HBoxContainer
var _left: VBoxContainer
var _mid: VBoxContainer
var _right: VBoxContainer
var _details: VBoxContainer
var _slots: Array = []  # the shown hero's Slots (so a selection only redraws them)


## [b]_ready[/b]() -> void[br]
## Dims the screen and builds the Bag's three columns and hero tabs; refreshes when the run
## changes.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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
	var close := CloseX.new()
	close.position = Vector2(panel.size.x - CloseX.SIZE.x - 6, 4)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	_left = VBoxContainer.new()
	_left.position = Vector2(10, 34)
	_left.size = Vector2(150, 302)
	_left.add_theme_constant_override("separation", 3)
	panel.add_child(_left)
	_mid = VBoxContainer.new()
	_mid.position = Vector2(170, 34)
	_mid.size = Vector2(DOLL_SIZE.x, 304)
	_mid.add_theme_constant_override("separation", 3)
	panel.add_child(_mid)
	_right = VBoxContainer.new()
	_right.position = Vector2(382, 34)
	_right.size = Vector2(2 * TILE_SIZE.x + 6, 302)
	_right.add_theme_constant_override("separation", 3)
	panel.add_child(_right)
	var mine: Array = Run.heroes.filter(func(h): return h.owner == Net.my_id())
	if not Run.heroes.is_empty():
		_hero_id = (mine[0] if not mine.is_empty() else Run.heroes[0]).id
	Run.changed.connect(_refresh)
	_refresh()


## [b]_unhandled_input[/b](event: InputEvent) -> void[br]
## Esc or I closes the Bag.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] none.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I):
		get_viewport().set_input_as_handled()
		queue_free()


## [b]editable[/b](h: Dictionary) -> bool[br]
## Whether this player may change this hero's bag right now (their own hero, not mid-fight or
## mid-QTE).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] bool: true if it can be changed
func editable(h: Dictionary) -> bool:
	return not h.is_empty() and h.owner == Net.my_id() and not Run.bag_locked()


## [b]_refresh[/b]() -> void[br]
## Rebuilds the tabs and the three columns for the shown hero (your heroes first).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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
	_slots = []
	if h.is_empty():
		return
	_build_left(h)
	_build_mid(h)
	_build_right(h)


# ---------------------------------------------------------------- left: look and stats

## [b]_build_left[/b](h: Dictionary) -> void[br]
## The left column: the hero's name, HP bar, coins (every kind, even at 0) and the stat table (base
## value and bonuses).[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
func _build_left(h: Dictionary) -> void:
	var s := Run.stats(h)
	var base: Dictionary = Data.CLASSES[h["class"]].stats
	_left.add_child(Art.label("%s the %s" % [h.name, Data.CLASSES[h["class"]].name], 9, Color("f1c40f")))
	# HP as a bar, coins, then the stats in a framed table: icon, name, value (and the bonus or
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
	_left.add_child(Art.coin_row(h.coins, 8, true))
	var w: Dictionary = Data.EQUIPMENT.get(h.equipment.weapon, {})
	# POW is hidden: the ATK tooltip splits ATK into "weapon" and "strength".
	var from_strength := int(round(s.pow * Data.WEAPON_SPEEDS.get(w.get("speed", ""), 0.5)))
	var formula := "%d from your weapon + %d from strength%s" % [w.get("dmg", 0), from_strength,
		"" if s.atk == w.get("dmg", 0) + from_strength else " (with boons and curses: %d)" % s.atk]
	var icons := {"mana": "i_mana", "stamina": "i_stamina", "dex": "i_dex", "atk": "i_atk", "int": "i_mag", "def": "i_dodge", "pres": "i_def", "mres": "i_ward", "spd": "i_spd"}
	var table := PanelContainer.new()
	table.add_theme_stylebox_override("panel", Art.box(Color("15122a"), Color("3a3560"), 1, 3))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	table.add_child(rows)
	var n := 0
	for group in [["mana", "stamina"], ["dex", "atk", "int"], ["def", "pres", "mres"], ["spd"]]:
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


## [b]_stat_row[/b](icon: Texture2D, stat_name: String, value: int, diff: int, tip: String, shaded:
## bool) -> Control[br]
## One row of the stat table: icon, name, value right-aligned, then any bonus (+2) or penalty.[br]
## [b]Inputs:[/b][br]
## - [param icon] (Texture2D): the stat's icon[br]
## - [param stat_name] (String): its name[br]
## - [param value] (int): its current value[br]
## - [param diff] (int): its bonus (+) or penalty (-) against the class's base[br]
## - [param tip] (String): the tooltip[br]
## - [param shaded] (bool): whether the row gets a faint band[br]
## [b]Outputs:[/b] Control: the row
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


## [b]_icon[/b](tex: Texture2D) -> TextureRect[br]
## A small icon (8x8, ignores the mouse).[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the icon[br]
## [b]Outputs:[/b] TextureRect: the TextureRect
func _icon(tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(8, 8)
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	t.mouse_filter = MOUSE_FILTER_IGNORE
	return t


# ---------------------------------------------------------------- middle: gear and bag

## [b]_build_mid[/b](h: Dictionary) -> void[br]
## The middle column: the hero wearing their gear with the equipment slots around them, the 8 bag
## slots and the selected item's card.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
func _build_mid(h: Dictionary) -> void:
	var can := editable(h)
	# The hero faces left (like in combat): the weapon slot by the hand on the left, armor by the
	# body on the right, the trinket at the neck above it.
	var doll := Control.new()
	doll.custom_minimum_size = DOLL_SIZE
	_mid.add_child(doll)
	var stand := Panel.new()
	stand.position = Vector2((DOLL_SIZE.x - AVATAR) / 2.0 - 4, 0)
	stand.size = Vector2(AVATAR + 8, AVATAR + 8)
	stand.add_theme_stylebox_override("panel", Art.box(Color("15122a"), Color("3a3560"), 1, 0))
	stand.mouse_filter = MOUSE_FILTER_IGNORE
	doll.add_child(stand)
	var avatar := TextureRect.new()
	avatar.texture = Art.hero_sprite(h["class"], h.equipment)
	avatar.position = stand.position + Vector2(4, 4)
	avatar.size = Vector2(AVATAR, AVATAR)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.flip_h = true
	avatar.mouse_filter = MOUSE_FILTER_IGNORE
	doll.add_child(avatar)
	var left_x := stand.position.x - SLOT_SIZE.x - 10
	var right_x := stand.position.x + stand.size.x + 10
	_equip_slot(doll, h, can, "weapon", Vector2(left_x, 22))
	_equip_slot(doll, h, can, "trinket", Vector2(right_x, 0))
	_equip_slot(doll, h, can, "armor", Vector2(right_x, 43))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	_mid.add_child(grid)
	for i in h.bag.size():
		var sl := Slot.new()
		sl.setup(self, h.id, "bag", i, "", h.bag[i], can)
		grid.add_child(sl)
		_slots.append(sl)
	# The selected item's card fills the rest of the column (scrolling if it's ever too tall).
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_mid.add_child(scroll)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 2)
	_details.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_details)
	_show_details(h)


## [b]_equip_slot[/b](doll: Control, h: Dictionary, can: bool, slot: String, at: Vector2) -> void[br]
## One equipment slot beside the hero, with its name under it.[br]
## [b]Inputs:[/b][br]
## - [param doll] (Control): the paper doll it goes on[br]
## - [param h] (Dictionary): the hero[br]
## - [param can] (bool): whether the bag can be changed[br]
## - [param slot] (String): weapon, armor or trinket[br]
## - [param at] (Vector2): where the slot goes on the doll[br]
## [b]Outputs:[/b] none.
func _equip_slot(doll: Control, h: Dictionary, can: bool, slot: String, at: Vector2) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.position = at - Vector2(8, 0)
	col.size = Vector2(SLOT_SIZE.x + 16, 0)
	doll.add_child(col)
	var sl := Slot.new()
	sl.setup(self, h.id, "equip", -1, slot, h.equipment.get(slot, ""), can)
	sl.size_flags_horizontal = SIZE_SHRINK_CENTER
	col.add_child(sl)
	_slots.append(sl)
	var l := Art.label(slot.capitalize(), 6, Color("8a80c0"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)


## [b]select[/b](kind: String, index: int, slot: String) -> void[br]
## Selects a slot: its card shows under the bag. Only the slots' frames and the card change (the
## slots stay, so a click can still turn into a drag).[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): "bag" or "equip"[br]
## - [param index] (int): the bag slot[br]
## - [param slot] (String): the equipment slot[br]
## [b]Outputs:[/b] none.
func select(kind: String, index: int, slot: String) -> void:
	_selected = {"kind": kind, "index": index, "slot": slot}
	for sl in _slots:
		if is_instance_valid(sl):
			sl.queue_redraw()
	if is_instance_valid(_details):
		for c in _details.get_children():
			c.queue_free()
		_show_details(Run.hero(_hero_id))


## [b]_selected_id[/b](h: Dictionary) -> String[br]
## What's in the selected slot.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] String: the item or gear id, or ""
func _selected_id(h: Dictionary) -> String:
	match _selected.get("kind", ""):
		"bag":
			var i: int = _selected.index
			return h.bag[i] if i >= 0 and i < h.bag.size() else ""
		"equip":
			return h.equipment.get(_selected.slot, "")
	return ""


## [b]_show_details[/b](h: Dictionary) -> void[br]
## Shows the selected item's card and its buttons (Equip, Unequip, Give) in a framed box, or a hint
## when nothing is selected.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
func _show_details(h: Dictionary) -> void:
	var id := _selected_id(h)
	if id == "":
		var hint := "Click a slot for details. Drag to rearrange, equip, unequip, or onto a hero's tab to give."
		var l := Art.label(hint, 7, Color("8a80c0"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(DOLL_SIZE.x, 0)
		_details.add_child(l)
		return
	# The card in a box, so it's clearly the selected item's.
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Art.box(Color("15122a"), Color("f1c40f").darkened(0.35), 1, 4))
	_details.add_child(box)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 3)
	box.add_child(inner)
	inner.add_child(RichTip.build(item_tooltip(id, h), DOLL_SIZE.x - 10.0, true))
	if not editable(h):
		return
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 3)
	row.add_theme_constant_override("v_separation", 3)
	inner.add_child(row)
	if _selected.kind == "bag":
		var i: int = _selected.index
		if Data.is_gear(id):
			row.add_child(_btn("Equip", {"action": "equip", "hero": h.id, "from": i}))
		for other in Run.heroes:
			if other.id != h.id:
				row.add_child(_btn("Give to %s" % other.name, {"action": "give", "hero": h.id, "from": i, "to_hero": other.id}))
	else:
		row.add_child(_btn("Unequip", {"action": "unequip", "hero": h.id, "slot": _selected.slot}, not h.bag.has("")))


## [b]_btn[/b](text: String, payload: Dictionary, disabled: bool) -> Button[br]
## A small button that sends a bag change to Run.request_bag.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): its label[br]
## - [param payload] (Dictionary): the change (see Run.request_bag)[br]
## - [param disabled] (bool) (optional, default false): whether it's greyed out[br]
## [b]Outputs:[/b] Button: the button
func _btn(text: String, payload: Dictionary, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.add_theme_font_size_override("font_size", 8)
	b.pressed.connect(func():
		if payload.action == "give":
			_selected = {}
		Run.request_bag(payload))
	return b


## [b]item_name[/b](id: String) -> String[br]
## An item's name for the Bag.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] String: the gear's name, or the item's name with its rarity
func item_name(id: String) -> String:
	if Data.is_gear(id):
		return Data.EQUIPMENT[id].name
	return "%s (%s)" % [Data.action(id).name, Data.ITEM_RARITY.get(id, "common")]


## [b]item_tooltip[/b](id: String, h: Dictionary) -> String[br]
## Organized tooltip (RichTip markup) for a bag or equipment item.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## - [param h] (Dictionary): the hero (for the numbers)[br]
## [b]Outputs:[/b] String: the card, ending with what it's worth in trade
func item_tooltip(id: String, h: Dictionary) -> String:
	var sells := "\n~Worth about %s in trade." % Art.money(Data.trade_value(id))
	if Data.is_gear(id):
		return Rules.gear_tooltip(id) + sells
	var user := Run.stats(h)
	user.max_hp = user.hp
	user.max_mana = user.mana
	return Rules.action_tooltip(id, user) + sells


## [b]drop_action[/b](data: Dictionary, target_hero: int, kind: String, index: int, slot: String) ->
## Dictionary[br]
## What a drag from `data` onto a slot would do (the host checks it again): bag to bag swaps, gear
## onto its own equipment slot equips (never onto another kind's slot), equipped gear onto an empty
## bag slot unequips, or onto gear of the same kind swaps them.[br]
## [b]Inputs:[/b][br]
## - [param data] (Dictionary): the dragged slot[br]
## - [param target_hero] (int): the hero whose slot it's dropped on[br]
## - [param kind] (String): that slot's kind[br]
## - [param index] (int): its bag index[br]
## - [param slot] (String): its equipment slot[br]
## [b]Outputs:[/b] Dictionary: the Run.request_bag payload, or {} when the drop isn't allowed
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
	if data.kind == "equip" and kind == "bag" and Data.is_gear(src.bag[index]) and Data.EQUIPMENT[src.bag[index]].slot == data.slot:
		return {"action": "equip", "hero": data.hero, "from": index}  # swap: that gear goes on, this comes off
	return {}


# ---------------------------------------------------------------- right: abilities and cantrips

## [b]_build_right[/b](h: Dictionary) -> void[br]
## The right column: the abilities in two columns, the class's on the left and the weapon's on the
## right, each with ABILITY_SLOTS ability slots and a passive slot (evolved abilities marked; empty
## slots are greyed-out boxes), then the cantrips (empty slots the same), boons and curses.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
func _build_right(h: Dictionary) -> void:
	var s := Run.stats(h)
	var user := s.duplicate()
	user.max_hp = s.hp
	user.max_mana = s.mana
	var base := Run.base_abilities(h)
	var abilities := Run.abilities(h)
	var wt: String = Run.weapon_type(h)
	var n_class: int = Data.CLASSES[h["class"]].abilities.size()
	var heads := HBoxContainer.new()
	heads.add_theme_constant_override("separation", 6)
	_right.add_child(heads)
	for t in ["%s abilities" % Data.CLASSES[h["class"]].name, "%s abilities" % Data.WEAPON_TYPES[wt].name]:
		var l := _heading(t)
		l.custom_minimum_size.x = TILE_SIZE.x
		heads.add_child(l)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	_right.add_child(grid)
	var cols := [[], []]  # tiles for the class column and the weapon column
	for i in abilities.size():
		var from: String = ["Class basic", "Class special"][i] if i < n_class else Data.WEAPON_TYPES[wt].name + " ability"
		var evolved: bool = abilities[i] != base[i]
		cols[0 if i < n_class else 1].append(_action_tile(abilities[i], user, "%s%s" % [from, ", evolved" if evolved else ""]))
	for c in cols:
		while c.size() < ABILITY_SLOTS:
			c.append(_empty_tile())
	var passive: Dictionary = Data.CLASSES[h["class"]].get("passive", {})
	cols[0].append(_passive_tile(passive) if not passive.is_empty() else _empty_tile())
	var w_passive: Dictionary = Data.WEAPON_TYPES[wt].get("passive", {})
	cols[1].append(_passive_tile(w_passive, "Weapon passive") if not w_passive.is_empty() else _empty_tile())
	for row in ABILITY_SLOTS + 1:
		grid.add_child(cols[0][row])
		grid.add_child(cols[1][row])
	_right.add_child(_heading("Cantrips"))
	var crow := GridContainer.new()
	crow.columns = 2
	crow.add_theme_constant_override("h_separation", 6)
	crow.add_theme_constant_override("v_separation", 3)
	_right.add_child(crow)
	for i in Data.MAX_CANTRIPS:
		crow.add_child(_action_tile(h.cantrips[i], user, "Cantrip") if i < h.cantrips.size() else _empty_tile())
	if not h.boons.is_empty() or not h.curses.is_empty():
		_right.add_child(_heading("Boons & curses"))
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


## [b]_heading[/b](text: String) -> Label[br]
## A section heading in the Bag.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the heading[br]
## [b]Outputs:[/b] Label: the label
func _heading(text: String) -> Label:
	return Art.label(text, 9, Color("f1c40f"))


## [b]_empty_tile[/b]() -> Control[br]
## An empty ability, passive or cantrip slot: a greyed-out box, nothing in or beside it.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Control: the box
func _empty_tile() -> Control:
	var p := Panel.new()
	p.custom_minimum_size = TILE_SIZE
	p.add_theme_stylebox_override("panel", Art.box(Color("17142a"), Color("2a2645"), 1, 0))
	p.mouse_filter = MOUSE_FILTER_IGNORE
	return p


## [b]_passive_tile[/b](p: Dictionary, tag: String) -> Control[br]
## A passive, laid out like an ability tile (always on, no cost).[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the passive ({"id", "name", "desc"})[br]
## - [param tag] (String) (optional, default "Class passive"): where it comes from[br]
## [b]Outputs:[/b] Control: the tile
func _passive_tile(p: Dictionary, tag := "Class passive") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.custom_minimum_size = TILE_SIZE
	row.mouse_filter = MOUSE_FILTER_STOP
	RichTip.attach(row, "%s\tPassive\n~Always on\n%s" % [p.name, p.desc])
	var frame := PanelContainer.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = Art.sprite("p_" + p.id if Art.has_sprite("p_" + p.id) else "s_passive")
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(icon)
	row.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(Art.label(p.name, 8, Color("eeeaff")))
	col.add_child(Art.label(tag, 6, Color("8a80c0")))
	for c in col.get_children():
		c.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(col)
	return row


## [b]_action_tile[/b](id: String, user: Dictionary, tag: String) -> Control[br]
## An ability or cantrip as a small tile: icon, name, its tag and cost; the full card on hover.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## - [param user] (Dictionary): the hero's stats[br]
## - [param tag] (String): where it comes from (Class basic, Sword ability, Cantrip...)[br]
## [b]Outputs:[/b] Control: the tile
func _action_tile(id: String, user: Dictionary, tag: String) -> Control:
	var a := Data.action(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.custom_minimum_size = TILE_SIZE
	row.mouse_filter = MOUSE_FILTER_STOP
	RichTip.attach(row, Rules.action_tooltip(id, user, tag))
	var frame := PanelContainer.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = Art.action_icon(id)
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

## [b]Slot[/b]: One bag or equipment slot.
##
## [b]Relationships:[/b] extends Control; made by the Bag for every bag and equipment slot; asks the
## Bag (drop_action, editable) what drags do.[br]
## [b]Functions:[/b] setup, _make_custom_tooltip, _selected, _draw, _gui_input, _get_drag_data,
## _can_drop_data, _drop_data.
class Slot extends Control:
	var inv  # the inventory screen (untyped: calls its helpers)
	var hero_id := -1
	var kind := "bag"
	var index := -1
	var slot := ""
	var id := ""
	var can_edit := false

	## [b]setup[/b](owner_inv: Variant, h: int, k: String, i: int, s: String, item: String, edit:
	## bool) -> void[br]
	## Sets which slot this is and what's in it.[br]
	## [b]Inputs:[/b][br]
	## - [param owner_inv] (Variant): the Bag screen[br]
	## - [param h] (int): the hero's id[br]
	## - [param k] (String): "bag" or "equip"[br]
	## - [param i] (int): the bag index[br]
	## - [param s] (String): the equipment slot[br]
	## - [param item] (String): what's in it ("" for empty)[br]
	## - [param edit] (bool): whether it can be changed[br]
	## [b]Outputs:[/b] none.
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

	## [b]_make_custom_tooltip[/b](for_text: String) -> Object[br]
	## Godot's hook for this slot's tooltip: the item's organized card.[br]
	## [b]Inputs:[/b][br]
	## - [param for_text] (String): the tooltip text (RichTip markup)[br]
	## [b]Outputs:[/b] Object: the tooltip's content, or null for an empty slot
	func _make_custom_tooltip(for_text: String) -> Object:
		return RichTip.build(for_text) if id != "" else null

	## [b]_selected[/b]() -> bool[br]
	## Whether this slot is the one selected in the Bag.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] bool: true if it is
	func _selected() -> bool:
		var sel: Dictionary = inv._selected
		return sel.get("kind", "") == kind and sel.get("index", -1) == index and sel.get("slot", "") == slot

	## [b]_draw[/b]() -> void[br]
	## Draws the slot's frame (gold when selected) and its item's icon.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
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

	## [b]_gui_input[/b](event: InputEvent) -> void[br]
	## A click selects the slot; a double-click equips or unequips at once.[br]
	## [b]Inputs:[/b][br]
	## - [param event] (InputEvent): the input event[br]
	## [b]Outputs:[/b] none.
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

	## [b]_get_drag_data[/b](_at: Vector2) -> Variant[br]
	## Starts dragging the slot's item, with its icon under the mouse.[br]
	## [b]Inputs:[/b][br]
	## - [param _at] (Vector2): where the mouse is (unused)[br]
	## [b]Outputs:[/b] Variant: the drag data, or null when it can't be dragged
	func _get_drag_data(_at: Vector2) -> Variant:
		if not can_edit or id == "":
			return null
		var prev := TextureRect.new()
		prev.texture = Art.item_icon(id)
		prev.size = Vector2(24, 24)
		prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		set_drag_preview(prev)
		return {"scrunge_item": true, "hero": hero_id, "kind": kind, "index": index, "slot": slot, "id": id}

	## [b]_can_drop_data[/b](_at: Vector2, data: Variant) -> bool[br]
	## Whether a dragged item may drop here (see drop_action).[br]
	## [b]Inputs:[/b][br]
	## - [param _at] (Vector2): where the mouse is (unused)[br]
	## - [param data] (Variant): what's being dragged ({"scrunge_item", "hero", "kind", "index",
	##   "slot", "id"})[br]
	## [b]Outputs:[/b] bool: true if it can
	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("scrunge_item", false) and not inv.drop_action(data, hero_id, kind, index, slot).is_empty()

	## [b]_drop_data[/b](_at: Vector2, data: Variant) -> void[br]
	## Drops the dragged item here (a swap, equip or unequip through Run.request_bag).[br]
	## [b]Inputs:[/b][br]
	## - [param _at] (Vector2): where the mouse is (unused)[br]
	## - [param data] (Variant): what's being dragged ({"scrunge_item", "hero", "kind", "index",
	##   "slot", "id"})[br]
	## [b]Outputs:[/b] none.
	func _drop_data(_at: Vector2, data: Variant) -> void:
		var act: Dictionary = inv.drop_action(data, hero_id, kind, index, slot)
		if not act.is_empty():
			Run.request_bag(act)


## [b]HeroTab[/b]: A hero tab that also accepts dropped items (= give to that hero).
##
## [b]Relationships:[/b] extends Button; the Bag's hero tabs; dropping a bag item on another hero's
## tab gives it to them.[br]
## [b]Functions:[/b] _can_drop_data, _drop_data.
class HeroTab extends Button:
	var inv  # the inventory screen
	var hero_id := -1

	## [b]_can_drop_data[/b](_at: Vector2, data: Variant) -> bool[br]
	## Whether a dragged bag item can be given to this tab's hero.[br]
	## [b]Inputs:[/b][br]
	## - [param _at] (Vector2): where the mouse is (unused)[br]
	## - [param data] (Variant): what's being dragged ({"scrunge_item", "hero", "kind", "index",
	##   "slot", "id"})[br]
	## [b]Outputs:[/b] bool: true if it can
	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("scrunge_item", false) and data.kind == "bag" and data.hero != hero_id \
			and inv.editable(Run.hero(data.hero))

	## [b]_drop_data[/b](_at: Vector2, data: Variant) -> void[br]
	## Gives the dragged bag item to this tab's hero.[br]
	## [b]Inputs:[/b][br]
	## - [param _at] (Vector2): where the mouse is (unused)[br]
	## - [param data] (Variant): what's being dragged ({"scrunge_item", "hero", "kind", "index",
	##   "slot", "id"})[br]
	## [b]Outputs:[/b] none.
	func _drop_data(_at: Vector2, data: Variant) -> void:
		Run.request_bag({"action": "give", "hero": data.hero, "from": data.index, "to_hero": hero_id})
