extends Control
## Floor map. The party moves together: every connected player votes for one of the glowing
## rooms, and once everyone has voted the host moves the party. Most votes wins; a tie goes to
## the host's pick when it is one of the tied rooms, otherwise to a random tied room.
## In single player your click is the only vote, so it moves right away.
##
## Host -> all  : _m_votes, _m_move
## Peer -> host : _h_vote

const MapView = preload("res://scripts/map/map_view.gd")
const PartyPanel = preload("res://scripts/ui/party_panel.gd")

const MOVE_DELAY := 0.9
const PEER_COLORS := [Color("f1c40f"), Color("7fd8e8"), Color("ff7eb6"), Color("8fd14f")]

var votes := {}  # peer id -> node id, as last broadcast by the host
var view: MapView
var _voting_open := false
var _auto_voted := false
var _status: Label
var _info: Label
var _votes_box: VBoxContainer

# ---- host only
var _started := false
var _moving := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build()
	Run.changed.connect(_refresh)
	if Net.is_host():
		Net.peer_scene_ready.connect(_on_peer_ready)
		multiplayer.peer_disconnected.connect(_on_peer_left)
	Net.report_scene_ready()


func _build() -> void:
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(Run.floor_num)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.08, 0.55)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)

	var title := Art.label("Floor %d - %s" % [Run.floor_num, Data.FLOOR_NAMES.get(Run.floor_num, "")], 12, Color("f1c40f"))
	title.position = Vector2(10, 3)
	add_child(title)
	_status = Art.label("", 8, Color("b0a8e0"))
	_status.position = Vector2(10, 19)
	add_child(_status)

	var map_panel := Panel.new()
	map_panel.position = Vector2(6, 32)
	map_panel.size = Vector2(424, 324)
	add_child(map_panel)
	view = MapView.new()
	view.position = Vector2(14, 10)
	view.size = Vector2(396, 304)
	view.node_pressed.connect(_on_node_pressed)
	view.node_hovered.connect(_on_node_hovered)
	map_panel.add_child(view)

	var side := Panel.new()
	side.position = Vector2(436, 4)
	side.size = Vector2(198, 352)
	add_child(side)
	var box := VBoxContainer.new()
	box.position = Vector2(6, 4)
	box.size = Vector2(186, 344)
	box.add_theme_constant_override("separation", 4)
	side.add_child(box)
	box.add_child(Art.label("Party", 9, Color("f1c40f")))
	var party := PartyPanel.new()
	party.vertical = true
	box.add_child(party)
	box.add_child(HSeparator.new())
	_votes_box = VBoxContainer.new()
	_votes_box.add_theme_constant_override("separation", 1)
	box.add_child(_votes_box)
	_info = Art.label("", 8, Color("d0c8f0"))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info.custom_minimum_size = Vector2(186, 30)
	_info.text = "Hover over a room to see what it is."
	box.add_child(_info)
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(spacer)
	var legend := GridContainer.new()
	legend.columns = 2
	legend.add_theme_constant_override("h_separation", 6)
	legend.add_theme_constant_override("v_separation", 0)
	for t in Data.NODE_ORDER:
		if t == "boss":
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		var icon := TextureRect.new()
		icon.texture = Art.node_icon(t)
		icon.custom_minimum_size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var l := Art.label(Data.NODE_TYPES[t].name, 8, Art.node_color(t))
		l.custom_minimum_size = Vector2(62, 0)
		row.add_child(l)
		legend.add_child(row)
	box.add_child(legend)

	view.rebuild.call_deferred()
	_refresh()


func _peer_color(peer: int) -> Color:
	var ids: Array = Net.players.keys()
	ids.sort()
	var i := ids.find(peer)
	return PEER_COLORS[i % PEER_COLORS.size()] if i >= 0 else Color.WHITE


func _refresh() -> void:
	if not is_inside_tree():
		return
	view.votes = votes
	view.interactive = _voting_open and not _moving_local()
	for p in Net.players:
		view.peer_colors[p] = _peer_color(p)
	view.refresh()
	if not _voting_open:
		_status.text = "Waiting for all players..."
	elif _moving_local():
		_status.text = "The party moves on..."
	elif Net.is_online():
		_status.text = "Vote for the next room (glowing). Everyone moves together."
	else:
		_status.text = "Choose the next room (glowing)."
	for c in _votes_box.get_children():
		c.queue_free()
	if Net.is_online():
		_votes_box.add_child(Art.label("Votes", 9, Color("f1c40f")))
		var ids: Array = Net.players.keys()
		ids.sort()
		for p in ids:
			var txt := "%s: " % Net.players[p].name
			if votes.has(p):
				txt += Data.node_type(Run.node(votes[p]).get("type", "")).name
			else:
				txt += "choosing..."
			_votes_box.add_child(Art.label(txt, 8, _peer_color(p)))


func _moving_local() -> bool:
	return view.chosen >= 0


func _on_node_hovered(id: int) -> void:
	var n := Run.node(id)
	var t := Data.node_type(n.type)
	var where := ""
	if Run.reachable().has(id):
		where = "  (reachable)"
	elif Run.visited.has(id):
		where = "  (cleared)"
	_info.text = "%s%s\n%s" % [t.name, where, t.desc]


func _on_node_pressed(id: int) -> void:
	if not _voting_open or _moving_local():
		return
	if Net.is_host():
		_h_vote(id)
	else:
		_h_vote.rpc_id(1, id)


func _autoplay_vote() -> void:
	_auto_voted = true
	await get_tree().create_timer(0.6).timeout
	if not is_inside_tree():
		return
	# Prefer kinds of rooms the party hasn't seen yet, so test runs cover more events.
	var seen: Array = Run.visited.map(func(id): return Run.node(id).type)
	var options: Array = Run.reachable()
	var fresh := options.filter(func(id): return not seen.has(Run.node(id).type))
	_on_node_pressed((fresh if not fresh.is_empty() else options).pick_random())


# ================================================================ host

func _on_peer_ready(_id: int) -> void:
	if not _started and Net.all_peers_ready():
		_started = true
		_m_votes.rpc({})


func _on_peer_left(id: int) -> void:
	votes.erase(id)
	if _started and not _moving:
		_m_votes.rpc(votes)
		_try_resolve()


@rpc("any_peer", "reliable")
func _h_vote(id: int) -> void:
	if not Net.is_host() or not _started or _moving or not Run.reachable().has(id):
		return
	votes[Net.sender_id()] = id
	_m_votes.rpc(votes)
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
	var tied: Array = counts.keys().filter(func(id): return counts[id] == best)
	var winner: int = tied.pick_random()
	if tied.has(votes.get(Net.my_id(), -1)):
		winner = votes[Net.my_id()]
	_moving = true
	_m_move.rpc(winner)
	await get_tree().create_timer(MOVE_DELAY).timeout
	if not is_inside_tree():
		return
	Run.enter_node(winner)
	Net.goto_scene(Run.node_scene())


# ================================================================ host -> all

@rpc("authority", "call_local", "reliable")
func _m_votes(v: Dictionary) -> void:
	votes = v
	if not _voting_open:
		_voting_open = true
		_refresh()
		view.focus_first_reachable()
	_refresh()
	if Net.autoplay and not _auto_voted:
		_autoplay_vote()


@rpc("authority", "call_local", "reliable")
func _m_move(id: int) -> void:
	view.chosen = id
	var n := Run.node(id)
	_refresh()
	_status.text = "The party heads for the %s." % Data.node_type(n.type).name
	if Net.autoplay:
		print("[map] party moves to row %d: %s" % [n.row, n.type])
