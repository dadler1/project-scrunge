extends "res://scripts/events/event_base.gd"
## [b]rest_event.gd[/b]: Rest site: each hero makes one choice: rest (heal a share of max HP),
## cleanse their oldest curse, or train (pick one of their basic abilities and evolve it, the same
## choice the boss gives).
##
## [b]Relationships:[/b] extends res://scripts/events/event_base.gd; a room (extends event_base.gd)
## behind Rest Site doors.[br]
## [b]Functions:[/b] host_build, host_choice, host_auto, can_continue, render, _render_training,
## _rerender, autoplay.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const RichTip = preload("res://scripts/ui/rich_tip.gd")

var _training := -1   # local: my hero picking an ability to train
var _train_ability := ""  # local: the ability whose two evolutions are shown


## [b]host_build[/b]() -> Dictionary[br]
## Host: the campfire.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Dictionary: the room's first state
func host_build() -> Dictionary:
	return {"title": "Campfire", "art": "icon_rest", "choices": {},
		"desc": "A quiet alcove with a crackling fire. The monsters keep their distance. Each hero can rest, purge a curse or train."}


## [b]host_choice[/b](sender: int, p: Dictionary) -> bool[br]
## Host: a hero rests (heals), cleanses a curse or trains an ability.[br]
## [b]Inputs:[/b][br]
## - [param sender] (int): the peer id of the player who sent the choice[br]
## - [param p] (Dictionary): the choice ({"action", ...})[br]
## [b]Outputs:[/b] bool: true if it was a valid choice
func host_choice(sender: int, p: Dictionary) -> bool:
	var h := Run.hero(int(p.get("hero", -1)))
	if not may_act(sender, h) or state.choices.has(h.id):
		return false
	match p.get("action", ""):
		"rest":
			state.choices[h.id] = "Rested and recovered %d HP." % Run.heal(h, Data.REST_HEAL)
		"cleanse":
			var removed := Run.remove_curse(h.id)
			if removed == "":
				return false
			state.choices[h.id] = "Purged the %s curse." % Data.CURSES[removed].name
		"train":
			var from: String = p.get("ability", "")
			var to: String = p.get("to", "")
			if not Run.evolvable_abilities(h).has(from) or not Run.evolve_ability(h.id, from, to):
				return false
			state.choices[h.id] = "Trained: %s became %s." % [Data.action(from).name, Data.action(to).name]
		_:
			return false
	log_auto("%s: %s" % [h.name, state.choices[h.id]])
	return true


## [b]host_auto[/b](h: Dictionary) -> void[br]
## Host: rests for a hero whose player left.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero (a Run.heroes entry)[br]
## [b]Outputs:[/b] none.
func host_auto(h: Dictionary) -> void:
	if not state.choices.has(h.id):
		state.choices[h.id] = "Rested and recovered %d HP." % Run.heal(h, Data.REST_HEAL)


## [b]can_continue[/b](peer: int) -> bool[br]
## Whether this player's heroes have all chosen.[br]
## [b]Inputs:[/b][br]
## - [param peer] (int): the player's peer id[br]
## [b]Outputs:[/b] bool: true when they may move on
func can_continue(peer: int) -> bool:
	return heroes_of(peer).all(func(h): return state.get("choices", {}).has(h.id))


## [b]render[/b]() -> void[br]
## Shows each hero's choices (Rest, Cleanse, Train) or what they chose.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func render() -> void:
	for h in Run.heroes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		body.add_child(row)
		var name_l := Art.label(h.name, 9)
		name_l.custom_minimum_size = Vector2(110, 0)
		row.add_child(name_l)
		if state.choices.has(h.id):
			row.add_child(Art.rich_label(state.choices[h.id], 9, Color("7ee081")))
		elif h.owner != Net.my_id():
			row.add_child(Art.label("Deciding...", 9, Color("b0a8e0")))
		elif _training == h.id:
			_render_training(h)
		else:
			var max_hp: int = Run.stats(h).hp
			var gain := mini(max_hp - h.hp, int(round(max_hp * Data.REST_HEAL)))
			row.add_child(make_button("Rest (+%d HP)" % gain, send_choice.bind({"action": "rest", "hero": h.id}), false, Vector2(120, 20)))
			var cleanse := "Cleanse %s" % Data.CURSES[h.curses[0]].name if not h.curses.is_empty() else "Cleanse (no curse)"
			row.add_child(make_button(cleanse, send_choice.bind({"action": "cleanse", "hero": h.id}), h.curses.is_empty(), Vector2(140, 20)))
			var can_train := not Run.evolvable_abilities(h).is_empty()
			var train := make_button("Train" if can_train else "Train (all evolved)", func():
				_training = h.id
				_train_ability = ""
				_rerender(), not can_train, Vector2(120, 20))
			train.tooltip_text = "Evolve one of your basic abilities now: pick the ability, then one of its two evolutions."
			row.add_child(train)


## [b]_render_training[/b](h: Dictionary) -> void[br]
## Train, step 1: which ability (tiles with their tooltips); step 2: which of its two
## evolutions.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero training[br]
## [b]Outputs:[/b] none.
func _render_training(h: Dictionary) -> void:
	var user := Run.stats(h)
	user.max_hp = user.hp
	user.max_mana = user.mana
	var ids: Array = Run.evolvable_abilities(h) if _train_ability == "" else Data.action(_train_ability).evolves
	add_text("Train: pick an ability to evolve." if _train_ability == "" else "Evolve %s into:" % Data.action(_train_ability).name,
		9, Color("d08cff"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	body.add_child(row)
	for id in ids:
		var tile := RichTip.tile(Art.action_icon(id), Data.action(id).name, Rules.action_tooltip(id, user), Vector2(96, 46))
		tile.pressed.connect(func():
			if _train_ability == "":
				_train_ability = id
				_rerender()
			else:
				var from := _train_ability
				_training = -1
				_train_ability = ""
				send_choice({"action": "train", "hero": h.id, "ability": from, "to": id}))
		row.add_child(tile)
	var back := make_button("", func():
		if _train_ability != "":
			_train_ability = ""
		else:
			_training = -1
		_rerender(), false, Vector2(28, 46))
	back.icon = Art.sprite("hud_back")
	back.expand_icon = true
	back.add_theme_constant_override("icon_max_width", 24)
	back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.tooltip_text = "Back"
	row.add_child(back)


## [b]_rerender[/b]() -> void[br]
## Rebuilds the room's content.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _rerender() -> void:
	clear_body()
	render()


## [b]autoplay[/b]() -> void[br]
## Autoplay tests: cleanses, trains or rests depending on the hero's HP and curses.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func autoplay() -> void:
	for h in my_heroes():
		if not state.choices.has(h.id):
			var cleanse: bool = not h.curses.is_empty() and h.hp > Run.stats(h).hp / 2
			var choice := {"action": "cleanse" if cleanse else "rest", "hero": h.id}
			var evolvable := Run.evolvable_abilities(h)
			if not cleanse and not evolvable.is_empty() and h.hp > Run.stats(h).hp * 0.7:
				var from: String = evolvable.pick_random()
				choice = {"action": "train", "hero": h.id, "ability": from, "to": Data.action(from).evolves.pick_random()}
			auto_once("rest_%d" % h.id, send_choice.bind(choice), 0.4)
