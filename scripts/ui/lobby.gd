extends Control
## [b]lobby.gd[/b]: Party Setup (single player) / Co-op Lobby. A row of class icons on top: clicking
## one picks it for your hero and outlines it in your colour (other players' picks show in theirs).
## The big panel below shows your hero's class: the hero wearing the starting gear with HP, Mana and
## Stamina under them, the stats, its two class abilities and passive, and the starting items you
## take, worth up to Data.KIT_BUDGET points (see Data.kit_problem). Every stat is a bar measured
## against the highest any class has, so clicking between classes shows how they compare (gear
## bonuses in green). The back arrow (bottom-left) leaves; the host's forward arrow starts the run.
##
## [b]Relationships:[/b] extends Control; the lobby scene, opened by main_menu.gd; reads and changes
## Net's roster (request_class, request_kit, start_run); reads Progress (unlocked items) and Data
## (classes, kit points); uses NextArrow and RichTip; holds the inner classes _ClassIcon, _Pips
## and _StatBar.[br]
## [b]Functions:[/b] _ready, _autostart, _mine, _refresh, _build_party, _worn, _build_panel,
## _build_items, _item_tile, _toggle_item, _pick_class, _stat_row, _class_max, _tile.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")
const NextArrow = preload("res://scripts/ui/next_arrow.gd")

const STAT_ICONS := {"hp": "i_hp", "mana": "i_mana", "stamina": "i_stamina", "dex": "i_dex", "int": "i_mag", "def": "i_dodge",
	"pres": "i_def", "mres": "i_ward", "spd": "i_spd"}
const RESOURCES := ["hp", "mana", "stamina"]
const STATS := ["dex", "int", "def", "pres", "mres", "spd"]
const STAT_FULL := {"dex": "Dexterity", "int": "Intellect", "def": "Defense", "pres": "Phys. Resist", "mres": "Magic Resist",
	"spd": "Speed"}
const ICON := Vector2(52, 52)
const HERO := Vector2(72, 72)  # the hero in the class panel
const BAR := Vector2(60, 6)  # a stat's bar
const ITEM_TILE := Vector2(36, 34)
const MUTED := Color("8a80c0")
const STAT_COLORS := {"hp": Color("d83a3a"), "mana": Color("3d7cf0"), "stamina": Color("6fbf3a"), "dex": Color("ff9a3c"),
	"int": Color("b267d6"), "def": Color("7fd8e8"), "pres": Color("c8d0dc"), "mres": Color("a58cff"), "spd": Color("f1c40f")}

var _classes: HBoxContainer
var _panel: Panel
var _info: Label
var _party: HBoxContainer
var _start: NextArrow
var _waiting: Label
var _note: Label  # why the last item click didn't go through


## [b]_ready[/b]() -> void[br]
## Builds the screen: backdrop, title and connection info, the class icons, the class panel, the
## back arrow, the party row and the start arrow; then follows the roster and, with --autostart,
## starts the run.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(1)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.08, 0.45)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)

	var title := Art.label("Party Setup" if Net.mode == Net.Mode.SINGLE else "Co-op Lobby", 16, Color("f1c40f"))
	title.position = Vector2(12, 4)
	add_child(title)
	_info = Art.label("", 7, Color("b0a8e0"))
	_info.position = Vector2(150, 8)
	_info.size = Vector2(478, 20)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_info)

	_classes = HBoxContainer.new()
	_classes.position = Vector2(0, 30)
	_classes.size = Vector2(640, ICON.y)
	_classes.alignment = BoxContainer.ALIGNMENT_CENTER
	_classes.add_theme_constant_override("separation", 14)
	add_child(_classes)
	for c in Data.CLASS_ORDER:
		var icon := _ClassIcon.new()
		icon.cls = c
		icon.picked.connect(_pick_class)
		_classes.add_child(icon)

	_panel = Panel.new()
	_panel.position = Vector2(8, 96)
	_panel.size = Vector2(624, 172)  # fits the class: the hero, stats, abilities and the item picker
	add_child(_panel)

	var back := NextArrow.new()
	back.back = true
	back.tooltip_text = "Leave"
	back.pressed.connect(Net.leave)
	add_child(back)
	_party = HBoxContainer.new()
	_party.position = Vector2(NextArrow.BACK_RECT.end.x + 10, NextArrow.RECT.position.y + 4)
	_party.add_theme_constant_override("separation", 12)
	add_child(_party)
	_start = NextArrow.new()
	_start.pressed.connect(Net.start_run)
	add_child(_start)
	_start.tooltip_text = "Start the run"
	_waiting = Art.label("Waiting for the host to start...", 8, MUTED)
	_waiting.position = Vector2(380, NextArrow.RECT.position.y + 8)
	_waiting.size = Vector2(250, 12)
	_waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_waiting)

	Net.roster_changed.connect(_refresh)
	_refresh()

	if (Net.autoplay or Net.args.has("autostart")) and Net.is_host():
		_autostart()


