extends Control
## [b]combat_ui.gd[/b]: Combat presentation + local input. Never changes game state itself: it
## renders host snapshots and emits the local player's choices (with QTE results) back to combat.gd.
## Host messages are played back in order through a small queue so animations (lunges, projectiles,
## hit flashes, deaths) finish before the next message is shown.
##
## [b]Relationships:[/b] extends Control; made by combat.gd, which pushes every host message to it
## and listens for its choices; uses combat_rules.gd for descriptions and targets, the QTEs,
## HeroStrip, HeroPortrait, RoomDots, PixelBar, ShiftTip, RichTip, BagButton, NextArrow, SpeechText
## and Inventory; holds the inner classes TurnSlot, _DefendCountdown, FxLayer and UnitView.[br]
## [b]Functions:[/b] _ready, _inset, _build_resources, _refresh_resources, _open_inventory,
## _make_view, _layout, push, _pump, _wait, on_state, _refresh_turn_bar, on_turn, on_intent,
## on_victory, on_end, _play_event, _play_act, _play_strike, _shake, _set_title, _set_waiting,
## _clear_menu, _add_button, _fit_menu, _empty_slot, _add_back_button, _add_badge, _focus_first, _menu_header, _show_root_menu, _show_list, _choose_action, _show_coats,
## _show_revive, _show_targets, _on_unit_clicked, _commit_action, _pose_for, _commit_revive,
## _do_wait, _unhandled_input, _autoplay_turn, _process_defense_queue, _defend, _defend_prompt,
## _reward_block, _auto_reward, _disable_all, _choice_row, _run_qte, _stage_qte,
## _make_overlay_panel, _update_hud, _log_line, _float.

signal action_chosen(payload: Dictionary)
signal defense_chosen(payload: Dictionary)
signal reward_chosen(payload: Dictionary)
signal leave_pressed

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")
const HeroStrip = preload("res://scripts/ui/hero_strip.gd")
const HeroPortrait = preload("res://scripts/ui/hero_portrait.gd")
const RoomDots = preload("res://scripts/ui/room_dots.gd")
const Inventory = preload("res://scripts/ui/inventory.gd")
const ShiftTip = preload("res://scripts/ui/shift_tip.gd")
const RhythmQTE = preload("res://scripts/qte/rhythm_qte.gd")
const PixelBar = preload("res://scripts/ui/pixel_bar.gd")
const QTE = preload("res://scripts/qte/qte.gd")
const BagButton = preload("res://scripts/ui/bag_button.gd")
const NextArrow = preload("res://scripts/ui/next_arrow.gd")
const SpeechText = preload("res://scripts/ui/speech_text.gd")
const QTE_SCRIPTS := {
	"timing": preload("res://scripts/qte/timing_qte.gd"),
	"sequence": preload("res://scripts/qte/sequence_qte.gd"),
	"mash": preload("res://scripts/qte/mash_qte.gd"),
	"direction": preload("res://scripts/qte/direction_qte.gd"),
}
const PANEL_Y := 258.0
# What the Defend! prompt calls each defense minigame.
const DEFENSE_KINDS := {"rhythm": "rhythm", "mash": "brace", "direction": "sidestep", "sequence": "counter-spell",
	"timing": "block"}
# What each defense minigame asks, worded for taking a blow (Rules.defense_qte picks the kind).
const DEFENSE_HINTS := {
	"mash": "BRACE for the blow! Click as fast as you can",
	"direction": "Sidestep! Press the arrow the moment it appears",
	"sequence": "Counter the spell: type the arrows (arrow keys / WASD)",
	"timing": "Block it! Click when the marker is in the zone",
}
# The bottom HUD: four widgets, each the panel's full height, left to right: the hero from the
# waist up, their HP / Stamina / Mana, the action buttons and the combat history.
const HUD_PAD := 4.0
const HUD_H := 360.0 - PANEL_Y - 2.0 * HUD_PAD
const PORTRAIT_RECT := Rect2(HUD_PAD, PANEL_Y + HUD_PAD, 84, HUD_H)
const RES_RECT := Rect2(PORTRAIT_RECT.end.x + HUD_PAD, PANEL_Y + HUD_PAD, 88, HUD_H)
const BUTTONS_RECT := Rect2(RES_RECT.end.x + HUD_PAD, PANEL_Y + HUD_PAD, 220, HUD_H)
const LOG_RECT := Rect2(BUTTONS_RECT.end.x + HUD_PAD, PANEL_Y + HUD_PAD, 640.0 - HUD_PAD - (BUTTONS_RECT.end.x + HUD_PAD), HUD_H)
const MENU_COLS := 2
const MENU_ROWS := 4
const MENU_GAP := 2.0
const BACK_H := 13.0  # the back bar under the buttons, as wide as the grid
const BUTTON_H := floorf((HUD_H - BACK_H - 3.0 - MENU_GAP * (MENU_ROWS - 1)) / MENU_ROWS)
const BUTTON_W := floorf((220 - MENU_GAP * (MENU_COLS - 1)) / MENU_COLS)
const CANTRIPS_RIGHT := 501.0  # the cantrip icons end here, just left of the room circles
# What each of the Rogue's poisons does, for the Apply Poison choice.
const COAT_BRIEFS := {"subtle": "Bursts for 3 per stack, 3 turns after the first stack.",
	"disorient": "-10% damage dealt per stack (max 5), 3 turns.", "cripple": "At 10 stacks, stunned for a turn."}
const BUTTON_FONT := 9
const BUTTON_ICON := 12  # an action's own icon on its button
const COST_ICON := 9     # the Stamina / Mana bauble beside a cost: as tall as the cost's digits
const UNIT_W := 84.0
# Everyone stands on the floor in two staggered rows: the y where a unit's feet touch the floor.
const BACK_FEET := 152.0
const FRONT_FEET := 212.0  # high enough that a hero's three bars and statuses clear the bottom panel
const FLY_HEIGHT := 40.0  # flyers hover this far above their spot on the floor
# Where each enemy stands by group size: x center, feet y (the party is mirrored on the right).
const SLOTS := {
	1: [Vector2(200, FRONT_FEET)],
	2: [Vector2(120, BACK_FEET), Vector2(225, FRONT_FEET)],
	3: [Vector2(80, BACK_FEET), Vector2(160, FRONT_FEET), Vector2(240, BACK_FEET)],
	4: [Vector2(50, BACK_FEET), Vector2(125, FRONT_FEET), Vector2(200, BACK_FEET), Vector2(270, FRONT_FEET)],
}
const BOSS_SLOT := Vector2(230, FRONT_FEET)
const BOSS_SIDE_SLOTS := [Vector2(60, BACK_FEET), Vector2(110, FRONT_FEET), Vector2(140, BACK_FEET)]
const FX_COLORS := {
	"slash": Color.WHITE, "smash": Color("c9b48a"), "arrow": Color("e8d8a0"), "magic": Color("c18cff"),
	"fire": Color("ff9a3c"), "frost": Color("8fe3ff"), "poison": Color("8fd14f"), "heal": Color("7ee081"),
	"buff": Color("f1c40f"), "shield": Color("7fd8e8"), "debuff": Color("b267d6"), "smoke": Color("b0b0c0"),
	"mana": Color("7fb2ff"), "summon": Color("b267d6"),
}
const PROJECTILE_FX := ["arrow", "magic", "fire", "frost", "poison"]
# Sounds (Sfx) for an action's effect when it starts (spells, buffs...) and for each strike.
const CAST_SOUNDS := {"magic": "magic", "fire": "fire", "frost": "frost", "heal": "heal", "mana": "heal", "buff": "buff",
	"shield": "buff", "debuff": "debuff", "poison": "poison", "smoke": "dodge", "summon": "summon"}
const STRIKE_SOUNDS := {"slash": "slash", "smash": "smash", "arrow": "arrow", "magic": "magic", "fire": "fire",
	"frost": "frost", "poison": "poison"}
const GUARD_SOUNDS := {"EVADE": "dodge", "PERFECT!": "parry", "PARRY!": "parry", "CAUGHT!": "hit_heavy"}
const GUARD_COLORS := {"PERFECT!": Color("f1c40f"), "PARRY!": Color("8fe3ff"), "CAUGHT!": Color("ff6b6b")}

var combat: Node
var state := {}
var _views := {}
var _speech := {}  # combatant uid -> their speech line on screen (one at a time each)
var _field: Control
var _units_layer: Control
var _fx: FxLayer
var _banner: Label
var _hud: VBoxContainer  # top-right: "Floor 1" (+ ELITE / BOSS) over the room circles
var _coin_strip: HeroStrip      # top-left: coins
var _cantrip_strip: HeroStrip   # top-right, left of the room circles
var _res_bars := {}  # "hp" / "stamina" / "mana" -> PixelBar: the resource widget
var _portrait: HeroPortrait
var _shown_hero := -1  # uid of my hero the top strip and corner portrait follow
var _turn_bar: HBoxContainer
var _log: RichTextLabel
var _menu_title: Label  # the prompt over the buttons ("Click a target", the defense alert...)
var _menu_grid: GridContainer
var _menu_back := Callable()  # what the menu's back button does (none on the top menu)
var _back_bar: Control  # under the button grid: the back button, or an empty bar on the top menu

var _menu_timer: ProgressBar
var _overlay_layer: Control
var _acting := {}
var _defense_queue: Array = []
var _defending := false
var _queue: Array = []
var _pumping := false
var _pending_target_pick := Callable()


# ================================================================ build

## [b]_ready[/b]() -> void[br]
## Builds the battlefield (backdrop, units layer, effects), the top HUD (coins, cantrips, floor
## progress, the Bag, the turn bar, alerts), the bottom HUD's four widgets (portrait, HP / Stamina /
## Mana, the 4x2 buttons, the combat history) and the overlay layer.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_field = Control.new()
	_field.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_field.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_field)
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(Run.floor_num)
	bg.position = Vector2(-8, -8)
	bg.size = Vector2(656, 376)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	_field.add_child(bg)

	_units_layer = Control.new()
	_units_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_units_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_field.add_child(_units_layer)
	_fx = FxLayer.new()
	_fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_fx.mouse_filter = MOUSE_FILTER_IGNORE
	_field.add_child(_fx)

	# The controlled hero's coins top-left and cantrips top-right (left of the floor and room); their
	# portrait and HP / Stamina / Mana are in the bottom HUD (added with it, below).
	_coin_strip = HeroStrip.new()
	_coin_strip.parts = ["coins"]
	_coin_strip.position = Vector2(4, 4)
	add_child(_coin_strip)
	_cantrip_strip = HeroStrip.new()
	_cantrip_strip.parts = ["cantrips"]
	_cantrip_strip.position = Vector2(CANTRIPS_RIGHT, 14)
	_cantrip_strip.grow_horizontal = GROW_DIRECTION_BEGIN  # its right edge stays put
	add_child(_cantrip_strip)
	_hud = VBoxContainer.new()
	_hud.position = Vector2(496, 2)
	_hud.size = Vector2(92, 26)
	_hud.add_theme_constant_override("separation", 1)
	add_child(_hud)
	# Turn order: everyone's upcoming turns by SPD, split by round, centered along the top.
	_turn_bar = HBoxContainer.new()
	_turn_bar.position = Vector2(0, 1)
	_turn_bar.size = Vector2(640, 30)
	_turn_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_turn_bar.mouse_filter = MOUSE_FILTER_IGNORE  # spans the screen: don't block the hero strip's tooltips
	_turn_bar.add_theme_constant_override("separation", 1)
	add_child(_turn_bar)
	_banner = Art.label("", 10, Color("f1c40f"))
	# Alerts sit on the wall, above both sides.
	_banner.position = Vector2(170, 32)
	_banner.size = Vector2(300, 36)
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 3)
	add_child(_banner)
	var bag := BagButton.new()
	bag.pressed.connect(_open_inventory)
	add_child(bag)

	var panel := Panel.new()
	panel.position = Vector2(0, PANEL_Y)
	panel.size = Vector2(640, 360 - PANEL_Y)
	add_child(panel)
	# The bottom HUD's four widgets, left to right, each the panel's full height.
	_portrait = HeroPortrait.new()
	_portrait.track_run = false  # combat events drive it
	_portrait.bust = true
	_portrait.corner = PORTRAIT_RECT.position
	_portrait.frame_size = PORTRAIT_RECT.size
	add_child(_portrait)
	_build_resources()
	_menu_grid = GridContainer.new()
	_menu_grid.position = BUTTONS_RECT.position
	_menu_grid.size = BUTTONS_RECT.size - Vector2(0, BACK_H + 3.0)
	_menu_grid.columns = MENU_COLS
	_menu_grid.add_theme_constant_override("h_separation", int(MENU_GAP))
	_menu_grid.add_theme_constant_override("v_separation", int(MENU_GAP))
	add_child(_menu_grid)
	_back_bar = Control.new()
	_back_bar.position = Vector2(BUTTONS_RECT.position.x, BUTTONS_RECT.end.y - BACK_H)
	_back_bar.size = Vector2(BUTTONS_RECT.size.x, BACK_H)
	add_child(_back_bar)
	# The prompt sits on the floor just above the buttons, outlined so it reads over the battlefield.
	_menu_title = Art.label("", 9, Color("f1c40f"))
	_menu_title.position = Vector2(BUTTONS_RECT.position.x - 40, PANEL_Y - 15)
	_menu_title.size = Vector2(BUTTONS_RECT.size.x + 80, 13)
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_menu_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_menu_title.add_theme_constant_override("outline_size", 3)
	_menu_title.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_menu_title)
	_menu_timer = Art.bar(Color("f1c40f"), 4)
	_menu_timer.visible = false
	# The combat history: every line of the fight, scrollable.
	var history := _inset(LOG_RECT)
	_log = RichTextLabel.new()
	_log.position = Vector2(4, 3)
	_log.size = LOG_RECT.size - Vector2(6, 6)
	_log.bbcode_enabled = true
	_log.scroll_active = true
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 8)
	_log.add_theme_color_override("default_color", Color("d0c8f0"))
	history.add_child(_log)

	_overlay_layer = Control.new()
	_overlay_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_overlay_layer.z_index = 10  # above the front row of units (z 1) and floating numbers (z 2)
	add_child(_overlay_layer)

	_update_hud()
	_set_waiting("Waiting for all players..." if Net.is_online() else "")


## [b]_inset[/b](r: Rect2) -> Panel[br]
## A recessed box in the bottom HUD that holds one of its widgets.[br]
## [b]Inputs:[/b][br]
## - [param r] (Rect2): where it goes, on screen[br]
## [b]Outputs:[/b] Panel: the box
func _inset(r: Rect2) -> Panel:
	var box := Panel.new()
	box.position = r.position
	box.size = r.size
	box.add_theme_stylebox_override("panel", Art.box(Color("120f22"), Color("3a3560"), 1, 3))
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	return box


