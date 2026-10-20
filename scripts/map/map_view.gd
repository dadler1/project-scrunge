extends Control
## Draws the floor map from Run.map: paths, room badges, the party's trail and players' votes.
## Purely presentational; map.gd feeds it votes and handles what a click means.

signal node_pressed(id: int)
signal node_hovered(id: int)

const BADGE := 24.0
const BOSS_BADGE := 40.0

var reachable: Array = []
var votes := {}        # peer id -> node id
var peer_colors := {}  # peer id -> Color
var interactive := false
var chosen := -1
var _buttons := {}     # node id -> NodeButton
var _t := 0.0


func rebuild() -> void:
	for b in _buttons.values():
		b.queue_free()
	_buttons.clear()
	for n in Run.map:
		var b := NodeButton.new()
		b.view = self
		b.node = n
		var s := BOSS_BADGE if n.type == "boss" else BADGE
		b.size = Vector2(s, s)
		b.position = node_pos(n) - b.size / 2.0
		b.pressed.connect(func(): node_pressed.emit(n.id))
		b.hovered.connect(func(): node_hovered.emit(n.id))
		add_child(b)
		_buttons[n.id] = b
	refresh()


func refresh() -> void:
	reachable = Run.reachable()
	for id in _buttons:
		var b: NodeButton = _buttons[id]
		b.focus_mode = FOCUS_ALL if interactive and reachable.has(id) else FOCUS_NONE
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND if interactive and reachable.has(id) else CURSOR_ARROW
		b.queue_redraw()
	queue_redraw()


func focus_first_reachable() -> void:
	for id in reachable:
		if _buttons.has(id) and interactive:
			_buttons[id].grab_focus.call_deferred()
			return


func node_pos(n: Dictionary) -> Vector2:
	return Vector2(n.x * size.x, (1.0 - n.y) * size.y)


func _process(delta: float) -> void:
	_t += delta
	for id in reachable:
		if _buttons.has(id):
			_buttons[id].queue_redraw()


func _draw() -> void:
	var trail := {}
	var prev := -1
	for id in Run.visited:
		if prev >= 0:
			trail[Vector2i(prev, id)] = true
		prev = id
	for n in Run.map:
		var a := node_pos(n)
		for nid in n.next:
			var m := Run.node(nid)
			var b := node_pos(m)
			var color := Color("4a4470")
			var width := 1.0
			if trail.has(Vector2i(n.id, nid)):
				color = Color("f1c40f")
				width = 2.0
			elif n.id == Run.map_node and reachable.has(nid):
				color = Color("d8d0ff")
			_dashed(a, b, color, width)
	# The party marker stands next to the room it is in.
	var here := Run.current_node()
	if not here.is_empty() and not Run.heroes.is_empty():
		var tex := Art.sprite(Run.heroes[0]["class"])
		var p := node_pos(here) + Vector2(-34, -10)
		draw_texture_rect(tex, Rect2(p, Vector2(16, 16)), false)


func _dashed(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var dir := b - a
	var length := dir.length()
	if length < 1.0:
		return
	dir /= length
	# Leave a gap around the badges.
	var start := 13.0
	var stop := length - 13.0
	var d := start
	while d < stop:
		draw_line(a + dir * d, a + dir * minf(d + 4.0, stop), color, width)
		d += 7.0


class NodeButton extends Control:
	signal pressed
	signal hovered

	var view: Control
	var node: Dictionary

	func _ready() -> void:
		mouse_entered.connect(func(): hovered.emit())
		focus_entered.connect(func(): hovered.emit())
		tooltip_text = ""

	func _is_reachable() -> bool:
		return view.reachable.has(node.id)

	func _gui_input(event: InputEvent) -> void:
		if not view.interactive or not _is_reachable():
			return
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
				or event.is_action_pressed("ui_accept"):
			accept_event()
			pressed.emit()

	func _draw() -> void:
		var c := size / 2.0
		var r := size.x / 2.0 - 1.0
		var type_color: Color = Art.node_color(node.type)
		var visited: bool = Run.visited.has(node.id)
		var here: bool = Run.map_node == node.id
		var reach := _is_reachable()
		var past: bool = node.row <= Run.current_node().get("row", -1) and not here
		draw_circle(c, r, Color("120f22"))
		var ring := type_color.darkened(0.45)
		if reach:
			var pulse := 0.5 + 0.5 * sin(view._t * 5.0)
			ring = type_color.lerp(Color.WHITE, 0.3 * pulse)
		elif here:
			ring = Color("f1c40f")
		draw_arc(c, r, 0, TAU, 32, ring, 2.0 if (reach or here) else 1.0)
		if reach:
			var glow := Color(1, 0.9, 0.4, 0.25 + 0.2 * sin(view._t * 5.0))
			draw_arc(c, r + 2.5, 0, TAU, 32, glow, 1.5)
		if has_focus() and view.interactive:
			draw_arc(c, r + 4.0, 0, TAU, 32, Color("f1c40f"), 1.0)
		var tex: Texture2D = Art.node_icon(node.type, Run.floor_num)
		var icon_size := Vector2(32, 32) if node.type == "boss" else Vector2(22, 22)
		var mod := Color.WHITE
		if past and not visited:
			mod = Color(0.35, 0.35, 0.45, 0.6)
		elif visited and not here:
			mod = Color(0.6, 0.6, 0.7, 0.8)
		draw_texture_rect(tex, Rect2(c - icon_size / 2.0, icon_size), false, mod)
		if visited and not here:
			# Check mark on rooms the party already cleared.
			draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-1, 4), c + Vector2(6, -5)]), Color("f1c40f"), 2.0)
		if view.chosen == node.id:
			draw_arc(c, r + 1.0, 0, TAU, 32, Color.WHITE, 3.0)
		# Vote pips under the badge.
		var voters: Array = []
		for peer in view.votes:
			if view.votes[peer] == node.id:
				voters.append(peer)
		voters.sort()
		for i in voters.size():
			var px := c.x - voters.size() * 3.0 + i * 6.0
			draw_rect(Rect2(px, size.y - 3.0, 5, 5), view.peer_colors.get(voters[i], Color.WHITE))
			draw_rect(Rect2(px, size.y - 3.0, 5, 5), Color.BLACK, false, 1.0)
