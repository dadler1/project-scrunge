extends Node
## [b]art.gd[/b]: Sprites + UI theme. Every sprite is a PNG in res://assets/sprites/<id>.png, named
## by convention: monsters and heroes by id (slime.png, warrior.png), ab_<ability>, c_<cantrip>,
## it_<item>, w_<weapon look> (held), wi_<weapon> / g_<gear> (icons), s_<status>, p_<passive>, i_<ui
## icon>, t_<intent>, icon_<room>. Add or replace one by dropping in a PNG with that name. The
## PALETTE below is the placeholder art's colours (heroes' armor recolours the torso by them,
## portraits find the face by skin).
##
## [b]Relationships:[/b] extends Node; autoload; used by every UI script for sprites, icons, frames,
## the theme, rich text (coins, keywords) and button fitting; holds the inner class HiRes.[br]
## [b]Functions:[/b] _ready, sprite, _density, density, full_res, image, _textured, has_sprite,
## recolor, shade, _same_color, _missing, hero_sprite, _image_at, icon, item_icon, passive_icon,
## action_icon, backdrop, box, frame, _build_theme, node_icon, node_color, label, money, coins, keywords,
## _color_words, _build_keywords, _regex_escape, _coin_bbcode, rich, iconize, has_icons, words,
## _inline_path, button_need, fit_buttons, fit_button_groups, rich_label, icon_label, coin_row, bar.

const SPRITE_DIR := "res://assets/sprites/"

const PALETTE := {
	"k": Color("1a1626"), "s": Color("f2c39b"), "S": Color("c98d6b"),
	"g": Color("a7b0c0"), "G": Color("5d6475"), "r": Color("c0392b"), "R": Color("7d1f1a"),
	"b": Color("3b6fd1"), "B": Color("243f86"), "n": Color("8a5a2b"), "N": Color("5a3a1a"),
	"y": Color("f1c40f"), "w": Color("f5f5f5"), "e": Color("4caf50"), "E": Color("2e7d32"),
	"p": Color("8e44ad"), "P": Color("5b2c6f"), "c": Color("7fd8e8"), "o": Color("3a3346"),
	"l": Color("8fd14f"), "L": Color("4f8a2a"), "O": Color("e67e22"), "u": Color("a8ccff"),
	"C": Color("3e8fa8"),
}

const HP_COLOR := Color("d83a3a")
const MANA_COLOR := Color("3d7cf0")
const RARITY_COLORS := {"common": Color("d0c8f0"), "uncommon": Color("7ee081"), "rare": Color("7fb2ff"), "epic": Color("d08cff")}

# Weapon each class holds when nothing is equipped, where its hand is (pixel in the 16x16
# body), and each weapon sprite's grip pixel. Armor recolors the torso rows of the body.
const CLASS_HAND := {"warrior": Vector2i(12, 8), "hunter": Vector2i(12, 8), "mage": Vector2i(13, 9), "rogue": Vector2i(13, 9)}
const WEAPON_GRIPS := {
	"w_iron_sword": Vector2i(1, 7), "w_rusty_sword": Vector2i(1, 7), "w_apprentice_staff": Vector2i(1, 4),
	"w_oak_staff": Vector2i(1, 4), "w_short_bow": Vector2i(2, 4), "w_hunting_bow": Vector2i(2, 4), "w_dagger": Vector2i(1, 1),
	"w_bone_knife": Vector2i(1, 1), "w_war_axe": Vector2i(1, 7),
}
const CLASS_TORSO := {
	"warrior": {"rows": [6, 11], "light": ["r"], "dark": ["R"]},
	"hunter": {"rows": [6, 11], "light": ["e"], "dark": ["E"]},
	"mage": {"rows": [7, 14], "light": ["p"], "dark": ["P"]},
	"rogue": {"rows": [6, 11], "light": ["o"], "dark": ["P"]},
}

# Sprites made from another sprite's PNG with palette colours swapped (PALETTE letters, from -> to),
# so editing the base updates them too. A PNG with the sprite's own name replaces the recolour.
const RECOLORS := {
	"goblin_brute": {"base": "goblin", "swap": {"e": "E", "y": "r", "n": "R", "N": "k", "g": "n"}},
	"wi_rusty_sword": {"base": "wi_iron_sword", "swap": {"g": "O", "w": "N"}},
	"wi_bone_knife": {"base": "wi_dagger", "swap": {"g": "s", "y": "n", "n": "N"}},
	"g_leather_vest": {"base": "g_armor", "swap": {}},
	"g_chainmail": {"base": "g_armor", "swap": {"n": "g", "N": "G"}},
	"g_mage_robe": {"base": "g_armor", "swap": {"n": "b", "N": "B"}},
	"g_warding_charm": {"base": "g_mana_amulet", "swap": {"b": "p", "u": "w"}},
	"i_silver": {"base": "i_gold", "swap": {"y": "g", "O": "G"}},
	"i_copper": {"base": "i_gold", "swap": {"y": "O", "O": "n", "w": "s"}},
	"i_silver_flat": {"base": "i_gold_flat", "swap": {"y": "g", "O": "G"}},
	"i_copper_flat": {"base": "i_gold_flat", "swap": {"y": "O", "O": "n", "w": "s"}},
}

# Sprites can be drawn at double resolution (2x the pixels, more detail): they show at the same size
# on screen as the originals. A PNG bigger than its kind's original size (below, by id prefix or id;
# everything else is 16) counts as a 2x sprite.
const SIZE_1X := {"ab_": 16, "hud_": 24, "i_": 8, "s_": 8, "it_": 8, "c_": 8, "g_": 8, "p_": 8, "t_": 8, "a_": 8, "wi_": 8,
	"icon_": 11, "w_": 10, "pedestal": 28}
const SIZE_1X_DEFAULT := 16  # heroes, monsters, event objects
# The restyled art's shades of each palette colour (see shade()): itself, its lit edge, its half-shade.
const SHADES := [0.0, 0.3, -0.18]

var _cache := {}
var theme: Theme


