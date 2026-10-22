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
	"l": Color("8fd14f"), "L": Color("4f8a2a"), "O": Color("e67e22"), "u": Color("a8ccff"),
	"C": Color("3e8fa8"),
}

const HP_COLOR := Color("d83a3a")
const MANA_COLOR := Color("3d7cf0")
const RARITY_COLORS := {"common": Color("d0c8f0"), "uncommon": Color("7ee081"), "rare": Color("7fb2ff"), "epic": Color("d08cff")}

# Weapon each class holds when nothing is equipped, where its hand is (pixel in the 16x16
# body), and each weapon sprite's grip pixel. Armor recolors the torso rows of the body.
const CLASS_WEAPON := {"warrior": "w_iron_sword", "hunter": "w_short_bow", "mage": "w_apprentice_staff", "rogue": "w_dagger"}
const CLASS_HAND := {"warrior": Vector2i(12, 7), "hunter": Vector2i(12, 8), "mage": Vector2i(13, 9), "rogue": Vector2i(12, 9)}
const WEAPON_GRIPS := {
	"w_iron_sword": Vector2i(1, 7), "w_rusty_sword": Vector2i(1, 7), "w_apprentice_staff": Vector2i(1, 4),
	"w_oak_staff": Vector2i(1, 4), "w_short_bow": Vector2i(2, 4), "w_hunting_bow": Vector2i(2, 4), "w_dagger": Vector2i(1, 1),
	"w_bone_knife": Vector2i(1, 1), "w_war_axe": Vector2i(1, 7),
}
const CLASS_TORSO := {
	"warrior": {"rows": [6, 10], "light": ["r"], "dark": ["R"]},
	"hunter": {"rows": [6, 9], "light": ["e"], "dark": ["E"]},
	"mage": {"rows": [7, 12], "light": ["p"], "dark": ["P"]},
	"rogue": {"rows": [6, 10], "light": ["o"], "dark": ["P"]},
}

