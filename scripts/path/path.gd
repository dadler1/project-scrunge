extends Control
## Between rooms the party picks one of 2-3 doors. Doors only show the kind of room
## (Monsters, Elite, Shop, Rest Site or Unknown); nothing further ahead is revealed, and an
## Unknown door only becomes a trap, curse, boon or riddle once the party steps through.
## Every connected player votes; once all have voted the host opens the winning door.
## Most votes wins; a tie goes to the host's pick when it is one of the tied doors.
##
## Host -> all  : _p_votes, _p_open
## Peer -> host : _h_vote

const HeroStrip = preload("res://scripts/ui/hero_strip.gd")
const HeroPortrait = preload("res://scripts/ui/hero_portrait.gd")
const Inventory = preload("res://scripts/ui/inventory.gd")

const OPEN_DELAY := 0.9
const PEER_COLORS := [Color("f1c40f"), Color("7fd8e8"), Color("ff7eb6"), Color("8fd14f")]

var votes := {}  # peer id -> door index, as last broadcast by the host
var _voting_open := false
var _auto_voted := false
var _chosen := -1
var _status: Label
var _doors_row: HBoxContainer
var _votes_label: Label
var _progress: HBoxContainer
var _cards: Array = []
var _t := 0.0
# Keyboard focus only lights a door once the player steers with the keys (the first door has
# focus from the start, and shouldn't glow on its own); moving the mouse hands back to hover.
var _keys_used := false

# ---- host only
var _started := false
var _opening := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build()
	Run.changed.connect(_refresh)
	if Net.is_host():
		Net.peer_scene_ready.connect(_on_peer_ready)
		multiplayer.peer_disconnected.connect(_on_peer_left)
	Net.report_scene_ready()
	if Net.args.has("bag"):
		_open_inventory.call_deferred()  # debug: screenshot the Bag


func _build() -> void:
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(Run.floor_num)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.08, 0.5)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)

	# The controlled hero's stats on top, then the floor and the doors; their portrait bottom-left
	# and the Bag in a slim bar bottom-right.
	var top := Panel.new()
	top.position = Vector2(8, 4)
	top.size = Vector2(624, 24)
	add_child(top)
	var mine: Array = Run.heroes.filter(func(h): return h.owner == Net.my_id())
	var shown: int = mine[0].id if not mine.is_empty() else (Run.heroes[0].id if not Run.heroes.is_empty() else -1)
	var strip := HeroStrip.new()
	strip.position = Vector2(8, 5)
	top.add_child(strip)
	strip.show_hero(shown)
	var portrait := HeroPortrait.new()
	add_child(portrait)
	portrait.show_hero(shown)

	var title := Art.label("Floor %d - %s" % [Run.floor_num, Data.FLOOR_NAMES.get(Run.floor_num, "")], 14, Color("f1c40f"))
	title.position = Vector2(12, 34)
	add_child(title)
	_progress = HBoxContainer.new()
	_progress.position = Vector2(12, 56)
	_progress.add_theme_constant_override("separation", 3)
	add_child(_progress)
	_status = Art.label("", 9, Color("d0c8f0"))
	_status.position = Vector2(12, 74)
	_status.size = Vector2(616, 14)
	add_child(_status)

	_doors_row = HBoxContainer.new()
	_doors_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_doors_row.add_theme_constant_override("separation", 14)
	_doors_row.position = Vector2(0, 96)
	_doors_row.size = Vector2(640, 196)
	add_child(_doors_row)

	var bottom := Panel.new()
	bottom.position = Vector2(558, 321)
	bottom.size = Vector2(74, 36)
	add_child(bottom)
	var bag := Button.new()
	bag.icon = Art.icon("bag")
	bag.text = "Bag (I)"
	bag.add_theme_font_size_override("font_size", 8)
	bag.position = Vector2(4, 3)
	bag.size = Vector2(66, 24)
	bag.focus_mode = FOCUS_NONE
	bag.pressed.connect(_open_inventory)
	bottom.add_child(bag)
	_votes_label = Art.label("", 8, Color("b0a8e0"))
	_votes_label.position = Vector2(60, 330)
	_votes_label.size = Vector2(500, 20)
	add_child(_votes_label)
	_refresh()


func _open_inventory() -> void:
	if find_child("Inventory", false, false) == null:
		var inv := Inventory.new()
		inv.name = "Inventory"
		add_child(inv)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_keys_used = false
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_TAB, KEY_A, KEY_D]:
		_keys_used = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		_open_inventory()
		get_viewport().set_input_as_handled()


