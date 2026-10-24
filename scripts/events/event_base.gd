extends Control
## [b]event_base.gd[/b]: Shared shell for the non-combat map rooms (shop, trap, curse, boon, riddle,
## rest). Same model as combat: the host builds and owns the event state and broadcasts it; every
## peer (host included) renders it; players only send their choices and QTE results. Once every
## connected player presses Continue, the host sends the party back to the map. Host -> all :
## _e_state Peer -> host : _h_choice Subclasses override: host_build() -> Dictionary initial state
## ("title", "desc", "art" + their own keys) host_choice(sender, p) -> bool apply a choice; return
## true if state changed host_auto(hero) act for a hero whose player disconnected can_continue(peer)
## -> bool may this player leave yet? render() rebuild `body` from `state` autoplay() make local
## choices automatically (testing)
##
## [b]Relationships:[/b] extends Control; base class of draft_event.gd, shop_event.gd,
## trap_event.gd, curse_event.gd, boon_event.gd, puzzle_event.gd and rest_event.gd; their scenes are
## opened by Net.goto_scene; uses HeroStrip, HeroPortrait, EventScene, BagButton, NextArrow,
## SpeechText, Inventory and the QTEs.[br]
## [b]Functions:[/b] _ready, _build_frame, full_stage, _say, _open_inventory, _unhandled_input,
## send_choice, show_hero, my_heroes, may_act, heroes_of, hero_name, run_qte, _queue_fit, _fit_body,
## _place_scene, clear_body, add_text, make_button, auto_once, log_auto, host_build, host_choice,
## host_auto, can_continue, render, ready_to_continue, on_continue, refresh_continue, autoplay,
## _on_peer_ready, _on_peer_left, _auto_orphans, _broadcast, _h_choice, _check_finish, _e_state.

const CombatUI = preload("res://scripts/combat/combat_ui.gd")
const HeroStrip = preload("res://scripts/ui/hero_strip.gd")
const HeroPortrait = preload("res://scripts/ui/hero_portrait.gd")
const QTE = preload("res://scripts/qte/qte.gd")
const EventScene = preload("res://scripts/ui/event_scene.gd")
const SCENE_TOP := 78.0     # the room's content starts here in the main panel...
const SCENE_BOTTOM := 240.0  # ...and the scene ends here (the main panel ends above the portrait)
const SCENE_MIN_H := 48.0    # less room than this: no scene
const Inventory = preload("res://scripts/ui/inventory.gd")
const BagButton = preload("res://scripts/ui/bag_button.gd")
const NextArrow = preload("res://scripts/ui/next_arrow.gd")
const SpeechText = preload("res://scripts/ui/speech_text.gd")

var state := {}
var body: VBoxContainer
var _art: TextureRect
var _title: Label
var _desc: RichTextLabel
var _continue: NextArrow
var _said := ""        # the speaker's line once it has been said (state "say")
var _said_aloud := false  # said beside the speaker; otherwise it's quoted in the description
var _ready_label: Label
var _overlay: Control
var _strip: HeroStrip
var _portrait: HeroPortrait
var _scene: Control
var _main: Panel          # the room's panel (a full stage replaces its usual contents)
var _header: Array = []   # the art frame, title, description and content scroll
var _stage: Control       # see full_stage()
var _qte_busy := false
var _auto_done := {}  # autoplay: keys already acted on

# ---- host only
var _started := false
var _finishing := false


## [b]_ready[/b]() -> void[br]
## Builds the room's frame; the host waits for every player to arrive before starting the room.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_frame()
	if Net.is_host():
		Net.peer_scene_ready.connect(_on_peer_ready)
		multiplayer.peer_disconnected.connect(_on_peer_left)
	Net.report_scene_ready()
	if Net.args.has("bag"):
		_open_inventory.call_deferred()  # debug: screenshot the Bag


