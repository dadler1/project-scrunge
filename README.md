# Scrunge

A 2D pixel-art co-op roguelike RPG (Godot 4.7). Up to 4 players, Final Fantasy–style
turn-based combat with quick-time events, Slay-the-Spire-style runs.

## Current state: floor 1 (doors, events, boss)

- **4 classes**: Warrior, Hunter, Mage, Rogue. Each hero has **4 abilities: a free class basic, a class
  special and 2 from the equipped weapon type**, plus a **class passive**:
  - Warrior: Strike (+3 DEF for a turn), Iron Will (20 Stamina, -25% damage taken for 2 turns),
    Combat Rage (+1 Stamina per hit taken).
  - Hunter: Aimed Shot (+3 Stamina, 1 Wound), Throw Hatchet (Bleed), Keen Eye (+5% damage per SPD
    over the target, max +30%, -10% when slower).
  - Mage: Arcane Bolt (+4 Mana), Meteor (24 Mana, every foe, Burn), Arcane Flow (Perfect spells
    refund half their Mana).
  - Rogue: Apply Poison (coat the weapon: Subtle, Disorienting or Crippling), Poison Blade (+3
    Stamina, 2 stacks of the coat, then it wears off), Opportunist (melee hits add a stack).
  Weapon types: sword, bow, staff, dagger, axe (bare hands as a fallback). The new class abilities
  have no evolutions yet; weapon abilities still evolve. Each weapon type also has a **weapon
  passive** (`Data.WEAPON_TYPES`): sword Follow Through (Perfect hits restore 2 Stamina), bow Steady
  Aim (+15% damage to targets at full HP), staff Channeling (+2 Mana at the start of each turn),
  dagger Exploit (+20% damage to targets suffering a debuff), axe Rend (Perfect hits leave the
  target Bleeding for 2 turns).