## [b]_build_resources[/b]() -> void[br]
## The resource widget: HP, Stamina and Mana stacked top to bottom, each an icon and a bar with its
## numbers inside, filling the widget.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _build_resources() -> void:
	var box := _inset(RES_RECT)
	var rows := VBoxContainer.new()
	rows.position = Vector2(4, 4)
	rows.size = RES_RECT.size - Vector2(8, 8)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 6)
	box.add_child(rows)
	var bar_h := floorf((rows.size.y - 2 * 6.0) / 3.0) - 6.0
	var icons := {"hp": "i_hp", "stamina": "i_stamina", "mana": "i_mana"}
	var colors := {"hp": Art.HP_COLOR, "stamina": Color("6fbf3a"), "mana": Art.MANA_COLOR}
	for key in ["hp", "stamina", "mana"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		row.tooltip_text = Data.STAT_DESCS[key]
		row.mouse_filter = MOUSE_FILTER_STOP
		row.size_flags_vertical = SIZE_EXPAND_FILL
		var icon := TextureRect.new()
		icon.texture = Art.sprite(icons[key])
		icon.custom_minimum_size = Vector2(12, 12)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = SIZE_SHRINK_CENTER
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var b := PixelBar.new()
		b.color = colors[key]
		b.tick_step = 10
		b.font_size = 9
		b.custom_minimum_size = Vector2(0, bar_h)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(b)
		rows.add_child(row)
		_res_bars[key] = b


## [b]_refresh_resources[/b](c: Dictionary) -> void[br]
## Points the resource widget at a hero's combatant (its bars keep a damage trail on drops).[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the hero's combatant[br]
## [b]Outputs:[/b] none.
func _refresh_resources(c: Dictionary) -> void:
	var v: UnitView = _views.get(c.uid)
	_res_bars.hp.set_values(v.shown_hp if v else int(c.hp), int(c.max_hp))
	_res_bars.stamina.set_values(int(c.stamina), int(c.max_stamina))
	_res_bars.mana.set_values(int(c.mana), int(c.max_mana))


## [b]_open_inventory[/b]() -> void[br]
## Opens the Bag over the fight (once).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _open_inventory() -> void:
	if _overlay_layer.find_child("Inventory", false, false) == null:
		var inv := Inventory.new()
		inv.name = "Inventory"
		_overlay_layer.add_child(inv)


## [b]_make_view[/b](c: Dictionary) -> UnitView[br]
## Makes a combatant's view (bigger for elites and bosses).[br]
## [b]Inputs:[/b][br]
## - [param c] (Dictionary): the combatant[br]
## [b]Outputs:[/b] UnitView: the view
func _make_view(c: Dictionary) -> UnitView:
	var px: int = 64 if c.get("elite", false) else 48
	if c.get("boss", false):
		px = 96
	var tex: Texture2D = Art.hero_sprite(c.kind, c.get("gear", {})) if c.team == "party" else Art.sprite(c.kind)
	var v := UnitView.new()
	v.ui = self
	v.flying = c.team == "enemy" and Data.MONSTERS.get(c.kind, {}).get("flying", false)
	v.build(c, tex, px)
	v.clicked.connect(_on_unit_clicked)
	_units_layer.add_child(v)
	_views[c.uid] = v
	return v


## [b]_layout[/b](animate: bool) -> void[br]
## Place units in their slots. Dead enemies fade out and give up their slot.[br]
## [b]Inputs:[/b][br]
## - [param animate] (bool): whether units glide to their new spots[br]
## [b]Outputs:[/b] none.
func _layout(animate: bool) -> void:
	for team_name in ["party", "enemy"]:
		var list: Array = state.combatants.filter(func(c): return c.team == team_name and (team_name == "party" or c.alive))
		var boss_i := -1
		for i in list.size():
			if list[i].get("boss", false):
				boss_i = i
		var side := 0
		for i in list.size():
			var c: Dictionary = list[i]
			var pos: Vector2
			if boss_i >= 0:
				if i == boss_i:
					pos = BOSS_SLOT
				else:
					pos = BOSS_SIDE_SLOTS[mini(side, 2)]
					side += 1
			else:
				var slots: Array = SLOTS[clampi(list.size(), 1, 4)]
				pos = slots[mini(i, slots.size() - 1)]
			if team_name == "party":
				pos.x = 640.0 - pos.x
			var v: UnitView = _views.get(c.uid)
			if v == null:
				continue
			var target := Vector2(pos.x - UNIT_W / 2.0, pos.y - v.feet_y())
			# The front row draws over the back row.
			v.z_index = 1 if pos.y == FRONT_FEET else 0
			if v.home == target:
				continue
			if animate and v.home != Vector2.ZERO:
				v.create_tween().tween_property(v, "position", target, 0.3).set_trans(Tween.TRANS_QUAD)
			else:
				v.position = target
			v.home = target


# ================================================================ message queue

## [b]push[/b](method: String, args: Array) -> void[br]
## combat.gd hands every host message to this queue so they play back in order.[br]
## [b]Inputs:[/b][br]
## - [param method] (String): the UI method to call (on_state, on_turn...)[br]
## - [param args] (Array): its arguments[br]
## [b]Outputs:[/b] none.
func push(method: String, args: Array) -> void:
	_queue.append([method, args])
	if not _pumping:
		_pump()


## [b]_pump[/b]() -> void[br]
## Plays the queued host messages one after another, waiting for each to finish.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _pump() -> void:
	_pumping = true
	while not _queue.is_empty():
		var item: Array = _queue.pop_front()
		await callv(item[0], item[1])
		if not is_inside_tree():
			return
	_pumping = false


## [b]_wait[/b](t: float) -> void[br]
## Waits a moment (if still on screen).[br]
## [b]Inputs:[/b][br]
## - [param t] (float): seconds[br]
## [b]Outputs:[/b] none.
func _wait(t: float) -> void:
	if t > 0.0 and is_inside_tree():
		await get_tree().create_timer(t).timeout


# ================================================================ host -> local

## [b]on_state[/b](s: Dictionary, events: Array) -> void[br]
## A new state: makes views for new combatants, plays the events in order, then refreshes the units,
## the HUD and the turn bar.[br]
## [b]Inputs:[/b][br]
## - [param s] (Dictionary): the state[br]
## - [param events] (Array): the events to play back[br]
## [b]Outputs:[/b] none.
func on_state(s: Dictionary, events: Array) -> void:
	var first := _views.is_empty()
	state = s
	for c in state.combatants:
		if not _views.has(c.uid) and not events.any(func(e): return e.type == "summon" and e.uid == c.uid):
			_make_view(c).refresh(c)
	if first:
		_layout(false)
	for e in events:
		await _play_event(e)
		if not is_inside_tree():
			return
	for c in state.combatants:
		var v: UnitView = _views.get(c.uid)
		if v:
			v.active = c.uid == state.active and c.alive
			v.refresh(c)
	_layout(true)
	_refresh_turn_bar()
	# No turn banners: the turn order bar, the menu and the intents already say whose turn it is;
	# the victory and end panels say how the fight went.
	if state.phase in ["player_turn", "enemy_turn", "victory", "defeat"]:
		_banner.text = ""
	if state.phase != "player_turn":
		_acting = {}
		if state.phase in ["enemy_turn", "resolving", "skip"]:
			_set_waiting("")
	_update_hud()


## [b]_refresh_turn_bar[/b]() -> void[br]
## Rebuilds the turn order bar: the coming turns as portraits, split by round, kept clear of the
## cantrip icons.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _refresh_turn_bar() -> void:
	for c in _turn_bar.get_children():
		c.queue_free()
	var last_round := -1
	var shown := 0
	# The bar is centered, so it may reach as far left as it reaches right: keep it clear of the
	# cantrip icons (3 px apart, 10 px each) left of the room circles.
	var n_cantrips: int = Rules.find(state, _shown_hero).get("cantrips", []).size()
	var max_w := 2.0 * (CANTRIPS_RIGHT - maxf(0.0, n_cantrips * 13.0 - 3.0) - 6.0 - 320.0)
	var w := 0.0
	for t in Rules.turn_order(state, 2):
		var now: bool = t.uid == state.get("active", -1) and t.round == state.round
		var need := (TurnSlot.NOW_SIZE.x if now else TurnSlot.SIZE.x) + (17.0 if t.round != last_round else 0.0) + (1.0 if w > 0.0 else 0.0)
		if shown >= 12 or w + need > max_w:
			break
		w += need
		if t.round != last_round:
			var sep := Art.label("R%d" % t.round, 9, Color("f1c40f") if t.round == state.round else Color("8a80c0"))
			sep.custom_minimum_size = Vector2(16, 25)
			sep.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_turn_bar.add_child(sep)
			last_round = t.round
		var c := Rules.find(state, t.uid)
		var slot := TurnSlot.new()
		slot.setup(c, now,
			Art.hero_sprite(c.kind, c.get("gear", {})) if c.team == "party" else Art.sprite(c.kind))
		slot.tooltip_text = "%s - SPD %d%s" % [c.name, round(Rules.stat(c, "spd")),
			"  (slowed)" if c.status.has("slow") else ("  (hasted)" if c.status.has("haste") else "")]
		_turn_bar.add_child(slot)
		shown += 1


## [b]TurnSlot[/b]: One portrait in the turn order bar (gold frame = acting now, red = enemy, blue =
## hero). The portrait keeps its proportions: the box is a little wider than tall, so the sprite is
## shown full width with its empty top or bottom rows cropped, never squeezed.
##
## [b]Relationships:[/b] extends Control; made by the turn order bar for each upcoming turn.[br]
## [b]Functions:[/b] setup, _crop, _draw.
class TurnSlot extends Control:
	const SIZE := Vector2(30, 25)
	const NOW_SIZE := Vector2(34, 29)

	var _tex: Texture2D
	var _src := Rect2()  # the part of the sprite shown, in the sprite's own (shown) pixels
	var _now := false
	var _enemy := false

	## [b]setup[/b](c: Dictionary, now: bool, tex: Texture2D) -> void[br]
	## Sets the slot's portrait and whether it's the one acting now (bigger, gold).[br]
	## [b]Inputs:[/b][br]
	## - [param c] (Dictionary): the combatant[br]
	## - [param now] (bool): whether they're acting now[br]
	## - [param tex] (Texture2D): their portrait[br]
	## [b]Outputs:[/b] none.
	func setup(c: Dictionary, now: bool, tex: Texture2D) -> void:
		_tex = tex
		_now = now
		_enemy = c.team == "enemy"
		custom_minimum_size = NOW_SIZE if now else SIZE
		mouse_filter = MOUSE_FILTER_STOP
		_src = _crop(tex, custom_minimum_size - Vector2(4, 4))

	## [b]_crop[/b](tex: Texture2D, box: Vector2) -> Rect2[br]
	## The part of a sprite that fills a box of this shape without squeezing it: its full width, and
	## as many rows as the box's shape allows, centred on its drawn pixels.[br]
	## [b]Inputs:[/b][br]
	## - [param tex] (Texture2D): the sprite[br]
	## - [param box] (Vector2): the box it's drawn in[br]
	## [b]Outputs:[/b] Rect2: the part to draw, in the sprite's shown pixels
	static func _crop(tex: Texture2D, box: Vector2) -> Rect2:
		var full := Vector2(tex.get_width(), tex.get_height())
		var h := minf(full.y, full.x * box.y / box.x)
		var mid := full.y / 2.0
		var img := Art.image(tex)
		if img != null:
			var used := img.get_used_rect()
			mid = (used.position.y + used.size.y / 2.0) * full.y / img.get_height()
		return Rect2(0, clampf(mid - h / 2.0, 0.0, full.y - h), full.x, h)

	## [b]_draw[/b]() -> void[br]
	## Draws the portrait and its frame: gold for now, red for monsters, blue for heroes.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("120f22"))
		draw_texture_rect_region(_tex, r.grow(-2), _src)
		var col := Color("f1c40f") if _now else (Color("c0392b") if _enemy else Color("3d7cf0"))
		# Borders are drawn inside the slot so neighbours never overlap.
		var w := 3.0 if _now else 2.0
		draw_rect(r.grow(-w / 2.0), col, false, w)


## [b]on_turn[/b](uid: int) -> void[br]
## A hero's turn: shows the action menu for my heroes (autoplay plays it), or who we're waiting
## for.[br]
## [b]Inputs:[/b][br]
## - [param uid] (int): the acting hero's combatant id[br]
## [b]Outputs:[/b] none.
func on_turn(uid: int) -> void:
	var c := Rules.find(state, uid)
	if c.is_empty():
		return
	if c.owner == Net.my_id():
		_acting = c
		_shown_hero = c.uid
		_update_hud()
		_show_root_menu()
		if Net.autoplay:
			_autoplay_turn()
	else:
		var owner_name: String = Net.players.get(c.owner, {}).get("name", "another player")
		_set_waiting("Waiting for %s (%s)..." % [c.name, owner_name])


## [b]on_intent[/b](intent: Dictionary) -> void[br]
## A monster winds up: lights the threatened heroes and queues the defense for mine.[br]
## [b]Inputs:[/b][br]
## - [param intent] (Dictionary): a monster's attack ({"serial", "attacker", "action", "targets",
##   "beats", "force"})[br]
## [b]Outputs:[/b] none.
func on_intent(intent: Dictionary) -> void:
	var attacker := Rules.find(state, intent.attacker)
	var names: Array = intent.targets.map(func(uid): return Rules.find(state, uid).name)
	var mine: Array = intent.targets.filter(func(uid): return Rules.find(state, uid).owner == Net.my_id())
	if _views.has(attacker.uid):
		_views[attacker.uid].windup()
	for uid in intent.targets:
		if _views.has(uid):
			_views[uid].threatened = true
	if mine.is_empty():
		_set_waiting("Waiting for %s to react..." % ", ".join(names))
		return
	for uid in mine:
		_defense_queue.append({"intent": intent, "uid": uid})
	if not _defending:
		_process_defense_queue()


## [b]on_victory[/b](rewards: Dictionary) -> void[br]
## Shows the victory panel with my heroes' loot to collect.[br]
## [b]Inputs:[/b][br]
## - [param rewards] (Dictionary): {hero id: their loot}[br]
## [b]Outputs:[/b] none.
func on_victory(rewards: Dictionary) -> void:
	_set_waiting("")
	_portrait.play("loot")
	var panel := _make_overlay_panel(Vector2(460, 0))
	var box: VBoxContainer = panel.get_child(0)
	box.add_child(Art.label("VICTORY!", 18, Color("f1c40f")))
	# Several local heroes' loot can be taller than the screen: scroll instead of spilling off it.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var blocks := VBoxContainer.new()
	blocks.size_flags_horizontal = SIZE_EXPAND_FILL
	blocks.add_theme_constant_override("separation", 5)
	scroll.add_child(blocks)
	blocks.minimum_size_changed.connect(func():
		scroll.custom_minimum_size.y = minf(blocks.get_combined_minimum_size().y, 296.0))
	var any_mine := false
	for hero_id in rewards:
		var h := Run.hero(hero_id)
		if h.is_empty() or h.owner != Net.my_id():
			continue
		any_mine = true
		blocks.add_child(_reward_block(h, rewards[hero_id]))
	if not any_mine and Net.is_online():
		box.add_child(Art.label("Waiting for the other players to collect their loot...", 9, Color("b0a8e0")))


## [b]on_end[/b](won: bool) -> void[br]
## Shows the run's end: the win (the floor's boss beaten) or the defeat, and the way back to the
## menu.[br]
## [b]Inputs:[/b][br]
## - [param won] (bool): true for a win[br]
## [b]Outputs:[/b] none.
func on_end(won: bool) -> void:
	_set_waiting("")
	for c in _overlay_layer.get_children():
		c.queue_free()
	var panel := _make_overlay_panel(Vector2(320, 0))
	var box: VBoxContainer = panel.get_child(0)
	if won:
		var boss_name: String = Data.MONSTERS[Data.FLOOR_ENCOUNTERS[Run.floor_num].boss[0][0]].name
		box.add_child(Art.label("FLOOR %d CLEARED!" % Run.floor_num, 18, Color("f1c40f")))
		box.add_child(Art.label("The %s is defeated. You win the run!\nFloors 2-4 come in a later milestone." % boss_name, 10))
	else:
		box.add_child(Art.label("DEFEAT", 18, Color("ff6b6b")))
		box.add_child(Art.label("The party has fallen.", 10))
	for line in Run.news:
		box.add_child(Art.label(line, 9, Color("7fd8e8")))
	var b := Button.new()
	b.text = "Main Menu"
	b.pressed.connect(func(): leave_pressed.emit())
	box.add_child(b)
	b.grab_focus()
	if Net.autoplay:
		var hp: Array = state.get("combatants", []).map(func(c): return "%s %d/%d" % [c.name, c.hp, c.max_hp])
		print("AUTOPLAY_FINAL_HP: ", ", ".join(hp))
		for h in Run.heroes:
			print("AUTOPLAY_HERO: %s abilities=%s cantrips=%s bag=%s gear=%s boons=%s curses=%s coins=%d" % [
				h.name, Run.abilities(h), h.cantrips, h.bag.filter(func(i): return i != ""), h.equipment, h.boons, h.curses, h.coins])
		print("AUTOPLAY_RESULT: ", "WIN" if won else "LOSS")
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()


# ================================================================ event playback & animation

## [b]_play_event[/b](e: Dictionary) -> void[br]
## Plays one event: a log line, a pause, an action's wind-up or hit, damage, healing, Mana or
## Stamina changes, guards, misses, revives, falls, statuses, summons and speech.[br]
## [b]Inputs:[/b][br]
## - [param e] (Dictionary): a playback event ({"type", "uid", ...})[br]
## [b]Outputs:[/b] none.
func _play_event(e: Dictionary) -> void:
	var v: UnitView = _views.get(e.get("uid", -1))
	match e.type:
		"log":
			_log_line(e.text)
		"pause":
			await _wait(e.t)
		"act":
			if e.uid == _shown_hero:
				_portrait.play("act")
			await _play_act(e)
		"strike":
			await _play_strike(e)
		"damage":
			if e.uid == _shown_hero:
				_portrait.play("hit")
			Sfx.play("hit_heavy" if e.amount >= 12 else "hit")
			if v:
				v.shown_hp -= e.amount
				v.hit_flash()
				if e.uid == _shown_hero:
					_res_bars.hp.set_values(v.shown_hp, _res_bars.hp.max_value)
				_float(v, "-%d" % e.amount, Color("ff6b6b"))
				_fx.burst(v.center(), Color("ff6b6b"), 6, 50.0, 0.35)
				if e.amount >= 12:
					_shake(3.0)
		"heal":
			if e.uid == _shown_hero:
				_portrait.play("heal")
			if v:
				v.shown_hp += e.amount
				v.show_hp()
				if e.uid == _shown_hero:
					_res_bars.hp.set_values(v.shown_hp, _res_bars.hp.max_value)
				_float(v, "+%d" % e.amount, Color("7ee081"))
				_fx.rise(v.center(), Color("7ee081"), 8)
		"mana":
			if e.uid == _shown_hero and e.amount > 0:
				_portrait.play("mana")
			_float(v, ("+%d {mana}" if e.amount >= 0 else "%d {mana}") % e.amount, Color("7fb2ff"))
		"stamina":
			if e.amount != 0:
				_float(v, ("+%d {sta}" if e.amount > 0 else "%d {sta}") % e.amount, Color("c8e86b"))
		"shield":
			_float(v, "(%d)" % e.amount, Color("7fd8e8"))
			if v:
				_fx.ring(v.center(), Color("7fd8e8"))
		"miss":
			# A missed QTE: the hero fumbles and nothing happens.
			Sfx.play("miss")
			if v:
				v.windup()
			_float(v, "MISS", Color("a0a0b0"))
		"guard":
			Sfx.play(GUARD_SOUNDS.get(e.text, "block"))
			_float(v, e.text, GUARD_COLORS.get(e.text, Color.WHITE))
			if v:
				_fx.ring(v.center(), GUARD_COLORS.get(e.text, Color.WHITE))
		"revive":
			_float(v, "REVIVED", Color("f1c40f"))
			if v:
				v.revive_anim()
				_fx.rise(v.center(), Color("f1c40f"), 12)
		"down":
			Sfx.play("death")
			if v:
				v.die()
		"say":
			# A talking monster's line, beside it (see Rules.monster_say); a new line replaces its last.
			if v:
				if is_instance_valid(_speech.get(e.uid)):
					_speech[e.uid].queue_free()
				var s := SpeechText.new()
				_speech[e.uid] = s
				s.z_index = 3
				_units_layer.add_child(s)
				s.say(e.text, e.get("voice", "goo"), 2.2, 120.0)
				s.position = v.position + Vector2(v.size.x * 0.85, v.size.y * 0.15)
		"status":
			if v:
				_float(v, e.get("name", Data.status_name(e.status)), Color("e0c0ff"))
		"summon":
			var c := Rules.find(state, e.uid)
			if not c.is_empty() and not _views.has(c.uid):
				var nv := _make_view(c)
				nv.refresh(c)
				_layout(false)
				nv.appear()
				_fx.puff(nv.center(), Color("b267d6"))
				await _wait(0.3)


## [b]_play_act[/b](e: Dictionary) -> void[br]
## The start of an action: wind-up for attacks, the whole effect for buffs, heals and debuffs.
## Damaging actions then play one "strike" per hit.[br]
## [b]Inputs:[/b][br]
## - [param e] (Dictionary): a playback event ({"type", "uid", ...})[br]
## [b]Outputs:[/b] none.
func _play_act(e: Dictionary) -> void:
	var actor: UnitView = _views.get(e.uid)
	var fx: String = e.get("fx", "slash")
	var color: Color = FX_COLORS.get(fx, Color.WHITE)
	var targets: Array = e.get("targets", []).map(func(uid): return _views.get(uid)).filter(func(t): return t != null)
	if actor == null:
		return
	if fx in ["magic", "fire", "frost"] or e.get("hits", 0) == 0:
		Sfx.play(CAST_SOUNDS.get(fx, ""), 0.85 if e.get("hits", 0) > 0 else 1.0)  # spells: a lower charge-up
	if e.get("hits", 0) > 0:
		actor.windup()
		if Rules.find(state, e.uid).get("team", "") == "party" and fx in ["magic", "fire", "frost"]:
			actor.cast_glow(color)
		await _wait(0.12)
		return
	var self_cast: bool = targets.size() == 1 and targets[0] == actor
	var friendly: bool = fx in ["heal", "buff", "shield", "mana", "smoke"] or self_cast
	if not friendly and fx != "summon":
		await actor.lunge(actor.face_dir() * 10.0)
	else:
		actor.cast_glow(color)
		await _wait(0.12)
	for t in targets:
		match fx:
			"poison", "debuff":
				_fx.rise(t.center(), color, 10)
			"heal", "buff", "mana":
				_fx.rise(t.center(), color, 12)
			"shield":
				_fx.ring(t.center(), color)
			"smoke":
				_fx.puff(t.center(), color)
	await _wait(0.08)


## [b]_play_strike[/b](e: Dictionary) -> void[br]
## One hit of an attack: a lunge (or shot) per hit, so 1, 2 or 3 hits look different.[br]
## [b]Inputs:[/b][br]
## - [param e] (Dictionary): a playback event ({"type", "uid", ...})[br]
## [b]Outputs:[/b] none.
func _play_strike(e: Dictionary) -> void:
	var actor: UnitView = _views.get(e.uid)
	var fx: String = e.get("fx", "slash")
	var color: Color = FX_COLORS.get(fx, Color.WHITE)
	var targets: Array = e.get("targets", []).map(func(uid): return _views.get(uid)).filter(func(t): return t != null)
	if actor == null:
		return
	var melee: bool = fx in ["slash", "smash"]
	var heavy: bool = e.get("heavy", false)
	Sfx.play(STRIKE_SOUNDS.get(fx, "slash"), 0.75 if heavy else 1.0)
	await actor.lunge(actor.face_dir() * ((34.0 if heavy else 24.0) if melee else 8.0), heavy)
	if fx in PROJECTILE_FX:
		for t in targets:
			_fx.projectile(actor.center(), t.center(), color, 0.16, fx)
		await _wait(0.16)
	for t in targets:
		match fx:
			"slash":
				_fx.slash(t.center(), e.get("hit", 0))
			"smash":
				_fx.burst(t.center() + Vector2(0, 14), Color("c9b48a"), 14, 70.0, 0.45)
			"fire":
				_fx.burst(t.center(), Color("ff9a3c"), 16, 80.0, 0.5)
				_fx.burst(t.center(), Color("f1c40f"), 8, 50.0, 0.4)
			"frost":
				_fx.burst(t.center(), Color("8fe3ff"), 12, 70.0, 0.45)
			_:
				_fx.burst(t.center(), color, 8, 60.0, 0.35)
	if heavy or fx == "smash":
		_shake(4.0 if heavy else 2.5)


## [b]_shake[/b](amount: float) -> void[br]
## Shakes the battlefield.[br]
## [b]Inputs:[/b][br]
## - [param amount] (float): how far, in pixels[br]
## [b]Outputs:[/b] none.
func _shake(amount: float) -> void:
	var tw := _field.create_tween()
	for i in 5:
		tw.tween_property(_field, "position", Vector2(randf_range(-amount, amount), randf_range(-amount, amount)), 0.03)
	tw.tween_property(_field, "position", Vector2.ZERO, 0.04)


# ================================================================ action menu

## [b]_set_title[/b](text: String) -> void[br]
## The prompt over the buttons ("Click a target", the defense alert...); hidden while empty.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the line[br]
## [b]Outputs:[/b] none.
func _set_title(text: String) -> void:
	_menu_title.text = text
	_menu_title.visible = text != ""


## [b]_set_waiting[/b](text: String) -> void[br]
## Clears the menu and shows a waiting line instead.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the line ("" for none)[br]
## [b]Outputs:[/b] none.
func _set_waiting(text: String) -> void:
	_clear_menu()
	_fit_menu()  # all eight slots empty
	_set_title(text)
	_menu_title.add_theme_color_override("font_color", Color("f1c40f"))


## [b]_clear_menu[/b]() -> void[br]
## Empties the menu and turns off every unit's targeting light.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _clear_menu() -> void:
	if _menu_timer.get_parent():
		_menu_timer.get_parent().remove_child(_menu_timer)  # it may sit on the Defend! button
	for box in [_menu_grid, _back_bar]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_menu_grid.columns = MENU_COLS
	_back_bar.visible = true
	_menu_back = Callable()
	_menu_timer.visible = false
	for v in _views.values():
		v.targetable = false
		v.lit = false


## [b]_add_button[/b](text: String, cb: Callable, disabled: bool, brief: String, icon_id: String,
## icon_tex: Texture2D, detail: String) -> Button[br]
## A menu button with an icon and hover help. brief: one short line shown on hover; detail: the full
## card (RichTip markup) while Shift is held. Both sit just above the button (see ShiftTip), never
## over it.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the label[br]
## - [param cb] (Callable): what pressing it does[br]
## - [param disabled] (bool) (optional, default false): whether it's greyed out[br]
## - [param brief] (String) (optional, default ""): the one-line help[br]
## - [param icon_id] (String) (optional, default ""): the icon's sprite id ("" for none)[br]
## - [param icon_tex] (Texture2D) (optional, default null): an icon texture instead[br]
## - [param detail] (String) (optional, default ""): the full card ("" for none)[br]
## [b]Outputs:[/b] Button: the button
func _add_button(text: String, cb: Callable, disabled := false, brief := "", icon_id := "", icon_tex: Texture2D = null,
		detail := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(BUTTON_W, BUTTON_H)  # _fit_menu() lays the grid out and keeps captions whole
	b.add_theme_font_size_override("font_size", BUTTON_FONT)
	if icon_tex:
		b.icon = icon_tex
	elif icon_id != "":
		b.icon = Art.sprite(icon_id)
	b.expand_icon = true  # pixel icons scale up to BUTTON_ICON
	b.add_theme_constant_override("icon_max_width", BUTTON_ICON)
	ShiftTip.attach(b, brief, detail)
	b.pressed.connect(cb)
	_menu_grid.add_child(b)
	return b


## [b]_fit_menu[/b]() -> void[br]
## Lays the menu out as its 4 rows of 2: the buttons in order and the slots left over as greyed-out
## empty boxes; the back button (if any) goes in the bar under the grid, which is empty otherwise.
## Every captioned button gets the same width and font, shrunk only if a caption wouldn't fit
## otherwise (see Art.fit_buttons).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _fit_menu() -> void:
	var buttons: Array = _menu_grid.get_children().filter(func(b): return not b.is_queued_for_deletion())
	var back: Array = buttons.filter(func(b): return b.has_meta("back"))
	buttons = buttons.filter(func(b): return not b.has_meta("back"))
	for b in _menu_grid.get_children():
		_menu_grid.remove_child(b)
	for i in maxi(MENU_COLS * MENU_ROWS, buttons.size()):
		_menu_grid.add_child(buttons.pop_front() if not buttons.is_empty() else _empty_slot())
	Art.fit_buttons(_menu_grid.get_children(), BUTTON_W, true)
	for c in _back_bar.get_children():
		_back_bar.remove_child(c)
		c.queue_free()
	var bar: Control = back[0] if not back.is_empty() else _empty_slot()
	bar.custom_minimum_size = _back_bar.size
	bar.size = _back_bar.size
	_back_bar.add_child(bar)


## [b]_empty_slot[/b]() -> Control[br]
## A slot of the menu with nothing in it: a greyed-out empty box.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Control: the box
func _empty_slot() -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(BUTTON_W, BUTTON_H)
	p.add_theme_stylebox_override("panel", Art.box(Color("17142a"), Color("2a2645"), 1, 0))
	p.mouse_filter = MOUSE_FILTER_IGNORE
	return p


## [b]_add_back_button[/b](cb: Callable) -> Button[br]
## An icon-only back arrow, in the bar under the buttons (Esc does the same).[br]
## [b]Inputs:[/b][br]
## - [param cb] (Callable): what going back does[br]
## [b]Outputs:[/b] Button: the button
func _add_back_button(cb: Callable) -> Button:
	var b := _add_button("", cb, false, "Back (Esc)", "hud_back")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 14)
	b.set_meta("back", true)
	_menu_back = cb
	return b



## [b]_add_badge[/b](b: Button, icon_id: String, amount: int) -> void[br]
## A cost on the right of a button: a blue (Mana) or green (Stamina) bauble, and the number.[br]
## [b]Inputs:[/b][br]
## - [param b] (Button): the button[br]
## - [param icon_id] (String): the cost's bauble (i_mana or i_stamina)[br]
## - [param amount] (int): the cost[br]
## [b]Outputs:[/b] none.
func _add_badge(b: Button, icon_id: String, amount: int) -> void:
	var col: Color = {"i_stamina": Color("c8e86b")}.get(icon_id, Color("a8ccff"))
	# The bauble is as tall as the cost's digits, and the digits are the size of the action's name.
	var badge := Art.icon_label(icon_id, str(amount), BUTTON_FONT, col)
	var bauble: TextureRect = badge.get_child(0)
	bauble.custom_minimum_size = Vector2(COST_ICON, COST_ICON)
	bauble.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bauble.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bauble.size_flags_vertical = SIZE_SHRINK_CENTER
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.alignment = BoxContainer.ALIGNMENT_END
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.anchor_bottom = 1.0
	badge.offset_left = -30
	badge.offset_right = -5
	b.add_child(badge)
	b.set_meta("badge_w", 28.0)


## [b]_focus_first[/b]() -> void[br]
## Gives keyboard focus to the first usable button in the menu.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _focus_first() -> void:
	for c in _menu_grid.get_children():
		if c is Button and not c.disabled and not c.is_queued_for_deletion():
			c.grab_focus.call_deferred()
			return


## [b]_menu_header[/b]() -> void[br]
## The menu's title line (empty: the menu showing up says it's your turn).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _menu_header() -> void:
	# No "Your turn": the menu showing up says so. The name is under the corner portrait.
	_set_title("")



## [b]_show_root_menu[/b]() -> void[br]
## The top menu: Abilities, Cantrips, Items, plus Revive when an ally is down, or Wait when nothing
## can be used.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _show_root_menu() -> void:
	_clear_menu()
	_menu_header()
	var c := _acting
	_add_button("Abilities", _show_list.bind("ability"), false, "Your attacks and tricks.", "i_ability", null, "\n".join([
		"Abilities", "Physical abilities cost {sta}", "Magical abilities cost {mana}", "Some abilities are free"]))
	# No counts here (and never greyed out): open the list to see what you have left.
	_add_button("Cantrips", _show_list.bind("cantrip"), false, "Free tricks, once per fight. Your turn goes on.", "i_cantrip", null, "\n".join([
		"Cantrips", "Free... usually", "Usable once per Combat", "Doesn't end your turn"]))
	_add_button("Items", _show_list.bind("item"), false, "Free, single use. Your turn goes on.", "i_item", null, "\n".join([
		"Items", "Single use consumables and strange items", "Doesn't end your turn"]))
	# Out of everything (no affordable ability, cantrip or item): the only way on is to wait.
	if not (c.abilities + c.cantrips + c.items).any(func(id): return Rules.can_use(c, id)):
		_add_button("Wait", _do_wait, false, "Skip your turn.", "i_rest", null, "\n".join([
			"Wait", "~Nothing else can be used right now.", "Your {sta} and {mana} refill at the start of the next fight."]))
	# Revive only matters with allies (co-op): a lone hero never sees it.
	if Rules.team(state, "party", false).size() > 1:
		var downed := Rules.valid_targets(state, c, "downed_ally")
		_add_button("Revive", _show_revive, downed.is_empty(), "Bring a fallen ally back.", "i_revive", null, "\n".join([
			"Revive\tAction", "~Once per ally per fight", "On Success: they get up with 1 {hp}.", "QTE: button mash"]))
	_fit_menu()
	_focus_first()


## [b]_show_list[/b](kind: String) -> void[br]
## A list of the hero's abilities, cantrips or items, each with its cost and hover help.[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): "ability", "cantrip" or "item"[br]
## [b]Outputs:[/b] none.
func _show_list(kind: String) -> void:
	_clear_menu()
	_menu_header()
	var c := _acting
	var ids: Array = {"ability": c.abilities, "cantrip": c.cantrips, "item": c.items}[kind]
	var seen := {}
	for id in ids:
		if seen.has(id):
			continue
		seen[id] = true
		var a := Data.action(id)
		var label: String = a.name
		if kind == "item" and ids.count(id) > 1:
			label += " x%d" % ids.count(id)
		if kind == "cantrip" and c.cantrips_used.has(id):
			label += " (used)"
		# Hover: what it does on a hit (or why it can't be used now); Shift: the full card.
		var brief := Rules.outcome_text(id, c, 1, true)
		if kind == "cantrip" and c.cantrips_used.has(id):
			brief = "Already used this fight."
		elif a.cost > c.get(Data.cost_res(a), 0):
			brief = "Not enough %s." % ("{sta}" if Data.cost_res(a) == "stamina" else "{mana}")
		var b := _add_button(label, _choose_action.bind(id), not Rules.can_use(c, id), brief, "", Art.action_icon(id),
			Rules.action_tooltip(id, c))
		# Icon, name on the left, cost badge on the right (the name is the cost's size).
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if a.cost > 0:
			_add_badge(b, "i_stamina" if Data.cost_res(a) == "stamina" else "i_mana", a.cost)
	_add_back_button(_show_root_menu)
	_fit_menu()
	if ids.is_empty():
		_set_title({"ability": "You have no abilities.", "cantrip": "You hold no cantrips.", "item": "Your bag has no items."}[kind])
	_focus_first()


## [b]_choose_action[/b](id: String) -> void[br]
## An action was picked: choose a poison, choose a target, or use it right away.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## [b]Outputs:[/b] none.
func _choose_action(id: String) -> void:
	var a := Data.action(id)
	if a.has("coat"):
		_show_coats(id)
	elif a.target in ["enemy", "ally"]:
		_show_targets(Rules.valid_targets(state, _acting, a.target), _commit_action.bind(id), _show_list.bind(a.kind))
	else:
		_commit_action(-1, id)


## [b]_show_coats[/b](id: String) -> void[br]
## Apply Poison: pick which poison to coat the weapon with.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id (Apply Poison)[br]
## [b]Outputs:[/b] none.
func _show_coats(id: String) -> void:
	_clear_menu()
	_set_title("Choose a poison")
	var a := Data.action(id)
	for poison in a.coat:
		var st: Dictionary = Data.STATUSES[poison]
		_add_button(st.coat, _commit_action.bind(-1, id, poison), false, COAT_BRIEFS.get(poison, ""), "s_" + poison, null,
			"%s\tPoison\n%s\n~Melee hits add a stack; Poison Blade adds 2." % [st.coat, COAT_BRIEFS.get(poison, "")])
	_add_back_button(_show_list.bind("ability"))
	_fit_menu()
	_focus_first()


## [b]_show_revive[/b]() -> void[br]
## Pick a fallen ally to revive.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _show_revive() -> void:
	_show_targets(Rules.valid_targets(state, _acting, "downed_ally"), _commit_revive, _show_root_menu)


## [b]_show_targets[/b](uids: Array, on_pick: Callable, on_back: Callable) -> void[br]
## Lights the targets to click (no buttons); the back arrow or Esc cancels.[br]
## [b]Inputs:[/b][br]
## - [param uids] (Array): who can be picked[br]
## - [param on_pick] (Callable): called with the uid picked[br]
## - [param on_back] (Callable): what going back does[br]
## [b]Outputs:[/b] none.
func _show_targets(uids: Array, on_pick: Callable, on_back: Callable) -> void:
	# No buttons: click a highlighted monster or hero (the back arrow or Esc cancels).
	_clear_menu()
	_set_title("Click a target")
	for uid in uids:
		_views[uid].targetable = true
	_add_back_button(on_back)
	_fit_menu()
	_pending_target_pick = on_pick
	_focus_first()


## [b]_on_unit_clicked[/b](uid: int) -> void[br]
## A unit was clicked: picks it if it's a lit target.[br]
## [b]Inputs:[/b][br]
## - [param uid] (int): the clicked combatant's id[br]
## [b]Outputs:[/b] none.
func _on_unit_clicked(uid: int) -> void:
	var v: UnitView = _views.get(uid)
	if v and v.targetable and _pending_target_pick.is_valid():
		_pending_target_pick.call(uid)


## [b]_commit_action[/b](target: int, id: String, variant: String) -> void[br]
## Uses the action: the hero takes their pose, plays its QTE (abilities only) and the result goes to
## the host.[br]
## [b]Inputs:[/b][br]
## - [param target] (int): the target's id (-1 for none)[br]
## - [param id] (String): the action id[br]
## - [param variant] (String) (optional, default ""): the chosen poison (Apply Poison)[br]
## [b]Outputs:[/b] none.
func _commit_action(target: int, id: String, variant := "") -> void:
	var a := Data.action(id)
	var actor := _acting
	_pending_target_pick = Callable()
	_set_waiting("%s: %s!" % [actor.name, a.name])
	var v: UnitView = _views.get(actor.uid)
	if v:
		v.set_pose(_pose_for(a), Art.action_icon(id) if a.kind == "item" else null, FX_COLORS.get(a.get("fx", ""), Color.WHITE))
	var q := 1  # cantrips and items have no QTE: a short pose, then they land
	if Rules.has_qte(a):
		# The target stays lit over the darkened screen (every foe or ally for spreads).
		var lit: Array = [target]
		if a.target in ["all_enemies", "all_allies"]:
			lit = Rules.team(state, "enemy" if a.target == "all_enemies" else "party").map(func(t): return t.uid)
		q = await _run_qte(a.qte, a.get("qte_speed", 1.0), "%s - %s" % [actor.name, a.name], actor.uid, lit)
	else:
		await _wait(0.5)
	if is_instance_valid(v):
		v.clear_pose()
	action_chosen.emit({"uid": actor.uid, "action": "use", "use": id, "target": target, "quality": q, "variant": variant})


## [b]_pose_for[/b](a: Dictionary) -> String[br]
## How a hero stands while playing an ability's QTE.[br]
## [b]Inputs:[/b][br]
## - [param a] (Dictionary): the action[br]
## [b]Outputs:[/b] String: the pose (ready, cast, item, cantrip)
func _pose_for(a: Dictionary) -> String:
	match a.kind:
		"item": return "item"
		"cantrip": return "cantrip"
	return "cast" if a.get("stat", "") == "int" or a.get("fx", "") in ["magic", "fire", "frost"] else "ready"


## [b]_commit_revive[/b](target: int) -> void[br]
## Revives a fallen ally: a mash QTE, then the result goes to the host.[br]
## [b]Inputs:[/b][br]
## - [param target] (int): the fallen ally's id[br]
## [b]Outputs:[/b] none.
func _commit_revive(target: int) -> void:
	var actor := _acting
	_pending_target_pick = Callable()
	_set_waiting("%s attempts a revive!" % actor.name)
	var v: UnitView = _views.get(actor.uid)
	if v:
		v.set_pose("cantrip", null, Color("f1c40f"))
	var q := await _run_qte("mash", 1.0, "%s - Revive %s" % [actor.name, Rules.find(state, target).name], actor.uid, [target])
	if is_instance_valid(v):
		v.clear_pose()
	action_chosen.emit({"uid": actor.uid, "action": "revive", "target": target, "quality": q})


## [b]_do_wait[/b]() -> void[br]
## Skips the turn.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _do_wait() -> void:
	var actor := _acting
	_set_waiting("%s waits." % actor.name)
	action_chosen.emit({"uid": actor.uid, "action": "wait", "quality": 1})


## [b]_unhandled_input[/b](event: InputEvent) -> void[br]
## I opens the Bag; Esc goes back to the top menu.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] none.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		_open_inventory()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not _acting.is_empty() and _menu_back.is_valid():
		_pending_target_pick = Callable()
		_show_root_menu()
		get_viewport().set_input_as_handled()


## [b]_autoplay_turn[/b]() -> void[br]
## Autoplay tests: revives a fallen ally most of the time, otherwise uses something random (or
## waits).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _autoplay_turn() -> void:
	await get_tree().create_timer(0.3).timeout
	var c := _acting
	if c.is_empty():
		return
	var downed := Rules.valid_targets(state, c, "downed_ally")
	if not downed.is_empty() and randf() < 0.7:
		_commit_revive(downed[0])
		return
	var options: Array = (c.abilities + c.cantrips + c.items).filter(func(id): return Rules.can_use(c, id))
	if options.is_empty():
		_do_wait()
		return
	var id: String = options.pick_random()
	var a := Data.action(id)
	var target := -1
	if a.target in ["enemy", "ally"]:
		target = Rules.valid_targets(state, c, a.target).pick_random()
	_commit_action(target, id, a.coat.pick_random() if a.has("coat") else "")


# ================================================================ defense

## [b]_process_defense_queue[/b]() -> void[br]
## Plays my heroes' queued defenses one after another.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _process_defense_queue() -> void:
	_defending = true
	while not _defense_queue.is_empty():
		var entry: Dictionary = _defense_queue.pop_front()
		await _defend(entry.intent, entry.uid)
		if not is_inside_tree():
			return
	_defending = false


## [b]_defend[/b](intent: Dictionary, uid: int) -> void[br]
## Plays one hero's defense: the Defend! prompt, then the attack's minigame (the attacker and the
## hero move on its beats). Any parried hit opens a counter-attack: the same minigame again (see
## _counter). Then the grades and the counter's result go to the host.[br]
## [b]Inputs:[/b][br]
## - [param intent] (Dictionary): a monster's attack ({"serial", "attacker", "action", "targets",
##   "beats", "force"})[br]
## - [param uid] (int): the defending hero's id[br]
## [b]Outputs:[/b] none.
func _defend(intent: Dictionary, uid: int) -> void:
	var target := Rules.find(state, uid)
	var attacker := Rules.find(state, intent.attacker)
	var action: Dictionary = intent.action
	var force: String = intent.get("force", "normal")
	var kind := Rules.defense_qte(action)
	_clear_menu()
	_set_title("!! %s uses %s! (%s)" % [attacker.name, action.name, DEFENSE_KINDS[kind]])
	_menu_title.add_theme_color_override("font_color", Color("ff8a80"))
	await _defend_prompt(target)
	if not is_inside_tree():
		return
	_clear_menu()
	_set_waiting("%s defends!" % target.name)
	var hero_v: UnitView = _views.get(uid)
	var foe_v: UnitView = _views.get(attacker.uid)
	if hero_v:
		hero_v.set_pose("defend")
	var caption := "%s - defend against %s!" % [target.name, action.name]
	var grades: Array = []
	if kind == "rhythm":
		# One note per hit: the attacker swings on every beat and the hero reacts to every grade.
		var q: Control = RhythmQTE.new()
		q.parry = true
		q.configure(intent.beats, force, Rules.stat(target, "def"))
		q.setup(action.get("speed", 1.0) * Run.qte_speed(uid), caption)
		q.beat.connect(func(_i):
			if is_instance_valid(foe_v):
				foe_v.lunge(foe_v.face_dir() * (30.0 if force == "heavy" else 18.0), force == "heavy"))
		q.judged.connect(func(_i, grade):
			if is_instance_valid(hero_v):
				hero_v.react(mini(grade, 2)))
		_stage_qte(q, [uid, attacker.uid])
		await q.finished
		grades = q.results
		q.queue_free()
	else:
		var q: Control = QTE_SCRIPTS[kind].new()
		q.parry = true
		q.hint_override = DEFENSE_HINTS[kind]
		if kind == "direction":
			q.rounds = 1
		q.setup(Rules.defense_speed(action, Rules.stat(target, "def")) * Run.qte_speed(uid), caption)
		_stage_qte(q, [uid, attacker.uid])
		var grade: int = await q.finished
		q.queue_free()
		# One graded blow: the attacker swings as the minigame ends, the hero takes it.
		if is_instance_valid(foe_v):
			foe_v.lunge(foe_v.face_dir() * (30.0 if force == "heavy" else 18.0), force == "heavy")
		if is_instance_valid(hero_v):
			hero_v.react(mini(grade, 2))
		for i in intent.beats.size():
			grades.append(grade)
	if not is_inside_tree():
		return
	# Parried: strike back with the same minigame (once, for every hit parried).
	var counter := 0
	if grades.has(QTE.PARRY):
		counter = await _counter(kind, target, attacker, action, force)
		if not is_inside_tree():
			return
	if is_instance_valid(hero_v):
		hero_v.clear_pose()
	_menu_title.add_theme_color_override("font_color", Color("f1c40f"))
	defense_chosen.emit({"serial": intent.serial, "uid": uid, "grades": grades, "counter": counter})
	_set_waiting("Bracing...")


## [b]_counter[/b](kind: String, target: Dictionary, attacker: Dictionary, action: Dictionary, force:
## String) -> int[br]
## A parry's counter-attack: the defense's own minigame again (a single beat for the rhythm), the hero
## lunging at the attacker as it lands. Its grade decides how much of the parried damage goes back
## (Data.COUNTER_MULT).[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): the defense's minigame (rhythm, timing, mash, direction, sequence)[br]
## - [param target] (Dictionary): the hero who parried[br]
## - [param attacker] (Dictionary): the monster they parried[br]
## - [param action] (Dictionary): the monster's attack[br]
## - [param force] (String): the attack's force (light, normal, heavy)[br]
## [b]Outputs:[/b] int: the counter's result: 0 Miss, 1 Good, 2 Perfect
func _counter(kind: String, target: Dictionary, attacker: Dictionary, action: Dictionary, force: String) -> int:
	_set_title("PARRY! %s counter-attacks %s!" % [target.name, attacker.name])
	_menu_title.add_theme_color_override("font_color", QTE.PARRY_COLOR)
	await _wait(0.5)
	if not is_inside_tree():
		return 0
	var caption := "%s - counter-attack!" % target.name
	var q: Control
	if kind == "rhythm":
		q = RhythmQTE.new()
		q.configure([0.6], force, Rules.stat(target, "def"))
		q.setup(action.get("speed", 1.0) * Run.qte_speed(target.uid), caption)
	else:
		q = QTE_SCRIPTS[kind].new()
		if kind == "direction":
			q.rounds = 1
		q.setup(Rules.defense_speed(action, Rules.stat(target, "def")) * Run.qte_speed(target.uid), caption)
	q.hint_override = "Strike back! The better you do, the more of the blow goes back."
	_stage_qte(q, [target.uid, attacker.uid])
	var grade: int = mini(await q.finished, 2)
	q.queue_free()
	var hero_v: UnitView = _views.get(target.uid)
	if grade > 0 and is_instance_valid(hero_v):
		hero_v.lunge(hero_v.face_dir() * 24.0)
	return grade


## [b]_defend_prompt[/b](target: Dictionary) -> void[br]
## The big Defend! button, so an attack's minigame never pops up unannounced: it starts when the
## player clicks it or presses Space, or on its own when the countdown (Data.DEFENSE_COUNTDOWN, the
## bar above it) runs out.[br]
## [b]Inputs:[/b][br]
## - [param target] (Dictionary): the defending hero[br]
## [b]Outputs:[/b] none.
func _defend_prompt(target: Dictionary) -> void:
	# One big button over the whole button widget (back bar included), its countdown along its bottom.
	_menu_grid.columns = 1
	_back_bar.visible = false
	var b := Button.new()
	b.text = "DEFEND!"
	b.icon = Art.sprite("i_def")
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 22)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color("f1c40f"))
	b.custom_minimum_size = BUTTONS_RECT.size
	ShiftTip.attach(b, "%s braces: click or press Space to start." % target.name, "")
	_menu_grid.add_child(b)
	if _menu_timer.get_parent():
		_menu_timer.get_parent().remove_child(_menu_timer)
	_menu_timer.position = Vector2(8, BUTTONS_RECT.size.y - 10)
	_menu_timer.size = Vector2(BUTTONS_RECT.size.x - 16, 4)
	b.add_child(_menu_timer)
	_menu_timer.max_value = Data.DEFENSE_COUNTDOWN
	_menu_timer.value = Data.DEFENSE_COUNTDOWN
	_menu_timer.visible = true
	b.grab_focus.call_deferred()  # Space (ui_accept) presses it
	var countdown := _DefendCountdown.new()
	countdown.bar = _menu_timer
	countdown.button = b
	add_child(countdown)
	b.pressed.connect(countdown.go)
	if Net.autoplay:
		get_tree().create_timer(0.4).timeout.connect(countdown.go)
	await countdown.started
	countdown.queue_free()