## [b]_autostart[/b]() -> void[br]
## Tests: waits until --players heroes have joined, then starts the run.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _autostart() -> void:
	var want := int(Net.args.get("players", "1"))
	while is_inside_tree() and Net.heroes.size() < want:
		await get_tree().create_timer(0.2).timeout
	if is_inside_tree():
		await get_tree().create_timer(0.5).timeout
		Net.start_run()


## [b]_mine[/b]() -> Dictionary[br]
## My hero in the roster (empty until the host has added it).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: my hero's roster entry, or {} before the host added it
func _mine() -> Dictionary:
	for h in Net.heroes:
		if h.owner == Net.my_id():
			return h
	return {}


## [b]_refresh[/b]() -> void[br]
## Redraws everything from the roster: connection info, who picked which class, the start arrow
## (host) or "waiting" line, the party row and my hero's panel.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _refresh() -> void:
	match Net.mode:
		Net.Mode.HOST:
			var ips := Array(IP.get_local_addresses()).filter(
				func(a): return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"))
			_info.text = "Hosting on port %d. Friends join with your IP: %s\n(Over the internet, forward UDP port %d or use Tailscale/ZeroTier.)" % [
				Net.DEFAULT_PORT, ", ".join(ips), Net.DEFAULT_PORT]
		Net.Mode.CLIENT:
			_info.text = "Connected."
		_:
			_info.text = ""
	var mine := _mine()
	for icon in _classes.get_children():
		icon.owners = Net.heroes.filter(func(h): return h["class"] == icon.cls).map(func(h): return h.owner)
		icon.mine = not mine.is_empty() and mine["class"] == icon.cls
		icon.queue_redraw()
	_start.visible = Net.is_host()
	_start.set_enabled(not Net.heroes.is_empty())
	_waiting.visible = not Net.is_host()
	_build_party()
	_build_panel(mine)


## [b]_build_party[/b]() -> void[br]
## Co-op: everyone's hero along the bottom, named in their player's colour.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _build_party() -> void:
	for c in _party.get_children():
		c.queue_free()
	if Net.mode == Net.Mode.SINGLE:
		return
	for h in Net.heroes:
		var tr := TextureRect.new()
		tr.texture = Art.hero_sprite(h["class"], _worn(h.get("kit", [])))
		tr.custom_minimum_size = Vector2(16, 16)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.flip_h = true
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		row.add_child(tr)
		row.add_child(Art.label(h.name + (" (you)" if h.owner == Net.my_id() else ""), 8, Net.peer_color(h.owner)))
		_party.add_child(row)


## [b]_worn[/b](kit: Array) -> Dictionary[br]
## The gear a kit puts on the hero (the first piece for each slot), for their sprite.[br]
## [b]Inputs:[/b][br]
## - [param kit] (Array): the starting item ids[br]
## [b]Outputs:[/b] Dictionary: {slot: gear id} for the gear that gets worn
static func _worn(kit: Array) -> Dictionary:
	var gear := {}
	for id in kit:
		var slot: String = Data.EQUIPMENT.get(id, {}).get("slot", "")
		if slot != "" and not gear.has(slot):
			gear[slot] = id
	return gear


## [b]_build_panel[/b](h: Dictionary) -> void[br]
## Fills the class panel for my hero: name and blurb, the hero wearing the kit with HP, Mana and
## Stamina bars under them, the stat bars, abilities and passive, then the item picker.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): my hero's roster entry[br]
## [b]Outputs:[/b] none.
func _build_panel(h: Dictionary) -> void:
	for c in _panel.get_children():
		c.queue_free()
	if h.is_empty():
		return
	var cls: Dictionary = Data.CLASSES[h["class"]]
	var kit: Array = h.get("kit", cls.kit)
	var worn := _worn(kit)
	var bonus := {}
	for id in worn.values():
		for k in Data.EQUIPMENT[id].stats:
			bonus[k] = bonus.get(k, 0) + Data.EQUIPMENT[id].stats[k]

	var name := Art.label(cls.name, 14, Color("f1c40f"))
	name.position = Vector2(10, 4)
	_panel.add_child(name)
	var desc := Art.label(cls.desc, 8, Color("d0c8f0"))
	desc.position = Vector2(110, 10)
	_panel.add_child(desc)

	# The hero as they'd start, wearing the kit's gear, with HP, Mana and Stamina stacked under them.
	var hero := TextureRect.new()
	hero.texture = Art.hero_sprite(h["class"], worn)
	hero.position = Vector2(14, 30)
	hero.size = HERO
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.flip_h = true
	_panel.add_child(hero)
	var res := VBoxContainer.new()
	res.position = Vector2(10, hero.position.y + HERO.y + 6)
	res.add_theme_constant_override("separation", 4)
	_panel.add_child(res)
	for k in RESOURCES:
		res.add_child(_stat_row(k, cls.stats[k], bonus.get(k, 0), ""))

	# The stats, one bar each (names beside them).
	var stats := VBoxContainer.new()
	stats.position = Vector2(104, 30)
	stats.add_theme_constant_override("separation", 5)
	_panel.add_child(stats)
	stats.add_child(Art.label("Stats", 9, Color("f1c40f")))
	for k in STATS:
		stats.add_child(_stat_row(k, cls.stats[k], bonus.get(k, 0), STAT_FULL[k]))

	# Ability panel: basic, special, passive.
	var abilities := VBoxContainer.new()
	abilities.position = Vector2(250, 30)
	abilities.custom_minimum_size = Vector2(118, 0)
	abilities.add_theme_constant_override("separation", 4)
	_panel.add_child(abilities)
	abilities.add_child(Art.label("Abilities", 9, Color("f1c40f")))
	var user: Dictionary = Run.stats({"class": h["class"], "equipment": worn, "boons": [], "curses": []})
	user.max_hp = user.hp
	user.max_mana = user.mana
	for i in 2:
		var id: String = cls.abilities[i]
		var tag: String = ["Basic ability", "Special ability"][i]
		abilities.add_child(_tile(Art.action_icon(id), Data.action(id).name, tag, Rules.action_tooltip(id, user, tag)))
	var p: Dictionary = cls.passive
	abilities.add_child(_tile(Art.sprite("p_" + p.id if Art.has_sprite("p_" + p.id) else "s_passive"), p.name, "Passive",
		"%s\tPassive\n~Always on\n%s" % [p.name, p.desc]))

	_build_items(h, kit)


## [b]_build_items[/b](h: Dictionary, kit: Array) -> void[br]
## Item selection panel: every starting item as a tile with its cost in pips; click to take it or
## put it back. Locked ones are dark, with their unlock goal on hover.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): my hero's roster entry[br]
## - [param kit] (Array): the starting item ids taken[br]
## [b]Outputs:[/b] none.
func _build_items(h: Dictionary, kit: Array) -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(374, 30)
	box.custom_minimum_size = Vector2(242, 0)
	box.add_theme_constant_override("separation", 3)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(Art.label("Starting items", 9, Color("f1c40f")))
	var budget := _Pips.new()
	budget.total = Data.KIT_BUDGET
	budget.filled = Data.kit_points(kit)
	budget.big = true
	budget.size_flags_vertical = SIZE_SHRINK_CENTER
	budget.tooltip_text = "Points: %d of %d spent. Take any items that fit; only one of each, and only one powerful item (%d+ points)." % [
		Data.kit_points(kit), Data.KIT_BUDGET, Data.KIT_POWERFUL]
	head.add_child(budget)
	box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 3)
	box.add_child(grid)
	var pool := Progress.kit_pool()
	for id in Data.KIT_POINTS:
		grid.add_child(_item_tile(h, kit, id, pool.has(id)))
	_note = Art.label("", 7, Color("ff8a80"))
	box.add_child(_note)


