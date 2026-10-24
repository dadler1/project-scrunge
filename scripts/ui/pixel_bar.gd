extends Control
## [b]pixel_bar.gd[/b]: A pixel-art bar in the restyle's look: a dark outline, a dark track, the
## fill with a lit top row and a shaded bottom row, faint ticks every `tick_step` (e.g. every 10
## HP), and "X/Y" drawn inside it. When the value drops, the lost part stays as a pale "damage
## trail" for a moment and then drains away; gains fill at once.
##
## [b]Relationships:[/b] extends Control; used by hero_strip.gd (Mana and Stamina) and combat_ui.gd
## (unit HP bars).[br]
## [b]Functions:[/b] _ready, set_values, _process, _draw.

const INK := Color("1a1626")
const TRACK := Color("120f22")
const TRAIL := Color(1.0, 0.96, 0.86, 0.85)
const TRAIL_HOLD := 0.35   # seconds the trail waits before draining
const TRAIL_DRAIN := 0.4   # seconds it takes to drain

var color := Color("d83a3a")
var tick_step := 0         # value between ticks (0: none)
var font_size := 7
var show_text := true
var max_value := 1
var value := 0
var _trail := 0.0          # where the damage trail ends (in value units)
var _hold := 0.0


## [b]_ready[/b]() -> void[br]
## Ignores the mouse and keeps the bar's minimum size.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## [b]set_values[/b](v: int, max_v: int) -> void[br]
## Sets the bar; a drop leaves a damage trail behind the fill.[br]
## [b]Inputs:[/b][br]
## - [param v] (int): the current value[br]
## - [param max_v] (int): the maximum value[br]
## [b]Outputs:[/b] none.
func set_values(v: int, max_v: int) -> void:
	max_value = maxi(1, max_v)
	if v < value and is_inside_tree():
		_trail = maxf(_trail, value)
		_hold = TRAIL_HOLD
	value = clampi(v, 0, max_value)
	if _trail < value:
		_trail = value
	queue_redraw()


## [b]_process[/b](delta: float) -> void[br]
## Drains the damage trail toward the current value and redraws while it moves.[br]
## [b]Inputs:[/b][br]
## - [param delta] (float): seconds since the last frame[br]
## [b]Outputs:[/b] none.
func _process(delta: float) -> void:
	if _trail <= value:
		return
	if _hold > 0.0:
		_hold -= delta
		return
	_trail = maxf(value, _trail - (max_value / TRAIL_DRAIN) * delta)
	queue_redraw()


## [b]_draw[/b]() -> void[br]
## Draws the outline, track, damage trail, fill with its lit and shaded rows, the ticks and the
## "X/Y" text.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw() -> void:
	var w := floorf(size.x)
	var h := floorf(size.y)
	draw_rect(Rect2(0, 0, w, h), INK)
	var inner := Rect2(1, 1, w - 2, h - 2)
	draw_rect(inner, TRACK)
	var fill_w := roundf(inner.size.x * float(value) / max_value)
	var trail_w := roundf(inner.size.x * _trail / max_value)
	if trail_w > fill_w:
		draw_rect(Rect2(inner.position.x + fill_w, inner.position.y, trail_w - fill_w, inner.size.y), TRAIL)
	if fill_w > 0:
		draw_rect(Rect2(inner.position, Vector2(fill_w, inner.size.y)), color)
		draw_rect(Rect2(inner.position, Vector2(fill_w, 1)), color.lightened(0.35))
		if inner.size.y >= 4:
			draw_rect(Rect2(inner.position.x, inner.end.y - 1, fill_w, 1), color.darkened(0.35))
	if tick_step > 0 and max_value > tick_step:
		var t := tick_step
		while t < max_value:
			var x := inner.position.x + roundf(inner.size.x * float(t) / max_value)
			var on_fill := x < inner.position.x + fill_w
			draw_rect(Rect2(x, inner.position.y + 1, 1, inner.size.y - 1),
				Color(color.darkened(0.45), 0.8) if on_fill else Color(1, 1, 1, 0.06))
			t += tick_step
	if show_text:
		var text := "%d/%d" % [value, max_value]
		var font := get_theme_default_font()
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		# Digits are about cap height (0.72 em for the default font): put that band in the middle.
		var pos := Vector2(roundf((w - tw) / 2.0), roundf((h + font_size * 0.72) / 2.0))
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