## [b]_DefendCountdown[/b]: Counts the Defend! button down, then starts the defense on its own.
##
## [b]Relationships:[/b] extends Node; made by the Defend! prompt; its started signal begins the
## defense.[br]
## [b]Functions:[/b] _process, go.
class _DefendCountdown extends Node:
	signal started
	var bar: ProgressBar
	var button: Button
	var _left := Data.DEFENSE_COUNTDOWN
	var _done := false

	## [b]_process[/b](delta: float) -> void[br]
	## Counts down on the bar and the button, and starts the defense at zero.[br]
	## [b]Inputs:[/b][br]
	## - [param delta] (float): seconds since the last frame[br]
	## [b]Outputs:[/b] none.
	func _process(delta: float) -> void:
		if _done:
			return
		_left -= delta
		if is_instance_valid(bar):
			bar.value = _left
		if is_instance_valid(button):
			button.text = "DEFEND!  %d" % ceili(maxf(_left, 0.0))
		if _left <= 0.0:
			go()

	## [b]go[/b]() -> void[br]
	## Starts the defense (once).[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func go() -> void:
		if _done:
			return
		_done = true
		started.emit()


# ================================================================ rewards

## [b]_reward_block[/b](h: Dictionary, r: Dictionary) -> Control[br]
## One hero's loot: coins and items found, the elite's gear choice, a cantrip to learn (forgetting
## one when full), the boss's evolution; the forward arrow collects it.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param r] (Dictionary): their rewards[br]
## [b]Outputs:[/b] Control: the block
func _reward_block(h: Dictionary, r: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var choice := {"hero": h.id, "gear": "", "cantrip": "skip", "replace": "", "evolve": ""}
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(Art.label(h.name, 10, Color("f1c40f")))
	head.add_child(Art.coin_row(r.coins, 9))
	for item in r.items:
		var gear := Data.is_gear(item)
		var rarity: String = Data.ITEM_RARITY.get(item, "uncommon" if gear else "common")
		var name: String = Data.EQUIPMENT[item].name if gear else Data.action(item).name
		var found := Art.icon_label("i_item", name, 9, Art.RARITY_COLORS[rarity])
		found.get_child(0).texture = Art.item_icon(item)
		found.mouse_filter = MOUSE_FILTER_STOP
		RichTip.attach(found, Rules.gear_tooltip(item) if gear else Rules.action_tooltip(item, Run.stats(h)))
		head.add_child(found)
	if r.items.is_empty():
		head.add_child(Art.label("No item dropped.", 8, Color("8a80c0")))
	box.add_child(head)
	# The forward arrow collects the loot: on the victory panel, at the bottom-right of this block.
	var done := NextArrow.new()
	done.home = Rect2(Vector2.ZERO, NextArrow.SIZE)
	var holder := Control.new()  # the arrow nudges within this when hovered
	holder.custom_minimum_size = NextArrow.SIZE
	holder.add_child(done)
	var needs := []  # choices that must be made before moving on
	if not r.gear.is_empty():
		box.add_child(Art.label("Gear drop - pick one (or skip):", 8, Color("b0a8e0")))
		box.add_child(_choice_row(r.gear.map(func(id): return {"id": id, "text": Data.EQUIPMENT[id].name,
			"icon": Art.item_icon(id), "tip": Rules.gear_tooltip(id)}), func(id): choice.gear = id, true, Vector2(80, 46)))
	if r.cantrip != "":
		var a := Data.action(r.cantrip)
		var full: bool = h.cantrips.size() >= Data.MAX_CANTRIPS
		var opts: Array = []
		var stats := Run.stats(h)
		if full:
			box.add_child(Art.label("Cantrip found: %s. You hold %d already - forget one to learn it, or skip:" % [a.name, Data.MAX_CANTRIPS], 8, Color("7fd8e8")))
			for old in h.cantrips:
				opts.append({"id": old, "text": "Forget %s" % Data.action(old).name, "icon": Art.action_icon(old),
					"tip": Rules.action_tooltip(old, stats)})
		else:
			box.add_child(Art.label("Cantrip found: %s" % a.name, 8, Color("7fd8e8")))
			opts.append({"id": "", "text": "Learn %s" % a.name, "icon": Art.action_icon(r.cantrip),
				"tip": Rules.action_tooltip(r.cantrip, stats)})
		var row := _choice_row(opts, func(id):
			choice.cantrip = "take"
			choice.replace = id, true, Vector2(80, 46))
		RichTip.attach(row, Rules.action_tooltip(r.cantrip, stats))
		box.add_child(row)
	if not r.evolve.is_empty():
		var from := Data.action(r.evolve.ability)
		box.add_child(Art.label("Evolve %s into:" % from.name, 9, Color("d08cff")))
		var user := Run.stats(h)
		user.max_hp = user.hp
		box.add_child(_choice_row(r.evolve.options.map(func(id): return {"id": id, "text": Data.action(id).name,
			"icon": Art.action_icon(id), "tip": Rules.action_tooltip(id, user)}),
			func(id):
				choice.evolve = id
				done.set_enabled(true), false, Vector2(96, 46)))
		needs.append("evolve")
	var footer := HBoxContainer.new()
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	footer.add_child(gap)
	footer.add_child(holder)
	box.add_child(footer)
	done.set_enabled(needs.is_empty())
	done.pressed.connect(func():
		done.set_enabled(false)
		done.set_waiting(Net.is_online())
		for c in box.get_children():
			_disable_all(c)
		reward_chosen.emit(choice))
	if Net.autoplay:
		_auto_reward.call_deferred(h, r, choice, done)
	return box


## [b]_auto_reward[/b](h: Dictionary, r: Dictionary, choice: Dictionary, done: BaseButton) ->
## void[br]
## Autoplay tests: makes the loot choices at random and collects.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## - [param r] (Dictionary): their rewards[br]
## - [param choice] (Dictionary): the choices to fill in[br]
## - [param done] (BaseButton): the button that collects[br]
## [b]Outputs:[/b] none.
func _auto_reward(h: Dictionary, r: Dictionary, choice: Dictionary, done: BaseButton) -> void:
	await get_tree().create_timer(float(Net.args.get("auto_delay", 0.4))).timeout
	if not is_instance_valid(done):
		return
	if not r.gear.is_empty():
		choice.gear = r.gear.pick_random()
	if r.cantrip != "":
		choice.cantrip = "take"
		choice.replace = h.cantrips.pick_random() if h.cantrips.size() >= Data.MAX_CANTRIPS else ""
	if not r.evolve.is_empty():
		choice.evolve = r.evolve.options.pick_random()
	done.disabled = false
	done.pressed.emit()


## [b]_disable_all[/b](n: Node) -> void[br]
## Disables every button under a node.[br]
## [b]Inputs:[/b][br]
## - [param n] (Node): the node[br]
## [b]Outputs:[/b] none.
func _disable_all(n: Node) -> void:
	if n is Button:
		n.disabled = true
	for c in n.get_children():
		_disable_all(c)


## [b]_choice_row[/b](opts: Array, on_pick: Callable, skippable: bool, min_size: Vector2) ->
## HBoxContainer[br]
## A row of toggle buttons; on_pick(id) runs when one is chosen. skippable adds a "Skip" button.[br]
## [b]Inputs:[/b][br]
## - [param opts] (Array): the choices ({"id", "text", "icon", "tip"})[br]
## - [param on_pick] (Callable): called with the picked id[br]
## - [param skippable] (bool): whether there's a Skip button[br]
## - [param min_size] (Vector2) (optional, default Vector2(140, 30)): each button's size[br]
## [b]Outputs:[/b] HBoxContainer: the row
func _choice_row(opts: Array, on_pick: Callable, skippable: bool, min_size := Vector2(140, 30)) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var group := ButtonGroup.new()
	for o in opts:
		var b: Button
		if o.has("icon"):
			b = RichTip.tile(o.icon, o.text, o.get("tip", ""), min_size)
		else:
			b = Button.new()
			b.text = o.text
			b.custom_minimum_size = min_size
			b.add_theme_font_size_override("font_size", 8)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD
			if o.has("tip"):
				RichTip.attach(b, o.tip)
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(func(): on_pick.call(o.id))
		row.add_child(b)
	if skippable:
		var s := Button.new()
		s.text = "Skip"
		s.toggle_mode = true
		s.button_group = group
		s.button_pressed = true
		s.add_theme_font_size_override("font_size", 8)
		row.add_child(s)
	Art.fit_buttons.call_deferred(row.get_children())  # one size for the whole row, nothing cut
	return row


# ================================================================ helpers

## [b]_run_qte[/b](kind: String, spd: float, caption: String, hero_uid: int, lit: Array) -> int[br]
## The hero's own action QTE (ability, Revive). hero_uid: whose DEX and boons/curses (Lucky Star,
## Jinxed) change the QTE speed. lit: the units that stay bright over the darkened screen (the hero
## and their target).[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): which QTE[br]
## - [param spd] (float): its speed[br]
## - [param caption] (String): the text above it[br]
## - [param hero_uid] (int): the hero playing it[br]
## - [param lit] (Array) (optional, default []): units that stay lit over the dark backdrop[br]
## [b]Outputs:[/b] int: the result: 0 Miss, 1 Good, 2 Perfect
func _run_qte(kind: String, spd: float, caption: String, hero_uid: int, lit: Array = []) -> int:
	var q: Control = QTE_SCRIPTS.get(kind, QTE_SCRIPTS.timing).new()
	q.setup(spd * Run.qte_speed(hero_uid) * Run.dex_qte_speed(hero_uid), caption)
	_stage_qte(q, [hero_uid] + lit)
	var quality: int = await q.finished
	q.queue_free()
	return quality


## [b]_stage_qte[/b](q: Control, lit: Array) -> void[br]
## Shows a QTE big and centered over a darkened screen; the units in `lit` (and the effects layer)
## are raised over the dark backdrop so their animations stay visible, until the QTE goes away.[br]
## [b]Inputs:[/b][br]
## - [param q] (Control): the QTE[br]
## - [param lit] (Array): the units that stay lit[br]
## [b]Outputs:[/b] none.
func _stage_qte(q: Control, lit: Array) -> void:
	QTE.stage(q, _overlay_layer)
	var raised: Array = []
	for uid in lit:
		var v: UnitView = _views.get(uid)
		if v and not raised.has(v):
			raised.append(v)
	raised.append(_fx)
	var before: Array = raised.map(func(n): return n.z_index)
	for n in raised:
		n.z_index = _overlay_layer.z_index + 1  # over the backdrop, under the QTE box
	q.tree_exiting.connect(func():
		for i in raised.size():
			if is_instance_valid(raised[i]):
				raised[i].z_index = before[i])


## [b]_make_overlay_panel[/b](min_size: Vector2, y: float) -> PanelContainer[br]
## A panel over the fight, centred (victory, the end).[br]
## [b]Inputs:[/b][br]
## - [param min_size] (Vector2): its minimum size[br]
## - [param y] (float) (optional, default -1.0): its top (-1 to centre it)[br]
## [b]Outputs:[/b] PanelContainer: the panel (its first child is the box to fill)
func _make_overlay_panel(min_size: Vector2, y := -1.0) -> PanelContainer:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.custom_minimum_size = min_size
	panel.add_child(box)
	_overlay_layer.add_child(panel)
	panel.reset_size()
	var place := func():
		panel.reset_size()
		var py := y if y >= 0.0 else maxf(4.0, (PANEL_Y - panel.size.y) / 2.0)
		panel.position = Vector2((640.0 - panel.size.x) / 2.0, py)
	place.call_deferred()
	box.resized.connect(place)
	return panel


## [b]_update_hud[/b]() -> void[br]
## Updates the floor line and progress circles, and points the strips and portrait at my acting
## hero.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _update_hud() -> void:
	for c in _hud.get_children():
		c.queue_free()
	var kind: String = {"elite": "  ELITE", "boss": "  BOSS"}.get(Run.encounter_kind(), "")
	var floor_l := Art.label("Floor %d%s" % [Run.floor_num, kind], 7, Color("b0a8e0"))
	floor_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(floor_l)
	var dots := RoomDots.new()
	dots.size_flags_horizontal = SIZE_SHRINK_END
	dots.current = Data.FLOOR_STEPS if Run.encounter_kind() == "boss" else maxi(0, Run.floor_step - 1)
	_hud.add_child(dots)
	if not state.has("combatants"):
		return
	# The strip follows my hero who is acting (or the last one who did).
	var shown := Rules.find(state, _shown_hero)
	if shown.is_empty():
		var mine: Array = state.get("combatants", []).filter(func(c): return c.team == "party" and c.owner == Net.my_id())
		if not mine.is_empty():
			shown = mine[0]
			_shown_hero = shown.uid
	if not shown.is_empty():
		for strip in [_coin_strip, _cantrip_strip]:
			strip.show_hero(shown.uid, shown)
		_refresh_resources(shown)
		_portrait.show_hero(shown.uid)


## [b]_log_line[/b](bbcode: String) -> void[br]
## Adds a line to the combat log (icons and keyword colours; printed in autoplay tests).[br]
## [b]Inputs:[/b][br]
## - [param bbcode] (String): the line[br]
## [b]Outputs:[/b] none.
func _log_line(bbcode: String) -> void:
	_log.append_text(Art.rich(bbcode) + "\n")  # {mana}, {hp}, {s:poison}... as inline icons
	if Net.autoplay:
		print("[combat] ", Art.words(bbcode))


## [b]_float[/b](v: Control, text: String, color: Color) -> void[br]
## Floating text over a unit; {mana} / {sta} show as baubles.[br]
## [b]Inputs:[/b][br]
## - [param v] (Control): the unit's view[br]
## - [param text] (String): the text[br]
## - [param color] (Color): its colour[br]
## [b]Outputs:[/b] none.
func _float(v: Control, text: String, color: Color) -> void:
	if v == null:
		return
	var l := Art.rich_label("[center]%s[/center]" % text, 12, color, false)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.fit_content = false
	l.size = Vector2(UNIT_W, 18)
	l.position = v.position + Vector2(0, 8 + randf_range(-4, 4))
	l.z_index = 2
	_units_layer.add_child(l)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 22, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)