- **Stats**: a hidden strength stat (POW) and the weapon make up **ATK** (weapon damage + a share of
  POW set by the weapon's speed: light 60%, medium 85%, heavy 120%; Might adds ATK directly).
  **DEX** (Warrior 4, Mage 5, Hunter 7, Rogue 8) makes your own ability, Revive and
  trap-disarm QTEs 4% slower per point above 5 (faster below). Spells use **Intellect** x the spell's power. **DEF** makes
  the defense minigames easier (wider timing windows). **PRES / MRES** reduce physical / magical damage (half the stat per hit). **SPD** sets the turn order: every
  pick goes to the fastest combatant who hasn't acted this round, so Slow and Haste reorder turns
  mid-round. A bar at the top of combat shows the upcoming turns, split by round.
- **Party Setup**: click a class icon to pick it (outlined in your player colour; several players may
  pick the same class). The panel shows the hero wearing their starting gear (classes are bare: only
  gear actually worn shows on a sprite) with HP, Mana and Stamina under them, the stats, abilities
  and passive, and the starting items: 10 consumables and weak pieces of gear, worth up to 8 points
  in all (`Data.KIT_POINTS`), one of each. Every stat is a bar measured against the highest any
  class has, so switching classes shows how they compare (numbers on hover). The class's usual kit
  is pre-picked. Heroes get generated names (no name to type).
- **Cantrip draft**: at the start of a run each hero picks 1 of 3 cantrips (shown on stone pedestals) from the unlocked
  pool: click one to select it (it can still change), then the forward arrow to take it. Heroes hold at most 3; more drop from fights and are sold in shops (to learn a 4th,
  forget one). More cantrips unlock permanently by playing (win fights, beat an elite or the
  boss, land Perfect defenses...). Progress is saved in `user://progress.cfg` on the host.
- **Stamina and Mana**: physical abilities cost Stamina, magical ones Mana, chosen by each
  ability's fantasy (`res` in `Data.ACTIONS`). Pools: Warrior 30 / 10, Hunter 25 / 15,
  Rogue 28 / 12, Mage 10 / 40 (Stamina / Mana); both refill at the start of every fight.
- **Turn order** by speed. On your turn choose **Abilities** (cost Stamina or Mana, QTE), **Cantrips** (free, once
  per combat, no QTE), **Items** (single use, free, no QTE) or **Revive**
  (co-op only: a fallen ally gets up with 1 HP, once per ally per combat). Cantrips and items don't
  end the turn: use as many as you like, and the turn ends with an ability, Revive or Wait. With
  nothing affordable left, **Wait** skips the turn. Hovering a combat button
  shows one line of what it does; hold Shift for the full card with that hero's real numbers. Targets are picked by clicking the monster or hero.
- **Combat screen**: your coins top-left and your cantrips top-right, floor progress as circles
  top-right (gold = cleared, ringed = current, skull = boss). The bottom HUD has four widgets, each
  its full height: your hero from the waist up, your HP, Stamina and Mana as stacked bars (numbers
  inside), the action buttons (4 rows of 2; empty slots greyed out, Back under the first button)
  and the scrollable combat history. Every unit has a pixel-art HP bar (`scripts/ui/pixel_bar.gd`:
  ticks every 10 HP, a pale damage trail that drains after a hit, its numbers inside); statuses
  and passives are icons under it, from its left edge. The combat history uses icons for Mana,
  Stamina, HP and statuses. A monster's line of speech replaces its last one.
- **QTEs** decide how well abilities, Revive, defenses and traps land (Miss / Good / Perfect).
  They play 1.5x big in the lower middle of the screen while everything else darkens, except the
  hero playing it and the monsters involved. A Miss does nothing (the cost
  is still spent). Every QTE runs at `Data.QTE_PACE` (1.75x) and no Perfect window is wider than
  `Data.QTE_PERFECT_MAX` (50 ms).
- **Parry**: in a defense, the sharpest sliver of the Perfect (`Data.PARRY_SHARE`: the middle 10%
  of the block zone or of each rhythm beat's window, filling the mash meter in the first 30% of
  the time, sidestepping or finishing a counter-spell in the first 10%) is a Parry, marked in pale
  blue. A parried hit deals no damage and opens a counter-attack: the same minigame again, sending
  back 100% (Perfect), 50% (Good) or none (Miss) of what the parried hits would have dealt.
- **Monster intents**: an icon above each monster shows what it will do next (attack,
  multi-hit, area attack, debuff, buff, defend, summon) with its damage after your resistance.
  Hover it for a compact card: name, type, target, damage type and one line of what it does.
  Slimes slow heroes who hit them with physical attacks (and rarely bud off more slimes);
  bats favour fast multi-hit attacks and keep re-applying Evade (which only stops one hit, so
  multi-hit attacks beat it); the Goblin Brute makes a heavy attack AND gains Rage every turn.
- **Battlefield**: everyone stands on the floor in two staggered rows (front row nearer the
  camera); flying monsters (Cave Bats) hover above it with a shadow below and swoop down to bite.
- **Animations**: monster idles (slimes squish, bats flap, goblins dance, the Mire King waggles
  its tongue), a wind-up then one lunge/shot per hit (so 1, 2 and 3 hits
  look different), projectiles, sparks and screen shake. While you play a QTE your hero takes a
  stance: weapon ready, a magic circle for spells, the item held up, a sparkle for cantrips.
- **Defending**: there are no defense actions. When a monster attacks you, a big **Defend!**
  button shows the attack and a 10-second countdown (`Data.DEFENSE_COUNTDOWN`); click it or press
  Space to start its minigame (at 0 it starts on its own). The minigame is picked by the attack's style (`Rules.defense_qte`): several hits are a **rhythm** (each hit a note that
  slides to a strike line; press Space as it lands), a smash is **mashed** to brace, a spit or
  spray is a **direction** to sidestep, other magic a key **sequence**, and a single slash or bite
  a **timing** bar. Each hit is graded: **Miss** (caught off guard) takes 1.5x the damage, **Hit**
  the damage after PRES / MRES, **Perfect** half (`Data.DEFENSE_MULT`). DEF makes every defense
  minigame easier; heavy attacks are easier to read, light and fast ones harder
  (`Rules.defense_speed`). An attack's side effects land on the grades in its `effect_on` (all
  by default). Evasive still avoids a hit outright.
- **Coins**: gold, silver and copper (1 gold = 10 silver = 100 copper). Each hero keeps one copper
  total that always shows converted up.
