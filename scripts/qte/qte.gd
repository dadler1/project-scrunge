extends Control
## Base class for quick-time events. Subclasses implement _begin(), _qte_input() and _draw_qte().
## Emits finished(quality) with 0 = Miss, 1 = Good, 2 = Perfect.

signal finished(quality: int)

const SIZE := Vector2(280, 96)
const AREA := Rect2(20, 34, 240, 40)  # drawing area for the mechanic
const DIRS := ["up", "right", "down", "left"]
const COL_BG := Color("120f22")
const COL_GOOD := Color("2e7d32")
const COL_PERFECT := Color("f1c40f")
const COL_TEXT := Color("eeeaff")
const STAGE_SCALE := 1.5  # QTEs are shown this much bigger, over a darkened screen (see stage())
const STAGE_DIM := Color(0, 0, 0, 0.6)

var speed := 1.0
var caption := ""
var hint := ""
var hint_override := ""  # replaces the QTE's own instructions (defenses word them their own way)
var done := false
var elapsed := 0.0
var _result_text := ""
var _result_color := Color.WHITE
var _result_icon: Texture2D = null  # drawn after the result text (e.g. the stamina bauble)


## Puts a QTE on `layer` (a full-screen Control): STAGE_SCALE bigger, centered horizontally in the
## lower half of the screen, over a dark backdrop that also keeps clicks off the screen behind it.
## The backdrop goes away with the QTE. Things that should stay lit (the hero playing it, the
## monster attacking) are raised over the backdrop by the caller (combat_ui).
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


func setup(qte_speed: float, qte_caption: String) -> Control:
	speed = qte_speed
	caption = qte_caption
	return self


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


func _autoplay() -> void:
	await get_tree().create_timer(float(Net.args.get("auto_delay", randf_range(0.3, 0.8)))).timeout
	if not done:
		var roll := randf()
		_finish(2 if roll < 0.3 else (1 if roll < 0.8 else 0))


func _process(delta: float) -> void:
	if done:
		return
	elapsed += delta
	_tick(delta)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if done or not is_visible_in_tree():
		return
	if event is InputEventKey and (not event.pressed or event.echo):
		return
	if event is InputEventMouseButton and not event.pressed:
		return
	if _qte_input(event):
		get_viewport().set_input_as_handled()


func _finish(quality: int) -> void:
	if done:
		return
	done = true
	_result_text = ["MISS", "GOOD", "PERFECT!"][quality]
	Sfx.play(["qte_miss", "qte_good", "qte_perfect"][quality])
	_result_color = [Color("ff6b6b"), Color("7ee081"), COL_PERFECT][quality]
	queue_redraw()
	await get_tree().create_timer(0.55).timeout
	finished.emit(quality)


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

func is_confirm(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.button_index == MOUSE_BUTTON_LEFT
	#if event is InputEventKey:
		#return event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_Z, KEY_J]
	return false


func dir_of(event: InputEvent) -> String:
	if not event is InputEventKey:
		return ""
	match event.keycode:
		KEY_UP, KEY_W: return "up"
		KEY_DOWN, KEY_S: return "down"
		KEY_LEFT, KEY_A: return "left"
		KEY_RIGHT, KEY_D: return "right"
	return ""


func draw_arrow(center: Vector2, dir: String, radius: float, color: Color) -> void:
	var angle: float = {"up": -PI / 2, "right": 0.0, "down": PI / 2, "left": PI}[dir]
	var pts := PackedVector2Array()
	for a in [0.0, 2.5, -2.5]:
		pts.append(center + Vector2.from_angle(angle + a) * radius)
	draw_colored_polygon(pts, color)


# ----- overridables

func _begin() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _qte_input(_event: InputEvent) -> bool:
	return false


func _draw_qte() -> void:
	pass
