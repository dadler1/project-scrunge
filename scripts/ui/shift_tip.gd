extends Node
## [b]shift_tip.gd[/b]: Hover help for a button: one short line, and the full card while Shift is
## held (it swaps live as Shift goes down and up). It sits just above the button (below it when
## there's no room), so it never covers the button. ShiftTip.attach(button, brief, detail) replaces
## the built-in tooltip. brief: plain words ({mana} / {sta} / {hp} become icons). detail: RichTip
## markup, or "" for none.
##
## [b]Relationships:[/b] extends Node; attached to combat_ui.gd's action buttons; shows RichTip
## cards.[br]
## [b]Functions:[/b] attach, _ready, _exit_tree, _show, _shift_held, _input, _hide, _build,
## _shift_key, _process.

const RichTip = preload("res://scripts/ui/rich_tip.gd")
const GAP := 3.0

var brief := ""
var detail := ""
var _button: Control
var _layer: CanvasLayer
var _box: PanelContainer
var _shift := false
static var _shift_from_events := false  # shared by every tip: Shift as seen in input events


## [b]attach[/b](c: Control, brief_text: String, detail_text: String) -> void[br]
## Gives a button a ShiftTip (replacing its built-in tooltip).[br]
## [b]Inputs:[/b][br]
## - [param c] (Control): the button[br]
## - [param brief_text] (String): the one-line help (plain words, icons allowed)[br]
## - [param detail_text] (String) (optional, default ""): the full card (RichTip markup), or "" for
##   none[br]
## [b]Outputs:[/b] none.
static func attach(c: Control, brief_text: String, detail_text := "") -> void:
	c.tooltip_text = ""
	var t: Node = load("res://scripts/ui/shift_tip.gd").new()
	t.brief = brief_text
	t.detail = detail_text
	c.add_child(t)


## [b]_ready[/b]() -> void[br]
## Starts watching its button's hover.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	_button = get_parent()
	_button.mouse_entered.connect(_show)
	_button.mouse_exited.connect(_hide)
	set_process(false)


## [b]_exit_tree[/b]() -> void[br]
## Hides the tip when its button goes away.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _exit_tree() -> void:
	_hide()


## [b]_show[/b]() -> void[br]
## Shows the tip above its button (or below when there's no room) and keeps it in sync with
## Shift.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _show() -> void:
	if brief == "" and detail == "":
		return
	_hide()
	_layer = CanvasLayer.new()
	_layer.layer = 100  # over everything, like a tooltip
	_button.get_tree().root.add_child(_layer)
	_shift = _shift_held() and detail != ""
	_build()
	set_process(true)


## [b]_shift_held[/b]() -> bool[br]
## Whether Shift is held. Asked three ways, since any one of them can miss it on some setups: the
## key events this tip has seen, the Shift flag on mouse events, and Input's key state.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] bool: true while Shift is down
func _shift_held() -> bool:
	return _shift_from_events or Input.is_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_SHIFT)


## [b]_input[/b](event: InputEvent) -> void[br]
## Tracks Shift from key events (and modifiers on other events) and swaps the tip when it
## changes.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] none.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SHIFT or event is InputEventKey and event.physical_keycode == KEY_SHIFT:
		_shift_from_events = event.pressed
	elif event is InputEventWithModifiers:
		_shift_from_events = event.shift_pressed


## [b]_hide[/b]() -> void[br]
## Removes the tip.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _hide() -> void:
	set_process(false)
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_box = null


## [b]_build[/b]() -> void[br]
## Builds the tip's panel: the brief line, or the full card while Shift is held, plus the Shift
## keycap.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _build() -> void:
	if is_instance_valid(_box):
		_box.queue_free()
	_box = PanelContainer.new()
	_box.theme = Art.theme  # a CanvasLayer doesn't pass the root's theme down
	_box.theme_type_variation = "TooltipPanel"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.modulate.a = 0.0  # shown once it has its size and place (next frame)
	if _shift:
		_box.add_child(RichTip.build(detail, RichTip.WIDTH, true))
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var l := Art.rich_label(brief, 8)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		var w := ThemeDB.fallback_font.get_string_size(Art.words(brief), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		l.custom_minimum_size.x = minf(w + 4.0, 180.0)  # one line when it fits, wrapped when long
		row.add_child(l)
		if detail != "":
			row.add_child(_shift_key())
		_box.add_child(row)
	_layer.add_child(_box)
	for n in _box.find_children("*", "Control", true, false):
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE  # never steals the hover from the button


## [b]_shift_key[/b]() -> Control[br]
## A tiny "Shift" keycap: there's more to see while Shift is held.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] Control: the keycap control
func _shift_key() -> Control:
	var key := PanelContainer.new()
	var sb := Art.box(Color("2c2850"), Color("8a80c0"), 1, 2)
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	key.add_theme_stylebox_override("panel", sb)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key.add_child(Art.label("Shift", 6, Color("b0a8e0")))
	return key


## [b]_process[/b](_delta: float) -> void[br]
## Hides the tip if its button vanished, and swaps it when Shift changes.[br]
## [b]Inputs:[/b][br]
## - [param _delta] (float): seconds since the last frame (unused)[br]
## [b]Outputs:[/b] none.
func _process(_delta: float) -> void:
	if not is_instance_valid(_button) or not _button.is_visible_in_tree():
		_hide()
		return
	var shift := _shift_held() and detail != ""
	if shift != _shift:
		_shift = shift
		_build()
	if not is_instance_valid(_box):
		return
	_box.reset_size()
	# Above the button's whole group (a menu grid, a row), so it covers none of its neighbours either.
	var r := _button.get_global_rect()
	var group: Control = _button.get_parent() if _button.get_parent() is Container else _button
	var top := minf(r.position.y, group.get_global_rect().position.y)
	var view := _button.get_viewport_rect().size
	var s := _box.size
	var y := top - s.y - GAP
	if y < 2.0:
		y = maxf(r.end.y, group.get_global_rect().end.y) + GAP
	_box.position = Vector2(clampf(r.position.x, 2.0, view.x - s.x - 2.0), y)
	_box.modulate.a = 1.0
