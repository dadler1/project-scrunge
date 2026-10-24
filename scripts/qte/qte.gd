extends Control
## [b]qte.gd[/b]: Base class for quick-time events. Subclasses implement _begin(), _qte_input() and
## _draw_qte(). Emits finished(quality) with 0 = Miss, 1 = Good, 2 = Perfect, or (defenses with
## `parry` on) 3 = Parry: the sharpest sliver of a Perfect (Data.PARRY_SHARE), shown in PARRY_COLOR.
##
## [b]Relationships:[/b] extends Control; base class of timing_qte.gd, sequence_qte.gd, mash_qte.gd,
## direction_qte.gd and rhythm_qte.gd; staged by combat_ui.gd and event_base.gd, which wait for its
## finished signal; plays Sfx sounds.[br]
## [b]Functions:[/b] stage, setup, _ready, _autoplay, _process, _input, _finish, _draw, is_confirm,
## dir_of, draw_arrow, parry_share, _begin, _tick, _qte_input, _draw_qte.

signal finished(quality: int)

const SIZE := Vector2(280, 96)
const AREA := Rect2(20, 34, 240, 40)  # drawing area for the mechanic
const DIRS := ["up", "right", "down", "left"]
const COL_BG := Color("120f22")
const COL_GOOD := Color("2e7d32")
const COL_PERFECT := Color("f1c40f")
const COL_TEXT := Color("eeeaff")
const PARRY := 3
const PARRY_COLOR := Color("8fe3ff")
const RESULT_TEXT := ["MISS", "GOOD", "PERFECT!", "PARRY!"]
const RESULT_SOUND := ["qte_miss", "qte_good", "qte_perfect", "parry"]
const RESULT_COLOR := [Color("ff6b6b"), Color("7ee081"), COL_PERFECT, PARRY_COLOR]
const STAGE_SCALE := 1.5  # QTEs are shown this much bigger, over a darkened screen (see stage())
const STAGE_DIM := Color(0, 0, 0, 0.6)

var speed := 1.0
var caption := ""
var hint := ""
var hint_override := ""  # replaces the QTE's own instructions (defenses word them their own way)
var parry := false  # a defense: the sharpest sliver of its Perfect is a Parry (3)
var done := false
var elapsed := 0.0
var _result_text := ""
var _result_color := Color.WHITE
var _result_icon: Texture2D = null  # drawn after the result text (e.g. the stamina bauble)


## [b]stage[/b](q: Control, layer: Control) -> void[br]
## Puts a QTE on `layer` (a full-screen Control): STAGE_SCALE bigger, centered horizontally in the
## lower half of the screen, over a dark backdrop that also keeps clicks off the screen behind it.
## The backdrop goes away with the QTE. Things that should stay lit (the hero playing it, the
## monster attacking) are raised over the backdrop by the caller (combat_ui).[br]
## [b]Inputs:[/b][br]
## - [param q] (Control): the QTE to show[br]
## - [param layer] (Control): the full-screen Control to show it on[br]
## [b]Outputs:[/b] none.
static func stage(q: Control, layer: Control) -> void:
	var dim := ColorRect.new()
	dim.color = STAGE_DIM
	dim.position = Vector2.ZERO
	dim.size = Vector2(640, 360)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	q.scale = Vector2.ONE * STAGE_SCALE
	q.position = Vector2(roundf((640.0 - SIZE.x * STAGE_SCALE) / 2.0), 360.0 - SIZE.y * STAGE_SCALE - 6.0)
	q.z_index = 2  # over the backdrop and anything raised above it
	layer.add_child(q)
	q.tree_exiting.connect(dim.queue_free)


## [b]setup[/b](qte_speed: float, qte_caption: String) -> Control[br]
## Sets the QTE's speed and caption before it's added to the scene.[br]
## [b]Inputs:[/b][br]
## - [param qte_speed] (float): how much faster (or slower) than normal it runs[br]
## - [param qte_caption] (String): the text shown above it (what's being played for)[br]
## [b]Outputs:[/b] Control: the QTE itself, for chaining
func setup(qte_speed: float, qte_caption: String) -> Control:
	speed = qte_speed
	caption = qte_caption
	return self


## [b]_ready[/b]() -> void[br]
## Sizes the QTE, takes focus, starts the mechanic (_begin) and, in autoplay tests, plays it
## automatically.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = MOUSE_FILTER_STOP
	focus_mode = FOCUS_ALL
	_begin()
	if hint_override != "":
		hint = hint_override
	if Net.autoplay:
		_autoplay()


## [b]_autoplay[/b]() -> void[br]
## Autoplay tests: after a short wait, finishes with a random result (30% Perfect, 50% Good, 20%
## Miss; a defense parries 10% of the time instead of some Perfects).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _autoplay() -> void:
	await get_tree().create_timer(float(Net.args.get("auto_delay", randf_range(0.3, 0.8)))).timeout
	if not done:
		var roll := randf()
		if parry and roll < 0.1:
			_finish(PARRY)
			return
		_finish(2 if roll < 0.3 else (1 if roll < 0.8 else 0))


## [b]_process[/b](delta: float) -> void[br]
## Counts time and lets the mechanic update (_tick) until it's done.[br]
## [b]Inputs:[/b][br]
## - [param delta] (float): seconds since the last frame[br]
## [b]Outputs:[/b] none.
func _process(delta: float) -> void:
	if done:
		return
	elapsed += delta
	_tick(delta)
	queue_redraw()