func _peer_color(peer: int) -> Color:
	var ids: Array = Net.players.keys()
	ids.sort()
	var i := ids.find(peer)
	return PEER_COLORS[i % PEER_COLORS.size()] if i >= 0 else Color.WHITE


func _refresh() -> void:
	if not is_inside_tree():
		return
	# Floor progress: one pip per room, then the boss.
	for c in _progress.get_children():
		c.queue_free()
	for i in Data.FLOOR_STEPS + 1:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(18, 8) if i < Data.FLOOR_STEPS else Vector2(26, 8)
		if i < Run.floor_step:
			pip.color = Color("f1c40f")
		elif i == Run.floor_step:
			pip.color = Color("f1c40f").lerp(Color.WHITE, 0.5) if i < Data.FLOOR_STEPS else Color("8fd14f")
		else:
			pip.color = Color("3a3560") if i < Data.FLOOR_STEPS else Color("4f8a2a")
		pip.tooltip_text = "Boss" if i == Data.FLOOR_STEPS else "Room %d" % (i + 1)
		_progress.add_child(pip)
	_progress.add_child(Art.label("  Room %d of %d%s" % [mini(Run.floor_step + 1, Data.FLOOR_STEPS + 1), Data.FLOOR_STEPS + 1,
		"  -  BOSS AHEAD" if Run.is_boss_next() else ""], 8, Color("b0a8e0")))

	if _cards.size() != Run.doors.size() and _chosen < 0:
		_build_cards()
	for i in _cards.size():
		_cards[i].disabled = not _voting_open or _chosen >= 0
		_cards[i].queue_redraw()
	if not _voting_open:
		_status.text = "Waiting for all players..." if Net.is_online() else ""
	elif _chosen >= 0:
		_status.text = "The party heads through the %s door." % Data.door(_cards[_chosen].kind).name
	elif Net.is_online():
		_status.text = "Vote for the next door. Everyone moves together."
	else:
		_status.text = "Choose the next door."
	var lines: Array = []
	if Net.is_online():
		var ids: Array = Net.players.keys()
		ids.sort()
		for p in ids:
			var v: String = Data.door(Run.doors[votes[p]]).name if votes.has(p) and votes[p] < Run.doors.size() else "choosing..."
			lines.append("%s: %s" % [Net.players[p].name, v])
	for n in Run.news:
		lines.append(n)
	_votes_label.text = "   ".join(lines)


func _build_cards() -> void:
	for c in _cards:
		c.queue_free()
	_cards.clear()
	for i in Run.doors.size():
		var card := DoorCard.new()
		card.view = self
		card.index = i
		card.kind = Run.doors[i]
		card.pressed.connect(_on_door_pressed.bind(i))
		_doors_row.add_child(card)
		_cards.append(card)
	if not _cards.is_empty():
		_cards[0].grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	for c in _cards:
		c.queue_redraw()


func _on_door_pressed(i: int) -> void:
	if not _voting_open or _chosen >= 0:
		return
	if Net.is_host():
		_h_vote(i)
	else:
		_h_vote.rpc_id(1, i)


func _autoplay_vote() -> void:
	_auto_voted = true
	await get_tree().create_timer(0.6).timeout
	if is_inside_tree() and not Run.doors.is_empty():
		_on_door_pressed(randi() % Run.doors.size())


# ================================================================ host

func _on_peer_ready(_id: int) -> void:
	if not _started and Net.all_peers_ready():
		_started = true
		_p_votes.rpc({})


func _on_peer_left(id: int) -> void:
	votes.erase(id)
	if _started and not _opening:
		_p_votes.rpc(votes)
		_try_resolve()


@rpc("any_peer", "reliable")
func _h_vote(i: int) -> void:
	if not Net.is_host() or not _started or _opening or i < 0 or i >= Run.doors.size():
		return
	votes[Net.sender_id()] = i
	_p_votes.rpc(votes)
	_try_resolve()


func _try_resolve() -> void:
	for p in Net.connected_peers():
		if not votes.has(p):
			return
	if votes.is_empty():
		return
	var counts := {}
	for p in votes:
		counts[votes[p]] = counts.get(votes[p], 0) + 1
	var best: int = counts.values().max()
	var tied: Array = counts.keys().filter(func(i): return counts[i] == best)
	var winner: int = tied.pick_random()
	if tied.has(votes.get(Net.my_id(), -1)):
		winner = votes[Net.my_id()]
	_opening = true
	_p_open.rpc(winner)
	await get_tree().create_timer(OPEN_DELAY).timeout
	if not is_inside_tree():
		return
	var door: String = Run.doors[winner]
	Run.news = []
	Run.enter_door(winner)
	if Net.autoplay:
		print("[path] room %d: %s door -> %s" % [Run.floor_step, door, Run.room])
	Net.goto_scene(Run.room_scene())


