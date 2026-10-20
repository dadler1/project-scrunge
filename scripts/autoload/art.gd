extends Node
## Placeholder pixel art + UI theme.
## Sprites are drawn from ASCII maps below. To replace one with real art, drop a PNG at
## res://assets/sprites/<id>.png (e.g. warrior.png) and it is used automatically.

const SPRITE_DIR := "res://assets/sprites/"

const PALETTE := {
	"k": Color("1a1626"), "s": Color("f2c39b"), "S": Color("c98d6b"),
	"g": Color("a7b0c0"), "G": Color("5d6475"), "r": Color("c0392b"), "R": Color("7d1f1a"),
	"b": Color("3b6fd1"), "B": Color("243f86"), "n": Color("8a5a2b"), "N": Color("5a3a1a"),
	"y": Color("f1c40f"), "w": Color("f5f5f5"), "e": Color("4caf50"), "E": Color("2e7d32"),
	"p": Color("8e44ad"), "P": Color("5b2c6f"), "c": Color("7fd8e8"), "o": Color("3a3346"),
	"l": Color("8fd14f"), "L": Color("4f8a2a"), "O": Color("e67e22"),
}

const SPRITES := {
	"warrior": [
		"..............k.",
		".....kkkkk...kgk",
		"....kgggggk..kgk",
		"....kgGGGgk..kgk",
		"....ksskssk..kgk",
		"....kssssk...kgk",
		"...kkrrrrkk.kyk.",
		"..kgkrrrrrkkkyk.",
		"..kgkryyrrkssk..",
		"..kgkrrrrrkkk...",
		"..kgkRRRRRk.....",
		"...kkGGkGGk.....",
		"....kGGkGGk.....",
		"....kGk.kGk.....",
		"....knk.knk.....",
		"....kkk.kkk.....",
	],
	"hunter": [
		"................",
		".....kkkkk......",
		"....kEEEEEk.....",
		"...kEeeeeeEk....",
		"...kEksskskk.k..",
		"....kssssk..knk.",
		"...kkeeeekk.k.nk",
		"..ksknneeekkk.nk",
		"..kskeeeeeskw.nk",
		"...kkeeeeekk..nk",
		"....kNNNNNk..knk",
		"....knnknnk..kk.",
		"....knnknnk.....",
		"....knk.knk.....",
		"....kNk.kNk.....",
		"....kkk.kkk.....",
	],
	"mage": [
		".......kk.......",
		"......kPpk......",
		".....kPppk......",
		"....kPpppPk.....",
		"..kkPPyPPPPkk...",
		"....kssksk....k.",
		"....kssssk...kck",
		"...kpppppkk...k.",
		"..kppPpppskk.nk.",
		"..kpppPppkkssnk.",
		"..kppppPpk..knk.",
		".kppppppppk.knk.",
		".kpppppppppk.nk.",
		".kkkkkkkkkkk.nk.",
		"....knk.knk..nk.",
		"....kkk.kkk..kk.",
	],
	"rogue": [
		"................",
		".....kkkkk......",
		"....kooooook....",
		"...koPoooooPk...",
		"...kokssskok....",
		"...kkPPPPPkk....",
		"...koooooook....",
		"..ksoPooooPkk...",
		"..kskooyoooksk..",
		"...kkoooookkgk..",
		"....kPPPPPk.kgk.",
		"....kookook..kwk",
		"....kookook.....",
		"....kok.kok.....",
		"....kNk.kNk.....",
		"....kkk.kkk.....",
	],
	"slime": [
		"................",
		"................",
		"................",
		"................",
		"......kkkk......",
		"....kkllllkk....",
		"...klllwwllLk...",
		"..kllllwwlllLk..",
		"..kllwklllwklLk.",
		"..klllllllllllk.",
		".kllllkkkklllLLk",
		".kLlllllllllLLLk",
		".kLLLlllllLLLLLk",
		"..kkkkkkkkkkkkk.",
		"................",
		"................",
	],
	"cave_bat": [
		"................",
		"................",
		"................",
		"k..............k",
		"kk....k..k....kk",
		"kPk...kkkk...kPk",
		"kPPk.kPPPPk.kPPk",
		"kPPPkPrPPrPkPPPk",
		"kPPPPPPPPPPPPPPk",
		".kPPkPwPPwPkPPk.",
		"..kk.kPPPPk.kk..",
		"......kkkk......",
		"................",
		"................",
		"................",
		"................",
	],
	"goblin": [
		"................",
		"................",
		"......kkkk......",
		".kk..keeeek..kk.",
		".keekeeeeeekeek.",
		"..kkekyeekyekk..",
		"....keeeeeek....",
		"....kewwwwek....",
		".....keeeek.....",
		"....knnnnnnk....",
		"...keknnnnkek.k.",
		"...keknnnnkekgk.",
		"....kNNNNNNkgk..",
		"....kek..kek....",
		"....kek..kek....",
		"....kkk..kkk....",
	],
	"mire_king": [
		"...y..y..y..y...",
		"...yyyyyyyyyy...",
		"...yryyyyyyry...",
		"..kkkkkkkkkkkk..",
		".kLLLLLLLLLLLLk.",
		"kLlwwlLLLLlwwlLk",
		"kLlwklLLLLlwklLk",
		"kLllllllllllllLk",
		"kLlllllllllllLLk",
		"kLkkkkkkkkkkkkLk",
		"kLkrrwrrrrwrrkLk",
		"kLLkkkkkkkkkkLLk",
		"kLLLllllllllLLLk",
		".kLLLLLLLLLLLLk.",
		"kLLkkkkkkkkkkLLk",
		"kkk..........kkk",
	],
	# ---- event characters
	"merchant": [
		"................",
		".....kkkkkk.....",
		"....kNNNNNNk....",
		"...kNNnnnnNNk...",
		"...kNkssssskk...",
		"...kNskksksNk...",
		"...kNssssssNk...",
		"....kNsSSsNk....",
		"...kkNNNNNNkk...",
		"..knnkNyyNknnk..",
		".knnnnkNNknnnnk.",
		".knyynnkknnyynk.",
		".knyynnkknnyynk.",
		".knnnnkNNknnnnk.",
		"..kkkkNNNNkkkk..",
		"....kkk..kkk....",
	],
	"witch": [
		"........kk......",
		".......kPk......",
		"......kPPk......",
		".....kPPPPk.....",
		"....kPPyPPPk....",
		"..kkkkkkkkkkkk..",
		"....kllllllk....",
		"....klklklkk....",
		"....kllllllk..y.",
		"....klllwllk..n.",
		"...kkPPPPPPkk.n.",
		"..kPPPPPPPPPPkn.",
		"..kPlkPPPPkPlnk.",
		"..kk.kPPPPk.knk.",
		"....kPPPPPPk.n..",
		"...kkkkkkkkkkn..",
	],
	"fairy": [
		"................",
		".cc..........cc.",
		"cwwc...kk...cwwc",
		"cwwwc.kyyk.cwwwc",
		".cwwwkyyyykwwwc.",
		"..cwwksskskwwc..",
		"...cwkssssk.c...",
		"..cwwwkeekwwwc..",
		".cwwwkeeeekwwwc.",
		".cwwckeeeekcwwc.",
		"..cc.keeeek.cc..",
		".....kkeekk.....",
		"......kssk......",
		"......kkkk......",
		".......yy.......",
		"......y..y......",
	],
	"sphinx": [
		"................",
		"......kkkk......",
		"....kkyyyykk....",
		"...kyGGGGGGyk...",
		"..kyGggggggGyk..",
		"..kyGkkggkkGyk..",
		"..kyGgrggrgGyk..",
		"..kyGggggggGyk..",
		"..kyGggGGggGyk..",
		"..kyGgkkkkgGyk..",
		"..kyyGggggGyyk..",
		"..kyykGGGGkyyk..",
		"..kGGGGGGGGGGk..",
		"..kgggggggggGk..",
		"..kGGGGGGGGGGk..",
		"..kkkkkkkkkkkk..",
	],
	"rune_door": [
		"...kkkkkkkkkk...",
		"..kGGGGGGGGGGk..",
		".kGggggggggggGk.",
		".kGgccgggccggGk.",
		".kGgcgggggcggGk.",
		".kGggggkkggggGk.",
		".kGggggkkggggGk.",
		".kGgcgkyykgcgGk.",
		".kGgcgkyykgcgGk.",
		".kGggggkkggggGk.",
		".kGgcgggggcggGk.",
		".kGgccgggccggGk.",
		".kGggggggggggGk.",
		".kGggggggggggGk.",
		".kGGGGGGGGGGGGk.",
		".kkkkkkkkkkkkkk.",
	],
	# ---- map icons (11x11, drawn at 2x on map badges)
	"icon_combat": [
		"g.........g",
		".g.......g.",
		"..g.....g..",
		"...g...g...",
		"....g.g....",
		".....g.....",
		"....g.g....",
		"..yn...ny..",
		"..ny...yn..",
		".n.......n.",
		"n.........n",
	],
	"icon_elite": [
		"r.........r",
		"rr.......rr",
		".rrwwwwwrr.",
		"..wwwwwww..",
		".wwwwwwwww.",
		".wkkwwwkkw.",
		".wkkwwwkkw.",
		".wwwwkwwww.",
		"..wwwwwww..",
		"..wkwkwkw..",
		"...wwwww...",
	],
	"icon_shop": [
		"...NNNNN...",
		"....NyN....",
		"...nnnnn...",
		"..nnnnnnn..",
		".nnnnyynnn.",
		".nnnyNnnnn.",
		".nnnnyynnn.",
		".nnnnnNynn.",
		".nnnyynnnn.",
		"..nnnnnnn..",
		"...........",
	],
	"icon_trap": [
		"...........",
		"..w...w...w",
		"..g...g...g",
		".ggg.ggg.gg",
		".ggg.ggg.gg",
		"gggggggggg.",
		"GgGgGgGgGgG",
		"GGGGGGGGGGG",
		"NNNNNNNNNNN",
		"nNnNnNnNnNn",
		"...........",
	],
	"icon_curse": [
		"...........",
		"...........",
		"...ppppp...",
		"..pwwwwwp..",
		".pwwPPPwwp.",
		"pwwPPkPPwwp",
		".pwwPPPwwp.",
		"..pwwwwwp..",
		"...ppppp...",
		"...........",
		"...........",
	],
	"icon_boon": [
		".....y.....",
		".....y.....",
		"....yyy....",
		"yyyyyyyyyyy",
		".yyyyyyyyy.",
		"..yyyyyyy..",
		"...yyyyy...",
		"..yyy.yyy..",
		"..yy...yy..",
		".yy.....yy.",
		"...........",
	],
	"icon_puzzle": [
		"...ccccc...",
		"..cc...cc..",
		"..cc...cc..",
		".......cc..",
		"......cc...",
		".....cc....",
		".....cc....",
		"...........",
		".....cc....",
		".....cc....",
		"...........",
	],
	"icon_rest": [
		".....y.....",
		"....yy.....",
		"....yOy....",
		"...yOOy.y..",
		"...yOOOyy..",
		"..yOOyOOy..",
		"..yOyyyOy..",
		"...yyyyy...",
		".nNnnnnNn..",
		"..nNnnNn...",
		"...........",
	],
}

