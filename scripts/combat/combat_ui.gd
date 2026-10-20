extends Control
## Combat presentation + local input. Never changes game state itself: it renders host
## snapshots and emits the local player's choices (with QTE results) back to combat.gd.

signal action_chosen(payload: Dictionary)
signal defense_chosen(payload: Dictionary)
signal reward_chosen(payload: Dictionary)
signal leave_pressed
signal _choice_made(choice: String)

const Rules = preload("res://scripts/combat/combat_rules.gd")
const QTE_SCRIPTS := {
	"timing": preload("res://scripts/qte/timing_qte.gd"),
	"sequence": preload("res://scripts/qte/sequence_qte.gd"),
	"mash": preload("res://scripts/qte/mash_qte.gd"),
	"direction": preload("res://scripts/qte/direction_qte.gd"),
}
const QTE_SIZE := Vector2(280, 96)
const PANEL_Y := 262.0
const UNIT_W := 84.0
# Top-center of each enemy unit by group size (party is mirrored on the right).
const SLOTS := {
	1: [Vector2(160, 70)],
	2: [Vector2(190, 50), Vector2(100, 140)],
	3: [Vector2(195, 30), Vector2(105, 95), Vector2(195, 160)],
	4: [Vector2(195, 26), Vector2(105, 80), Vector2(195, 136), Vector2(105, 172)],
}

var combat: Node
var state := {}
var _views := {}
var _units_layer: Control
var _banner: Label
var _hud: Label
var _log: RichTextLabel
var _menu_title: Label
var _menu_grid: GridContainer
var _menu_desc: Label
var _menu_timer: ProgressBar
var _overlay_layer: Control
var _acting := {}
var _menu_stack: Array = []
var _defense_queue: Array = []
var _defending := false


# ================================================================ build

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = Art.backdrop(Run.floor_num)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)

	_units_layer = Control.new()
	_units_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_units_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_units_layer)

	_hud = Art.label("", 8, Color("b0a8e0"))
	_hud.position = Vector2(6, 4)
	add_child(_hud)
	_banner = Art.label("", 11, Color("f1c40f"))
	_banner.position = Vector2(120, 4)
	_banner.size = Vector2(400, 16)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_banner)

	var panel := Panel.new()
	panel.position = Vector2(0, PANEL_Y)
	panel.size = Vector2(640, 360 - PANEL_Y)
	add_child(panel)
	var menu := VBoxContainer.new()
	menu.position = Vector2(8, 6)
	menu.size = Vector2(330, 86)
	menu.add_theme_constant_override("separation", 3)
	panel.add_child(menu)
	_menu_title = Art.label("", 9, Color("f1c40f"))
	menu.add_child(_menu_title)
	_menu_grid = GridContainer.new()
	_menu_grid.columns = 3
	_menu_grid.add_theme_constant_override("h_separation", 3)
	_menu_grid.add_theme_constant_override("v_separation", 3)
	menu.add_child(_menu_grid)
	_menu_desc = Art.label("", 8, Color("b0a8e0"))
	_menu_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	_menu_desc.custom_minimum_size = Vector2(320, 0)
	menu.add_child(_menu_desc)
	_menu_timer = Art.bar(Color("f1c40f"), 4)
	_menu_timer.custom_minimum_size = Vector2(320, 4)
	_menu_timer.visible = false
	menu.add_child(_menu_timer)

	_log = RichTextLabel.new()
	_log.position = Vector2(346, 6)
	_log.size = Vector2(288, 86)
	_log.scroll_following = true
	_log.add_theme_font_size_override("normal_font_size", 8)
	_log.add_theme_color_override("default_color", Color("d0c8f0"))
	panel.add_child(_log)

	_overlay_layer = Control.new()
	_overlay_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_overlay_layer)

	_update_hud()
	_set_waiting("Waiting for all players...")


