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
	# Bosses follow a fixed pattern (looped) instead of weights, and always show their next move.
	"mire_king": {"name": "Mire King", "boss": true, "stats": {"hp": 110, "atk": 8, "mag": 4, "def": 4, "spd": 5}, "gold": [60, 80],
		"pattern": ["tongue_lash", "spore_cloud", "swell", "belly_flop"],
		"actions": [
			{"id": "tongue_lash", "name": "Tongue Lash", "target": "single", "power": 1.3, "speed": 1.3},
			{"id": "spore_cloud", "name": "Spore Cloud", "target": "all", "power": 0.5, "speed": 1.0,
				"effects": [{"type": "poison", "turns": 3, "amount": 0.3, "scale": "atk"}]},
			{"id": "swell", "name": "Swell", "target": "self", "telegraph": "The Mire King swells up... a Belly Flop is coming!",
				"effects": [{"type": "shield", "turns": 99, "amount": 1.2, "scale": "atk"}]},
			{"id": "belly_flop", "name": "Belly Flop", "target": "all", "power": 1.4, "speed": 0.9},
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

# Each entry is a list of monster ids. The map node picks the kind (normal/elite/boss).
const FLOOR_ENCOUNTERS := {
	1: {
		"normal": [["slime", "slime"], ["goblin", "cave_bat"], ["cave_bat", "cave_bat", "slime"]],
		"elite": [["goblin_brute"]],
		"boss": [["mire_king"]],
	},
}
const FLOOR_NAMES := {1: "The Mossy Depths"}
const LAST_FLOOR := 1  # floors 2-4 come in a later milestone

# ---------------------------------------------------------------- floor map
# A floor is MAP_ROWS rows of rooms joined by branching paths, then the boss.
const MAP_ROWS := 7
const MAP_COLS := 6
const MAP_PATHS := 6
const NODE_TYPES := {
	"combat": {"name": "Monsters", "desc": "Fight a group of monsters.", "scene": "res://scenes/combat.tscn"},
	"elite": {"name": "Elite", "desc": "A dangerous foe. Better rewards.", "scene": "res://scenes/combat.tscn"},
	"shop": {"name": "Shop", "desc": "Spend gold on gear, items, cantrips and cleansing.", "scene": "res://scenes/events/shop.tscn"},
	"trap": {"name": "Trap", "desc": "React fast or get hurt.", "scene": "res://scenes/events/trap.tscn"},
	"curse": {"name": "Curse", "desc": "Something wicked waits. One hero will be cursed.", "scene": "res://scenes/events/curse.tscn"},
	"boon": {"name": "Boon", "desc": "Each hero picks a blessing that lasts the whole run.", "scene": "res://scenes/events/boon.tscn"},
	"puzzle": {"name": "Riddle", "desc": "Answer right for a reward. Answer wrong and get hurt.", "scene": "res://scenes/events/puzzle.tscn"},
	"rest": {"name": "Rest Site", "desc": "Heal up or cleanse a curse.", "scene": "res://scenes/events/rest.tscn"},
	"boss": {"name": "Boss", "desc": "The guardian of this floor.", "scene": "res://scenes/combat.tscn"},
}
const NODE_ORDER := ["combat", "elite", "shop", "trap", "curse", "boon", "puzzle", "rest", "boss"]
# Room weights for rows 1..MAP_ROWS-2 (row 0 is always combat, the last row is always rest).
const MAP_WEIGHTS := {"combat": 38, "elite": 10, "shop": 9, "trap": 10, "curse": 7, "boon": 8, "puzzle": 10, "rest": 6}
const MAP_MIN_ROW := {"elite": 2, "shop": 2, "rest": 2, "curse": 2}
const MAP_MAX_ROW := {"rest": 4}
# Every floor has at least one of each of these.
const MAP_GUARANTEED := ["elite", "shop", "trap", "curse", "boon", "puzzle"]

# ---------------------------------------------------------------- lasting modifiers
# stats: flat bonus. stat_mult: multiplier. qte_speed: QTE speed multiplier (higher = harder).
# start_sp: fraction of SP at the start of each fight. post_combat_heal: fraction of max HP.
const CURSES := {
	"frail": {"name": "Frail", "desc": "Max HP -15%.", "stat_mult": {"hp": 0.85}},
	"sluggish": {"name": "Sluggish", "desc": "SPD -2.", "stats": {"spd": -2}},
	"withered": {"name": "Withered", "desc": "ATK and MAG -20%.", "stat_mult": {"atk": 0.8, "mag": 0.8}},
	"brittle": {"name": "Brittle", "desc": "DEF -3.", "stats": {"def": -3}},
	"drained": {"name": "Drained", "desc": "Start every fight with half SP.", "start_sp": 0.5},
	"jinxed": {"name": "Jinxed", "desc": "Your QTEs run 25% faster.", "qte_speed": 1.25},
}
const BOONS := {
	"vigor": {"name": "Vigor", "desc": "Max HP +12.", "stats": {"hp": 12}},
	"might": {"name": "Might", "desc": "ATK +2.", "stats": {"atk": 2}},
	"arcana": {"name": "Arcana", "desc": "MAG +3.", "stats": {"mag": 3}},
	"swiftness": {"name": "Swiftness", "desc": "SPD +2.", "stats": {"spd": 2}},
	"stone_skin": {"name": "Stone Skin", "desc": "DEF +2.", "stats": {"def": 2}},
	"deep_well": {"name": "Deep Well", "desc": "SP +10.", "stats": {"sp": 10}},
	"lucky_star": {"name": "Lucky Star", "desc": "Your QTEs run 20% slower.", "qte_speed": 0.8},
	"regeneration": {"name": "Regeneration", "desc": "Heal 12% max HP after every fight.", "post_combat_heal": 0.12},
}

# ---------------------------------------------------------------- events
# Base gold prices (shops vary them by +-10%).
const PRICES := {
	"health_potion": 14, "throwing_knife": 12, "bomb": 18, "elixir": 24, "smelling_salts": 14,
	"pocket_sand": 32, "rally": 38, "focus": 32, "war_cry": 40, "second_wind": 36, "bandage": 30,
	"mend": 40, "smoke_bomb": 36, "hunters_mark": 34, "barrier": 40,
	"rusty_sword": 40, "oak_staff": 42, "hunting_bow": 44, "leather_vest": 40, "chainmail": 52,
	"lucky_charm": 38, "sp_amulet": 40, "giants_belt": 50,
}
const SHOP_STOCK := {"equipment": 3, "item": 3, "cantrip": 2}
const SHOP_CLEANSE_PRICE := 35
const SHOP_INTROS := [
	{"name": "Wandering Merchant", "art": "merchant",
		"desc": "A hooded merchant has spread a blanket of wares across the tunnel floor. \"Gold only. Each piece sold once.\""},
	{"name": "Goblin Bazaar", "art": "goblin",
		"desc": "A surprisingly honest goblin runs a stall out of an old minecart. \"Cheap! Mostly not stolen!\""},
]

# qte: the QTE each hero plays. damage: fraction of max HP lost per quality [Miss, Good, Perfect].
# Traps never knock a hero below 1 HP.
const TRAPS := {
	"spike_pit": {"name": "Spike Pit", "verb": "Leap clear", "qte": "direction", "speed": 1.0, "damage": [0.25, 0.10, 0.0],
		"desc": "The floor gives way above a bed of rusty spikes!"},
	"swinging_blade": {"name": "Swinging Blade", "verb": "Time the dash", "qte": "timing", "speed": 1.2, "damage": [0.30, 0.12, 0.0],
		"desc": "A pendulum blade sweeps back and forth across the corridor."},
	"cave_in": {"name": "Cave-in", "verb": "Shove the rocks", "qte": "mash", "speed": 1.0, "damage": [0.25, 0.12, 0.03],
		"desc": "The ceiling groans. Rocks rain down and pin you in place!"},
	"hex_runes": {"name": "Hex Runes", "verb": "Trace the counter-rune", "qte": "sequence", "speed": 1.0, "damage": [0.15, 0.05, 0.0],
		"curse_on_miss": "jinxed", "desc": "Glowing runes flare under your feet. Miss the counter-rune and be jinxed."},
}
const TRAP_PERFECT_GOLD := 8  # a Perfect also turns up some loot

# One hero must bear the curse (%s = their name). Their player picks one of two curses or
# tries to resist: a hard QTE where only a Perfect avoids the curse, and resisting forfeits the gift.
const CURSE_EVENTS := [
	{"name": "Witch's Hut", "art": "witch", "gift_gold": 30,
		"desc": "A crooked witch blocks the path. \"Every traveler pays my toll,\" she cackles, pointing a bony finger at %s. She'll pay 30 gold for the privilege."},
	{"name": "Whispering Idol", "art": "witch", "gift_item": "elixir",
		"desc": "A jade idol whispers your names. Its gaze settles on %s. Accept its mark and it gives up the elixir in its hands."},
	{"name": "Hex Fog", "art": "witch", "gift_gold": 20,
		"desc": "A violet fog rolls through the cave and coils around %s. Coins glitter where it passed."},
]
const CURSE_CHOICES := 2
const CURSE_RESIST := {"qte": "sequence", "speed": 1.3}

const BOON_EVENTS := [
	{"name": "Fairy Ring", "art": "fairy",
		"desc": "Glowing mushrooms circle a mossy glade. Tiny voices offer each of you a gift."},
	{"name": "Ancient Shrine", "art": "fairy",
		"desc": "A forgotten shrine hums with old power. Each of you may ask it for one blessing."},
	{"name": "Wishing Well", "art": "fairy",
		"desc": "A well full of starlight. Toss in a wish and a blessing floats back up."},
]
const BOON_CHOICES := 3

# Multiple-choice riddles and logic puzzles. answer = index into options (shuffled when shown).
const PUZZLES := [
	{"kind": "riddle", "q": "The more you take, the more you leave behind. What am I?",
		"options": ["Footsteps", "Gold", "Time", "Memories"], "answer": 0},
	{"kind": "riddle", "q": "I have a mouth but never eat, a bed but never sleep. What am I?",
		"options": ["A river", "A cave", "A dragon", "A coffin"], "answer": 0},
	{"kind": "riddle", "q": "Light as a feather, yet the strongest warrior can't hold me for long. What am I?",
		"options": ["Breath", "A shadow", "Smoke", "A secret"], "answer": 0},
	{"kind": "riddle", "q": "What can you catch but never throw?",
		"options": ["A cold", "A ball", "A fish", "A thief"], "answer": 0},
	{"kind": "riddle", "q": "I have cities but no houses, forests but no trees, rivers but no water. What am I?",
		"options": ["A map", "A dream", "A painting", "A ruin"], "answer": 0},
	{"kind": "logic", "q": "The runes read 2, 6, 12, 20, 30 ... Which rune comes next?",
		"options": ["42", "40", "36", "48"], "answer": 0},
	{"kind": "logic", "q": "Three chests. Gold: \"Not here.\" Silver: \"It's in the gold chest.\" Bronze: \"Not in me.\" Only one sign is true. Where is the treasure?",
		"options": ["Bronze chest", "Gold chest", "Silver chest", "None of them"], "answer": 0},
	{"kind": "logic", "q": "A guard who always lies or always tells the truth says: \"I am a liar, or the left door is safe.\" Which door is safe?",
		"options": ["The left door", "The right door", "Neither door", "Can't tell"], "answer": 0},
	{"kind": "logic", "q": "A goblin, a slime and a bat stand in a line. The goblin is not first. The bat stands right behind the slime. Who is last?",
		"options": ["The goblin", "The slime", "The bat", "Can't tell"], "answer": 0},
	{"kind": "logic", "q": "3 skulls weigh as much as 2 gems. 1 gem weighs as much as 3 coins. How many coins balance 6 skulls?",
		"options": ["12", "9", "18", "8"], "answer": 0},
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


func class_def(id: String) -> Dictionary:
	return CLASSES.get(id, {})


func node_type(id: String) -> Dictionary:
	return NODE_TYPES.get(id, NODE_TYPES.combat)


## A boon or curse definition.
func modifier(id: String) -> Dictionary:
	return BOONS.get(id, CURSES.get(id, {}))


func price(id: String) -> int:
	return PRICES.get(id, 30)
