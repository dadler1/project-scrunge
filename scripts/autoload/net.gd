extends Node
## Session + lobby networking. The host (peer 1) is authoritative for everything.
## Single player uses Godot's OfflineMultiplayerPeer, so the exact same RPC code paths
## run with no network at all.

signal roster_changed
signal connected_to_host
signal connection_failed(reason: String)
signal session_ended(reason: String)
signal peer_scene_ready(id: int)

const DEFAULT_PORT := 24545
# Each player's colour (votes, Party Setup outlines), by join order.
const PEER_COLORS := [Color("f1c40f"), Color("7fd8e8"), Color("ff7eb6"), Color("8fd14f")]
const COMBAT_SCENE := "res://scenes/combat.tscn"
const PATH_SCENE := "res://scenes/path.tscn"
const DRAFT_SCENE := "res://scenes/events/draft.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"

enum Mode { NONE, SINGLE, HOST, CLIENT }

var mode: Mode = Mode.NONE
var local_name := "Player"
## peer_id -> {"name": String}
var players := {}
## Lobby roster: [{"id": int, "owner": int, "name": String, "class": String}]
var heroes: Array = []
var _next_hero_id := 1
## Shown by the main menu after being sent back to it (e.g. host disconnected).
var last_message := ""
var ready_peers := {}

## Debug/testing: `godot -- --autoplay` makes local choices and QTEs automatically.
var autoplay := false
var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var parts: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	autoplay = args.has("autoplay")
	if args.has("screenshot"):
		_screenshot_later(args["screenshot"], float(args.get("shot_delay", "5")))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


