extends Panel
## [b]hero_portrait.gd[/b]: The controlled hero's portrait in the bottom-left corner of every screen
## of a run (no name: the hero's name only shows in text): their face out of combat, and (`bust`)
## from the waist up in the combat HUD. It reacts to what happens to them:
## play("hit" | "act" | "heal" | "mana" | "loot"). Out of combat (track_run) it watches Run itself:
## losing HP shakes it, healing glows, gaining coins or items (loot, shopping) makes it hop. In
## combat, combat_ui calls play() as the fight's events play out.
##
## [b]Relationships:[/b] extends Panel; added by event_base.gd, path.gd and combat_ui.gd; combat_ui
## calls play() during fights; watches Run.changed out of combat.[br]
## [b]Functions:[/b] _ready, show_hero, play, _refresh, _face, _bust, _snapshot, _on_run_changed.

const SIZE := Vector2(72, 72)
const CORNER := Vector2(8, 280)  # the same bottom-left spot on every screen, 8 px from both edges
const FACE_ROWS := 7  # in original (16x16) pixels; the face is above the hands
const BUST_W := 13.0  # columns of the 16x16 hero shown in a bust (from the waist up)

var track_run := true
var bust := false  # from the waist up, filling the frame (the combat HUD), instead of the face
var corner := CORNER  # where it sits (set before adding it)
var frame_size := SIZE
var hero_id := -1
var _clip: Control       # the portrait window: clips the art so it never spills out
var _sprite: TextureRect  # the face fills the window; the shoulders below are clipped, and show on a hop
var _last := {}  # hp / coins / items of the shown hero, to spot changes


## [b]_ready[/b]() -> void[br]
## Places the portrait in its corner, builds its clipped window and starts watching the run.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	position = corner
	size = frame_size
	custom_minimum_size = frame_size
	mouse_filter = MOUSE_FILTER_IGNORE
	_clip = Control.new()
	_clip.position = Vector2(2, 2)
	_clip.size = frame_size - Vector2(4, 4)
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
	Run.changed.connect(_on_run_changed)
	_refresh()


## [b]show_hero[/b](id: int) -> void[br]
## Switches the portrait to another hero (no reaction for the switch itself).[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the hero's id[br]
## [b]Outputs:[/b] none.
func show_hero(id: int) -> void:
	if id == hero_id:
		return
	hero_id = id
	_refresh()
	_last = _snapshot(Run.hero(id))


## [b]play[/b](kind: String) -> void[br]
## Plays a reaction: "hit" flashes red and shakes, "act" pulses, "heal" and "mana" glow, "loot"
## hops.[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): which reaction[br]
## [b]Outputs:[/b] none.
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


## [b]_refresh[/b]() -> void[br]
## Shows the hero's face (with their gear), or hides the portrait when there's no hero.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _refresh() -> void:
	var h := Run.hero(hero_id)
	visible = not h.is_empty()
	if h.is_empty() or _sprite == null:
		return
	var full := Art.hero_sprite(h["class"], h.equipment)
	var tex := _bust(full, _clip.size) if bust else _face(full)
	_sprite.texture = tex
	# Width fills the window; the extra rows under the face hang below it, clipped.
	var w: float = _clip.size.x
	_sprite.size = Vector2(w, w * tex.get_height() / float(tex.get_width()))


## [b]_face[/b](tex: Texture2D) -> Texture2D[br]
## The hero's head: a square around the skin pixels of the face (the top rows only, so the hands
## don't count), with room for hair or helmet, plus the shoulders below it (shown only when the
## portrait hops).[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the hero's full sprite[br]
## [b]Outputs:[/b] Texture2D: the face part of it (an AtlasTexture), or the sprite itself when no
## face is found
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


## [b]_bust[/b](tex: Texture2D, box: Vector2) -> Texture2D[br]
## The hero from the top of their head down to about the waist, cut to the frame's shape (so it fills
## it without squeezing): BUST_W columns around the middle of their drawn pixels.[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the hero's full sprite[br]
## - [param box] (Vector2): the frame it fills[br]
## [b]Outputs:[/b] Texture2D: that part of it (an AtlasTexture), or the sprite itself when it has no
## pixels to measure
static func _bust(tex: Texture2D, box: Vector2) -> Texture2D:
	var img := Art.image(tex)
	if img == null:
		return tex
	var d := float(Art.density(tex))
	var full := Vector2(img.get_size()) / d
	var used := Rect2(img.get_used_rect())
	used = Rect2(used.position / d, used.size / d)
	var w := minf(BUST_W, full.x)
	var h := minf(full.y, w * box.y / box.x)
	var x := clampf(used.get_center().x - w / 2.0, 0.0, full.x - w)
	var y := clampf(used.position.y - 0.5, 0.0, full.y - h)
	var atlas := AtlasTexture.new()
	atlas.atlas = Art.full_res(tex)
	atlas.region = Rect2(Vector2(x, y) * d, Vector2(w, h) * d)
	return atlas


## [b]_snapshot[/b](h: Dictionary) -> Dictionary[br]
## The shown hero's HP, coins and item count, to spot what changed.[br]
## [b]Inputs:[/b][br]
## - [param h] (Dictionary): the hero[br]
## [b]Outputs:[/b] Dictionary: {"hp", "coins", "items"}, empty for no hero
func _snapshot(h: Dictionary) -> Dictionary:
	if h.is_empty():
		return {}
	return {"hp": h.hp, "coins": h.coins, "items": h.bag.filter(func(i): return i != "").size() + h.cantrips.size()}


## [b]_on_run_changed[/b]() -> void[br]
## Refreshes the portrait and, out of combat, reacts to what changed: hurt, healed or got
## something.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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
