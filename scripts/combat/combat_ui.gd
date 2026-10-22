extends Control
## Combat presentation + local input. Never changes game state itself: it renders host
## snapshots and emits the local player's choices (with QTE results) back to combat.gd.
## Host messages are played back in order through a small queue so animations (lunges,
## projectiles, hit flashes, deaths) finish before the next message is shown.

signal action_chosen(payload: Dictionary)
signal defense_chosen(payload: Dictionary)
signal reward_chosen(payload: Dictionary)
signal leave_pressed
signal _choice_made(choice: String)

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")
const HeroStrip = preload("res://scripts/ui/hero_strip.gd")
const HeroPortrait = preload("res://scripts/ui/hero_portrait.gd")
const RoomDots = preload("res://scripts/ui/room_dots.gd")
const Inventory = preload("res://scripts/ui/inventory.gd")
const ShiftTip = preload("res://scripts/ui/shift_tip.gd")
const RhythmQTE = preload("res://scripts/qte/rhythm_qte.gd")
const QTE = preload("res://scripts/qte/qte.gd")
const QTE_SCRIPTS := {
	"timing": preload("res://scripts/qte/timing_qte.gd"),
	"sequence": preload("res://scripts/qte/sequence_qte.gd"),
	"mash": preload("res://scripts/qte/mash_qte.gd"),
	"direction": preload("res://scripts/qte/direction_qte.gd"),
}
const PANEL_Y := 262.0
const MENU_X := 56.0  # the action menu (and QTEs) start right of the corner portrait
const MENU_W := 290.0  # width of the action menu (left of the combat log)
const CANTRIPS_RIGHT := 501.0  # the cantrip icons end here, just left of the room circles
const BUTTON_H := 26.0  # action and defense buttons
# What each of the Rogue's poisons does, for the Apply Poison choice.
const COAT_BRIEFS := {"subtle": "Bursts for 3 per stack, 3 turns after the first stack.",
	"disorient": "-10% damage dealt per stack (max 5), 3 turns.", "cripple": "At 10 stacks, stunned for a turn."}
const BUTTON_FONT := 11
const BUTTON_ICON := 16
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
const GUARD_SOUNDS := {"DODGE": "dodge", "ROLL": "dodge", "EVADE": "dodge", "BLOCK": "block", "WALL": "block",
	"WARD": "block", "PARRY": "parry"}

var combat: Node
var state := {}
var _views := {}
var _field: Control
var _units_layer: Control
var _fx: FxLayer
var _banner: Label
var _hud: VBoxContainer  # top-right: "Floor 1" (+ ELITE / BOSS) over the room circles
var _gold_strip: HeroStrip      # top-left: HP and gold
var _cantrip_strip: HeroStrip   # top-right, left of the room circles
var _resource_strip: HeroStrip  # HP / Mana / Stamina, large, above the action buttons
var _portrait: HeroPortrait
var _shown_hero := -1  # uid of my hero the top strip and corner portrait follow
var _turn_bar: HBoxContainer
var _log: RichTextLabel
var _menu_title: Label
var _menu_grid: GridContainer

var _menu_timer: ProgressBar
var _overlay_layer: Control
var _acting := {}
var _defense_queue: Array = []
var _defending := false
var _queue: Array = []
var _pumping := false
var _pending_target_pick := Callable()


# ================================================================ build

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

	# The controlled hero's HP and gold top-left and cantrips top-right (left of the floor and room);
	# HP / Mana / Stamina sit above the action buttons, their portrait in the bottom-left corner
	# over the action panel (both added with it, below).
	_gold_strip = HeroStrip.new()
	_gold_strip.parts = ["hp", "gold"]
	_gold_strip.position = Vector2(4, 4)
	add_child(_gold_strip)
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
	var bag := Button.new()
	bag.icon = Art.icon("bag")
	bag.text = "Bag"
	bag.tooltip_text = "See your gear, skills, cantrips and items (I)"
	bag.add_theme_font_size_override("font_size", 8)
	bag.position = Vector2(594, 2)
	bag.focus_mode = FOCUS_NONE
	bag.pressed.connect(_open_inventory)
	add_child(bag)

	var panel := Panel.new()
	panel.position = Vector2(0, PANEL_Y)
	panel.size = Vector2(640, 360 - PANEL_Y)
	add_child(panel)
	# The menu starts right of the corner portrait.
	var menu := VBoxContainer.new()
	menu.position = Vector2(MENU_X, 5)
	menu.size = Vector2(290, 88)
	menu.add_theme_constant_override("separation", 3)
	panel.add_child(menu)
	_resource_strip = HeroStrip.new()
	_resource_strip.parts = ["resources"]
	_resource_strip.big = true
	_resource_strip.alignment = BoxContainer.ALIGNMENT_CENTER  # centered over the action buttons
	_resource_strip.custom_minimum_size.x = MENU_W
	menu.add_child(_resource_strip)
	_menu_title = Art.label("", 9, Color("f1c40f"))
	_menu_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # never spill into the log
	_menu_title.custom_minimum_size = Vector2(290, 0)
	_menu_title.size_flags_horizontal = SIZE_SHRINK_BEGIN
	menu.add_child(_menu_title)
	_menu_timer = Art.bar(Color("f1c40f"), 4)
	_menu_timer.custom_minimum_size = Vector2(290, 4)
	_menu_timer.visible = false
	menu.add_child(_menu_timer)
	_menu_grid = GridContainer.new()
	_menu_grid.columns = 3
	_menu_grid.add_theme_constant_override("h_separation", 3)
	_menu_grid.add_theme_constant_override("v_separation", 3)
	menu.add_child(_menu_grid)


	_log = RichTextLabel.new()
	_log.position = Vector2(354, 6)
	_log.size = Vector2(280, 86)
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 8)
	_log.add_theme_color_override("default_color", Color("d0c8f0"))
	panel.add_child(_log)
	# What the hovered button does, as a few short rows; it covers the log while it shows.
	_portrait = HeroPortrait.new()
	_portrait.track_run = false  # combat events drive it
	add_child(_portrait)

	_overlay_layer = Control.new()
	_overlay_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_overlay_layer.z_index = 10  # above the front row of units (z 1) and floating numbers (z 2)
	add_child(_overlay_layer)

	_update_hud()
	_set_waiting("Waiting for all players..." if Net.is_online() else "")


