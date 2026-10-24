extends "res://scripts/events/event_base.gd"
## [b]draft_event.gd[/b]: Start of a run: each hero picks one starting cantrip from a few drawn out
## of the unlocked pool. Clicking a cantrip only selects it (it can still change); the forward arrow
## locks the choice in. Locked cantrips are listed with what unlocks them.
##
## [b]Relationships:[/b] extends res://scripts/events/event_base.gd; the run's first room (extends
## event_base.gd); reads Progress for the cantrip pool and unlock goals; holds the inner class
## Pedestal.[br]
## [b]Functions:[/b] host_build, host_choice, host_auto, can_continue, ready_to_continue,
## on_continue, _select, render, _render_pedestals, autoplay, _auto_pick.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")

var _selected := {}  # my hero id -> the cantrip selected but not yet locked in


## [b]host_build[/b]() -> Dictionary[br]
## Host: offers each hero Data.DRAFT_CHOICES random unlocked cantrips and lists the locked ones with
## their goals.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: the room's first state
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
			locked.append("%s - %s (%d/%d)" % [Data.action(c).name, u.desc, mini(Progress.counters.get(u.counter, 0), u.need), u.need])
	return {"title": "Choose Your Cantrip", "art": "icon_boon", "offers": offers, "picks": {}, "locked": locked,
		"desc": "Before you descend, each hero picks one cantrip to start with. Cantrips are free and usable once per fight. A hero can hold up to %d; more turn up as loot and in shops." % Data.MAX_CANTRIPS}


## [b]host_choice[/b](sender: int, p: Dictionary) -> bool[br]
## Host: a hero takes one of their offered cantrips.[br]
## [b]Inputs:[/b][br]
## - [param sender] (int): the peer id of the player who sent it[br]
## - [param p] (Dictionary): the payload sent with the choice[br]
## [b]Outputs:[/b] bool: true if it was a valid pick
func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(int(p.get("hero", -1)))
	var id: String = p.get("cantrip", "")
	if p.get("action", "") != "pick" or not may_act(sender, h) or state.picks.has(h.id) or not state.offers.get(h.id, []).has(id):
		return false
	Run.add_cantrip(h.id, id)
	state.picks[h.id] = id
	log_auto("%s starts with %s" % [h.name, id])
	return true


## [b]host_auto[/b](h: Dictionary) -> void[br]
## Host: picks the first offered cantrip for a hero whose player left.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
func host_auto(h: Dictionary) -> void:
	if not state.picks.has(h.id):
		var id: String = state.offers[h.id][0]
		Run.add_cantrip(h.id, id)
		state.picks[h.id] = id


## [b]can_continue[/b](peer: int) -> bool[br]
## Whether this player's heroes have all picked.[br]
## [b]Inputs:[/b][br]
## - [param peer] (int): the player's peer id[br]
## [b]Outputs:[/b] bool: true when they may move on
func can_continue(peer: int) -> bool:
	return heroes_of(peer).all(func(h): return state.get("picks", {}).has(h.id))


## [b]ready_to_continue[/b]() -> bool[br]
## The arrow lights once each of my heroes has a cantrip selected (or already locked in).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true when it's lit
func ready_to_continue() -> bool:
	return my_heroes().all(func(h): return state.get("picks", {}).has(h.id) or _selected.has(h.id))


## [b]on_continue[/b]() -> void[br]
## The arrow: locks in each of my heroes' selected cantrip, then marks this player ready.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func on_continue() -> void:
	for h in my_heroes():
		if not state.get("picks", {}).has(h.id) and _selected.has(h.id):
			send_choice({"action": "pick", "hero": h.id, "cantrip": _selected[h.id]})
	send_choice({"action": "continue"})


## [b]_select[/b](hero_id: int, id: String) -> void[br]
## Selects a cantrip for one of my heroes (not sent yet) and lights the arrow.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param id] (String): the cantrip id[br]
## [b]Outputs:[/b] none.
func _select(hero_id: int, id: String) -> void:
	_selected[hero_id] = id
	clear_body()
	render()
	refresh_continue()


## [b]render[/b]() -> void[br]
## Shows your hero's cantrips on pedestals and how far the others are.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func render() -> void:
	# Your hero's three cantrips on pedestals, centered; the other heroes' progress as one line.
	for h in my_heroes():
		_render_pedestals(h)
	var others: Array = []
	for h in Run.heroes:
		if h.owner != Net.my_id():
			others.append("%s took %s" % [h.name, Data.action(state.picks[h.id]).name] if state.picks.has(h.id) else "%s: choosing..." % h.name)
	if not others.is_empty():
		var l := add_text("    ".join(others), 8, Color("b0a8e0"))
		l.text = "[center]%s[/center]" % l.text
	if not state.locked.is_empty():
		add_text("Locked: " + ";  ".join(state.locked), 7, Color("8a80c0"))


