extends Node
## [b]data.gd[/b]: Static game definitions: classes, abilities, items, monsters, equipment, rooms,
## events. Everything is plain Dictionaries so it can be sent over the network as-is.
##
## [b]Relationships:[/b] extends Node; autoload; read by every other script (all tuning lives
## here).[br]
## [b]Functions:[/b] action, cost_res, cost_text, status_name, class_def, door, modifier, price,
## trade_value, trade_categories, sell_price, is_gear, item_name, kit_points, kit_problem,
## equip_desc, stat_label, req_text, monster_action.

const MAX_PARTY := 4

# QTE quality: 0 = Miss, 1 = Good, 2 = Perfect. A Miss does nothing (the Mana is still spent).
const QUALITY_NAMES := ["Miss", "Good", "Perfect"]
const OFFENSE_MULT := [0.0, 1.0, 1.5]
const QTE_PACE := 1.75           # every QTE (attacks, defenses, traps, curses) runs this much faster
const QTE_PERFECT_MAX := 0.05    # seconds: no Perfect timing window is wider than this, edge to edge

# ---------------------------------------------------------------- stats
# POW (physical power, hidden from players) and the weapon make up ATK: ATK = weapon damage +
#   POW x the weapon's speed factor (heavy weapons get more out of POW), plus flat ATK bonuses
#   (Might). Physical abilities deal ATK x power.
# DEX: makes the hero's own ability, Revive and trap-disarm QTEs slower and easier
#   (DEX_QTE_STEP per point away from DEX_BASE; see Run.dex_qte_speed). Defenses use DEF instead.
# INT: spells deal INT x the spell's power.
# DEF: makes the defense minigames easier (wider timing windows, fewer presses to mash).
# PRES / MRES: physical / magical resistance. Each hit loses half of it.
# Stamina: physical abilities cost it. Full at the start of every fight.
# SPD: turn order. Every round, whoever has the highest current SPD and hasn't acted goes next,
#   so speed changes mid-fight reorder the turns.
# Mana and stamina are spelled out: their short form on screen is a bauble icon (see Art.rich).
const STAT_NAMES := {"hp": "HP", "mana": "Mana", "stamina": "Stamina", "dex": "DEX", "atk": "ATK", "pow": "POW", "int": "INT",
	"def": "DEF", "pres": "PRES", "mres": "MRES", "spd": "SPD"}
# Stats shown to players, in order (POW is hidden).
const STAT_ORDER := ["hp", "mana", "stamina", "dex", "atk", "int", "def", "pres", "mres", "spd"]
const STAT_DESCS := {
	"hp": "Health. At 0 you go down.",
	"mana": "Mana. Magical abilities cost it. Full at the start of every fight.",
	"stamina": "Stamina. Physical abilities cost it. Full at the start of every fight.",
	"dex": "Dexterity. Higher DEX makes your ability, Revive and trap-disarm QTEs slower and easier.",
	"atk": "Attack. Physical abilities deal ATK x their power. Comes from your weapon and your strength.",
	"pow": "Physical power (strength). Adds to ATK; heavy weapons get more out of it than light ones.",
	"int": "Intellect. Spells deal Intellect x their power. Also reads old runes.",
	"def": "Defense. Makes the minigames you play to defend against attacks easier.",
	"pres": "Physical resistance. Each physical hit loses half your PRES.",
	"mres": "Magical resistance. Each magical hit loses half your MRES.",
	"spd": "Speed. Higher SPD acts earlier every round.",
	"coins": "Coins: gold, silver and copper (1 gold = 10 silver = 100 copper). Spent at merchants... or maybe somewhere else.",
}
# What each stat stands for when an event checks it.
const STAT_HINTS := {"atk": "strength", "pow": "strength", "dex": "dexterity", "int": "intellect", "def": "reflexes",
	"pres": "toughness", "mres": "willpower", "spd": "quickness"}
const DEF_WINDOW_BONUS := 0.05  # each point of DEF widens defense timing windows by 5%
const DEX_BASE := 5         # DEX at which ability QTEs run at the normal pace
const DEX_QTE_STEP := 0.04  # each point of DEX above (below) DEX_BASE makes them 4% slower (faster)

const WEAPON_SPEEDS := {"light": 0.6, "medium": 0.85, "heavy": 1.2}
# Each weapon type grants two abilities (the class grants the other two) and a passive, always on
# while it's wielded (Rules: resolve_player_action, weapon_target_mult, tick_turn_start). "item":
# the gear whose icon stands for the passive.
const WEAPON_TYPES := {
	"sword": {"name": "Sword", "abilities": ["slash", "cleave"],
		"passive": {"id": "follow_through", "name": "Follow Through", "item": "iron_sword", "desc": "Perfect hits restore 2 {sta}."}},
	"bow": {"name": "Bow", "abilities": ["quick_shot", "volley"],
		"passive": {"id": "steady_aim", "name": "Steady Aim", "item": "short_bow", "desc": "+15% damage to targets at full {hp}."}},
	"staff": {"name": "Staff", "abilities": ["staff_jab", "arcane_blast"],
		"passive": {"id": "channeling", "name": "Channeling", "item": "apprentice_staff", "desc": "+2 {mana} at the start of each of your turns."}},
	"dagger": {"name": "Dagger", "abilities": ["stab", "backstab"],
		"passive": {"id": "exploit", "name": "Exploit", "item": "dagger", "desc": "+20% damage to targets suffering a debuff."}},
	"axe": {"name": "Axe", "abilities": ["hack", "whirling_axe"],
		"passive": {"id": "rend", "name": "Rend", "item": "war_axe", "desc": "Perfect hits leave the target Bleeding for 2 turns."}},
	"unarmed": {"name": "Bare hands", "abilities": ["punch", "kick"]},
}
const WEAPON_PASSIVE_SPEC := {"follow_through": 2, "steady_aim": 0.15, "channeling": 2, "exploit": 0.2,
	"rend": {"type": "bleed", "turns": 2, "amount": 0.2, "scale": "atk", "floor": true}}

const CLASSES := {
	"warrior": {
		"name": "Warrior",
		"desc": "Tough front-liner who grows stronger with every blow taken.",
		"stats": {"hp": 60, "mana": 10, "stamina": 30, "dex": 4, "pow": 7, "int": 2, "def": 5, "pres": 6, "mres": 2, "spd": 4},
		"abilities": ["strike", "iron_will"], "kit": ["iron_sword", "health_potion"],
		"passive": {"id": "combat_rage", "name": "Combat Rage", "desc": "+1 {sta} every time you're hit."},
	},
	"hunter": {
		"name": "Hunter",
		"desc": "Quick marksman who wounds and bleeds foes.",
		"stats": {"hp": 45, "mana": 15, "stamina": 25, "dex": 7, "pow": 6, "int": 3, "def": 6, "pres": 3, "mres": 3, "spd": 7},
		"abilities": ["aimed_shot", "throw_hatchet"], "kit": ["short_bow", "health_potion", "throwing_knife"],
		"passive": {"id": "keen_eye", "name": "Keen Eye", "desc": "+5% damage per {spd} you have over the target (max +30%); -10% when slower."},
	},
	"mage": {
		"name": "Mage",
		"desc": "Fragile caster who rains fire on every foe.",
		"stats": {"hp": 35, "mana": 40, "stamina": 10, "dex": 5, "pow": 2, "int": 11, "def": 4, "pres": 1, "mres": 6, "spd": 5},
		"abilities": ["arcane_bolt", "meteor"], "kit": ["apprentice_staff", "health_potion", "bomb"],
		"passive": {"id": "arcane_flow", "name": "Arcane Flow", "desc": "Perfect spells refund half their {mana}."},
	},
	"rogue": {
		"name": "Rogue",
		"desc": "Quick striker with a poison for every fight.",
		"stats": {"hp": 40, "mana": 12, "stamina": 28, "dex": 8, "pow": 6, "int": 3, "def": 7, "pres": 2, "mres": 3, "spd": 9},
		"abilities": ["poison_blade", "apply_poison"], "kit": ["dagger", "health_potion", "bomb"],
		"passive": {"id": "opportunist", "name": "Opportunist", "desc": "Every melee hit adds a stack of your coated poison."},
	},
}
const CLASS_ORDER := ["warrior", "hunter", "mage", "rogue"]
# Heroes' names, picked at random (players don't type one; see Net._fresh_name).
const HERO_NAMES := ["Brann", "Wren", "Tamsin", "Odo", "Merrit", "Fenna", "Garrick", "Ysolde", "Pip", "Corvin",
	"Hollis", "Maeve", "Bram", "Isolde", "Dunstan", "Sable", "Rook", "Tilda", "Ewan", "Briar", "Osric", "Nell",
	"Lorcan", "Ada", "Fitch", "Rowena", "Gideon", "Juniper", "Thane", "Elsbeth"]

