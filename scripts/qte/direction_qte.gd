extends "res://scripts/qte/qte.gd"
## Reaction test: wait for an arrow to appear, then press that direction fast.
## Pressing early or the wrong way is a Miss.

var count := 1
var rounds := 0  # if set, exactly this many arrows (defenses: one); else from the speed
var _round := 0
var _wait := 0.0
var _shown_at := -1.0
var _dir := ""
var _worst := 2


func _begin() -> void:
	hint = "Wait for the arrow... then press that direction!"
	count = rounds if rounds > 0 else (1 if speed >= 1.0 else 2)
	_next_round()


func _next_round() -> void:
	_wait = elapsed + randf_range(0.5, 1.2)
	_shown_at = -1.0
	_dir = DIRS[randi() % 4]


func _tick(_delta: float) -> void:
	if _shown_at < 0.0 and elapsed >= _wait:
		_shown_at = elapsed
	elif _shown_at >= 0.0 and elapsed - _shown_at > 0.75 / speed / Data.QTE_PACE:
		_finish(0)


func _qte_input(event: InputEvent) -> bool:
	var d := dir_of(event)
	if d == "":
		return false
	if _shown_at < 0.0 or d != _dir:
		_finish(0)
		return true
	var reaction := elapsed - _shown_at
	_worst = mini(_worst, 2 if reaction <= 0.38 / speed / Data.QTE_PACE else 1)
	_round += 1
	if _round >= count:
		_finish(_worst)
	else:
		_next_round()
	return true


func _draw_qte() -> void:
	var c := AREA.get_center()
	draw_rect(Rect2(c - Vector2(18, 18), Vector2(36, 36)), COL_BG)
	if _shown_at >= 0.0:
		draw_arrow(c, _dir, 15, COL_PERFECT)
	else:
		draw_string(get_theme_default_font(), c + Vector2(-20, 4), "...", HORIZONTAL_ALIGNMENT_CENTER, 40, 14, COL_TEXT)
