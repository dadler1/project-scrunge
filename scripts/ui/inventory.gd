extends Control
## Bag / character sheet overlay: a hero's look (wearing their gear), stats, equipment,
## skills, cantrips, items, boons and curses. Read-only; opened with the Bag button or I.
## Shows your own heroes first, and lets you peek at allies.

const Rules = preload("res://scripts/combat/combat_rules.gd")

var _hero_id := -1
var _tabs: HBoxContainer
var _left: VBoxContainer
var _right: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dim)
	var panel := Panel.new()
	panel.position = Vector2(16, 10)
	panel.size = Vector2(608, 340)
	add_child(panel)
	var title := Art.icon_label("i_bag", "Bag", 12, Color("f1c40f"))
	title.position = Vector2(10, 6)
	panel.add_child(title)
	_tabs = HBoxContainer.new()
	_tabs.position = Vector2(70, 5)
	_tabs.add_theme_constant_override("separation", 3)
	panel.add_child(_tabs)
	var close := Button.new()
	close.text = "Close"
	close.position = Vector2(548, 5)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	_left = VBoxContainer.new()
	_left.position = Vector2(10, 30)
	_left.size = Vector2(150, 300)
	_left.add_theme_constant_override("separation", 2)
	panel.add_child(_left)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(168, 30)
	scroll.size = Vector2(432, 302)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_right = VBoxContainer.new()
	_right.custom_minimum_size = Vector2(420, 0)
	_right.add_theme_constant_override("separation", 2)
	scroll.add_child(_right)
	var mine: Array = Run.heroes.filter(func(h): return h.owner == Net.my_id())
	_hero_id = (mine[0] if not mine.is_empty() else Run.heroes[0]).id if not Run.heroes.is_empty() else -1
	Run.changed.connect(_refresh)
	_refresh()
	close.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I):
		get_viewport().set_input_as_handled()
		queue_free()


func _refresh() -> void:
	for box in [_tabs, _left, _right]:
		for c in box.get_children():
			c.queue_free()
	var ordered: Array = Run.heroes.filter(func(h): return h.owner == Net.my_id()) + Run.heroes.filter(func(h): return h.owner != Net.my_id())
	for h in ordered:
		var b := Button.new()
		b.text = h.name
		b.toggle_mode = true
		b.button_pressed = h.id == _hero_id
		b.add_theme_font_size_override("font_size", 8)
		b.pressed.connect(func():
			_hero_id = h.id
			_refresh())
		_tabs.add_child(b)
	var h := Run.hero(_hero_id)
	if h.is_empty():
		return
	var s := Run.stats(h)
	var base: Dictionary = Data.CLASSES[h["class"]].stats
	# ---- left: portrait and stats
	var portrait := TextureRect.new()
	portrait.texture = Art.hero_sprite(h["class"], h.equipment)
	portrait.custom_minimum_size = Vector2(150, 80)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.flip_h = true
	_left.add_child(portrait)
	_left.add_child(Art.label("%s the %s" % [h.name, Data.CLASSES[h["class"]].name], 9, Color("f1c40f")))
	_left.add_child(Art.icon_label("i_hp", "HP %d / %d" % [h.hp, s.hp], 9, Art.HP_COLOR.lightened(0.3)))
	_left.add_child(Art.icon_label("i_gold", "%d gold" % h.gold, 9, Color("f1c40f")))
	var stat_icons := {"sp": "i_sp", "atk": "i_atk", "mag": "i_mag", "def": "i_def", "spd": "i_spd"}
	for k in ["sp", "atk", "mag", "def", "spd"]:
		var diff: int = s[k] - base[k]
		var txt := "%s %d" % [Data.STAT_NAMES[k], s[k]]
		if diff != 0:
			txt += "  (%s%d)" % ["+" if diff > 0 else "", diff]
		var row := Art.icon_label(stat_icons[k], txt, 9, Color("eeeaff") if diff == 0 else (Color("7ee081") if diff > 0 else Color("ff8a80")))
		row.tooltip_text = _stat_tip(k)
		_left.add_child(row)
	# ---- right: everything they carry
	_section("Equipment", "i_equipment")
	for slot in Data.SLOTS:
		var id: String = h.equipment.get(slot, "")
		if id == "":
			_line("%s: (empty)" % slot.capitalize(), Color("6a6590"))
		else:
			var eq: Dictionary = Data.EQUIPMENT[id]
			_line("%s: %s - %s%s" % [slot.capitalize(), eq.name, eq.desc, "  (not visible)" if slot == "trinket" else ""], Color("eeeaff"))
	_section("Skills", "i_skill")
	for id in h.skills:
		_ability_line(id, s, h)
	_section("Cantrips %d/%d" % [h.cantrips.size(), Data.MAX_CANTRIPS], "i_cantrip")
	if h.cantrips.is_empty():
		_line("None yet.", Color("6a6590"))
	for id in h.cantrips:
		_ability_line(id, s, h)
	_section("Items", "i_item")
	if h.items.is_empty():
		_line("None.", Color("6a6590"))
	var seen := {}
	for id in h.items:
		if seen.has(id):
			continue
		seen[id] = true
		var rarity: String = Data.ITEM_RARITY.get(id, "common")
		_ability_line(id, s, h, "x%d  (%s)" % [h.items.count(id), rarity], Art.RARITY_COLORS[rarity])
	if not h.boons.is_empty() or not h.curses.is_empty():
		_section("Boons & Curses", "i_boon")
		for id in h.boons:
			_line("%s - %s" % [Data.BOONS[id].name, Data.BOONS[id].desc], Color("fff07a"))
		for id in h.curses:
			_line("%s (curse) - %s" % [Data.CURSES[id].name, Data.CURSES[id].desc], Color("c88ae8"))


func _stat_tip(k: String) -> String:
	match k:
		"sp": return "Skill points. Skills and items cost SP; Meditate restores it."
		"atk": return "Physical power (strength). Scales weapon skills and counters."
		"mag": return "Magic power (intellect). Scales spells; needed to read old runes."
		"def": return "Toughness. Reduces every hit by half your DEF; Block removes more."
		"spd": return "Speed (dexterity). Acts earlier in a round; needed to disarm some traps."
	return ""


func _section(text: String, icon_id: String) -> void:
	var l := Art.icon_label(icon_id, text, 10, Color("f1c40f"))
	_right.add_child(l)


func _line(text: String, color: Color) -> void:
	var l := Art.label(text, 8, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(416, 0)
	_right.add_child(l)


func _ability_line(id: String, s: Dictionary, h: Dictionary, suffix := "", color := Color("eeeaff")) -> void:
	var a := Data.ability(id)
	var user := s.duplicate()
	user.max_hp = s.hp
	user.max_sp = s.sp
	_line("%s %s" % [a.name, suffix], color)
	var d := Art.label(Rules.describe_ability(id, user), 7, Color("b0a8e0"))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD
	d.custom_minimum_size = Vector2(416, 0)
	_right.add_child(d)