func _open_inventory() -> void:
	if _overlay_layer.find_child("Inventory", false, false) == null:
		var inv := Inventory.new()
		inv.name = "Inventory"
		_overlay_layer.add_child(inv)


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


## Place units in their slots. Dead enemies fade out and give up their slot.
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

## combat.gd hands every host message to this queue so they play back in order.
func push(method: String, args: Array) -> void:
	_queue.append([method, args])
	if not _pumping:
		_pump()


func _pump() -> void:
	_pumping = true
	while not _queue.is_empty():
		var item: Array = _queue.pop_front()
		await callv(item[0], item[1])
		if not is_inside_tree():
			return
	_pumping = false


func _wait(t: float) -> void:
	if t > 0.0 and is_inside_tree():
		await get_tree().create_timer(t).timeout


# ================================================================ host -> local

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
	# No turn banners: the turn order bar, the menu and the intents already say whose turn it is.
	match state.phase:
		"player_turn", "enemy_turn":
			_banner.text = ""
		"victory":
			_banner.text = "VICTORY!"
		"defeat":
			_banner.text = "DEFEAT"
	if state.phase != "player_turn":
		_acting = {}
		if state.phase in ["enemy_turn", "resolving", "skip"]:
			_set_waiting("")
	_update_hud()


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
		var need := (29.0 if now else 24.0) + (17.0 if t.round != last_round else 0.0) + (1.0 if w > 0.0 else 0.0)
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


## One portrait in the turn order bar (gold frame = acting now, red = enemy, blue = hero).
class TurnSlot extends Control:
	var _tex: Texture2D
	var _now := false
	var _enemy := false

	func setup(c: Dictionary, now: bool, tex: Texture2D) -> void:
		_tex = tex
		_now = now
		_enemy = c.team == "enemy"
		custom_minimum_size = Vector2(29, 29) if now else Vector2(24, 25)
		mouse_filter = MOUSE_FILTER_STOP

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("120f22"))
		draw_texture_rect(_tex, r.grow(-2), false)
		var col := Color("f1c40f") if _now else (Color("c0392b") if _enemy else Color("3d7cf0"))
		# Borders are drawn inside the slot so neighbours never overlap.
		var w := 3.0 if _now else 2.0
		draw_rect(r.grow(-w / 2.0), col, false, w)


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
			print("AUTOPLAY_HERO: %s skills=%s cantrips=%s bag=%s gear=%s boons=%s curses=%s gold=%d" % [
				h.name, Run.skills(h), h.cantrips, h.bag.filter(func(i): return i != ""), h.equipment, h.boons, h.curses, h.gold])
		print("AUTOPLAY_RESULT: ", "WIN" if won else "LOSS")
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()


# ================================================================ event playback & animation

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
				_float(v, "-%d" % e.amount, Color("ff6b6b"))
				_fx.burst(v.center(), Color("ff6b6b"), 6, 50.0, 0.35)
				if e.amount >= 12:
					_shake(3.0)
		"heal":
			if e.uid == _shown_hero:
				_portrait.play("heal")
			if v:
				v.shown_hp += e.amount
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
			_float(v, e.text, Color.WHITE)
			if v:
				_fx.ring(v.center(), Color.WHITE)
		"revive":
			_float(v, "REVIVED", Color("f1c40f"))
			if v:
				v.revive_anim()
				_fx.rise(v.center(), Color("f1c40f"), 12)
		"down":
			Sfx.play("death")
			if v:
				v.die()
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


## The start of an action: wind-up for attacks, the whole effect for buffs, heals and debuffs.
## Damaging actions then play one "strike" per hit.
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


## One hit of an attack: a lunge (or shot) per hit, so 1, 2 or 3 hits look different.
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


func _shake(amount: float) -> void:
	var tw := _field.create_tween()
	for i in 5:
		tw.tween_property(_field, "position", Vector2(randf_range(-amount, amount), randf_range(-amount, amount)), 0.03)
	tw.tween_property(_field, "position", Vector2.ZERO, 0.04)


# ================================================================ action menu

## The line over the menu ("Click a target", the defense prompt...); hidden while empty, so the
## HP / Mana / Stamina row sits right above the buttons.
func _set_title(text: String) -> void:
	_menu_title.text = text
	_menu_title.visible = text != ""


func _set_waiting(text: String) -> void:
	_clear_menu()
	_set_title(text)
	_menu_title.add_theme_color_override("font_color", Color("f1c40f"))


func _clear_menu() -> void:
	for c in _menu_grid.get_children():
		c.queue_free()
	_menu_grid.columns = 3
	_menu_timer.visible = false
	for v in _views.values():
		v.targetable = false
		v.lit = false