# kind: ability | cantrip | item
# target: enemy | all_enemies | ally | all_allies | self
# stat/power: damage per hit = stat x power (hits: number of hits). stat atk = physical damage
# (reduced by PRES), int = magical damage (reduced by MRES). flat: fixed damage, ignores resistance.
# heal: fraction of target max HP (heal_fixed: the QTE result doesn't change it). mana_restore: fraction of max Mana. lifesteal: heal self for a
# fraction of damage dealt. mana_gain: flat Mana for the user.
# res / cost: what it costs, from which pool ("stamina" or "mana", by fantasy). basic: the class's free
# basic; restore: Stamina or Mana (its res) back on a hit. coat: Apply Poison's choices; use_coat: Poison
# Blade's stacks of the coated poison (then the coat wears off). melee: counts as melee (Opportunist).
# effects: applied to targets (min_quality = QTE quality needed, max_quality = best quality it still
# applies on). self_effects: applied to the user.
# qte: timing | sequence | mash | direction ; qte_speed scales difficulty (abilities only: cantrips and
# items have no QTE and always land as a Good result). fx: combat animation.
const ACTIONS := {
	# --- Class abilities: a free basic (restore: Stamina or Mana back on a hit) and a special ---
	"strike": {"name": "Strike", "kind": "ability", "cost": 0, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "slash",
		"self_effects": [{"type": "steady", "turns": 1, "amount": 3}], "restore": 6, "desc": "A sure blow that leaves you on guard.", "basic": true},
	"iron_will": {"name": "Iron Will", "kind": "ability", "cost": 20, "res": "stamina", "target": "self", "qte": "mash", "fx": "shield",
		"effects": [{"type": "iron_will", "turns": 2, "amount": 0.25, "min_quality": 1}], "desc": "Steel yourself against every blow."},
	"aimed_shot": {"name": "Aimed Shot", "kind": "ability", "cost": 0, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "arrow",
		"effects": [{"type": "wound", "turns": 3, "min_quality": 1}], "restore": 3, "desc": "A careful shot that wounds.", "basic": true},
	"throw_hatchet": {"name": "Throw Hatchet", "kind": "ability", "cost": 9, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.2, "qte": "timing", "fx": "arrow",
		"effects": [{"type": "bleed", "turns": 3, "amount": 0.3, "scale": "atk", "floor": true, "min_quality": 1}], "desc": "A spinning hatchet that leaves them bleeding."},
	"arcane_bolt": {"name": "Arcane Bolt", "kind": "ability", "cost": 0, "res": "mana", "target": "enemy", "stat": "int", "power": 1.0, "qte": "sequence", "fx": "magic",
		"restore": 4, "desc": "A bolt of raw magic that feeds your Mana.", "basic": true},
	"meteor": {"name": "Meteor", "kind": "ability", "cost": 24, "res": "mana", "target": "all_enemies", "stat": "int", "power": 1.2, "qte": "sequence", "qte_speed": 1.2, "fx": "fire",
		"effects": [{"type": "burn", "turns": 3, "amount": 0.3, "scale": "int", "floor": true, "min_quality": 1}], "desc": "Call down fire on every foe."},
	"poison_blade": {"name": "Poison Blade", "kind": "ability", "cost": 0, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.9, "qte": "timing", "fx": "poison",
		"restore": 3, "use_coat": 2, "desc": "Drive your coating deep: 2 stacks, then the coat wears off.", "basic": true, "melee": true},
	"apply_poison": {"name": "Apply Poison", "kind": "ability", "cost": 2, "res": "mana", "target": "self", "qte": "", "fx": "poison",
		"coat": ["subtle", "disorient", "cripple"], "desc": "Coat your weapon with a poison of your choice."},

	# --- Weapon abilities ---
	"slash": {"name": "Slash", "kind": "ability", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "slash",
		"desc": "A solid sword blow.", "evolves": ["mighty_strike", "rending_strike"]},
	"cleave": {"name": "Cleave", "kind": "ability", "cost": 8, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.7, "qte": "timing", "fx": "slash",
		"desc": "Sweep through every enemy.", "evolves": ["whirlwind", "sundering_cleave"]},
	"quick_shot": {"name": "Quick Shot", "kind": "ability", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "arrow",
		"desc": "A fast arrow.", "evolves": ["twin_shot", "piercing_shot"]},
	"volley": {"name": "Volley", "kind": "ability", "cost": 8, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.65, "qte": "timing", "fx": "arrow",
		"desc": "Rain arrows on all enemies.", "evolves": ["arrow_storm", "barbed_volley"]},
	"staff_jab": {"name": "Staff Jab", "kind": "ability", "cost": 2, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "smash",
		"desc": "A quick whack with the staff."},
	"arcane_blast": {"name": "Arcane Blast", "kind": "ability", "cost": 10, "res": "mana", "target": "enemy", "stat": "int", "power": 1.6, "qte": "sequence", "qte_speed": 1.2, "fx": "magic",
		"desc": "Channel the staff into one big blast."},
	"stab": {"name": "Stab", "kind": "ability", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "slash",
		"desc": "A quick jab.", "evolves": ["flurry", "venom_stab"]},
	"backstab": {"name": "Backstab", "kind": "ability", "cost": 8, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.7, "qte": "timing", "qte_speed": 1.3, "fx": "slash",
		"desc": "Big damage. Tighter timing.", "evolves": ["assassins_edge", "shadowstrike"]},
	"hack": {"name": "Hack", "kind": "ability", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.1, "qte": "timing", "qte_speed": 0.9, "fx": "smash",
		"desc": "A slow, brutal chop."},
	"whirling_axe": {"name": "Whirling Axe", "kind": "ability", "cost": 9, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.8, "qte": "timing", "fx": "slash",
		"desc": "Spin the axe through everything nearby."},

	"punch": {"name": "Punch", "kind": "ability", "cost": 2, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "smash",
		"desc": "No weapon? Fists it is."},
	"kick": {"name": "Kick", "kind": "ability", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.3, "qte": "timing", "qte_speed": 1.1, "fx": "smash",
		"desc": "A desperate kick."},

	# --- Evolved abilities (the boss lets each hero evolve one basic ability into one of two) ---
	"mighty_strike": {"name": "Mighty Strike", "kind": "ability", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.5, "qte": "timing", "fx": "smash",
		"desc": "Slash, evolved: raw power."},
	"rending_strike": {"name": "Rending Strike", "kind": "ability", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.1, "qte": "timing", "fx": "slash",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.25, "min_quality": 1}], "desc": "Slash, evolved: opens wounds."},
	"whirlwind": {"name": "Whirlwind", "kind": "ability", "cost": 9, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.95, "qte": "timing", "fx": "slash",
		"desc": "Cleave, evolved: a spinning storm of steel."},
	"sundering_cleave": {"name": "Sundering Cleave", "kind": "ability", "cost": 8, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.7, "qte": "timing", "fx": "slash",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.2, "min_quality": 1}], "desc": "Cleave, evolved: cracks every guard."},
	"twin_shot": {"name": "Twin Shot", "kind": "ability", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.65, "hits": 2, "qte": "timing", "fx": "arrow",
		"desc": "Quick Shot, evolved: two arrows at once."},
	"piercing_shot": {"name": "Piercing Shot", "kind": "ability", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.15, "qte": "timing", "fx": "arrow",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.15, "min_quality": 1}], "desc": "Quick Shot, evolved: punches through armor."},
	"arrow_storm": {"name": "Arrow Storm", "kind": "ability", "cost": 10, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.85, "qte": "timing", "fx": "arrow",
		"desc": "Volley, evolved: blot out the sky."},
	"barbed_volley": {"name": "Barbed Volley", "kind": "ability", "cost": 9, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.6, "qte": "timing", "fx": "arrow",
		"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "atk", "min_quality": 1}], "desc": "Volley, evolved: barbed tips."},
	"flurry": {"name": "Flurry", "kind": "ability", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.45, "hits": 3, "qte": "timing", "fx": "slash",
		"desc": "Stab, evolved: three lightning jabs."},
	"venom_stab": {"name": "Venom Stab", "kind": "ability", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.9, "qte": "timing", "fx": "poison",
		"effects": [{"type": "poison", "turns": 2, "amount": 0.3, "scale": "atk", "min_quality": 1}], "desc": "Stab, evolved: always poisoned."},
	"assassins_edge": {"name": "Assassin's Edge", "kind": "ability", "cost": 8, "res": "stamina", "target": "enemy", "stat": "atk", "power": 2.2, "qte": "timing", "qte_speed": 1.4, "fx": "slash",
		"desc": "Backstab, evolved: find the gap."},
	"shadowstrike": {"name": "Shadowstrike", "kind": "ability", "cost": 8, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.6, "qte": "timing", "qte_speed": 1.2, "fx": "slash",
		"self_effects": [{"type": "evade", "turns": 99}], "desc": "Backstab, evolved: strike and vanish."},

	# --- Cantrips (free, once per combat, no QTE; heroes hold up to MAX_CANTRIPS) ---
	"war_cry": {"name": "War Cry", "kind": "cantrip", "cost": 0, "target": "all_allies", "fx": "buff",
		"effects": [{"type": "atk_up", "turns": 3, "amount": 0.3}], "desc": "Rally the party's fury."},
	"second_wind": {"name": "Second Wind", "kind": "cantrip", "cost": 0, "target": "self", "heal": 0.35, "fx": "heal",
		"desc": "Catch your breath."},
	"hunters_mark": {"name": "Hunter's Mark", "kind": "cantrip", "cost": 0, "target": "enemy", "fx": "debuff",
		"effects": [{"type": "vuln", "turns": 3, "amount": 0.3, "min_quality": 1}], "desc": "Mark a weak spot."},
	"bandage": {"name": "Bandage", "kind": "cantrip", "cost": 0, "target": "ally", "heal": 0.1, "heal_fixed": true, "fx": "heal",
		"desc": "Patch up an ally."},
	"barrier": {"name": "Barrier", "kind": "cantrip", "cost": 0, "target": "all_allies", "fx": "shield",
		"effects": [{"type": "shield", "turns": 99, "amount": 1.2, "scale": "int"}], "desc": "A shimmering ward around the party."},
	"mend": {"name": "Mend", "kind": "cantrip", "cost": 0, "target": "all_allies", "heal": 0.2, "fx": "heal",
		"desc": "Soothing light for everyone."},
	"smoke_bomb": {"name": "Smoke Bomb", "kind": "cantrip", "cost": 0, "target": "self", "fx": "smoke",
		"effects": [{"type": "evade", "turns": 99}], "desc": "Vanish in a cloud of smoke."},
	"assassinate": {"name": "Assassinate", "kind": "cantrip", "cost": 0, "target": "enemy", "stat": "atk", "power": 2.6, "fx": "slash",
		"desc": "A devastating finishing blow."},
	"pocket_sand": {"name": "Pocket Sand", "kind": "cantrip", "cost": 0, "target": "enemy", "fx": "smoke",
		"effects": [{"type": "stun", "turns": 1, "min_quality": 1}], "desc": "Sand, right in the eyes."},
	"rally": {"name": "Rally", "kind": "cantrip", "cost": 0, "target": "all_allies", "heal": 0.12, "fx": "buff",
		"effects": [{"type": "def_up", "turns": 3, "amount": 0.2}], "desc": "Stand together."},
	"focus": {"name": "Focus", "kind": "cantrip", "cost": 0, "target": "self", "mana_restore": 0.6, "fx": "mana",
		"desc": "Clear your mind."},
	"fireworks": {"name": "Fireworks", "kind": "cantrip", "cost": 0, "target": "all_enemies", "flat": 8, "fx": "fire",
		"effects": [{"type": "vuln", "turns": 1, "amount": 0.2, "min_quality": 2}], "desc": "Loud, bright and painful."},
	"quickstep": {"name": "Quickstep", "kind": "cantrip", "cost": 0, "target": "self", "fx": "smoke",
		"effects": [{"type": "haste", "turns": 3, "amount": 0.5}, {"type": "atk_up", "turns": 2, "amount": 0.2}], "desc": "Dance ahead of the turn order."},
	"drain": {"name": "Drain", "kind": "cantrip", "cost": 0, "target": "enemy", "stat": "int", "power": 1.4, "lifesteal": 0.5, "fx": "magic",
		"desc": "Steal an enemy's life force."},

	# --- Items (one-time use, free, no QTE) ---
	"health_potion": {"name": "Health Potion", "kind": "item", "cost": 0, "target": "ally", "heal": 0.4, "fx": "heal",
		"desc": "A red, fizzy tonic."},
	"throwing_knife": {"name": "Throwing Knife", "kind": "item", "cost": 0, "target": "enemy", "flat": 12, "fx": "arrow",
		"desc": "Balanced for throwing."},
	"bomb": {"name": "Bomb", "kind": "item", "cost": 0, "target": "all_enemies", "flat": 10, "fx": "fire",
		"desc": "Light fuse, throw, duck."},
	"elixir": {"name": "Elixir", "kind": "item", "cost": 0, "target": "all_allies", "heal": 0.25, "fx": "heal",
		"desc": "Shared around the party."},
	"smelling_salts": {"name": "Smelling Salts", "kind": "item", "cost": 0, "target": "self", "mana_restore": 0.5, "fx": "mana",
		"desc": "Wakes the mind right up."},
}