## [b]HiRes[/b]: A 2x sprite: draws its full-resolution PNG at the original sprite's size, so it
## fits wherever the original did (buttons, labels, draw calls, layouts all see the original size).
##
## [b]Relationships:[/b] extends Texture2D; made by sprite() for every 2x PNG.[br]
## [b]Functions:[/b] _init, _get_width, _get_height, _has_alpha, _is_pixel_opaque, _draw,
## _draw_rect, _draw_rect_region.
class HiRes extends Texture2D:
	var source: Texture2D
	var density: int

	## [b]_init[/b](src: Texture2D, d: int) -> void[br]
	## Wraps a 2x PNG.[br]
	## [b]Inputs:[/b][br]
	## - [param src] (Texture2D) (optional, default null): the PNG's texture[br]
	## - [param d] (int) (optional, default 2): its density (2 for 2x)[br]
	## [b]Outputs:[/b] none.
	func _init(src: Texture2D = null, d := 2) -> void:
		source = src
		density = d

	## [b]_get_width[/b]() -> int[br]
	## The width it's shown at.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] int: the original art's width
	func _get_width() -> int:
		return source.get_width() / density

	## [b]_get_height[/b]() -> int[br]
	## The height it's shown at.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] int: the original art's height
	func _get_height() -> int:
		return source.get_height() / density

	## [b]_has_alpha[/b]() -> bool[br]
	## Whether it has transparency.[br]
	## [b]Inputs:[/b] none.[br]
	## [b]Outputs:[/b] bool: the PNG's answer
	func _has_alpha() -> bool:
		return source.has_alpha()

	## [b]_is_pixel_opaque[/b](_x: int, _y: int) -> bool[br]
	## Whether a pixel is opaque (for clicks): treated as opaque.[br]
	## [b]Inputs:[/b][br]
	## - [param _x] (int): the pixel's x (unused)[br]
	## - [param _y] (int): the pixel's y (unused)[br]
	## [b]Outputs:[/b] bool: true
	func _is_pixel_opaque(_x: int, _y: int) -> bool:
		return true

	## [b]_draw[/b](to: RID, pos: Vector2, modulate: Color, transpose: bool) -> void[br]
	## Draws the PNG at the shown size.[br]
	## [b]Inputs:[/b][br]
	## - [param to] (RID): the canvas item[br]
	## - [param pos] (Vector2): where[br]
	## - [param modulate] (Color): the tint[br]
	## - [param transpose] (bool): whether to swap x and y[br]
	## [b]Outputs:[/b] none.
	func _draw(to: RID, pos: Vector2, modulate: Color, transpose: bool) -> void:
		source.draw_rect(to, Rect2(pos, get_size()), false, modulate, transpose)

	## [b]_draw_rect[/b](to: RID, rect: Rect2, tile: bool, modulate: Color, transpose: bool) ->
	## void[br]
	## Draws the PNG stretched over a rectangle.[br]
	## [b]Inputs:[/b][br]
	## - [param to] (RID): the canvas item[br]
	## - [param rect] (Rect2): where[br]
	## - [param tile] (bool): whether to tile it[br]
	## - [param modulate] (Color): the tint[br]
	## - [param transpose] (bool): whether to swap x and y[br]
	## [b]Outputs:[/b] none.
	func _draw_rect(to: RID, rect: Rect2, tile: bool, modulate: Color, transpose: bool) -> void:
		source.draw_rect(to, rect, tile, modulate, transpose)

	## [b]_draw_rect_region[/b](to: RID, rect: Rect2, src: Rect2, modulate: Color, transpose: bool,
	## clip_uv: bool) -> void[br]
	## Draws part of the PNG over a rectangle (the region given at the shown size).[br]
	## [b]Inputs:[/b][br]
	## - [param to] (RID): the canvas item[br]
	## - [param rect] (Rect2): where[br]
	## - [param src] (Rect2): the part, in shown pixels[br]
	## - [param modulate] (Color): the tint[br]
	## - [param transpose] (bool): whether to swap x and y[br]
	## - [param clip_uv] (bool): whether to clip the UVs[br]
	## [b]Outputs:[/b] none.
	func _draw_rect_region(to: RID, rect: Rect2, src: Rect2, modulate: Color, transpose: bool, clip_uv: bool) -> void:
		source.draw_rect_region(to, rect, Rect2(src.position * density, src.size * density), modulate, transpose, clip_uv)


## [b]_ready[/b]() -> void[br]
## Builds the game's UI theme and makes it the default.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	theme = _build_theme()
	get_tree().root.theme = theme


