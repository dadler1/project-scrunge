extends Control
## [b]event_scene.gd[/b]: A wide, animated scene of the event room, filling the empty lower part of
## the event panel: the party on the left facing the event's picture (scaled up) on the right, over
## a cave backdrop, with a small effect per event (a swinging blade, falling rocks, drifting fog,
## twinkling light, embers...). A real illustration can replace it: drop assets/sprites/scene_<art
## id>.png and it is shown instead, scaled to fit.
##
## [b]Relationships:[/b] extends Control; shown by event_base.gd under the room's content; draws
## Run's heroes and the event's picture (Art.sprite).[br]
## [b]Functions:[/b] has_scene, _ready, speaker_point, show_art, _process, _rnd, _draw, _draw_fx.

## Per event picture: "fx" (see _draw_fx), "tint" (the backdrop's light), "glow" (a light under
## the picture), "hang" (the picture hangs from the ceiling instead of standing on the floor).
const SCENES := {
	"icon_trap": {"fx": "dust", "tint": Color("3a3346")},
	"swinging_blade": {"fx": "swing", "tint": Color("3a3346"), "hang": true},
	"cave_in": {"fx": "rocks", "tint": Color("3e3a40")},
	"hex_runes": {"fx": "motes", "tint": Color("3b2450"), "glow": Color("8e44ad")},
	"witch": {"fx": "bubbles", "tint": Color("2f3a26"), "glow": Color("8fd14f")},
	"idol": {"fx": "motes", "tint": Color("22382c"), "glow": Color("4caf50")},
	"hex_fog": {"fx": "fog", "tint": Color("33223f")},
	"fairy": {"fx": "sparkle", "tint": Color("213a2c"), "glow": Color("7fd8e8"), "mushrooms": true},
	"shrine": {"fx": "sparkle", "tint": Color("2c3046"), "glow": Color("f1c40f")},
	"wishing_well": {"fx": "stars", "tint": Color("1f2a48"), "glow": Color("7fb2ff")},
	"sphinx": {"fx": "glyphs", "tint": Color("3d3428"), "glow": Color("e67e22")},
	"rune_door": {"fx": "glyphs", "tint": Color("2a3240"), "glow": Color("7fd8e8")},
	"icon_rest": {"fx": "embers", "tint": Color("3d2a1e"), "glow": Color("e67e22")},
}

const WALL := preload("res://assets/sprites/scene_wall.png")
const GROUND := preload("res://assets/sprites/scene_floor.png")

var art_id := ""
var _t := 0.0
var _png: Texture2D
var _seed := 0


## [b]has_scene[/b](id: String) -> bool[br]
## Whether an event picture has a scene (a SCENES entry or a scene_<id>.png).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the event's art id[br]
## [b]Outputs:[/b] bool: true if it has one
static func has_scene(id: String) -> bool:
	return SCENES.has(id) or ResourceLoader.exists(Art.SPRITE_DIR + "scene_" + id + ".png")


## [b]_ready[/b]() -> void[br]
## Ignores the mouse and clips drawing to the scene.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


## [b]speaker_point[/b]() -> Vector2[br]
## Where the event's creature is: the top-left corner of its picture, in this scene's coordinates
## (speech goes beside it). Matches the layout _draw uses.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Vector2: the creature's top-left corner in this scene
func speaker_point() -> Vector2:
	var px := floori(clampf((size.y - 10.0) / 16.0, 2.0, 5.0))
	var sprite_h := 16.0 * px
	var feet := size.y * 0.72 + 4.0
	return Vector2(size.x * 0.64 - sprite_h / 2.0, feet - sprite_h)


## [b]show_art[/b](id: String) -> void[br]
## Show the scene for this event picture (its art id).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the event's art id[br]
## [b]Outputs:[/b] none.
func show_art(id: String) -> void:
	art_id = id
	_seed = hash(id)
	var path := Art.SPRITE_DIR + "scene_" + id + ".png"
	_png = load(path) if ResourceLoader.exists(path) else null


## [b]_process[/b](delta: float) -> void[br]
## Counts time and redraws, for the scene's animation.[br]
## [b]Inputs:[/b][br]
## - [param delta] (float): seconds since the last frame[br]
## [b]Outputs:[/b] none.
func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


## [b]_rnd[/b](i: int) -> float[br]
## A pseudo-random number in [0, 1) that stays the same for this scene and index.[br]
## [b]Inputs:[/b][br]
## - [param i] (int): which number (any index)[br]
## [b]Outputs:[/b] float: a number in [0, 1)
func _rnd(i: int) -> float:
	return fposmod(sin(float(_seed % 997 + i) * 12.9898) * 43758.5453, 1.0)