# ---------------------------------------------------------------- cantrips & unlocks
const MAX_CANTRIPS := 3
const DRAFT_CHOICES := 3  # each hero picks one of this many cantrips at the start of a run
const CANTRIPS := ["war_cry", "second_wind", "hunters_mark", "bandage", "mend", "smoke_bomb", "pocket_sand", "focus",
	"rally", "barrier", "fireworks", "quickstep", "assassinate", "drain"]
const STARTER_CANTRIPS := ["war_cry", "second_wind", "hunters_mark", "bandage", "mend", "smoke_bomb", "pocket_sand", "focus"]
# The rest unlock permanently (saved on the host's machine) when a lifetime counter is reached.
const UNLOCKS := {
	"rally": {"counter": "combats_won", "need": 5, "desc": "Win 5 fights"},
	"barrier": {"counter": "elites_won", "need": 1, "desc": "Defeat an elite"},
	"fireworks": {"counter": "unknown_rooms", "need": 4, "desc": "Enter 4 Unknown rooms"},
	"quickstep": {"counter": "perfect_defenses", "need": 15, "desc": "Land 15 Perfect defense beats"},
	"assassinate": {"counter": "bosses_won", "need": 1, "desc": "Defeat a floor boss"},
	"drain": {"counter": "runs_won", "need": 1, "desc": "Win a run"},
}

const ITEMS := ["health_potion", "throwing_knife", "bomb", "elixir", "smelling_salts"]
const ITEM_RARITY := {"health_potion": "common", "throwing_knife": "common", "bomb": "uncommon", "smelling_salts": "uncommon", "elixir": "rare"}
const RARITY_WEIGHTS := {"common": 60, "uncommon": 30, "rare": 10}
# ---------------------------------------------------------------- loot
# After a win, every hero rolls the loot table of every monster that fell (summoned monsters only
# give coins). A monster's table is LOOT_BASE plus its own "loot" list; its "coins": [min, max]
# (copper) are rolled once per monster and every hero gets them.
# Each entry drops on a roll under its "chance" (default 1.0), and only when all of its "if"
# conditions hold:
#   {"item": id}            that item or piece of gear (into the bag)
#   {"item": "random"}      a consumable picked by rarity (RARITY_WEIGHTS)
#   {"pick": [ids]}         one of these, at random
#   {"cantrip": "random"}   an unlocked cantrip the hero doesn't hold (offered on the reward screen)
#   {"gear_choice": n}      the hero picks one of n pieces of gear they don't own yet (elites)
#   {"coins": [min, max]}   extra copper for this hero
# Conditions, in "if": {...}:
#   How it died:       "killed_by": "fire" | "poison" | "bleed" | "physical" | "magic" | an action id |
#                      a class id (the killer's); "perfect_kill": true (the killing blow was a Perfect)
#   How the fight went: "no_hero_fell": true, "max_rounds": n (won by the end of round n),
#                      "all_perfect_defense": true (every defended beat was a Perfect), "solo": true
#   Party / run:       "floor": n or [min, max], "party_size": n or [min, max], "carries": an item or
#                      gear id, "boon": id, "curse": id (all three about the hero rolling)
const LOOT_BASE := [
	{"chance": 0.15, "item": "random"},
	{"chance": 0.04, "cantrip": "random"},
	{"chance": 0.01, "pick": ["lucky_charm", "focus_ring", "warding_charm"]},  # a rare find
]
const BAG_SIZE := 8       # bag slots per hero (gear and items; cantrips live separately)
const COINS := ["gold", "silver", "copper"]  # biggest first; money is kept as a copper total
const COIN_VALUES := {"gold": 100, "silver": 10, "copper": 1}
const SELL_RATIO := 0.5   # merchants buy at half the base price

# ---------------------------------------------------------------- starting kit
# In Party Setup each hero picks what they start with (gear included) from these 10 items:
# consumables and weak gear only, all offered from the start. Up to KIT_BUDGET points in all and at
# most one copy of anything (an item of KIT_POWERFUL points or more would also be limited to one,
# but none of the starting items are that strong). A class's "kit" is its pre-selected default.
const KIT_BUDGET := 8
const KIT_POWERFUL := 4
const KIT_POINTS := {
	"health_potion": 1, "throwing_knife": 1, "smelling_salts": 1,
	"bomb": 2, "iron_sword": 2, "short_bow": 2, "apprentice_staff": 2, "dagger": 2, "leather_vest": 2,
	"mage_robe": 3,
}
const KIT_STARTERS := ["health_potion", "throwing_knife", "smelling_salts", "bomb", "iron_sword", "short_bow",
	"apprentice_staff", "dagger", "leather_vest", "mage_robe"]
# Starting items that unlock through lifetime counters (see Progress); none for now.
const KIT_UNLOCKS := {}