## [b]_build_frame[/b]() -> void[br]
## Builds the frame every room shares: backdrop, the hero strip with the Bag, the room panel (art,
## title, description, content, scene), the corner portrait and the forward arrow.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _build_frame() -> void:
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(Run.floor_num)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.08, 0.35)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)

	# The controlled hero's stats on top with the Bag top-right, the room in the middle, their
	# portrait bottom-left and the forward arrow bottom-right.
	var top := Panel.new()
	top.position = Vector2(8, 4)
	top.size = Vector2(BagButton.RECT.position.x - 12, 24)
	add_child(top)
	_strip = HeroStrip.new()
	_strip.position = Vector2(8, 5)
	top.add_child(_strip)
	_portrait = HeroPortrait.new()
	add_child(_portrait)
	var mine := my_heroes()
	show_hero(mine[0].id if not mine.is_empty() else (Run.heroes[0].id if not Run.heroes.is_empty() else -1))

	var main := Panel.new()
	main.position = Vector2(8, 32)
	main.size = Vector2(624, HeroPortrait.CORNER.y - 36)  # ends above the corner portrait
	add_child(main)
	_main = main
	var art_frame := Panel.new()
	art_frame.position = Vector2(8, 8)
	art_frame.size = Vector2(64, 64)
	main.add_child(art_frame)
	_art = TextureRect.new()
	_art.position = Vector2(6, 6)
	_art.size = Vector2(52, 52)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_frame.add_child(_art)
	_title = Art.label("", 16, Color("f1c40f"))
	_title.position = Vector2(82, 4)
	main.add_child(_title)
	_desc = Art.rich_label("", 9, Color("d0c8f0"))  # HP, coins and stats as icons
	_desc.fit_content = false
	_desc.position = Vector2(82, 26)
	_desc.size = Vector2(532, 46)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	main.add_child(_desc)
	# The room's content scrolls if it doesn't fit (e.g. a 4-hero draft).
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(8, 78)
	scroll.size = Vector2(608, HeroPortrait.CORNER.y - 120)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	scroll.add_child(body)
	_header = [art_frame, _title, _desc, scroll]
	# Guardrail: whenever a room re-renders, rows of buttons get one width and font (none cut).
	body.child_entered_tree.connect(func(_n): _queue_fit())
	# A scene of the event fills whatever the room's content leaves empty below it.
	_scene = EventScene.new()
	_scene.visible = false
	main.add_child(_scene)
	body.minimum_size_changed.connect(_place_scene)

	var bag := BagButton.new()
	bag.pressed.connect(_open_inventory)
	add_child(bag)
	_ready_label = Art.label("", 7, Color("b0a8e0"))
	_ready_label.position = NextArrow.RECT.position + Vector2(-66, 8)
	_ready_label.size = Vector2(60, 12)
	_ready_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_ready_label)
	_continue = NextArrow.new()
	_continue.set_enabled(false)
	_continue.pressed.connect(on_continue)
	add_child(_continue)

	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_desc.text = Art.rich("Waiting for all players...") if Net.is_online() else ""


## [b]full_stage[/b]() -> Control[br]
## For rooms with their own look (the shop's counter): hides the room panel's usual art, title,
## description, content and scene, and returns an empty Control filling the panel to build in.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Control: the empty stage Control (the same one on every call)
func full_stage() -> Control:
	if _stage == null:
		for n in _header:
			n.visible = false
		_scene.visible = false
		_stage = Control.new()
		_stage.position = Vector2.ZERO
		_stage.size = _main.size
		_stage.clip_contents = true
		_main.add_child(_stage)
	return _stage


## [b]_say[/b]() -> void[br]
## The speaker's line (state "say") beside them in the room's scene, in their voice; when there's no
## scene to show it in, it's quoted at the end of the description instead.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _say() -> void:
	await get_tree().process_frame  # the scene is placed once the room's content is laid out
	if not is_inside_tree():
		return
	if _scene.visible:
		_said_aloud = true
		var s := SpeechText.new()
		_scene.add_child(s)
		s.say(_said, state.get("voice", "goo"), 6.0, 180.0)
		var p: Vector2 = _scene.speaker_point()
		s.position = Vector2(maxf(4.0, p.x - 186.0), maxf(2.0, p.y - 4.0))
	else:
		_desc.text = Art.rich(state.get("desc", "") + " \"%s\"" % _said)


## [b]_open_inventory[/b]() -> void[br]
## Opens the Bag over the room (once).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _open_inventory() -> void:
	if _overlay.find_child("Inventory", false, false) == null:
		var inv := Inventory.new()
		inv.name = "Inventory"
		_overlay.add_child(inv)


## [b]_unhandled_input[/b](event: InputEvent) -> void[br]
## I opens the Bag.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] none.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		_open_inventory()
		get_viewport().set_input_as_handled()


# ================================================================ helpers for subclasses

