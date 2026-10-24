extends "res://scripts/qte/qte.gd"
## [b]direction_qte.gd[/b]: Reaction test: wait for an arrow to appear, then press that direction
## fast. Pressing early or the wrong way is a Miss.
##
## [b]Relationships:[/b] extends res://scripts/qte/qte.gd; a QTE (extends qte.gd) for the spike pit,
## dodging and quickness checks.[br]
## [b]Functions:[/b] _begin, _next_round, _tick, _qte_input, _draw_qte.

var count := 1
var rounds := 0  # if set, exactly this many arrows (defenses: one); else from the speed
var _round := 0
var _wait := 0.0
var _shown_at := -1.0
var _dir := ""
var _worst := 2
var _parried := true  # every arrow so far answered inside the parry sliver


## [b]_begin[/b]() -> void[br]
## Sets how many arrows come (rounds, or one or two from the speed) and starts the first wait.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _begin() -> void:
	hint = "Wait for the arrow... then press that direction!"
	count = rounds if rounds > 0 else (1 if speed >= 1.0 else 2)
	_next_round()


## [b]_next_round[/b]() -> void[br]
## Picks the next arrow's direction and when it appears (0.5 to 1.2 seconds from now).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _next_round() -> void:
	_wait = elapsed + randf_range(0.5, 1.2)
	_shown_at = -1.0
	_dir = DIRS[randi() % 4]


## [b]_tick[/b](_delta: float) -> void[br]
## Shows the arrow once its wait is over; leaving it unanswered too long is a Miss.[br]
## [b]Inputs:[/b][br]
## - [param _delta] (float): seconds since the last frame (the clock uses elapsed)[br]
## [b]Outputs:[/b] none.
func _tick(_delta: float) -> void:
	if _shown_at < 0.0 and elapsed >= _wait:
		_shown_at = elapsed
	elif _shown_at >= 0.0 and elapsed - _shown_at > 0.75 / speed / Data.QTE_PACE:
		_finish(0)


## [b]_qte_input[/b](event: InputEvent) -> bool[br]
## An arrow key: before the arrow or the wrong way is a Miss; the right way is Perfect if quick,
## Good if slower (the worst round counts), and a Parry (defenses) if every arrow was answered within
## the first sliver of the Perfect window.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] bool: true when it was an arrow key
func _qte_input(event: InputEvent) -> bool:
	var d := dir_of(event)
	if d == "":
		return false
	if _shown_at < 0.0 or d != _dir:
		_finish(0)
		return true
	var reaction := elapsed - _shown_at
	var perfect_window := 0.38 / speed / Data.QTE_PACE
	_worst = mini(_worst, 2 if reaction <= perfect_window else 1)
	_parried = _parried and reaction <= perfect_window * parry_share("direction")
	_round += 1
	if _round >= count:
		_finish(PARRY if _parried and _worst == 2 and parry else _worst)
	else:
		_next_round()
	return true


## [b]_draw_qte[/b]() -> void[br]
## Draws the waiting dots or the arrow to press.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _draw_qte() -> void:
	var c := AREA.get_center()
	draw_rect(Rect2(c - Vector2(18, 18), Vector2(36, 36)), COL_BG)
	if _shown_at >= 0.0:
		draw_arrow(c, _dir, 15, COL_PERFECT)
		if parry and elapsed - _shown_at <= 0.38 / speed / Data.QTE_PACE * parry_share("direction"):
			draw_rect(Rect2(c - Vector2(19, 19), Vector2(38, 38)), PARRY_COLOR, false, 2.0)  # parry now!
	else:
		draw_string(get_theme_default_font(), c + Vector2(-20, 4), "...", HORIZONTAL_ALIGNMENT_CENTER, 40, 14, COL_TEXT)