# ---------------------------------------------------------------- statuses
# {pct} = amount as a percentage, {amt} = amount as a number. stack: re-applying adds up.
# tier: the name gets a tier numeral, one per this much amount (Fortified I/II/III = +20/40/60%).
const STATUSES := {
	"atk_up": {"name": "Empowered", "desc": "ATK and Intellect +{pct}%."},
	"rage": {"name": "Rage", "desc": "ATK +{pct}%. Grows every time it acts.", "stack": true},
	"def_up": {"name": "Fortified", "desc": "PRES and MRES +{pct}%.", "tier": 0.2},
	"haste": {"name": "Hasted", "desc": "SPD +{pct}%: acts earlier."},
	"slow": {"name": "Slowed", "desc": "SPD -{pct}%: acts later."},
	"weak": {"name": "Weakened", "desc": "Deals {pct}% less damage."},
	"vuln": {"name": "Vulnerable", "desc": "Takes {pct}% more damage."},
	"poison": {"name": "Poisoned", "desc": "Takes {amt} damage at the start of each turn."},
	"stun": {"name": "Stunned", "desc": "Loses its next turn."},
	"shield": {"name": "Shielded", "desc": "Absorbs the next {amt} damage."},
	"evade": {"name": "Evasive", "desc": "Completely avoids the next hit (only the first hit of a multi-hit attack)."},
	# Stacking: each application adds stacks (up to max, 0 = no cap); amount = stacks x per. A new
	# stack refreshes the timer unless keep_timer. burst: deals its amount when it runs out.
	# stun_at: at that many stacks the target is stunned for a turn and the stacks reset. coat: the
# poison's name as a weapon coating (the Rogue).
	"wound": {"name": "Wounded", "desc": "SPD -{pct}% ({stacks} of 5 stacks).", "stacks": {"per": 0.1, "max": 5}},
	"disorient": {"name": "Disoriented", "coat": "Disorienting poison", "desc": "Deals {pct}% less damage ({stacks} of 5 stacks).", "stacks": {"per": 0.1, "max": 5}},
	"subtle": {"name": "Subtle Poison", "coat": "Subtle poison", "desc": "Bursts for {amt} damage when it runs out ({stacks} stacks).",
		"stacks": {"per": 3.0, "max": 0}, "keep_timer": true, "burst": true},
	"cripple": {"name": "Crippled", "coat": "Crippling poison", "desc": "{stacks} of 10 stacks: at 10 it's stunned for a turn.", "stacks": {"per": 1.0, "max": 10}, "stun_at": 10},
	# Damage over time at the start of the target's turn, ignoring resistance (amount set when applied).
	"bleed": {"name": "Bleeding", "desc": "Takes {amt} damage at the start of each turn."},
	"burn": {"name": "Burning", "desc": "Takes {amt} magic damage at the start of each turn."},
	# The Rogue's weapon coating: which poison its melee hits add (see the Rogue kit).
	"steady": {"name": "On Guard", "desc": "DEF +{amt}: wider defense timing."},
	"iron_will": {"name": "Iron Will", "desc": "Takes {pct}% less damage."},
	"coated": {"name": "Coated Weapon", "desc": "Melee hits add a stack of {poison}."},
}

# ---------------------------------------------------------------- defending
# Every incoming hit is defended with a minigame (picked by the attack's style), graded per hit:
# Miss (caught off guard), Hit, or Perfect. A hit deals its damage after PRES / MRES times the
# grade's multiplier. An attack's side effects land on the grades in its "effect_on" (default all).
const DEFENSE_GRADES := ["Miss", "Hit", "Perfect", "Parry"]
const DEFENSE_MULT := [1.5, 1.0, 0.5, 0.0]
# Parry: the sharpest sliver of a defense's Perfect (this share of it, per kind of minigame) negates
# the hit and opens a counter-attack: the same minigame again, dealing this share of the parried
# damage back to the attacker on a Miss / Good / Perfect.
const PARRY_SHARE := {"timing": 0.1, "rhythm": 0.1, "mash": 0.3, "direction": 0.1, "sequence": 0.1}
const COUNTER_MULT := [0.0, 0.5, 1.0]
const DEFENSE_WINDOW := [0.14, 0.06]  # seconds either side of a beat for a Hit / a Perfect
const DEFENSE_FORCE_WINDOW := {"light": 0.8, "normal": 1.0, "heavy": 1.25}  # heavy blows are easier to read
const DEFENSE_COUNTDOWN := 10.0       # seconds before an unstarted defense starts on its own