- **Loot** after each win: every hero rolls the loot table of every monster that fell (summoned ones
  only give coins). Tables live in `data.gd`: `LOOT_BASE` for everyone (a chance at an item, a cantrip,
  a rare trinket) plus each monster's own `loot` and `coins` range. Entries can need conditions: how
  the monster died (fire, poison, a Perfect hit, a class or ability), how the fight went (no hero
  fell, within N rounds, all Perfect defenses, solo) or the party and run (floor, party size, a carried
  item, a boon or curse). Elites offer a choice of 2 pieces of gear. The boss lets each hero
  **evolve** one random basic ability into one of two stronger versions.
- **Doors**: between rooms the party picks one of 2-3 doors: Monsters, Elite, Shop, Rest
  Site or **Unknown**. Nothing further ahead is shown, and an Unknown door only turns into a
  trap, curse, boon or riddle when you step through. In co-op every player votes (most votes
  wins, a tie goes to the host's pick). 7 rooms, then the boss.
- **Rooms**:
  - **Shop**: a bartering stall seen over the merchant's counter (the hooded merchant's blanket,
    the goblin's minecart, the ratfolk's crates). He brings out 4 offers one at a time, then
    cleansing if anyone is cursed, then a special offer if he likes you enough. Click your bag
    items and coin stacks to put them on the table (click again to take them back) and Offer: at
    his hidden price or more he sells; under it he says how much more he wants (Pay). Items trade
    at 60% of their price, double for what he secretly loves this visit, next to nothing for what
    he hates; hover an item to see his reaction. Haggle for a discount at the risk of annoying him
    (every price goes up). His mood (loved goods, generous deals, big bundles; hated goods, insults,
    failed haggles) decides the special offer. In co-op everyone shares the table and whoever makes
    the offer gets the item; Pass needs everyone. There is no selling.
  - **Trap**: every hero either reacts (the trap's QTE decides the damage) or tries to disarm
    it: the same QTE, easier with more of the trap's stat (DEX for spike pit and blade, ATK for
    the cave-in, Intellect for hex runes) and with DEX. Good/Perfect disarms it and keeps the loot;
    a Miss takes the full Miss damage.
  - **Curse**: one hero takes a lasting curse (pick one of two for a gift, or try to resist).
  - **Boon**: each hero picks one of three lasting blessings. Some come with a stat check
    (Might: ATK): a QTE that's easier with more of that stat. A Miss fizzles and brings a random
    mishap (smitten, a falling rock, a curse, robbed...).
  - **Riddle**: every player answers a multiple-choice riddle or logic puzzle. Parts of some
    are written in old runes: each player rolls with their best Intellect hero and reads none, some
    or all of the words.
  - **Rest Site**: each hero heals, cleanses a curse, or **trains**: picks one of their basic abilities
    and evolves it now (one of its two evolutions, like the boss's reward).
  - **Boss**: the Mire King loops a 5-move pattern (including summoning slimes). Beating it
    wins the run for now.
- **Bag** (the bag top-right, or I; the big X closes it): every hero's stats and coins, the hero
  with their equipment slots around them (weapon by the hand, trinket at the neck, armor by the
  body), an 8-slot bag and the selected item's card in a box. Out of combat, drag to rearrange,
  drag gear onto its own slot to equip (or back to unequip), drag an item onto another hero's tab
  to give it, or click a slot for Equip / Unequip / Give. Abilities show in two columns, the
  class's and the weapon's (4 slots and a passive each; empty slots are greyed-out boxes), then
  the cantrips. Cantrips can't be given away. Equipped weapons and armor show on the hero's sprite.
- **Out of combat** the top bar holds your HP, Mana, Stamina and coins (gold, silver and copper,
  even at 0), your cantrips and the Bag. Any change to your HP, coins or stats pops up above your
  portrait as the stat's icon and a signed number.
- **Icons in text**: event and combat text show HP, coins, Mana and Stamina as icons, and stats as
  an icon followed by their short name (`Art.rich`); tooltips spell them out.
- **Stats in events**: nothing is ever locked behind a stat. Checks use DEX (dexterity), ATK
  (strength) and Intellect (intellect); every point above a check's number makes its QTE 6% slower,
  every point below 6% faster.

- **Sound**: retro sound effects (WAVs in `assets/sounds/`, 16-bit 22 kHz mono) for attacks, spells,
  hits, Perfect defenses, misses, deaths and QTE results. `Sfx.play("slash")` plays
  `slash.wav`; add or replace a sound by dropping in a WAV with that name. Import sounds
  uncompressed (`compress/mode=0` in the `.import` file) so they stay exactly as made.

Not built yet: floors 2–4 (new monsters, items, events and bosses per floor), real art, music.

## Playing

Open the project in Godot 4.7 and press Play.

- **Single Player**: one hero. More heroes come only from more players (co-op, up to 4).
- **Host Co-op**: share your IP; friends use **Join Co-op**. Default port is UDP `24545`.
  Over the internet, forward that port on the host's router or use a LAN VPN such as
  Tailscale or ZeroTier.

Controls: mouse, or arrow keys/Enter to navigate menus. QTEs use Space/Enter/click and
arrow keys/WASD; the Mash QTE counts Space only. Esc backs out of menus.

## Art

Every sprite is a PNG in `assets/sprites/` (placeholder pixel art for now), loaded by `Art.sprite(id)`.
Add or replace one by dropping in a PNG with the right name (Godot imports it):

| Name | What |
| --- | --- |
| `<monster>`, `<class>` | monsters and hero bodies (`slime.png`, `warrior.png`); idle frames `cave_bat_flap`, `mire_king_tongue_a` / `_b` |
| `ab_<ability>`, `c_<cantrip>`, `it_<item>` | ability icons (an ability or cantrip with none falls back to an icon for its effect) |
| `w_<look>`, `wi_<weapon>`, `g_<gear>` | the weapon a hero holds, weapon icons, other gear icons |
| `s_<status>`, `p_<passive>`, `t_<intent>` | status, class passive and monster intent icons |
| `i_<name>`, `icon_<room>` | UI icons, door / room icons |

Sprites are being redrawn at double resolution (the art restyle; `slime.png` is the first): a PNG at
twice its kind's original size (32x32 instead of 16x16 for monsters, heroes and ability icons, 16x16
instead of 8x8 for small icons, 22x22 for room icons) shows at the same size on screen, with twice the
detail. Old and new sprites work side by side (`Art.SIZE_1X` lists the original sizes).

