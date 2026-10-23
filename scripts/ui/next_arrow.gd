extends TextureButton
## The forward arrow that moves on to the next thing (it replaces Continue, Done and Start Run): a
## curved arrow in the bottom-right corner of every screen. Hovering lights it up and nudges it
## forward. While waiting for other players it dims and says so. Screens connect `pressed`.

const RECT := Rect2(612, 332, 24, 24)  # the same corner on every screen, mirroring the portrait
const HOVER_TINT := Color(1.35, 1.3, 1.0)
const DIM := Color(1, 1, 1, 0.3)

var _waiting := false
var _hovered := false


func _ready() -> void:
	position = RECT.position
	size = RECT.size
	pivot_offset = RECT.size / 2.0
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	texture_normal = Art.sprite("hud_next")
	tooltip_text = "Continue"
	mouse_entered.connect(func(): _hovered = true; _restyle())
	mouse_exited.connect(func(): _hovered = false; _restyle())
	focus_entered.connect(_restyle)
	focus_exited.connect(_restyle)
	_restyle()


## Grey out the arrow without hiding it (a choice is still needed, or the room isn't done).
func set_enabled(on: bool) -> void:
	disabled = not on
	_restyle()


## Already pressed in co-op: dimmed, waiting for the other players to press theirs.
func set_waiting(on: bool) -> void:
	_waiting = on
	tooltip_text = "Waiting for the other players..." if on else "Continue"
	_restyle()


func _restyle() -> void:
	var lit := (_hovered or has_focus()) and not disabled and not _waiting
	self_modulate = DIM if disabled or _waiting else (HOVER_TINT if lit else Color.WHITE)
	position.x = RECT.position.x + (2.0 if lit else 0.0)
