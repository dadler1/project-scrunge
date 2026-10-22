extends Node
## Static game definitions: classes, abilities, items, monsters, equipment, rooms, events.
## Everything is plain Dictionaries so it can be sent over the network as-is.

const MAX_PARTY := 4

# QTE quality: 0 = Miss, 1 = Good, 2 = Perfect. A Miss does nothing (the Mana is still spent).
const QUALITY_NAMES := ["Miss", "Good", "Perfect"]
const OFFENSE_MULT := [0.0, 1.0, 1.5]
const QTE_PACE := 1.75           # every QTE (attacks, defenses, traps, curses) runs this much faster
const QTE_PERFECT_MAX := 0.05    # seconds: no Perfect timing window is wider than this, edge to edge

# ---------------------------------------------------------------- stats
# POW (physical power, hidden from players) and the weapon make up ATK: ATK = weapon damage +
#   POW x the weapon's speed factor (heavy weapons get more out of POW), plus flat ATK bonuses
#   (Might). Physical skills deal ATK x power.
# DEX: makes the hero's own skill, Revive and trap-disarm QTEs slower and easier
#   (DEX_QTE_STEP per point away from DEX_BASE; see Run.dex_qte_speed). Defenses use DEF instead.
# MATK: spells deal MATK x the spell's power.
# DEF: widens the timing windows of the defense minigames (easier dodges, blocks, parries) and
#   raises the share of each hit Block, Shield Wall and Ward negate.
# PRES / MRES: physical / magical resistance. Each hit loses half of it.
# Stamina: dodging costs it (Dodge, Combat Roll). Full at the start of every fight; the Rest
#   defense gets some back mid-fight.
# SPD: turn order. Every round, whoever has the highest current SPD and hasn't acted goes next,
#   so speed changes mid-fight reorder the turns.
# Mana and stamina are spelled out: their short form on screen is a bauble icon (see Art.rich).
const STAT_NAMES := {"hp": "HP", "mana": "Mana", "stamina": "Stamina", "dodge": "Dodge", "dex": "DEX", "atk": "ATK", "pow": "POW", "matk": "MATK",
	"def": "DEF", "pres": "PRES", "mres": "MRES", "spd": "SPD"}
# Stats shown to players, in order (POW is hidden).
const STAT_ORDER := ["hp", "mana", "stamina", "dodge", "dex", "atk", "matk", "def", "pres", "mres", "spd"]
const STAT_DESCS := {
	"hp": "Health. At 0 you go down.",
	"mana": "Mana. Magical abilities cost it. Full at the start of every fight.",
	"stamina": "Stamina. Physical abilities cost it, and Block and Shield Wall. Full at the start of every fight.",
	"dodge": "Dodges per fight. Dodge and Combat Roll each use one; they come back at the start of every fight.",
	"dex": "Dexterity. Higher DEX makes your skill, Revive and trap-disarm QTEs slower and easier.",
	"atk": "Attack. Physical skills deal ATK x their power. Comes from your weapon and your strength.",
	"pow": "Physical power (strength). Adds to ATK; heavy weapons get more out of it than light ones.",
	"matk": "Magic attack (intellect). Spells deal MATK x their power. Also reads old runes.",
	"def": "Defense. Widens the timing windows of dodge, block, parry and ward, and makes Block, Shield Wall and Ward negate more.",
	"pres": "Physical resistance. Each physical hit loses half your PRES.",
	"mres": "Magical resistance. Each magical hit loses half your MRES.",
	"spd": "Speed. Higher SPD acts earlier every round.",
	"gold": "Gold. Money to be spent at a merchant... or maybe somewhere else.",
}
# What each stat stands for when an event checks it.
const STAT_HINTS := {"atk": "strength", "pow": "strength", "dex": "dexterity", "matk": "intellect", "def": "reflexes",
	"pres": "toughness", "mres": "willpower", "spd": "quickness"}
const DEF_WINDOW_BONUS := 0.05  # each point of DEF widens defense timing windows by 5%
const DEX_BASE := 5         # DEX at which skill QTEs run at the normal pace
const DEX_QTE_STEP := 0.04  # each point of DEX above (below) DEX_BASE makes them 4% slower (faster)

const WEAPON_SPEEDS := {"light": 0.6, "medium": 0.85, "heavy": 1.2}
# Each weapon type grants two skills; the class grants the other two.
const WEAPON_TYPES := {
	"sword": {"name": "Sword", "skills": ["slash", "cleave"]},
	"bow": {"name": "Bow", "skills": ["quick_shot", "volley"]},
	"staff": {"name": "Staff", "skills": ["staff_jab", "arcane_blast"]},
	"dagger": {"name": "Dagger", "skills": ["stab", "backstab"]},
	"axe": {"name": "Axe", "skills": ["hack", "whirling_axe"]},
	"unarmed": {"name": "Bare hands", "skills": ["punch", "kick"]},
}