# ================================================================ particles

## [b]FxLayer[/b]: Tiny pixel particle system for hit sparks, magic bursts, heals and smoke.
##
## [b]Relationships:[/b] extends Control; one per fight, over the units; the playback calls it for
## sparks, projectiles and slashes.[br]
## [b]Functions:[/b] burst, rise, puff, ring, slash, projectile, _process, _draw.
class FxLayer extends Control:
	var _parts: Array = []   # {"p", "v", "life", "max", "c", "s", "g"}
	var _shots: Array = []   # {"a", "b", "t", "dur", "c", "kind"}
	var _slashes: Array = [] # {"p", "t"}
	var _rings: Array = []   # {"p", "t", "c"}

	## [b]burst[/b](pos: Vector2, color: Color, count: int, spd: float, life: float) -> void[br]
	## Sparks flying out from a point.[br]
	## [b]Inputs:[/b][br]
	## - [param pos] (Vector2): where[br]
	## - [param color] (Color): their colour[br]
	## - [param count] (int): how many[br]
	## - [param spd] (float): how fast[br]
	## - [param life] (float): how long they last, in seconds[br]
	## [b]Outputs:[/b] none.
	func burst(pos: Vector2, color: Color, count: int, spd: float, life: float) -> void:
		for i in count:
			var dir := Vector2.from_angle(randf() * TAU)
			_parts.append({"p": pos, "v": dir * spd * randf_range(0.4, 1.0), "life": life, "max": life,
				"c": color, "s": randf_range(1.5, 3.0), "g": 60.0})

	## [b]rise[/b](pos: Vector2, color: Color, count: int) -> void[br]
	## Sparkles rising (heals, buffs).[br]
	## [b]Inputs:[/b][br]
	## - [param pos] (Vector2): where[br]
	## - [param color] (Color): their colour[br]
	## - [param count] (int): how many[br]
	## [b]Outputs:[/b] none.
	func rise(pos: Vector2, color: Color, count: int) -> void:
		for i in count:
			_parts.append({"p": pos + Vector2(randf_range(-14, 14), randf_range(-4, 12)), "v": Vector2(0, -randf_range(20, 45)),
				"life": 0.8, "max": 0.8, "c": color, "s": 2.0, "g": 0.0})

	## [b]puff[/b](pos: Vector2, color: Color) -> void[br]
	## A puff of smoke.[br]
	## [b]Inputs:[/b][br]
	## - [param pos] (Vector2): where[br]
	## - [param color] (Color): its colour[br]
	## [b]Outputs:[/b] none.
	func puff(pos: Vector2, color: Color) -> void:
		for i in 14:
			_parts.append({"p": pos, "v": Vector2.from_angle(randf() * TAU) * randf_range(10, 35), "life": 0.7, "max": 0.7,
				"c": color, "s": randf_range(3.0, 5.0), "g": -10.0})

	## [b]ring[/b](pos: Vector2, color: Color) -> void[br]
	## A ring that grows and fades (guards, shields).[br]
	## [b]Inputs:[/b][br]
	## - [param pos] (Vector2): where[br]
	## - [param color] (Color): its colour[br]
	## [b]Outputs:[/b] none.
	func ring(pos: Vector2, color: Color) -> void:
		_rings.append({"p": pos, "t": 0.0, "c": color})

	## [b]slash[/b](pos: Vector2, variant: int) -> void[br]
	## A slash mark.[br]
	## [b]Inputs:[/b][br]
	## - [param pos] (Vector2): where[br]
	## - [param variant] (int) (optional, default 0): which way it slashes (odd numbers flip it)[br]
	## [b]Outputs:[/b] none.
	func slash(pos: Vector2, variant := 0) -> void:
		_slashes.append({"p": pos, "t": 0.0, "flip": variant % 2 == 1})

	## [b]projectile[/b](a: Vector2, b: Vector2, color: Color, dur: float, kind: String) -> void[br]
	## Something flying from one point to another: an arrow (arcing), a bolt or a fireball.[br]
	## [b]Inputs:[/b][br]
	## - [param a] (Vector2): where it starts[br]
	## - [param b] (Vector2): where it lands[br]
	## - [param color] (Color): its colour[br]
	## - [param dur] (float): how long it flies, in seconds[br]
	## - [param kind] (String): arrow, magic or fire[br]
	## [b]Outputs:[/b] none.
	func projectile(a: Vector2, b: Vector2, color: Color, dur: float, kind: String) -> void:
		_shots.append({"a": a, "b": b, "t": 0.0, "dur": dur, "c": color, "kind": kind})

	## [b]_process[/b](delta: float) -> void[br]
	## Moves and ages every particle, projectile, slash and ring, dropping the finished ones.[br]
	## [b]Inputs:[/b][br]
	## - [param delta] (float): seconds since the last frame[br]
	## [b]Outputs:[/b] none.
	func _process(delta: float) -> void:
		for p in _parts:
			p.life -= delta
			p.v.y += p.g * delta
			p.p += p.v * delta
		_parts = _parts.filter(func(p): return p.life > 0.0)
		for s in _shots:
			s.t += delta
		for s in _shots.filter(func(s): return s.t >= s.dur):
			burst(s.b, s.c, 6, 40.0, 0.25)
		_shots = _shots.filter(func(s): return s.t < s.dur)
		for s in _slashes:
			s.t += delta
		_slashes = _slashes.filter(func(s): return s.t < 0.25)
		for r in _rings:
			r.t += delta
		_rings = _rings.filter(func(r): return r.t < 0.4)
		queue_redraw()

	## [b]_draw[/b]() -> void[br]
	## Draws them all.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		for p in _parts:
			var c: Color = p.c
			c.a = clampf(p.life / p.max, 0.0, 1.0)
			draw_rect(Rect2(p.p - Vector2(p.s, p.s) / 2.0, Vector2(p.s, p.s)), c)
		for s in _shots:
			var k: float = s.t / s.dur
			var pos: Vector2 = s.a.lerp(s.b, k) + Vector2(0, -sin(k * PI) * (14.0 if s.kind == "arrow" else 6.0))
			if s.kind == "arrow":
				var dir: Vector2 = (s.b - s.a).normalized()
				draw_line(pos - dir * 7.0, pos, s.c, 2.0)
			else:
				draw_circle(pos, 4.0, s.c)
				draw_circle(pos, 2.0, Color.WHITE)
		for s in _slashes:
			var k: float = s.t / 0.25
			var c := Color(1, 1, 1, 1.0 - k)
			var a0 := -2.4 + k * 1.2
			if s.flip:
				a0 = 0.6 - k * 1.2
			draw_arc(s.p, 16.0, a0, a0 + 1.8, 10, c, 3.0)
			draw_arc(s.p + Vector2(3, 3), 12.0, a0, a0 + 1.8, 10, Color(1, 0.9, 0.6, 1.0 - k), 1.5)
		for r in _rings:
			var k: float = r.t / 0.4
			var c: Color = r.c
			c.a = 1.0 - k
			draw_arc(r.p, 10.0 + k * 18.0, 0, TAU, 24, c, 2.0)