## [b]send_choice[/b](payload: Dictionary) -> void[br]
## Sends a choice to the host (handled directly on the host).[br]
## [b]Inputs:[/b][br]
## - [param payload] (Dictionary): the choice ({"action", ...})[br]
## [b]Outputs:[/b] none.
func send_choice(payload: Dictionary) -> void:
	if Net.is_host():
		_h_choice(payload)
	else:
		_h_choice.rpc_id(1, payload)


## [b]show_hero[/b](id: int) -> void[br]
## Which of my heroes the top strip and the corner portrait follow.[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the hero's id[br]
## [b]Outputs:[/b] none.
func show_hero(id: int) -> void:
	_strip.show_hero(id)
	_portrait.show_hero(id)


## [b]my_heroes[/b]() -> Array[br]
## This player's heroes.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Array: their Run.heroes entries
func my_heroes() -> Array:
	return Run.heroes.filter(func(h): return h.owner == Net.my_id())


## [b]may_act[/b](sender: int, h: Dictionary) -> bool[br]
## Host: may `sender` act for this hero? (Its owner, or the host for a disconnected owner.)[br]
## [b]Inputs:[/b][br]
## - [param sender] (int): the peer id asking[br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] bool: true if they may
func may_act(sender: int, h: Dictionary) -> bool:
	if h.is_empty():
		return false
	if h.owner == sender:
		return true
	return sender == Net.my_id() and not Net.connected_peers().has(h.owner)


## [b]heroes_of[/b](peer: int) -> Array[br]
## A player's heroes.[br]
## [b]Inputs:[/b][br]
## - [param peer] (int): the player's peer id[br]
## [b]Outputs:[/b] Array: their Run.heroes entries
func heroes_of(peer: int) -> Array:
	return Run.heroes.filter(func(h): return h.owner == peer)


## [b]hero_name[/b](id: int) -> String[br]
## A hero's name.[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the hero's id[br]
## [b]Outputs:[/b] String: the name, or "?" for no such hero
func hero_name(id: int) -> String:
	return Run.hero(id).get("name", "?")


## [b]run_qte[/b](kind: String, spd: float, caption: String, hero_id: int, dex: bool) -> int[br]
## Runs a QTE over the event (owner side) and returns its quality. dex: the hero's DEX also changes
## its speed (trap disarms).[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): which QTE (timing, sequence, mash, direction)[br]
## - [param spd] (float): its speed before the hero's own modifiers[br]
## - [param caption] (String): the text above it[br]
## - [param hero_id] (int): the hero playing it (their boons, curses and DEX)[br]
## - [param dex] (bool) (optional, default false): whether DEX also changes its speed[br]
## [b]Outputs:[/b] int: the result: 0 Miss, 1 Good, 2 Perfect
func run_qte(kind: String, spd: float, caption: String, hero_id: int, dex := false) -> int:
	_qte_busy = true
	var q: Control = CombatUI.QTE_SCRIPTS.get(kind, CombatUI.QTE_SCRIPTS.timing).new()
	q.setup(spd * Run.qte_speed(hero_id) * (Run.dex_qte_speed(hero_id) if dex else 1.0), caption)
	QTE.stage(q, _overlay)
	var quality: int = await q.finished
	q.queue_free()
	_qte_busy = false
	return quality


var _fit_queued := false


## [b]_queue_fit[/b]() -> void[br]
## Fits the room's buttons once this frame's changes are done.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _queue_fit() -> void:
	if not _fit_queued:
		_fit_queued = true
		_fit_body.call_deferred()


## [b]_fit_body[/b]() -> void[br]
## Gives each row of buttons one width and font (none cut off), then places the scene.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _fit_body() -> void:
	_fit_queued = false
	Art.fit_button_groups(body, 600.0)
	_place_scene()


## [b]_place_scene[/b]() -> void[br]
## The event's scene sits right under the room's content and fills the panel down to its bottom
## (hidden when the content leaves too little room, or the room has no scene, like the shop).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _place_scene() -> void:
	if _stage != null:
		return
	var id: String = state.get("art", "")
	var top := SCENE_TOP + body.get_combined_minimum_size().y + 6.0
	_scene.visible = EventScene.has_scene(id) and SCENE_BOTTOM - top >= SCENE_MIN_H
	if _scene.visible:
		if _scene.art_id != id:
			_scene.show_art(id)
		_scene.position = Vector2(8, top)
		_scene.size = Vector2(608, SCENE_BOTTOM - top)


## [b]clear_body[/b]() -> void[br]
## Removes the room's content.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func clear_body() -> void:
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()


