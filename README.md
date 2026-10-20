# Scrunge

A 2D pixel-art co-op roguelike RPG (Godot 4.7). Up to 4 players, Final Fantasy–style
turn-based combat with quick-time events, Slay-the-Spire-style runs.

## Current state: combat vertical slice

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
- **Slice run**: Floor 1 = 2 normal fights + 1 elite (Goblin Brute). HP carries between fights.

Not built yet: branching map, non-combat events (shops, traps, curses, boons, puzzles),
floors 2–4, bosses, real art and sound.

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
| `scripts/autoload/data.gd` | All classes, abilities, items, monsters, equipment, encounters (tuning lives here) |
| `scripts/autoload/net.gd` | Host/join/single player, lobby roster, scene sync |
| `scripts/autoload/run.gd` | Persistent run state (HP, gold, gear, items), host-authoritative |
| `scripts/autoload/art.gd` | Placeholder sprites, backdrop, UI theme |
| `scripts/combat/combat.gd` | Host turn loop + RPCs |
| `scripts/combat/combat_rules.gd` | Damage, statuses, defenses, rewards |
| `scripts/combat/combat_ui.gd` | Battlefield, menus, intents, defense prompt, rewards |
| `scripts/qte/*.gd` | The four QTE types |

Networking model: the host runs all game logic. Clients only send their choices and QTE
results, and everyone (host included) renders the snapshots the host broadcasts. Single
player runs the same code through Godot's offline multiplayer peer.

## Testing from the command line

Arguments after `--` are read by `net.gd`:

```bash
# Full single-player run played automatically (prints the combat log, then WIN/LOSS)
godot --headless --path . -- --single --autoplay

# Two-player online test on one machine
godot --headless --path . -- --host --autoplay --players=2 --bind=127.0.0.1
godot --headless --path . -- --join=127.0.0.1 --autoplay

# Screenshot a 4-hero fight after 4 seconds
godot --path . -- --single --heroes=4 --autostart --screenshot=C:/temp/shot.png --shot_delay=4
```
