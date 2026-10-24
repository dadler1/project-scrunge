extends Control
## [b]room_dots.gd[/b]: Floor progress as a row of small circles: one per room (filled = cleared,
## ringed = the room the party is in or about to pick, dim = still to come), then a larger skull
## circle for the boss. Hover a circle for which room it is. Used on the door screen and in combat.
##
## [b]Relationships:[/b] extends Control; used by path.gd (the door screen) and combat_ui.gd (the
## top-right HUD).[br]
## [b]Functions:[/b] _init, _process, _center, _draw, _get_tooltip.

const DOT := 3.5        # room circle radius
const BOSS := 5.5       # boss circle radius
const GAP := 3.0        # space between circles
const CLEARED := Color("f1c40f")
const UPCOMING := Color("3a3560")
const BOSS_COL := Color("c0392b")

## Index of the current room (0-based); Data.FLOOR_STEPS means the boss.
var current := 0:
	set(v):
		current = v
		queue_redraw()


## [b]_init[/b]() -> void[br]
## Sets the size from the number of rooms and lets the mouse hover the circles.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _init() -> void:
	var w := Data.FLOOR_STEPS * (DOT * 2.0 + GAP) + BOSS * 2.0
	custom_minimum_size = Vector2(w, BOSS * 2.0 + 2.0)
	mouse_filter = MOUSE_FILTER_STOP
	tooltip_text = "Floor progress"  # the real text comes from _get_tooltip


## [b]_process[/b](_delta: float) -> void[br]
## Redraws every frame so the current room's ring pulses.[br]
## [b]Inputs:[/b][br]
## - [param _delta] (float): seconds since the last frame (unused)[br]
## [b]Outputs:[/b] none.
func _process(_delta: float) -> void:
	queue_redraw()  # the current room's ring pulses


## [b]_center[/b](i: int) -> Vector2[br]
## Where circle i is drawn.[br]
## [b]Inputs:[/b][br]
## - [param i] (int): the room's index (Data.FLOOR_STEPS is the boss)[br]
## [b]Outputs:[/b] Vector2: the circle's centre, in this control's coordinates
func _center(i: int) -> Vector2:
	var y := size.y / 2.0
	if i < Data.FLOOR_STEPS:
		return Vector2(DOT + i * (DOT * 2.0 + GAP), y)
	return Vector2(Data.FLOOR_STEPS * (DOT * 2.0 + GAP) + BOSS, y)


## [b]_draw[/b]() -> void[br]
## Draws a circle per room (filled when cleared, ringed for the current one, dim for the rest) and
## the boss's skull circle.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw() -> void:
	var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 250.0)
	for i in Data.FLOOR_STEPS:
		var c := _center(i)
		if i < current:
			draw_circle(c, DOT, CLEARED)
		elif i == current:
			draw_circle(c, DOT, UPCOMING)
			draw_arc(c, DOT, 0, TAU, 16, Color(1, 0.95, 0.7, pulse), 1.5)
		else:
			draw_circle(c, DOT, UPCOMING)
	# Boss: a bigger circle with a tiny skull.
	var b := _center(Data.FLOOR_STEPS)
	var here := current >= Data.FLOOR_STEPS
	draw_circle(b, BOSS, BOSS_COL if here else BOSS_COL.darkened(0.55))
	if here:
		draw_arc(b, BOSS, 0, TAU, 20, Color(1, 0.8, 0.8, pulse), 1.5)
	var skull := Color("f5f5f5") if here else Color("b0a8c0")
	draw_rect(Rect2(b + Vector2(-2.5, -3), Vector2(5, 4)), skull)
	draw_rect(Rect2(b + Vector2(-1.5, 1), Vector2(3, 2)), skull)
	draw_rect(Rect2(b + Vector2(-1.5, -2), Vector2(1, 1)), Color.BLACK)
	draw_rect(Rect2(b + Vector2(0.5, -2), Vector2(1, 1)), Color.BLACK)


## [b]_get_tooltip[/b](at: Vector2) -> String[br]
## Which room the circle under the mouse is.[br]
## [b]Inputs:[/b][br]
## - [param at] (Vector2): the mouse position, in this control's coordinates[br]
## [b]Outputs:[/b] String: the room's name, or "" off the circles
func _get_tooltip(at: Vector2) -> String:
	for i in Data.FLOOR_STEPS + 1:
		var r := BOSS if i == Data.FLOOR_STEPS else DOT
		if at.distance_to(_center(i)) <= r + GAP / 2.0:
			var what := "Boss" if i == Data.FLOOR_STEPS else "Room %d" % (i + 1)
			var state := "cleared" if i < current else ("you are here" if i == current else "to come")
			return "%s (%s)" % [what, state]
	return "Floor progress"