## [b]add_text[/b](text: String, size: int, color: Color) -> RichTextLabel[br]
## A paragraph of room text; HP, coins, Mana, Stamina and stats show as icons (Art.rich).[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the paragraph[br]
## - [param size] (int) (optional, default 9): the font size[br]
## - [param color] (Color) (optional, default Color("eeeaff")): the text colour[br]
## [b]Outputs:[/b] RichTextLabel: the label
func add_text(text: String, size := 9, color := Color("eeeaff")) -> RichTextLabel:
	var l := Art.rich_label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(600, 0)
	body.add_child(l)
	return l


## [b]make_button[/b](text: String, cb: Callable, disabled: bool, min_size: Vector2) -> Button[br]
## A room button; text with icons ({hp}, coins, stats...) is drawn as rich text over it.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the label[br]
## - [param cb] (Callable): called when it's pressed[br]
## - [param disabled] (bool) (optional, default false): whether it starts greyed out[br]
## - [param min_size] (Vector2) (optional, default Vector2(0, 18)): its minimum size[br]
## [b]Outputs:[/b] Button: the button
func make_button(text: String, cb: Callable, disabled := false, min_size := Vector2(0, 18)) -> Button:
	var b := Button.new()
	b.text = text
	if Art.has_icons(text):
		# HP, coins, Mana, stats...: show the text as rich text over the button so the icons sit inline.
		b.text = ""
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		center.mouse_filter = MOUSE_FILTER_IGNORE
		if disabled:
			center.modulate = Color(1, 1, 1, 0.45)  # like a disabled button's text
		b.add_child(center)
		center.add_child(Art.rich_label("[center]%s[/center]" % text, 8, Color("eeeaff"), false))
	b.disabled = disabled
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", 8)
	b.pressed.connect(cb)
	return b


## [b]auto_once[/b](key: String, cb: Callable, delay: float) -> void[br]
## Autoplay helper: run `cb` once per key, after a short delay.[br]
## [b]Inputs:[/b][br]
## - [param key] (String): what it's for (each key runs once)[br]
## - [param cb] (Callable): what to run[br]
## - [param delay] (float) (optional, default 0.5): seconds to wait first[br]
## [b]Outputs:[/b] none.
func auto_once(key: String, cb: Callable, delay := 0.5) -> void:
	if _auto_done.has(key):
		return
	_auto_done[key] = true
	get_tree().create_timer(delay).timeout.connect(func():
		if is_inside_tree():
			cb.call())


## [b]log_auto[/b](text: String) -> void[br]
## Autoplay tests: prints a line of what happened.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the line[br]
## [b]Outputs:[/b] none.
func log_auto(text: String) -> void:
	if Net.autoplay:
		print("[event] ", text)


# ================================================================ overridables

## [b]host_build[/b]() -> Dictionary[br]
## Override, host: the room's first state.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: {"title", "desc", "art", ...} plus the room's own keys
func host_build() -> Dictionary:
	return {}


## [b]host_choice[/b](_sender: int, _p: Dictionary) -> bool[br]
## Override, host: applies a player's choice.[br]
## [b]Inputs:[/b][br]
## - [param _sender] (int): the peer id of the player who sent it[br]
## - [param _p] (Dictionary): the choice[br]
## [b]Outputs:[/b] bool: true if the state changed (it's then sent to everyone)
func host_choice(_sender: int, _p: Dictionary) -> bool:
	return false


## [b]host_auto[/b](_h: Dictionary) -> void[br]
## Override, host: acts for a hero whose player left.[br]
## [b]Inputs:[/b][br]
## - [param _h] (Dictionary): a hero whose player left (unused)[br]
## [b]Outputs:[/b] none.
func host_auto(_h: Dictionary) -> void:
	pass


## [b]can_continue[/b](_peer: int) -> bool[br]
## Override: whether this player may leave the room yet.[br]
## [b]Inputs:[/b][br]
## - [param _peer] (int): the player's peer id[br]
## [b]Outputs:[/b] bool: true when they may
func can_continue(_peer: int) -> bool:
	return true


## [b]render[/b]() -> void[br]
## Override: rebuilds the room's content from the state.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func render() -> void:
	pass


## [b]ready_to_continue[/b]() -> bool[br]
## Override: whether this player's forward arrow is lit (by default, when the host would let them
## leave; a room with choices that are only sent on Continue lights it sooner).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true when it's lit
func ready_to_continue() -> bool:
	return can_continue(Net.my_id())