## [b]sprite[/b](id: String) -> Texture2D[br]
## A sprite by id: its PNG (shown at its original size if it's 2x), a recolour of another, or a
## magenta checker when missing. Kept once made.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the sprite id[br]
## [b]Outputs:[/b] Texture2D: the texture
func sprite(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var path := SPRITE_DIR + id + ".png"
	var tex: Texture2D
	if ResourceLoader.exists(path):
		tex = load(path)
		var d := _density(id, tex.get_size())
		if d > 1:
			tex = HiRes.new(tex, d)
	elif RECOLORS.has(id) and has_sprite(RECOLORS[id].base):
		var base := sprite(RECOLORS[id].base)
		tex = _textured(recolor(image(base), RECOLORS[id].swap), density(base))
	else:
		push_warning("Missing sprite: %s" % path)
		tex = _missing()
	_cache[id] = tex
	return tex


## [b]_density[/b](id: String, px: Vector2) -> int[br]
## 2 for a double-resolution sprite of this id and pixel size, else 1.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the sprite id[br]
## - [param px] (Vector2): the PNG's pixel size[br]
## [b]Outputs:[/b] int: 1 or 2
func _density(id: String, px: Vector2) -> int:
	var size_1x: int = SIZE_1X.get(id, SIZE_1X_DEFAULT)
	for k: String in SIZE_1X:
		if k.ends_with("_") and id.begins_with(k):
			size_1x = SIZE_1X[k]
	return 2 if maxf(px.x, px.y) > size_1x else 1


## [b]density[/b](tex: Texture2D) -> int[br]
## How many PNG pixels a sprite has per on-screen pixel of the original art (1, or 2 for 2x
## sprites).[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the sprite[br]
## [b]Outputs:[/b] int: 1, or 2 for a 2x sprite
func density(tex: Texture2D) -> int:
	return tex.density if tex is HiRes else 1


## [b]full_res[/b](tex: Texture2D) -> Texture2D[br]
## A sprite at full resolution: a 2x sprite's own PNG, at its pixel size, not its shown size.[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the sprite[br]
## [b]Outputs:[/b] Texture2D: the full-resolution texture
func full_res(tex: Texture2D) -> Texture2D:
	return tex.source if tex is HiRes else tex


## [b]image[/b](tex: Texture2D) -> Image[br]
## A sprite's pixels at full resolution.[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the sprite[br]
## [b]Outputs:[/b] Image: its pixels (null if it has none)
func image(tex: Texture2D) -> Image:
	return full_res(tex).get_image()


## [b]_textured[/b](img: Image, d: int) -> Texture2D[br]
## A texture of these pixels, shown at 1/d size.[br]
## [b]Inputs:[/b][br]
## - [param img] (Image): the pixels[br]
## - [param d] (int): their density[br]
## [b]Outputs:[/b] Texture2D: the texture
func _textured(img: Image, d: int) -> Texture2D:
	var tex := ImageTexture.create_from_image(img)
	return HiRes.new(tex, d) if d > 1 else tex


## [b]has_sprite[/b](id: String) -> bool[br]
## Whether there's a sprite for this id: its own PNG, or a recolour of one.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the sprite id[br]
## [b]Outputs:[/b] bool: true if there is one
func has_sprite(id: String) -> bool:
	return ResourceLoader.exists(SPRITE_DIR + id + ".png") or (RECOLORS.has(id) and has_sprite(RECOLORS[id].base))


## [b]recolor[/b](src: Image, swap: Dictionary, rows: Array) -> Image[br]
## A copy of `src` with palette colours swapped: `swap` maps PALETTE letters to letters ({"g": "O"}:
## light grey becomes orange), along with their SHADES (a lit edge of light grey becomes a lit edge
## of orange). rows = [first, last] limits it to those rows (a hero's torso); every pixel is swapped
## at most once.[br]
## [b]Inputs:[/b][br]
## - [param src] (Image): the pixels[br]
## - [param swap] (Dictionary): {from letter: to letter}[br]
## - [param rows] (Array) (optional, default []): [first, last] rows to change ([] for all)[br]
## [b]Outputs:[/b] Image: the recoloured copy
func recolor(src: Image, swap: Dictionary, rows: Array = []) -> Image:
	var img: Image = src.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	var colors := {}
	for from in swap:
		for f in SHADES:
			colors[shade(PALETTE[from], f)] = shade(PALETTE[swap[from]], f)
	if colors.is_empty():
		return img
	var y0: int = rows[0] if not rows.is_empty() else 0
	var y1: int = mini(rows[1] + 1, img.get_height()) if not rows.is_empty() else img.get_height()
	for y in range(y0, y1):
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				for from in colors:
					if _same_color(c, from):
						img.set_pixel(x, y, colors[from])
						break
	return img


## [b]shade[/b](c: Color, f: float) -> Color[br]
## A palette colour's shade: f > 0 lightens it by f (the lit top-left edge), f < 0 darkens it by -f
## (the half-shade toward the bottom-right), 0 is the colour itself.[br]
## [b]Inputs:[/b][br]
## - [param c] (Color): the palette colour[br]
## - [param f] (float): how much to lighten (> 0) or darken (< 0)[br]
## [b]Outputs:[/b] Color: the shade
func shade(c: Color, f: float) -> Color:
	return c.lightened(f) if f > 0.0 else c.darkened(-f)


## [b]_same_color[/b](a: Color, b: Color) -> bool[br]
## Equal once stored in a PNG (8 bits per channel).[br]
## [b]Inputs:[/b][br]
## - [param a] (Color): a colour[br]
## - [param b] (Color): another colour[br]
## [b]Outputs:[/b] bool: true if they're the same once stored
func _same_color(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.003 and absf(a.g - b.g) < 0.003 and absf(a.b - b.b) < 0.003


## [b]_missing[/b]() -> Texture2D[br]
## A loud magenta checker for a sprite id with no PNG, so it's easy to spot.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Texture2D: the checker texture
func _missing() -> Texture2D:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			img.set_pixel(x, y, Color.MAGENTA if (x / 2 + y / 2) % 2 == 0 else Color.BLACK)
	return ImageTexture.create_from_image(img)


## [b]hero_sprite[/b](cls: String, gear: Dictionary) -> Texture2D[br]
## A hero wearing their gear: weapon in hand, armor recoloring the torso (trinkets don't show). gear
## = {"weapon": equipment id or "", "armor": equipment id or ""}; no gear (the class's own look in
## menus) is bare hands and plain clothes. Built from the class's PNG: armor
## swaps the torso's palette colours (CLASS_TORSO) for the armor's, and the weapon's PNG is drawn
## with its grip (WEAPON_GRIPS) on the hand (CLASS_HAND).[br]
## [b]Inputs:[/b][br]
## - [param cls] (String): the class id[br]
## - [param gear] (Dictionary) (optional, default {}): {slot: gear id} (only weapon and armor
##   show)[br]
## [b]Outputs:[/b] Texture2D: the sprite
func hero_sprite(cls: String, gear: Dictionary = {}) -> Texture2D:
	var weapon_id: String = gear.get("weapon", "")
	var armor_id: String = gear.get("armor", "")
	var key := "hero_%s_%s_%s" % [cls, weapon_id, armor_id]
	if _cache.has(key):
		return _cache[key]
	if not has_sprite(cls):
		return sprite(cls)
	var torso: Dictionary = CLASS_TORSO.get(cls, {})
	var armor: Dictionary = Data.EQUIPMENT.get(armor_id, {}).get("look", {})
	var swap := {}
	if not armor.is_empty() and not torso.is_empty():
		for ch in torso.light:
			swap[ch] = armor.light
		for ch in torso.dark:
			swap[ch] = armor.dark
	# Only gear actually worn shows: no weapon, bare hands.
	var w_sprite: String = Data.EQUIPMENT.get(weapon_id, {}).get("look", "")
	var has_weapon := w_sprite != "" and has_sprite(w_sprite)
	# Hand, grip and torso rows are in original (1x) pixels: built at the higher of the body's and the
	# weapon's resolution, a 1x part is scaled up to match.
	var d := density(sprite(cls))
	if has_weapon:
		d = maxi(d, density(sprite(w_sprite)))
	var rows: Array = torso.get("rows", [])
	if not rows.is_empty():
		rows = [rows[0] * d, (rows[1] + 1) * d - 1]
	var img := recolor(_image_at(sprite(cls), d), swap, rows)
	if has_weapon:
		var hand: Vector2i = CLASS_HAND.get(cls, Vector2i(12, 8))
		var origin: Vector2i = (hand - WEAPON_GRIPS.get(w_sprite, Vector2i.ZERO)) * d
		var w_img: Image = _image_at(sprite(w_sprite), d)
		for y in w_img.get_height():
			for x in w_img.get_width():
				var p := origin + Vector2i(x, y)
				var c := w_img.get_pixel(x, y)
				if c.a > 0.5 and p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
					img.set_pixel(p.x, p.y, c)
	var tex := _textured(img, d)
	_cache[key] = tex
	return tex


## [b]_image_at[/b](tex: Texture2D, d: int) -> Image[br]
## A sprite's pixels at density d (a 1x sprite is scaled up, pixel for pixel).[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the sprite[br]
## - [param d] (int): the density wanted[br]
## [b]Outputs:[/b] Image: its pixels
func _image_at(tex: Texture2D, d: int) -> Image:
	var img: Image = image(tex).duplicate()
	var k := d / density(tex)
	if k > 1:
		img.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	return img


## [b]icon[/b](id: String) -> Texture2D[br]
## A UI icon by name (i_<name>).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the icon's name[br]
## [b]Outputs:[/b] Texture2D: the texture
func icon(id: String) -> Texture2D:
	return sprite("i_" + id)


const FX_ICONS := {"slash": "a_slash", "smash": "a_smash", "arrow": "a_arrow", "magic": "a_magic", "fire": "a_fire",
	"frost": "a_frost", "poison": "a_poison", "heal": "s_regen", "buff": "t_buff", "shield": "t_defend",
	"smoke": "s_evade", "mana": "i_mana", "debuff": "t_debuff"}


## [b]item_icon[/b](id: String) -> Texture2D[br]
## Icon for a bag entry: a consumable item or a piece of gear.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] Texture2D: the icon
func item_icon(id: String) -> Texture2D:
	if Data.EQUIPMENT.has(id):
		var e: Dictionary = Data.EQUIPMENT[id]
		if e.slot == "weapon":
			return sprite("wi_" + id) if has_sprite("wi_" + id) else sprite(e.look)
		return sprite("g_" + id)
	if has_sprite("it_" + id):
		return sprite("it_" + id)
	return sprite("i_item")


## [b]passive_icon[/b](p: Dictionary) -> Texture2D[br]
## A passive's icon: its own p_<id> sprite, its weapon's icon (weapon passives), or the generic one.[br]
## [b]Inputs:[/b][br]
## - [param p] (Dictionary): the passive ({"id", "name", "desc", "item"})[br]
## [b]Outputs:[/b] Texture2D: the icon
func passive_icon(p: Dictionary) -> Texture2D:
	if has_sprite("p_" + str(p.get("id", ""))):
		return sprite("p_" + p.id)
	if p.has("item"):
		return item_icon(p.item)
	return sprite("s_passive")


## [b]action_icon[/b](id: String) -> Texture2D[br]
## Icon for an ability, cantrip or item. Cantrips and most abilities have their own; the rest show
## their effect.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## [b]Outputs:[/b] Texture2D: the icon
func action_icon(id: String) -> Texture2D:
	var a: Dictionary = Data.action(id)
	if a.get("kind", "") == "item":
		return item_icon(id)
	if a.get("kind", "") == "cantrip" and has_sprite("c_" + id):
		return sprite("c_" + id)
	if a.get("kind", "") == "ability" and has_sprite("ab_" + id):
		return sprite("ab_" + id)
	return sprite(FX_ICONS.get(a.get("fx", ""), "i_ability"))


## [b]backdrop[/b](floor_num: int) -> Texture2D[br]
## The dungeon behind combat, the path, menus and event rooms: backdrop_<floor>.png (640x360, one
## pixel per screen pixel of the 640x360 view); a floor without its own shows backdrop_1.png.[br]
## [b]Inputs:[/b][br]
## - [param floor_num] (int) (optional, default 1): the floor[br]
## [b]Outputs:[/b] Texture2D: the backdrop
func backdrop(floor_num: int = 1) -> Texture2D:
	var path := SPRITE_DIR + "backdrop_%d.png" % floor_num
	if not ResourceLoader.exists(path):
		path = SPRITE_DIR + "backdrop_1.png"
	return load(path)


## [b]box[/b](bg: Color, border: Color, border_w: int, margin: int) -> StyleBoxFlat[br]
## A flat panel style with a border.[br]
## [b]Inputs:[/b][br]
## - [param bg] (Color): the fill colour[br]
## - [param border] (Color): the border colour[br]
## - [param border_w] (int) (optional, default 1): the border's width[br]
## - [param margin] (int) (optional, default 4): the inner padding[br]
## [b]Outputs:[/b] StyleBoxFlat: the style
func box(bg: Color, border: Color, border_w := 1, margin := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_content_margin_all(margin)
	sb.content_margin_top = margin - 1
	sb.content_margin_bottom = margin - 1
	sb.anti_aliasing = false
	return sb


## [b]frame[/b](id: String, margin: int, patch: int) -> StyleBoxTexture[br]
## A UI frame: ui_<name>.png drawn as a 9-slice (its outer `patch` pixels stay put, the middle
## stretches), with the same inner spacing as box() (content `margin`, one less top and bottom).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the frame's name (ui_<name>.png)[br]
## - [param margin] (int) (optional, default 4): the inner padding[br]
## - [param patch] (int) (optional, default 2): the pixels at each edge that stay put[br]
## [b]Outputs:[/b] StyleBoxTexture: the style
func frame(id: String, margin := 4, patch := 2) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(SPRITE_DIR + id + ".png")
	sb.set_texture_margin_all(patch)
	sb.set_content_margin_all(margin)
	sb.content_margin_top = margin - 1
	sb.content_margin_bottom = margin - 1
	return sb


## [b]_build_theme[/b]() -> Theme[br]
## The game's theme: fonts, pixel frames for panels and buttons, tooltips and fields.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Theme: the theme
func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10
	t.set_stylebox("panel", "Panel", frame("ui_panel", 6, 3))
	var glass := frame("ui_panel", 6, 3)
	glass.modulate_color = Color(1, 1, 1, 0.93)  # PanelContainers let a little of the scene through
	t.set_stylebox("panel", "PanelContainer", glass)
	t.set_stylebox("normal", "Button", frame("ui_button"))
	t.set_stylebox("hover", "Button", frame("ui_button_hover"))
	t.set_stylebox("pressed", "Button", frame("ui_button_pressed"))
	t.set_stylebox("focus", "Button", frame("ui_focus"))
	t.set_stylebox("disabled", "Button", frame("ui_button_disabled"))
	t.set_color("font_color", "Button", Color("eeeaff"))
	t.set_color("font_hover_color", "Button", Color("fff4c0"))
	t.set_color("font_disabled_color", "Button", Color("6a6590"))
	t.set_stylebox("normal", "LineEdit", frame("ui_field"))
	t.set_stylebox("focus", "LineEdit", frame("ui_field_focus"))
	t.set_color("font_color", "Label", Color("eeeaff"))
	t.set_stylebox("normal", "RichTextLabel", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("background", "ProgressBar", box(Color("120f22"), Color("000000"), 1, 0))
	t.set_stylebox("fill", "ProgressBar", box(Color("c0392b"), Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("panel", "TooltipPanel", frame("ui_tooltip"))
	t.set_font_size("font_size", "TooltipLabel", 8)
	t.set_color("font_color", "TooltipLabel", Color("eeeaff"))
	return t


## Badge color for each kind of map room.
const NODE_COLORS := {
	"combat": Color("a7b0c0"), "elite": Color("e05545"), "shop": Color("f1c40f"), "trap": Color("c98d6b"),
	"curse": Color("b267d6"), "boon": Color("fff07a"), "puzzle": Color("7fd8e8"), "rest": Color("e67e22"),
	"boss": Color("8fd14f"), "unknown": Color("eeeaff"),
}
const BOSS_SPRITES := {1: "mire_king"}


## [b]node_icon[/b](type: String, floor_num: int) -> Texture2D[br]
## A door kind's icon.[br]
## [b]Inputs:[/b][br]
## - [param type] (String): the door kind[br]
## - [param floor_num] (int) (optional, default 1): the floor (for the boss's)[br]
## [b]Outputs:[/b] Texture2D: the icon
func node_icon(type: String, floor_num := 1) -> Texture2D:
	if type == "boss":
		return sprite(BOSS_SPRITES.get(floor_num, "mire_king"))
	return sprite("icon_" + type)


## [b]node_color[/b](type: String) -> Color[br]
## A door kind's colour (its light and accents).[br]
## [b]Inputs:[/b][br]
## - [param type] (String): the door kind[br]
## [b]Outputs:[/b] Color: the colour
func node_color(type: String) -> Color:
	return NODE_COLORS.get(type, Color.WHITE)


## [b]label[/b](text: String, size: int, color: Color) -> Label[br]
## Small helpers for building UI in code.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text (tokens spelled out)[br]
## - [param size] (int) (optional, default 10): the font size[br]
## - [param color] (Color) (optional, default Color("eeeaff")): the text colour[br]
## [b]Outputs:[/b] Label: the label
func label(text: String, size := 10, color := Color("eeeaff")) -> Label:
	var l := Label.new()
	l.text = words(text)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


# Resources are shown as icons, not words: text says {mana} / {sta} / {hp}, which rich() turns into
# the icons and words() into "Mana" / "Stamina" / "HP" (tooltips). Money is {coins:<copper>} (see
# money()): each coin's count and icon. Stats are an icon followed by their short name: {atk} -> [sword] ATK.
const STAT_ICONS := {"hp": "i_hp", "mana": "i_mana", "stamina": "i_stamina", "coins": "i_gold", "atk": "i_atk",
	"int": "i_mag", "dex": "i_dex", "def": "i_dodge", "pres": "i_def", "mres": "i_ward", "spd": "i_spd"}
const STAT_TOKENS := {"{mana}": ["i_mana", "Mana"], "{sta}": ["i_stamina", "Stamina"], "{hp}": ["i_hp", "HP"]}
const COIN_ICONS := {"gold": "i_gold", "silver": "i_silver", "copper": "i_copper"}
# The same coins lying flat (on the shop's table and in its stacks), shown 16x8.
const COIN_FLAT_ICONS := {"gold": "i_gold_flat", "silver": "i_silver_flat", "copper": "i_copper_flat"}
const COIN_COLORS := {"gold": Color("f1c40f"), "silver": Color("c8d0dc"), "copper": Color("e08a4a")}
const STAT_ABBR_TOKENS := {"{atk}": "atk", "{int}": "int", "{dex}": "dex", "{def}": "def", "{pres}": "pres",
	"{mres}": "mres", "{spd}": "spd"}
# Stats spelled out in full after their icon in descriptive text (tight spots use Data.STAT_NAMES).
const RICH_NAMES := {"int": "Intellect"}
# {s:poison} etc.: a status's own icon (rich) or its name (words).
var _status_token := RegEx.create_from_string("\\{s:(\\w+)\\}")
# Plain words in event and combat text that rich() shows as icons too (see iconize()).
var _stat_word := RegEx.create_from_string("\\b(INT|Intellect|ATK|DEX|DEF|PRES|MRES|SPD|HP)\\b")
var _coins_token := RegEx.create_from_string("\\{coins:(-?\\d+)\\}")


## [b]money[/b](copper: int) -> String[br]
## An amount of money (in copper) as a text token: rich() shows it as coins ("1[gold] 4[silver]"),
## words() as "1 gold 4 silver".[br]
## [b]Inputs:[/b][br]
## - [param copper] (int): the amount[br]
## [b]Outputs:[/b] String: the token text
func money(copper: int) -> String:
	return "{coins:%d}" % copper


## [b]coins[/b](copper: int) -> Array[br]
## Money split into coins, biggest first, converted up as far as it goes: 142 copper -> [["gold",
## 1], ["silver", 4], ["copper", 2]]. Coins with a count of 0 are left out (all of them for 0, which
## is [["copper", 0]]).[br]
## [b]Inputs:[/b][br]
## - [param copper] (int): the amount[br]
## [b]Outputs:[/b] Array: [[coin, count], ...]
func coins(copper: int) -> Array:
	var out: Array = []
	var left := absi(copper)
	for c in Data.COINS:
		var n: int = left / Data.COIN_VALUES[c]
		left -= n * Data.COIN_VALUES[c]
		if n > 0:
			out.append([c, n])
	return out if not out.is_empty() else [["copper", 0]]


# Keyword colours in descriptive text (tooltips, cards, event text, the combat log; see keywords()).
# Buttons, titles and floating numbers stay plain.
const KEYWORD_COLORS := {
	"hp": "ff5a5a", "mana": "6fa8ff", "stamina": "c8e86b", "atk": "ff9f43", "int": "c08cff", "dex": "3fd0b0",
	"def": "8fb0d8", "spd": "9ff0ff", "enemy": "c94040", "ally": "5dff7a", "physical": "d8b98a", "magic": "ff8ad8",
	"buff": "9ef0a0", "debuff": "b77cff", "perfect": "f1c40f", "good": "ffffff", "miss": "8a8a99",
}
# Which colour each stat / resource token takes ({hp} -> hp...).
const TOKEN_KEYWORDS := {"{hp}": "hp", "{mana}": "mana", "{sta}": "stamina", "{atk}": "atk", "{int}": "int",
	"{dex}": "dex", "{def}": "def", "{pres}": "def", "{mres}": "def", "{spd}": "spd"}
# Words coloured by kind (whole words, any case). Status names are added from Data.STATUSES.
const KEYWORD_WORDS := {
	"hp": ["HP"], "mana": ["Mana"], "stamina": ["Stamina"], "atk": ["ATK", "attack power"],
	"int": ["INT", "Intellect"], "dex": ["DEX", "Dexterity"], "def": ["DEF", "PRES", "MRES", "Defense"], "spd": ["SPD", "Speed"],
	"enemy": ["enemy", "enemies", "an enemy", "foe", "foes", "monster", "monsters"],
	# "your" alone stays plain ("your turn", "your bag"); only who an effect lands on is green.
	"ally": ["you", "yourself", "your allies", "your ally", "your party", "ally", "allies", "an ally", "party", "the party"],
	"physical": ["physical"], "magic": ["magic", "magical"],
	"debuff": ["poison", "poisons", "burn", "burns", "bleed", "bleeds", "stun", "stuns", "slow", "slows", "wound",
		"wounds", "weaken", "weakens", "cripple", "cripples", "disorient", "disorients"],
	"buff": ["shield", "shields", "empowers", "fortifies", "evade"],
}
# Statuses that help whoever has them (the rest hurt).
const BUFFS := ["atk_up", "rage", "def_up", "haste", "shield", "evade", "steady", "iron_will", "coated"]
var _keyword_re: RegEx       # built on first use (needs Data's status names)
var _keyword_of := {}        # lower-case word -> kind
var _quality_re := RegEx.create_from_string("\\b(Perfect|Good|Miss)\\b")  # case matters: "good" is just a word
var _markup_re := RegEx.create_from_string("\\[[^\\]]*\\]|\\{[^}]*\\}")


## [b]keywords[/b](text: String) -> String[br]
## Text with its keywords coloured as BBCode: stats, resources, coins, enemies (dark red), you and
## your allies (green), damage types, statuses (buffs green, debuffs purple) and QTE results. BBCode
## tags are left alone; {hp}-style tokens are wrapped so the stat name after the icon is coloured
## too.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text (BBCode and tokens allowed)[br]
## [b]Outputs:[/b] String: the coloured BBCode
func keywords(text: String) -> String:
	if _keyword_re == null:
		_build_keywords()
	var out := ""
	var at := 0
	for m in _markup_re.search_all(text):
		out += _color_words(text.substr(at, m.get_start() - at))
		var tag := m.get_string()
		out += "[color=#%s]%s[/color]" % [KEYWORD_COLORS[TOKEN_KEYWORDS[tag]], tag] if TOKEN_KEYWORDS.has(tag) else tag
		at = m.get_end()
	return out + _color_words(text.substr(at))


## [b]_color_words[/b](s: String) -> String[br]
## Colours the keywords in a stretch of plain text (no tags or tokens in it).[br]
## [b]Inputs:[/b][br]
## - [param s] (String): the text[br]
## [b]Outputs:[/b] String: the coloured BBCode
func _color_words(s: String) -> String:
	if s == "":
		return s
	var matches := _keyword_re.search_all(s)
	matches.reverse()
	for m in matches:
		var kind: String = _keyword_of.get(m.get_string().to_lower(), "")
		if kind != "":
			s = s.left(m.get_start()) + "[color=#%s]%s[/color]" % [KEYWORD_COLORS[kind], m.get_string()] + s.substr(m.get_end())
	matches = _quality_re.search_all(s)
	matches.reverse()
	for m in matches:
		var kind := m.get_string().to_lower()
		s = s.left(m.get_start()) + "[color=#%s]%s[/color]" % [KEYWORD_COLORS[kind], m.get_string()] + s.substr(m.get_end())
	return s


## [b]_build_keywords[/b]() -> void[br]
## Builds the keyword regex and lookup from KEYWORD_WORDS plus every status's name.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _build_keywords() -> void:
	var words_by_kind := KEYWORD_WORDS.duplicate(true)
	for id in Data.STATUSES:
		var kind := "buff" if BUFFS.has(id) else "debuff"
		words_by_kind[kind] = words_by_kind.get(kind, []) + [Data.STATUSES[id].name]
	var all: Array = []
	for kind in words_by_kind:
		for w in words_by_kind[kind]:
			_keyword_of[w.to_lower()] = kind
			all.append(w)
	all.sort_custom(func(a, b): return a.length() > b.length())  # "an enemy" before "enemy"
	var alts: Array = all.map(func(w): return _regex_escape(w))
	_keyword_re = RegEx.create_from_string("(?i)\\b(%s)\\b" % "|".join(alts))


## [b]_regex_escape[/b](s: String) -> String[br]
## Escapes a word for use in a regex.[br]
## [b]Inputs:[/b][br]
## - [param s] (String): the word[br]
## [b]Outputs:[/b] String: the escaped word
static func _regex_escape(s: String) -> String:
	var out := ""
	for ch in s:
		out += ("\\" + ch) if "\\^$.|?*+()[]{}".contains(ch) else ch
	return out


## [b]_coin_bbcode[/b](c: Array, colored: bool) -> String[br]
## One coin of coins() as BBCode: its count (in the coin's colour when colored) and its icon.[br]
## [b]Inputs:[/b][br]
## - [param c] (Array): [coin, count][br]
## - [param colored] (bool): whether the count is coloured[br]
## [b]Outputs:[/b] String: the BBCode
func _coin_bbcode(c: Array, colored: bool) -> String:
	var count := "[color=#%s]%d[/color]" % [COIN_COLORS[c[0]].to_html(false), c[1]] if colored else str(c[1])
	return count + "[img=8x8]%s[/img]" % _inline_path(COIN_ICONS[c[0]])


## [b]rich[/b](text: String, colored: bool) -> String[br]
## Text with resources and stats as inline icons, as BBCode (for RichTextLabels such as the combat
## log and event text): {mana} / {sta} / {hp} and the word HP become icons; {coins:N} becomes coins;
## {atk} / {dex}... and the words ATK, DEX... become an icon followed by the short name;
## {s:<status>} becomes the status's icon. colored: keyword colours (see keywords()); off for
## buttons and floating numbers.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text with tokens[br]
## - [param colored] (bool) (optional, default true): whether keywords get their colours[br]
## [b]Outputs:[/b] String: the BBCode
func rich(text: String, colored := true) -> String:
	text = iconize(text)
	if colored:
		text = keywords(text)
	for m in _coins_token.search_all(text):
		var parts: Array = coins(int(m.get_string(1))).map(func(c): return _coin_bbcode(c, colored))
		text = text.replace(m.get_string(), ("-" if m.get_string(1).begins_with("-") else "") + " ".join(parts))
	for t in STAT_TOKENS:
		if text.contains(t):
			text = text.replace(t, "[img=8x8]%s[/img]" % _inline_path(STAT_TOKENS[t][0]))
	for t in STAT_ABBR_TOKENS:
		if text.contains(t):
			var k: String = STAT_ABBR_TOKENS[t]
			text = text.replace(t, "[img=8x8]%s[/img]%s" % [_inline_path(STAT_ICONS[k]), RICH_NAMES.get(k, Data.STAT_NAMES[k])])
	for m in _status_token.search_all(text):
		text = text.replace(m.get_string(), "[img=8x8]%s[/img]" % _inline_path("s_" + m.get_string(1)))
	return text


## [b]iconize[/b](text: String) -> String[br]
## Plain stat words ("HP", "DEX", "INT"...) as their tokens, so rich() draws them as icons.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text[br]
## [b]Outputs:[/b] String: the text with stat words as tokens
func iconize(text: String) -> String:
	var matches := _stat_word.search_all(text)
	matches.reverse()  # replace from the end so earlier offsets stay valid
	for m in matches:
		var key := "int" if m.get_string(1) == "Intellect" else m.get_string(1).to_lower()
		text = text.left(m.get_start()) + "{%s}" % key + text.substr(m.get_end())
	return text


## [b]has_icons[/b](text: String) -> bool[br]
## Whether rich() would draw any icon in this text (otherwise a plain Label is enough).[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text[br]
## [b]Outputs:[/b] bool: true if it has any
func has_icons(text: String) -> bool:
	return iconize(text).contains("{")


## [b]words[/b](text: String) -> String[br]
## The same text with the tokens spelled out (tooltips and plain labels).[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text with tokens[br]
## [b]Outputs:[/b] String: the plain text
func words(text: String) -> String:
	for t in STAT_TOKENS:
		text = text.replace(t, STAT_TOKENS[t][1])
	for m in _coins_token.search_all(text):
		var parts: Array = coins(int(m.get_string(1))).map(func(c): return "%d %s" % [c[1], c[0]])
		text = text.replace(m.get_string(), ("-" if m.get_string(1).begins_with("-") else "") + " ".join(parts))
	for t in STAT_ABBR_TOKENS:
		var k: String = STAT_ABBR_TOKENS[t]
		text = text.replace(t, RICH_NAMES.get(k, Data.STAT_NAMES[k]))
	for m in _status_token.search_all(text):
		text = text.replace(m.get_string(), "")
	return text.replace("  ", " ")


## [b]_inline_path[/b](id: String) -> String[br]
## A path BBCode [img] can load a sprite from (generated sprites are registered under one).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the sprite id[br]
## [b]Outputs:[/b] String: the path
func _inline_path(id: String) -> String:
	var tex := sprite(id)
	if tex.resource_path == "":
		tex.take_over_path("res://__inline/%s.tres" % id)
	return tex.resource_path


## [b]button_need[/b](b: Button, font_size: int) -> float[br]
## Width a button needs to show its caption (and a side icon, and any badge on its right whose width
## the caller stored in the "badge_w" meta) at this font size, so nothing gets cut.[br]
## [b]Inputs:[/b][br]
## - [param b] (Button): the button[br]
## - [param font_size] (int): the font size to measure at[br]
## [b]Outputs:[/b] float: the width in pixels
func button_need(b: Button, font_size: int) -> float:
	if b.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return b.custom_minimum_size.x  # wraps instead of growing
	var font := b.get_theme_font("font")
	var w := 0.0
	for line in b.text.split("\n"):  # multi-line captions: the longest line
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	if b.icon and b.vertical_icon_alignment == VERTICAL_ALIGNMENT_CENTER and b.text != "":
		var iw := float(b.icon.get_width())
		var mx := b.get_theme_constant("icon_max_width")
		if mx > 0:
			iw = minf(iw, mx)
		w += iw + b.get_theme_constant("h_separation")
	var sb := b.get_theme_stylebox("normal")
	if sb:
		w += sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
	return ceilf(w + float(b.get_meta("badge_w", 0.0))) + 2.0


## [b]fit_buttons[/b](buttons: Array, max_width: float, exact: bool, min_font: int) -> void[br]
## Guardrail for a group of buttons that should look alike (a menu, a row of choices): they all get
## the same font size and width, and no caption is ever cut. They widen to fit the longest caption
## (up to max_width, if given); only if that isn't enough does the font shrink, never below
## min_font. exact: every button takes exactly max_width (e.g. a grid column).[br]
## [b]Inputs:[/b][br]
## - [param buttons] (Array): the buttons[br]
## - [param max_width] (float) (optional, default 0.0): the room each button may take[br]
## - [param exact] (bool) (optional, default false): whether they all get exactly max_width[br]
## - [param min_font] (int) (optional, default 6): the smallest font size allowed[br]
## [b]Outputs:[/b] none.
func fit_buttons(buttons: Array, max_width := 0.0, exact := false, min_font := 6) -> void:
	buttons = buttons.filter(func(b): return is_instance_valid(b) and b is Button and b.text != "")
	if buttons.is_empty():
		return
	var font_size: int = buttons[0].get_theme_font_size("font_size")
	for b in buttons:
		font_size = mini(font_size, b.get_theme_font_size("font_size"))
	var limit := max_width if max_width > 0.0 else INF
	var width := 0.0
	for b in buttons:
		width = maxf(width, b.custom_minimum_size.x)
	var need := 0.0
	while true:
		need = 0.0
		for b in buttons:
			need = maxf(need, button_need(b, font_size))
		if need <= limit or font_size <= min_font:
			break
		font_size -= 1
	width = limit if exact else minf(maxf(width, need), limit)
	for b in buttons:
		b.clip_text = false
		b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		b.add_theme_font_size_override("font_size", font_size)
		b.custom_minimum_size.x = width


## [b]fit_button_groups[/b](root: Node, width: float) -> void[br]
## Applies fit_buttons to every row or grid under `root` that holds two or more buttons, keeping
## each row within `width` (the space the rows have, e.g. an event room's body).[br]
## [b]Inputs:[/b][br]
## - [param root] (Node): where to look[br]
## - [param width] (float) (optional, default 600.0): the room the rows have[br]
## [b]Outputs:[/b] none.
func fit_button_groups(root: Node, width := 600.0) -> void:
	if not is_instance_valid(root):
		return
	for c in root.get_children():
		if c is HBoxContainer or c is GridContainer:
			var group: Array = c.get_children().filter(func(x): return x is Button and x.visible)
			if group.size() >= 2:
				# What's left for the buttons after the row's other parts (e.g. a hero's name).
				var others := 0.0
				for x in c.get_children():
					if not group.has(x) and x is Control and x.visible:
						others += x.get_combined_minimum_size().x
				var sep := float(c.get_theme_constant("h_separation" if c is GridContainer else "separation"))
				var per_row: int = group.size() if c is HBoxContainer else mini(group.size(), c.columns)
				var limit := (width - others - sep * (c.get_child_count() - 1 if c is HBoxContainer else per_row - 1)) / per_row
				fit_buttons(group, limit)
		fit_button_groups(c, width)


## [b]rich_label[/b](text: String, size: int, color: Color, colored: bool) -> RichTextLabel[br]
## A one-line label that shows {mana} / {sta} as baubles. colored: keyword colours (see rich()).[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the text with tokens[br]
## - [param size] (int) (optional, default 10): the font size[br]
## - [param color] (Color) (optional, default Color("eeeaff")): the text colour[br]
## - [param colored] (bool) (optional, default true): whether keywords get their colours[br]
## [b]Outputs:[/b] RichTextLabel: the label
func rich_label(text: String, size := 10, color := Color("eeeaff"), colored := true) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_color_override("default_color", color)
	l.text = rich(text, colored)
	return l


## [b]icon_label[/b](icon_id: String, text: String, size: int, color: Color) -> HBoxContainer[br]
## A small icon next to a label, e.g. a heart then "40/60".[br]
## [b]Inputs:[/b][br]
## - [param icon_id] (String): the icon's sprite id[br]
## - [param text] (String): the text[br]
## - [param size] (int) (optional, default 8): the font size[br]
## - [param color] (Color) (optional, default Color("eeeaff")): the text colour[br]
## [b]Outputs:[/b] HBoxContainer: the row
func icon_label(icon_id: String, text: String, size := 8, color := Color("eeeaff")) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 2)
	var tr := TextureRect.new()
	tr.texture = sprite(icon_id)
	tr.custom_minimum_size = Vector2(8, 8)
	tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	hb.add_child(tr)
	hb.add_child(label(text, size, color))
	return hb


## [b]coin_row[/b](copper: int, size: int, all: bool) -> HBoxContainer[br]
## Money as a row of coins, each icon followed by its count (biggest coin first, see coins()). all:
## gold, silver and copper are always shown, even at 0 (a purse: how much you have).[br]
## [b]Inputs:[/b][br]
## - [param copper] (int): the amount[br]
## - [param size] (int) (optional, default 8): the font size[br]
## - [param all] (bool) (optional, default false): show every kind of coin, even at 0[br]
## [b]Outputs:[/b] HBoxContainer: the row
func coin_row(copper: int, size := 8, all := false) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	var shown := coins(copper)
	if all:
		var counts := {}
		for c in shown:
			counts[c[0]] = c[1]
		shown = ["gold", "silver", "copper"].map(func(k): return [k, counts.get(k, 0)])
	for c in shown:
		hb.add_child(icon_label(COIN_ICONS[c[0]], str(c[1]), size, COIN_COLORS[c[0]]))
	hb.tooltip_text = words(Data.STAT_DESCS.coins)
	hb.mouse_filter = Control.MOUSE_FILTER_STOP
	return hb


## [b]bar[/b](fill: Color, h: int) -> ProgressBar[br]
## A plain progress bar with a coloured fill.[br]
## [b]Inputs:[/b][br]
## - [param fill] (Color): the fill colour[br]
## - [param h] (int) (optional, default 4): its height[br]
## [b]Outputs:[/b] ProgressBar: the bar
func bar(fill: Color, h := 4) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_stylebox_override("fill", box(fill, Color(0, 0, 0, 0), 0, 0))
	return b