## [b]_input[/b](event: InputEvent) -> void[br]
## Passes key presses and clicks to the mechanic (_qte_input), and swallows the ones it uses.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] none.
func _input(event: InputEvent) -> void:
	if done or not is_visible_in_tree():
		return
	if event is InputEventKey and (not event.pressed or event.echo):
		return
	if event is InputEventMouseButton and not event.pressed:
		return
	if _qte_input(event):
		get_viewport().set_input_as_handled()


## [b]_finish[/b](quality: int) -> void[br]
## Ends the QTE with a result: shows MISS / GOOD / PERFECT! / PARRY! with its sound, then emits
## finished.[br]
## [b]Inputs:[/b][br]
## - [param quality] (int): the result: 0 Miss, 1 Good, 2 Perfect, 3 Parry[br]
## [b]Outputs:[/b] none.
func _finish(quality: int) -> void:
	if done:
		return
	done = true
	_result_text = RESULT_TEXT[quality]
	Sfx.play(RESULT_SOUND[quality])
	_result_color = RESULT_COLOR[quality]
	queue_redraw()
	await get_tree().create_timer(0.55).timeout
	finished.emit(quality)


## [b]_draw[/b]() -> void[br]
## Draws the QTE's frame, caption and hint, the mechanic (_draw_qte) and, once done, the result.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color("1b1830"))
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color("f1c40f"), false, 2.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(10, 16), caption, HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 20, 11, COL_PERFECT)
	draw_string(font, Vector2(10, 29), hint, HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 20, 8, Color("b0a8e0"))
	_draw_qte()
	if done:
		draw_rect(Rect2(AREA.position - Vector2(4, 4), AREA.size + Vector2(8, 8)), Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(0, AREA.get_center().y + 7), _result_text, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 20, _result_color)
		if _result_icon:
			var w := font.get_string_size(_result_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_texture_rect(_result_icon, Rect2(Vector2((SIZE.x + w) / 2.0 + 4, AREA.get_center().y - 8), Vector2(16, 16)), false)


# ----- helpers for subclasses

## [b]is_confirm[/b](event: InputEvent) -> bool[br]
## Whether an input is the QTE's "press" (a left click).[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] bool: true for a left click
func is_confirm(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.button_index == MOUSE_BUTTON_LEFT
	#if event is InputEventKey:
		#return event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_Z, KEY_J]
	return false


## [b]dir_of[/b](event: InputEvent) -> String[br]
## Which direction an input is (arrow keys or WASD).[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] String: "up", "right", "down", "left", or "" for anything else
func dir_of(event: InputEvent) -> String:
	if not event is InputEventKey:
		return ""
	match event.keycode:
		KEY_UP, KEY_W: return "up"
		KEY_DOWN, KEY_S: return "down"
		KEY_LEFT, KEY_A: return "left"
		KEY_RIGHT, KEY_D: return "right"
	return ""


## [b]draw_arrow[/b](center: Vector2, dir: String, radius: float, color: Color) -> void[br]
## Draws a filled triangle arrow pointing a direction.[br]
## [b]Inputs:[/b][br]
## - [param center] (Vector2): where it's drawn[br]
## - [param dir] (String): up, right, down or left[br]
## - [param radius] (float): its size[br]
## - [param color] (Color): its colour[br]
## [b]Outputs:[/b] none.
func draw_arrow(center: Vector2, dir: String, radius: float, color: Color) -> void:
	var angle: float = {"up": -PI / 2, "right": 0.0, "down": PI / 2, "left": PI}[dir]
	var pts := PackedVector2Array()
	for a in [0.0, 2.5, -2.5]:
		pts.append(center + Vector2.from_angle(angle + a) * radius)
	draw_colored_polygon(pts, color)


## [b]parry_share[/b](kind: String) -> float[br]
## How much of the Perfect counts as a Parry for this kind of minigame (0 when parrying is off).[br]
## [b]Inputs:[/b][br]
## - [param kind] (String): timing, rhythm, mash, direction or sequence[br]
## [b]Outputs:[/b] float: the share (Data.PARRY_SHARE), or 0
func parry_share(kind: String) -> float:
	return Data.PARRY_SHARE.get(kind, 0.0) if parry else 0.0


# ----- overridables

## [b]_begin[/b]() -> void[br]
## Override: sets the mechanic up when the QTE starts.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _begin() -> void:
	pass


## [b]_tick[/b](_delta: float) -> void[br]
## Override: updates the mechanic each frame.[br]
## [b]Inputs:[/b][br]
## - [param _delta] (float): seconds since the last frame[br]
## [b]Outputs:[/b] none.
func _tick(_delta: float) -> void:
	pass


## [b]_qte_input[/b](_event: InputEvent) -> bool[br]
## Override: handles a key press or click.[br]
## [b]Inputs:[/b][br]
## - [param _event] (InputEvent): the input event (unused here)[br]
## [b]Outputs:[/b] bool: true if the mechanic used the input
func _qte_input(_event: InputEvent) -> bool:
	return false


## [b]_draw_qte[/b]() -> void[br]
## Override: draws the mechanic in AREA.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw_qte() -> void:
	pass
