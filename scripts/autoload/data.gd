extends Node
## Static game definitions: classes, abilities, items, monsters, equipment, encounters.
## Everything is plain Dictionaries so it can be sent over the network as-is.

const MAX_PARTY := 4

# QTE quality: 0 = Miss, 1 = Good, 2 = Perfect
const QUALITY_NAMES := ["Miss", "Good", "Perfect"]
const OFFENSE_MULT := [0.5, 1.0, 1.5]
const MEDITATE_SP := [0.15, 0.30, 0.45]  # fraction of max SP restored

const CLASSES := {
	"warrior": {
		"name": "Warrior",
		"desc": "Sturdy front-liner. High HP and defense.",
		"stats": {"hp": 60, "sp": 20, "atk": 9, "mag": 2, "def": 6, "spd": 4},
		"skills": ["strike", "cleave", "shield_bash"],
		"cantrips": ["war_cry", "second_wind"],
		"items": ["health_potion", "health_potion"],
	},
	"hunter": {
		"name": "Hunter",
		"desc": "Precise marksman. Marks foes for the party.",
		"stats": {"hp": 45, "sp": 25, "atk": 8, "mag": 3, "def": 4, "spd": 7},
		"skills": ["quick_shot", "volley", "aimed_shot"],
		"cantrips": ["hunters_mark", "bandage"],
		"items": ["health_potion", "throwing_knife"],
	},
	"mage": {
		"name": "Mage",
		"desc": "Fragile spellcaster. Huge SP pool and area damage.",
		"stats": {"hp": 35, "sp": 40, "atk": 3, "mag": 11, "def": 2, "spd": 5},
		"skills": ["arcane_bolt", "fireball", "frost_lance"],
		"cantrips": ["barrier", "mend"],
		"items": ["health_potion", "bomb"],
	},
	"rogue": {
		"name": "Rogue",
		"desc": "Fast and deadly. Poisons and evades.",
		"stats": {"hp": 40, "sp": 30, "atk": 8, "mag": 3, "def": 3, "spd": 9},
		"skills": ["stab", "backstab", "poison_blade"],
		"cantrips": ["smoke_bomb", "assassinate"],
		"items": ["health_potion", "bomb"],
	},
}
const CLASS_ORDER := ["warrior", "hunter", "mage", "rogue"]