func _build_views() -> void:
	for c in state.combatants:
		var team_list := Rules.team(state, c.team, false)
		var idx := team_list.find(c)
		var slots: Array = SLOTS[clampi(team_list.size(), 1, 4)]
		var pos: Vector2 = slots[mini(idx, slots.size() - 1)]
		if c.team == "party":
			pos.x = 640.0 - pos.x
		var px: int = 64 if c.get("elite", false) else 48
		if c.get("boss", false):
			px = 96
			pos.y = 34
		var v := UnitView.new()
		v.build(c, Art.sprite(c.kind), px)
		v.position = pos - Vector2(UNIT_W / 2.0, 0)
		v.clicked.connect(_on_unit_clicked)
		_units_layer.add_child(v)
		_views[c.uid] = v


# ================================================================ host -> local

func on_state(s: Dictionary, events: Array) -> void:
	state = s
	if _views.is_empty():
		_build_views()
	for c in state.combatants:
		var v: UnitView = _views.get(c.uid)
		if v:
			v.active = c.uid == state.active and c.alive
			v.refresh(c)
	for e in events:
		_show_event(e)
	var actor := Rules.find(state, state.get("active", -1))
	match state.phase:
		"player_turn", "enemy_turn":
			_banner.text = "Round %d - %s's turn" % [state.round, actor.name]
			_banner.add_theme_color_override("font_color", Color("f1c40f"))
		"victory":
			_banner.text = "VICTORY!"
		"defeat":
			_banner.text = "DEFEAT"
	if state.phase != "player_turn":
		_acting = {}
		if state.phase in ["enemy_turn", "resolving", "skip"]:
			_set_waiting("")
	_update_hud()