# ---------------------------------------------------------------- monsters
# Actions: target single | all | self. power per hit, hits (default 1), dtype physical | magic,
# force light | normal | heavy (heavy = slower, easier to defend; light = faster, harder),
# beats = when each hit lands in the defense minigame (seconds), speed scales defense timing.
# effects land on heroes who take damage (or on the monster itself for target self), on the
# defense grades in effect_on (default all: ["miss", "hit", "perfect"]);
# self_effects always apply to the monster. summon: monster id to call in (when there's room).
# Normal monsters pick by weight; bosses loop their pattern. Everyone sees each monster's
# next action (its intent). passives: always-on traits. flying: hovers above the floor in combat.
# Talking monsters: "voice" (SpeechText style) and "speech": {"act": {action id: [lines]}, "fall":
# [lines]}; a line is said beside the monster now and then (SPEECH_CHANCE) as it acts or falls.
const MONSTERS := {
	"slime": {"name": "Slime", "stats": {"hp": 28, "atk": 6, "int": 5, "pres": 1, "mres": 2, "spd": 3}, "coins": [4, 8],
		"loot": [{"chance": 0.25, "item": "smelling_salts", "if": {"killed_by": "fire"}}],  # boiled down to salts
		"passives": [{"trigger": "struck_physical", "target": "attacker", "effect": {"type": "slow", "turns": 2, "amount": 0.25},
			"name": "Sticky", "desc": "Heroes who hit it with a physical attack are Slowed (-25% SPD, 2 turns)."}],
		"actions": [
			{"id": "ooze_slam", "name": "Ooze Slam", "target": "single", "power": 1.0, "beats": [1.1], "weight": 8, "fx": "smash"},
			{"id": "acid_spit", "name": "Acid Spit", "target": "single", "power": 0.8, "dtype": "magic", "beats": [0.9], "speed": 1.2, "weight": 5, "fx": "poison",
				"effects": [{"type": "vuln", "turns": 2, "amount": 0.2}]},
			{"id": "harden", "name": "Harden", "target": "self", "weight": 3, "fx": "buff",
				"effects": [{"type": "def_up", "turns": 3, "amount": 0.6}]},
			{"id": "bud_off", "name": "Bud Off", "target": "self", "summon": "slime", "weight": 1, "fx": "summon"},
		]},
	"cave_bat": {"name": "Cave Bat", "flying": true, "stats": {"hp": 18, "atk": 5, "int": 2, "pres": 0, "mres": 1, "spd": 9}, "coins": [3, 6],
		"loot": [{"chance": 0.2, "item": "throwing_knife", "if": {"perfect_kill": true}}],
		"actions": [
			{"id": "bite_flurry", "name": "Bite Flurry", "target": "single", "power": 0.45, "hits": 3, "force": "light", "beats": [0.8, 1.05, 1.3], "speed": 1.1, "weight": 6, "fx": "slash"},
			{"id": "frenzy", "name": "Frenzy", "target": "single", "power": 0.35, "hits": 4, "force": "light", "beats": [0.7, 0.85, 1.1, 1.25], "speed": 1.2, "weight": 3, "fx": "slash"},
			{"id": "bite", "name": "Bite", "target": "single", "power": 1.0, "force": "light", "beats": [0.8], "speed": 1.2, "weight": 1, "fx": "slash"},
			{"id": "flutter", "name": "Flutter", "target": "self", "weight": 3, "fx": "smoke",
				"effects": [{"type": "evade", "turns": 99}]},
			{"id": "screech", "name": "Screech", "target": "all", "weight": 1, "fx": "debuff",
				"effects": [{"type": "weak", "turns": 2, "amount": 0.25}]},
		]},
	"goblin": {"name": "Goblin", "stats": {"hp": 32, "atk": 8, "int": 2, "pres": 2, "mres": 1, "spd": 6}, "coins": [6, 12],
		"voice": "goo", "speech": {
			"act": {"shank": ["Stabby stab!", "Gimme your shinies!"], "dirty_trick": ["Hehe, smell this!", "Lick the knife first..."],
				"war_paint": ["Ooh, I look scary now.", "Paint makes me STRONG!"], "call_bats": ["Bats! Get 'em!", "*fweeeet!*"]},
			"fall": ["Not... fair...", "Tell my mum... I was brave...", "Blegh."]},
		"loot": [{"chance": 0.08, "pick": ["rusty_sword", "bone_knife"]},
			{"chance": 0.3, "item": "bomb", "if": {"killed_by": "poison"}}],
		"actions": [
			{"id": "shank", "name": "Shank", "target": "single", "power": 1.0, "beats": [0.9], "speed": 1.1, "weight": 3, "fx": "slash"},
			{"id": "dirty_trick", "name": "Dirty Trick", "target": "single", "power": 0.5, "force": "light", "beats": [0.7], "speed": 1.2, "weight": 2, "fx": "poison",
				"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "atk"}]},
			{"id": "war_paint", "name": "War Paint", "target": "self", "weight": 1, "fx": "buff",
				"effects": [{"type": "atk_up", "turns": 3, "amount": 0.3}]},
			{"id": "call_bats", "name": "Whistle for Bats", "target": "self", "summon": "cave_bat", "weight": 1, "fx": "summon"},
		]},
	# Every turn: a heavy attack AND more Rage. End the fight fast.
	"goblin_brute": {"name": "Goblin Brute", "elite": true, "stats": {"hp": 95, "atk": 10, "int": 2, "pres": 4, "mres": 2, "spd": 4}, "coins": [25, 40],
		"voice": "goo", "speech": {
			"act": {"club": ["SMASH!", "Brute bonk you!"], "ground_pound": ["STOMP STOMP!", "Floor go boom!"],
				"skull_crack": ["Hold still, tiny.", "Crack!"]},
			"fall": ["Brute... sleepy...", "Ow. Big ow."]},
		"loot": [{"gear_choice": 2}, {"chance": 0.45, "item": "random"}, {"chance": 0.16, "cantrip": "random"},
			{"chance": 0.5, "item": "war_axe", "if": {"no_hero_fell": true, "max_rounds": 6}}],
		"actions": [
			{"id": "club", "name": "Club Smash", "target": "single", "power": 1.4, "force": "heavy", "beats": [1.6], "speed": 0.9, "weight": 3, "fx": "smash",
				"self_effects": [{"type": "rage", "turns": 99, "amount": 0.15}]},
			{"id": "ground_pound", "name": "Ground Pound", "target": "all", "power": 0.7, "force": "heavy", "beats": [1.3], "weight": 2, "fx": "smash",
				"self_effects": [{"type": "rage", "turns": 99, "amount": 0.15}]},
			{"id": "skull_crack", "name": "Skull Crack", "target": "single", "power": 1.2, "force": "heavy", "beats": [1.5], "speed": 0.95, "weight": 2, "fx": "smash",
				"effects": [{"type": "vuln", "turns": 2, "amount": 0.2}], "self_effects": [{"type": "rage", "turns": 99, "amount": 0.15}]},
		]},
	"mire_king": {"name": "Mire King", "boss": true, "stats": {"hp": 110, "atk": 8, "int": 7, "pres": 4, "mres": 4, "spd": 5}, "coins": [60, 80],
		"voice": "goo", "speech": {
			"act": {"spore_cloud": ["Breathe deep, morsels.", "Mmm, swamp air!"], "call_brood": ["Come, my children!", "Rise, my little oozes!"],
				"swell": ["Rrrrribbit... I GROW!", "Gulp... gulp... GULP!"], "belly_flop": ["BELLY... FLOP!", "Make way for the KING!"]},
			"fall": ["My... beautiful... swamp...", "Croak."]},
		"loot": [{"item": "random"}, {"chance": 0.5, "item": "elixir", "if": {"no_hero_fell": true}},
			{"coins": [20, 40], "if": {"solo": true}}],
		"pattern": ["tongue_lash", "spore_cloud", "call_brood", "swell", "belly_flop"],
		"actions": [
			{"id": "tongue_lash", "name": "Tongue Lash", "target": "single", "power": 0.7, "hits": 2, "force": "light", "beats": [0.8, 1.0], "speed": 1.3, "fx": "slash"},
			{"id": "spore_cloud", "name": "Spore Cloud", "target": "all", "power": 0.5, "dtype": "magic", "beats": [1.0], "fx": "poison",
				"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "int"}]},
			{"id": "call_brood", "name": "Call the Brood", "target": "self", "summon": "slime", "fx": "summon"},
			{"id": "swell", "name": "Swell", "target": "self", "fx": "buff",
				"telegraph": "The Mire King swells up... a Belly Flop is coming!",
				"effects": [{"type": "shield", "turns": 99, "amount": 1.2, "scale": "atk"}]},
			{"id": "belly_flop", "name": "Belly Flop", "target": "all", "power": 1.4, "force": "heavy", "beats": [1.8], "speed": 0.9, "fx": "smash"},
		]},
}
const MAX_ENEMIES := 4
const SPEECH_CHANCE := 0.6  # how often a talking monster speaks when it acts (falling always)
const ENEMY_DAMAGE_MULT := 2.0  # every monster hit and monster poison deals this much more
const MAX_SUMMONS := 3  # per fight; summoned monsters never summon themselves

# Weapons: type (gives two abilities), dmg (weapon damage), speed (how much POW adds to ATK).
# look: weapon sprite, or armor colors (see Art.hero_sprite). Trinkets aren't drawn.
const EQUIPMENT := {
	"iron_sword": {"name": "Iron Sword", "slot": "weapon", "type": "sword", "dmg": 4, "speed": "medium", "stats": {}, "look": "w_iron_sword"},
	"rusty_sword": {"name": "Rusty Sword", "slot": "weapon", "type": "sword", "dmg": 5, "speed": "medium", "stats": {"spd": -1}, "look": "w_rusty_sword"},
	"war_axe": {"name": "War Axe", "slot": "weapon", "type": "axe", "dmg": 6, "speed": "heavy", "stats": {"spd": -1}, "look": "w_war_axe"},
	"short_bow": {"name": "Short Bow", "slot": "weapon", "type": "bow", "dmg": 3, "speed": "medium", "stats": {}, "look": "w_short_bow"},
	"hunting_bow": {"name": "Hunting Bow", "slot": "weapon", "type": "bow", "dmg": 4, "speed": "medium", "stats": {"spd": 1, "dex": 1}, "look": "w_hunting_bow"},
	"apprentice_staff": {"name": "Apprentice Staff", "slot": "weapon", "type": "staff", "dmg": 2, "speed": "heavy", "stats": {"int": 1}, "look": "w_apprentice_staff"},
	"oak_staff": {"name": "Oak Staff", "slot": "weapon", "type": "staff", "dmg": 3, "speed": "heavy", "stats": {"int": 4}, "look": "w_oak_staff"},
	"dagger": {"name": "Dagger", "slot": "weapon", "type": "dagger", "dmg": 4, "speed": "light", "stats": {}, "look": "w_dagger"},
	"bone_knife": {"name": "Bone Knife", "slot": "weapon", "type": "dagger", "dmg": 5, "speed": "light", "stats": {"spd": 1, "dex": 1}, "look": "w_bone_knife"},
	"leather_vest": {"name": "Leather Vest", "slot": "armor", "stats": {"pres": 2, "hp": 5}, "look": {"light": "n", "dark": "N"}},
	"chainmail": {"name": "Chainmail", "slot": "armor", "stats": {"pres": 4, "spd": -1}, "look": {"light": "g", "dark": "G"}},
	"mage_robe": {"name": "Mage Robe", "slot": "armor", "stats": {"mres": 3, "int": 1}, "look": {"light": "b", "dark": "B"}},
	"lucky_charm": {"name": "Lucky Charm", "slot": "trinket", "stats": {"spd": 1, "dex": 2}},
	"mana_amulet": {"name": "Spirit Amulet", "slot": "trinket", "stats": {"mana": 8}},
	"giants_belt": {"name": "Giant's Belt", "slot": "trinket", "stats": {"hp": 15}},
	"focus_ring": {"name": "Focus Ring", "slot": "trinket", "stats": {"def": 3}},
	"warding_charm": {"name": "Warding Charm", "slot": "trinket", "stats": {"mres": 3}},
}
const SLOTS := ["weapon", "armor", "trinket"]
# Gear that can drop or be sold (starting weapons included).
const LOOT_GEAR := ["rusty_sword", "war_axe", "hunting_bow", "oak_staff", "bone_knife", "leather_vest", "chainmail",
	"mage_robe", "lucky_charm", "mana_amulet", "giants_belt", "focus_ring", "warding_charm"]

const FLOOR_ENCOUNTERS := {
	1: {
		"normal": [["slime", "slime"], ["goblin", "cave_bat"], ["cave_bat", "cave_bat", "slime"], ["goblin", "slime"]],
		"elite": [["goblin_brute"]],
		"boss": [["mire_king"]],
	},
}
const FLOOR_NAMES := {1: "The Mossy Depths"}
const LAST_FLOOR := 1  # floors 2-4 come in a later milestone

# ---------------------------------------------------------------- rooms
# A floor is FLOOR_STEPS choices, then the boss. At each step the party is offered 2-3 doors.
# Doors only show the kind of room; an Unknown door becomes one of UNKNOWN_TYPES on entry.
const FLOOR_STEPS := 7
const DOORS := {
	"combat": {"name": "Monsters", "desc": "A fight with a group of monsters.", "icon": "icon_combat"},
	"elite": {"name": "Elite", "desc": "A dangerous foe. Gear and better loot.", "icon": "icon_elite"},
	"shop": {"name": "Shop", "desc": "Spend coins on gear, items, cantrips and cleansing.", "icon": "icon_shop"},
	"rest": {"name": "Rest Site", "desc": "Heal up, cleanse a curse or train an ability.", "icon": "icon_rest"},
	"unknown": {"name": "Unknown", "desc": "Could be a blessing, a curse, a trap or a riddle. You'll find out inside.", "icon": "icon_unknown"},
	"boss": {"name": "Boss", "desc": "The guardian of this floor.", "icon": "icon_boss"},
}
const DOOR_WEIGHTS := {"combat": 38, "unknown": 32, "elite": 10, "shop": 10, "rest": 10}
const DOOR_MIN_STEP := {"elite": 3, "shop": 2, "rest": 3}  # steps count from 1
const UNKNOWN_TYPES := {"trap": 3, "curse": 2, "boon": 3, "puzzle": 3}
const ROOM_SCENES := {
	"combat": "res://scenes/combat.tscn", "elite": "res://scenes/combat.tscn", "boss": "res://scenes/combat.tscn",
	"shop": "res://scenes/events/shop.tscn", "rest": "res://scenes/events/rest.tscn",
	"trap": "res://scenes/events/trap.tscn", "curse": "res://scenes/events/curse.tscn",
	"boon": "res://scenes/events/boon.tscn", "puzzle": "res://scenes/events/puzzle.tscn",
}

# ---------------------------------------------------------------- lasting modifiers
# stats: flat bonus. stat_mult: multiplier. qte_speed: QTE speed multiplier (higher = harder).
# start_mana: fraction of Mana at the start of each fight. post_combat_heal: fraction of max HP.
# req: a stat check (QTE, see STAT_CHECK_STEP) a hero must pass to receive this boon.
const CURSES := {
	"frail": {"name": "Frail", "desc": "Max HP -15%.", "stat_mult": {"hp": 0.85}},
	"sluggish": {"name": "Sluggish", "desc": "SPD -2.", "stats": {"spd": -2}},
	"withered": {"name": "Withered", "desc": "ATK and Intellect -20%.", "stat_mult": {"atk": 0.8, "int": 0.8}},
	"brittle": {"name": "Brittle", "desc": "PRES and MRES -2.", "stats": {"pres": -2, "mres": -2}},
	"clumsy": {"name": "Clumsy", "desc": "DEF -3: tighter defense timing.", "stats": {"def": -3}},
	"drained": {"name": "Drained", "desc": "Start every fight with half your {mana}.", "start_mana": 0.5},
	"jinxed": {"name": "Jinxed", "desc": "Your QTEs run 25% faster.", "qte_speed": 1.25},
}
const BOONS := {
	"vigor": {"name": "Vigor", "desc": "Max HP +12.", "stats": {"hp": 12}},
	"might": {"name": "Might", "desc": "ATK +3.", "stats": {"atk": 3}, "req": {"stat": "atk", "min": 8}},
	"arcana": {"name": "Arcana", "desc": "Intellect +4.", "stats": {"int": 4}, "req": {"stat": "int", "min": 7}},
	"swiftness": {"name": "Swiftness", "desc": "SPD +2.", "stats": {"spd": 2}, "req": {"stat": "spd", "min": 6}},
	"stone_skin": {"name": "Stone Skin", "desc": "PRES +3.", "stats": {"pres": 3}, "req": {"stat": "pres", "min": 3}},
	"spirit_shell": {"name": "Spirit Shell", "desc": "MRES +3.", "stats": {"mres": 3}, "req": {"stat": "mres", "min": 3}},
	"deft_hands": {"name": "Deft Hands", "desc": "DEX +2: easier attack QTEs.", "stats": {"dex": 2}, "req": {"stat": "dex", "min": 6}},
	"keen_reflexes": {"name": "Keen Reflexes", "desc": "DEF +3: wider defense timing.", "stats": {"def": 3}},
	"deep_well": {"name": "Deep Well", "desc": "+10 max {mana}.", "stats": {"mana": 10}},
	"lucky_star": {"name": "Lucky Star", "desc": "Your QTEs run 20% slower.", "qte_speed": 0.8},
	"regeneration": {"name": "Regeneration", "desc": "Heal 12% max HP after every fight.", "post_combat_heal": 0.12},
}

# ---------------------------------------------------------------- events
# Base prices in copper (shops vary them by +-10%).
const PRICES := {
	"health_potion": 14, "throwing_knife": 12, "bomb": 18, "elixir": 24, "smelling_salts": 14,
	"pocket_sand": 32, "rally": 38, "focus": 32, "war_cry": 40, "second_wind": 36, "bandage": 30,
	"mend": 40, "smoke_bomb": 36, "hunters_mark": 34, "barrier": 40, "fireworks": 36, "quickstep": 38,
	"assassinate": 45, "drain": 45,
	"iron_sword": 30, "rusty_sword": 40, "war_axe": 52, "short_bow": 30, "hunting_bow": 44, "apprentice_staff": 30,
	"oak_staff": 46, "dagger": 30, "bone_knife": 42, "leather_vest": 40, "chainmail": 52, "mage_robe": 44,
	"lucky_charm": 38, "mana_amulet": 40, "giants_belt": 50, "focus_ring": 40, "warding_charm": 40,
}
# Shops are bartering stalls (see shop_event.gd). The merchant brings out SHOP_OFFERS offers one at
# a time (gear, consumables or cantrips), then cleansing if anyone is cursed, then a special offer
# if his mood reached SHOP_SPECIAL_MOOD. Players put items and coins on the table: coins count at
# face value, items at TRADE_VALUE of their price (x2 for a category he loves, x0.2 for one he
# hates: TASTE_MULT). His price is hidden; below it he counters with how much more he wants.
const SHOP_OFFERS := 4
const SHOP_CLEANSE_PRICE := 35
const SHOP_SPECIAL_MOOD := 3       # mood the special offer needs (moods start at 0)
const SHOP_SPECIAL_DISCOUNT := 0.7  # the special offer's price, of its usual
const SHOP_INSULT := 0.5           # offers under this share of his price: he's insulted (mood -1)
const SHOP_GENEROUS := 1.2         # deals at this share of his price or more: mood +1
const SHOP_BUNDLE := 3             # deals with this many things, or things from 2+ players: mood +1
const SHOP_PRICE_SPREAD := 0.1     # his prices vary by up to this much either way
const TRADE_VALUE := 0.6
const TASTE_MULT := {"love": 2.0, "hate": 0.2}
# Haggling: a push works at chance (minus per_push for each earlier push on this offer) and takes
# discount off its price; a failed one annoys him: every price +annoyed for the rest of the visit.
const HAGGLE := {"chance": 0.6, "per_push": 0.15, "discount": 0.15, "annoyed": 0.10}
# What a merchant can secretly love or hate (one of each per visit): gear by its slot, or a list.
const TRADE_CATEGORIES := {
	"weapons": {"name": "weapons", "slot": "weapon"},
	"armor": {"name": "armor", "slot": "armor"},
	"trinkets": {"name": "trinkets", "slot": "trinket"},
	"potions": {"name": "potions", "items": ["health_potion", "elixir", "smelling_salts"]},
	"throwables": {"name": "throwables", "items": ["throwing_knife", "bomb"]},
	"fire": {"name": "fire things", "items": ["bomb", "war_axe"]},
	"shiny": {"name": "shiny things", "items": ["lucky_charm", "mana_amulet", "warding_charm", "focus_ring", "mage_robe", "oak_staff"]},
}
# The merchants. stand: how their stall is drawn (blanket, minecart, crates). love / hate: how they
# react when you hover an item they love or hate over the counter (see shop_event.gd's _react).
const SHOP_INTROS := [
	{"name": "Wandering Merchant", "art": "merchant", "stand": "blanket", "love": "sparkle", "hate": "eyeroll",
		"desc": "A hooded merchant has spread a blanket of wares across the tunnel floor.",
		"say": "Coin and goods only. Each piece shown once.", "voice": "goo"},
	{"name": "Goblin Bazaar", "art": "goblin", "stand": "minecart", "love": "hop", "hate": "tongue",
		"desc": "A surprisingly honest goblin runs a stall out of an old minecart.",
		"say": "Cheap! Mostly not stolen!", "voice": "goo"},
	{"name": "Ratfolk Peddler", "art": "ratfolk", "stand": "crates", "love": "squeak", "hate": "tail",
		"desc": "A twitchy ratfolk has stacked crates into a stall and keeps sniffing at your pockets.",
		"say": "Squeak! Trades! Good trades!", "voice": "goo"},
]
# What merchants say (a random line of the kind; %s = an amount of money).
const SHOP_LINES := {
	"offer": ["How about this?", "Fresh stock! Barely used.", "This one's special. Probably."],
	"counter": ["Add %s and it's yours.", "%s more and we have a deal."],
	"insult": ["You insult me!", "Ha! No."],
	"deal": ["Pleasure doing business!", "Sold!", "A fine trade."],
	"haggle_ok": ["Fine, fine... a little cheaper.", "You drive a hard bargain."],
	"haggle_bad": ["Greedy! Prices just went up.", "Now you've annoyed me."],
	"pass": ["Suit yourself.", "Your loss."],
	"cleanse": ["Cursed? I can lift that. For a price."],
	"special": ["You've been good to me... I saved this one for you.", "A special deal, just for you."],
	"done": ["That's all I've got. Come again!", "Sold out! Well, for you."],
}

# art: the event picture (default icon_trap). qte: the QTE each hero plays. damage: fraction of max HP lost per quality [Miss, Good, Perfect].
# disarm: heroes with this stat can disarm the trap safely instead of playing the QTE.
# Traps never knock a hero below 1 HP.
const TRAPS := {
	"spike_pit": {"name": "Spike Pit", "verb": "Leap clear", "qte": "direction", "speed": 1.0, "damage": [0.25, 0.10, 0.0],
		"disarm": {"stat": "dex", "min": 8, "verb": "Jam the trigger plate"},
		"desc": "The floor gives way above a bed of rusty spikes!"},
	"swinging_blade": {"name": "Swinging Blade", "art": "swinging_blade", "verb": "Time the dash", "qte": "timing", "speed": 1.2, "damage": [0.30, 0.12, 0.0],
		"disarm": {"stat": "dex", "min": 7, "verb": "Slip under the blade"},
		"desc": "A pendulum blade sweeps back and forth across the corridor."},
	"cave_in": {"name": "Cave-in", "art": "cave_in", "verb": "Shove the rocks", "qte": "mash", "speed": 1.0, "damage": [0.25, 0.12, 0.03],
		"disarm": {"stat": "atk", "min": 9, "verb": "Hold up the beam"},
		"desc": "The ceiling groans. Rocks rain down and pin you in place!"},
	"hex_runes": {"name": "Hex Runes", "art": "hex_runes", "verb": "Trace the counter-rune", "qte": "sequence", "speed": 1.0, "damage": [0.15, 0.05, 0.0],
		"curse_on_miss": "jinxed", "disarm": {"stat": "int", "min": 9, "verb": "Unravel the runes"},
		"desc": "Glowing runes flare under your feet. Something feels off..."},
}
const TRAP_PERFECT_COINS := 8  # a Perfect (or a disarm) also turns up some loot

# One hero must bear the curse (%s = their name). Their player picks one of two curses or
# tries to resist: a hard QTE where only a Perfect avoids the curse, and resisting forfeits the gift.
const CURSE_EVENTS := [
	{"name": "Witch's Hut", "art": "witch", "gift_coins": 30,
		"desc": "A crooked witch blocks the path, cackling, and points a bony finger at %s. She'll pay {coins:30} for the privilege.",
		"say": "Every traveler pays my toll! Hee hee!", "voice": "goo"},
	{"name": "Whispering Idol", "art": "idol", "gift_item": "elixir",
		"desc": "A jade idol whispers your names. Its gaze settles on %s. Accept its mark and it gives up the elixir in its hands.",
		"say": "Bear my mark... and the elixir is yours.", "voice": "goo"},
	{"name": "Hex Fog", "art": "hex_fog", "gift_coins": 20,
		"desc": "A violet fog rolls through the cave and coils around %s. Coins glitter where it passed."},
]
const CURSE_CHOICES := 2
const CURSE_RESIST := {"qte": "sequence", "speed": 1.3}

const BOON_EVENTS := [
	{"name": "Fairy Ring", "art": "fairy",
		"desc": "Glowing mushrooms circle a mossy glade. Tiny voices offer each of you a gift.",
		"say": "A gift! A gift for each of you!", "voice": "goo"},
	{"name": "Ancient Shrine", "art": "shrine",
		"desc": "A forgotten shrine hums with old power. Each of you may ask it for one blessing."},
	{"name": "Wishing Well", "art": "wishing_well",
		"desc": "A well full of starlight. Toss in a wish and a blessing floats back up."},
]
const BOON_CHOICES := 3

# Stat checks in events never lock an option. A check's "min" is where its QTE runs at normal
# speed; every point of the stat above it makes the QTE STAT_CHECK_STEP slower (easier), every
# point below makes it faster (see Run.check_qte_speed).
const STAT_CHECK_STEP := 0.06
# The QTE a boon's stat check uses.
const STAT_CHECK_QTE := {"atk": "mash", "dex": "direction", "spd": "direction", "int": "sequence",
	"pres": "mash", "mres": "sequence", "def": "timing"}
# What happens when a hero fails the QTE for a boon with a requirement: the blessing fizzles and one
# of these strikes instead. hurt: fraction of max HP (never below 1). coins: copper lost. curse: a
# random curse. steal: a random consumable from the bag. %s = the hero's name.
const BOON_MISHAPS := [
	{"text": "The blessing curdles and a feeling of dread dominates your mind. Holy light smites %s!", "hurt": 0.15},
	{"text": "A loose rock drops from above and bonks %s on the head! You feel a little stupider.", "hurt": 0.10, "int": 0.8},
	{"text": "The magic sours into a curse on %s!", "curse": true},
	{"text": "Giggling sprites empty %s's purse and flee!", "coins": 15},
	{"text": "A magpie swoops down and makes off with something from %s's bag!", "steal": true},
	{"text": "The glade erupts in stinging spores. %s staggers out coughing!", "hurt": 0.08, "coins": 5},
]

# Old runes in riddles: each player rolls to read them, with their best INT hero. Roll =
# randf() + RUNE_ROLL_STEP x (INT - the riddle's min). Below RUNE_PARTIAL: nothing readable;
# below RUNE_FULL: some words readable; otherwise all of it.
const RUNE_ROLL_STEP := 0.1
const RUNE_PARTIAL := 0.35
const RUNE_FULL := 0.75

# Multiple-choice riddles and logic puzzles. answer = index into options (shuffled when shown).
# Text inside [[...]] is written in old runes: each player rolls to read them with their best
# hero's req stat (INT) against req.min (see RUNE_ROLL_STEP): none, some or all of the words.
const PUZZLES := [
	{"kind": "riddle", "q": "The more you take, the more you leave behind. What am I?",
		"options": ["Footsteps", "Gold", "Time", "Memories"], "answer": 0},
	{"kind": "riddle", "q": "I have a mouth but [[never eat, a bed but never sleep]]. What am I?",
		"req": {"stat": "int", "min": 6}, "options": ["A river", "A cave", "A dragon", "A coffin"], "answer": 0},
	{"kind": "riddle", "q": "Light as a feather, [[yet the strongest warrior can't hold me for long]]. What am I?",
		"req": {"stat": "int", "min": 7}, "options": ["Breath", "A shadow", "Smoke", "A secret"], "answer": 0},
	{"kind": "riddle", "q": "What can you catch but never throw?",
		"options": ["A cold", "A ball", "A fish", "A thief"], "answer": 0},
	{"kind": "riddle", "q": "I have cities but no houses, [[forests but no trees, rivers but no water]]. What am I?",
		"req": {"stat": "int", "min": 8}, "options": ["A map", "A dream", "A painting", "A ruin"], "answer": 0},
	{"kind": "logic", "q": "The runes read [[2, 6, 12, 20, 30]] ... Which rune comes next?",
		"req": {"stat": "int", "min": 8}, "options": ["42", "40", "36", "48"], "answer": 0},
	{"kind": "logic", "q": "Three chests. Gold: \"Not here.\" Silver: \"It's in the gold chest.\" Bronze: \"Not in me.\" Only one sign is true. Where is the treasure?",
		"options": ["Bronze chest", "Gold chest", "Silver chest", "None of them"], "answer": 0},
	{"kind": "logic", "q": "A guard who always lies or always tells the truth says: [[\"I am a liar, or the left door is safe.\"]] Which door is safe?",
		"req": {"stat": "int", "min": 6}, "options": ["The left door", "The right door", "Neither door", "Can't tell"], "answer": 0},
	{"kind": "logic", "q": "A goblin, a slime and a bat stand in a line. The goblin is not first. The bat stands right behind the slime. Who is last?",
		"options": ["The goblin", "The slime", "The bat", "Can't tell"], "answer": 0},
	{"kind": "logic", "q": "3 skulls weigh as much as 2 gems. [[1 gem weighs as much as 3 coins.]] How many coins balance 6 skulls?",
		"req": {"stat": "int", "min": 7}, "options": ["12", "9", "18", "8"], "answer": 0},
]
const PUZZLE_INTROS := {
	"riddle": {"name": "The Stone Sphinx", "art": "sphinx",
		"desc": "A stone face carved into the wall opens its eyes and speaks.",
		"say": "Answer, and be rewarded. Fail, and suffer.", "voice": "goo"},
	"logic": {"name": "Rune Lock", "art": "rune_door",
		"desc": "A vault door is covered in runes. A plaque reads: \"Solve me and the vault is yours. Guess wrong and feel my sting.\""},
}
const PUZZLE_REWARD_COINS := 25  # plus a random item, for each of the answering player's heroes
const PUZZLE_PENALTY_HP := 0.12

const REST_HEAL := 0.35


## [b]action[/b](id: String) -> Dictionary[br]
## An action by id: an ability, cantrip or item.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the action id[br]
## [b]Outputs:[/b] Dictionary: its Data.ACTIONS entry, or {} for no such action
func action(id: String) -> Dictionary:
	return ACTIONS.get(id, {})


## [b]cost_res[/b](a: Dictionary) -> String[br]
## Which pool an action's cost comes from, by its fantasy: "stamina" (physical) or "mana"
## (magical).[br]
## [b]Inputs:[/b][br]
## - [param a] (Dictionary): the action[br]
## [b]Outputs:[/b] String: "stamina" or "mana"
func cost_res(a: Dictionary) -> String:
	return a.get("res", "mana")


## [b]cost_text[/b](a: Dictionary) -> String[br]
## An action's cost as text with its pool's bauble, e.g. "6 {sta}" ("" when free).[br]
## [b]Inputs:[/b][br]
## - [param a] (Dictionary): the action[br]
## [b]Outputs:[/b] String: the cost text, or "" when free
func cost_text(a: Dictionary) -> String:
	if a.get("cost", 0) <= 0:
		return ""
	return "%d %s" % [a.cost, "{sta}" if cost_res(a) == "stamina" else "{mana}"]


## [b]status_name[/b](type: String, amount: float) -> String[br]
## A status's display name, with its tier for tiered statuses (e.g. "Fortified II").[br]
## [b]Inputs:[/b][br]
## - [param type] (String): the status id[br]
## - [param amount] (float) (optional, default 0.0): its amount (decides the tier)[br]
## [b]Outputs:[/b] String: the name
func status_name(type: String, amount := 0.0) -> String:
	var s: Dictionary = STATUSES.get(type, {})
	var label: String = s.get("name", type)
	if s.has("tier"):
		label += " " + ["I", "II", "III", "IV", "V"][clampi(int(round(amount / s.tier)) - 1, 0, 4)]
	return label


## [b]class_def[/b](id: String) -> Dictionary[br]
## A class by id.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the class id[br]
## [b]Outputs:[/b] Dictionary: its Data.CLASSES entry, or {}
func class_def(id: String) -> Dictionary:
	return CLASSES.get(id, {})


## [b]door[/b](kind: String) -> Dictionary[br]
## A door kind's definition.[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): the door kind (combat, elite, shop...)[br]
## [b]Outputs:[/b] Dictionary: its Data.DOORS entry (the Unknown door's for an unknown kind)
func door(kind: String) -> Dictionary:
	return DOORS.get(kind, DOORS.unknown)


## [b]modifier[/b](id: String) -> Dictionary[br]
## A boon or curse definition.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the boon or curse id[br]
## [b]Outputs:[/b] Dictionary: its Data.BOONS or Data.CURSES entry, or {}
func modifier(id: String) -> Dictionary:
	return BOONS.get(id, CURSES.get(id, {}))


## [b]price[/b](id: String) -> int[br]
## What something costs at a shop, before his tastes and moods.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item, gear or cantrip id[br]
## [b]Outputs:[/b] int: the price in copper (30 for anything without one)
func price(id: String) -> int:
	return PRICES.get(id, 30)


## [b]trade_value[/b](id: String) -> int[br]
## What an item counts for on a merchant's table, before his tastes (see TRADE_VALUE).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] int: the value in copper (at least 1)
func trade_value(id: String) -> int:
	return maxi(1, int(round(price(id) * TRADE_VALUE)))


## [b]trade_categories[/b](id: String) -> Array[br]
## The trade categories (TRADE_CATEGORIES keys) an item or piece of gear belongs to.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] Array: the category keys
func trade_categories(id: String) -> Array:
	var slot: String = EQUIPMENT.get(id, {}).get("slot", "")
	return TRADE_CATEGORIES.keys().filter(func(k):
		return TRADE_CATEGORIES[k].get("slot", "-") == slot or TRADE_CATEGORIES[k].get("items", []).has(id))


## [b]sell_price[/b](id: String) -> int[br]
## What an item is worth when it can't be kept (a full bag sells it on the spot): half its
## price.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] int: the value in copper (at least 1)
func sell_price(id: String) -> int:
	return maxi(1, int(price(id) * SELL_RATIO))


## [b]is_gear[/b](id: String) -> bool[br]
## Whether an id is a piece of gear (not a consumable).[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] bool: true for gear
func is_gear(id: String) -> bool:
	return EQUIPMENT.has(id)


## [b]item_name[/b](id: String) -> String[br]
## A consumable's or a piece of gear's name.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): an item or gear id[br]
## [b]Outputs:[/b] String: its name
func item_name(id: String) -> String:
	return EQUIPMENT[id].name if EQUIPMENT.has(id) else ACTIONS.get(id, {}).get("name", id)


## [b]kit_points[/b](kit: Array) -> int[br]
## Points a starting kit costs (see KIT_BUDGET).[br]
## [b]Inputs:[/b][br]
## - [param kit] (Array): the starting item ids[br]
## [b]Outputs:[/b] int: the points
func kit_points(kit: Array) -> int:
	var total := 0
	for id in kit:
		total += KIT_POINTS.get(id, 0)
	return total


## [b]kit_problem[/b](kit: Array, unlocked: Array) -> String[br]
## Why a starting kit isn't allowed, or "" when it is: a locked or unknown item, a second copy, more
## than one powerful item, or over budget. unlocked: what the player has unlocked.[br]
## [b]Inputs:[/b][br]
## - [param kit] (Array): the starting item ids[br]
## - [param unlocked] (Array): the ids the player may pick[br]
## [b]Outputs:[/b] String: the reason, or ""
func kit_problem(kit: Array, unlocked: Array) -> String:
	var powerful := 0
	for i in kit.size():
		var id: String = kit[i]
		if not KIT_POINTS.has(id) or not unlocked.has(id):
			return "%s isn't unlocked" % item_name(id)
		if kit.find(id) != i:
			return "Only one of each item"
		if KIT_POINTS[id] >= KIT_POWERFUL:
			powerful += 1
	if powerful > 1:
		return "Only one powerful item"
	if kit_points(kit) > KIT_BUDGET:
		return "Not enough points"
	return ""


## [b]equip_desc[/b](id: String) -> String[br]
## One-line description of a piece of gear, e.g. "Sword - 4 damage, medium (85% of strength). SPD
## -1".[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the gear id[br]
## [b]Outputs:[/b] String: the description, or "" for no such gear
func equip_desc(id: String) -> String:
	var e: Dictionary = EQUIPMENT.get(id, {})
	if e.is_empty():
		return ""
	var parts: Array = []
	if e.slot == "weapon":
		parts.append("%s - %d damage, %s (%d%% of strength)" % [WEAPON_TYPES[e.type].name, e.dmg, e.speed, round(WEAPON_SPEEDS[e.speed] * 100)])
	for k in e.stats:
		parts.append("%s %s%d" % [STAT_NAMES[k], "+" if e.stats[k] > 0 else "", e.stats[k]])
	if e.slot == "weapon":
		var sk: Array = WEAPON_TYPES[e.type].abilities.map(func(a): return ACTIONS[a].name)
		parts.append("Abilities: " + ", ".join(sk))
	return ". ".join(parts)


## [b]stat_label[/b](k: String) -> String[br]
## A stat's name in text: Mana and stamina as {mana} / {sta} (baubles on screen, words in
## tooltips).[br]
## [b]Inputs:[/b][br]
## - [param k] (String): the stat key[br]
## [b]Outputs:[/b] String: the label text
func stat_label(k: String) -> String:
	return {"mana": "{mana}", "stamina": "{sta}"}.get(k, STAT_NAMES[k])


## [b]req_text[/b](req: Dictionary) -> String[br]
## A stat check as text, e.g. "DEX 8".[br]
## [b]Inputs:[/b][br]
## - [param req] (Dictionary): the check[br]
## [b]Outputs:[/b] String: the text
func req_text(req: Dictionary) -> String:
	return "%s %d" % [STAT_NAMES[req.stat], req.min]


## [b]monster_action[/b](monster_id: String, action_id: String) -> Dictionary[br]
## A monster's action by id.[br]
## [b]Inputs:[/b][br]
## - [param monster_id] (String): the monster (a Data.MONSTERS key)[br]
## - [param action_id] (String): the action's id[br]
## [b]Outputs:[/b] Dictionary: the action, or the monster's first one when there's no such id
func monster_action(monster_id: String, action_id: String) -> Dictionary:
	for a in MONSTERS[monster_id].actions:
		if a.id == action_id:
			return a
	return MONSTERS[monster_id].actions[0]
