extends "res://scripts/events/event_base.gd"
## Start of a run: each hero picks one starting cantrip from a few drawn out of the unlocked
## pool. Locked cantrips are listed with what unlocks them.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")


func host_build() -> Dictionary:
	var offers := {}
	for h in Run.heroes:
		var pool := Progress.cantrip_pool()
		pool.shuffle()
		offers[h.id] = pool.slice(0, Data.DRAFT_CHOICES)
	var locked: Array = []
	for c in Data.UNLOCKS:
		if not Progress.unlocked_cantrips.has(c):
			var u: Dictionary = Data.UNLOCKS[c]
			locked.append("%s - %s (%d/%d)" % [Data.ability(c).name, u.desc, mini(Progress.counters.get(u.counter, 0), u.need), u.need])
	return {"title": "Choose Your Cantrip", "art": "icon_boon", "offers": offers, "picks": {}, "locked": locked,
		"desc": "Before you descend, each hero picks one cantrip to start with. Cantrips are free and usable once per fight. A hero can hold up to %d; more turn up as loot and in shops." % Data.MAX_CANTRIPS}


func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(int(p.get("hero", -1)))
	var id: String = p.get("cantrip", "")
	if p.get("action", "") != "pick" or not may_act(sender, h) or state.picks.has(h.id) or not state.offers.get(h.id, []).has(id):
		return false
	Run.add_cantrip(h.id, id)
	state.picks[h.id] = id
	log_auto("%s starts with %s" % [h.name, id])
	return true


func host_auto(h: Dictionary) -> void:
	if not state.picks.has(h.id):
		var id: String = state.offers[h.id][0]
		Run.add_cantrip(h.id, id)
		state.picks[h.id] = id


func can_continue(peer: int) -> bool:
	return heroes_of(peer).all(func(h): return state.get("picks", {}).has(h.id))


func render() -> void:
	# Your hero's three cantrips on pedestals, centered; the other heroes' progress as one line.
	for h in my_heroes():
		_render_pedestals(h)
	var others: Array = []
	for h in Run.heroes:
		if h.owner != Net.my_id():
			others.append("%s took %s" % [h.name, Data.ability(state.picks[h.id]).name] if state.picks.has(h.id) else "%s: choosing..." % h.name)
	if not others.is_empty():
		var l := add_text("    ".join(others), 8, Color("b0a8e0"))
		l.text = "[center]%s[/center]" % l.text
	if not state.locked.is_empty():
		add_text("Locked: " + ";  ".join(state.locked), 7, Color("8a80c0"))


func _render_pedestals(h: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.x = 600
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var user := Run.stats(h)
	user.max_hp = user.hp
	user.max_mana = user.mana
	var picked: String = state.picks.get(h.id, "")
	for id in state.offers.get(h.id, []):
		var p := Pedestal.new()
		p.cantrip = id
		p.chosen = picked == id
		p.dimmed = picked != "" and picked != id
		p.enabled = picked == ""
		p.tooltip_text = Rules.ability_tooltip(id, user)
		p.picked.connect(send_choice.bind({"action": "pick", "hero": h.id, "cantrip": id}))
		row.add_child(p)


## One cantrip on its stone pedestal (assets/sprites/pedestal.png): the icon floats above it, the
## name sits under it. Hover lights it up and shows the cantrip's card; click takes it. Once a
## cantrip is taken, it glows and the others dim.
class Pedestal extends Control:
	signal picked

	const RichTip = preload("res://scripts/ui/rich_tip.gd")
	const SCALE := 3.0  # the pedestal (16x24) and the icon (16x16) are drawn at 3x
	const NAME_H := 14.0
	const WIDTH := 112.0  # room for the longest cantrip names
	const GLOW_PAD := 14.0  # room above the icon for its halo

	var cantrip := ""
	var chosen := false
	var dimmed := false
	var enabled := true
	var _hovered := false
	var _t := randf() * TAU  # each icon bobs at its own phase

	func _ready() -> void:
		custom_minimum_size = Vector2(WIDTH, GLOW_PAD + 16 * SCALE + 4 + 24 * SCALE + 4 + NAME_H)
		mouse_filter = MOUSE_FILTER_STOP
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if enabled else CURSOR_ARROW
		mouse_entered.connect(func(): _hovered = true)
		mouse_exited.connect(func(): _hovered = false)
		var name_l := Art.label(Data.ability(cantrip).name, 9, Color("f1c40f") if chosen else Color("eeeaff"))
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.position = Vector2(0, custom_minimum_size.y - NAME_H)
		name_l.size = Vector2(custom_minimum_size.x, NAME_H)
		name_l.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(name_l)
		modulate = Color(1, 1, 1, 0.4) if dimmed else Color.WHITE

	func _make_custom_tooltip(for_text: String) -> Object:
		return RichTip.build(for_text)

	func _gui_input(event: InputEvent) -> void:
		if enabled and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			picked.emit()
			accept_event()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var base := Art.sprite("pedestal")
		var ped := Vector2(16, 24) * SCALE
		var ped_pos := Vector2((w - ped.x) / 2.0, size.y - NAME_H - 4 - ped.y)
		var lit := chosen or (_hovered and enabled)
		var bob := 0.0 if dimmed else roundf(sin(_t * 2.2) * 3.0)
		var icon := Vector2(16, 16) * SCALE
		var icon_pos := Vector2((w - icon.x) / 2.0, ped_pos.y - icon.y - 4 + bob)
		if lit:
			# A soft halo behind the icon (gold once chosen, pale blue on hover) and light on the pedestal top.
			var c := Color(1, 0.85, 0.4) if chosen else Color(0.55, 0.85, 1.0)
			var pulse := 0.8 + 0.2 * sin(_t * 4.0)
			var mid := icon_pos + icon / 2.0
			for k in 4:
				draw_circle(mid, icon.x * (0.72 - k * 0.14), Color(c, 0.07 * pulse))
			draw_set_transform(Vector2(w / 2.0, ped_pos.y + 2 * SCALE), 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, 7 * SCALE, Color(c, 0.3 * pulse))
			draw_set_transform(Vector2.ZERO)
		draw_texture_rect(base, Rect2(ped_pos, ped), false)
		draw_texture_rect(Art.ability_icon(cantrip), Rect2(icon_pos, icon), false)


func autoplay() -> void:
	for h in my_heroes():
		if not state.picks.has(h.id):
			var offer: Array = state.offers.get(h.id, [])
			auto_once("pick_%d" % h.id, send_choice.bind({"action": "pick", "hero": h.id, "cantrip": offer.pick_random()}), 0.4)