Heroes are assembled from their PNGs: the weapon is drawn on the hand and armor recolours the torso.
Hand, grip and torso positions stay in original (16x16) pixels, whatever the PNGs' resolution.
A few sprites are recolours of another one, made when loaded (`Art.RECOLORS`: the Goblin Brute,
Rusty Sword, Bone Knife, armor and charm icons), so editing the base updates them; a PNG with the
recolour's own name replaces it. A missing sprite shows as a magenta checker (and a warning).
Panels, buttons (normal, hover, pressed, disabled, the focus ring), text fields and tooltips are
9-slice frames, `ui_<name>.png` (`Art.frame`): the outer pixels are the border and stay put, the
middle stretches.
The dungeon behind combat, the path, menus and event rooms is `backdrop_<floor>.png` (640x360; a
floor without its own uses `backdrop_1.png`). Event rooms show an animated scene of the event under
their content (`scripts/ui/event_scene.gd`): a cave tiled from the grey `scene_wall.png` and
`scene_floor.png`, tinted per event, with the event's effects on top; `scene_<event art id>.png`
(e.g. `scene_wishing_well.png`) replaces it with a real illustration.

## Code layout

| Path | What |
| --- | --- |
| `scripts/autoload/data.gd` | All classes, abilities, evolutions, cantrips and unlocks, items, monsters, equipment, door rules, boons, curses and event content (tuning lives here) |
| `scripts/autoload/net.gd` | Host/join/single player, lobby roster, scene sync |
| `scripts/autoload/run.gd` | Persistent run state (HP, coins, gear, abilities, items, cantrips, boons, curses, floor step, doors), host-authoritative |
| `scripts/autoload/progress.gd` | Lifetime counters and cantrip unlocks, saved on the host |
| `scripts/autoload/art.gd` | Sprite loading (PNGs in `assets/sprites/`, recolours, hero compositing), backdrop, UI theme |
| `scripts/autoload/sfx.gd` | Sound effects from `assets/sounds/`: `Sfx.play("slash")` |
| `scripts/combat/combat.gd` | Host turn loop + RPCs |
| `scripts/combat/combat_rules.gd` | Damage, statuses, intents, per-hit defenses, loot, generated descriptions |
| `scripts/combat/combat_ui.gd` | Battlefield, animations and effects, menus, intent icons, defense prompt, loot |
| `scripts/qte/*.gd` | The QTE types (rhythm_qte.gd is the defense track) |
| `scripts/path/path.gd` | Door choice between rooms: voting + RPCs |
| `scripts/events/event_base.gd` | Shared event shell: host state, RPCs, Continue/ready-up, QTE helper |
| `scripts/events/*_event.gd` | Cantrip draft, shop, trap, curse, boon, riddle and rest rooms |
| `scripts/ui/top_bar.gd` | The bar along the top out of combat: stats, cantrips and the Bag |
| `scripts/ui/hero_strip.gd` | The controlled hero's stats, coins and cantrips (the top bar, combat's top corners) |
| `scripts/ui/hero_portrait.gd` | Their portrait in the bottom-left corner, animated by what happens to them |
| `scripts/ui/rich_tip.gd` | Organized tooltips and icon tiles |
| `scripts/ui/inventory.gd` | The Bag overlay |