## brief: one short line shown on hover; detail: the full card (RichTip markup) while Shift is held.
## Both sit just above the button (see ShiftTip), never over it.
func _add_button(text: String, cb: Callable, disabled := false, brief := "", icon_id := "", icon_tex: Texture2D = null,
		detail := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(94, BUTTON_H)  # _fit_menu() sizes the menu's buttons so captions are never cut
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


## Guardrail: every captioned button in the menu grid gets the same width (its grid column) and
## the same font, shrunk only if a caption wouldn't fit otherwise (see Art.fit_buttons).
func _fit_menu() -> void:
	var cols: int = _menu_grid.columns
	var col_w := (MENU_W - 3.0 * (cols - 1)) / cols
	Art.fit_buttons(_menu_grid.get_children().filter(func(b): return not b.is_queued_for_deletion()), col_w, true)


## An icon-only back arrow (Esc does the same).
func _add_back_button(cb: Callable) -> Button:
	var b := _add_button("", cb, false, "Back (Esc)", "i_back")
	b.custom_minimum_size = Vector2(34, BUTTON_H)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN  # don't stretch to the grid column
	return b



## A cost on the right of a button: a blue (Mana) or green (Stamina) bauble, or a wing (Dodges
## left), and the number.
func _add_badge(b: Button, icon_id: String, amount: int) -> void:
	var col: Color = {"i_stamina": Color("c8e86b"), "i_dodges": Color("d8f4ff")}.get(icon_id, Color("a8ccff"))
	var badge := Art.icon_label(icon_id, str(amount), BUTTON_FONT - 2, col)
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.alignment = BoxContainer.ALIGNMENT_END
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.anchor_bottom = 1.0
	badge.offset_left = -30
	badge.offset_right = -5
	b.add_child(badge)
	b.set_meta("badge_w", 28.0)


func _focus_first() -> void:
	for c in _menu_grid.get_children():
		if c is Button and not c.disabled and not c.is_queued_for_deletion():
			c.grab_focus.call_deferred()
			return


func _menu_header() -> void:
	# No "Your turn": the menu showing up says so. The name is under the corner portrait.
	_set_title("")



func _show_root_menu() -> void:
	_clear_menu()
	_menu_header()
	var c := _acting
	_add_button("Skills", _show_list.bind("skill"), false, "Your attacks and tricks.", "i_skill", null, "\n".join([
		"Skills\tAction", "~From your class and your weapon", "Cost: physical skills cost {sta}, magical ones {mana}",
		"QTE: every skill plays one. Perfect hits harder; a Miss does nothing, but the cost is still spent."]))
	# No counts here (and never greyed out): open the list to see what you have left.
	_add_button("Cantrips", _show_list.bind("cantrip"), false, "Free tricks, once per fight.", "i_cantrip", null, "\n".join([
		"Cantrips\tAction", "~Free, once per fight each", "QTE: none, they always work.",
		"More drop from fights and are sold in shops."]))
	_add_button("Items", _show_list.bind("item"), false, "Free, single use.", "i_item", null, "\n".join([
		"Items\tAction", "~Free, single use", "QTE: none, they always work.", "Find more in loot and shops."]))
	# Out of everything (no affordable skill, cantrip or item): the only way on is to wait.
	if not (c.skills + c.cantrips + c.items).any(func(id): return Rules.can_use(c, id)):
		_add_button("Wait", _do_wait, false, "Skip your turn.", "i_rest", null, "\n".join([
			"Wait\tAction", "~Nothing else can be used right now.", "Your {sta} and {mana} refill at the start of the next fight."]))
	# Revive only matters with allies (co-op): a lone hero never sees it.
	if Rules.team(state, "party", false).size() > 1:
		var downed := Rules.valid_targets(state, c, "downed_ally")
		_add_button("Revive", _show_revive, downed.is_empty(), "Bring a fallen ally back.", "i_revive", null, "\n".join([
			"Revive\tAction", "~Once per ally per fight", "On Success: they get up with 1 {hp}.", "QTE: button mash"]))
	_fit_menu()
	_focus_first()


func _show_list(kind: String) -> void:
	_clear_menu()
	_menu_header()
	var c := _acting
	var ids: Array = {"skill": c.skills, "cantrip": c.cantrips, "item": c.items}[kind]
	var seen := {}
	for id in ids:
		if seen.has(id):
			continue
		seen[id] = true
		var a := Data.ability(id)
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
		var b := _add_button(label, _choose_ability.bind(id), not Rules.can_use(c, id), brief, "", Art.ability_icon(id),
			Rules.ability_tooltip(id, c))
		# Icon, name on the left, cost badge on the right.
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", BUTTON_FONT - 1)
		if a.cost > 0:
			_add_badge(b, "i_stamina" if Data.cost_res(a) == "stamina" else "i_mana", a.cost)
	_add_back_button(_show_root_menu)
	_fit_menu()
	if ids.is_empty():
		_set_title({"skill": "You have no skills.", "cantrip": "You hold no cantrips.", "item": "Your bag has no items."}[kind])
	_focus_first()


func _choose_ability(id: String) -> void:
	var a := Data.ability(id)
	if a.has("coat"):
		_show_coats(id)
	elif a.target in ["enemy", "ally"]:
		_show_targets(Rules.valid_targets(state, _acting, a.target), _commit_ability.bind(id), _show_list.bind(a.kind))
	else:
		_commit_ability(-1, id)


## Apply Poison: pick which poison to coat the weapon with.
func _show_coats(id: String) -> void:
	_clear_menu()
	_set_title("Choose a poison")
	var a := Data.ability(id)
	for poison in a.coat:
		var st: Dictionary = Data.STATUSES[poison]
		_add_button(st.coat, _commit_ability.bind(-1, id, poison), false, COAT_BRIEFS.get(poison, ""), "s_" + poison, null,
			"%s\tPoison\n%s\n~Melee hits add a stack; Poison Blade adds 2." % [st.coat, COAT_BRIEFS.get(poison, "")])
	_add_back_button(_show_list.bind("skill"))
	_fit_menu()
	_focus_first()


func _show_revive() -> void:
	_show_targets(Rules.valid_targets(state, _acting, "downed_ally"), _commit_revive, _show_root_menu)


func _show_targets(uids: Array, on_pick: Callable, on_back: Callable) -> void:
	# No buttons: click a highlighted monster or hero (the back arrow or Esc cancels).
	_clear_menu()
	_set_title("Click a target")
	for uid in uids:
		_views[uid].targetable = true
	_add_back_button(on_back)
	_pending_target_pick = on_pick
	_focus_first()


func _on_unit_clicked(uid: int) -> void:
	var v: UnitView = _views.get(uid)
	if v and v.targetable and _pending_target_pick.is_valid():
		_pending_target_pick.call(uid)


func _commit_ability(target: int, id: String, variant := "") -> void:
	var a := Data.ability(id)
	var actor := _acting
	_pending_target_pick = Callable()
	_set_waiting("%s: %s!" % [actor.name, a.name])
	var v: UnitView = _views.get(actor.uid)
	if v:
		v.set_pose(_pose_for(a), Art.ability_icon(id) if a.kind == "item" else null, FX_COLORS.get(a.get("fx", ""), Color.WHITE))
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
	action_chosen.emit({"uid": actor.uid, "action": "ability", "ability": id, "target": target, "quality": q, "variant": variant})


## How a hero stands while playing an ability's QTE.
func _pose_for(a: Dictionary) -> String:
	match a.kind:
		"item": return "item"
		"cantrip": return "cantrip"
	return "cast" if a.get("stat", "") == "matk" or a.get("fx", "") in ["magic", "fire", "frost"] else "ready"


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


func _do_wait() -> void:
	var actor := _acting
	_set_waiting("%s waits." % actor.name)
	action_chosen.emit({"uid": actor.uid, "action": "wait", "quality": 1})


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		_open_inventory()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not _acting.is_empty() and _menu_grid.get_child_count() > 0:
		_pending_target_pick = Callable()
		_show_root_menu()
		get_viewport().set_input_as_handled()


func _autoplay_turn() -> void:
	await get_tree().create_timer(0.3).timeout
	var c := _acting
	if c.is_empty():
		return
	var downed := Rules.valid_targets(state, c, "downed_ally")
	if not downed.is_empty() and randf() < 0.7:
		_commit_revive(downed[0])
		return
	var options: Array = (c.skills + c.cantrips + c.items).filter(func(id): return Rules.can_use(c, id))
	if options.is_empty():
		_do_wait()
		return
	var id: String = options.pick_random()
	var a := Data.ability(id)
	var target := -1
	if a.target in ["enemy", "ally"]:
		target = Rules.valid_targets(state, c, a.target).pick_random()
	_commit_ability(target, id, a.coat.pick_random() if a.has("coat") else "")


# ================================================================ defense

func _process_defense_queue() -> void:
	_defending = true
	while not _defense_queue.is_empty():
		var entry: Dictionary = _defense_queue.pop_front()
		await _defend(entry.intent, entry.uid)
		if not is_inside_tree():
			return
	_defending = false


func _defend(intent: Dictionary, uid: int) -> void:
	var target := Rules.find(state, uid)
	var attacker := Rules.find(state, intent.attacker)
	var action: Dictionary = intent.action
	var hits: int = intent.beats.size()
	var force: String = intent.get("force", "normal")
	var dtype: String = action.get("dtype", "physical")
	var options: Array = target.get("defenses", Data.BASE_DEFENSES)
	# The reaction prompt lives in the bottom action panel so the battlefield stays visible.
	_clear_menu()
	_menu_grid.columns = 2  # two wide columns so names and cost badges fit
	var shape := "%d %s %s hit%s" % [hits, force, dtype, "" if hits == 1 else "s"]
	if action.target == "all":
		shape += ", hits everyone"
	_set_title("!! %s: %s!" % [action.name, shape])
	_menu_title.add_theme_color_override("font_color", Color("ff8a80"))
	var per := int(round(Rules.expected_damage(attacker, target, Rules.action_stat(action), action.get("power", 1.0), 1.0)))
	var incoming := "Incoming: ~%d %s%s." % [per, dtype, " x%d hits" % hits if hits > 1 else ""]
	if hits > 1:
		incoming += " Many hits: Block beats Dodge."
	elif force == "heavy":
		incoming += " Heavy: easy to dodge."
	elif force == "light":
		incoming += " Light: hard to dodge."
	var buttons := []
	for i in options.size():
		var key: String = options[i]
		var d: Dictionary = Data.DEFENSES[key]
		var affordable := Rules.can_defend(target, key)
		# Hover: the one-line how; Shift: the full card (what it blocks, against this attack).
		var detail: Array = ["%s\tDefense" % d.name, d.desc]
		if d.has("block"):
			var def_stat := Rules.stat(target, "def")
			detail.append("Blocks: %s of each hit (Perfect %s)" % [Rules.pct(Rules.block_share(d, def_stat, 1, dtype)),
				Rules.pct(Rules.block_share(d, def_stat, 2, dtype))])
		detail.append("")
		detail.append("~" + incoming)
		var brief: String = d.short
		if not affordable:
			brief = "No {dodge} left this fight." if d.get("charge", false) else "Not enough %s." % ("{sta}" if d.has("stamina_cost") else "{mana}")
		var b := _add_button(d.name, func(): _choice_made.emit(key), not affordable, brief, "i_" + key, null, "\n".join(detail))
		b.custom_minimum_size.x = 143
		# The cost sits on the right like a skill's Mana cost: a green (Stamina) or blue (Mana) bauble.
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if d.has("stamina_cost"):
			_add_badge(b, "i_stamina", d.stamina_cost)
		elif d.has("mana_cost"):
			_add_badge(b, "i_mana", d.mana_cost)
		elif d.get("charge", false):
			_add_badge(b, "i_dodges", target.get("dodges", 0))  # Dodges left this fight
		buttons.append(b)
	var affordable_any: bool = options.any(func(k): return Rules.can_defend(target, k))
	if not affordable_any:
		# Nothing affordable: brace and take the hit (otherwise single player, with no timer, would wait forever).
		var brace := _add_button("Brace", func(): _choice_made.emit("none"), false, "Take the hit in full.", "i_block", null,
			"Brace\tDefense\nNo cost: you take every hit in full.\n\n~" + incoming)
		brace.custom_minimum_size.x = 143
		brace.alignment = HORIZONTAL_ALIGNMENT_LEFT
		buttons.append(brace)
	_fit_menu()
	# Only co-op has a time limit (so one player can't stall the others); single player waits.
	var timed := Net.is_online()
	_menu_timer.max_value = Data.DEFENSE_CHOICE_TIME
	_menu_timer.value = Data.DEFENSE_CHOICE_TIME
	_menu_timer.visible = timed
	# Focus Dodge vs single hits, Block vs many (or the first one the hero can afford).
	var order: Array = [1, 0] if hits > 1 else [0, 1]
	order.append_array(range(2, buttons.size()))
	for i in order:
		if not buttons[i].disabled:
			buttons[i].grab_focus.call_deferred()
			break

	var picker := _DefensePicker.new()
	picker.ui = self
	picker.bar = _menu_timer
	picker.timed = timed
	add_child(picker)
	if Net.autoplay:
		var allowed: Array = options.filter(func(k): return Rules.can_defend(target, k))
		var auto_pick: String = allowed.pick_random() if not allowed.is_empty() else "none"
		get_tree().create_timer(0.4).timeout.connect(func(): _choice_made.emit(auto_pick))

	var choice: String = await _choice_made
	picker.queue_free()
	if not is_inside_tree():
		return
	_menu_title.add_theme_color_override("font_color", Color("f1c40f"))
	_set_waiting("%s: %s!" % [target.name, Data.DEFENSES[choice].name if choice != "none" else "Brace"])
	var results: Array = []
	if choice != "none":
		var hero_v: UnitView = _views.get(uid)
		var foe_v: UnitView = _views.get(attacker.uid)
		if hero_v:
			hero_v.set_pose(choice)
		var q: Control = RhythmQTE.new()
		q.configure(choice, intent.beats, force, Rules.stat(target, "def"))
		q.setup(action.get("speed", 1.0) * Run.qte_speed(uid), "%s - %s vs %s!" % [target.name, Data.DEFENSES[choice].name, action.name])
		# The attacker swings on every beat and the hero reacts to every judged note.
		q.beat.connect(func(_i):
			if is_instance_valid(foe_v):
				foe_v.lunge(foe_v.face_dir() * (30.0 if force == "heavy" else 18.0), force == "heavy"))
		q.judged.connect(func(_i, quality):
			if is_instance_valid(hero_v):
				hero_v.react(choice, quality)
				if quality > 0 and choice in ["parry", "block", "shield_wall"]:
					_fx.burst(hero_v.center() + Vector2(hero_v.face_dir() * 14.0, 0), Color.WHITE, 6, 50.0, 0.25)
				elif quality > 0 and choice == "ward":
					_fx.ring(hero_v.center(), Color("b267d6")))
		_stage_qte(q, [uid, attacker.uid])
		await q.finished
		results = q.results
		q.queue_free()
		if is_instance_valid(hero_v):
			hero_v.clear_pose()
	defense_chosen.emit({"serial": intent.serial, "uid": uid, "defense": choice, "results": results})
	_set_waiting("Bracing...")


## Counts down the defense choice (co-op only). Defenses are picked by clicking (no hotkeys).
class _DefensePicker extends Node:
	var ui: Node
	var bar: ProgressBar
	var timed := true         # false in single player: no time limit
	var _left := Data.DEFENSE_CHOICE_TIME
	var _done := false

	func _process(delta: float) -> void:
		if _done or not timed:
			return
		_left -= delta
		bar.value = _left
		if _left <= 0.0:
			_done = true
			ui._choice_made.emit("none")

	func _exit_tree() -> void:
		_done = true


# ================================================================ rewards

func _reward_block(h: Dictionary, r: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var choice := {"hero": h.id, "gear": "", "cantrip": "skip", "replace": "", "evolve": ""}
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(Art.label(h.name, 10, Color("f1c40f")))
	head.add_child(Art.icon_label("i_gold", "+%d" % r.gold, 9, Color("f1c40f")))
	if r.item != "":
		var rarity: String = Data.ITEM_RARITY.get(r.item, "common")
		var found := Art.icon_label("i_item", "Found %s (%s)" % [Data.ability(r.item).name, rarity], 9, Art.RARITY_COLORS[rarity])
		found.get_child(0).texture = Art.item_icon(r.item)
		found.mouse_filter = MOUSE_FILTER_STOP
		RichTip.attach(found, Rules.ability_tooltip(r.item, Run.stats(h)))
		head.add_child(found)
	else:
		head.add_child(Art.label("No item dropped.", 8, Color("8a80c0")))
	box.add_child(head)
	var done := Button.new()
	var needs := []  # choices that must be made before Done
	if not r.gear.is_empty():
		box.add_child(Art.label("Gear drop - pick one (or skip):", 8, Color("b0a8e0")))
		box.add_child(_choice_row(r.gear.map(func(id): return {"id": id, "text": Data.EQUIPMENT[id].name,
			"icon": Art.item_icon(id), "tip": Rules.gear_tooltip(id)}), func(id): choice.gear = id, true, Vector2(80, 46)))
	if r.cantrip != "":
		var a := Data.ability(r.cantrip)
		var full: bool = h.cantrips.size() >= Data.MAX_CANTRIPS
		var opts: Array = []
		var stats := Run.stats(h)
		if full:
			box.add_child(Art.label("Cantrip found: %s. You hold %d already - forget one to learn it, or skip:" % [a.name, Data.MAX_CANTRIPS], 8, Color("7fd8e8")))
			for old in h.cantrips:
				opts.append({"id": old, "text": "Forget %s" % Data.ability(old).name, "icon": Art.ability_icon(old),
					"tip": Rules.ability_tooltip(old, stats)})
		else:
			box.add_child(Art.label("Cantrip found: %s" % a.name, 8, Color("7fd8e8")))
			opts.append({"id": "", "text": "Learn %s" % a.name, "icon": Art.ability_icon(r.cantrip),
				"tip": Rules.ability_tooltip(r.cantrip, stats)})
		var row := _choice_row(opts, func(id):
			choice.cantrip = "take"
			choice.replace = id, true, Vector2(80, 46))
		RichTip.attach(row, Rules.ability_tooltip(r.cantrip, stats))
		box.add_child(row)
	if not r.evolve.is_empty():
		var from := Data.ability(r.evolve.skill)
		box.add_child(Art.label("Evolve %s into:" % from.name, 9, Color("d08cff")))
		var user := Run.stats(h)
		user.max_hp = user.hp
		box.add_child(_choice_row(r.evolve.options.map(func(id): return {"id": id, "text": Data.ability(id).name,
			"icon": Art.ability_icon(id), "tip": Rules.ability_tooltip(id, user)}),
			func(id):
				choice.evolve = id
				done.disabled = false, false, Vector2(96, 46)))
		needs.append("evolve")
	done.text = "Done"
	done.disabled = not needs.is_empty()
	done.pressed.connect(func():
		done.disabled = true
		done.text = "Collected" if not Net.is_online() else "Waiting for others..."
		for c in box.get_children():
			_disable_all(c)
		reward_chosen.emit(choice))
	box.add_child(done)
	if Net.autoplay:
		_auto_reward.call_deferred(h, r, choice, done)
	return box


func _auto_reward(h: Dictionary, r: Dictionary, choice: Dictionary, done: Button) -> void:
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


func _disable_all(n: Node) -> void:
	if n is Button:
		n.disabled = true
	for c in n.get_children():
		_disable_all(c)


## A row of toggle buttons; on_pick(id) runs when one is chosen. skippable adds a "Skip" button.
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

## The hero's own action QTE (skill, Revive). hero_uid: whose DEX and boons/curses
## (Lucky Star, Jinxed) change the QTE speed.
## lit: the units that stay bright over the darkened screen (the hero and their target).
func _run_qte(kind: String, spd: float, caption: String, hero_uid: int, lit: Array = []) -> int:
	var q: Control = QTE_SCRIPTS.get(kind, QTE_SCRIPTS.timing).new()
	q.setup(spd * Run.qte_speed(hero_uid) * Run.dex_qte_speed(hero_uid), caption)
	_stage_qte(q, [hero_uid] + lit)
	var quality: int = await q.finished
	q.queue_free()
	return quality


## Shows a QTE big and centered over a darkened screen; the units in `lit` (and the effects layer)
## are raised over the dark backdrop so their animations stay visible, until the QTE goes away.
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
		for strip in [_gold_strip, _cantrip_strip, _resource_strip]:
			strip.show_hero(shown.uid, shown)
		_portrait.show_hero(shown.uid)


func _log_line(bbcode: String) -> void:
	_log.append_text(Art.rich(bbcode) + "\n")  # {mana}, {hp}, {s:poison}... as inline icons
	if Net.autoplay:
		print("[combat] ", Art.words(bbcode))


## Floating text over a unit; {mana} / {sta} show as baubles.
func _float(v: Control, text: String, color: Color) -> void:
	if v == null:
		return
	var l := Art.rich_label("[center]%s[/center]" % text, 12, color)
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

## Tiny pixel particle system for hit sparks, magic bursts, heals and smoke.
class FxLayer extends Control:
	var _parts: Array = []   # {"p", "v", "life", "max", "c", "s", "g"}
	var _shots: Array = []   # {"a", "b", "t", "dur", "c", "kind"}
	var _slashes: Array = [] # {"p", "t"}
	var _rings: Array = []   # {"p", "t", "c"}

	func burst(pos: Vector2, color: Color, count: int, spd: float, life: float) -> void:
		for i in count:
			var dir := Vector2.from_angle(randf() * TAU)
			_parts.append({"p": pos, "v": dir * spd * randf_range(0.4, 1.0), "life": life, "max": life,
				"c": color, "s": randf_range(1.5, 3.0), "g": 60.0})

	func rise(pos: Vector2, color: Color, count: int) -> void:
		for i in count:
			_parts.append({"p": pos + Vector2(randf_range(-14, 14), randf_range(-4, 12)), "v": Vector2(0, -randf_range(20, 45)),
				"life": 0.8, "max": 0.8, "c": color, "s": 2.0, "g": 0.0})

	func puff(pos: Vector2, color: Color) -> void:
		for i in 14:
			_parts.append({"p": pos, "v": Vector2.from_angle(randf() * TAU) * randf_range(10, 35), "life": 0.7, "max": 0.7,
				"c": color, "s": randf_range(3.0, 5.0), "g": -10.0})

	func ring(pos: Vector2, color: Color) -> void:
		_rings.append({"p": pos, "t": 0.0, "c": color})

	func slash(pos: Vector2, variant := 0) -> void:
		_slashes.append({"p": pos, "t": 0.0, "flip": variant % 2 == 1})

	func projectile(a: Vector2, b: Vector2, color: Color, dur: float, kind: String) -> void:
		_shots.append({"a": a, "b": b, "t": 0.0, "dur": dur, "c": color, "kind": kind})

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

class UnitView extends Control:
	signal clicked(uid: int)

	const _R = preload("res://scripts/combat/combat_rules.gd")
	const INTENT_SIZE := 16.0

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
	var _hp_bar: ProgressBar
	var _mana_bar: ProgressBar
	var _stamina_bar: ProgressBar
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
			# Extra frames only for the built-in art (a replacement PNG wouldn't match them).
			var own_png := ResourceLoader.exists(Art.SPRITE_DIR + c.kind + ".png")
			var frame_ids: Array = {"flap": [c.kind, c.kind + "_flap"], "tongue": [c.kind + "_tongue_a", c.kind + "_tongue_b"]}.get(_idle, [])
			if not own_png and not frame_ids.is_empty() and frame_ids.all(func(id): return id == c.kind or Art.SPRITES.has(id)):
				_frames = frame_ids.map(func(id): return Art.sprite(id))
		var name_label := _outlined(c.name, 8, Color("eeeaff"))
		name_label.position = Vector2(0, px)
		name_label.size = Vector2(84, 10)
		add_child(name_label)
		# Bars: HP, then (heroes) Mana and Stamina, each with its "X/Y" inside it.
		var y := px + 11.0
		_hp_bar = _make_bar(Art.HP_COLOR, y, 9, 7)
		y += 10.0
		if c.team == "party":
			_mana_bar = _make_bar(Art.MANA_COLOR, y, 8, 7)
			y += 9.0
			_stamina_bar = _make_bar(STAMINA_COLOR, y, 8, 7)
			y += 9.0
		_down_label = _outlined("DOWN", 7, Color("ff8a80"))
		_down_label.position = Vector2(0, px + 9)
		_down_label.size = Vector2(84, 10)
		_down_label.visible = false
		add_child(_down_label)
		# Statuses and passives: icons under the bars, clear of the intent above the head.
		_status_row = HBoxContainer.new()
		_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_status_row.add_theme_constant_override("separation", 1)
		_body = _body_rect(tex)
		_head_y = _body.position.y
		_status_row.position = Vector2(0, y + 1.0)
		_status_row.size = Vector2(84, 9)
		add_child(_status_row)
		if c.team == "enemy":
			# The intent sits above the statuses with its icon centered over the monster's head
			# (the damage number to its right).
			_intent_box = HBoxContainer.new()
			_intent_box.add_theme_constant_override("separation", 2)
			_intent_box.position = Vector2(42 - INTENT_SIZE / 2.0, _head_y - 3 - INTENT_SIZE)
			_intent_box.size = Vector2(84 - (42 - INTENT_SIZE / 2.0), INTENT_SIZE)
			_intent_box.alignment = BoxContainer.ALIGNMENT_BEGIN
			add_child(_intent_box)
			_intent_icon = TextureRect.new()
			_intent_icon.custom_minimum_size = Vector2(INTENT_SIZE, INTENT_SIZE)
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
			_intent_box.add_child(_intent_value)
		shown_hp = c.hp

	## The sprite's visible pixels within the view (its texture is scaled into a _px square; short
	## monsters like slimes have empty rows above them).
	func _body_rect(tex: Texture2D) -> Rect2:
		var full := Rect2((84 - _px) / 2.0, 0, _px, _px)
		var img := tex.get_image()
		if img == null:
			return full
		var k := minf(_px / float(img.get_width()), _px / float(img.get_height()))
		var origin := full.position + (full.size - Vector2(img.get_size()) * k) / 2.0
		var used := img.get_used_rect()
		return Rect2(origin + Vector2(used.position) * k, Vector2(used.size) * k)

	## Only the sprite itself (plus a small margin) can be hovered or clicked, never the empty
	## space around it, and a fallen monster can't be at all (it fades out but stays in the tree).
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

	func _set_intent_glow(on: bool) -> void:
		_intent_glow = on
		var tw := _intent_icon.create_tween().set_parallel()
		tw.tween_property(_intent_icon, "scale", Vector2.ONE * (1.2 if on else 1.0), 0.1)
		tw.tween_property(_intent_icon, "self_modulate", Color(1.7, 1.6, 1.2) if on else Color.WHITE, 0.1)
		queue_redraw()

	const STAMINA_COLOR := Color("6fbf3a")

	## A 60 px wide bar under the sprite with its "X/Y" always drawn inside it.
	func _make_bar(color: Color, y: float, h: int, font_size: int) -> ProgressBar:
		var b := Art.bar(color, h)
		b.position = Vector2(12, y)
		b.size = Vector2(60, h)
		b.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(b)
		var t := BarText.new()
		t.font_size = font_size
		t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		b.add_child(t)
		return b

	func _set_hovered(on: bool) -> void:
		_hovered = on
		if targetable or not on:
			lit = on  # spotlight the unit you're about to click as a target

	func _set_bar(b: ProgressBar, value: int, max_value: int) -> void:
		b.max_value = max_value
		b.value = value
		var t: BarText = b.get_child(0)
		t.text = "%d/%d" % [value, max_value]
		t.queue_redraw()

	func _outlined(text: String, sz: int, color: Color) -> Label:
		var l := Art.label(text, sz, color)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 2)
		l.mouse_filter = MOUSE_FILTER_IGNORE
		return l

	func center() -> Vector2:
		return position + Vector2(42, _px * 0.55)

	func refresh(c: Dictionary) -> void:
		shown_hp = c.hp
		_set_bar(_hp_bar, c.hp, c.max_hp)
		if _mana_bar:
			_set_bar(_mana_bar, c.mana, c.max_mana)
			_set_bar(_stamina_bar, c.get("stamina", 0), c.get("max_stamina", 0))
		_down_label.visible = not c.alive
		for ch in _status_row.get_children():
			ch.queue_free()
		_status_row.visible = c.alive or c.team == "party"  # fallen monsters show (and catch) nothing
		# Passives first (they never run out: a monster's traits, a hero's class passive), then statuses.
		var passives: Array = Data.MONSTERS.get(c.kind, {}).get("passives", []) if c.team == "enemy" else []
		if c.team == "party" and Data.CLASSES.get(c.kind, {}).has("passive"):
			passives = [Data.CLASSES[c.kind].passive]
		for pas in passives:
			var p_icon := TextureRect.new()
			p_icon.texture = Art.sprite("p_" + pas.id if pas.has("id") and Art.SPRITES.has("p_" + pas.id) else "s_passive")
			p_icon.custom_minimum_size = Vector2(8, 8)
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
			icon.custom_minimum_size = Vector2(8, 8)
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
				var l := _outlined(n, 6, Color.WHITE)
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

	## +1 = facing right (enemies), -1 = facing left (heroes).
	func face_dir() -> float:
		return -1.0 if position.x > 320.0 else 1.0

	# ---- poses while a QTE is being played
	func set_pose(p: String, icon: Texture2D = null, color := Color.WHITE) -> void:
		clear_pose()
		pose = p
		_pose_color = color
		var base := (84 - _px) / 2.0
		match p:
			"ready":
				create_tween().tween_property(_sprite, "position:x", base + face_dir() * 4.0, 0.15)
				_sprite.rotation = face_dir() * 0.08
			"dodge", "combat_roll":
				_sprite.scale = Vector2(1.08, 0.9)
		var tex: Texture2D = icon
		if tex == null:
			tex = {"block": Art.sprite("i_block"), "shield_wall": Art.sprite("i_shield_wall"),
				"parry": Art.sprite("i_parry"), "counter": Art.sprite("i_parry")}.get(p, null)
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

	func clear_pose() -> void:
		pose = ""
		_sprite.rotation = 0.0 if not _dead else _sprite.rotation
		_sprite.scale = Vector2.ONE
		create_tween().tween_property(_sprite, "position:x", (84 - _px) / 2.0, 0.1)
		if is_instance_valid(_pose_icon):
			_pose_icon.queue_free()
		_pose_icon = null
		queue_redraw()

	## React to one judged defense note.
	func react(defense: String, q: int) -> void:
		var base := (84 - _px) / 2.0
		if q == 0:
			hit_flash()
			return
		match defense:
			"dodge", "combat_roll":
				# Hop back out of the way (a roll spins too).
				var tw := create_tween()
				tw.tween_property(_sprite, "position:x", base - face_dir() * 18.0, 0.1).set_trans(Tween.TRANS_QUAD)
				tw.parallel().tween_property(_sprite, "position:y", -8.0, 0.1)
				if defense == "combat_roll":
					tw.parallel().tween_property(_sprite, "rotation", -face_dir() * TAU, 0.2)
				tw.tween_property(_sprite, "position:x", base, 0.18)
				tw.parallel().tween_property(_sprite, "position:y", 0.0, 0.18)
				tw.tween_callback(func(): _sprite.rotation = 0.0)
			"block", "shield_wall", "parry", "counter":
				var tw := create_tween()
				tw.tween_property(_sprite, "position:x", base - face_dir() * 4.0, 0.05)
				tw.tween_property(_sprite, "position:x", base, 0.1)
				if is_instance_valid(_pose_icon):
					_pose_icon.modulate = Color(3, 3, 2)
					create_tween().tween_property(_pose_icon, "modulate", Color.WHITE, 0.25)
			"ward":
				_pose_color = Color(2, 1.5, 2.5)
				create_tween().tween_property(self, "_pose_color", Color.WHITE, 0.3)

	# ---- animations
	## y of the unit's feet within the view (where it stands on the floor; flyers hover above it).
	func feet_y() -> float:
		return _px + (FLY_HEIGHT if flying else 0.0)

	## Lunges stay level along the floor; flyers swoop down to strike and fly back up.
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

	func windup() -> void:
		_reset_idle()
		_lock = 0.4
		var tw := create_tween()
		tw.tween_property(_sprite, "scale", Vector2(1.08, 0.92), 0.15)
		tw.tween_property(_sprite, "scale", Vector2.ONE, 0.2)

	func cast_glow(color: Color) -> void:
		_sprite.self_modulate = color.lightened(0.5) * 1.6
		create_tween().tween_property(_sprite, "self_modulate", Color.WHITE, 0.35)

	func hit_flash() -> void:
		_hp_bar.value = shown_hp
		var tw := _sprite.create_tween()
		_sprite.self_modulate = Color(3, 1, 1)
		tw.tween_property(_sprite, "self_modulate", Color.WHITE, 0.3)
		var base := (84 - _px) / 2.0
		var shake := create_tween()
		for i in 4:
			shake.tween_property(_sprite, "position:x", base + randf_range(-3, 3), 0.04)
		shake.tween_property(_sprite, "position:x", base, 0.04)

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

	func revive_anim() -> void:
		_dead = false
		_sprite.rotation = 0.0
		_sprite.modulate = Color.WHITE
		cast_glow(Color("f1c40f"))

	func appear() -> void:
		_lock = 0.35
		modulate.a = 0.0
		_sprite.scale = Vector2(0.4, 0.4)
		var tw := create_tween().set_parallel()
		tw.tween_property(self, "modulate:a", 1.0, 0.3)
		tw.tween_property(_sprite, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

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

	## One frame of the unit's idle loop. Each unit starts at its own phase, so a group of the same
	## monster never moves in sync.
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

	## Back to the plain standing sprite (before an attack or wind-up).
	func _reset_idle() -> void:
		if _idle == "":
			return
		_sprite.texture = _base_tex
		_sprite.rotation = 0.0
		_sprite.scale = Vector2.ONE

	func _draw() -> void:
		if not (_dead and _intent_box):
			# Shadow on the floor, under the feet (or under a flyer, smaller the higher it is).
			draw_set_transform(Vector2(42, feet_y() - 1), 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, _px * (0.26 if flying else 0.36), Color(0, 0, 0, 0.3 if flying else 0.4))
			draw_set_transform(Vector2.ZERO)
		var feet := Vector2(42, _px - 2)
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
			var c := _intent_box.position + Vector2(INTENT_SIZE, INTENT_SIZE) / 2.0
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

	## An ellipse of light on the floor around the unit's feet (filled when brightly lit).
	func _floor_ring(color: Color, alpha: float, filled: bool) -> void:
		draw_set_transform(Vector2(42, feet_y() - 1), 0.0, Vector2(1.0, 0.32))
		if filled:
			draw_circle(Vector2.ZERO, _px * 0.5, Color(color, 0.3))
		draw_arc(Vector2.ZERO, _px * 0.5, 0, TAU, 32, Color(color, alpha), 3.0)
		draw_set_transform(Vector2.ZERO)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(uid)


## The "X/Y" inside a battlefield bar: white with a black outline (reads on red, blue and green),
## its digits centered on the bar itself (a Label's line box is taller than these thin bars).
class BarText extends Control:
	var text := ""
	var font_size := 6

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := get_theme_default_font()
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		# Digits are about cap height (0.72 em for the default font): put that band in the middle.
		var pos := Vector2(roundf((size.x - w) / 2.0), roundf((size.y + font_size * 0.72) / 2.0))
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