# Sprites that reuse another map with a palette swap.
const VARIANTS := {
	"goblin_brute": {"base": "goblin", "swap": {"e": "E", "y": "r", "n": "R", "N": "k", "g": "n"}},
}

var _cache := {}
var theme: Theme


func _ready() -> void:
	theme = _build_theme()
	get_tree().root.theme = theme


func sprite(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var tex: Texture2D
	var path := SPRITE_DIR + id + ".png"
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		tex = _generate(id)
	_cache[id] = tex
	return tex


func _generate(id: String) -> Texture2D:
	var rows: Array = []
	var swap := {}
	if VARIANTS.has(id):
		rows = SPRITES[VARIANTS[id].base]
		swap = VARIANTS[id].swap
	elif SPRITES.has(id):
		rows = SPRITES[id]
	else:
		rows = ["kkkk", "kwwk", "kwwk", "kkkk"]
	var w := 0
	for row in rows:
		w = max(w, row.length())
	var img := Image.create(w, rows.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			ch = swap.get(ch, ch)
			if PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
	return ImageTexture.create_from_image(img)


## Procedural dungeon backdrop at half resolution (shown at 2x).
func backdrop(floor_num: int = 1) -> Texture2D:
	var key := "backdrop_%d" % floor_num
	if _cache.has(key):
		return _cache[key]
	var path := SPRITE_DIR + key + ".png"
	if ResourceLoader.exists(path):
		_cache[key] = load(path)
		return _cache[key]
	var w := 320
	var h := 180
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337 + floor_num
	var wall_a := Color("2a2440")
	var wall_b := Color("231e36")
	var mortar := Color("17132a")
	var floor_a := Color("3b3149")
	var floor_b := Color("2f2740")
	var horizon := 95
	for y in h:
		for x in w:
			var c: Color
			if y < horizon:
				var brick_row := y / 8
				var offset := 8 if brick_row % 2 == 1 else 0
				if y % 8 == 0 or (x + offset) % 16 == 0:
					c = mortar
				else:
					c = wall_a if rng.randf() > 0.15 else wall_b
				c = c.darkened(0.35 * (1.0 - float(y) / horizon))
			else:
				var t := float(y - horizon) / (h - horizon)
				c = floor_a if (x / 4 + y / 4) % 2 == 0 or rng.randf() > 0.7 else floor_b
				c = c.lightened(0.08 * t)
			img.set_pixel(x, y, c)
	# Torches
	for tx: int in [60, 260]:
		for dy in range(30, 44):
			for dx in range(-1, 2):
				img.set_pixel(tx + dx, dy, Color("5a3a1a"))
		for i in 18:
			var fx := tx + rng.randi_range(-2, 2)
			var fy := 30 - rng.randi_range(0, 6)
			img.set_pixel(fx, fy, Color("f1c40f") if i % 3 else Color("e67e22"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func _box(bg: Color, border: Color, border_w := 1, margin := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_content_margin_all(margin)
	sb.content_margin_top = margin - 1
	sb.content_margin_bottom = margin - 1
	sb.anti_aliasing = false
	return sb


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10
	t.set_stylebox("panel", "Panel", _box(Color("1b1830"), Color("8a80c0"), 2, 6))
	t.set_stylebox("panel", "PanelContainer", _box(Color("1b1830ee"), Color("8a80c0"), 2, 6))
	t.set_stylebox("normal", "Button", _box(Color("2c2850"), Color("6a60a0")))
	t.set_stylebox("hover", "Button", _box(Color("3d3870"), Color("e8d8a0")))
	t.set_stylebox("pressed", "Button", _box(Color("4e4790"), Color("f1c40f")))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), Color("f1c40f")))
	t.set_stylebox("disabled", "Button", _box(Color("1f1c33"), Color("3a3560")))
	t.set_color("font_color", "Button", Color("eeeaff"))
	t.set_color("font_hover_color", "Button", Color("fff4c0"))
	t.set_color("font_disabled_color", "Button", Color("6a6590"))
	t.set_stylebox("normal", "LineEdit", _box(Color("120f22"), Color("6a60a0")))
	t.set_stylebox("focus", "LineEdit", _box(Color("120f22"), Color("f1c40f")))
	t.set_color("font_color", "Label", Color("eeeaff"))
	t.set_stylebox("normal", "RichTextLabel", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("background", "ProgressBar", _box(Color("120f22"), Color("000000"), 1, 0))
	t.set_stylebox("fill", "ProgressBar", _box(Color("c0392b"), Color(0, 0, 0, 0), 0, 0))
	return t


## Badge color for each kind of map room.
const NODE_COLORS := {
	"combat": Color("a7b0c0"), "elite": Color("e05545"), "shop": Color("f1c40f"), "trap": Color("c98d6b"),
	"curse": Color("b267d6"), "boon": Color("fff07a"), "puzzle": Color("7fd8e8"), "rest": Color("e67e22"),
	"boss": Color("8fd14f"),
}
const BOSS_SPRITES := {1: "mire_king"}


func node_icon(type: String, floor_num := 1) -> Texture2D:
	if type == "boss":
		return sprite(BOSS_SPRITES.get(floor_num, "mire_king"))
	return sprite("icon_" + type)


func node_color(type: String) -> Color:
	return NODE_COLORS.get(type, Color.WHITE)


## Small helpers for building UI in code.
func label(text: String, size := 10, color := Color("eeeaff")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func bar(fill: Color, h := 4) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_stylebox_override("fill", _box(fill, Color(0, 0, 0, 0), 0, 0))
	return b