## [b]_draw[/b]() -> void[br]
## Draws the scene: the picture PNG when there is one, otherwise the cave, the glow, the event's
## creature and its effect, and the party facing it.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if _png:
		var k := minf(size.x / _png.get_width(), size.y / _png.get_height())
		var s := Vector2(_png.get_size()) * k
		draw_texture_rect(_png, Rect2((size - s) / 2.0, s), false)
		return
	var sc: Dictionary = SCENES.get(art_id, {"fx": "", "tint": Color("3a3346")})
	var tint: Color = sc.tint
	# Cave: a brick wall fading up into the dark over a flagstone floor, tiled left to right from
	# grey PNGs (scene_wall.png, scene_floor.png) tinted with the event's light.
	var floor_y := size.y * 0.72
	draw_rect(r, Color("120f22"))
	var tile_x := 0.0
	while tile_x < size.x:
		draw_texture(WALL, Vector2(tile_x, floor_y - WALL.get_height()), tint.darkened(0.15))
		draw_texture(GROUND, Vector2(tile_x, floor_y), tint.darkened(0.35))
		tile_x += WALL.get_width()
	var px := floori(clampf((size.y - 10.0) / 16.0, 2.0, 5.0))  # pixel size of the 16x16 sprites
	var sprite_h := 16.0 * px
	var feet := floor_y + 4.0
	# The event, right of center; a soft light under (or behind) it.
	var ev_tex := Art.sprite(art_id)
	var ev_center := Vector2(size.x * 0.64, feet - sprite_h / 2.0)
	if sc.get("hang", false):
		ev_center.y = sprite_h / 2.0
	if sc.has("glow"):
		var g: Color = sc.glow
		var pulse := 0.75 + 0.25 * sin(_t * 2.5)
		draw_set_transform(Vector2(ev_center.x, feet), 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, sprite_h * 0.7, Color(g, 0.18 * pulse))
		draw_circle(Vector2.ZERO, sprite_h * 0.45, Color(g, 0.25 * pulse))
		draw_set_transform(Vector2.ZERO)
	if sc.get("mushrooms", false):
		for i in 7:
			var a := TAU * i / 7.0
			var m := Vector2(ev_center.x + cos(a) * sprite_h * 0.9, feet + sin(a) * 6.0)
			draw_rect(Rect2(m.x - 1, m.y - 4, 2, 4), Color("f5f5f5"))
			draw_rect(Rect2(m.x - 3, m.y - 6, 6, 3), Color("c0392b"))
			draw_rect(Rect2(m.x - 1, m.y - 6, 1, 1), Color("f5f5f5"))
	if sc.fx == "swing":
		# The chain and blade (the picture minus its beam and floor rows) swing from a beam that
		# stays put on the ceiling.
		var angle := sin(_t * 2.2) * 0.6
		var p := float(px)
		var swing := AtlasTexture.new()
		swing.atlas = ev_tex
		swing.region = Rect2(0, 2, 16, 13)
		draw_set_transform(Vector2(ev_center.x, 2.0 * p), angle, Vector2.ONE)
		draw_texture_rect(swing, Rect2(-8.0 * p, 0, 16.0 * p, 13.0 * p), false)
		draw_set_transform(Vector2.ZERO)
		draw_rect(Rect2(ev_center.x - 10.0 * p, 0, 20.0 * p, 2.0 * p), Color("5a3a1a"))
		draw_rect(Rect2(ev_center.x - 10.0 * p, 2.0 * p - 2.0, 20.0 * p, 2.0), Color("8a5a2b"))
	else:
		var bob := sin(_t * 1.6) * 1.5 if art_id in ["fairy", "hex_fog"] else 0.0
		draw_texture_rect(ev_tex, Rect2(ev_center - Vector2(sprite_h, sprite_h) / 2.0 + Vector2(0, bob), Vector2(sprite_h, sprite_h)), false)
	# The party on the left, facing the event.
	var heroes: Array = Run.heroes
	for i in heroes.size():
		var h: Dictionary = heroes[i]
		var tex := Art.hero_sprite(h["class"], h.get("equipment", {}))
		var x := size.x * 0.12 + i * sprite_h * 0.8
		var hy := feet - sprite_h + (4.0 if i % 2 == 1 else 0.0)
		draw_texture_rect(tex, Rect2(x, hy, sprite_h, sprite_h), false)  # hero sprites face right
	_draw_fx(sc.fx, ev_center, sprite_h, floor_y)


