# Scrunge

A 2D pixel-art co-op roguelike RPG (Godot 4.7). Up to 4 players, Final Fantasy–style
turn-based combat with quick-time events, Slay-the-Spire-style runs.

## Current state: floor 1 (doors, events, boss)

- **4 classes**: Warrior, Hunter, Mage, Rogue, each with 3 skills and starting items.
- **Cantrip draft**: at the start of a run each hero picks 1 of 3 cantrips from the unlocked
  pool. Heroes hold at most 3; more drop from fights and are sold in shops (to learn a 4th,
  forget one). More cantrips unlock permanently by playing (win fights, beat an elite or the
  boss, land Perfect defenses...). Progress is saved in `user://progress.cfg` on the host.
- **Turn order** by speed. On your turn choose **Skills** (cost SP), **Cantrips** (free, once
  per combat), **Items** (single use, cost SP), **Meditate** (restore SP) or **Revive**
  (a fallen ally gets up with 1 HP, once per ally per combat). Every ability's description
  shows its real numbers for that hero (damage on Miss/Good/Perfect, heal %, status
  strength and duration, what QTE result an effect needs).
- **QTEs** decide how well every action lands (Miss / Good / Perfect).
- **Monster intents**: an icon above each monster shows what it will do next (attack,
  multi-hit, hit everyone, debuff, buff, defend, summon) with the damage. Hover it for the
  exact ability, its targets, damage after DEF, effects and rhythm. Monsters poison, weaken
  and mark heroes, buff and shield themselves, and some call in allies.
- **Rhythm defenses**: each hit of an attack is a note that slides to a strike line; heavy
  hits are big, slow notes. Pick a defense, then play it on the notes:
  - **Dodge**: press the arrow on the first note to avoid that hit completely. Later hits
    land in full. Best against one big hit.
  - **Block**: press on every note. Each blocked hit loses a flat amount based on DEF.
    Best against many small hits.
  - **Parry**: tight timing on every note; Perfect negates a hit, all Perfect restores SP.
  - **Counter**: take 75% of each hit; every timed note strikes back.
- **Loot** after each win: gold, a chance at an item (common/uncommon/rare) and a smaller
  chance at a cantrip. Elites also offer a choice of 2 pieces of gear. The boss lets each hero
  **evolve** one random basic skill into one of two stronger versions.
- **Doors**: between rooms the party picks one of 2-3 doors: Monsters, Elite, Shop, Rest
  Site or **Unknown**. Nothing further ahead is shown, and an Unknown door only turns into a
  trap, curse, boon or riddle when you step through. In co-op every player votes (most votes
  wins, a tie goes to the host's pick). 7 rooms, then the boss.
- **Rooms**:
  - **Shop**: each hero spends their own gold on gear, items, cantrips or a curse cleansing.
  - **Trap**: every hero plays the trap's QTE, or disarms it safely with enough of the right
    stat (e.g. SPD 8 for the spike pit).
  - **Curse**: one hero takes a lasting curse (pick one of two for a gift, or try to resist).
  - **Boon**: each hero picks one of three lasting blessings; some need a stat (Might: ATK 7).
  - **Riddle**: every player answers a multiple-choice riddle or logic puzzle. Parts of some
    are written in old runes and stay garbled unless one of your heroes has enough MAG.
  - **Rest Site**: heal or cleanse a curse.
  - **Boss**: the Mire King loops a 5-move pattern (including summoning slimes). Beating it
    wins the run for now.
- **Bag** (button or I): every hero's look, stats, gear, skills, cantrips, items, boons and
  curses. Equipped weapons and armor show on the hero's sprite (trinkets don't).
- **Stats in events**: MAG stands for intellect and SPD for dexterity when an event checks them.

Not built yet: floors 2–4 (new monsters, items, events and bosses per floor), real art and sound.

## Playing

Open the project in Godot 4.7 and press Play.

- **Single Player**: control 1–4 heroes yourself (use **+ Add Hero** in party setup).
- **Host Co-op**: share your IP; friends use **Join Co-op**. Default port is UDP `24545`.
  Over the internet, forward that port on the host's router or use a LAN VPN such as
  Tailscale or ZeroTier.

Controls: mouse, or arrow keys/Enter to navigate menus. QTEs use Space/Enter/click and
arrow keys/WASD. Keys 1–4 pick a defense. Esc backs out of menus.

## Art

All sprites are placeholders drawn from ASCII maps in `scripts/autoload/art.gd`.
To use real art, drop a PNG into `assets/sprites/` named after the id (`warrior.png`,
`slime.png`, `goblin_brute.png`, `backdrop_1.png`, ...). It replaces the placeholder
automatically.

## Code layout

| Path | What |
| --- | --- |
| `scripts/autoload/data.gd` | All classes, abilities, evolutions, cantrips and unlocks, items, monsters, equipment, door rules, boons, curses and event content (tuning lives here) |
| `scripts/autoload/net.gd` | Host/join/single player, lobby roster, scene sync |
| `scripts/autoload/run.gd` | Persistent run state (HP, gold, gear, skills, items, cantrips, boons, curses, floor step, doors), host-authoritative |
| `scripts/autoload/progress.gd` | Lifetime counters and cantrip unlocks, saved on the host |
| `scripts/autoload/art.gd` | Placeholder sprites, backdrop, UI theme |
| `scripts/combat/combat.gd` | Host turn loop + RPCs |
| `scripts/combat/combat_rules.gd` | Damage, statuses, intents, per-hit defenses, loot, generated descriptions |
| `scripts/combat/combat_ui.gd` | Battlefield, animations and effects, menus, intent icons, defense prompt, loot |
| `scripts/qte/*.gd` | The QTE types (rhythm_qte.gd is the defense track) |
| `scripts/path/path.gd` | Door choice between rooms: voting + RPCs |
| `scripts/events/event_base.gd` | Shared event shell: host state, RPCs, Continue/ready-up, QTE helper |
| `scripts/events/*_event.gd` | Cantrip draft, shop, trap, curse, boon, riddle and rest rooms |
| `scripts/ui/party_panel.gd` | Party status strip used on the door screen and in events |
| `scripts/ui/inventory.gd` | The Bag overlay |

Networking model: the host runs all game logic. Clients only send their choices and QTE
results, and everyone (host included) renders the snapshots the host broadcasts. Single
player runs the same code through Godot's offline multiplayer peer.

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

# Screenshot a 4-hero fight after 4 seconds
godot --path . -- --single --heroes=4 --autostart --event=combat --screenshot=C:/temp/shot.png --shot_delay=4

# Screenshot the cantrip draft, or jump straight into one kind of room
godot --path . -- --single --heroes=2 --autostart --seed=7 --screenshot=C:/temp/draft.png --shot_delay=3
godot --path . -- --single --heroes=2 --autostart --event=shop --screenshot=C:/temp/shop.png --shot_delay=3
```

- `--event=<type>` starts the run inside a room of that type (`combat`, `elite`, `boss`,
  `shop`, `trap`, `curse`, `boon`, `puzzle`, `rest`), skipping the draft (random cantrips);
  the run continues from the door choice afterwards.
- `--seed=<n>` makes the door rolls repeatable.
- `--bag` opens the Bag on the door/event screen; `--auto_delay=<s>` holds autoplayed
  defense QTEs and loot screens on screen (both for screenshots).