## [b]on_continue[/b]() -> void[br]
## Override: the forward arrow was pressed: tells the host this player is ready (a room with choices
## held back until now sends them first).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func on_continue() -> void:
	send_choice({"action": "continue"})


## [b]refresh_continue[/b]() -> void[br]
## Lights or dims the forward arrow (and the co-op ready count) from the state and
## ready_to_continue.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func refresh_continue() -> void:
	var me := Net.my_id()
	var ready_peers: Dictionary = state.get("ready", {})
	_continue.set_enabled(not ready_peers.has(me) and ready_to_continue())
	_continue.set_waiting(ready_peers.has(me))
	if Net.is_online():
		_ready_label.text = "%d/%d ready" % [ready_peers.size(), state.get("peers", 1)]
	if not _continue.disabled and not _qte_busy:
		_continue.grab_focus.call_deferred()


## [b]autoplay[/b]() -> void[br]
## Override: autoplay tests make this player's choices.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func autoplay() -> void:
	pass


# ================================================================ host

## [b]_on_peer_ready[/b](_id: int) -> void[br]
## Host: once every player is in the room, builds its state and sends it.[br]
## [b]Inputs:[/b][br]
## - [param _id] (int): the player who just arrived (unused)[br]
## [b]Outputs:[/b] none.
func _on_peer_ready(_id: int) -> void:
	if not _started and Net.all_peers_ready():
		_started = true
		state = host_build()
		state.ready = {}
		_auto_orphans()
		_broadcast()


## [b]_on_peer_left[/b](id: int) -> void[br]
## Host: a player left: their heroes are played automatically and the room may finish.[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the player's peer id[br]
## [b]Outputs:[/b] none.
func _on_peer_left(id: int) -> void:
	if not _started:
		return
	state.ready.erase(id)
	_auto_orphans()
	_broadcast()
	_check_finish()


## [b]_auto_orphans[/b]() -> void[br]
## Host: acts for every hero whose player is gone.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _auto_orphans() -> void:
	for h in Run.heroes:
		if not Net.connected_peers().has(h.owner):
			host_auto(h)


## [b]_broadcast[/b]() -> void[br]
## Host: sends the state (with the player count) to everyone.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _broadcast() -> void:
	state.peers = Net.connected_peers().size()
	_e_state.rpc(state)


## [b]_h_choice[/b](p: Dictionary) -> void[br]
## Host: a player's choice: Continue marks them ready (the room ends when all are), anything else
## goes to host_choice.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the choice[br]
## [b]Outputs:[/b] none.
@rpc("any_peer", "reliable")
func _h_choice(p: Dictionary) -> void:
	if not Net.is_host() or not _started or _finishing:
		return
	var sender := Net.sender_id()
	if p.get("action", "") == "continue":
		if can_continue(sender) and not state.ready.has(sender):
			state.ready[sender] = true
			_broadcast()
			_check_finish()
		return
	if host_choice(sender, p):
		Run.sync()
		_broadcast()


## [b]_check_finish[/b]() -> void[br]
## Host: when every player pressed Continue, ends the room and goes back to the map.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _check_finish() -> void:
	if _finishing:
		return
	for peer in Net.connected_peers():
		if not state.ready.has(peer):
			return
	_finishing = true
	Run.next_step()
	await get_tree().create_timer(0.4).timeout
	if is_inside_tree():
		Net.goto_scene(Net.PATH_SCENE)


# ================================================================ host -> all

## [b]_e_state[/b](s: Dictionary) -> void[br]
## Everyone: the latest state: updates the header, re-renders, has the speaker say their line once,
## updates the forward arrow and runs autoplay.[br]
## [b]Inputs:[/b][br]
## - [param s] (Dictionary): the state[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _e_state(s: Dictionary) -> void:
	state = s
	_title.text = state.get("title", "")
	_desc.text = Art.rich(state.get("desc", "") + ("" if _said_aloud or _said == "" else " \"%s\"" % _said))
	if state.has("art"):
		_art.texture = Art.sprite(state.art)
	clear_body()
	render()
	if _said == "" and state.get("say", "") != "":
		_said = state.say
		_say.call_deferred()
	refresh_continue()
	if Net.autoplay:
		autoplay()
		if not _continue.disabled:
			auto_once("continue", func():
				if not _continue.disabled:
					send_choice({"action": "continue"}), 0.8)
