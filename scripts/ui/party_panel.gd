extends BoxContainer
## Compact party status (portrait, HP, gold, boons and curses) shown on the map and in events.
## Rebuilds itself whenever Run state changes.

var compact := false  # one-line rows for the horizontal strip in event scenes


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
	portrait.texture = Art.sprite(h["class"])
	portrait.custom_minimum_size = Vector2(24, 24)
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
	var hp_bar := Art.bar(Color("4caf50"), 3)
	hp_bar.max_value = s.hp
	hp_bar.value = h.hp
	hp_bar.custom_minimum_size = Vector2(60, 3)
	info.add_child(hp_bar)
	info.add_child(Art.label("HP %d/%d  %dg" % [h.hp, s.hp, h.gold], 7, Color("d0c8f0")))
	var parts: Array = []
	var tips: Array = []
	for id in h.get("boons", []):
		parts.append("[color=#fff07a]%s[/color]" % Data.BOONS[id].name)
		tips.append("Boon - %s: %s" % [Data.BOONS[id].name, Data.BOONS[id].desc])
	for id in h.get("curses", []):
		parts.append("[color=#c88ae8]%s[/color]" % Data.CURSES[id].name)
		tips.append("Curse - %s: %s" % [Data.CURSES[id].name, Data.CURSES[id].desc])
	if not parts.is_empty():
		var tags := RichTextLabel.new()
		tags.bbcode_enabled = true
		tags.fit_content = true
		tags.scroll_active = false
		tags.autowrap_mode = TextServer.AUTOWRAP_WORD if not compact else TextServer.AUTOWRAP_OFF
		tags.add_theme_font_size_override("normal_font_size", 7)
		tags.custom_minimum_size = Vector2(90 if compact else 150, 0)
		tags.text = " ".join(parts)
		info.add_child(tags)
	row.tooltip_text = "\n".join(tips)
	return row