# kind: skill | cantrip | item
# target: enemy | all_enemies | ally | all_allies | self
# stat/power: damage = stat * power. flat: fixed damage. heal: fraction of target max HP.
# effects: applied to targets (min_quality = QTE quality needed for it to land).
# qte: timing | sequence | mash | direction ; qte_speed scales difficulty.
const ABILITIES := {
	# --- Warrior ---
	"strike": {"name": "Strike", "kind": "skill", "cost": 0, "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing",
		"desc": "A solid sword blow."},
	"cleave": {"name": "Cleave", "kind": "skill", "cost": 6, "target": "all_enemies", "stat": "atk", "power": 0.7, "qte": "timing",
		"desc": "Sweep through every enemy."},
	"shield_bash": {"name": "Shield Bash", "kind": "skill", "cost": 5, "target": "enemy", "stat": "atk", "power": 0.8, "qte": "timing", "qte_speed": 1.2,
		"effects": [{"type": "stun", "turns": 1, "min_quality": 2}], "desc": "Stuns on a Perfect."},
	"war_cry": {"name": "War Cry", "kind": "cantrip", "cost": 0, "target": "all_allies", "qte": "mash",
		"effects": [{"type": "atk_up", "turns": 3, "amount": 0.3}], "desc": "Party ATK +30% for 3 turns."},
	"second_wind": {"name": "Second Wind", "kind": "cantrip", "cost": 0, "target": "self", "heal": 0.35, "qte": "mash",
		"desc": "Recover 35% HP."},
	# --- Hunter ---
	"quick_shot": {"name": "Quick Shot", "kind": "skill", "cost": 0, "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing",
		"desc": "A fast arrow."},
	"volley": {"name": "Volley", "kind": "skill", "cost": 7, "target": "all_enemies", "stat": "atk", "power": 0.65, "qte": "timing",
		"desc": "Rain arrows on all enemies."},
	"aimed_shot": {"name": "Aimed Shot", "kind": "skill", "cost": 6, "target": "enemy", "stat": "atk", "power": 1.8, "qte": "timing", "qte_speed": 1.4,
		"desc": "Heavy shot. Tighter timing."},
	"hunters_mark": {"name": "Hunter's Mark", "kind": "cantrip", "cost": 0, "target": "enemy", "qte": "direction",
		"effects": [{"type": "vuln", "turns": 3, "amount": 0.3, "min_quality": 1}], "desc": "Target takes +30% damage for 3 turns."},
	"bandage": {"name": "Bandage", "kind": "cantrip", "cost": 0, "target": "ally", "heal": 0.3, "qte": "timing",
		"desc": "Heal an ally for 30% HP."},
	# --- Mage ---
	"arcane_bolt": {"name": "Arcane Bolt", "kind": "skill", "cost": 0, "target": "enemy", "stat": "mag", "power": 1.0, "qte": "sequence",
		"desc": "A bolt of raw magic."},
	"fireball": {"name": "Fireball", "kind": "skill", "cost": 10, "target": "all_enemies", "stat": "mag", "power": 0.85, "qte": "sequence", "qte_speed": 1.2,
		"desc": "Burn all enemies."},
	"frost_lance": {"name": "Frost Lance", "kind": "skill", "cost": 7, "target": "enemy", "stat": "mag", "power": 1.3, "qte": "sequence",
		"effects": [{"type": "vuln", "turns": 2, "amount": 0.2, "min_quality": 1}], "desc": "Pierce and chill (+20% damage taken)."},
	"barrier": {"name": "Barrier", "kind": "cantrip", "cost": 0, "target": "all_allies", "qte": "sequence",
		"effects": [{"type": "shield", "turns": 99, "amount": 1.2, "scale": "mag"}], "desc": "Shield the party (absorbs MAG x1.2)."},
	"mend": {"name": "Mend", "kind": "cantrip", "cost": 0, "target": "all_allies", "heal": 0.2, "qte": "sequence",
		"desc": "Heal the party for 20% HP."},
	# --- Rogue ---
	"stab": {"name": "Stab", "kind": "skill", "cost": 0, "target": "enemy", "stat": "atk", "power": 1.0, "qte": "timing",
		"desc": "A quick jab."},
	"backstab": {"name": "Backstab", "kind": "skill", "cost": 6, "target": "enemy", "stat": "atk", "power": 1.7, "qte": "timing", "qte_speed": 1.3,
		"desc": "Big damage. Tighter timing."},
	"poison_blade": {"name": "Poison Blade", "kind": "skill", "cost": 5, "target": "enemy", "stat": "atk", "power": 0.6, "qte": "timing",
		"effects": [{"type": "poison", "turns": 3, "amount": 0.5, "scale": "atk", "min_quality": 1}], "desc": "Poisons for 3 turns."},
	"smoke_bomb": {"name": "Smoke Bomb", "kind": "cantrip", "cost": 0, "target": "self", "qte": "direction",
		"effects": [{"type": "evade", "turns": 3}], "desc": "Automatically evade the next attack."},
	"assassinate": {"name": "Assassinate", "kind": "cantrip", "cost": 0, "target": "enemy", "stat": "atk", "power": 2.6, "qte": "sequence",
		"desc": "A devastating finishing blow."},
	# --- Reward-only cantrips (any class) ---
	"pocket_sand": {"name": "Pocket Sand", "kind": "cantrip", "cost": 0, "target": "enemy", "qte": "direction",
		"effects": [{"type": "stun", "turns": 1, "min_quality": 1}], "desc": "Stun an enemy for a turn."},
	"rally": {"name": "Rally", "kind": "cantrip", "cost": 0, "target": "all_allies", "heal": 0.12, "qte": "mash",
		"effects": [{"type": "def_up", "turns": 3, "amount": 0.3}], "desc": "Small party heal and DEF +30%."},
	"focus": {"name": "Focus", "kind": "cantrip", "cost": 0, "target": "self", "sp_restore": 0.6, "qte": "timing",
		"desc": "Restore 60% SP."},
	# --- Items (one-time use, cost SP) ---
	"health_potion": {"name": "Health Potion", "kind": "item", "cost": 2, "target": "ally", "heal": 0.4, "qte": "timing",
		"desc": "Heal an ally for 40% HP."},
	"throwing_knife": {"name": "Throwing Knife", "kind": "item", "cost": 1, "target": "enemy", "flat": 12, "qte": "timing",
		"desc": "Deal 12 damage."},
	"bomb": {"name": "Bomb", "kind": "item", "cost": 3, "target": "all_enemies", "flat": 10, "qte": "timing",
		"desc": "Deal 10 damage to all enemies."},
	"elixir": {"name": "Elixir", "kind": "item", "cost": 4, "target": "all_allies", "heal": 0.25, "qte": "timing",
		"desc": "Heal the party for 25% HP."},
	"smelling_salts": {"name": "Smelling Salts", "kind": "item", "cost": 2, "target": "self", "sp_restore": 0.5, "qte": "timing",
		"desc": "Restore 50% SP."},
}

const REWARD_CANTRIPS := ["pocket_sand", "rally", "focus", "war_cry", "second_wind", "bandage", "mend", "smoke_bomb", "hunters_mark", "barrier"]
const REWARD_ITEMS := ["health_potion", "throwing_knife", "bomb", "elixir", "smelling_salts"]