## [b]_item_tile[/b](h: Dictionary, kit: Array, id: String, unlocked: bool) -> Control[br]
## One starting item: its icon and cost pips, pressed when taken; locked ones are dark with their
## unlock goal as the tooltip.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): my hero's roster entry[br]
## - [param kit] (Array): the items taken[br]
## - [param id] (String): this item[br]
## - [param unlocked] (bool): whether this player has unlocked it[br]
## [b]Outputs:[/b] Control: the tile button
func _item_tile(h: Dictionary, kit: Array, id: String, unlocked: bool) -> Control:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = kit.has(id)
	b.custom_minimum_size = ITEM_TILE
	b.focus_mode = FOCUS_NONE
	var icon := TextureRect.new()
	icon.texture = Art.item_icon(id)
	icon.position = Vector2(8, 2)
	icon.size = Vector2(20, 20)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(icon)
	var cost := _Pips.new()
	cost.total = Data.KIT_POINTS[id]
	cost.filled = cost.total
	cost.powerful = cost.total >= Data.KIT_POWERFUL
	cost.position = Vector2(0, 25)
	cost.size = Vector2(ITEM_TILE.x, 6)
	cost.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(cost)
	var tip := Rules.gear_tooltip(id) if Data.is_gear(id) else Rules.action_tooltip(id, Data.CLASSES[h["class"]].stats)
	if not unlocked:
		b.disabled = true
		b.modulate = Color(0.45, 0.42, 0.55)
		tip = "%s\tLocked\n~Unlock: %s" % [Data.item_name(id), Data.KIT_UNLOCKS.get(id, {}).get("desc", "?")]
	RichTip.attach(b, tip)
	b.pressed.connect(_toggle_item.bind(id))
	return b


