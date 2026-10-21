SCRUNGE - playtest build
========================

Thanks for playtesting! Scrunge is a co-op roguelike RPG with turn-based fights and
quick-time events. Up to 4 players.

STARTING THE GAME
- Run Scrunge.exe. Windows may say "Windows protected your PC" because the game isn't signed:
  click "More info", then "Run anyway".
- The build number is in the bottom-right corner of the main menu. Please mention it when you
  report a bug.

PLAYING
- Mouse, or arrow keys + Enter for menus. Quick-time events use Space/Enter/click and the
  arrow keys / WASD. Keys 1-4 pick a defense. Esc backs out. I opens the Bag.
- Single Player: control 1-4 heroes yourself (+ Add Hero in party setup).

PLAYING TOGETHER (CO-OP)
- One person picks "Host Co-op" and shares their IP address; everyone else picks "Join Co-op"
  and enters it. The game uses UDP port 24545.
- Over the internet the host must forward UDP port 24545 on their router, or everyone joins the
  same free LAN VPN (Tailscale or ZeroTier) and uses the host's VPN address.

REPORTING BUGS
- Tell us what happened, what you expected, and the build number.
- Logs are in %APPDATA%\Godot\app_userdata\Scrunge The Game\logs - please attach the newest one
  (paste that path into the Windows Explorer address bar).
