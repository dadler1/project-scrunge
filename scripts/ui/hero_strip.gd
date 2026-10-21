extends VBoxContainer
## The controlled hero's stats along the top of the screen: HP bar, Mana, stamina, gold and an icon
## per cantrip (hover for its tooltip). Used on the door screen, in events and in combat. Out of
## combat it reads Run (Mana and stamina are full there); in combat combat_ui passes the hero's
## combatant so HP, Mana, stamina and used cantrips are live.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")

var two_rows := false  # stack the stats under the HP bar (for the narrow corner in combat)
var hero_id := -1
var _combatant := {}


func _ready() -> void:
	add_theme_constant_override("separation", 1)
	Run.changed.connect(refresh)
	refresh()


## Show this hero; `combatant` is their live combat state (empty out of combat).
func show_hero(id: int, combatant := {}) -> void:
	hero_id = id
	_combatant = combatant
	refresh()


func refresh() -> void:
	for c in get_children():
		c.queue_free()
	var h := Run.hero(hero_id)
	if h.is_empty():
		return
	var s := Run.stats(h)
	var c := _combatant
	var hp: int = c.get("hp", h.hp)
	var max_hp: int = c.get("max_hp", s.hp)
	# No name here: the hero's name sits under the corner portrait. The cantrip icons share the
	# HP bar's row; with two rows (combat), Mana, Stamina and Gold go underneath.
	var row := _row()
	add_child(row)
	var hp_bar := Art.bar(Art.HP_COLOR, 5)
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_bar.custom_minimum_size = Vector2(56 if two_rows else 80, 5)
	hp_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	hp_bar.tooltip_text = Data.STAT_DESCS.hp
	row.add_child(hp_bar)
	row.add_child(Art.icon_label("i_hp", "%d/%d" % [hp, max_hp], 7, Color("ff9a9a")))
	var stats_row := row
	if two_rows:
		_add_cantrips(row, h, s)
		stats_row = _row()
		add_child(stats_row)
	stats_row.add_child(_stat("i_mana", "%d/%d" % [c.get("mana", s.mana), c.get("max_mana", s.mana)], Color("7fb2ff"), "mana"))
	stats_row.add_child(_stat("i_stamina", "%d/%d" % [c.get("stamina", s.stamina), c.get("max_stamina", s.stamina)], Color("c8e86b"), "stamina"))
	stats_row.add_child(_stat("i_gold", str(h.gold), Color("f1c40f"), "gold"))
	if not two_rows:
		_add_cantrips(row, h, s)


func _add_cantrips(row: HBoxContainer, h: Dictionary, s: Dictionary) -> void:
	var used: Array = _combatant.get("cantrips_used", [])
	for id in h.cantrips:
		var icon := TextureRect.new()
		icon.texture = Art.ability_icon(id)
		icon.custom_minimum_size = Vector2(10, 10)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = MOUSE_FILTER_STOP
		if used.has(id):
			icon.modulate = Color(1, 1, 1, 0.35)  # already used this fight
		var user := s.duplicate()
		user.max_hp = s.hp
		user.max_mana = s.mana
		RichTip.attach(icon, Rules.ability_tooltip(id, user) + ("\n~Already used this fight." if used.has(id) else ""))
		row.add_child(icon)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	return row


func _stat(icon_id: String, text: String, color: Color, desc_key: String) -> Control:
	var l := Art.icon_label(icon_id, text, 7, color)
	if desc_key != "":
		l.tooltip_text = Data.STAT_DESCS[desc_key]
		l.mouse_filter = MOUSE_FILTER_STOP
	return l
