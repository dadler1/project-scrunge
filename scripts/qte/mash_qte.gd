extends "res://scripts/qte/qte.gd"
## [b]mash_qte.gd[/b]: Mash CLICK to fill the meter before time runs out. Only CLICK counts: clicks
## and the other confirm keys don't, so the meter can't be filled faster by mashing two inputs at
## once.
##
## [b]Relationships:[/b] extends res://scripts/qte/qte.gd; a QTE (extends qte.gd) for Iron Will, the
## cave-in and strength checks.[br]
## [b]Functions:[/b] _begin, _tick, _qte_input, _draw_qte.

const DURATION := 2.2  # seconds at Data.QTE_PACE 1
var _presses := 0
var _target := 12


## [b]_begin[/b]() -> void[br]
## Sets how many clicks fill the meter (more when it's faster).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _begin() -> void:
	hint = "MASH!"
	_target = int(round(11 * speed))


## [b]_tick[/b](_delta: float) -> void[br]
## Runs the clock: when time is up, a full meter is Perfect, 60% or more Good, less a Miss.[br]
## [b]Inputs:[/b][br]
## - [param _delta] (float): seconds since the last frame (the clock uses elapsed)[br]
## [b]Outputs:[/b] none.
func _tick(_delta: float) -> void:
	if elapsed >= DURATION / Data.QTE_PACE:
		var ratio := float(_presses) / _target
		_finish(2 if ratio >= 1.0 else (1 if ratio >= 0.6 else 0))


## [b]_qte_input[/b](event: InputEvent) -> bool[br]
## A left click adds to the meter (filling it is Perfect at once, a Parry if it's quick enough);
## nothing else counts.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] bool: true when it was a left click
func _qte_input(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	_presses += 1
	if _presses >= _target:
		# Filled within the first part of the time (Data.PARRY_SHARE) it's a Parry.
		_finish(PARRY if elapsed <= DURATION / Data.QTE_PACE * parry_share("mash") else 2)
	return true


## [b]_draw_qte[/b]() -> void[br]
## Draws the meter (red, then green past the 60% mark, gold when full) and the time left.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw_qte() -> void:
	var r := Rect2(AREA.position.x, AREA.position.y + 6, AREA.size.x, 18)
	draw_rect(r, COL_BG)
	var frac := clampf(float(_presses) / _target, 0.0, 1.0)
	draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), COL_PERFECT if frac >= 1.0 else (COL_GOOD if frac >= 0.6 else Color("c0392b")))
	var good_x := r.position.x + r.size.x * 0.6
	draw_line(Vector2(good_x, r.position.y - 2), Vector2(good_x, r.end.y + 2), Color.WHITE)
	draw_rect(r, Color("8a80c0"), false, 1.0)
	var t := clampf(1.0 - elapsed / (DURATION / Data.QTE_PACE), 0.0, 1.0)
	draw_rect(Rect2(AREA.position.x, AREA.end.y - 4, AREA.size.x * t, 3), Color("b0a8e0"))
	if parry:
		# The time left while a full meter still parries, lit on the timer.
		var share := parry_share("mash")
		if t > 1.0 - share:
			draw_rect(Rect2(AREA.position.x + AREA.size.x * (1.0 - share), AREA.end.y - 5, AREA.size.x * (t - (1.0 - share)), 5), PARRY_COLOR)
		var px := AREA.position.x + AREA.size.x * (1.0 - share)
		draw_line(Vector2(px, AREA.end.y - 7), Vector2(px, AREA.end.y + 1), PARRY_COLOR)