func on_turn(uid: int) -> void:
	var c := Rules.find(state, uid)
	if c.is_empty():
		return
	if c.owner == Net.my_id():
		_acting = c
		_menu_stack = []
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
	_banner.text = "!! %s readies %s -> %s" % [attacker.name, intent.action.name, ", ".join(names)]
	_banner.add_theme_color_override("font_color", Color("ff6b6b"))
	_log_line("[color=#ff8a80]%s readies %s on %s![/color]" % [attacker.name, intent.action.name, ", ".join(names)])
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
	var panel := _make_overlay_panel(Vector2(440, 0))
	var box: VBoxContainer = panel.get_child(0)
	box.add_child(Art.label("VICTORY!", 18, Color("f1c40f")))
	var any_mine := false
	for hero_id in rewards:
		var h := Run.hero(hero_id)
		if h.is_empty() or h.owner != Net.my_id():
			continue
		any_mine = true
		var r: Dictionary = rewards[hero_id]
		box.add_child(Art.label("%s gains %d gold. Choose a reward:" % [h.name, r.gold], 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		for i in r.options.size():
			var b := Button.new()
			b.text = Rules.reward_text(r.options[i])
			b.custom_minimum_size = Vector2(130, 40)
			b.add_theme_font_size_override("font_size", 8)
			b.pressed.connect(_on_reward_pressed.bind(row, hero_id, i))
			row.add_child(b)
		if Net.autoplay:
			_on_reward_pressed.call_deferred(row, hero_id, randi() % r.options.size())
	var wait := Art.label("Waiting for other players to choose..." if not any_mine else "", 9, Color("b0a8e0"))
	wait.name = "WaitLabel"
	box.add_child(wait)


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
	var b := Button.new()
	b.text = "Main Menu"
	b.pressed.connect(func(): leave_pressed.emit())
	box.add_child(b)
	b.grab_focus()
	if Net.autoplay:
		var hp: Array = state.get("combatants", []).map(func(c): return "%s %d/%d" % [c.name, c.hp, c.max_hp])
		print("AUTOPLAY_FINAL_HP: ", ", ".join(hp))
		print("AUTOPLAY_RESULT: ", "WIN" if won else "LOSS")
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()


# ================================================================ action menu

func _set_waiting(text: String) -> void:
	_clear_menu()
	_menu_title.text = text
	_menu_desc.text = ""


func _clear_menu() -> void:
	for c in _menu_grid.get_children():
		c.queue_free()
	_menu_grid.columns = 3
	_menu_timer.visible = false
	for v in _views.values():
		v.targetable = false


func _add_button(text: String, cb: Callable, disabled := false, desc := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(106, 18)
	b.clip_text = true
	b.pressed.connect(cb)
	b.mouse_entered.connect(func(): _menu_desc.text = desc)
	b.focus_entered.connect(func(): _menu_desc.text = desc)
	_menu_grid.add_child(b)
	return b


func _focus_first() -> void:
	for c in _menu_grid.get_children():
		if c is Button and not c.disabled and not c.is_queued_for_deletion():
			c.grab_focus.call_deferred()
			return


func _menu_header() -> void:
	var c := _acting
	_menu_title.text = "%s (%s)   HP %d/%d   SP %d/%d" % [c.name, Data.CLASSES[c.kind].name, c.hp, c.max_hp, c.sp, c.max_sp]


func _show_root_menu() -> void:
	_clear_menu()
	_menu_header()
	_menu_desc.text = "Choose an action."
	var c := _acting
	_add_button("Skills", _show_list.bind("skill"), false, "Unlimited attacks that cost SP.")
	var cantrips_left: Array = c.cantrips.filter(func(id): return not c.cantrips_used.has(id))
	_add_button("Cantrips (%d)" % cantrips_left.size(), _show_list.bind("cantrip"), cantrips_left.is_empty(),
		"Free abilities, once per combat.")
	_add_button("Items (%d)" % c.items.size(), _show_list.bind("item"), c.items.is_empty(),
		"One-time consumables that cost SP.")
	_add_button("Meditate", _do_meditate, false, "Restore SP. Better timing = more SP.")
	var downed := Rules.valid_targets(state, c, "downed_ally")
	_add_button("Revive", _show_revive, downed.is_empty(), "Bring a fallen ally back with 1 HP (once per ally per combat).")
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
		if a.cost > 0:
			label += " %dSP" % a.cost
		if kind == "cantrip" and c.cantrips_used.has(id):
			label += " (used)"
		_add_button(label, _choose_ability.bind(id), not Rules.can_use(c, id), a.desc)
	_add_button("< Back", _show_root_menu)
	_focus_first()


func _choose_ability(id: String) -> void:
	var a := Data.ability(id)
	if a.target in ["enemy", "ally"]:
		_show_targets(Rules.valid_targets(state, _acting, a.target), _commit_ability.bind(id), _show_list.bind(a.kind))
	else:
		_commit_ability(-1, id)


func _show_revive() -> void:
	_show_targets(Rules.valid_targets(state, _acting, "downed_ally"), _commit_revive, _show_root_menu)


func _show_targets(uids: Array, on_pick: Callable, on_back: Callable) -> void:
	_clear_menu()
	_menu_header()
	_menu_desc.text = "Choose a target (or click one)."
	for uid in uids:
		var t := Rules.find(state, uid)
		_add_button("%s %d/%d" % [t.name, t.hp, t.max_hp], on_pick.bind(uid))
		_views[uid].targetable = true
	_add_button("< Back", on_back)
	_pending_target_pick = on_pick
	_focus_first()


var _pending_target_pick := Callable()


func _on_unit_clicked(uid: int) -> void:
	var v: UnitView = _views.get(uid)
	if v and v.targetable and _pending_target_pick.is_valid():
		_pending_target_pick.call(uid)


func _commit_ability(target: int, id: String) -> void:
	var a := Data.ability(id)
	var actor := _acting
	_pending_target_pick = Callable()
	_set_waiting("%s: %s!" % [actor.name, a.name])
	var q := await _run_qte(a.qte, a.get("qte_speed", 1.0), "%s - %s" % [actor.name, a.name], actor.uid)
	action_chosen.emit({"uid": actor.uid, "action": "ability", "ability": id, "target": target, "quality": q})


func _commit_revive(target: int) -> void:
	var actor := _acting
	_pending_target_pick = Callable()
	_set_waiting("%s attempts a revive!" % actor.name)
	var q := await _run_qte("mash", 1.0, "%s - Revive %s" % [actor.name, Rules.find(state, target).name], actor.uid)
	action_chosen.emit({"uid": actor.uid, "action": "revive", "target": target, "quality": q})


func _do_meditate() -> void:
	var actor := _acting
	_set_waiting("%s meditates..." % actor.name)
	var q := await _run_qte("timing", 0.8, "%s - Meditate" % actor.name, actor.uid)
	action_chosen.emit({"uid": actor.uid, "action": "meditate", "quality": q})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _acting.is_empty() and _menu_grid.get_child_count() > 0:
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
	if options.is_empty() or randf() < 0.1:
		_do_meditate()
		return
	var id: String = options.pick_random()
	var a := Data.ability(id)
	var target := -1
	if a.target in ["enemy", "ally"]:
		target = Rules.valid_targets(state, c, a.target).pick_random()
	_commit_ability(target, id)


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
	# The reaction prompt lives in the bottom action panel so the battlefield stays visible.
	_clear_menu()
	_menu_grid.columns = 4
	var t_hint := " (hits everyone)" if action.target == "all" else ""
	_menu_title.text = "!! %s uses %s on %s%s! React (1-4):" % [attacker.name, action.name, target.name, t_hint]
	_menu_title.add_theme_color_override("font_color", Color("ff8a80"))
	_menu_desc.text = "Choose before the timer runs out, or you'll take the full hit."
	var buttons := []
	for i in Data.DEFENSE_ORDER.size():
		var key: String = Data.DEFENSE_ORDER[i]
		var d: Dictionary = Data.DEFENSES[key]
		var b := _add_button("%d %s" % [i + 1, d.name], func(): _choice_made.emit(key), false, d.desc)
		b.custom_minimum_size = Vector2(78, 18)
		buttons.append(b)
	_menu_timer.max_value = Data.DEFENSE_CHOICE_TIME
	_menu_timer.value = Data.DEFENSE_CHOICE_TIME
	_menu_timer.visible = true
	buttons[2].grab_focus.call_deferred()

	var picker := _DefensePicker.new()
	picker.ui = self
	picker.bar = _menu_timer
	add_child(picker)
	if Net.autoplay:
		var auto_pick: String = Data.DEFENSE_ORDER.pick_random()
		get_tree().create_timer(0.4).timeout.connect(func(): _choice_made.emit(auto_pick))

	var choice: String = await _choice_made
	picker.queue_free()
	if not is_inside_tree():
		return
	_menu_title.add_theme_color_override("font_color", Color("f1c40f"))
	_set_waiting("%s: %s!" % [target.name, Data.DEFENSES[choice].name if choice != "none" else "Brace"])
	var quality := 0
	if choice != "none":
		var d: Dictionary = Data.DEFENSES[choice]
		var spd: float = d.get("qte_speed", 1.0) * action.get("speed", 1.0)
		quality = await _run_qte(d.qte, spd, "%s - %s!" % [target.name, d.name], uid)
	defense_chosen.emit({"serial": intent.serial, "uid": uid, "defense": choice, "quality": quality})
	_set_waiting("Bracing...")


## Counts down the defense choice and handles 1-4 hotkeys.
class _DefensePicker extends Node:
	var ui: Node
	var bar: ProgressBar
	var _left := Data.DEFENSE_CHOICE_TIME
	var _done := false

	func _process(delta: float) -> void:
		if _done:
			return
		_left -= delta
		bar.value = _left
		if _left <= 0.0:
			_done = true
			ui._choice_made.emit("none")

	func _unhandled_input(event: InputEvent) -> void:
		if _done or not (event is InputEventKey) or not event.pressed or event.echo:
			return
		var idx: int = [KEY_1, KEY_2, KEY_3, KEY_4].find(event.keycode)
		if idx >= 0:
			_done = true
			get_viewport().set_input_as_handled()
			ui._choice_made.emit(Data.DEFENSE_ORDER[idx])

	func _exit_tree() -> void:
		_done = true


# ================================================================ helpers

## hero_uid: whose boons/curses (Lucky Star, Jinxed) change the QTE speed.
func _run_qte(kind: String, spd: float, caption: String, hero_uid: int) -> int:
	var q: Control = QTE_SCRIPTS.get(kind, QTE_SCRIPTS.timing).new()
	q.setup(spd * Run.qte_speed(hero_uid), caption)
	# Sits over the left side of the bottom panel, where the action menu was.
	q.position = Vector2(4.0, PANEL_Y + 1.0)
	_overlay_layer.add_child(q)
	var quality: int = await q.finished
	q.queue_free()
	return quality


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
		var py := y if y >= 0.0 else (PANEL_Y - panel.size.y) / 2.0
		panel.position = Vector2((640.0 - panel.size.x) / 2.0, py)
	place.call_deferred()
	box.resized.connect(place)
	return panel


func _on_reward_pressed(row: HBoxContainer, hero_id: int, index: int) -> void:
	if not is_instance_valid(row) or row.get_meta("chosen", false):
		return
	row.set_meta("chosen", true)
	for b in row.get_children():
		b.disabled = true
	(row.get_child(index) as Button).add_theme_color_override("font_disabled_color", Color("f1c40f"))
	reward_chosen.emit({"hero": hero_id, "index": index})
	var wait := _overlay_layer.find_child("WaitLabel", true, false)
	if wait:
		wait.text = "Waiting for everyone to choose..."


func _update_hud() -> void:
	var gold := 0
	for h in Run.heroes:
		if h.owner == Net.my_id():
			gold += h.gold
	var kind: String = {"elite": "  Elite", "boss": "  BOSS"}.get(Run.encounter_kind(), "")
	_hud.text = "Floor %d  Room %d/%d%s  Gold %d" % [Run.floor_num, Run.current_node().get("row", 0) + 1, Data.MAP_ROWS + 1, kind, gold]


func _log_line(bbcode: String) -> void:
	_log.append_text(bbcode + "\n")
	if Net.autoplay:
		print("[combat] ", bbcode)


func _show_event(e: Dictionary) -> void:
	var v: UnitView = _views.get(e.get("uid", -1))
	match e.type:
		"log":
			_log_line(e.text)
		"damage":
			_float(v, "-%d" % e.amount, Color("ff6b6b"))
			if v:
				v.hit_flash()
		"heal":
			_float(v, "+%d" % e.amount, Color("7ee081"))
		"sp":
			_float(v, "+%d SP" % e.amount, Color("7fb2ff"))
		"shield":
			_float(v, "(%d)" % e.amount, Color("7fd8e8"))
		"evade":
			_float(v, "EVADE", Color.WHITE)
		"revive":
			_float(v, "REVIVED", Color("f1c40f"))
		"status":
			_float(v, Rules.STATUS_TAGS.get(e.status, e.status), Color("e0c0ff"))


func _float(v: Control, text: String, color: Color) -> void:
	if v == null:
		return
	var l := Art.label(text, 12, color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(UNIT_W, 16)
	l.position = v.position + Vector2(0, 8 + randf_range(-4, 4))
	_units_layer.add_child(l)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 22, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)


# ================================================================ unit view

class UnitView extends Control:
	signal clicked(uid: int)

	var uid := -1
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
	var _sprite: TextureRect
	var _hp_bar: ProgressBar
	var _sp_bar: ProgressBar
	var _hp_label: Label
	var _status_label: Label
	var _next_label: Label
	var _px := 48
	var _t := 0.0

	func build(c: Dictionary, tex: Texture2D, px: int) -> void:
		uid = c.uid
		_px = px
		size = Vector2(84, px + 34)
		mouse_filter = MOUSE_FILTER_STOP
		_sprite = TextureRect.new()
		_sprite.texture = tex
		_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_sprite.size = Vector2(px, px)
		_sprite.position = Vector2((84 - px) / 2.0, 0)
		_sprite.flip_h = c.team == "party"
		_sprite.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(_sprite)
		var name_label := Art.label(c.name, 8)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.position = Vector2(0, px)
		name_label.size = Vector2(84, 10)
		name_label.add_theme_color_override("font_outline_color", Color.BLACK)
		name_label.add_theme_constant_override("outline_size", 2)
		add_child(name_label)
		_hp_bar = Art.bar(Color("4caf50"), 4)
		_hp_bar.position = Vector2(12, px + 12)
		_hp_bar.size = Vector2(60, 4)
		add_child(_hp_bar)
		if c.team == "party":
			_sp_bar = Art.bar(Color("3b6fd1"), 3)
			_sp_bar.position = Vector2(12, px + 17)
			_sp_bar.size = Vector2(60, 3)
			add_child(_sp_bar)
		_hp_label = Art.label("", 7, Color("d0c8f0"))
		_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hp_label.position = Vector2(0, px + 20)
		_hp_label.size = Vector2(84, 9)
		_hp_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_hp_label.add_theme_constant_override("outline_size", 2)
		add_child(_hp_label)
		_status_label = Art.label("", 7, Color("e0c0ff"))
		_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status_label.position = Vector2(0, -9)
		_status_label.size = Vector2(84, 9)
		_status_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_status_label.add_theme_constant_override("outline_size", 2)
		add_child(_status_label)
		if c.has("next"):
			# Bosses telegraph their next move.
			_next_label = Art.label("", 8, Color("ffb070"))
			_next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_next_label.position = Vector2(-28, -16)
			_next_label.size = Vector2(140, 10)
			_next_label.add_theme_color_override("font_outline_color", Color.BLACK)
			_next_label.add_theme_constant_override("outline_size", 2)
			add_child(_next_label)

	func refresh(c: Dictionary) -> void:
		_hp_bar.max_value = c.max_hp
		_hp_bar.value = c.hp
		var txt := "HP %d/%d" % [c.hp, c.max_hp]
		if _sp_bar:
			_sp_bar.max_value = c.max_sp
			_sp_bar.value = c.sp
			txt += "  SP %d" % c.sp
		_hp_label.text = txt if c.alive else "DOWN"
		var tags: Array = []
		for k in c.status:
			tags.append(preload("res://scripts/combat/combat_rules.gd").STATUS_TAGS.get(k, k))
		_status_label.text = " ".join(tags)
		if _next_label:
			_next_label.text = "Next: %s" % c.next if c.alive else ""
		_sprite.modulate = Color.WHITE if c.alive else Color(0.35, 0.35, 0.45, 0.6)
		threatened = false

	func hit_flash() -> void:
		var tw := _sprite.create_tween()
		_sprite.self_modulate = Color(3, 1, 1)
		tw.tween_property(_sprite, "self_modulate", Color.WHITE, 0.3)
		var base := _sprite.position
		var shake := create_tween()
		for i in 4:
			shake.tween_property(_sprite, "position", base + Vector2(randf_range(-2, 2), 0), 0.04)
		shake.tween_property(_sprite, "position", base, 0.04)

	func _process(delta: float) -> void:
		if targetable or active:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		if active:
			var x := size.x / 2.0
			var y := -14.0 + sin(_t * 6.0) * 2.0
			draw_colored_polygon(PackedVector2Array([Vector2(x - 5, y), Vector2(x + 5, y), Vector2(x, y + 6)]), Color("f1c40f"))
		if targetable:
			var a := 0.5 + 0.5 * sin(_t * 8.0)
			draw_rect(Rect2(Vector2(2, -2), Vector2(size.x - 4, _px + 4)), Color(1, 0.85, 0.2, a), false, 1.0)
		if threatened:
			draw_rect(Rect2(Vector2(2, -2), Vector2(size.x - 4, _px + 4)), Color(1, 0.3, 0.3, 0.9), false, 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(uid)