Networking model: the host runs all game logic. Clients only send their choices and QTE
results, and everyone (host included) renders the snapshots the host broadcasts. Single
player runs the same code through Godot's offline multiplayer peer.

## Playtest builds (Windows)

`.github/workflows/playtest-build.yml` builds `Scrunge.exe` on GitHub every 3 days (skipped when
nothing changed since the last upload) and uploads it with butler to the private itch.io page
`diodev1/project-scrunge` (channel `windows`). Start a build any time from the repo's Actions tab
("Playtest build" > "Run workflow"). It needs the repo secret `BUTLER_API_KEY` (an itch.io API
key); each successful upload moves the `playtest-last` tag. Builds are also kept as workflow
artifacts for 14 days.

To build locally (needs Godot 4.7.2 export templates installed):

```bash
GODOT=/path/to/godot tools/build_windows.sh
```

This writes `build/windows/Scrunge-v<version>-build<N>/` with `Scrunge.exe` (game data embedded)
and a player `README.txt` (`tools/playtest_readme.txt`); itch.io keeps that folder inside the zip,
so every download unzips into a clearly named folder. Builds are numbered by the workflow's run
number (`BUILD_NUMBER`; local builds say "local"). The main menu shows e.g.
`v0.1.0 build 12 - abc1234` bottom-right: bump `application/config/version` in project.godot for
milestones, the build number counts up on its own. Players' logs go to
`%APPDATA%\Godot\app_userdata\Scrunge The Game\logs`.

## Testing from the command line

Arguments after `--` are read by `net.gd`:

```bash
# Full single-player run played automatically: draft, doors, rooms and boss
# (prints [path]/[event]/[combat] lines, then WIN/LOSS). Takes several minutes.
# Autoplay never touches the real unlock save.
godot --headless --path . -- --single --autoplay

# Two-player online test on one machine
godot --headless --path . -- --host --autoplay --players=2 --bind=127.0.0.1
godot --headless --path . -- --join=127.0.0.1 --autoplay

# Screenshot a fight after 4 seconds
godot --path . -- --single --autostart --event=combat --screenshot=C:/temp/shot.png --shot_delay=4

# Screenshot the cantrip draft, or jump straight into one kind of room
godot --path . -- --single --autostart --seed=7 --screenshot=C:/temp/draft.png --shot_delay=3
godot --path . -- --single --autostart --event=shop --screenshot=C:/temp/shop.png --shot_delay=3
```

- `--event=<type>` starts the run inside a room of that type (`combat`, `elite`, `boss`,
  `shop`, `trap`, `curse`, `boon`, `puzzle`, `rest`), skipping the draft (random cantrips);
  the run continues from the door choice afterwards.
- `--seed=<n>` makes the door rolls repeatable.
- `--class=<warrior|hunter|mage|rogue>` picks the first hero's class.
- `--coins=<n>` starts every hero with n copper (e.g. 1234 = 12 gold 3 silver 4 copper).
- `--bag` opens the Bag on the door/event screen; `--auto_delay=<s>` holds autoplayed
  defense QTEs and loot screens on screen (both for screenshots).
