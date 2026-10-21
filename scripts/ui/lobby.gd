extends Control

const STAT_ICONS := {"hp": "i_hp", "mana": "i_mana", "stamina": "i_stamina", "pow": "i_atk", "matk": "i_mag", "def": "i_dodge",
	"pres": "i_def", "mres": "i_ward", "spd": "i_spd"}

var _list: VBoxContainer
var _start: Button
var _add: Button
var _info: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(1)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(500, 0)
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var title_text := "Party Setup" if Net.mode == Net.Mode.SINGLE else "Co-op Lobby"
	box.add_child(Art.label(title_text, 16, Color("f1c40f")))
	_info = Art.label("", 9, Color("b0a8e0"))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_info)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	box.add_child(_list)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	var back := Button.new()
	back.text = "Leave"
	back.pressed.connect(Net.leave)
	buttons.add_child(back)
	if Net.mode == Net.Mode.SINGLE:
		_add = Button.new()
		_add.text = "+ Add Hero"
		_add.pressed.connect(Net.add_local_hero)
		buttons.add_child(_add)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	_start = Button.new()
	_start.text = "Start Run"
	_start.pressed.connect(Net.start_run)
	buttons.add_child(_start)

	Net.roster_changed.connect(_refresh)
	_refresh()

	if (Net.autoplay or Net.args.has("autostart")) and Net.is_host():
		_autostart()


func _autostart() -> void:
	var want := int(Net.args.get("players", "1"))
	while is_inside_tree() and Net.heroes.size() < want:
		await get_tree().create_timer(0.2).timeout
	if is_inside_tree():
		await get_tree().create_timer(0.5).timeout
		Net.start_run()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	for h in Net.heroes:
		_list.add_child(_hero_row(h))

	var lines := []
	match Net.mode:
		Net.Mode.SINGLE:
			lines.append("Control up to %d heroes yourself." % Data.MAX_PARTY)
		Net.Mode.HOST:
			var ips := Array(IP.get_local_addresses()).filter(
				func(a): return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"))
			lines.append("Hosting on port %d. Friends join with your IP: %s" % [Net.DEFAULT_PORT, ", ".join(ips)])
			lines.append("(Over the internet, forward UDP port %d or use a VPN like Tailscale/ZeroTier.)" % Net.DEFAULT_PORT)
		Net.Mode.CLIENT:
			lines.append("Connected. Waiting for the host to start the run.")
	_info.text = "\n".join(lines)
	_start.visible = Net.is_host()
	_start.disabled = Net.heroes.is_empty()
	if _add:
		_add.disabled = Net.heroes.size() >= Data.MAX_PARTY


func _hero_row(h: Dictionary) -> Control:
	var mine: bool = h.owner == Net.my_id()
	var row := PanelContainer.new()
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	row.add_child(hb)

	var portrait := TextureRect.new()
	portrait.texture = Art.hero_sprite(h["class"])
	portrait.custom_minimum_size = Vector2(32, 32)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.flip_h = true
	hb.add_child(portrait)

	# Name, a one-line class blurb, then the class's base stats as icons (hover one for its name).
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(196, 0)
	info.add_theme_constant_override("separation", 1)
	var name_text: String = h.name + ("  (you)" if mine else "")
	info.add_child(Art.label(name_text, 10, Color("f1c40f") if mine else Color("eeeaff")))
	var cls: Dictionary = Data.CLASSES[h["class"]]
	info.add_child(Art.label("%s: %s" % [cls.name, cls.desc], 7, Color("b0a8e0")))
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 5)
	for k in STAT_ICONS:
		var s := Art.icon_label(STAT_ICONS[k], str(cls.stats[k]), 7, Color("eeeaff"))
		s.tooltip_text = "%s: %s" % [Data.STAT_NAMES[k], Data.STAT_DESCS[k]]
		s.mouse_filter = MOUSE_FILTER_STOP
		stats.add_child(s)
	info.add_child(stats)
	hb.add_child(info)

	for c in Data.CLASS_ORDER:
		var b := Button.new()
		b.text = Data.CLASSES[c].name
		b.toggle_mode = true
		b.button_pressed = h["class"] == c
		b.disabled = not mine
		b.pressed.connect(Net.request_class.bind(h.id, c))
		hb.add_child(b)

	if Net.mode == Net.Mode.SINGLE and Net.heroes.size() > 1:
		var rm := Button.new()
		rm.text = "x"
		rm.pressed.connect(Net.remove_local_hero.bind(h.id))
		hb.add_child(rm)
	return row
