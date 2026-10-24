extends Node
## [b]net.gd[/b]: Session + lobby networking. The host (peer 1) is authoritative for everything.
## Single player uses Godot's OfflineMultiplayerPeer, so the exact same RPC code paths run with no
## network at all.
##
## [b]Relationships:[/b] extends Node; autoload; used by every scene: the menu and lobby start and
## fill sessions, combat.gd and the rooms send RPCs and ask who is host; drives Run (host_start) and
## scene changes.[br]
## [b]Functions:[/b] _ready, _screenshot_later, my_id, is_host, is_online, sender_id,
## connected_peers, start_single, host, join, leave, _reset, _on_connected_to_server,
## _on_connection_failed, _on_server_disconnected, _on_peer_connected, _on_peer_disconnected,
## _register, _kick, _add_hero, _fresh_name, peer_color, request_class, _set_class, request_kit,
## _set_kit, _broadcast_roster, _sync_roster, start_run, goto_scene, _goto_scene,
## report_scene_ready, _scene_ready, _mark_ready, all_peers_ready.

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


## [b]_ready[/b]() -> void[br]
## Reads the command-line flags (--autoplay, --screenshot...), hooks up the multiplayer signals and
## goes offline.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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


## [b]_screenshot_later[/b](path: String, delay: float) -> void[br]
## Debug: `-- --screenshot=C:/path/shot.png --shot_delay=5` saves the screen then quits.[br]
## [b]Inputs:[/b][br]
## - [param path] (String): where to save the PNG[br]
## - [param delay] (float): seconds to wait first[br]
## [b]Outputs:[/b] none.
func _screenshot_later(path: String, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()


## [b]my_id[/b]() -> int[br]
## This peer's id.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] int: 1 for the host and single player, the peer id for clients
func my_id() -> int:
	return multiplayer.get_unique_id()


## [b]is_host[/b]() -> bool[br]
## Whether this peer runs the game (single player, or hosting).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true on the host
func is_host() -> bool:
	return multiplayer.is_server()


## [b]is_online[/b]() -> bool[br]
## Whether this is a co-op session.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true when hosting or joined
func is_online() -> bool:
	return mode == Mode.HOST or mode == Mode.CLIENT


## [b]sender_id[/b]() -> int[br]
## Peer id that sent the current RPC (or this peer for direct local calls).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] int: the sender's peer id
func sender_id() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else my_id()


## [b]connected_peers[/b]() -> Array[br]
## Everyone in the session, this peer included.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Array: their peer ids
func connected_peers() -> Array:
	var ids: Array = [my_id()]
	if is_online():
		ids.append_array(multiplayer.get_peers())
	return ids


# ---------------------------------------------------------------- session setup

## [b]start_single[/b](player_name: String) -> void[br]
## Starts a single-player session with one hero.[br]
## [b]Inputs:[/b][br]
## - [param player_name] (String) (optional, default ""): the player's hero name ("" for a generated
##   one)[br]
## [b]Outputs:[/b] none.
func start_single(player_name := "") -> void:
	_reset()
	mode = Mode.SINGLE
	local_name = player_name
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players[1] = {"name": player_name}
	_add_hero(1, player_name)
	roster_changed.emit()


## [b]host[/b](player_name: String, port: Variant) -> Error[br]
## Hosts a co-op session on a port (up to Data.MAX_PARTY players).[br]
## [b]Inputs:[/b][br]
## - [param player_name] (String) (optional, default ""): the player's hero name ("" for a generated
##   one)[br]
## - [param port] (Variant) (optional, default DEFAULT_PORT): the UDP port[br]
## [b]Outputs:[/b] Error: OK, or the error from creating the server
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


## [b]join[/b](player_name: String, address: String, port: Variant) -> Error[br]
## Connects to a host; the lobby opens once connected.[br]
## [b]Inputs:[/b][br]
## - [param player_name] (String): the player's hero name ("" for a generated one)[br]
## - [param address] (String): the host's IP address[br]
## - [param port] (Variant) (optional, default DEFAULT_PORT): the UDP port[br]
## [b]Outputs:[/b] Error: OK, or the error from starting the connection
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


## [b]leave[/b]() -> void[br]
## Leaves the session, ends the run and goes back to the main menu.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func leave() -> void:
	_reset()
	Run.end_run()
	get_tree().change_scene_to_file(MENU_SCENE)


## [b]_reset[/b]() -> void[br]
## Closes any connection and clears the players, heroes and ready marks.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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

## [b]_on_connected_to_server[/b]() -> void[br]
## Client: connected; registers with the host.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _on_connected_to_server() -> void:
	_register.rpc_id(1, local_name)
	connected_to_host.emit()


## [b]_on_connection_failed[/b]() -> void[br]
## Client: couldn't connect; says so.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _on_connection_failed() -> void:
	_reset()
	connection_failed.emit("Could not connect to host.")


## [b]_on_server_disconnected[/b]() -> void[br]
## Client: the host went away; ends the run and goes back to the main menu with a message.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _on_server_disconnected() -> void:
	_reset()
	Run.end_run()
	last_message = "Host disconnected."
	session_ended.emit(last_message)
	get_tree().change_scene_to_file(MENU_SCENE)


## [b]_on_peer_connected[/b](_id: int) -> void[br]
## A peer connected (they register themselves next).[br]
## [b]Inputs:[/b][br]
## - [param _id] (int): their peer id (unused)[br]
## [b]Outputs:[/b] none.
func _on_peer_connected(_id: int) -> void:
	pass  # Peers announce themselves through _register.


## [b]_on_peer_disconnected[/b](id: int) -> void[br]
## Host: a player left: mid-run their heroes stay (played automatically), in the lobby they're
## removed.[br]
## [b]Inputs:[/b][br]
## - [param id] (int): their peer id[br]
## [b]Outputs:[/b] none.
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

## [b]_register[/b](player_name: String) -> void[br]
## Host: a joining player gets a hero, unless the lobby is full or the run has started.[br]
## [b]Inputs:[/b][br]
## - [param player_name] (String): the name they asked for ("" for a generated one)[br]
## [b]Outputs:[/b] none.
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


## [b]_kick[/b](reason: String) -> void[br]
## Client: the host turned us away.[br]
## [b]Inputs:[/b][br]
## - [param reason] (String): why[br]
## [b]Outputs:[/b] none.
@rpc("authority", "reliable")
func _kick(reason: String) -> void:
	_reset()
	connection_failed.emit(reason)


## [b]_add_hero[/b](owner: int, hero_name: String) -> void[br]
## Adds a hero for a player: the first class not taken yet (or --class), its default kit and a
## name.[br]
## [b]Inputs:[/b][br]
## - [param owner] (int): the player's peer id[br]
## - [param hero_name] (String): the hero's name ("" for a generated one)[br]
## [b]Outputs:[/b] none.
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


## [b]_fresh_name[/b]() -> String[br]
## A hero name nobody in the party has yet, from Data.HERO_NAMES (players don't type names; a
## character customization screen will replace this later).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] String: the name
func _fresh_name() -> String:
	var taken := heroes.map(func(h): return h.name)
	var free: Array = Data.HERO_NAMES.filter(func(n): return not taken.has(n))
	return free.pick_random() if not free.is_empty() else Data.HERO_NAMES.pick_random()



## [b]peer_color[/b](peer: int) -> Color[br]
## A player's colour: the host first, then by join order.[br]
## [b]Inputs:[/b][br]
## - [param peer] (int): the player's peer id[br]
## [b]Outputs:[/b] Color: their colour (white for an unknown peer)
func peer_color(peer: int) -> Color:
	var ids: Array = players.keys()
	ids.sort()
	var i := ids.find(peer)
	return PEER_COLORS[i % PEER_COLORS.size()] if i >= 0 else Color.WHITE


## [b]request_class[/b](hero_id: int, cls: String) -> void[br]
## Party Setup: asks the host to change a hero's class.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param cls] (String): the class id[br]
## [b]Outputs:[/b] none.
func request_class(hero_id: int, cls: String) -> void:
	if is_host():
		_set_class(hero_id, cls)
	else:
		_set_class.rpc_id(1, hero_id, cls)


## [b]_set_class[/b](hero_id: int, cls: String) -> void[br]
## Host: changes a hero's class (its kit resets to the new class's default).[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param cls] (String): the class id[br]
## [b]Outputs:[/b] none.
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


## [b]request_kit[/b](hero_id: int, kit: Array) -> void[br]
## Party Setup: this player's hero starts with these items (see Data.kit_problem). Each player's own
## unlocks decide what they may pick, so the host only checks the budget and the limits.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param kit] (Array): the starting item ids[br]
## [b]Outputs:[/b] none.
func request_kit(hero_id: int, kit: Array) -> void:
	if is_host():
		_set_kit(hero_id, kit)
	else:
		_set_kit.rpc_id(1, hero_id, kit)


## [b]_set_kit[/b](hero_id: int, kit: Array) -> void[br]
## Host: sets a hero's starting kit, if it's within the budget and limits.[br]
## [b]Inputs:[/b][br]
## - [param hero_id] (int): the hero's id[br]
## - [param kit] (Array): the starting item ids[br]
## [b]Outputs:[/b] none.
@rpc("any_peer", "reliable")
func _set_kit(hero_id: int, kit: Array) -> void:
	if not is_host() or Data.kit_problem(kit, Data.KIT_POINTS.keys()) != "":
		return
	for h in heroes:
		if h.id == hero_id and h.owner == sender_id():
			h.kit = kit.duplicate()
	_broadcast_roster()


## [b]_broadcast_roster[/b]() -> void[br]
## Host: sends the players and heroes to everyone (or just updates the lobby in single player).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _broadcast_roster() -> void:
	if mode == Mode.SINGLE:
		roster_changed.emit()
	else:
		_sync_roster.rpc(players, heroes)


## [b]_sync_roster[/b](p: Dictionary, h: Array) -> void[br]
## Everyone: the latest players and heroes.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): {peer id: {"name"}}[br]
## - [param h] (Array): the roster's heroes[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _sync_roster(p: Dictionary, h: Array) -> void:
	players = p
	heroes = h
	roster_changed.emit()


# ---------------------------------------------------------------- run flow

## [b]start_run[/b]() -> void[br]
## Host: starts the run with the roster's heroes and goes to the cantrip draft (or, with --event,
## straight into a room).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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


## [b]goto_scene[/b](path: String) -> void[br]
## Host: move every peer to a scene.[br]
## [b]Inputs:[/b][br]
## - [param path] (String): the scene's res:// path[br]
## [b]Outputs:[/b] none.
func goto_scene(path: String) -> void:
	if is_host():
		ready_peers.clear()
		_goto_scene.rpc(path)


## [b]_goto_scene[/b](path: String) -> void[br]
## Everyone: changes to a scene.[br]
## [b]Inputs:[/b][br]
## - [param path] (String): the scene's res:// path[br]
## [b]Outputs:[/b] none.
@rpc("authority", "call_local", "reliable")
func _goto_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)


## [b]report_scene_ready[/b]() -> void[br]
## Scenes call this once loaded; the host waits for every peer before sending scene RPCs. (Lives on
## the autoload so it can never arrive before the receiving node exists.)[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func report_scene_ready() -> void:
	if is_host():
		_mark_ready(my_id())
	else:
		_scene_ready.rpc_id(1)


## [b]_scene_ready[/b]() -> void[br]
## Host: a peer says its scene is ready.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
@rpc("any_peer", "reliable")
func _scene_ready() -> void:
	if is_host():
		_mark_ready(sender_id())


## [b]_mark_ready[/b](id: int) -> void[br]
## Host: marks a peer's scene ready and tells the scene.[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the peer id[br]
## [b]Outputs:[/b] none.
func _mark_ready(id: int) -> void:
	ready_peers[id] = true
	peer_scene_ready.emit(id)


## [b]all_peers_ready[/b]() -> bool[br]
## Whether every connected peer has loaded the current scene.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true when they all have
func all_peers_ready() -> bool:
	for id in connected_peers():
		if not ready_peers.has(id):
			return false
	return true