const CLASSES := {
	"warrior": {
		"name": "Warrior",
		"desc": "Tough front-liner who shields the party.",
		"stats": {"hp": 60, "mana": 10, "stamina": 30, "dodge": 2, "dex": 4, "pow": 7, "matk": 2, "def": 5, "pres": 6, "mres": 2, "spd": 4},
		"skills": ["shield_bash", "iron_will"], "weapon": "iron_sword",
		"defense": "shield_wall",
		"items": ["health_potion", "health_potion"],
	},
	"hunter": {
		"name": "Hunter",
		"desc": "Marksman who slows and marks foes.",
		"stats": {"hp": 45, "mana": 15, "stamina": 25, "dodge": 4, "dex": 7, "pow": 6, "matk": 3, "def": 6, "pres": 3, "mres": 3, "spd": 7},
		"skills": ["aimed_shot", "snare"], "weapon": "short_bow",
		"defense": "combat_roll",
		"items": ["health_potion", "throwing_knife"],
	},
	"mage": {
		"name": "Mage",
		"desc": "Fragile caster who hits every foe.",
		"stats": {"hp": 35, "mana": 40, "stamina": 10, "dodge": 3, "dex": 5, "pow": 2, "matk": 11, "def": 4, "pres": 1, "mres": 6, "spd": 5},
		"skills": ["fireball", "frost_lance"], "weapon": "apprentice_staff",
		"defense": "ward",
		"items": ["health_potion", "bomb"],
	},
	"rogue": {
		"name": "Rogue",
		"desc": "Quick striker who poisons and parries.",
		"stats": {"hp": 40, "mana": 12, "stamina": 28, "dodge": 4, "dex": 8, "pow": 6, "matk": 3, "def": 7, "pres": 2, "mres": 3, "spd": 9},
		"skills": ["poison_blade", "shadow_step"], "weapon": "dagger",
		"defense": "parry",
		"items": ["health_potion", "bomb"],
	},
}
const CLASS_ORDER := ["warrior", "hunter", "mage", "rogue"]