## [b]_toggle_item[/b](id: String) -> void[br]
## Takes an item or puts it back, if the kit stays allowed (otherwise says why), and tells the
## host.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the item clicked[br]
## [b]Outputs:[/b] none.
func _toggle_item(id: String) -> void:
	var h := _mine()
	if h.is_empty():
		return
	var kit: Array = h.get("kit", []).duplicate()
	if kit.has(id):
		kit.erase(id)
	else:
		kit.append(id)
	var why := Data.kit_problem(kit, Progress.kit_pool())
	if why != "":
		_refresh()  # undo the button's own toggle
		_note.text = why
		return
	h.kit = kit  # shown right away; the host's roster confirms it
	Net.request_kit(h.id, kit)
	_refresh()


## [b]_pick_class[/b](cls: String) -> void[br]
## Asks the host to make this my hero's class.[br]
## [b]Inputs:[/b][br]
## - [param cls] (String): the class clicked[br]
## [b]Outputs:[/b] none.
func _pick_class(cls: String) -> void:
	var h := _mine()
	if not h.is_empty():
		Net.request_class(h.id, cls)


## [b]_stat_row[/b](k: String, value: int, bonus: int, label: String) -> Control[br]
## A stat as its icon, name (if given) and a bar measured against the highest any class has (see
## _class_max), with any bonus from the starting gear in green; the numbers are in the tooltip.[br]
## [b]Inputs:[/b][br]
## - [param k] (String): the stat key[br]
## - [param value] (int): the class's base value[br]
## - [param bonus] (int): what the starting gear adds[br]
## - [param label] (String): the stat's name as shown ("" for none: HP, Mana, Stamina)[br]
## [b]Outputs:[/b] Control: the row
func _stat_row(k: String, value: int, bonus: int, label: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = MOUSE_FILTER_STOP
	row.tooltip_text = "%s: %d%s\n%s" % [Data.STAT_NAMES.get(k, label), value + bonus,
		" (%d %+d from gear)" % [value, bonus] if bonus != 0 else "", Data.STAT_DESCS[k]]
	var icon := TextureRect.new()
	icon.texture = Art.sprite(STAT_ICONS[k])
	icon.custom_minimum_size = Vector2(10, 10)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(icon)
	if label != "":
		var name := Art.label(label, 8, Color("d0c8f0"))
		name.custom_minimum_size.x = 66
		name.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(name)
	var bar := _StatBar.new()
	bar.value = value
	bar.bonus = bonus
	bar.top = _class_max(k)
	bar.color = STAT_COLORS.get(k, Color("f1c40f"))
	bar.custom_minimum_size = Vector2(BAR.x + (12.0 if label == "" else 0.0), BAR.y)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(bar)
	return row


## [b]_class_max[/b](k: String) -> int[br]
## The highest base value of a stat across every class: a full bar.[br]
## [b]Inputs:[/b][br]
## - [param k] (String): the stat key[br]
## [b]Outputs:[/b] int: the highest value (at least 1)
static func _class_max(k: String) -> int:
	var top := 1
	for c in Data.CLASSES.values():
		top = maxi(top, int(c.stats.get(k, 0)))
	return top


## [b]_tile[/b](tex: Texture2D, title: String, tag: String, tip: String) -> Control[br]
## An ability or passive: icon, name, a small tag under it; the full card on hover.[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the icon[br]
## - [param title] (String): the name[br]
## - [param tag] (String): the small line under it (Basic ability, Passive...)[br]
## - [param tip] (String): the full card (RichTip markup)[br]
## [b]Outputs:[/b] Control: the tile
func _tile(tex: Texture2D, title: String, tag: String, tip: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = MOUSE_FILTER_STOP
	RichTip.attach(row, tip)
	var frame := PanelContainer.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = Vector2(20, 20)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(icon)
	row.add_child(frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(Art.label(title, 9, Color("eeeaff")))
	col.add_child(Art.label(tag, 7, MUTED))
	row.add_child(col)
	return row


## [b]_ClassIcon[/b]: A class to pick: its hero in a frame, outlined in the colour of every player
## who picked it (thicker for you), its name under it. Hover lights it up.
##
## [b]Relationships:[/b] extends Control; built by the lobby for each class; its picked signal calls
## _pick_class.[br]
## [b]Functions:[/b] _ready, _gui_input, _draw.
class _ClassIcon extends Control:
	signal picked(cls: String)
	var cls := ""
	var owners: Array = []
	var mine := false
	var _hover := false

	## [b]_ready[/b]() -> void[br]
	## Sizes the icon, sets the class's tooltip and lights up on hover.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _ready() -> void:
		custom_minimum_size = ICON + Vector2(0, 10)
		mouse_filter = MOUSE_FILTER_STOP
		var c: Dictionary = Data.CLASSES[cls]
		tooltip_text = "%s: %s" % [c.name, c.desc]
		mouse_entered.connect(func(): _hover = true; queue_redraw())
		mouse_exited.connect(func(): _hover = false; queue_redraw())

	## [b]_gui_input[/b](event: InputEvent) -> void[br]
	## A left click picks this class.[br]
	## [b]Inputs:[/b][br]
	## - [param event] (InputEvent): the input event[br]
	## [b]Outputs:[/b] none.
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(cls)
			accept_event()

	## [b]_draw[/b]() -> void[br]
	## Draws the frame, the class's hero, an outline per player who picked it (thicker for you) and
	## the class name.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, ICON)
		draw_rect(r, Color("2a2440") if _hover else Color("1d1830"))
		draw_texture_rect(Art.hero_sprite(cls), r.grow(-4), false)
		var i := 0
		for o in owners:
			draw_rect(r.grow(-i * 3.0), Net.peer_color(o), false, 3.0 if (mine and o == Net.my_id()) else 2.0)
			i += 1
		if owners.is_empty():
			draw_rect(r, Color("5a5080") if _hover else Color("3a3358"), false, 1.0)
		draw_string(get_theme_default_font(), Vector2(0, ICON.y + 9), Data.CLASSES[cls].name, HORIZONTAL_ALIGNMENT_CENTER,
			ICON.x, 8, Net.peer_color(Net.my_id()) if mine else Color("b0a8e0"))


## [b]_Pips[/b]: A row of point pips: filled ones in gold (red-orange for a powerful item), the rest
## dark.
##
## [b]Relationships:[/b] extends Control; used by the lobby for the point budget and each item's
## cost.[br]
## [b]Functions:[/b] _ready, _draw.
class _Pips extends Control:
	var total := 1
	var filled := 0
	var powerful := false
	var big := false

	## [b]_ready[/b]() -> void[br]
	## Sizes the big budget row to fit its pips.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _ready() -> void:
		if big:
			custom_minimum_size = Vector2(total * 7, 6)

	## [b]_draw[/b]() -> void[br]
	## Draws the pips, filled ones first.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		var step := 7.0 if big else 4.0
		var dot := Vector2(5, 5) if big else Vector2(3, 3)
		var x0 := (size.x - total * step + (step - dot.x)) / 2.0
		for i in total:
			var col := (Color("ff7a5c") if powerful else Color("f1c40f")) if i < filled else Color("3a3358")
			draw_rect(Rect2(Vector2(x0 + i * step, (size.y - dot.y) / 2.0), dot), col)


## [b]_StatBar[/b]: A stat as a bar: filled to the class's value out of `top` (the highest any class
## has), the starting gear's bonus as a green stretch after it (a penalty eats into it in red).
##
## [b]Relationships:[/b] extends Control; made by the class panel for each stat.[br]
## [b]Functions:[/b] _draw.
class _StatBar extends Control:
	var value := 0
	var bonus := 0
	var top := 1
	var color := Color("f1c40f")

	## [b]_draw[/b]() -> void[br]
	## Draws the track, the class's value and the gear's bonus.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("1a1626"))
		var inner := r.grow(-1)
		draw_rect(inner, Color("120f22"))
		var w := inner.size.x
		var base_w := w * clampf(float(value) / top, 0.0, 1.0)
		var total_w := w * clampf(float(value + bonus) / top, 0.0, 1.0)
		var fill := Rect2(inner.position, Vector2(minf(base_w, total_w), inner.size.y))
		draw_rect(fill, color)
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1)), color.lightened(0.35))  # lit top row
		if total_w > base_w:
			draw_rect(Rect2(inner.position + Vector2(base_w, 0), Vector2(total_w - base_w, inner.size.y)), Color("7ee081"))
		elif total_w < base_w:
			draw_rect(Rect2(inner.position + Vector2(total_w, 0), Vector2(base_w - total_w, inner.size.y)), Color("ff8a80"))
