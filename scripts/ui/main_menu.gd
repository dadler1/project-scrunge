extends Control
## [b]main_menu.gd[/b]: The main menu: the hero lineup, Single Player, Host Co-op and Join Co-op
## (address and port), and the build version.
##
## [b]Relationships:[/b] extends Control; the first scene; starts sessions through Net
## (start_single, host, join), which open the lobby (lobby.gd).[br]
## [b]Functions:[/b] build_version, _ready, _player_name, _port, _on_single, _on_host, _on_join,
## _show_status, _on_connected.

var _ip_edit: LineEdit
var _port_edit: LineEdit
var _status: Label


## [b]build_version[/b]() -> String[br]
## The game version plus the build tools/build_windows.sh bakes in, e.g. "0.1.0 build 12 - abc1234"
## ("0.1.0 dev" when run from the editor).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] String: the version text shown in the corner
static func build_version() -> String:
	var v: String = ProjectSettings.get_setting("application/config/version", "0.0.0")
	var f := FileAccess.open("res://build_info.txt", FileAccess.READ)
	return "%s %s" % [v, f.get_as_text().strip_edges() if f else "dev"]


## [b]_ready[/b]() -> void[br]
## Builds the menu: title, hero lineup, Single Player / Host / Join buttons, the address and port
## fields; with --single, --host or --join it starts that right away.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(1)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)
	var version := Art.label("v" + build_version(), 7, Color("8a80c0"))
	version.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	version.offset_right = -4
	version.offset_bottom = -2
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	version.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(version)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size = Vector2(240, 0)
	panel.add_child(box)

	var title := Art.label("SCRUNGE", 28, Color("f1c40f"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var heroes_row := HBoxContainer.new()
	heroes_row.alignment = BoxContainer.ALIGNMENT_CENTER
	for c in Data.CLASS_ORDER:
		var tr := TextureRect.new()
		tr.texture = Art.hero_sprite(c)
		tr.custom_minimum_size = Vector2(32, 32)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heroes_row.add_child(tr)
	box.add_child(heroes_row)

	var single := Button.new()
	single.text = "Single Player"
	single.pressed.connect(_on_single)
	box.add_child(single)

	var host := Button.new()
	host.text = "Host Co-op"
	host.pressed.connect(_on_host)
	box.add_child(host)

	var join_row := HBoxContainer.new()
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Host IP"
	_ip_edit.text = "127.0.0.1"
	_ip_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	join_row.add_child(_ip_edit)
	_port_edit = LineEdit.new()
	_port_edit.text = str(Net.DEFAULT_PORT)
	_port_edit.custom_minimum_size = Vector2(56, 0)
	join_row.add_child(_port_edit)
	box.add_child(join_row)

	var join := Button.new()
	join.text = "Join Co-op"
	join.pressed.connect(_on_join)
	box.add_child(join)

	var quit := Button.new()
	quit.text = "Quit"
	quit.pressed.connect(func(): get_tree().quit())
	box.add_child(quit)

	_status = Art.label(Net.last_message, 9, Color("ff8a80"))
	Net.last_message = ""
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_status)

	Net.connected_to_host.connect(_on_connected)
	Net.connection_failed.connect(_show_status)
	Net.session_ended.connect(_show_status)
	single.grab_focus()

	# Command-line shortcuts for testing: --single | --host | --join=<ip>
	if Net.args.has("single"):
		_on_single.call_deferred()
	elif Net.args.has("host"):
		_on_host.call_deferred()
	elif Net.args.has("join"):
		_ip_edit.text = Net.args["join"]
		_on_join.call_deferred()


## [b]_player_name[/b]() -> String[br]
## Heroes get generated names (Net._fresh_name); --name=<n> sets one for tests.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] String: the name from --name, or "" for a generated one
func _player_name() -> String:
	return Net.args.get("name", "")


## [b]_port[/b]() -> int[br]
## The port typed in, or the default one.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] int: the port number
func _port() -> int:
	return int(_port_edit.text) if _port_edit.text.is_valid_int() else Net.DEFAULT_PORT


## [b]_on_single[/b]() -> void[br]
## Starts a single-player session and opens Party Setup.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _on_single() -> void:
	Net.start_single(_player_name())
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)


## [b]_on_host[/b]() -> void[br]
## Hosts a co-op session and opens the lobby (or says why it couldn't).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _on_host() -> void:
	var err := Net.host(_player_name(), _port())
	if err != OK:
		_status.text = "Could not host on port %d (error %d)." % [_port(), err]
		return
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)


## [b]_on_join[/b]() -> void[br]
## Joins the host at the typed address and waits for the connection.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _on_join() -> void:
	var err := Net.join(_player_name(), _ip_edit.text.strip_edges(), _port())
	if err != OK:
		_status.text = "Could not start connection (error %d)." % err
		return
	_status.text = "Connecting..."


## [b]_show_status[/b](msg: String) -> void[br]
## Shows a line under the buttons (connecting, errors).[br]
## [b]Inputs:[/b][br]
## - [param msg] (String): the line to show[br]
## [b]Outputs:[/b] none.
func _show_status(msg: String) -> void:
	_status.text = msg


## [b]_on_connected[/b]() -> void[br]
## Connected to the host: opens the lobby.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _on_connected() -> void:
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)