const SPRITES := {
	# Hero bodies have no weapon: the held weapon is a separate layer (see hero_sprite()).
	"warrior": [
		"................",
		".....kkkkk......",
		"....kgggggk.....",
		"....kgGGGgk.....",
		"....ksskssk.....",
		"....kssssk......",
		"...kkrrrrkk.....",
		"..kgkrrrrrkk....",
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
		"...kEksskskk....",
		"....kssssk......",
		"...kkeeeekk.....",
		"..ksknneeekk....",
		"..kskeeeeesk....",
		"...kkeeeeekk....",
		"....kNNNNNk.....",
		"....knnknnk.....",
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
		"....kssksk......",
		"....kssssk......",
		"...kpppppkk.....",
		"..kppPpppskk....",
		"..kpppPppkkss...",
		"..kppppPpk......",
		".kppppppppk.....",
		".kpppppppppk....",
		".kkkkkkkkkkk....",
		"....knk.knk.....",
		"....kkk.kkk.....",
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
		"...kkoooookk....",
		"....kPPPPPk.....",
		"....kookook.....",
		"....kookook.....",
		"....kok.kok.....",
		"....kNk.kNk.....",
		"....kkk.kkk.....",
	],
	# ---- held weapons (drawn into a hero's hand; grip positions in WEAPON_GRIPS)
	"w_iron_sword": [".k.", "kgk", "kgk", "kgk", "kgk", "kwk", "kyk", ".y."],
	"w_rusty_sword": [".k.", "kOk", "kOk", "kNk", "kOk", "kOk", "kyk", ".n."],
	"w_apprentice_staff": [".k.", "kck", ".k.", ".n.", ".n.", ".n.", ".n.", ".n.", ".n.", ".n."],
	"w_oak_staff": ["lkl", "kek", "lkl", ".N.", ".N.", ".N.", ".N.", ".N.", ".N.", ".N."],
	"w_short_bow": ["nk..", "wnk.", "w.nk", "w.nk", "w.nk", "w.nk", "w.nk", "wnk.", "nk.."],
	"w_hunting_bow": ["Nk..", "wNk.", "w.Nk", "w.Nk", "w.yk", "w.Nk", "w.Nk", "wNk.", "Nk.."],
	"w_dagger": [".n.", "kyk", "kgk", "kgk", "kwk", ".k."],
	"w_bone_knife": [".N.", "kyk", "kwk", "kwk", "kwk", ".k."],
	"w_war_axe": ["kkk.", "kggk", "kgnk", "kkn.", ".n..", ".n..", ".n..", ".n..", ".N.."],
	# ---- ability icons (by animation type)
	"a_slash": ["......w.", ".....ww.", "....ww..", "...ww...", "..ww....", ".ww.....", "ww......", "w......."],
	"a_smash": [".nnnnnn.", ".nNNNNn.", ".nnnnnn.", "...nn...", "...nn...", "...nn...", "...NN...", "........"],
	"a_arrow": ["......ww", ".....nww", "....n.w.", "...n....", "..n.....", ".n......", "cc......", "c......."],
	"a_magic": ["..pppp..", ".pwpppp.", "pwppppPp", "pppppPPp", "ppppPPPp", "pppPPPPp", ".pPPPPp.", "..pppp.."],
	"a_fire": ["...y....", "..yy....", "..yOy.y.", ".yOOyyy.", ".yOrOOy.", "yOrrrOy.", "yOrrrOy.", ".yOOOy.."],
	"a_frost": ["...c....", ".c.c.c..", "..ccc...", "ccwwwcc.", "..ccc...", ".c.c.c..", "...c....", "........"],
	"a_poison": ["...e....", "..eee...", ".eeeee..", ".elele..", ".eeeee..", "..eee...", "........", "........"],
	# ---- item icons
	"it_health_potion": ["...nn...", "..kggk..", "..kggk..", ".krrrrk.", "krwrrrrk", "krrrrrRk", ".kRRRRk.", "..kkkk.."],
	"it_elixir": ["...nn...", "..kggk..", "..kggk..", ".keeeek.", "kewlleek", "keeeeeEk", ".kEEEEk.", "..kkkk.."],
	"it_smelling_salts": ["...kk...", "..kggk..", "...bb...", "..kbbk..", "..kuuk..", "..kbbk..", "..kbbk..", "...kk..."],
	"it_throwing_knife": ["......kw", ".....kwk", "....kwk.", "...kwk..", "..kwk...", ".nyk....", "nnk.....", "n......."],
	"it_bomb": [".....y..", "....nO..", "...kk...", "..kkkk..", ".kkgkkk.", ".kgkkkk.", ".kkkkkk.", "..kkkk.."],
	# ---- gear icons (weapons use their held sprite)
	# Weapon icons for the Bag and menus (held weapons use the w_ sprites).
	"wi_iron_sword": ["......gw", ".....gwg", "....gwg.", "...gwg..", "y.gwg...", ".yyg....", ".ny.....", "n.y....."],
	"wi_dagger": ["........", "........", ".....gw.", "....gwg.", "...gwg..", ".yyg....", "..y.....", ".n......"],
	"wi_war_axe": [".kkk....", "kgggk...", "kgggGk..", ".kgGnk..", "..kkn...", ".....n..", "......n.", ".......N"],
	# Cantrips: one icon each (c_<cantrip id>).
	# Skill icons (16x16): what the ability looks like, not just its weapon. Skills without
	# one fall back to their effect icon (FX_ICONS).
	"sk_shield_bash": [
		"................",
		".kkkk....kkkk...",
		"kggggk..kbbbbk..",
		"kgkkgk.kbbbbbbkw",
		"kgssgk.kbbyybbky",
		".kggkrrkbyyyybkw",
		"..krrrrkbyyyybk.",
		".krrrrrkbbyybbkw",
		".krrrrk.kbbbbbk.",
		".kgggk...kbbbk..",
		".kg.gk....kkk...",
		".kg.gk..........",
		"kgk.kgk.........",
		"kkk.kkk.........",
		"................",
		"................",
	],
	"sk_iron_will": [
		".......y........",
		"..y....y....y...",
		"...y.......y....",
		".....kkkkkk.....",
		"y...kgwgggGk...y",
		"...kgwggggGGk...",
		"...kgggyyggGk...",
		"yy.kggyyyygGk.yy",
		"...kgggyygGGk...",
		"....kgggggGk....",
		"....kggggGGk....",
		".....kgggGk.....",
		"..y...kgGk...y..",
		".y.....kk.....y.",
		"................",
		"................",
	],
	"sk_aimed_shot": [
		".............w..",
		"............w.g.",
		"......kk.....g.w",
		"...krrrrrrk.Nnw.",
		"..rrrwwwwrrNn...",
		".krrwwwwwwNnk...",
		".rrwwrrrrNnrr...",
		".rwwrryyNnwwr...",
		"krwwryyNnrwwrk..",
		"krwwryyyyrwwrk..",
		".rwwrryyrrwwr...",
		".rrwwrrrrwwrr...",
		".krrwwwwwwrrk...",
		"..rrrwwwwrrr....",
		"...krrrrrrk.....",
		"......kk........",
	],
	"sk_snare": [
		"................",
		".....kkkkkk.....",
		"....knnnnnnk....",
		"...knNkkkkNnk...",
		"..knNk....kNnk..",
		"..knk......knk..",
		"..knk......knk..",
		"..knNk....kNnk..",
		"...knNkkkkNnk...",
		"....kknnnnkk....",
		"......kNNk......",
		"......knnk......",
		".......kNnk.....",
		"........knnk....",
		".........kNnk...",
		"..........kkk...",
	],
	"sk_fireball": [
		"................",
		"........rOOOr...",
		"......rOOOyOOOr.",
		"......OOyyyyyOO.",
		".....rOyywwwyyOr",
		".....rOywwwwwyOr",
		".....rOywwwwwyOr",
		".....rOyywwwyyOr",
		"......OOyyyyyOO.",
		".....yrOOOyOOOr.",
		"....OOrrrOOOr...",
		"...rrR..........",
		"..rRR...........",
		"..R.............",
		".R..............",
		"................",
	],
	"sk_frost_lance": [
		"...............w",
		"...........u..wu",
		"....u........wu.",
		"...uwu......wu..",
		"....u......cC.u.",
		"..u.......cC....",
		".uwu.....cC.....",
		"..u.....cC......",
		".......cC...u...",
		"......cC...uwu..",
		".....cC.....u...",
		"....cC...u......",
		"...cC...uwu.....",
		"..cC.....u......",
		"................",
		"................",
	],
	"sk_poison_blade": [
		".........kk.....",
		"........kwgk....",
		".......kwgGk....",
		"......kwgGk.....",
		".....kwgGk......",
		"....kwgGlk......",
		"...kwgGlk.......",
		"..kkglek........",
		".kyyk.k.........",
		"kyknyk..l.......",
		".kknkk..e.......",
		"..knk..lel......",
		"..kk....e.....l.",
		"...........l..e.",
		"...........e....",
		"................",
	],
	"sk_shadow_step": [
		"................",
		"..........kkk...",
		".....PPP.kpppk..",
		"..o.PoooPkpwpk..",
		".o.oPoooPkpppk..",
		"...PPPPPkpppppk.",
		"..oPoooPkppppppk",
		".o.PoooPkkpppk..",
		"...PoooP.kpppk..",
		"..oPoPoP.kpkpk..",
		"...P.PP..kp.kp..",
		"..o.....kpk.kpk.",
		"........kkk.kkk.",
		"................",
		"................",
		"................",
	],
	"sk_slash": [
		"................",
		"................",
		"........w.......",
		".....wwwwwww....",
		"....w......kwk..",
		"...w......kgkGk.",
		"..w......kgkGk..",
		"........kgkGk...",
		".......kgkGk....",
		"......kgkGk.....",
		"...y.kgkGk......",
		"....kgkGk.......",
		"...kykGk........",
		"..knkGy.........",
		".knkGk..........",
		"..k.k...........",
	],
	"sk_cleave": [
		"................",
		"....k...k...k...",
		"...krk.krk.krk..",
		"...krk.krk.krk..",
		"....kwwwwwwwk...",
		"...www.....www..",
		"..ww......kkwww.",
		".ww......kggkGww",
		"ww......kgkGGk.w",
		"w.....kkgkGkk...",
		"w.y..kggGGk.....",
		"...ykgkGkk......",
		"..kgykGk........",
		".knkGyk.........",
		"knkGk...........",
		".k.k............",
	],
	"sk_quick_shot": [
		"................",
		"................",
		"............kk..",
		"...........kggk.",
		"..........kkngNk",
		".........knnkNk.",
		"........knkNNk..",
		"..u....knkNkk...",
		".u....knkNk.....",
		"u...kknkNk......",
		"...unnkNk.......",
		".wunkNNk........",
		".unkNuk.........",
		"..kwu...........",
		"...u............",
		"................",
	],
	"sk_volley": [
		"..k....k....k...",
		".wnw..wnw..wnw..",
		"kNnk.kNnk.kNnk..",
		".kNnkkNknkkNknk.",
		".kNnk.kNnk.kNnk.",
		".kNnk.kNnk.kNknk",
		".kNknkkNknkkNknk",
		"..kNnk.kNnk.kNnk",
		"..kNnk.kNnkkkNgn",
		"..kNnkkkNgngkkNg",
		"...kgngkkNgk.kNk",
		"...kNgk.kNk...k.",
		"....kk...k......",
		"................",
		"kkkkkkkkkkkkkkkk",
		"NNNNNNNNNNNNNNNN",
	],
	"sk_arcane_bolt": [
		"................",
		"................",
		"...k......kkk...",
		"..kpk....kpppk..",
		".kpwpk..kppwppk.",
		"..kpk...kpwwwpk.",
		"...k....kppwppk.",
		".......kkkpppk..",
		"......kppkkkk...",
		".....kkkk.......",
		"....kPPk........",
		"...kkkk.........",
		"..kppk..........",
		".kkkk...........",
		"kPPk............",
		".kk.............",
	],
	"sk_arcane_blast": [
		"........k.......",
		".......kpk......",
		".......kpk......",
		"....k..kpk..k...",
		"...kpk.kpk.kpk..",
		"....kpkPPPkpk...",
		".....kPpppPk....",
		".kkkkPppwppPkkkk",
		"kppppPpwwwpPpppp",
		".kkkkPppwppPkkkk",
		".....kPpppPk....",
		"....kpkPPPkpk...",
		"...kpk.kpk.kpk..",
		"....k..kpk..k...",
		".......kpk......",
		".......kpk......",
	],
	"sk_stab": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"uuuu............",
		"....y...........",
		"...k.kkkkkkkk.y.",
		"..kNyggggggggywy",
		"..kGGGGGGGGGGGy.",
		"...kykkkkkkkkk..",
		"uuuu............",
		"................",
		"................",
		"................",
		"................",
	],
	"sk_backstab": [
		"................",
		"..........k.....",
		".........kok....",
		"..k.....koook...",
		".kNky..koooook..",
		"kGkyk..kkoookk..",
		".kykgkkoooooook.",
		"..kGkggoooooook.",
		"...kGGkgooooook.",
		"....kkGogoooook.",
		"......kGowooook.",
		"......koGrooook.",
		"......koooroook.",
		"......koooooook.",
		".......koooook..",
		".......koooook..",
	],
	"sk_hack": [
		"................",
		"................",
		"............k...",
		"...........kgk..",
		".........kkgw...",
		"........kngggw..",
		".......knggggk..",
		".......knggggw..",
		"......knggwgww..",
		".....knkNw.k....",
		"....knkNk.......",
		"...knkNk.....y..",
		"...knkNk....ywy.",
		"..knkNk..kkkkykk",
		"...kNk..kNNNNNNN",
		"....k....kkkkkkk",
	],
	"sk_whirling_axe": [
		"................",
		"........w.......",
		".....wwww.....kk",
		"....w.......kkgg",
		"...w.......kngkg",
		"..w.......kngggg",
		"..w......kngNggk",
		"..w.....knkgggkg",
		".ww....knkNwkwww",
		"..w.....kNk...w.",
		"..w......k....w.",
		"..w...........u.",
		"...w.........w..",
		"....w.......w...",
		".....wwwwwwwu...",
		"........w.......",
	],
	"sk_punch": [
		"................",
		"................",
		"..............y.",
		".............y..",
		"....kkkkkkk.y...",
		"...ksSsSsSSk....",
		".kkkssssssSk....",
		"ksssssssssSk....",
		"ksssssssssSkyyyy",
		"kSSSssssssSk....",
		".kkkssssssSk....",
		"....kkkkkkk.....",
		"............y...",
		".............y..",
		"..............y.",
		"................",
	],
	"sk_kick": [
		"................",
		"..kk............",
		".kGGk...........",
		"..kGGk..........",
		"..kGGk..........",
		"...kGGk........y",
		"....kGGk......y.",
		"....kGGkkkkk.y..",
		".....knnnnnnk...",
		".....knnnnnnk...",
		".....knnnnnnkyyy",
		".....knnnnnnk...",
		".....kNNNNNNNk..",
		"......kkkkkkky..",
		"..............y.",
		"...............y",
	],
	"sk_mighty_strike": [
		"................",
		".y............y.",
		".......yyy..kwgk",
		".....yyyyyyyggGk",
		"...yy.....kggGk.",
		"...y.....kggGk..",
		"..y.....kggGk...",
		".......kggGk....",
		".......kgGk.....",
		"......kgGk......",
		".....kgkGk......",
		"..y.kgkGk.......",
		"...kgkGk........",
		"..kgkGk.........",
		".knkGy..........",
		"knkGk...........",
	],
	"sk_rending_strike": [
		"................",
		"................",
		"........w.......",
		".....wwwwwww....",
		"....w......kwk..",
		"...w......kgkGk.",
		"..w......kgkGk..",
		"........kgkGk...",
		".......kgkGk....",
		"......kgkGkrk...",
		"...y.kgkGk.krk..",
		"....kgkGkk..krk.",
		"...kykGkkrk..k..",
		"..knkGy..krk....",
		".knkGk....k.....",
		"..k.k...........",
	],
	"sk_whirlwind": [
		"................",
		"........w.......",
		".....wwwwwww....",
		"....w...u...wwk.",
		"...w.uuuuuuugwGk",
		"..w.uu..y.kguGw.",
		"..w.u....kgkGkw.",
		"..w.u...kykGk.w.",
		".wwuu..knkGy..ww",
		"..w.u.knkGk...w.",
		"..w.u..k.k....w.",
		"..w.uu........w.",
		"...w.uuuu....w..",
		"....w...u...w...",
		".....wwwwwww....",
		"........w.......",
	],
	"sk_sundering_cleave": [
		"....k...k...k...",
		"...kgk.kgk.kgk..",
		"...kGk.kGk.kGk..",
		"....kGk.kGk.kGk.",
		".....wwwwwww.k..",
		"...www.....www..",
		"..ww......kkwww.",
		".ww......kggkGww",
		"ww......kgkGGk.w",
		"w.....kkgkGkk...",
		"w.y..kggGGk.....",
		"...ykgkGkk......",
		"..kgykGk........",
		".knkGyk.........",
		"knkGk...........",
		".k.k............",
	],
	"sk_concussive_bash": [
		"................",
		"................",
		"............y...",
		"...........yyy..",
		".....kkk....y...",
		"....kbbbk.......",
		"...kbbbbbk....y.",
		"..kbbbbbbbk..yyy",
		".kbbbyyybbbk..y.",
		".kbbbyyybbbk....",
		".kbbbyyybbby....",
		"..kbbbbbbbyyy...",
		"...kbbbbbk.y....",
		"....kbbbk.......",
		".....kkk........",
		"................",
	],
	"sk_bulwark_bash": [
		"................",
		"................",
		"................",
		".....yyy.....y..",
		"...yykkkyy..ywy.",
		"..y.kbbbk.y..y..",
		".y.kbbbbbk.y....",
		".ykbbbbbbbky....",
		"ykbbbyyybbbky...",
		"ykbbbyyybbbky...",
		"ykbbbyyybbbky...",
		".ykbbbbbbbky....",
		".y.kbbbbbk.y....",
		"..y.kbbbk.y.....",
		"...yykkkyy......",
		".....yyy........",
	],
	"sk_twin_shot": [
		"................",
		"..........kk....",
		".........kggk...",
		".........kngNk..",
		"........knkNkkk.",
		"......kknkNkkggk",
		".....knnkNk.kngN",
		"....knkkNk.knkNk",
		"...knkNNk.knkNk.",
		"..knkNkkkknkNk..",
		"wknkNk.knnNNk...",
		"knkNk.knkNkk....",
		".kwk.knkNk......",
		"...wknkNk.......",
		"...knkNk........",
		"....kwk.........",
	],
	"sk_piercing_shot": [
		"................",
		"................",
		"........kk......",
		".......kgGk.....",
		".......kgGk.y...",
		".......kgGkywy..",
		".......kgGk.yk..",
		".wkkkkkkgGkkkgk.",
		"knnnnnnnnnnnnngk",
		".wNNNNNNNNNNNgNk",
		"..kkkkkkgGkkkkk.",
		".......kgGk.....",
		".......kgGk.....",
		"........kk......",
		"................",
		"................",
	],
	"sk_arrow_storm": [
		"wnw.wnw.wnw.wnw.",
		"NnkkNnkkNnkkNnk.",
		"kNnkkNnkkNnkkNnk",
		"kNnkkNnkkNnkkNnk",
		"kNnkkNnkkNnkkNnk",
		"kNnkkNnkkNnkkNnk",
		".kgngkgngkgngkgn",
		"..wnw.wnw.wnwkNg",
		".kNnkkNnkkNnk.kk",
		".kNknkNknkNknk..",
		"..kNnkkNnkkNnk..",
		"..kNnkkNnkkNnkk.",
		"..kNgngNgngNgngk",
		"...kNgkkNgkkNgk.",
		"...kNk.kNk.kNk..",
		"....k...k...k...",
	],
	"sk_barbed_volley": [
		"..k....k....k...",
		".wnw..wnw..wnw..",
		"kNnk.kNnk.kNnk..",
		".kNnkkNknkkNknk.",
		".kNnk.kNnk.kNnk.",
		".kNnk.kNnk.kNknk",
		".kNknkkNknkkNknk",
		"..kNnk.kNnk.kNnk",
		"..kNnk.kNnkkkNgn",
		"..kNnkkkNgngkkNg",
		"...kgngkkNgk.kNe",
		"...kNgk.kNek..kk",
		"....kek..kk.....",
		".....k..........",
		"kkkkkkkkkkkkkkkk",
		"NNNNNNNNNNNNNNNN",
	],
	"sk_deadeye": [
		".......krk......",
		"......kkrkk.....",
		"....kkrrrrrkk...",
		"...krrkkrkkrrk..",
		"..krrk.krk.krrk.",
		"..krk...k...krk.",
		".krk....w....krk",
		"kkrkk..wbw..kkrk",
		"rrrrrkwbkbwkrrrr",
		"kkrkk..wbw..kkrk",
		".krk....w....krk",
		"..krk...k...krk.",
		"..krrk.krk.krrk.",
		"...krrkkrkkrrk..",
		"....kkrrrrrkk...",
		"......kkrkk.....",
	],
	"sk_marked_shot": [
		"................",
		"................",
		"............kk..",
		"...........kggk.",
		"..........kkngNk",
		".........knnkNk.",
		"........knkNNk..",
		".......knkNkk...",
		"......knkNkkrkk.",
		"....kknkNkrrkrrk",
		"...knnkNkkrkkkrk",
		".wknkNNkkrkkrkkr",
		".knkNkk..krkkkrk",
		"..kwk....krrkrrk",
		"..........kkrkk.",
		"............k...",
	],
	"sk_arcane_missiles": [
		"................",
		"................",
		"...kkk..k.......",
		"..kpppkkPk......",
		"..kpwPPPPPkkk...",
		"..kpPPkkkkpppk..",
		"...kPk...kpwpk..",
		"....k....kpppk..",
		"..........kkk...",
		"................",
		".....kkk...kk...",
		"....kpppkkkPPk..",
		"....kpPPPPPPk...",
		"....kpppPkkk....",
		".....kkkk.......",
		"................",
	],
	"sk_mana_bolt": [
		"................",
		".....k..........",
		"....kbu...kkk...",
		"...k.k...kpppk..",
		"..kbu...kppwppk.",
		"...k....kpwwwpk.",
		"........kppwppk.",
		"........kkpppk..",
		".......kpkkkk...",
		"......k.k......k",
		".....kpk......kb",
		"....k.k......k.k",
		"...kpk......kbu.",
		"..k.k........k..",
		".kpk............",
		"..k.............",
	],
	"sk_inferno": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		".kk..kk.kk..kk.k",
		"krrkkrrkrrkkrrkr",
		"krrkkrrkrrkkrrkr",
		"krrrrrrkrrrrrrkr",
		"rOOrrOOrwOrrOOrO",
		"rOOOOOOwwwOOOOrO",
		"OyyOOywwwwwOyyOy",
		"OyyyyyywwwyyyyOy",
		"yyyyyyyywyyyyyyy",
		"yyyyyyyyyyyyyyyy",
	],
	"sk_searing_blaze": [
		"........kkkkk...",
		".......krrrrrk..",
		"......krrOOOrrk.",
		".....krrOOyOOrrk",
		".....krOOywyOOrk",
		".....krOywwwyOrk",
		".....krOOywyOOrk",
		".....krrOOyOOrrk",
		"......krrOOOrrk.",
		"...k...krrrrrk..",
		"..kOk..kkkkkk...",
		"..krk.kOk.......",
		"...k.kkrk.......",
		"..k.kOkk........",
		".kOkkrk.........",
		".krk.k..........",
	],
	"sk_glacial_spike": [
		"................",
		"........k.......",
		".......kck......",
		"...u....w.......",
		"..uwu..kwk......",
		"...u..kcwCk..u..",
		"......kcwCk.uwu.",
		"......kcwCk..u..",
		".....kccwCCk....",
		".....kccwCCk....",
		".....kccwCCk....",
		"....kccccCCCk...",
		"....kccccCCCk...",
		"....kccccCCCk...",
		"...kcccccCCCCk..",
		"...kcccccCCCCk..",
	],
	"sk_frost_nova": [
		"........k.......",
		".......kck......",
		"...k...kck...k..",
		"..kck.uuuuu.kck.",
		"...kcu.kck.uck..",
		"....u.kkckk.u...",
		"...u.kckkkck.u..",
		".kkukkkwwwkkkukk",
		"kccucckwwwkccucc",
		".kkukkkwwwkkkukk",
		"...u.kckkkck.u..",
		"....u.kkckk.u...",
		"...kcu.kck.uck..",
		"..kck.uuuuu.kck.",
		"...k...kck...k..",
		".......kck......",
	],
	"sk_flurry": [
		"................",
		"................",
		"..kykkkkkkk.....",
		".kNggggggggw....",
		".kGyGGGGGGGGk...",
		"..k.kkkkkkkk....",
		"....y...........",
		"...k.kkkkkkk....",
		"..kNygggggggw...",
		"..kGGGGGGGGGGk..",
		"...kykkkkkkkk...",
		"................",
		"....kykkkkkkk...",
		"...kNggggggggw..",
		"...kGyGGGGGGGGk.",
		"....k.kkkkkkkk..",
	],
	"sk_venom_stab": [
		"................",
		"................",
		"................",
		"................",
		"................",
		"................",
		"..kykkkkkkkkk...",
		".kNggggggggggw..",
		".kGyGGGGGGGGGGk.",
		"..k.kklkkkkklk..",
		"......k.klk.k...",
		".....kek.k......",
		"......k.kek.....",
		".........k......",
		"................",
		"................",
	],
	"sk_assassins_edge": [
		".............k..",
		"..........k.krk.",
		".k.......kokrwrk",
		"kNky....koookrk.",
		"Gkyk...koooook..",
		"kykgk..kkoookk..",
		".kGkgkkoooooook.",
		"..kGkggoooooook.",
		"...kGGkgooooook.",
		"....kkGogoooook.",
		"......kGogooook.",
		"......koGowoook.",
		"......kooGroook.",
		"......koororook.",
		"......koooooook.",
		"......koooooook.",
	],
	"sk_shadowstrike": [
		"..............k.",
		".............kpk",
		"............kpwp",
		"...........kggpG",
		"..........kgkGGk",
		"........kkgkGkk.",
		"...k.k.kggGGk...",
		"..kPyPkgkGkk....",
		".kPPPygkGk......",
		"kPPPNPGGk.......",
		"kPPPPGyPPk......",
		"kPPPPPPPPPk.....",
		".kPPPPPPPPk.....",
		"kPPPPPPPPPk.....",
		".kPPPkPPPk......",
		"..kPk.kkk.......",
	],
	"sk_toxic_blade": [
		"................",
		"................",
		"............kwk.",
		"...........kgkGk",
		"..........kgkGk.",
		".........kgkGk..",
		"........kgkGk...",
		".....k.kgkGk....",
		"...kkekgeGk.....",
		"..keeegeGeek....",
		"..keeglGeeeek...",
		"..yegeGeeeleek..",
		"..kyeGeeeeeeek..",
		".kNeyeeeeeeeek..",
		"..kGkekkkeeek...",
		"...k.k...kkk....",
	],
	"sk_crippling_blade": [
		"................",
		"................",
		"................",
		"................",
		"..........kwkk..",
		".........kgkGrk.",
		"........kgkGkrk.",
		".......kgkGkkrk.",
		"......kgkGk.krk.",
		".....kgkek..krk.",
		"....kgkGk..kkrkk",
		"..ykgkGk..krkrkr",
		"..kykek....krrrk",
		".kNkyk......krk.",
		"..kGek.......k..",
		"...kk...........",
	],
	"c_war_cry": ["y.......", ".y..rrr.", "y..rRRRr", "..rRwwRr", "y..rRRRr", ".y..rrr.", "y.......", "........"],
	"c_second_wind": ["..uuuu..", ".u....u.", "......u.", ".uuuuu..", "........", "uuuuuu..", "......u.", "..uuu..."],
	"c_hunters_mark": ["...r....", "..rrr...", ".r.r.r..", "rrrwrrr.", ".r.r.r..", "..rrr...", "...r....", "........"],
	"c_bandage": ["..wwww..", ".wwwwww.", "wwwrwwww", "wwrrrwww", "wwwrwwgw", ".wwwwwg.", "..wwwwwg", "......gg"],
	"c_mend": [".e....e.", "eee..eee", ".e....e.", "...e....", "..eee...", "...e....", "........", "........"],
	"c_smoke_bomb": [".gg.gg..", "gggggggg", ".gGggGg.", "..gGGg..", ".GGGGGG.", ".GGwGGG.", ".GGGGGG.", "..GGGG.."],
	"c_pocket_sand": ["y..O..y.", "..y..O..", "O..y....", "........", "...yy...", "..yOOy..", ".yOOOOy.", "yOOOOOOy"],
	"c_focus": ["........", "..bbbb..", ".b.uu.b.", "b.ukku.b", "b.ukku.b", ".b.uu.b.", "..bbbb..", "........"],
	"c_rally": ["nbbbbbb.", "nbbybbb.", "nbyyybb.", "nbbybbb.", "nbbbbbb.", "n.......", "n.......", "N......."],
	"c_barrier": ["..cccc..", ".cuuuuc.", "cu....uc", "cu....uc", "cu....uc", "cu....uc", "CCCCCCCC", "........"],
	"c_fireworks": ["r..y..c.", ".r.y.c..", "..ryc...", "yyywyyy.", "..cyr...", ".c.y.r..", "c..y..r.", "........"],
	"c_quickstep": ["....nn..", "....nn..", "y...nn..", ".y..nn..", "y..nnn..", "..nnnnnn", "y.NNNNNN", "........"],
	"c_assassinate": [".wwwww..", "wwwwwww.", "wkkwkkw.", "wkkwkkw.", "wwwkwww.", ".wwwww..", ".w.w.w..", "........"],
	"c_drain": ["...p....", "..ppp...", ".ppppp..", ".pprpp..", "ppprrpp.", "pprrrpp.", ".ppppp..", "..ppp..."],
	"g_armor": [".kk..kk.", "knnkknnk", "knnnnnnk", ".knnnnk.", ".knnnnk.", ".knnnnk.", ".kNNNNk.", "..kkkk.."],
	"g_lucky_charm": [".ee.ee..", "eeeeeee.", ".eeeee..", "eeeeeee.", ".ee.ee..", "...n....", "...n....", "........"],
	"g_mana_amulet": ["y......y", ".y....y.", "..y..y..", "...yy...", "..kbbk..", ".kbubbk.", "..kbbk..", "...kk..."],
	"g_giants_belt": ["........", "........", "nnnnnnnn", "NNkyykNN", "NNkykkNN", "nnnnnnnn", "........", "........"],
	"g_focus_ring": ["...pp...", "..pwwp..", "..yppy..", ".y....y.", ".y....y.", ".y....y.", "..yyyy..", "........"],
	# ---- class defenses and new statuses
	"i_shield_wall": ["gggggggg", "gwnnnnng", "gnnyynng", "gnyyyyng", "gnnyynng", ".gnnnng.", "..gnng..", "...gg..."],
	"i_ward": ["..pppp..", ".pwc..p.", "pwc...cp", "pc....cp", "p.....cp", "p....ccp", ".pccccp.", "..pppp.."],
	"i_combat_roll": ["..eeee..", ".e....e.", "e..ee..e", "e.e..e.e", "e.e.ee.e", "e..e...e", ".e....e.", "..eeee.."],
	"s_passive": ["...g....", "..gwg...", "gggwggg.", ".gwwwg..", "..ggg...", ".gg.gg..", ".g...g..", "........"],  # silver star: a monster passive
	"s_rage": ["r.r..r.r", ".rrrrrr.", "rrwrrwrr", "rrrrrrrr", "rrkkkkrr", ".rrrrrr.", "..r..r..", "........"],
	"s_haste": ["y...y...", ".y...y..", "..y...y.", "...y...y", "..y...y.", ".y...y..", "y...y...", "........"],
	"s_slow": ["cccccc..", ".cwwc...", "..cc....", "..cc....", ".c..c...", "cwwwwc..", "cccccc..", "........"],
	# ---- 8x8 UI icons
	"i_hp": ["........", ".rr.rr..", "rwrrrrr.", "rrrrrrr.", ".rrrrr..", "..rrr...", "...r....", "........"],
	"i_mana": ["..kkkk..", ".kubbbk.", "kuwbbbBk", "kubbbbBk", "kbbbbbBk", "kbbbbBBk", ".kBBBBk.", "..kkkk.."],  # blue bauble
	"i_gold": ["..kkkk..", ".kyyyyk.", "kyywyyOk", "kywyyyOk", "kyyyyyOk", "kyyyyOOk", ".kOOOOk.", "..kkkk.."],
	"i_atk": ["......gw", ".....gwg", "....gwg.", "...gwg..", "y.gwg...", ".yyg....", ".ny.....", "n.y....."],
	"i_mag": ["...p....", "...p....", "..ppp...", "ppppppp.", ".ppppp..", "..ppp...", ".pp.pp..", ".p...p.."],
	"i_def": [".gggggg.", "gwwggggG", "gwggggGG", "gggggGGG", ".ggggGG.", ".gggGGG.", "..gGGG..", "...GG..."],
	"i_dex": ["..OOOO..", ".O....O.", "O..ww..O", "O.wOOw.O", "O.wOOw.O", "O..ww..O", ".O....O.", "..OOOO.."],  # bullseye: precision
	"i_spd": ["....yy..", "...yy...", "..yy....", ".yyyyy..", "...yy...", "..yy....", ".yy.....", ".y......"],
	"i_skill": ["......gw", ".....gwg", "....gwg.", "...gwg..", "y.gwg...", ".yyg....", ".ny.....", "n.y....."],
	"i_cantrip": ["...c....", "...c....", "..cwc...", "ccwwwcc.", "..cwc...", "...c....", "...c....", "........"],
	"i_item": ["...nn...", "..kggk..", "..kggk..", ".krrrrk.", "krwrrrrk", "krrrrrRk", ".kRRRRk.", "..kkkk.."],
	"i_meditate": ["........", "...u....", "..uuu...", "u.uuu.u.", "uu.u.uu.", ".uuuuu..", "..bbb...", "........"],
	"i_revive": ["...yy...", "..y..y..", "..y..y..", "...yy...", "yyyyyyyy", "...yy...", "...yy...", "...yy..."],
	"i_stamina": ["..kkkk..", ".kleeek.", "klweeeEk", "kleeeeEk", "keeeeeEk", "keeeeEEk", ".kEEEEk.", "..kkkk.."],  # green bauble
	"i_rest": ["....www.", ".....w..", "....www.", ".ww.....", "..w.....", ".ww.....", "eeeeeee.", "EEEEEEE."],
	"i_dodges": ["......w.", ".....ww.", "....wcw.", "...wccw.", "..wccw..", ".wccw...", "wcww....", "ww......"],  # a wing: Dodge charges
	"i_dodge": ["........", "...c....", "..cc....", ".ccccccc", "..cc....", "...c....", "........", "........"],
	"i_parry": ["g......g", ".g....g.", "..g..g..", "...gg...", "...gg...", "..y..y..", ".y....y.", "y......y"],
	"i_block": [".gggggg.", "gwwggggG", "gwggggGG", "gggggGGG", ".ggggGG.", ".gggGGG.", "..gGGG..", "...GG..."],
	"i_counter": ["..OOOO..", ".O....O.", "O......O", "O....OOO", "O.....O.", ".O......", "..OOO...", "........"],
	"i_back": ["...w....", "..ww....", ".wwwwwww", "wwwwwwww", ".wwwwwww", "..ww....", "...w....", "........"],
	"i_bag": ["..kkkk..", ".kn..nk.", "kNNNNNNk", "knnnnnnk", "knnyynnk", "knnnnnnk", "kNNNNNNk", ".kkkkkk."],
	"i_equipment": [".gggggg.", "gwwggggG", "gwggggGG", "gggggGGG", ".ggggGG.", ".gggGGG.", "..gGGG..", "...GG..."],
	"i_boon": ["...y....", "...y....", "..yyy...", "yyyyyyy.", ".yyyyy..", "..yyy...", ".yy.yy..", ".y...y.."],
	"i_curse": ["........", "..pppp..", ".pwwwwp.", "pwwPPwwp", "pwwPPwwp", ".pwwwwp.", "..pppp..", "........"],
	# ---- status icons
	"s_atk_up": ["...r....", "..rrr...", ".rrrrr..", "rrrrrrr.", "..rrr...", "..rrr...", "..rrr...", "........"],
	"s_def_up": ["...b....", "..bbb...", ".bbbbb..", "bbbbbbb.", "..bbb...", "..bbb...", "..bbb...", "........"],
	"s_weak": ["..OOO...", "..OOO...", "..OOO...", "OOOOOOO.", ".OOOOO..", "..OOO...", "...O....", "........"],
	"s_vuln": [".pp.pp..", "pppkppp.", "ppkpppp.", "pppkppp.", ".ppkpp..", "..ppp...", "...p....", "........"],
	# Stacking debuffs (Overhaul c) and the Rogue's coated weapon.
	"s_wound": ["......R.", ".....Rr.", "....Rr..", "...Rr...", "..Rr....", ".Rr.....", "Rr......", "........"],
	"s_bleed": ["...r....", "...r....", "..rrr...", "..rwr...", ".rrrrr..", ".rrrrr..", "..rrr...", "........"],
	"s_burn": ["...O....", "..OyO...", "..OyO...", ".OyyyO..", ".OyyyO..", "OyywyyO.", ".OOOOO..", "........"],
	"s_subtle": ["..eee...", ".eeeee..", ".ekeke..", ".eeeee..", "..eke...", "..e.e...", "........", "........"],
	"s_disorient": ["..ppp...", ".p...p..", "p..p..p.", "p.p.p.p.", "p..pp.p.", ".p....p.", "..pppp..", "........"],
	"s_cripple": ["e......e", ".e....e.", "..eeee..", "..eeee..", ".e....e.", "e......e", "........", "........"],
	"s_coated": ["......gw", ".....gwg", "....gwg.", "...gwg..", ".egwg...", "..eg....", ".e.e....", "..e....."],
	"s_poison": ["...e....", "...e....", "..ele...", "..ele...", ".eelee..", ".eeeee..", "..eee...", "........"],
	"s_stun": ["y...y...", ".y.y....", "..y.....", ".y.y..y.", "y...yyy.", "......y.", "........", "........"],
	"s_shield": ["..cccc..", ".c....c.", "c......c", "c......c", "c......c", "c......c", ".c....c.", "..cccc.."],
	"s_evade": ["........", "...gg...", ".ggwwg..", "gwwwwwg.", "gwwwwwwg", ".gggggg.", "........", "........"],
	"s_regen": ["...ee...", "...ee...", "...ee...", "eeeeeeee", "eeeeeeee", "...ee...", "...ee...", "...ee..."],
	# ---- enemy intent icons
	"t_attack": ["......gw", ".....gwg", "....gwg.", "...gwg..", "y.gwg...", ".yyg....", ".ny.....", "n.y....."],
	"t_multi": ["g.....g.", ".g...g..", "..g.g...", "...g....", "..g.g...", ".n...n..", "n.....n.", "........"],
	"t_aoe": ["O..O..O.", ".O.O.O..", "..OyO...", "OOyyyOO.", "..OyO...", ".O.O.O..", "O..O..O.", "........"],
	"t_debuff": [".pppppp.", "pppppppp", "pkkppkkp", "pkkppkkp", "pppkkppp", ".pppppp.", ".p.pp.p.", "........"],
	"t_buff": ["...y....", "..yyy...", ".yyyyy..", "yyyyyyy.", "..yyy...", "..yyy...", "..yyy...", "........"],
	"t_summon": ["..pppp..", ".pwpppp.", "pwppPppp", "pppPpppp", "ppppppPp", "pppPpppp", ".pppppp.", "..pppp.."],
	"t_defend": [".cccccc.", "cwwccccC", "cwccccCC", "cccccCCC", ".ccccCC.", ".cccCCC.", "..cCCC..", "...CC..."],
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
	# Idle frame: wings swept down (alternates with "cave_bat").
	"cave_bat_flap": [
		"................",
		"................",
		"................",
		"................",
		"......k..k......",
		"......kkkk......",
		".....kPPPPk.....",
		"..kkkPrPPrPkkk..",
		".kPPPPPPPPPPPPk.",
		"kPPPkPwPPwPkPPPk",
		"kPPk.kPPPPk.kPPk",
		"kPk...kkkk...kPk",
		"kk............kk",
		"k..............k",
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
	# Idle frames: the Mire King sticks its tongue out and waggles it (left, then right).
	"mire_king_tongue_a": [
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
		"kLLkkkrrRkkkkLLk",
		"kLLLllrrRlllLLLk",
		".kLLLrrRLLLLLLk.",
		"kLLkrrRkkkkkkLLk",
		"kkk.rR.......kkk",
	],
	"mire_king_tongue_b": [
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
		"kLLkkkkRrrkkkLLk",
		"kLLLlllRrrllLLLk",
		".kLLLLLLRrrLLLk.",
		"kLLkkkkkkRrrkLLk",
		"kkk.......Rr.kkk",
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
	# Event pictures: one per trap, curse event and boon event (the spike pit keeps icon_trap).
	"swinging_blade": [
		"NNNNNNNNNNNNNNNN",
		"nNnNnNnkknNnNnNn",
		".......gG.......",
		".......Gg.......",
		".......gG.......",
		".......Gg.......",
		"..w....gG....w..",
		".w.....Gg.....w.",
		"w......gG......w",
		"......kggk......",
		"..kk..kggk..kk..",
		"..kwkkkggkkkwk..",
		"..kwwwwwwwwwwk..",
		"...kwggggggwk...",
		"....kkkkkkkk....",
		"oooooooooooooooo",
	],
	"cave_in": [
		"GGGGGGGGGGGGGGGG",
		"GgGGkGGGGGGkGGgG",
		"GGk.GGGkGGGG.kGG",
		"Gk...kG..GGk...k",
		"k.....k...k.....",
		"...kk.......kk..",
		"..kggk.....kgGk.",
		"..kgGk......kk..",
		"...kk...kk......",
		".......kggk.....",
		"..kk...kgGk..kk.",
		".kgGk...kk..kgGk",
		".kGGk..kkk..kGGk",
		"kkgggkkgggkkgggk",
		"kgGGGgkgGGgkGGGk",
		"kkkkkkkkkkkkkkkk",
	],
	"hex_runes": [
		"................",
		"......pppp......",
		"....pp....pp....",
		"...p..cwwc..p...",
		"..p...wccw...p..",
		"..p.c.wccw.c.p..",
		".p..cc.ww.cc..p.",
		".p...cc..cc...p.",
		".p....cccc....p.",
		".p...cc..cc...p.",
		"..p.c......c.p..",
		"..p..........p..",
		"...p........p...",
		"....pp....pp....",
		"......pppp......",
		"PPPPPPPPPPPPPPPP",
	],
	"idol": [
		"......kkkk......",
		".....kEeeEk.....",
		"....kEeeeeEk....",
		"....keykkyek....",
		"....keeeeeek....",
		"....kEekkeEk....",
		".....kEeeEk.....",
		"...kkkeeeekkk...",
		"..keekeeeekeek..",
		"..kek.kEEk.kek..",
		"..kk..keek..kk..",
		"......kEEk......",
		"....kkkkkkkk....",
		"...kgggggggGk...",
		"...kGGGGGGGGk...",
		"...kkkkkkkkkk...",
	],
	"hex_fog": [
		"................",
		"....ppp.........",
		"..pp...pp..pp...",
		".p..PPP..pp..p..",
		"p..P...P....P...",
		"...P.y..P..P....",
		"....PPP..PP...pp",
		".pp.....y...pp..",
		"p..pp.PPPP.p....",
		"....pP....Pp..y.",
		"..y.P..pp..P....",
		"....P.p..p.P.pp.",
		".pp..P.pp.P.p..p",
		"p..p..PPPP..p...",
		"....pp....pp....",
		"................",
	],
	"shrine": [
		".......yy.......",
		"......ywwy......",
		"......ywwy......",
		".......yy.......",
		"......kkkk......",
		"....kkgggGkk....",
		"...kggggggGGk...",
		"..kkkkkkkkkkkk..",
		"...kgk....kgk...",
		"...kgk.cc.kgk...",
		"...kgk.cc.kgk...",
		"...kgk....kgk...",
		"..kkkkkkkkkkkk..",
		"..kgggggggggGk..",
		".kgGGGGGGGGGGGk.",
		".kkkkkkkkkkkkkk.",
	],
	"wishing_well": [
		"..y.....kk....y.",
		"......kkNNkk....",
		"....kkNNnnNNkk..",
		"..kkNNnnnnnnNNkk",
		"....kn......nk..",
		".y..kn..kk..nk..",
		"....kn..kg..nk.y",
		"....kn..kk..nk..",
		"..kkkkkkkkkkkkk.",
		"..kgGgGgGgGgGgk.",
		"..kbccbuubccbbk.",
		"..kGgGgGgGgGgGk.",
		"..kgGgGgGgGgGgk.",
		"..kGgGgGgGgGgGk.",
		"..kkkkkkkkkkkkk.",
		"................",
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
	"icon_unknown": [
		"...wwwww...",
		"..ww...ww..",
		"..ww...ww..",
		".......ww..",
		"......ww...",
		".....ww....",
		".....ww....",
		"...........",
		".....ww....",
		".....ww....",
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
	"wi_rusty_sword": {"base": "wi_iron_sword", "swap": {"g": "O", "w": "N"}},
	"wi_bone_knife": {"base": "wi_dagger", "swap": {"g": "s", "y": "n", "n": "N"}},
	"g_leather_vest": {"base": "g_armor", "swap": {}},
	"g_chainmail": {"base": "g_armor", "swap": {"n": "g", "N": "G"}},
	"g_mage_robe": {"base": "g_armor", "swap": {"n": "b", "N": "B"}},
	"g_warding_charm": {"base": "g_mana_amulet", "swap": {"b": "p", "u": "w"}},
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


## A hero wearing their gear: weapon in hand, armor recoloring the torso (trinkets don't show).
## gear = {"weapon": equipment id or "", "armor": equipment id or ""}
func hero_sprite(cls: String, gear: Dictionary = {}) -> Texture2D:
	var weapon_id: String = gear.get("weapon", "")
	var armor_id: String = gear.get("armor", "")
	var key := "hero_%s_%s_%s" % [cls, weapon_id, armor_id]
	if _cache.has(key):
		return _cache[key]
	if ResourceLoader.exists(SPRITE_DIR + cls + ".png") or not SPRITES.has(cls):
		return sprite(cls)  # real art replaces the composite
	var rows: Array = SPRITES[cls]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var torso: Dictionary = CLASS_TORSO.get(cls, {})
	var armor: Dictionary = Data.EQUIPMENT.get(armor_id, {}).get("look", {})
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if not armor.is_empty() and y >= torso.rows[0] and y <= torso.rows[1]:
				if torso.light.has(ch):
					ch = armor.light
				elif torso.dark.has(ch):
					ch = armor.dark
			if PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
	# No gear given at all (menus): show the class's starting weapon. An empty slot: bare hands.
	var w_sprite: String = CLASS_WEAPON.get(cls, "") if not gear.has("weapon") else Data.EQUIPMENT.get(weapon_id, {}).get("look", "")
	if SPRITES.has(w_sprite):
		var hand: Vector2i = CLASS_HAND.get(cls, Vector2i(12, 8))
		var origin: Vector2i = hand - WEAPON_GRIPS.get(w_sprite, Vector2i.ZERO)
		var w_rows: Array = SPRITES[w_sprite]
		for y in w_rows.size():
			var row: String = w_rows[y]
			for x in row.length():
				var p := origin + Vector2i(x, y)
				if PALETTE.has(row[x]) and p.x >= 0 and p.y >= 0 and p.x < 16 and p.y < 16:
					img.set_pixel(p.x, p.y, PALETTE[row[x]])
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func icon(id: String) -> Texture2D:
	return sprite("i_" + id)


const FX_ICONS := {"slash": "a_slash", "smash": "a_smash", "arrow": "a_arrow", "magic": "a_magic", "fire": "a_fire",
	"frost": "a_frost", "poison": "a_poison", "heal": "s_regen", "buff": "t_buff", "shield": "t_defend",
	"smoke": "s_evade", "mana": "i_mana", "debuff": "t_debuff"}


## Icon for a bag entry: a consumable item or a piece of gear.
func item_icon(id: String) -> Texture2D:
	if Data.EQUIPMENT.has(id):
		var e: Dictionary = Data.EQUIPMENT[id]
		if e.slot == "weapon":
			return sprite("wi_" + id) if SPRITES.has("wi_" + id) or VARIANTS.has("wi_" + id) else sprite(e.look)
		return sprite("g_" + id)
	if SPRITES.has("it_" + id):
		return sprite("it_" + id)
	return sprite("i_item")


## Icon for a skill, cantrip or item. Cantrips and most skills have their own; the rest show their effect.
func ability_icon(id: String) -> Texture2D:
	var a: Dictionary = Data.ability(id)
	if a.get("kind", "") == "item":
		return item_icon(id)
	if a.get("kind", "") == "cantrip" and (SPRITES.has("c_" + id) or ResourceLoader.exists(SPRITE_DIR + "c_" + id + ".png")):
		return sprite("c_" + id)
	if a.get("kind", "") == "skill" and (SPRITES.has("sk_" + id) or ResourceLoader.exists(SPRITE_DIR + "sk_" + id + ".png")):
		return sprite("sk_" + id)
	return sprite(FX_ICONS.get(a.get("fx", ""), "i_skill"))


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
	var horizon := 58  # wall above, floor below (a deep floor for combat to stand on)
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


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10
	t.set_stylebox("panel", "Panel", box(Color("1b1830"), Color("8a80c0"), 2, 6))
	t.set_stylebox("panel", "PanelContainer", box(Color("1b1830ee"), Color("8a80c0"), 2, 6))
	t.set_stylebox("normal", "Button", box(Color("2c2850"), Color("6a60a0")))
	t.set_stylebox("hover", "Button", box(Color("3d3870"), Color("e8d8a0")))
	t.set_stylebox("pressed", "Button", box(Color("4e4790"), Color("f1c40f")))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), Color("f1c40f")))
	t.set_stylebox("disabled", "Button", box(Color("1f1c33"), Color("3a3560")))
	t.set_color("font_color", "Button", Color("eeeaff"))
	t.set_color("font_hover_color", "Button", Color("fff4c0"))
	t.set_color("font_disabled_color", "Button", Color("6a6590"))
	t.set_stylebox("normal", "LineEdit", box(Color("120f22"), Color("6a60a0")))
	t.set_stylebox("focus", "LineEdit", box(Color("120f22"), Color("f1c40f")))
	t.set_color("font_color", "Label", Color("eeeaff"))
	t.set_stylebox("normal", "RichTextLabel", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("background", "ProgressBar", box(Color("120f22"), Color("000000"), 1, 0))
	t.set_stylebox("fill", "ProgressBar", box(Color("c0392b"), Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("panel", "TooltipPanel", box(Color("120f22f0"), Color("f1c40f"), 1, 4))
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


func node_icon(type: String, floor_num := 1) -> Texture2D:
	if type == "boss":
		return sprite(BOSS_SPRITES.get(floor_num, "mire_king"))
	return sprite("icon_" + type)


func node_color(type: String) -> Color:
	return NODE_COLORS.get(type, Color.WHITE)


## Small helpers for building UI in code.
func label(text: String, size := 10, color := Color("eeeaff")) -> Label:
	var l := Label.new()
	l.text = words(text)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


# Resources are shown as icons, not words: text says {mana} / {sta} / {hp} / {gold}, which rich()
# turns into the icons and words() into "Mana" / "Stamina" / "HP" / "gold" (tooltips). Stats are an
# icon followed by their short name: {atk} -> [sword] ATK.
const STAT_ICONS := {"hp": "i_hp", "mana": "i_mana", "stamina": "i_stamina", "gold": "i_gold", "dodge": "i_dodges", "atk": "i_atk",
	"matk": "i_mag", "dex": "i_dex", "def": "i_dodge", "pres": "i_def", "mres": "i_ward", "spd": "i_spd"}
const STAT_TOKENS := {"{mana}": ["i_mana", "Mana"], "{sta}": ["i_stamina", "Stamina"], "{hp}": ["i_hp", "HP"],
	"{gold}": ["i_gold", "gold"], "{dodge}": ["i_dodges", "Dodge"]}
const STAT_ABBR_TOKENS := {"{atk}": "atk", "{matk}": "matk", "{dex}": "dex", "{def}": "def", "{pres}": "pres",
	"{mres}": "mres", "{spd}": "spd"}
# {s:poison} etc.: a status's own icon (rich) or its name (words).
var _status_token := RegEx.create_from_string("\\{s:(\\w+)\\}")
# Plain words in event and combat text that rich() shows as icons too (see iconize()).
var _stat_word := RegEx.create_from_string("\\b(MATK|ATK|DEX|DEF|PRES|MRES|SPD|HP)\\b")
var _gold_word := RegEx.create_from_string("(?i)(?<!\\{)\\bgold\\b(?!\\})")  # not inside a {gold} token


## Text with resources and stats as inline icons, as BBCode (for RichTextLabels such as the
## combat log and event text): {mana} / {sta} / {hp} / {gold} and the words HP and gold become
## icons; {atk} / {dex}... and the words ATK, DEX... become an icon followed by the short name;
## {s:<status>} becomes the status's icon.
func rich(text: String) -> String:
	text = iconize(text)
	for t in STAT_TOKENS:
		if text.contains(t):
			text = text.replace(t, "[img=8x8]%s[/img]" % _inline_path(STAT_TOKENS[t][0]))
	for t in STAT_ABBR_TOKENS:
		if text.contains(t):
			var k: String = STAT_ABBR_TOKENS[t]
			text = text.replace(t, "[img=8x8]%s[/img]%s" % [_inline_path(STAT_ICONS[k]), Data.STAT_NAMES[k]])
	for m in _status_token.search_all(text):
		text = text.replace(m.get_string(), "[img=8x8]%s[/img]" % _inline_path("s_" + m.get_string(1)))
	return text


## Plain stat words ("HP", "gold", "DEX", "MATK"...) as their tokens, so rich() draws them as icons.
func iconize(text: String) -> String:
	var matches := _stat_word.search_all(text)
	matches.reverse()  # replace from the end so earlier offsets stay valid
	for m in matches:
		text = text.left(m.get_start()) + "{%s}" % m.get_string(1).to_lower() + text.substr(m.get_end())
	matches = _gold_word.search_all(text)
	matches.reverse()
	for m in matches:
		text = text.left(m.get_start()) + "{gold}" + text.substr(m.get_end())
	return text


## Whether rich() would draw any icon in this text (otherwise a plain Label is enough).
func has_icons(text: String) -> bool:
	return iconize(text).contains("{")


## The same text with the tokens spelled out (tooltips and plain labels).
func words(text: String) -> String:
	for t in STAT_TOKENS:
		text = text.replace(t, STAT_TOKENS[t][1])
	for t in STAT_ABBR_TOKENS:
		text = text.replace(t, Data.STAT_NAMES[STAT_ABBR_TOKENS[t]])
	for m in _status_token.search_all(text):
		text = text.replace(m.get_string(), "")
	return text.replace("  ", " ")


## A path BBCode [img] can load a sprite from (generated sprites are registered under one).
func _inline_path(id: String) -> String:
	var tex := sprite(id)
	if tex.resource_path == "":
		tex.take_over_path("res://__inline/%s.tres" % id)
	return tex.resource_path


## Width a button needs to show its caption (and a side icon, and any badge on its right whose
## width the caller stored in the "badge_w" meta) at this font size, so nothing gets cut.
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


## Guardrail for a group of buttons that should look alike (a menu, a row of choices): they all get
## the same font size and width, and no caption is ever cut. They widen to fit the longest caption
## (up to max_width, if given); only if that isn't enough does the font shrink, never below
## min_font. exact: every button takes exactly max_width (e.g. a grid column).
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


## Applies fit_buttons to every row or grid under `root` that holds two or more buttons, keeping
## each row within `width` (the space the rows have, e.g. an event room's body).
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


## A one-line label that shows {mana} / {sta} as baubles.
func rich_label(text: String, size := 10, color := Color("eeeaff")) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_color_override("default_color", color)
	l.text = rich(text)
	return l


## A small icon next to a label, e.g. a heart then "40/60".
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


func bar(fill: Color, h := 4) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_stylebox_override("fill", box(fill, Color(0, 0, 0, 0), 0, 0))
	return b