# kind: skill | cantrip | item
# target: enemy | all_enemies | ally | all_allies | self
# stat/power: damage per hit = stat x power (hits: number of hits). stat atk = physical damage
# (reduced by PRES), matk = magical damage (reduced by MRES). flat: fixed damage, ignores resistance.
# heal: fraction of target max HP (heal_fixed: the QTE result doesn't change it). mana_restore: fraction of max Mana. lifesteal: heal self for a
# fraction of damage dealt. mana_gain: flat Mana for the user.
# effects: applied to targets (min_quality = QTE quality needed, max_quality = best quality it still
# applies on). self_effects: applied to the user.
# qte: timing | sequence | mash | direction ; qte_speed scales difficulty (skills only: cantrips and
# items have no QTE and always land as a Good result). fx: combat animation.
const ABILITIES := {
	# --- Class skills ---
	"shield_bash": {"name": "Shield Bash", "kind": "skill", "cost": 6, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.8, "qte": "timing", "qte_speed": 1.2, "fx": "smash",
		"effects": [{"type": "stun", "turns": 1, "min_quality": 2}], "desc": "Slam with your shield.", "evolves": ["concussive_bash", "bulwark_bash"]},
	"iron_will": {"name": "Iron Will", "kind": "skill", "cost": 8, "res": "stamina", "target": "self", "qte": "mash", "fx": "shield",
		"effects": [{"type": "def_up", "turns": 3, "amount": 0.2, "min_quality": 1, "max_quality": 1},
			{"type": "def_up", "turns": 3, "amount": 0.4, "min_quality": 2}], "desc": "Grit your teeth and brace."},
	"aimed_shot": {"name": "Aimed Strike", "kind": "skill", "cost": 6, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.8, "qte": "timing", "qte_speed": 1.4, "fx": "arrow",
		"desc": "Heavy, precise blow. Tighter timing.", "evolves": ["deadeye", "marked_shot"]},
	"snare": {"name": "Snare", "kind": "skill", "cost": 5, "res": "stamina", "target": "enemy", "qte": "direction", "fx": "debuff",
		"effects": [{"type": "slow", "turns": 3, "amount": 0.35, "min_quality": 1}, {"type": "weak", "turns": 2, "amount": 0.2, "min_quality": 2}],
		"desc": "Tangle their legs."},
	"fireball": {"name": "Fireball", "kind": "skill", "cost": 12, "res": "mana", "target": "all_enemies", "stat": "matk", "power": 0.85, "qte": "sequence", "qte_speed": 1.2, "fx": "fire",
		"desc": "Burn all enemies.", "evolves": ["inferno", "searing_blaze"]},
	"frost_lance": {"name": "Frost Lance", "kind": "skill", "cost": 8, "res": "mana", "target": "enemy", "stat": "matk", "power": 1.3, "qte": "sequence", "fx": "frost",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.2, "min_quality": 1}, {"type": "slow", "turns": 2, "amount": 0.25, "min_quality": 2}],
		"desc": "Pierce and chill.", "evolves": ["glacial_spike", "frost_nova"]},
	"poison_blade": {"name": "Poison Blade", "kind": "skill", "cost": 6, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.6, "qte": "timing", "fx": "poison",
		"effects": [{"type": "poison", "turns": 3, "amount": 0.5, "scale": "atk", "min_quality": 1}], "desc": "Coat your blade in venom.",
		"evolves": ["toxic_blade", "crippling_blade"]},
	"shadow_step": {"name": "Shadow Step", "kind": "skill", "cost": 6, "res": "stamina", "target": "self", "qte": "direction", "fx": "smoke",
		"effects": [{"type": "evade", "turns": 99}, {"type": "haste", "turns": 2, "amount": 0.4}], "desc": "Melt into the shadows and quicken."},

	# --- Weapon skills ---
	"slash": {"name": "Slash", "kind": "skill", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "slash",
		"desc": "A solid sword blow.", "evolves": ["mighty_strike", "rending_strike"]},
	"cleave": {"name": "Cleave", "kind": "skill", "cost": 8, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.7, "qte": "timing", "fx": "slash",
		"desc": "Sweep through every enemy.", "evolves": ["whirlwind", "sundering_cleave"]},
	"quick_shot": {"name": "Quick Shot", "kind": "skill", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "arrow",
		"desc": "A fast arrow.", "evolves": ["twin_shot", "piercing_shot"]},
	"volley": {"name": "Volley", "kind": "skill", "cost": 8, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.65, "qte": "timing", "fx": "arrow",
		"desc": "Rain arrows on all enemies.", "evolves": ["arrow_storm", "barbed_volley"]},
	"arcane_bolt": {"name": "Arcane Bolt", "kind": "skill", "cost": 0, "res": "mana", "target": "enemy", "stat": "matk", "power": 1.0, "qte": "sequence", "fx": "magic",
		"desc": "A bolt of raw magic.", "evolves": ["arcane_missiles", "mana_bolt"]},
	"staff_jab": {"name": "Staff Jab", "kind": "skill", "cost": 2, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "smash",
		"desc": "A quick whack with the staff."},
	"arcane_blast": {"name": "Arcane Blast", "kind": "skill", "cost": 10, "res": "mana", "target": "enemy", "stat": "matk", "power": 1.6, "qte": "sequence", "qte_speed": 1.2, "fx": "magic",
		"desc": "Channel the staff into one big blast."},
	"stab": {"name": "Stab", "kind": "skill", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "slash",
		"desc": "A quick jab.", "evolves": ["flurry", "venom_stab"]},
	"backstab": {"name": "Backstab", "kind": "skill", "cost": 8, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.7, "qte": "timing", "qte_speed": 1.3, "fx": "slash",
		"desc": "Big damage. Tighter timing.", "evolves": ["assassins_edge", "shadowstrike"]},
	"hack": {"name": "Hack", "kind": "skill", "cost": 3, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.1, "qte": "timing", "qte_speed": 0.9, "fx": "smash",
		"desc": "A slow, brutal chop."},
	"whirling_axe": {"name": "Whirling Axe", "kind": "skill", "cost": 9, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.8, "qte": "timing", "fx": "slash",
		"desc": "Spin the axe through everything nearby."},

	"punch": {"name": "Punch", "kind": "skill", "cost": 2, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing", "fx": "smash",
		"desc": "No weapon? Fists it is."},
	"kick": {"name": "Kick", "kind": "skill", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.3, "qte": "timing", "qte_speed": 1.1, "fx": "smash",
		"desc": "A desperate kick."},

	# --- Evolved skills (the boss lets each hero evolve one basic skill into one of two) ---
	"mighty_strike": {"name": "Mighty Strike", "kind": "skill", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.5, "qte": "timing", "fx": "smash",
		"desc": "Strike, evolved: raw power."},
	"rending_strike": {"name": "Rending Strike", "kind": "skill", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.1, "qte": "timing", "fx": "slash",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.25, "min_quality": 1}], "desc": "Strike, evolved: opens wounds."},
	"whirlwind": {"name": "Whirlwind", "kind": "skill", "cost": 9, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.95, "qte": "timing", "fx": "slash",
		"desc": "Cleave, evolved: a spinning storm of steel."},
	"sundering_cleave": {"name": "Sundering Cleave", "kind": "skill", "cost": 8, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.7, "qte": "timing", "fx": "slash",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.2, "min_quality": 1}], "desc": "Cleave, evolved: cracks every guard."},
	"concussive_bash": {"name": "Concussive Bash", "kind": "skill", "cost": 7, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.9, "qte": "timing", "qte_speed": 1.2, "fx": "smash",
		"effects": [{"type": "stun", "turns": 1, "min_quality": 1}], "desc": "Shield Bash, evolved: rings their bell."},
	"bulwark_bash": {"name": "Bulwark Bash", "kind": "skill", "cost": 6, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.9, "qte": "timing", "fx": "smash",
		"self_effects": [{"type": "def_up", "turns": 3, "amount": 0.4}], "desc": "Shield Bash, evolved: bash, then brace."},
	"twin_shot": {"name": "Twin Shot", "kind": "skill", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.65, "hits": 2, "qte": "timing", "fx": "arrow",
		"desc": "Quick Shot, evolved: two arrows at once."},
	"piercing_shot": {"name": "Piercing Shot", "kind": "skill", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.15, "qte": "timing", "fx": "arrow",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.15, "min_quality": 1}], "desc": "Quick Shot, evolved: punches through armor."},
	"arrow_storm": {"name": "Arrow Storm", "kind": "skill", "cost": 10, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.85, "qte": "timing", "fx": "arrow",
		"desc": "Volley, evolved: blot out the sky."},
	"barbed_volley": {"name": "Barbed Volley", "kind": "skill", "cost": 9, "res": "stamina", "target": "all_enemies", "stat": "atk", "power": 0.6, "qte": "timing", "fx": "arrow",
		"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "atk", "min_quality": 1}], "desc": "Volley, evolved: barbed tips."},
	"deadeye": {"name": "Deadeye", "kind": "skill", "cost": 7, "res": "stamina", "target": "enemy", "stat": "atk", "power": 2.4, "qte": "timing", "qte_speed": 1.5, "fx": "arrow",
		"desc": "Aimed Strike, evolved: one perfect blow."},
	"marked_shot": {"name": "Marked Strike", "kind": "skill", "cost": 6, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.8, "qte": "timing", "qte_speed": 1.3, "fx": "arrow",
		"effects": [{"type": "vuln", "turns": 3, "amount": 0.3, "min_quality": 1}], "desc": "Aimed Strike, evolved: marks the prey."},
	"arcane_missiles": {"name": "Arcane Missiles", "kind": "skill", "cost": 0, "res": "mana", "target": "enemy", "stat": "matk", "power": 0.45, "hits": 3, "qte": "sequence", "fx": "magic",
		"desc": "Arcane Bolt, evolved: a volley of seeking bolts."},
	"mana_bolt": {"name": "Mana Bolt", "kind": "skill", "cost": 0, "res": "mana", "target": "enemy", "stat": "matk", "power": 1.15, "mana_gain": 3, "qte": "sequence", "fx": "magic",
		"desc": "Arcane Bolt, evolved: siphons mana."},
	"inferno": {"name": "Inferno", "kind": "skill", "cost": 15, "res": "mana", "target": "all_enemies", "stat": "matk", "power": 1.1, "qte": "sequence", "qte_speed": 1.2, "fx": "fire",
		"desc": "Fireball, evolved: a sea of flame."},
	"searing_blaze": {"name": "Searing Blaze", "kind": "skill", "cost": 13, "res": "mana", "target": "all_enemies", "stat": "matk", "power": 0.8, "qte": "sequence", "fx": "fire",
		"effects": [{"type": "poison", "turns": 3, "amount": 0.35, "scale": "matk", "min_quality": 1}], "desc": "Fireball, evolved: flames that cling."},
	"glacial_spike": {"name": "Glacial Spike", "kind": "skill", "cost": 10, "res": "mana", "target": "enemy", "stat": "matk", "power": 1.7, "qte": "sequence", "fx": "frost",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.25, "min_quality": 1}], "desc": "Frost Lance, evolved: a spear of ice."},
	"frost_nova": {"name": "Frost Nova", "kind": "skill", "cost": 11, "res": "mana", "target": "all_enemies", "stat": "matk", "power": 0.7, "qte": "sequence", "fx": "frost",
		"effects": [{"type": "slow", "turns": 2, "amount": 0.3, "min_quality": 1}], "desc": "Frost Lance, evolved: freezes every foe."},
	"flurry": {"name": "Flurry", "kind": "skill", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.45, "hits": 3, "qte": "timing", "fx": "slash",
		"desc": "Stab, evolved: three lightning jabs."},
	"venom_stab": {"name": "Venom Stab", "kind": "skill", "cost": 4, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.9, "qte": "timing", "fx": "poison",
		"effects": [{"type": "poison", "turns": 2, "amount": 0.3, "scale": "atk", "min_quality": 1}], "desc": "Stab, evolved: always poisoned."},
	"assassins_edge": {"name": "Assassin's Edge", "kind": "skill", "cost": 8, "res": "stamina", "target": "enemy", "stat": "atk", "power": 2.2, "qte": "timing", "qte_speed": 1.4, "fx": "slash",
		"desc": "Backstab, evolved: find the gap."},
	"shadowstrike": {"name": "Shadowstrike", "kind": "skill", "cost": 8, "res": "stamina", "target": "enemy", "stat": "atk", "power": 1.6, "qte": "timing", "qte_speed": 1.2, "fx": "slash",
		"self_effects": [{"type": "evade", "turns": 99}], "desc": "Backstab, evolved: strike and vanish."},
	"toxic_blade": {"name": "Toxic Blade", "kind": "skill", "cost": 6, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.7, "qte": "timing", "fx": "poison",
		"effects": [{"type": "poison", "turns": 4, "amount": 0.8, "scale": "atk", "min_quality": 1}], "desc": "Poison Blade, evolved: deadlier venom."},
	"crippling_blade": {"name": "Crippling Blade", "kind": "skill", "cost": 6, "res": "stamina", "target": "enemy", "stat": "atk", "power": 0.7, "qte": "timing", "fx": "poison",
		"effects": [{"type": "poison", "turns": 3, "amount": 0.5, "scale": "atk", "min_quality": 1},
			{"type": "weak", "turns": 2, "amount": 0.25, "min_quality": 1}], "desc": "Poison Blade, evolved: saps their strength."},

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
		"effects": [{"type": "shield", "turns": 99, "amount": 1.2, "scale": "matk"}], "desc": "A shimmering ward around the party."},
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
	"drain": {"name": "Drain", "kind": "cantrip", "cost": 0, "target": "enemy", "stat": "matk", "power": 1.4, "lifesteal": 0.5, "fx": "magic",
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
# Drop chances after a fight, per hero. Elites always offer a choice of 2 pieces of gear.
const DROPS := {
	"normal": {"item": 0.30, "cantrip": 0.08},
	"elite": {"item": 0.60, "cantrip": 0.20, "gear": 2},
	"boss": {"item": 1.0, "cantrip": 0.0},
}
const BAG_SIZE := 12      # bag slots per hero (gear and items; cantrips live separately)
const SELL_RATIO := 0.5   # merchants buy at half the base price

# ---------------------------------------------------------------- statuses
# {pct} = amount as a percentage, {amt} = amount as a number. stack: re-applying adds up.
# tier: the name gets a tier numeral, one per this much amount (Fortified I/II/III = +20/40/60%).
const STATUSES := {
	"atk_up": {"name": "Empowered", "desc": "ATK and MATK +{pct}%."},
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
	"coated": {"name": "Coated Weapon", "desc": "Melee hits add a stack of {poison}."},
}

# ---------------------------------------------------------------- defenses
# Every enemy attack is a rhythm track: one note per hit, landing on the action's "beats"
# (seconds). Heavy attacks are big, slow notes. Each defense is played on those notes.
# window = [Good, Perfect] timing window in seconds; DEF widens it, attack speed shrinks it.
# first_only: only the first note matters (dodges). arrow: press the arrow shown on that note
# instead of SPACE (dodges; harder against light attacks, easier against heavy ones).
# block: share of each hit negated, by quality [Miss, Good, Perfect] = base + per_def x DEF, at most
# cap (on top of normal resistance). vs: the damage type it is built for (half as effective against
# the other type). mana_cost / stamina_cost: spent to use it. charge: uses one of the hero's Dodges. stamina_on_perfect: Stamina back if every note is Perfect.
# short: a one-line "how", shown in the combat menu's hover box (desc is the full tooltip).
# Everyone has Dodge and Block; each class adds its own (CLASSES.defense).
const DEFENSES := {
	"dodge": {"name": "Dodge", "window": [0.13, 0.06], "first_only": true, "arrow": true, "charge": true,
		"short": "Press the arrow on the first note to dodge that hit.",
		"desc": "Uses a Dodge. Press the arrow on the FIRST note to avoid that hit; later hits land in full. Easier vs heavy attacks, harder vs light ones."},
	"block": {"name": "Block", "window": [0.14, 0.06], "stamina_cost": 2,
		"block": {"base": [0.0, 0.2, 0.4], "per_def": [0.0, 0.03, 0.04], "cap": 0.85},
		"short": "Press SPACE on every note.",
		"desc": "2 Stamina. Press SPACE on every note. Each blocked hit loses 20% + 3%/DEF (Perfect: 40% + 4%/DEF, max 85%). Best vs many small hits."},
	"shield_wall": {"name": "Shield Wall", "window": [0.14, 0.06], "vs": "physical", "stamina_cost": 6,
		"block": {"base": [0.0, 0.3, 0.5], "per_def": [0.0, 0.03, 0.04], "cap": 0.9},
		"short": "Press SPACE on every note. Best vs physical.",
		"desc": "Warrior, 6 Stamina. A stronger block for PHYSICAL hits: 30% + 3%/DEF (Perfect: 50% + 4%/DEF, max 90%). Half as good vs magic."},
	"ward": {"name": "Ward", "window": [0.14, 0.06], "vs": "magic", "mana_cost": 6,
		"block": {"base": [0.0, 0.3, 0.5], "per_def": [0.0, 0.03, 0.04], "cap": 0.9},
		"short": "Press SPACE on every note. Best vs magic.",
		"desc": "Mage, 6 Mana. A stronger block for MAGIC hits: 30% + 3%/DEF (Perfect: 50% + 4%/DEF, max 90%). Half as good vs physical."},
	"parry": {"name": "Parry", "window": [0.09, 0.04], "mult": [1.0, 0.5, 0.0], "stamina_on_perfect": 4,
		"short": "Tight SPACE on every note: Perfect negates, Good halves.",
		"desc": "Rogue. Tight timing on every note: Perfect negates a hit, Good halves it. Free. All Perfect: +4 Stamina."},
	"combat_roll": {"name": "Combat Roll", "window": [0.12, 0.055], "first_only": true, "arrow": true, "charge": true,
		"on_success": {"type": "slow", "turns": 2, "amount": 0.3},
		"short": "Arrow on the first note: dodge it and Slow the attacker.",
		"desc": "Hunter, uses a Dodge. Like Dodge, but a successful roll also Slows the attacker (-30% SPD for 2 turns), pushing it later in the turn order."},
	# Not assigned to any class right now.
	"counter": {"name": "Counter", "window": [0.14, 0.06], "mult": [1.0, 0.75, 0.75], "counter": [0.0, 0.4, 0.7],
		"short": "Take 75% of each hit; timed notes strike back.",
		"desc": "Take 75% of each hit. Every timed note strikes back for 40% of ATK (70% on Perfect)."},
}
const BASE_DEFENSES := ["dodge", "block"]
const DEFENSE_CHOICE_TIME := 30.0  # seconds to choose before bracing (no reduction)
const DODGE_FORCE_WINDOW := {"light": 0.65, "normal": 1.0, "heavy": 1.5}

# ---------------------------------------------------------------- monsters
# Actions: target single | all | self. power per hit, hits (default 1), dtype physical | magic,
# force light | normal | heavy (heavy = big slow notes, easy to dodge; light = hard to dodge),
# beats = when each hit lands in the defense rhythm (seconds), speed scales defense timing.
# effects land on heroes who take damage (or on the monster itself for target self);
# self_effects always apply to the monster. summon: monster id to call in (when there's room).
# Normal monsters pick by weight; bosses loop their pattern. Everyone sees each monster's
# next action (its intent). passives: always-on traits. flying: hovers above the floor in combat.
const MONSTERS := {
	"slime": {"name": "Slime", "stats": {"hp": 28, "atk": 6, "matk": 5, "pres": 1, "mres": 2, "spd": 3}, "gold": [4, 8],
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
	"cave_bat": {"name": "Cave Bat", "flying": true, "stats": {"hp": 18, "atk": 5, "matk": 2, "pres": 0, "mres": 1, "spd": 9}, "gold": [3, 6],
		"actions": [
			{"id": "bite_flurry", "name": "Bite Flurry", "target": "single", "power": 0.45, "hits": 3, "force": "light", "beats": [0.8, 1.05, 1.3], "speed": 1.1, "weight": 6, "fx": "slash"},
			{"id": "frenzy", "name": "Frenzy", "target": "single", "power": 0.35, "hits": 4, "force": "light", "beats": [0.7, 0.85, 1.1, 1.25], "speed": 1.2, "weight": 3, "fx": "slash"},
			{"id": "bite", "name": "Bite", "target": "single", "power": 1.0, "force": "light", "beats": [0.8], "speed": 1.2, "weight": 1, "fx": "slash"},
			{"id": "flutter", "name": "Flutter", "target": "self", "weight": 3, "fx": "smoke",
				"effects": [{"type": "evade", "turns": 99}]},
			{"id": "screech", "name": "Screech", "target": "all", "weight": 1, "fx": "debuff",
				"effects": [{"type": "weak", "turns": 2, "amount": 0.25}]},
		]},
	"goblin": {"name": "Goblin", "stats": {"hp": 32, "atk": 8, "matk": 2, "pres": 2, "mres": 1, "spd": 6}, "gold": [6, 12],
		"actions": [
			{"id": "shank", "name": "Shank", "target": "single", "power": 1.0, "beats": [0.9], "speed": 1.1, "weight": 3, "fx": "slash"},
			{"id": "dirty_trick", "name": "Dirty Trick", "target": "single", "power": 0.5, "force": "light", "beats": [0.7], "speed": 1.2, "weight": 2, "fx": "poison",
				"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "atk"}]},
			{"id": "war_paint", "name": "War Paint", "target": "self", "weight": 1, "fx": "buff",
				"effects": [{"type": "atk_up", "turns": 3, "amount": 0.3}]},
			{"id": "call_bats", "name": "Whistle for Bats", "target": "self", "summon": "cave_bat", "weight": 1, "fx": "summon"},
		]},
	# Every turn: a heavy attack AND more Rage. End the fight fast.
	"goblin_brute": {"name": "Goblin Brute", "elite": true, "stats": {"hp": 95, "atk": 10, "matk": 2, "pres": 4, "mres": 2, "spd": 4}, "gold": [25, 40],
		"actions": [
			{"id": "club", "name": "Club Smash", "target": "single", "power": 1.4, "force": "heavy", "beats": [1.6], "speed": 0.9, "weight": 3, "fx": "smash",
				"self_effects": [{"type": "rage", "turns": 99, "amount": 0.15}]},
			{"id": "ground_pound", "name": "Ground Pound", "target": "all", "power": 0.7, "force": "heavy", "beats": [1.3], "weight": 2, "fx": "smash",
				"self_effects": [{"type": "rage", "turns": 99, "amount": 0.15}]},
			{"id": "skull_crack", "name": "Skull Crack", "target": "single", "power": 1.2, "force": "heavy", "beats": [1.5], "speed": 0.95, "weight": 2, "fx": "smash",
				"effects": [{"type": "vuln", "turns": 2, "amount": 0.2}], "self_effects": [{"type": "rage", "turns": 99, "amount": 0.15}]},
		]},
	"mire_king": {"name": "Mire King", "boss": true, "stats": {"hp": 110, "atk": 8, "matk": 7, "pres": 4, "mres": 4, "spd": 5}, "gold": [60, 80],
		"pattern": ["tongue_lash", "spore_cloud", "call_brood", "swell", "belly_flop"],
		"actions": [
			{"id": "tongue_lash", "name": "Tongue Lash", "target": "single", "power": 0.7, "hits": 2, "force": "light", "beats": [0.8, 1.0], "speed": 1.3, "fx": "slash"},
			{"id": "spore_cloud", "name": "Spore Cloud", "target": "all", "power": 0.5, "dtype": "magic", "beats": [1.0], "fx": "poison",
				"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "matk"}]},
			{"id": "call_brood", "name": "Call the Brood", "target": "self", "summon": "slime", "fx": "summon"},
			{"id": "swell", "name": "Swell", "target": "self", "fx": "buff",
				"telegraph": "The Mire King swells up... a Belly Flop is coming!",
				"effects": [{"type": "shield", "turns": 99, "amount": 1.2, "scale": "atk"}]},
			{"id": "belly_flop", "name": "Belly Flop", "target": "all", "power": 1.4, "force": "heavy", "beats": [1.8], "speed": 0.9, "fx": "smash"},
		]},
}
const MAX_ENEMIES := 4
const ENEMY_DAMAGE_MULT := 2.0  # every monster hit and monster poison deals this much more
const MAX_SUMMONS := 3  # per fight; summoned monsters never summon themselves

# Weapons: type (gives two skills), dmg (weapon damage), speed (how much POW adds to ATK).
# look: weapon sprite, or armor colors (see Art.hero_sprite). Trinkets aren't drawn.
const EQUIPMENT := {
	"iron_sword": {"name": "Iron Sword", "slot": "weapon", "type": "sword", "dmg": 4, "speed": "medium", "stats": {}, "look": "w_iron_sword"},
	"rusty_sword": {"name": "Rusty Sword", "slot": "weapon", "type": "sword", "dmg": 5, "speed": "medium", "stats": {"spd": -1}, "look": "w_rusty_sword"},
	"war_axe": {"name": "War Axe", "slot": "weapon", "type": "axe", "dmg": 6, "speed": "heavy", "stats": {"spd": -1}, "look": "w_war_axe"},
	"short_bow": {"name": "Short Bow", "slot": "weapon", "type": "bow", "dmg": 3, "speed": "medium", "stats": {}, "look": "w_short_bow"},
	"hunting_bow": {"name": "Hunting Bow", "slot": "weapon", "type": "bow", "dmg": 4, "speed": "medium", "stats": {"spd": 1, "dex": 1}, "look": "w_hunting_bow"},
	"apprentice_staff": {"name": "Apprentice Staff", "slot": "weapon", "type": "staff", "dmg": 2, "speed": "heavy", "stats": {"matk": 1}, "look": "w_apprentice_staff"},
	"oak_staff": {"name": "Oak Staff", "slot": "weapon", "type": "staff", "dmg": 3, "speed": "heavy", "stats": {"matk": 4}, "look": "w_oak_staff"},
	"dagger": {"name": "Dagger", "slot": "weapon", "type": "dagger", "dmg": 4, "speed": "light", "stats": {}, "look": "w_dagger"},
	"bone_knife": {"name": "Bone Knife", "slot": "weapon", "type": "dagger", "dmg": 5, "speed": "light", "stats": {"spd": 1, "dex": 1}, "look": "w_bone_knife"},
	"leather_vest": {"name": "Leather Vest", "slot": "armor", "stats": {"pres": 2, "hp": 5}, "look": {"light": "n", "dark": "N"}},
	"chainmail": {"name": "Chainmail", "slot": "armor", "stats": {"pres": 4, "spd": -1}, "look": {"light": "g", "dark": "G"}},
	"mage_robe": {"name": "Mage Robe", "slot": "armor", "stats": {"mres": 3, "matk": 1}, "look": {"light": "b", "dark": "B"}},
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
	"shop": {"name": "Shop", "desc": "Spend gold on gear, items, cantrips and cleansing.", "icon": "icon_shop"},
	"rest": {"name": "Rest Site", "desc": "Heal up, cleanse a curse or train a skill.", "icon": "icon_rest"},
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
	"withered": {"name": "Withered", "desc": "ATK and MATK -20%.", "stat_mult": {"atk": 0.8, "matk": 0.8}},
	"brittle": {"name": "Brittle", "desc": "PRES and MRES -2.", "stats": {"pres": -2, "mres": -2}},
	"clumsy": {"name": "Clumsy", "desc": "DEF -3: tighter defense timing.", "stats": {"def": -3}},
	"drained": {"name": "Drained", "desc": "Start every fight with half your {mana}.", "start_mana": 0.5},
	"jinxed": {"name": "Jinxed", "desc": "Your QTEs run 25% faster.", "qte_speed": 1.25},
}
const BOONS := {
	"vigor": {"name": "Vigor", "desc": "Max HP +12.", "stats": {"hp": 12}},
	"might": {"name": "Might", "desc": "ATK +3.", "stats": {"atk": 3}, "req": {"stat": "atk", "min": 8}},
	"arcana": {"name": "Arcana", "desc": "MATK +4.", "stats": {"matk": 4}, "req": {"stat": "matk", "min": 7}},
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
# Base gold prices (shops vary them by +-10%).
const PRICES := {
	"health_potion": 14, "throwing_knife": 12, "bomb": 18, "elixir": 24, "smelling_salts": 14,
	"pocket_sand": 32, "rally": 38, "focus": 32, "war_cry": 40, "second_wind": 36, "bandage": 30,
	"mend": 40, "smoke_bomb": 36, "hunters_mark": 34, "barrier": 40, "fireworks": 36, "quickstep": 38,
	"assassinate": 45, "drain": 45,
	"iron_sword": 30, "rusty_sword": 40, "war_axe": 52, "short_bow": 30, "hunting_bow": 44, "apprentice_staff": 30,
	"oak_staff": 46, "dagger": 30, "bone_knife": 42, "leather_vest": 40, "chainmail": 52, "mage_robe": 44,
	"lucky_charm": 38, "mana_amulet": 40, "giants_belt": 50, "focus_ring": 40, "warding_charm": 40,
}
const SHOP_STOCK := {"equipment": 1, "item": 2, "cantrip": 1}  # plus the Cleanse Curse service
const SHOP_CLEANSE_PRICE := 35
const SHOP_INTROS := [
	{"name": "Wandering Merchant", "art": "merchant",
		"desc": "A hooded merchant has spread a blanket of wares across the tunnel floor. \"Gold only. Each piece sold once.\""},
	{"name": "Goblin Bazaar", "art": "goblin",
		"desc": "A surprisingly honest goblin runs a stall out of an old minecart. \"Cheap! Mostly not stolen!\""},
]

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
		"curse_on_miss": "jinxed", "disarm": {"stat": "matk", "min": 9, "verb": "Unravel the runes"},
		"desc": "Glowing runes flare under your feet. Miss the counter-rune and be jinxed."},
}
const TRAP_PERFECT_GOLD := 8  # a Perfect (or a disarm) also turns up some loot

# One hero must bear the curse (%s = their name). Their player picks one of two curses or
# tries to resist: a hard QTE where only a Perfect avoids the curse, and resisting forfeits the gift.
const CURSE_EVENTS := [
	{"name": "Witch's Hut", "art": "witch", "gift_gold": 30,
		"desc": "A crooked witch blocks the path. \"Every traveler pays my toll,\" she cackles, pointing a bony finger at %s. She'll pay 30 gold for the privilege."},
	{"name": "Whispering Idol", "art": "idol", "gift_item": "elixir",
		"desc": "A jade idol whispers your names. Its gaze settles on %s. Accept its mark and it gives up the elixir in its hands."},
	{"name": "Hex Fog", "art": "hex_fog", "gift_gold": 20,
		"desc": "A violet fog rolls through the cave and coils around %s. Coins glitter where it passed."},
]
const CURSE_CHOICES := 2
const CURSE_RESIST := {"qte": "sequence", "speed": 1.3}

const BOON_EVENTS := [
	{"name": "Fairy Ring", "art": "fairy",
		"desc": "Glowing mushrooms circle a mossy glade. Tiny voices offer each of you a gift."},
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
const STAT_CHECK_QTE := {"atk": "mash", "dex": "direction", "spd": "direction", "matk": "sequence",
	"pres": "mash", "mres": "sequence", "def": "timing"}
# What happens when a hero fails the QTE for a boon with a requirement: the blessing fizzles and one
# of these strikes instead. hurt: fraction of max HP (never below 1). gold: gold lost. curse: a
# random curse. steal: a random consumable from the bag. %s = the hero's name.
const BOON_MISHAPS := [
	{"text": "The blessing curdles. A bolt of light smites %s!", "hurt": 0.15},
	{"text": "A loose rock drops from above and bonks %s on the head!", "hurt": 0.10},
	{"text": "The magic sours into a curse on %s!", "curse": true},
	{"text": "Giggling sprites empty %s's purse and flee!", "gold": 15},
	{"text": "A magpie swoops down and makes off with something from %s's bag!", "steal": true},
	{"text": "The glade erupts in stinging spores. %s staggers out coughing!", "hurt": 0.08, "gold": 5},
]

# Old runes in riddles: each player rolls to read them, with their best MATK hero. Roll =
# randf() + RUNE_ROLL_STEP x (MATK - the riddle's min). Below RUNE_PARTIAL: nothing readable;
# below RUNE_FULL: some words readable; otherwise all of it.
const RUNE_ROLL_STEP := 0.1
const RUNE_PARTIAL := 0.35
const RUNE_FULL := 0.75

# Multiple-choice riddles and logic puzzles. answer = index into options (shuffled when shown).
# Text inside [[...]] is written in old runes: each player rolls to read them with their best
# hero's req stat (MATK) against req.min (see RUNE_ROLL_STEP): none, some or all of the words.
const PUZZLES := [
	{"kind": "riddle", "q": "The more you take, the more you leave behind. What am I?",
		"options": ["Footsteps", "Gold", "Time", "Memories"], "answer": 0},
	{"kind": "riddle", "q": "I have a mouth but [[never eat, a bed but never sleep]]. What am I?",
		"req": {"stat": "matk", "min": 6}, "options": ["A river", "A cave", "A dragon", "A coffin"], "answer": 0},
	{"kind": "riddle", "q": "Light as a feather, [[yet the strongest warrior can't hold me for long]]. What am I?",
		"req": {"stat": "matk", "min": 7}, "options": ["Breath", "A shadow", "Smoke", "A secret"], "answer": 0},
	{"kind": "riddle", "q": "What can you catch but never throw?",
		"options": ["A cold", "A ball", "A fish", "A thief"], "answer": 0},
	{"kind": "riddle", "q": "I have cities but no houses, [[forests but no trees, rivers but no water]]. What am I?",
		"req": {"stat": "matk", "min": 8}, "options": ["A map", "A dream", "A painting", "A ruin"], "answer": 0},
	{"kind": "logic", "q": "The runes read [[2, 6, 12, 20, 30]] ... Which rune comes next?",
		"req": {"stat": "matk", "min": 8}, "options": ["42", "40", "36", "48"], "answer": 0},
	{"kind": "logic", "q": "Three chests. Gold: \"Not here.\" Silver: \"It's in the gold chest.\" Bronze: \"Not in me.\" Only one sign is true. Where is the treasure?",
		"options": ["Bronze chest", "Gold chest", "Silver chest", "None of them"], "answer": 0},
	{"kind": "logic", "q": "A guard who always lies or always tells the truth says: [[\"I am a liar, or the left door is safe.\"]] Which door is safe?",
		"req": {"stat": "matk", "min": 6}, "options": ["The left door", "The right door", "Neither door", "Can't tell"], "answer": 0},
	{"kind": "logic", "q": "A goblin, a slime and a bat stand in a line. The goblin is not first. The bat stands right behind the slime. Who is last?",
		"options": ["The goblin", "The slime", "The bat", "Can't tell"], "answer": 0},
	{"kind": "logic", "q": "3 skulls weigh as much as 2 gems. [[1 gem weighs as much as 3 coins.]] How many coins balance 6 skulls?",
		"req": {"stat": "matk", "min": 7}, "options": ["12", "9", "18", "8"], "answer": 0},
]
const PUZZLE_INTROS := {
	"riddle": {"name": "The Stone Sphinx", "art": "sphinx",
		"desc": "A stone face carved into the wall opens its eyes. \"Answer, and be rewarded. Fail, and suffer.\""},
	"logic": {"name": "Rune Lock", "art": "rune_door",
		"desc": "A vault door is covered in runes. A plaque reads: \"Solve me and the vault is yours. Guess wrong and feel my sting.\""},
}
const PUZZLE_REWARD_GOLD := 25  # plus a random item, for each of the answering player's heroes
const PUZZLE_PENALTY_HP := 0.12

const REST_HEAL := 0.35


func ability(id: String) -> Dictionary:
	return ABILITIES.get(id, {})


## Which pool an ability's cost comes from, by its fantasy: "stamina" (physical) or "mana" (magical).
func cost_res(a: Dictionary) -> String:
	return a.get("res", "mana")


## An ability's cost as text with its pool's bauble, e.g. "6 {sta}" ("" when free).
func cost_text(a: Dictionary) -> String:
	if a.get("cost", 0) <= 0:
		return ""
	return "%d %s" % [a.cost, "{sta}" if cost_res(a) == "stamina" else "{mana}"]


## A status's display name, with its tier for tiered statuses (e.g. "Fortified II").
func status_name(type: String, amount := 0.0) -> String:
	var s: Dictionary = STATUSES.get(type, {})
	var label: String = s.get("name", type)
	if s.has("tier"):
		label += " " + ["I", "II", "III", "IV", "V"][clampi(int(round(amount / s.tier)) - 1, 0, 4)]
	return label


func class_def(id: String) -> Dictionary:
	return CLASSES.get(id, {})


func door(kind: String) -> Dictionary:
	return DOORS.get(kind, DOORS.unknown)


## A boon or curse definition.
func modifier(id: String) -> Dictionary:
	return BOONS.get(id, CURSES.get(id, {}))


func price(id: String) -> int:
	return PRICES.get(id, 30)


## What a merchant pays for an item or piece of gear.
func sell_price(id: String) -> int:
	return maxi(1, int(price(id) * SELL_RATIO))


func is_gear(id: String) -> bool:
	return EQUIPMENT.has(id)


## The defenses a class can use: Dodge and Block for everyone, then the class's own.
func defenses_for(cls: String) -> Array:
	var out: Array = BASE_DEFENSES.duplicate()
	var own: String = CLASSES.get(cls, {}).get("defense", "")
	if own != "":
		out.append(own)
	return out


## One-line description of a piece of gear, e.g. "Sword - 4 damage, medium (85% of strength). SPD -1".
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
		var sk: Array = WEAPON_TYPES[e.type].skills.map(func(a): return ABILITIES[a].name)
		parts.append("Skills: " + ", ".join(sk))
	return ". ".join(parts)


## A stat's name in text: Mana and stamina as {mana} / {sta} (baubles on screen, words in tooltips).
func stat_label(k: String) -> String:
	return {"mana": "{mana}", "stamina": "{sta}"}.get(k, STAT_NAMES[k])


func req_text(req: Dictionary) -> String:
	return "%s %d" % [STAT_NAMES[req.stat], req.min]


func monster_action(monster_id: String, action_id: String) -> Dictionary:
	for a in MONSTERS[monster_id].actions:
		if a.id == action_id:
			return a
	return MONSTERS[monster_id].actions[0]