## [b]_render_pedestals[/b](h: Dictionary) -> void[br]
## A row of pedestals with the hero's offered cantrips: the selected one lit (the rest dimmed once
## it's locked in), and a line saying what to do next.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
func _render_pedestals(h: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.x = 600
	row.add_theme_constant_override("separation", 40)
	body.add_child(row)
	var user := Run.stats(h)
	user.max_hp = user.hp
	user.max_mana = user.mana
	var locked_in: String = state.picks.get(h.id, "")
	var picked: String = locked_in if locked_in != "" else _selected.get(h.id, "")
	for id in state.offers.get(h.id, []):
		var p := Pedestal.new()
		p.cantrip = id
		p.chosen = picked == id
		p.dimmed = locked_in != "" and locked_in != id
		p.enabled = locked_in == ""
		p.card = Rules.action_tooltip(id, user)
		p.picked.connect(_select.bind(h.id, id))
		row.add_child(p)
	if locked_in == "":
		var what := "Click the arrow to take it." if picked != "" else "Click a cantrip to choose it."
		add_text("[center]%s[/center]" % what, 8, Color("b0a8e0"))


## [b]Pedestal[/b]: One cantrip on its stone pedestal (assets/sprites/pedestal.png): the icon floats
## above it, the name sits under it. Hover lights it up and shows the cantrip's card beside the
## pedestal (never over the icon); click selects it (it glows). Once a cantrip is locked in, the
## others dim.
##
## [b]Relationships:[/b] extends Control; made by the draft for each cantrip on offer; its picked
## signal selects it.[br]
## [b]Functions:[/b] _ready, _exit_tree, _set_hovered, _place_card, _gui_input, _process, _draw.
class Pedestal extends Control:
	signal picked

	const RichTip = preload("res://scripts/ui/rich_tip.gd")
	const SCALE := 3.0  # the pedestal and the 16x16 icon are drawn at 3x
	const NAME_H := 14.0
	const WIDTH := 112.0  # room for the longest cantrip names
	const GLOW_PAD := 10.0  # room above the icon for its halo
	const CARD_GAP := 6.0

	var cantrip := ""
	var card := ""  # the cantrip's tooltip (RichTip markup), shown beside the pedestal on hover
	var chosen := false
	var dimmed := false
	var enabled := true
	var _hovered := false
	var _t := randf() * TAU  # each icon bobs at its own phase
	var _layer: CanvasLayer

	## [b]_ready[/b]() -> void[br]
	## Sizes the pedestal and starts watching hover.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _ready() -> void:
		var ped := Vector2(Art.sprite("pedestal").get_size()) * SCALE
		custom_minimum_size = Vector2(WIDTH, GLOW_PAD + 16 * SCALE + 4 + ped.y + 4 + NAME_H)
		mouse_filter = MOUSE_FILTER_STOP
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if enabled else CURSOR_ARROW
		mouse_entered.connect(_set_hovered.bind(true))
		mouse_exited.connect(_set_hovered.bind(false))
		var name_l := Art.label(Data.action(cantrip).name, 9, Color("f1c40f") if chosen else Color("eeeaff"))
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.position = Vector2(0, custom_minimum_size.y - NAME_H)
		name_l.size = Vector2(custom_minimum_size.x, NAME_H)
		name_l.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(name_l)
		modulate = Color(1, 1, 1, 0.4) if dimmed else Color.WHITE

	## [b]_exit_tree[/b]() -> void[br]
	## Removes its card when it goes away.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _exit_tree() -> void:
		_set_hovered(false)

	## [b]_set_hovered[/b](on: bool) -> void[br]
	## Shows or hides the cantrip's card beside the pedestal.[br]
	## [b]Inputs:[/b][br]
	## - [param on] (bool): whether the mouse is over it[br]
	## [b]Outputs:[/b] none.
	func _set_hovered(on: bool) -> void:
		_hovered = on
		if is_instance_valid(_layer):
			_layer.queue_free()
		_layer = null
		if on and card != "" and is_inside_tree():
			# The card goes in its own layer (over everything), placed in _process once it has a size.
			_layer = CanvasLayer.new()
			_layer.layer = 100
			get_tree().root.add_child(_layer)
			var box := PanelContainer.new()
			box.theme = Art.theme  # a CanvasLayer doesn't pass the root's theme down
			box.theme_type_variation = "TooltipPanel"
			box.mouse_filter = MOUSE_FILTER_IGNORE
			box.modulate.a = 0.0
			box.add_child(RichTip.build(card))
			_layer.add_child(box)

	## [b]_place_card[/b]() -> void[br]
	## Beside the pedestal: to its right, or to its left when there's no room, level with the
	## icon.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _place_card() -> void:
		if not is_instance_valid(_layer) or _layer.get_child_count() == 0:
			return
		var box: Control = _layer.get_child(0)
		box.reset_size()
		var r := get_global_rect()
		var view := get_viewport_rect().size
		var x := r.end.x + CARD_GAP
		if x + box.size.x > view.x - 2.0:
			x = r.position.x - CARD_GAP - box.size.x
		var y := clampf(r.position.y + GLOW_PAD, 2.0, view.y - box.size.y - 2.0)
		box.position = Vector2(x, y)
		box.modulate.a = 1.0

	## [b]_gui_input[/b](event: InputEvent) -> void[br]
	## A left click selects this cantrip.[br]
	## [b]Inputs:[/b][br]
	## - [param event] (InputEvent): the input event[br]
	## [b]Outputs:[/b] none.
	func _gui_input(event: InputEvent) -> void:
		if enabled and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			picked.emit()
			accept_event()

	## [b]_process[/b](delta: float) -> void[br]
	## Counts time, keeps the card placed and redraws (the bob and glow).[br]
	## [b]Inputs:[/b][br]
	## - [param delta] (float): seconds since the last frame[br]
	## [b]Outputs:[/b] none.
	func _process(delta: float) -> void:
		_t += delta
		_place_card()
		queue_redraw()

	## [b]_draw[/b]() -> void[br]
	## Draws the halo, the floating icon, the pedestal and the name.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		var w := size.x
		var base := Art.sprite("pedestal")
		var ped := Vector2(base.get_size()) * SCALE
		var ped_pos := Vector2((w - ped.x) / 2.0, size.y - NAME_H - 4 - ped.y)
		var lit := chosen or (_hovered and enabled)
		var bob := 0.0 if dimmed else roundf(sin(_t * 2.2) * 3.0)
		var icon := Vector2(16, 16) * SCALE
		var icon_pos := Vector2((w - icon.x) / 2.0, ped_pos.y - icon.y - 4 + bob)
		# The pedestal's shadow on the floor, under its base.
		draw_set_transform(Vector2(w / 2.0, ped_pos.y + ped.y - 1), 0.0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, ped.x * 0.62, Color(0, 0, 0, 0.35))
		draw_set_transform(Vector2.ZERO)
		if lit:
			# A soft halo behind the icon (gold once chosen, pale blue on hover) and light on the pedestal top.
			var c := Color(1, 0.85, 0.4) if chosen else Color(0.55, 0.85, 1.0)
			var pulse := 0.8 + 0.2 * sin(_t * 4.0)
			var mid := icon_pos + icon / 2.0
			for k in 4:
				draw_circle(mid, icon.x * (0.72 - k * 0.14), Color(c, 0.07 * pulse))
			draw_set_transform(Vector2(w / 2.0, ped_pos.y + 2 * SCALE), 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, ped.x * 0.45, Color(c, 0.3 * pulse))
			draw_set_transform(Vector2.ZERO)
		draw_texture_rect(base, Rect2(ped_pos, ped), false)
		draw_texture_rect(Art.action_icon(cantrip), Rect2(icon_pos, icon), false)


## [b]autoplay[/b]() -> void[br]
## Autoplay tests: selects a random offered cantrip for each of my heroes (see _auto_pick).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func autoplay() -> void:
	for h in my_heroes():
		if not state.picks.has(h.id):
			var offer: Array = state.offers.get(h.id, [])
			auto_once("pick_%d" % h.id, _auto_pick.bind(h.id, offer.pick_random()), 0.4)


## [b]_auto_pick[/b](hero_id: int, id: String) -> void[br]
## Autoplay tests: selects the cantrip, then presses the arrow once every hero has one.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param id] (String): the cantrip id[br]
## [b]Outputs:[/b] none.
func _auto_pick(hero_id: int, id: String) -> void:
	_select(hero_id, id)
	if ready_to_continue():
		on_continue()
