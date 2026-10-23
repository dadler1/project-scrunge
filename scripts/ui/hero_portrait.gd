extends Panel
## The controlled hero's portrait in the bottom-left corner, with their name under it (the only
## place the name shows outside the battlefield). It reacts to what happens to them:
## play("hit" | "act" | "heal" | "mana" | "loot"). Out of combat (track_run) it watches Run itself:
## losing HP shakes it, healing glows, gaining coins or items (loot, shopping) makes it hop.
## In combat, combat_ui calls play() as the fight's events play out.

const SIZE := Vector2(48, 48)
const CORNER := Vector2(4, 295)  # the same bottom-left spot on every screen (the name sits below)
const NAME_W := 56.0  # the name is centered under the portrait; longer names are cut with "..."
const FACE_ROWS := 7  # in original (16x16) pixels; the face is above the hands

var track_run := true
var hero_id := -1
var _clip: Control       # the portrait window: clips the art so it never spills out
var _sprite: TextureRect  # the face fills the window; the shoulders below are clipped, and show on a hop
var _name: Label
var _last := {}  # hp / coins / items of the shown hero, to spot changes


func _ready() -> void:
	position = CORNER
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_clip = Control.new()
	_clip.position = Vector2(2, 2)
	_clip.size = SIZE - Vector2(4, 4)
	_clip.clip_contents = true
	_clip.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_clip)
	_sprite = TextureRect.new()
	_sprite.size = _clip.size
	_sprite.pivot_offset = _clip.size / 2.0
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_SCALE
	_sprite.flip_h = true
	_sprite.mouse_filter = MOUSE_FILTER_IGNORE
	_clip.add_child(_sprite)
	_name = Art.label("", 9, Color("f1c40f"))
	_name.position = Vector2((SIZE.x - NAME_W) / 2.0, SIZE.y - 1)
	_name.size = Vector2(NAME_W, 12)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.clip_text = true
	_name.add_theme_color_override("font_outline_color", Color.BLACK)
	_name.add_theme_constant_override("outline_size", 2)
	add_child(_name)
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
				shake.tween_property(_sprite, "position:x", randf_range(-3, 3), 0.04)
			shake.tween_property(_sprite, "position:x", 0.0, 0.04)
		"act":
			tw.tween_property(_sprite, "scale", Vector2(1.2, 1.2), 0.08)
			tw.tween_property(_sprite, "scale", Vector2.ONE, 0.15)
		"heal", "mana":
			_sprite.self_modulate = Color(1, 2.2, 1.2) if kind == "heal" else Color(1.2, 1.5, 2.6)
			tw.tween_property(_sprite, "self_modulate", Color.WHITE, 0.5)
		"loot":
			# The hop lifts the face and brings the shoulders up into the window, never empty space.
			tw.tween_property(_sprite, "position:y", -6.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(_sprite, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _refresh() -> void:
	var h := Run.hero(hero_id)
	visible = not h.is_empty()
	if h.is_empty() or _sprite == null:
		return
	var tex := _face(Art.hero_sprite(h["class"], h.equipment))
	_sprite.texture = tex
	# Width fills the window; the extra rows under the face hang below it, clipped.
	var w: float = _clip.size.x
	_sprite.size = Vector2(w, w * tex.get_height() / float(tex.get_width()))
	_name.text = h.name


## The hero's head: a square around the skin pixels of the face (the top rows only, so the
## hands don't count), with room for hair or helmet, plus the shoulders below it (shown only
## when the portrait hops).
static func _face(tex: Texture2D) -> Texture2D:
	var img := Art.image(tex)
	if img == null:
		return tex
	var d := Art.density(tex)  # a 2x sprite: found in its own pixels, measured in the original's
	var skin: Array = [Art.PALETTE.s, Art.PALETTE.S]
	var box := Rect2i()
	for y in mini(img.get_height(), FACE_ROWS * d):
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5 and skin.any(func(k): return c.is_equal_approx(k)):
				var p := Vector2i(x / d, y / d)
				box = Rect2i(p, Vector2i.ONE) if box.size == Vector2i.ZERO else box.expand(p).expand(p + Vector2i.ONE)
	if box.size == Vector2i.ZERO:
		return tex
	var full := img.get_size() / d
	box = box.grow_individual(1, 2, 1, 0)
	var side := maxi(box.size.x, box.size.y)
	var center := box.get_center()
	var region := Rect2i(center - Vector2i(side, side) / 2, Vector2i(side, side))
	region.position = region.position.clamp(Vector2i.ZERO, full - region.size)  # stay on the sprite
	region.size.y = mini(side + maxi(3, side / 2), full.y - region.position.y)  # + shoulders
	var atlas := AtlasTexture.new()
	atlas.atlas = Art.full_res(tex)
	atlas.region = Rect2(region.position * d, region.size * d)
	return atlas


func _snapshot(h: Dictionary) -> Dictionary:
	if h.is_empty():
		return {}
	return {"hp": h.hp, "coins": h.coins, "items": h.bag.filter(func(i): return i != "").size() + h.cantrips.size()}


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
		elif now.coins > _last.coins or now.items > _last.items:
			play("loot")
	_last = now
