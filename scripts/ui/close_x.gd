extends Control
## [b]close_x.gd[/b]: The big "X" that closes a menu (it replaces Close buttons). Hovering it makes
## it glow: a soft halo behind it and a brighter X. Screens connect `pressed`.
##
## [b]Relationships:[/b] extends Control; used by inventory.gd (the Bag), which connects its pressed
## signal.[br]
## [b]Functions:[/b] _ready, _gui_input, _process, _draw.

signal pressed

const SIZE := Vector2(28, 28)
const GLOW := Color(1.0, 0.85, 0.45)
const HOVER_TINT := Color(1.4, 1.3, 1.05)

var _hovered := false
var _t := 0.0


## [b]_ready[/b]() -> void[br]
## Sizes the X and hooks up hover.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tooltip_text = "Close"
	mouse_entered.connect(func(): _hovered = true; queue_redraw())
	mouse_exited.connect(func(): _hovered = false; queue_redraw())


## [b]_gui_input[/b](event: InputEvent) -> void[br]
## A left click closes.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] none.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()


## [b]_process[/b](delta: float) -> void[br]
## Keeps the glow breathing while hovered.[br]
## [b]Inputs:[/b][br]
## - [param delta] (float): seconds since the last frame[br]
## [b]Outputs:[/b] none.
func _process(delta: float) -> void:
	_t += delta
	if _hovered:
		queue_redraw()


## [b]_draw[/b]() -> void[br]
## Draws the halo (while hovered) and the X.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw() -> void:
	var mid := size / 2.0
	if _hovered:
		var pulse := 0.85 + 0.15 * sin(_t * 6.0)
		for k in 4:
			draw_circle(mid, size.x * (0.62 - k * 0.12), Color(GLOW, 0.09 * pulse))
	draw_texture_rect(Art.sprite("hud_close"), Rect2(Vector2.ZERO, size), false, HOVER_TINT if _hovered else Color.WHITE)
