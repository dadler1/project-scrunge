extends TextureButton
## [b]next_arrow.gd[/b]: The forward arrow that moves on to the next thing (it replaces Continue,
## Done and Start Run), in the bottom-right corner of every screen, and its mirror the back arrow
## (`back`), which leaves Party Setup from the bottom-left corner. Both share one chunky style; the
## forward arrow is a little longer, its tail curving down. While the forward arrow can be pressed
## and isn't hovered it slowly pulses, so the player sees how to go on; hovering lights it up and
## nudges it. While waiting for other players it dims and says so. Screens connect `pressed`.
##
## [b]Relationships:[/b] extends TextureButton; used by event_base.gd (Continue), combat_ui.gd
## (collecting loot) and lobby.gd (Start Run, and Leave as the back arrow), which connect its
## pressed signal.[br]
## [b]Functions:[/b] _ready, set_enabled, set_waiting, _process, _restyle.

const SIZE := Vector2(32, 24)
const RECT := Rect2(Vector2(640, 360) - Vector2(8, 8) - SIZE, SIZE)  # bottom-right, 8 px from both edges
const BACK_RECT := Rect2(Vector2(8, 360 - 8 - SIZE.y), SIZE)  # its mirror, bottom-left
const HOVER_TINT := Color(1.35, 1.3, 1.0)
const PULSE_TINT := Color(1.5, 1.4, 0.95)  # the brightest point of the idle pulse
const PULSE_LOW := Color(0.7, 0.7, 0.75)   # the dimmest
const PULSE_HZ := 1.0
const DIM := Color(1, 1, 1, 0.3)

var back := false  # the back arrow: pointing left from the bottom-left corner, no pulse
var home := Rect2()  # where it sits (RECT or BACK_RECT unless a screen sets it)
var _waiting := false
var _hovered := false
var _t := 0.0


## [b]_ready[/b]() -> void[br]
## Places the arrow in its corner, sets its sprite and hooks up hover to its look.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	if home.size == Vector2.ZERO:
		home = BACK_RECT if back else RECT
	position = home.position
	size = home.size
	pivot_offset = home.size / 2.0
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	texture_normal = Art.sprite("hud_back" if back else "hud_next")
	if tooltip_text == "":
		tooltip_text = "Back" if back else "Continue"
	mouse_entered.connect(func(): _hovered = true; _restyle())
	mouse_exited.connect(func(): _hovered = false; _restyle())
	_restyle()


## [b]set_enabled[/b](on: bool) -> void[br]
## Grey out the arrow without hiding it (a choice is still needed, or the room isn't done).[br]
## [b]Inputs:[/b][br]
## - [param on] (bool): true to make it clickable, false to grey it out[br]
## [b]Outputs:[/b] none.
func set_enabled(on: bool) -> void:
	disabled = not on
	_restyle()


## [b]set_waiting[/b](on: bool) -> void[br]
## Already pressed in co-op: dimmed, waiting for the other players to press theirs.[br]
## [b]Inputs:[/b][br]
## - [param on] (bool): true once this player has pressed it and others haven't yet[br]
## [b]Outputs:[/b] none.
func set_waiting(on: bool) -> void:
	_waiting = on
	tooltip_text = "Waiting for the other players..." if on else ("Back" if back else "Continue")
	_restyle()


## [b]_process[/b](delta: float) -> void[br]
## The idle pulse: while the forward arrow can be pressed and isn't hovered, it brightens and dims
## about once a second.[br]
## [b]Inputs:[/b][br]
## - [param delta] (float): seconds since the last frame[br]
## [b]Outputs:[/b] none.
func _process(delta: float) -> void:
	_t += delta
	if back or disabled or _waiting or _hovered:
		return
	var k := 0.5 + 0.5 * sin(_t * TAU * PULSE_HZ)
	self_modulate = PULSE_LOW.lerp(PULSE_TINT, k)


## [b]_restyle[/b]() -> void[br]
## Updates the arrow's tint and nudge from its state: dim when disabled or waiting, lit and nudged
## (forward, or back for the back arrow) when hovered; otherwise the forward arrow pulses (_process),
## even with keyboard focus (rooms give it focus so Enter presses it).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _restyle() -> void:
	var lit := _hovered and not disabled and not _waiting
	self_modulate = DIM if disabled or _waiting else (HOVER_TINT if lit else Color.WHITE)
	position.x = home.position.x + ((-2.0 if back else 2.0) if lit else 0.0)
