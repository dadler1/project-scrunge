# Scrunge

A 2D pixel-art co-op roguelike RPG (Godot 4.7). Up to 4 players, Final Fantasy–style
turn-based combat with quick-time events, Slay-the-Spire-style runs.

## Current state: floor 1 (map, events, boss)

- **4 classes**: Warrior, Hunter, Mage, Rogue, each with 3 skills, 2 cantrips and starting items.
- **Turn order** by speed. On your turn choose:
  - **Skills**: unlimited use, cost SP.
  - **Cantrips**: free, once per combat.
  - **Items**: one-time use, cost SP.
  - **Meditate**: restore SP (more with a better QTE).
  - **Revive**: bring a fallen ally back with 1 HP (once per ally per combat).
- **QTEs** decide how well every action lands (Miss / Good / Perfect):
  timing bar (weapon skills, items, parry), arrow sequence (spells, counter),
  button mash (war cries, block, revive), reaction arrow (dodge, tricks).
- **Enemy intents**: everyone sees what a monster is about to do. Targeted players pick
  **Dodge** (all-or-nothing), **Parry** (tight timing, Perfect refunds SP),
  **Block** (safe), or **Counter** (risky, hits back), then play that defense's QTE.
- **Rewards** after each win: gold plus a choice of equipment, an item or a cantrip.
- **Floor map** (Slay the Spire style): 7 rows of rooms on branching paths, then the boss.
  The party moves together. In co-op every player **votes** for the next room; once all
  have voted the host moves the party (most votes wins, a tie goes to the host's pick).
  HP, gold, gear, boons and curses carry through the whole run.
- **Rooms**:
  - **Monsters / Elite**: a normal or elite fight.
  - **Shop**: each hero spends their own gold on equipment, items, cantrips or a curse cleansing.
    Each piece is sold once.
  - **Trap**: every hero plays the trap's QTE; damage depends on the result (never lethal).
    A Perfect finds gold, and Hex Runes jinx whoever misses.
  - **Curse**: one hero must take a lasting curse (pick one of two and get a gift, or try to
    resist with a hard QTE).
  - **Boon**: each hero picks one of three lasting blessings.
  - **Riddle**: every player answers a multiple-choice riddle or logic puzzle on their own.
    Right = gold and an item, wrong = a sting.
  - **Rest Site**: heal or cleanse a curse.
  - **Boss**: the Mire King follows a fixed 4-move pattern and always shows its next move
    (Tongue Lash, Spore Cloud, Swell, Belly Flop). Beating it wins the run for now.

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
| `scripts/autoload/data.gd` | All classes, abilities, items, monsters, equipment, encounters, map rules, boons, curses and event content (tuning lives here) |
| `scripts/autoload/net.gd` | Host/join/single player, lobby roster, scene sync |
| `scripts/autoload/run.gd` | Persistent run state (HP, gold, gear, items, boons, curses, floor map, position), host-authoritative |
| `scripts/autoload/art.gd` | Placeholder sprites, backdrop, UI theme |
| `scripts/combat/combat.gd` | Host turn loop + RPCs |
| `scripts/combat/combat_rules.gd` | Damage, statuses, defenses, rewards |
| `scripts/combat/combat_ui.gd` | Battlefield, menus, intents, defense prompt, rewards |
| `scripts/qte/*.gd` | The four QTE types |
| `scripts/map/map_gen.gd` | Floor generation (host only, synced through Run) |
| `scripts/map/map.gd`, `map_view.gd` | Map scene: voting + RPCs, and drawing |
| `scripts/events/event_base.gd` | Shared event shell: host state, RPCs, Continue/ready-up, QTE helper |
| `scripts/events/*_event.gd` | Shop, trap, curse, boon, riddle and rest rooms |
| `scripts/ui/party_panel.gd` | Party HP/gold/boons/curses panel used on the map and in events |

Networking model: the host runs all game logic. Clients only send their choices and QTE
results, and everyone (host included) renders the snapshots the host broadcasts. Single
player runs the same code through Godot's offline multiplayer peer.

## Testing from the command line

Arguments after `--` are read by `net.gd`:

```bash
# Full single-player run played automatically: walks the map, events and boss
# (prints [map]/[event]/[combat] lines, then WIN/LOSS). Takes a few minutes.
godot --headless --path . -- --single --autoplay

# Two-player online test on one machine
godot --headless --path . -- --host --autoplay --players=2 --bind=127.0.0.1
godot --headless --path . -- --join=127.0.0.1 --autoplay

# Screenshot a 4-hero fight after 4 seconds
godot --path . -- --single --heroes=4 --autostart --event=combat --screenshot=C:/temp/shot.png --shot_delay=4

# Screenshot the floor map, or jump straight into one kind of room
godot --path . -- --single --heroes=2 --autostart --seed=7 --screenshot=C:/temp/map.png --shot_delay=3
godot --path . -- --single --heroes=2 --autostart --event=shop --screenshot=C:/temp/shop.png --shot_delay=3
```

- `--event=<type>` starts the run inside a room of that type (`combat`, `elite`, `boss`,
  `shop`, `trap`, `curse`, `boon`, `puzzle`, `rest`); the run continues from the map afterwards.
- `--seed=<n>` makes map generation repeatable.