## [b]_draw_fx[/b](fx: String, c: Vector2, s: float, floor_y: float) -> void[br]
## Draws the event's small animated effect (sparkles, motes, embers, bubbles, fog, rocks,
## glyphs...).[br]
## [b]Inputs:[/b][br]
## - [param fx] (String): which effect[br]
## - [param c] (Vector2): the creature's centre[br]
## - [param s] (float): the creature's size in pixels[br]
## - [param floor_y] (float): where the floor is[br]
## [b]Outputs:[/b] none.
func _draw_fx(fx: String, c: Vector2, s: float, floor_y: float) -> void:
	match fx:
		"sparkle", "stars":
			for i in 14:
				var tw := 0.5 + 0.5 * sin(_t * (2.0 + _rnd(i) * 3.0) + i)
				var p := c + Vector2((_rnd(i + 3) - 0.5) * s * 2.2, (_rnd(i + 7) - 0.6) * s * 1.6)
				if fx == "stars":
					p.y = _rnd(i + 7) * floor_y * 0.8
					p.x = _rnd(i + 3) * size.x
				var col := Color("fff4c0") if i % 3 else Color("7fd8e8")
				draw_rect(Rect2(p, Vector2(2, 2)), Color(col, tw))
				if tw > 0.85:
					draw_rect(Rect2(p + Vector2(-1, 0.5), Vector2(4, 1)), Color(col, tw * 0.6))
		"motes", "embers", "bubbles":
			var col: Color = {"motes": Color("c18cff"), "embers": Color("ff9a3c"), "bubbles": Color("8fd14f")}[fx]
			if art_id == "idol":
				col = Color("8fd14f")
			for i in 12:
				var life := fposmod(_t * (0.35 + _rnd(i) * 0.3) + _rnd(i + 20), 1.0)
				var p := Vector2(c.x + (_rnd(i + 5) - 0.5) * s * 1.2 + sin(_t * 2.0 + i) * 3.0, c.y + s * 0.4 - life * s * 1.4)
				draw_rect(Rect2(p, Vector2(2, 2)), Color(col, 1.0 - life))
		"rocks":
			for i in 7:
				var life := fposmod(_t * (0.5 + _rnd(i) * 0.4) + _rnd(i + 30), 1.0)
				var x := c.x + (_rnd(i + 11) - 0.5) * s * 1.8
				var sz := 2.0 + floorf(_rnd(i + 13) * 3.0)
				draw_rect(Rect2(x, life * (floor_y - sz), sz, sz), Color("a7b0c0").darkened(_rnd(i) * 0.4))
		"fog":
			for i in 9:
				var x := fposmod(_rnd(i) * size.x + _t * (8.0 + _rnd(i + 4) * 10.0), size.x + 80.0) - 40.0
				var y := floor_y * (0.45 + 0.5 * _rnd(i + 8))
				draw_set_transform(Vector2(x, y), 0.0, Vector2(1.0, 0.4))
				draw_circle(Vector2.ZERO, 24.0 + _rnd(i + 2) * 20.0, Color(0.55, 0.27, 0.68, 0.12))
				draw_set_transform(Vector2.ZERO)
		"dust":
			for i in 8:
				var life := fposmod(_t * 0.3 + _rnd(i), 1.0)
				draw_rect(Rect2(c.x + (_rnd(i + 4) - 0.5) * s * 1.5, floor_y - life * 10.0, 1, 1), Color(0.8, 0.75, 0.7, 0.6 * (1.0 - life)))
		"glyphs":
			# Little rune marks (a stem and two branches each) circling the picture.
			for i in 6:
				var a := _t * 0.5 + TAU * i / 6.0
				var p := c + Vector2(cos(a) * s * 0.95, sin(a) * s * 0.4 - s * 0.1)
				var col := Color(1, 0.85, 0.5, 0.45 + 0.35 * sin(_t * 3.0 + i))
				var flip := 1.0 if i % 2 == 0 else -1.0
				draw_line(p + Vector2(0, -5), p + Vector2(0, 5), col, 1.0)
				draw_line(p + Vector2(0, -5 + i % 3 * 2), p + Vector2(4 * flip, -2 + i % 3 * 2), col, 1.0)
				draw_line(p + Vector2(0, 1), p + Vector2(-3 * flip, 4), col, 1.0)