## Debug: `-- --screenshot=C:/path/shot.png --shot_delay=5` saves the screen then quits.
func _screenshot_later(path: String, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()


func my_id() -> int:
	return multiplayer.get_unique_id()


func is_host() -> bool:
	return multiplayer.is_server()


func is_online() -> bool:
	return mode == Mode.HOST or mode == Mode.CLIENT


## Peer id that sent the current RPC (or this peer for direct local calls).
func sender_id() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else my_id()


func connected_peers() -> Array:
	var ids: Array = [my_id()]
	if is_online():
		ids.append_array(multiplayer.get_peers())
	return ids


# ---------------------------------------------------------------- session setup

## player_name: "" for a generated name (--name=<n> in tests).
func start_single(player_name := "") -> void:
	_reset()
	mode = Mode.SINGLE
	local_name = player_name
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players[1] = {"name": player_name}
	_add_hero(1, player_name)
	roster_changed.emit()


func host(player_name := "", port := DEFAULT_PORT) -> Error:
	_reset()
	var peer := ENetMultiplayerPeer.new()
	if args.has("bind"):
		peer.set_bind_ip(args["bind"])
	var err := peer.create_server(port, Data.MAX_PARTY - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	local_name = player_name
	players[1] = {"name": player_name}
	_add_hero(1, player_name)
	roster_changed.emit()
	return OK


func join(player_name: String, address: String, port := DEFAULT_PORT) -> Error:
	_reset()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	local_name = player_name
	return OK


func leave() -> void:
	_reset()
	Run.end_run()
	get_tree().change_scene_to_file(MENU_SCENE)


func _reset() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.NONE
	players.clear()
	heroes.clear()
	ready_peers.clear()
	_next_hero_id = 1


# ---------------------------------------------------------------- connection events

func _on_connected_to_server() -> void:
	_register.rpc_id(1, local_name)
	connected_to_host.emit()


func _on_connection_failed() -> void:
	_reset()
	connection_failed.emit("Could not connect to host.")


func _on_server_disconnected() -> void:
	_reset()
	Run.end_run()
	last_message = "Host disconnected."
	session_ended.emit(last_message)
	get_tree().change_scene_to_file(MENU_SCENE)


func _on_peer_connected(_id: int) -> void:
	pass  # Peers announce themselves through _register.


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	players.erase(id)
	if Run.active:
		# Mid-run: keep their heroes; the host plays them automatically.
		_broadcast_roster()
		return
	heroes = heroes.filter(func(h): return h.owner != id)
	_broadcast_roster()


# ---------------------------------------------------------------- lobby

@rpc("any_peer", "reliable")
func _register(player_name: String) -> void:
	if not is_host():
		return
	var id := sender_id()
	if Run.active or heroes.size() >= Data.MAX_PARTY:
		_kick.rpc_id(id, "Lobby is full or the run already started.")
		return
	players[id] = {"name": player_name}
	_add_hero(id, player_name)
	_broadcast_roster()


@rpc("authority", "reliable")
func _kick(reason: String) -> void:
	_reset()
	connection_failed.emit(reason)


func _add_hero(owner: int, hero_name: String) -> void:
	var used := heroes.map(func(h): return h["class"])
	var cls := "warrior"
	for c in Data.CLASS_ORDER:
		if not used.has(c):
			cls = c
			break
	if heroes.is_empty() and Data.CLASSES.has(args.get("class", "")):
		cls = args["class"]  # debug: --class=rogue picks the first hero's class
	if hero_name == "":
		hero_name = _fresh_name()
	if players.has(owner):
		players[owner].name = hero_name  # a player goes by their hero's name
	heroes.append({"id": _next_hero_id, "owner": owner, "name": hero_name, "class": cls, "kit": Data.CLASSES[cls].kit.duplicate()})
	_next_hero_id += 1


## A hero name nobody in the party has yet, from Data.HERO_NAMES (players don't type names; a
## character customization screen will replace this later).
func _fresh_name() -> String:
	var taken := heroes.map(func(h): return h.name)
	var free: Array = Data.HERO_NAMES.filter(func(n): return not taken.has(n))
	return free.pick_random() if not free.is_empty() else Data.HERO_NAMES.pick_random()



## A player's colour: the host first, then by join order.
func peer_color(peer: int) -> Color:
	var ids: Array = players.keys()
	ids.sort()
	var i := ids.find(peer)
	return PEER_COLORS[i % PEER_COLORS.size()] if i >= 0 else Color.WHITE


func request_class(hero_id: int, cls: String) -> void:
	if is_host():
		_set_class(hero_id, cls)
	else:
		_set_class.rpc_id(1, hero_id, cls)


@rpc("any_peer", "reliable")
func _set_class(hero_id: int, cls: String) -> void:
	if not is_host() or not Data.CLASSES.has(cls):
		return
	for h in heroes:
		if h.id == hero_id and h.owner == sender_id():
			if h["class"] != cls:
				h.kit = Data.CLASSES[cls].kit.duplicate()  # a new class starts from its own kit
			h["class"] = cls
	_broadcast_roster()


## Party Setup: this player's hero starts with these items (see Data.kit_problem). Each player's
## own unlocks decide what they may pick, so the host only checks the budget and the limits.
func request_kit(hero_id: int, kit: Array) -> void:
	if is_host():
		_set_kit(hero_id, kit)
	else:
		_set_kit.rpc_id(1, hero_id, kit)


@rpc("any_peer", "reliable")
func _set_kit(hero_id: int, kit: Array) -> void:
	if not is_host() or Data.kit_problem(kit, Data.KIT_POINTS.keys()) != "":
		return
	for h in heroes:
		if h.id == hero_id and h.owner == sender_id():
			h.kit = kit.duplicate()
	_broadcast_roster()


func _broadcast_roster() -> void:
	if mode == Mode.SINGLE:
		roster_changed.emit()
	else:
		_sync_roster.rpc(players, heroes)


@rpc("authority", "call_local", "reliable")
func _sync_roster(p: Dictionary, h: Array) -> void:
	players = p
	heroes = h
	roster_changed.emit()


# ---------------------------------------------------------------- run flow

func start_run() -> void:
	if not is_host():
		return
	Run.host_start(heroes)
	# Debug: `-- --event=shop` (or trap, curse, boon, puzzle, rest, combat, elite, boss)
	# jumps straight into a room of that kind with a random starting cantrip each;
	# afterwards the run continues from the door choice.
	if args.has("event") and (Data.ROOM_SCENES.has(args["event"]) or args["event"] == "path"):
		for h in Run.heroes:
			Run.add_cantrip(h.id, Progress.cantrip_pool().pick_random())
		if args["event"] == "path":  # straight to the first door choice
			goto_scene(PATH_SCENE)
			return
		Run.enter_room(args["event"])
		goto_scene(Run.room_scene())
		return
	goto_scene(DRAFT_SCENE)


## Host: move every peer to a scene.
func goto_scene(path: String) -> void:
	if is_host():
		ready_peers.clear()
		_goto_scene.rpc(path)


@rpc("authority", "call_local", "reliable")
func _goto_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)


## Scenes call this once loaded; the host waits for every peer before sending scene RPCs.
## (Lives on the autoload so it can never arrive before the receiving node exists.)
func report_scene_ready() -> void:
	if is_host():
		_mark_ready(my_id())
	else:
		_scene_ready.rpc_id(1)


@rpc("any_peer", "reliable")
func _scene_ready() -> void:
	if is_host():
		_mark_ready(sender_id())


func _mark_ready(id: int) -> void:
	ready_peers[id] = true
	peer_scene_ready.emit(id)


func all_peers_ready() -> bool:
	for id in connected_peers():
		if not ready_peers.has(id):
			return false
	return true
