extends Control

var _name_edit: LineEdit
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _status: Label


## The game version plus the build tools/build_windows.sh bakes in, e.g. "0.1.0 build 12 - abc1234"
## ("0.1.0 dev" when run from the editor).
static func build_version() -> String:
	var v: String = ProjectSettings.get_setting("application/config/version", "0.0.0")
	var f := FileAccess.open("res://build_info.txt", FileAccess.READ)
	return "%s %s" % [v, f.get_as_text().strip_edges() if f else "dev"]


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

	box.add_child(Art.label("Your name"))
	_name_edit = LineEdit.new()
	_name_edit.text = Net.args.get("name", "Player")
	_name_edit.max_length = 12
	box.add_child(_name_edit)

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


func _player_name() -> String:
	var n := _name_edit.text.strip_edges()
	return n if n != "" else "Player"


func _port() -> int:
	return int(_port_edit.text) if _port_edit.text.is_valid_int() else Net.DEFAULT_PORT


func _on_single() -> void:
	Net.start_single(_player_name())
	for i in int(Net.args.get("heroes", "1")) - 1:
		Net.add_local_hero()
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)


func _on_host() -> void:
	var err := Net.host(_player_name(), _port())
	if err != OK:
		_status.text = "Could not host on port %d (error %d)." % [_port(), err]
		return
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)


func _on_join() -> void:
	var err := Net.join(_player_name(), _ip_edit.text.strip_edges(), _port())
	if err != OK:
		_status.text = "Could not start connection (error %d)." % err
		return
	_status.text = "Connecting..."


func _show_status(msg: String) -> void:
	_status.text = msg


func _on_connected() -> void:
	get_tree().change_scene_to_file(Net.LOBBY_SCENE)