# ================================================================ unit view

## [b]UnitView[/b]: One combatant on the battlefield: their sprite (posed, idling, lunging), HP bar,
## name, statuses and passives, and a monster's intent icon; it shows hover, targeting and threat
## lights.
##
## [b]Relationships:[/b] extends Control; one per combatant, made by _make_view; emits clicked when
## it's picked as a target.[br]
## [b]Functions:[/b] build, _body_rect, _has_point, _set_intent_glow, _make_bar, _set_hovered,
## _set_bar, _outlined, center, refresh, face_dir, set_pose, clear_pose, react, feet_y, lunge,
## windup, cast_glow, show_hp, hit_flash, die, revive_anim, appear, _process, _idle_step,
## _reset_idle, _draw, _floor_ring, _gui_input.
class UnitView extends Control:
	signal clicked(uid: int)

	const _R = preload("res://scripts/combat/combat_rules.gd")
	const INTENT_SIZE := 16.0
	const STATUS_SIZE := 16.0  # status and passive icons under the HP bar
	const INTENT_GAP := 8.0  # between the top of the sprite and the bottom of its intent icon

	var ui  # combat_ui (untyped: reads its `state`)
	var uid := -1
	var home := Vector2.ZERO
	var flying := false  # hovers FLY_HEIGHT above the floor and swoops down to attack
	var shown_hp := 0
	var active := false:
		set(v):
			active = v
			queue_redraw()
	var targetable := false:
		set(v):
			targetable = v
			queue_redraw()
	var threatened := false:
		set(v):
			threatened = v
			queue_redraw()
	var lit := false  # hovered as a target (the unit or its target button): a spotlight from above
	var _hovered := false
	var _sprite: TextureRect
	var _hp_bar: PixelBar
	var _down_label: Label
	var _status_row: HBoxContainer
	var _intent_box: HBoxContainer
	var _intent_icon: TextureRect
	var _intent_value: Label
	var _px := 48
	var _head_y := 0.0  # top of the visible sprite; statuses and the intent sit just above it
	var _body := Rect2()  # the sprite's visible pixels: the only part that takes the mouse
	var _intent_glow := false
	var _t := 0.0
	var _phase := randf() * TAU
	var _dead := false
	var _busy := false  # lunging etc.
	var pose := ""
	var _pose_color := Color.WHITE
	# Monster idles (see _idle_step): squish (slimes), flap (bats), dance (goblins), tongue (Mire King).
	const IDLES := {"slime": "squish", "cave_bat": "flap", "goblin": "dance", "goblin_brute": "dance", "mire_king": "tongue"}
	var _idle := ""
	var _base_tex: Texture2D
	var _frames: Array = []  # alternate idle frames (flap, tongue), when the art has them
	var _lock := 0.0  # seconds the idle leaves the sprite alone (a wind-up or entrance tween is running)
	var _pose_icon: TextureRect

	## [b]build[/b](c: Dictionary, tex: Texture2D, px: int) -> void[br]
	## Builds the view: sprite, name, HP bar, status row, a monster's intent icon, the down label
	## and its glows.[br]
	## [b]Inputs:[/b][br]
	## - [param c] (Dictionary): the combatant[br]
	## - [param tex] (Texture2D): their sprite[br]
	## - [param px] (int): how big the sprite is shown[br]
	## [b]Outputs:[/b] none.
	func build(c: Dictionary, tex: Texture2D, px: int) -> void:
		uid = c.uid
		_px = px
		size = Vector2(84, px + 46)
		mouse_filter = MOUSE_FILTER_STOP
		mouse_entered.connect(func(): _set_hovered(true))
		mouse_exited.connect(func(): _set_hovered(false))
		_sprite = TextureRect.new()
		_sprite.texture = tex
		_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_sprite.size = Vector2(px, px)
		_sprite.position = Vector2((84 - px) / 2.0, 0)
		_sprite.flip_h = c.team == "party"
		_sprite.mouse_filter = MOUSE_FILTER_IGNORE
		_sprite.pivot_offset = Vector2(px / 2.0, px)
		add_child(_sprite)
		_base_tex = tex
		if c.team == "enemy":
			_idle = IDLES.get(c.kind, "")
			# Idle frames (cave_bat_flap.png, mire_king_tongue_a/_b.png), when the art has them.
			var frame_ids: Array = {"flap": [c.kind, c.kind + "_flap"], "tongue": [c.kind + "_tongue_a", c.kind + "_tongue_b"]}.get(_idle, [])
			if not frame_ids.is_empty() and frame_ids.all(func(id): return Art.has_sprite(id)):
				_frames = frame_ids.map(func(id): return Art.sprite(id))
		var name_label := _outlined(c.name, 8, Color("eeeaff"))
		name_label.position = Vector2(0, px)
		name_label.size = Vector2(84, 10)
		add_child(name_label)
		# The HP bar, with its "X/Y" inside it (heroes' Mana and Stamina are in the bottom panel).
		var y := px + 11.0
		_hp_bar = _make_bar(Art.HP_COLOR, y, 10, 7)
		y += 11.0
		_down_label = _outlined("DOWN", 7, Color("ff8a80"))
		_down_label.position = Vector2(0, px + 9)
		_down_label.size = Vector2(84, 10)
		_down_label.visible = false
		add_child(_down_label)
		# Statuses and passives: icons under the HP bar, starting at its left edge.
		_status_row = HBoxContainer.new()
		_status_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		_status_row.add_theme_constant_override("separation", 1)
		_body = _body_rect(tex)
		_head_y = _body.position.y
		# Squash and stretch around the feet (the art's lowest pixels), not the empty rows below them.
		_sprite.pivot_offset = Vector2(px / 2.0, _body.end.y)
		_status_row.position = Vector2(_hp_bar.position.x, y + 1.0)
		_status_row.size = Vector2(84 - _hp_bar.position.x, STATUS_SIZE)
		add_child(_status_row)
		if c.team == "enemy":
			# The intent sits above the statuses with its icon centered over the monster's head
			# (the damage number to its right).
			_intent_box = HBoxContainer.new()
			_intent_box.add_theme_constant_override("separation", 2)
			_intent_box.position = Vector2(42 - INTENT_SIZE / 2.0, _head_y - INTENT_GAP - INTENT_SIZE)
			_intent_box.size = Vector2(84 - (42 - INTENT_SIZE / 2.0), INTENT_SIZE)
			_intent_box.alignment = BoxContainer.ALIGNMENT_BEGIN
			add_child(_intent_box)
			_intent_icon = TextureRect.new()
			_intent_icon.custom_minimum_size = Vector2(INTENT_SIZE, INTENT_SIZE)
			_intent_icon.size_flags_vertical = SIZE_SHRINK_CENTER  # stays square beside a taller number
			_intent_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_intent_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_intent_icon.mouse_filter = MOUSE_FILTER_STOP
			_intent_icon.pivot_offset = Vector2(INTENT_SIZE, INTENT_SIZE) / 2.0
			# Hovering the intent makes it glow, so it reads as something to inspect.
			_intent_icon.mouse_entered.connect(func(): _set_intent_glow(true))
			_intent_icon.mouse_exited.connect(func(): _set_intent_glow(false))
			_intent_box.add_child(_intent_icon)
			_intent_value = _outlined("", 10, Color("ffb070"))
			_intent_value.mouse_filter = MOUSE_FILTER_IGNORE
			_intent_value.size_flags_vertical = SIZE_SHRINK_CENTER
			_intent_box.add_child(_intent_value)
		shown_hp = c.hp

	## [b]_body_rect[/b](tex: Texture2D) -> Rect2[br]
	## The sprite's visible pixels within the view (its texture is scaled into a _px square; short
	## monsters like slimes have empty rows above them).[br]
	## [b]Inputs:[/b][br]
	## - [param tex] (Texture2D): the sprite[br]
	## [b]Outputs:[/b] Rect2: the rectangle
	func _body_rect(tex: Texture2D) -> Rect2:
		var full := Rect2((84 - _px) / 2.0, 0, _px, _px)
		var img := Art.image(tex)
		if img == null:
			return full
		var k := minf(_px / float(img.get_width()), _px / float(img.get_height()))
		var origin := full.position + (full.size - Vector2(img.get_size()) * k) / 2.0
		var used := img.get_used_rect()
		return Rect2(origin + Vector2(used.position) * k, Vector2(used.size) * k)

	## [b]_has_point[/b](point: Vector2) -> bool[br]
	## Only the sprite itself (plus a small margin) can be hovered or clicked, never the empty space
	## around it, and a fallen monster can't be at all (it fades out but stays in the tree).[br]
	## [b]Inputs:[/b][br]
	## - [param point] (Vector2): the point, in the view's coordinates[br]
	## [b]Outputs:[/b] bool: true if it's over the sprite
	func _has_point(point: Vector2) -> bool:
		if _dead and _intent_box:
			return false
		var body := _body
		body.position += _sprite.position - Vector2((84 - _px) / 2.0, 0)  # follows lunges and idles
		if flying:
			# Flyers also take the mouse anywhere between them and their shadow on the floor.
			var r := _px * 0.26
			body = body.merge(Rect2(42 - r, feet_y() - 4, r * 2.0, 6))
		return body.grow(3).has_point(point)

	## [b]_set_intent_glow[/b](on: bool) -> void[br]
	## Lights up the intent icon (while the monster acts on it).[br]
	## [b]Inputs:[/b][br]
	## - [param on] (bool): whether it's on[br]
	## [b]Outputs:[/b] none.
	func _set_intent_glow(on: bool) -> void:
		_intent_glow = on
		_intent_icon.pivot_offset = _intent_icon.size / 2.0  # grows around its own centre
		var tw := _intent_icon.create_tween().set_parallel()
		tw.tween_property(_intent_icon, "scale", Vector2.ONE * (1.2 if on else 1.0), 0.1)
		tw.tween_property(_intent_icon, "self_modulate", Color(1.7, 1.6, 1.2) if on else Color.WHITE, 0.1)
		queue_redraw()

	## [b]_make_bar[/b](color: Color, y: float, h: int, font_size: int) -> PixelBar[br]
	## A 60 px wide pixel-art bar under the sprite, ticked every 10, with its "X/Y" inside it.[br]
	## [b]Inputs:[/b][br]
	## - [param color] (Color): the fill colour[br]
	## - [param y] (float): where it sits[br]
	## - [param h] (int): its height[br]
	## - [param font_size] (int): the size of its numbers[br]
	## [b]Outputs:[/b] PixelBar: the bar
	func _make_bar(color: Color, y: float, h: int, font_size: int) -> PixelBar:
		var b := PixelBar.new()
		b.color = color
		b.tick_step = 10
		b.font_size = font_size
		b.position = Vector2(12, y)
		b.size = Vector2(60, h)
		add_child(b)
		return b

	## [b]_set_hovered[/b](on: bool) -> void[br]
	## Remembers the hover and lights the unit when it's a target.[br]
	## [b]Inputs:[/b][br]
	## - [param on] (bool): whether it's on[br]
	## [b]Outputs:[/b] none.
	func _set_hovered(on: bool) -> void:
		_hovered = on
		if targetable or not on:
			lit = on  # spotlight the unit you're about to click as a target

	## [b]_set_bar[/b](b: PixelBar, value: int, max_value: int) -> void[br]
	## Sets a bar's value.[br]
	## [b]Inputs:[/b][br]
	## - [param b] (PixelBar): the bar[br]
	## - [param value] (int): the current value[br]
	## - [param max_value] (int): the maximum[br]
	## [b]Outputs:[/b] none.
	func _set_bar(b: PixelBar, value: int, max_value: int) -> void:
		b.set_values(value, max_value)

	## [b]_outlined[/b](text: String, sz: int, color: Color) -> Label[br]
	## A centred label with a dark outline.[br]
	## [b]Inputs:[/b][br]
	## - [param text] (String): the text[br]
	## - [param sz] (int): the font size[br]
	## - [param color] (Color): its colour[br]
	## [b]Outputs:[/b] Label: the label
	func _outlined(text: String, sz: int, color: Color) -> Label:
		var l := Art.label(text, sz, color)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 2)
		l.mouse_filter = MOUSE_FILTER_IGNORE
		return l

	## [b]center[/b]() -> Vector2[br]
	## The middle of the unit's body, on the battlefield.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] Vector2: the point
	func center() -> Vector2:
		return position + Vector2(42, _px * 0.55)

	## [b]refresh[/b](c: Dictionary) -> void[br]
	## Updates the HP bar, the down label, the passive and status icons and a monster's intent from
	## the combatant.[br]
	## [b]Inputs:[/b][br]
	## - [param c] (Dictionary): the combatant[br]
	## [b]Outputs:[/b] none.
	func refresh(c: Dictionary) -> void:
		shown_hp = c.hp
		_set_bar(_hp_bar, c.hp, c.max_hp)
		_down_label.visible = not c.alive
		for ch in _status_row.get_children():
			ch.queue_free()
		_status_row.visible = c.alive or c.team == "party"  # fallen monsters show (and catch) nothing
		# Passives first (they never run out: a monster's traits, a hero's class and weapon passives), then
		# statuses.
		var passives: Array = Data.MONSTERS.get(c.kind, {}).get("passives", []) if c.team == "enemy" else []
		if c.team == "party":
			passives = []
			if Data.CLASSES.get(c.kind, {}).has("passive"):
				passives.append(Data.CLASSES[c.kind].passive)
			for wt in Data.WEAPON_TYPES.values():
				if wt.has("passive") and wt.passive.id == c.get("weapon_passive", ""):
					passives.append(wt.passive)
		for pas in passives:
			var p_icon := TextureRect.new()
			p_icon.texture = Art.passive_icon(pas)
			p_icon.custom_minimum_size = Vector2(STATUS_SIZE, STATUS_SIZE)
			p_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			p_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			p_icon.tooltip_text = "Passive - %s: %s" % [pas.name, Art.words(pas.desc)]
			p_icon.mouse_filter = MOUSE_FILTER_STOP
			_status_row.add_child(p_icon)
		var keys: Array = c.status.keys()
		keys.sort_custom(func(a, b): return _R.STATUS_ORDER.find(a) < _R.STATUS_ORDER.find(b))
		for k in keys:
			var st: Dictionary = c.status[k]
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 0)
			hb.tooltip_text = _R.status_tooltip(k, st)
			hb.mouse_filter = MOUSE_FILTER_STOP
			var icon := TextureRect.new()
			icon.texture = Art.sprite("s_" + k)
			icon.custom_minimum_size = Vector2(STATUS_SIZE, STATUS_SIZE)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = MOUSE_FILTER_IGNORE
			hb.add_child(icon)
			var n := ""
			if k == "shield":
				n = str(int(st.amount))
			elif st.has("stacks"):
				n = str(st.stacks)  # stacking debuffs show their stacks, not their turns
			elif st.turns < 90 and k != "evade":
				n = str(st.turns)
			if n != "":
				var l := _outlined(n, 8, Color.WHITE)
				l.size_flags_vertical = SIZE_SHRINK_END  # the count sits at the icon's bottom corner
				hb.add_child(l)
			_status_row.add_child(hb)
		if _intent_box:
			var info: Dictionary = _R.describe_intent(ui.state, c, ui._shown_hero) if c.alive else {}
			_intent_box.visible = not info.is_empty()
			if not info.is_empty():
				_intent_icon.texture = Art.sprite("t_" + info.kind)
				_intent_icon.tooltip_text = info.text
				_intent_value.text = info.value
		if c.alive and _dead:
			_dead = false
		_sprite.modulate = Color.WHITE if c.alive else Color(0.35, 0.35, 0.45, 0.6)
		threatened = false

	## [b]face_dir[/b]() -> float[br]
	## +1 = facing right (enemies), -1 = facing left (heroes).[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] float: +1 or -1
	func face_dir() -> float:
		return -1.0 if position.x > 320.0 else 1.0

	# ---- poses while a QTE is being played
	## [b]set_pose[/b](p: String, icon: Texture2D, color: Color) -> void[br]
	## Takes a pose while playing a QTE: weapon ready, a magic circle, an item held up, a cantrip
	## sparkle.[br]
	## [b]Inputs:[/b][br]
	## - [param p] (String): the pose (ready, cast, item, cantrip)[br]
	## - [param icon] (Texture2D) (optional, default null): the item held up (item pose)[br]
	## - [param color] (Color) (optional, default Color.WHITE): the pose's glow colour[br]
	## [b]Outputs:[/b] none.
	func set_pose(p: String, icon: Texture2D = null, color := Color.WHITE) -> void:
		clear_pose()
		pose = p
		_pose_color = color
		var base := (84 - _px) / 2.0
		match p:
			"ready":
				create_tween().tween_property(_sprite, "position:x", base + face_dir() * 4.0, 0.15)
				_sprite.rotation = face_dir() * 0.08
			"defend":
				_sprite.scale = Vector2(1.04, 0.95)  # braced for the blow
		var tex: Texture2D = icon
		if tex:
			_pose_icon = TextureRect.new()
			_pose_icon.texture = tex
			_pose_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_pose_icon.size = Vector2(16, 16)
			_pose_icon.mouse_filter = MOUSE_FILTER_IGNORE
			if p == "item":
				_pose_icon.position = Vector2(34, -20)
			else:
				_pose_icon.position = Vector2(34 + face_dir() * 22.0, _px * 0.35)
			add_child(_pose_icon)
		queue_redraw()

	## [b]clear_pose[/b]() -> void[br]
	## Back to standing normally.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func clear_pose() -> void:
		pose = ""
		_sprite.rotation = 0.0 if not _dead else _sprite.rotation
		_sprite.scale = Vector2.ONE
		create_tween().tween_property(_sprite, "position:x", (84 - _px) / 2.0, 0.1)
		if is_instance_valid(_pose_icon):
			_pose_icon.queue_free()
		_pose_icon = null
		queue_redraw()

	## [b]react[/b](q: int) -> void[br]
	## React to one defended hit: a Miss flinches, a Hit gives a little, a Perfect barely moves and
	## flashes.[br]
	## [b]Inputs:[/b][br]
	## - [param q] (int): the hit's grade: 0 Miss, 1 Hit, 2 Perfect[br]
	## [b]Outputs:[/b] none.
	func react(q: int) -> void:
		var base := (84 - _px) / 2.0
		if q == 0:
			hit_flash()
			return
		var tw := create_tween()
		tw.tween_property(_sprite, "position:x", base - face_dir() * (2.0 if q == 2 else 5.0), 0.05)
		tw.tween_property(_sprite, "position:x", base, 0.1)
		if q == 2:
			_pose_color = Color(2.2, 2.0, 1.4)
			create_tween().tween_property(self, "_pose_color", Color.WHITE, 0.3)

	# ---- animations
	## [b]feet_y[/b]() -> float[br]
	## y of the unit's feet within the view: the sprite's lowest drawn pixels (not the empty rows some
	## art has below them), where it stands on the floor and its shadow falls; flyers hover above
	## it.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] float: the y position
	func feet_y() -> float:
		var bottom := _body.end.y if _body.size.y > 0.0 else float(_px)
		return bottom + (FLY_HEIGHT if flying else 0.0)

	## [b]lunge[/b](dx: float, heavy: bool) -> void[br]
	## Lunges stay level along the floor; flyers swoop down to strike and fly back up.[br]
	## [b]Inputs:[/b][br]
	## - [param dx] (float): how far to lunge (negative for left)[br]
	## - [param heavy] (bool) (optional, default false): whether it's a heavy blow (slower,
	##   bigger)[br]
	## [b]Outputs:[/b] none.
	func lunge(dx: float, heavy := false) -> void:
		_busy = true
		_reset_idle()
		var out_t := 0.16 if heavy else 0.1
		var tw := create_tween()
		if heavy:
			tw.tween_property(_sprite, "position:x", _sprite.position.x - dx * 0.25, 0.12)  # wind back
		tw.tween_property(_sprite, "position:x", _sprite.position.x + dx, out_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if flying:
			tw.parallel().tween_property(_sprite, "position:y", FLY_HEIGHT * 0.7, out_t).set_trans(Tween.TRANS_QUAD)
		else:
			tw.parallel().tween_property(_sprite, "position:y", 0.0, out_t)
		tw.tween_property(_sprite, "position:x", (84 - _px) / 2.0, 0.14).set_trans(Tween.TRANS_QUAD)
		if flying:
			tw.parallel().tween_property(_sprite, "position:y", 0.0, 0.2).set_trans(Tween.TRANS_QUAD)
		await get_tree().create_timer(out_t + (0.12 if heavy else 0.0)).timeout
		_busy = false

	## [b]windup[/b]() -> void[br]
	## A short squash before an attack.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func windup() -> void:
		_reset_idle()
		_lock = 0.4
		var tw := create_tween()
		tw.tween_property(_sprite, "scale", Vector2(1.08, 0.92), 0.15)
		tw.tween_property(_sprite, "scale", Vector2.ONE, 0.2)

	## [b]cast_glow[/b](color: Color) -> void[br]
	## A brief glow in a colour (casting, reviving).[br]
	## [b]Inputs:[/b][br]
	## - [param color] (Color): the glow's colour[br]
	## [b]Outputs:[/b] none.
	func cast_glow(color: Color) -> void:
		_sprite.self_modulate = color.lightened(0.5) * 1.6
		create_tween().tween_property(_sprite, "self_modulate", Color.WHITE, 0.35)

	## [b]show_hp[/b]() -> void[br]
	## The HP bar follows shown_hp as hits and heals play out (a drop leaves a damage trail).[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func show_hp() -> void:
		_hp_bar.set_values(shown_hp, _hp_bar.max_value)

	## [b]hit_flash[/b]() -> void[br]
	## Flashes red and shakes when hit.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func hit_flash() -> void:
		show_hp()
		var tw := _sprite.create_tween()
		_sprite.self_modulate = Color(3, 1, 1)
		tw.tween_property(_sprite, "self_modulate", Color.WHITE, 0.3)
		var base := (84 - _px) / 2.0
		var shake := create_tween()
		for i in 4:
			shake.tween_property(_sprite, "position:x", base + randf_range(-3, 3), 0.04)
		shake.tween_property(_sprite, "position:x", base, 0.04)

	## [b]die[/b]() -> void[br]
	## Falls over; a fallen monster fades and stops taking the mouse.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func die() -> void:
		_dead = true
		if _intent_box:
			# A fallen monster fades out but stays in the tree: nothing on it may take the mouse
			# (its intent and status icons used to block the monster that moves into its spot).
			if _hovered:
				_set_hovered(false)
			_intent_glow = false
			for n in find_children("*", "Control", true, false):
				n.mouse_filter = MOUSE_FILTER_IGNORE
		var tw := create_tween().set_parallel()
		tw.tween_property(_sprite, "modulate", Color(0.35, 0.35, 0.45, 0.6), 0.5)
		tw.tween_property(_sprite, "rotation", 0.25 if _sprite.flip_h else -0.25, 0.4)
		if flying:
			tw.tween_property(_sprite, "position:y", FLY_HEIGHT, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if _intent_box:
			# Fallen monsters fade away completely.
			tw.tween_property(self, "modulate:a", 0.0, 0.8).set_delay(0.4)

	## [b]revive_anim[/b]() -> void[br]
	## Gets back up with a golden glow.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func revive_anim() -> void:
		_dead = false
		_sprite.rotation = 0.0
		_sprite.modulate = Color.WHITE
		cast_glow(Color("f1c40f"))

	## [b]appear[/b]() -> void[br]
	## Pops in (a summoned monster).[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func appear() -> void:
		_lock = 0.35
		modulate.a = 0.0
		_sprite.scale = Vector2(0.4, 0.4)
		var tw := create_tween().set_parallel()
		tw.tween_property(self, "modulate:a", 1.0, 0.3)
		tw.tween_property(_sprite, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	## [b]_process[/b](delta: float) -> void[br]
	## Counts time, runs the idle loop when free, and redraws while lit.[br]
	## [b]Inputs:[/b][br]
	## - [param delta] (float): seconds since the last frame[br]
	## [b]Outputs:[/b] none.
	func _process(delta: float) -> void:
		_t += delta
		if not _dead and not _busy:
			if _lock > 0.0:
				_lock -= delta
			else:
				_idle_step()
		if targetable or active or threatened or _intent_glow or pose != "":
			queue_redraw()
		if is_instance_valid(_pose_icon) and pose == "item":
			_pose_icon.position.y = -22.0 + sin(_t * 5.0) * 2.0

	## [b]_idle_step[/b]() -> void[br]
	## One frame of the unit's idle loop. Each unit starts at its own phase, so a group of the same
	## monster never moves in sync.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _idle_step() -> void:
		var t := _t + _phase
		match _idle:
			"squish":  # jelly that never stops jiggling: two quick wobbles at odd speeds, so it never settles
				var k := sin(t * 7.0) * 0.07 + sin(t * 11.3 + 1.0) * 0.045
				_sprite.scale = Vector2(1.0 - 0.8 * k, 1.0 + k)  # squashes wide, then stretches tall
				_sprite.position.y = 0.0
			"flap":  # wings beat up and down while it bobs in the air
				_sprite.position.y = sin(t * 5.0) * 3.0
				if _frames.size() == 2:
					_sprite.texture = _frames[int(t * 9.0) % 2]
			"dance":  # a little jig: hop, lean one way, hop, lean the other
				var beat := t * 2.6
				_sprite.position.y = -absf(sin(beat * PI)) * 3.0
				_sprite.rotation = sin(beat * PI * 0.5) * 0.14
			"tongue":  # every few seconds the tongue comes out and waggles at the heroes
				_sprite.position.y = sin(t * 2.0)
				if _frames.size() == 2 and fmod(t, 3.2) > 1.8:
					_sprite.texture = _frames[int(t * 8.0) % 2]
				else:
					_sprite.texture = _base_tex
			_:  # breathing bob (flyers bob more)
				_sprite.position.y = sin(t * (5.0 if flying else 2.6)) * (3.0 if flying else 1.2)

	## [b]_reset_idle[/b]() -> void[br]
	## Back to the plain standing sprite (before an attack or wind-up).[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _reset_idle() -> void:
		if _idle == "":
			return
		_sprite.texture = _base_tex
		_sprite.rotation = 0.0
		_sprite.scale = Vector2.ONE

	## [b]_draw[/b]() -> void[br]
	## Draws the floor shadow, the pose's effect (magic circle...) and the target, threat and active
	## lights.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] none.
	func _draw() -> void:
		if not (_dead and _intent_box):
			# Shadow on the floor, under the feet (or under a flyer, smaller the higher it is).
			draw_set_transform(Vector2(42, feet_y() - 1), 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, _px * (0.26 if flying else 0.36), Color(0, 0, 0, 0.3 if flying else 0.4))
			draw_set_transform(Vector2.ZERO)
		var feet := Vector2(42, feet_y() - 2)
		match pose:
			"cast":
				# Rotating magic circle under the feet with orbiting sparks.
				draw_set_transform(feet, 0.0, Vector2(1.0, 0.35))
				draw_arc(Vector2.ZERO, 22.0, _t * 2.0, _t * 2.0 + TAU * 0.8, 24, _pose_color, 2.0)
				draw_arc(Vector2.ZERO, 15.0, -_t * 3.0, -_t * 3.0 + TAU * 0.6, 18, _pose_color.lightened(0.4), 1.0)
				draw_set_transform(Vector2.ZERO)
				for i in 4:
					var a := _t * 3.0 + i * TAU / 4.0
					draw_rect(Rect2(feet + Vector2(cos(a) * 20.0, -_px * 0.5 + sin(a) * 8.0), Vector2(2, 2)), _pose_color)
			"cantrip":
				for i in 6:
					var a := _t * 1.5 + i * TAU / 6.0
					var tw := 0.5 + 0.5 * sin(_t * 8.0 + i)
					var c := _pose_color
					c.a = tw
					draw_rect(Rect2(Vector2(42, _px * 0.45) + Vector2(cos(a) * 26.0, sin(a) * 20.0), Vector2(2, 2)), c)
			"ward":
				var c := Color("b267d6") * _pose_color
				c.a = 0.35 + 0.15 * sin(_t * 6.0)
				draw_circle(Vector2(42, _px * 0.5), _px * 0.62, c)
				draw_arc(Vector2(42, _px * 0.5), _px * 0.62, 0, TAU, 32, Color("e0c0ff"), 1.0)
		if _intent_glow and _intent_box.visible:
			# A soft pulsing halo behind the hovered intent icon.
			var c := _intent_box.position + _intent_icon.position + _intent_icon.size / 2.0  # on the icon itself
			var pulse := 0.5 + 0.5 * sin(_t * 8.0)
			draw_circle(c, INTENT_SIZE * 0.95, Color(1, 0.85, 0.4, 0.18 + 0.1 * pulse))
			draw_circle(c, INTENT_SIZE * 0.65, Color(1, 0.9, 0.55, 0.3 + 0.1 * pulse))
		if active:
			var x := size.x / 2.0
			# Monsters' turn marker floats above their intent icon.
			var y := (_intent_box.position.y - 9.0 if _intent_box else _head_y - 20.0) + sin(_t * 6.0) * 2.0
			draw_colored_polygon(PackedVector2Array([Vector2(x - 5, y), Vector2(x + 5, y), Vector2(x, y + 6)]), Color("f1c40f"))
		# Targets get a soft ring of light on the floor; the one under the mouse (or whose target
		# button is hovered) gets a spotlight from above. Threatened heroes get a red ring.
		if targetable:
			var spot := targetable and (lit or _hovered)
			var gold := Color(1, 0.9, 0.5)
			if spot:
				var top := Color(gold, 0.0)
				var bottom := Color(gold, 0.45)
				var w := _px * 0.42
				draw_polygon(PackedVector2Array([Vector2(42 - 8, _head_y - 24), Vector2(42 + 8, _head_y - 24),
					Vector2(42 + w, feet_y()), Vector2(42 - w, feet_y())]), PackedColorArray([top, top, bottom, bottom]))
			_floor_ring(gold, (0.9 if spot else 0.35 + 0.25 * sin(_t * 6.0)), spot)
		if threatened:
			_floor_ring(Color(1, 0.3, 0.3), 0.6 + 0.3 * sin(_t * 8.0), false)

	## [b]_floor_ring[/b](color: Color, alpha: float, filled: bool) -> void[br]
	## An ellipse of light on the floor around the unit's feet (filled when brightly lit).[br]
	## [b]Inputs:[/b][br]
	## - [param color] (Color): the light's colour[br]
	## - [param alpha] (float): how bright[br]
	## - [param filled] (bool): whether it's filled[br]
	## [b]Outputs:[/b] none.
	func _floor_ring(color: Color, alpha: float, filled: bool) -> void:
		draw_set_transform(Vector2(42, feet_y() - 1), 0.0, Vector2(1.0, 0.32))
		if filled:
			draw_circle(Vector2.ZERO, _px * 0.5, Color(color, 0.3))
		draw_arc(Vector2.ZERO, _px * 0.5, 0, TAU, 32, Color(color, alpha), 3.0)
		draw_set_transform(Vector2.ZERO)

	## [b]_gui_input[/b](event: InputEvent) -> void[br]
	## A left click picks the unit (clicked).[br]
	## [b]Inputs:[/b][br]
	## - [param event] (InputEvent): the input event[br]
	## [b]Outputs:[/b] none.
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(uid)
