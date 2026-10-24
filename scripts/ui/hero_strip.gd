extends HBoxContainer
## [b]hero_strip.gd[/b]: The controlled hero's stats: HP, Mana, stamina and coins as icons with
## numbers, and an icon per cantrip (hover for its tooltip). Out of combat (door screen, events) it
## is one row along the top with the cantrips at its right end. Combat splits it up (see `parts`):
## HP and coins top-left, cantrips top-right, and HP / Mana / Stamina large in the action panel. Out
## of combat it reads Run (Mana and stamina are full there); in combat combat_ui passes the hero's
## combatant so HP, Mana, stamina and used cantrips are live.
##
## [b]Relationships:[/b] extends HBoxContainer; used by event_base.gd and path.gd (one row on top)
## and combat_ui.gd (split into HP and coins, cantrips, and the big Mana / Stamina bars); reads Run,
## uses PixelBar and RichTip.[br]
## [b]Functions:[/b] _ready, show_hero, refresh, _refresh_bars, _add_cantrips, _stat.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const PixelBar = preload("res://scripts/ui/pixel_bar.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")

## What this strip shows: any of "resources" (HP, Mana, Stamina), "hp" (HP alone), "coins", "cantrips",
## or "bars" (Mana and Stamina as pixel bars with the numbers inside: the combat panel).
var parts: Array = ["resources", "coins", "cantrips"]
var big := false        # larger text and icons (the combat panel)
var width := 608.0      # with resources and cantrips, the cantrips sit at the right end of this
var hero_id := -1
var _combatant := {}
var _bars := {}  # "mana" / "stamina" -> PixelBar, kept between refreshes so drops leave a trail


## [b]_ready[/b]() -> void[br]
## Lays the strip out and refreshes it whenever the run changes.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	add_theme_constant_override("separation", 10 if big else 5)
	Run.changed.connect(refresh)
	refresh()


## [b]show_hero[/b](id: int, combatant: Dictionary) -> void[br]
## Show this hero; `combatant` is their live combat state (empty out of combat).[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the hero's id[br]
## - [param combatant] (Dictionary) (optional, default {}): their live combat state (empty out of
##   combat)[br]
## [b]Outputs:[/b] none.
func show_hero(id: int, combatant := {}) -> void:
	hero_id = id
	_combatant = combatant
	refresh()


## [b]refresh[/b]() -> void[br]
## Rebuilds the strip's parts (resources, coins, cantrips or bars) for the shown hero.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func refresh() -> void:
	var h := Run.hero(hero_id)
	if parts.has("bars"):
		_refresh_bars(h)
		return
	for c in get_children():
		c.queue_free()
	if h.is_empty():
		return
	var s := Run.stats(h)
	var c := _combatant
	# No HP bar and no name: the ratio is enough, and the name sits under the corner portrait.
	if parts.has("resources") or parts.has("hp"):
		add_child(_stat("i_hp", "%d/%d" % [c.get("hp", h.hp), c.get("max_hp", s.hp)], Color("ff9a9a"), "hp"))
	if parts.has("resources"):
		add_child(_stat("i_mana", "%d/%d" % [c.get("mana", s.mana), c.get("max_mana", s.mana)], Color("7fb2ff"), "mana"))
		add_child(_stat("i_stamina", "%d/%d" % [c.get("stamina", s.stamina), c.get("max_stamina", s.stamina)], Color("c8e86b"), "stamina"))
	if parts.has("coins"):
		add_child(Art.coin_row(h.coins, 12 if big else 7))
	if parts.has("cantrips"):
		if parts.size() > 1:
			custom_minimum_size.x = width
			var gap := Control.new()  # pushes the cantrips to the right end
			gap.size_flags_horizontal = SIZE_EXPAND_FILL
			gap.mouse_filter = MOUSE_FILTER_IGNORE
			add_child(gap)
		_add_cantrips(h, s)


## [b]_refresh_bars[/b](h: Dictionary) -> void[br]
## Mana and Stamina bars, each with its icon on the left; built once, then only their values
## change.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] none.
func _refresh_bars(h: Dictionary) -> void:
	visible = not h.is_empty()
	if h.is_empty():
		return
	var s := Run.stats(h)
	var c := _combatant
	var rows := {"mana": ["i_mana", Art.MANA_COLOR, c.get("mana", s.mana), c.get("max_mana", s.mana)],
		"stamina": ["i_stamina", Color("6fbf3a"), c.get("stamina", s.stamina), c.get("max_stamina", s.stamina)]}
	for key in rows:
		var r: Array = rows[key]
		if not _bars.has(key):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 3)
			row.tooltip_text = Data.STAT_DESCS[key]
			row.mouse_filter = MOUSE_FILTER_STOP
			var icon := TextureRect.new()
			icon.texture = Art.sprite(r[0])
			icon.custom_minimum_size = Vector2(14, 14)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.size_flags_vertical = SIZE_SHRINK_CENTER
			icon.mouse_filter = MOUSE_FILTER_IGNORE
			row.add_child(icon)
			var b := PixelBar.new()
			b.color = r[1]
			b.tick_step = 10
			b.font_size = 9
			b.custom_minimum_size = Vector2(110, 12)
			b.size_flags_vertical = SIZE_SHRINK_CENTER
			row.add_child(b)
			add_child(row)
			_bars[key] = b
		_bars[key].set_values(int(r[2]), int(r[3]))


## [b]_add_cantrips[/b](h: Dictionary, s: Dictionary) -> void[br]
## Adds an icon per cantrip the hero holds (dimmed once used this fight), each with its tooltip.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param s] (Dictionary): their stats (Run.stats)[br]
## [b]Outputs:[/b] none.
func _add_cantrips(h: Dictionary, s: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	add_child(row)
	var used: Array = _combatant.get("cantrips_used", [])
	for id in h.cantrips:
		var icon := TextureRect.new()
		icon.texture = Art.action_icon(id)
		icon.custom_minimum_size = Vector2(10, 10)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = SIZE_SHRINK_CENTER
		icon.mouse_filter = MOUSE_FILTER_STOP
		if used.has(id):
			icon.modulate = Color(1, 1, 1, 0.35)  # already used this fight
		var user := s.duplicate()
		user.max_hp = s.hp
		user.max_mana = s.mana
		RichTip.attach(icon, Rules.action_tooltip(id, user) + ("\n~Already used this fight." if used.has(id) else ""))
		row.add_child(icon)


## [b]_stat[/b](icon_id: String, text: String, color: Color, desc_key: String) -> Control[br]
## A stat as its icon and number, with the stat's description as the tooltip.[br]
## [b]Inputs:[/b][br]
## - [param icon_id] (String): the icon's sprite id[br]
## - [param text] (String): the number shown[br]
## - [param color] (Color): its colour[br]
## - [param desc_key] (String): which Data.STAT_DESCS entry is the tooltip[br]
## [b]Outputs:[/b] Control: the icon and label
func _stat(icon_id: String, text: String, color: Color, desc_key: String) -> Control:
	var l := Art.icon_label(icon_id, text, 12 if big else 7, color)
	if big:
		var icon: TextureRect = l.get_child(0)
		icon.custom_minimum_size = Vector2(14, 14)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		l.add_theme_constant_override("separation", 3)
	l.tooltip_text = Data.STAT_DESCS[desc_key]
	l.mouse_filter = MOUSE_FILTER_STOP
	return l