# Defensive reactions. mult = damage taken per QTE quality [Miss, Good, Perfect].
const DEFENSES := {
	"dodge": {"name": "Dodge", "qte": "direction", "mult": [1.5, 0.0, 0.0],
		"desc": "All or nothing. Fail and take 150%."},
	"parry": {"name": "Parry", "qte": "timing", "qte_speed": 1.5, "mult": [1.25, 0.5, 0.0], "sp_on_perfect": 5,
		"desc": "Tight timing. Perfect negates and restores SP."},
	"block": {"name": "Block", "qte": "mash", "mult": [0.7, 0.5, 0.3],
		"desc": "Safe. Always reduces damage."},
	"counter": {"name": "Counter", "qte": "sequence", "mult": [1.5, 0.75, 0.5], "counter": [0.0, 0.6, 1.2],
		"desc": "Take a hit, strike back. Fail and take 150%."},
}
const DEFENSE_ORDER := ["dodge", "parry", "block", "counter"]
const DEFENSE_CHOICE_TIME := 8.0  # seconds to choose before bracing (no reduction)

# Monster actions. target: single | all | self. speed scales defensive QTE difficulty.
const MONSTERS := {
	"slime": {"name": "Slime", "stats": {"hp": 28, "atk": 6, "mag": 2, "def": 1, "spd": 3}, "gold": [4, 8],
		"actions": [
			{"id": "ooze_slam", "name": "Ooze Slam", "target": "single", "power": 1.0, "speed": 1.0, "weight": 3},
			{"id": "acid_spit", "name": "Acid Spit", "target": "single", "power": 0.7, "speed": 1.2, "weight": 1,
				"effects": [{"type": "vuln", "turns": 2, "amount": 0.2}]},
		]},
	"cave_bat": {"name": "Cave Bat", "stats": {"hp": 18, "atk": 5, "mag": 2, "def": 0, "spd": 9}, "gold": [3, 6],
		"actions": [
			{"id": "bite", "name": "Bite", "target": "single", "power": 1.0, "speed": 1.3, "weight": 3},
			{"id": "screech", "name": "Screech", "target": "all", "power": 0.5, "speed": 1.0, "weight": 1},
		]},
	"goblin": {"name": "Goblin", "stats": {"hp": 32, "atk": 8, "mag": 2, "def": 2, "spd": 6}, "gold": [6, 12],
		"actions": [
			{"id": "shank", "name": "Shank", "target": "single", "power": 1.0, "speed": 1.1, "weight": 3},
			{"id": "dirty_trick", "name": "Dirty Trick", "target": "single", "power": 0.6, "speed": 1.2, "weight": 1,
				"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "atk"}]},
		]},
	"goblin_brute": {"name": "Goblin Brute", "elite": true, "stats": {"hp": 95, "atk": 11, "mag": 2, "def": 4, "spd": 4}, "gold": [25, 40],
		"actions": [
			{"id": "club", "name": "Club Smash", "target": "single", "power": 1.4, "speed": 0.9, "weight": 3},
			{"id": "ground_pound", "name": "Ground Pound", "target": "all", "power": 0.8, "speed": 1.1, "weight": 2},
			{"id": "enrage", "name": "Enrage", "target": "self", "weight": 1,
				"effects": [{"type": "atk_up", "turns": 3, "amount": 0.4}]},
		]},
}

const EQUIPMENT := {
	"rusty_sword": {"name": "Rusty Sword", "slot": "weapon", "stats": {"atk": 2}, "desc": "ATK +2"},
	"oak_staff": {"name": "Oak Staff", "slot": "weapon", "stats": {"mag": 3}, "desc": "MAG +3"},
	"hunting_bow": {"name": "Hunting Bow", "slot": "weapon", "stats": {"atk": 2, "spd": 1}, "desc": "ATK +2, SPD +1"},
	"leather_vest": {"name": "Leather Vest", "slot": "armor", "stats": {"def": 2, "hp": 5}, "desc": "DEF +2, HP +5"},
	"chainmail": {"name": "Chainmail", "slot": "armor", "stats": {"def": 4, "spd": -1}, "desc": "DEF +4, SPD -1"},
	"lucky_charm": {"name": "Lucky Charm", "slot": "trinket", "stats": {"spd": 2}, "desc": "SPD +2"},
	"sp_amulet": {"name": "Spirit Amulet", "slot": "trinket", "stats": {"sp": 8}, "desc": "SP +8"},
	"giants_belt": {"name": "Giant's Belt", "slot": "trinket", "stats": {"hp": 15}, "desc": "HP +15"},
}

# Floor 1 only for the combat vertical slice. Each entry is a list of monster ids.
const FLOOR_ENCOUNTERS := {
	1: {
		"normal": [["slime", "slime"], ["goblin", "cave_bat"], ["cave_bat", "cave_bat", "slime"]],
		"elite": [["goblin_brute"]],
	},
}
# Order of fights in the vertical slice (map/events come in the next milestone).
const SLICE_SEQUENCE := ["normal", "normal", "elite"]


func ability(id: String) -> Dictionary:
	return ABILITIES.get(id, {})


func class_def(id: String) -> Dictionary:
	return CLASSES.get(id, {})