# ================================================================ host -> all

@rpc("authority", "call_local", "reliable")
func _p_votes(v: Dictionary) -> void:
	votes = v
	_voting_open = true
	_refresh()
	if Net.autoplay and not _auto_voted:
		_autoplay_vote()


@rpc("authority", "call_local", "reliable")
func _p_open(i: int) -> void:
	_chosen = i
	_refresh()


## One door: an arch with the room icon, its name and what it means.
class DoorCard extends Button:
	var view: Control
	var index := 0
	var kind := "combat"
	var _lit := 0.0  # 0..1: how far the hover light has spilled out of the doorway

	func _ready() -> void:
		custom_minimum_size = Vector2(150, 190)
		flat = true
		focus_mode = FOCUS_ALL
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())  # the light shows focus instead
		var d: Dictionary = Data.door(kind)
		tooltip_text = "%s: %s" % [d.name, d.desc]
		var name_l := Art.label(d.name, 12, Art.node_color(kind))
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.position = Vector2(0, 122)
		name_l.size = Vector2(150, 16)
		name_l.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(name_l)
		var desc := Art.label(d.desc, 7, Color("b0a8e0"))
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD
		desc.position = Vector2(8, 140)
		desc.size = Vector2(134, 40)
		desc.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(desc)

	func _process(delta: float) -> void:
		var lit_now: bool = is_hovered() or (has_focus() and view._keys_used)
		var want := 1.0 if view._chosen == index or (lit_now and not disabled) else 0.0
		_lit = move_toward(_lit, want, delta * 5.0)

	func _draw() -> void:
		var t: float = view._t
		var col: Color = Art.node_color(kind)
		var chosen: bool = view._chosen == index
		var dim: bool = view._chosen >= 0 and not chosen
		# Hovered (or chosen) doors throw their light out across the floor in front of them.
		if _lit > 0.0:
			var spill := col.lightened(0.3)
			var clear := spill
			clear.a = 0.0
			spill.a = 0.4 * _lit
			draw_polygon(PackedVector2Array([Vector2(28, 118), Vector2(122, 118), Vector2(150, 190), Vector2(0, 190)]),
				PackedColorArray([spill, spill, clear, clear]))
		# Stone arch.
		var arch := Rect2(25, 8, 100, 110)
		draw_rect(Rect2(arch.position + Vector2(-6, 30), Vector2(arch.size.x + 12, arch.size.y - 30)), Color("3a3346"))
		draw_circle(Vector2(75, 46), 56.0, Color("3a3346"))
		# The opening; lit up, light fills it.
		var inside := Color("120f22").lerp(col.lightened(0.2), 0.35 * _lit)
		draw_rect(Rect2(arch.position + Vector2(0, 38), Vector2(arch.size.x, arch.size.y - 38)), inside)
		draw_circle(Vector2(75, 46), 50.0, inside)
		draw_rect(Rect2(0, 118, 150, 4), Color("3a3346"))
		# Glow from inside the doorway.
		var glow := col
		glow.a = 0.12 + (0.12 * sin(t * 3.0 + index) if not dim else 0.0)
		draw_circle(Vector2(75, 70), 40.0, glow)
		if _lit > 0.0:
			# Motes drifting up out of the light.
			for i in 6:
				var k := fmod(t * 0.4 + i / 6.0, 1.0)
				var mote := col.lightened(0.6)
				mote.a = _lit * sin(k * PI)
				draw_rect(Rect2(Vector2(40 + i * 14 + sin(t * 2.0 + i) * 4.0, 112 - k * 70), Vector2(2, 2)), mote)
		var tex: Texture2D = Art.node_icon(kind, Run.floor_num)
		var sz := Vector2(64, 64) if kind == "boss" else Vector2(44, 44)
		var bob := sin(t * 2.0 + index * 1.7) * 2.0
		draw_texture_rect(tex, Rect2(Vector2(75, 72 + bob) - sz / 2.0, sz), false, Color(1, 1, 1, 0.35 if dim else 1.0))
		# Vote pips.
		var voters: Array = []
		for peer in view.votes:
			if view.votes[peer] == index:
				voters.append(peer)
		voters.sort()
		for i in voters.size():
			var px := 75.0 - voters.size() * 5.0 + i * 10.0
			draw_rect(Rect2(px, 182, 8, 6), view._peer_color(voters[i]))
			draw_rect(Rect2(px, 182, 8, 6), Color.BLACK, false, 1.0)
