extends BoxContainer
## Compact party status (portrait wearing their gear, HP, gold, cantrips, boons and curses)
## shown on the door screen and in events. Rebuilds itself whenever Run state changes.

var compact := false  # one-line rows for the horizontal strip


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	Run.changed.connect(refresh)
	refresh()


func refresh() -> void:
	for c in get_children():
		c.queue_free()
	for h in Run.heroes:
		add_child(_hero_row(h))


func _hero_row(h: Dictionary) -> Control:
	var s := Run.stats(h)
	var mine: bool = h.owner == Net.my_id()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	if compact:
		row.custom_minimum_size = Vector2(120, 0)
	else:
		row.size_flags_horizontal = SIZE_EXPAND_FILL
	var portrait := TextureRect.new()
	portrait.texture = Art.hero_sprite(h["class"], h.equipment)
	portrait.custom_minimum_size = Vector2(32, 32)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.flip_h = true
	row.add_child(portrait)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(info)
	var name_l := Art.label(h.name, 8, Color("f1c40f") if mine else Color("eeeaff"))
	name_l.clip_text = true
	info.add_child(name_l)
	var hp_bar := Art.bar(Art.HP_COLOR, 3)
	hp_bar.max_value = s.hp
	hp_bar.value = h.hp
	hp_bar.custom_minimum_size = Vector2(70, 3)
	info.add_child(hp_bar)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	line.add_child(Art.icon_label("i_hp", "%d/%d" % [h.hp, s.hp], 7, Color("ff9a9a")))
	line.add_child(Art.icon_label("i_gold", str(h.gold), 7, Color("f1c40f")))
	line.add_child(Art.icon_label("i_cantrip", "%d/%d" % [h.cantrips.size(), Data.MAX_CANTRIPS], 7, Color("7fd8e8")))
	info.add_child(line)
	var tips: Array = []
	var marks := HBoxContainer.new()
	marks.add_theme_constant_override("separation", 1)
	for id in h.get("boons", []):
		marks.add_child(_mark("i_boon"))
		tips.append("Boon - %s: %s" % [Data.BOONS[id].name, Data.BOONS[id].desc])
	for id in h.get("curses", []):
		marks.add_child(_mark("i_curse"))
		tips.append("Curse - %s: %s" % [Data.CURSES[id].name, Data.CURSES[id].desc])
	if marks.get_child_count() > 0:
		info.add_child(marks)
	else:
		marks.free()
	tips.push_front("Cantrips: " + (", ".join(h.cantrips.map(func(c): return Data.ability(c).name)) if not h.cantrips.is_empty() else "none"))
	row.tooltip_text = "\n".join(tips)
	return row


func _mark(icon_id: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Art.sprite(icon_id)
	t.custom_minimum_size = Vector2(8, 8)
	t.mouse_filter = MOUSE_FILTER_IGNORE
	return t
