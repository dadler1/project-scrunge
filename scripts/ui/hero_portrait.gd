extends Panel
## The controlled hero's portrait in the bottom-left corner. It reacts to what happens to them:
## play("hit" | "act" | "heal" | "sp" | "loot"). Out of combat (track_run) it watches Run itself:
## losing HP shakes it, healing glows, gaining gold or items (loot, shopping) makes it hop.
## In combat, combat_ui calls play() as the fight's events play out.

const SIZE := Vector2(34, 34)

var track_run := true
var hero_id := -1
var _sprite: TextureRect
var _last := {}  # hp / gold / items of the shown hero, to spot changes


func _ready() -> void:
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_sprite = TextureRect.new()
	_sprite.size = SIZE - Vector2(4, 4)
	_sprite.position = Vector2(2, 2)
	_sprite.pivot_offset = _sprite.size / 2.0
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.flip_h = true
	add_child(_sprite)
	Run.changed.connect(_on_run_changed)
	_refresh()


func show_hero(id: int) -> void:
	if id == hero_id:
		return
	hero_id = id
	_refresh()
	_last = _snapshot(Run.hero(id))


func play(kind: String) -> void:
	if _sprite == null:
		return
	var tw := create_tween()
	match kind:
		"hit":
			_sprite.self_modulate = Color(3, 1, 1)
			tw.tween_property(_sprite, "self_modulate", Color.WHITE, 0.35)
			var shake := create_tween()
			for i in 4:
				shake.tween_property(_sprite, "position:x", 2.0 + randf_range(-3, 3), 0.04)
			shake.tween_property(_sprite, "position:x", 2.0, 0.04)
		"act":
			tw.tween_property(_sprite, "scale", Vector2(1.2, 1.2), 0.08)
			tw.tween_property(_sprite, "scale", Vector2.ONE, 0.15)
		"heal", "sp":
			_sprite.self_modulate = Color(1, 2.2, 1.2) if kind == "heal" else Color(1.2, 1.5, 2.6)
			tw.tween_property(_sprite, "self_modulate", Color.WHITE, 0.5)
		"loot":
			tw.tween_property(_sprite, "position:y", -4.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(_sprite, "position:y", 2.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _refresh() -> void:
	var h := Run.hero(hero_id)
	visible = not h.is_empty()
	if h.is_empty() or _sprite == null:
		return
	_sprite.texture = Art.hero_sprite(h["class"], h.equipment)
	tooltip_text = h.name


func _snapshot(h: Dictionary) -> Dictionary:
	if h.is_empty():
		return {}
	return {"hp": h.hp, "gold": h.gold, "items": h.bag.filter(func(i): return i != "").size() + h.cantrips.size()}


func _on_run_changed() -> void:
	var h := Run.hero(hero_id)
	if h.is_empty():
		return
	_refresh()
	var now := _snapshot(h)
	if track_run and not _last.is_empty():
		if now.hp < _last.hp:
			play("hit")
		elif now.hp > _last.hp:
			play("heal")
		elif now.gold > _last.gold or now.items > _last.items:
			play("loot")
	_last = now
