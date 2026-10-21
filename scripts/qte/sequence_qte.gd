extends "res://scripts/qte/qte.gd"
## Enter a short sequence of arrow keys before time runs out. One mistake = Miss.

var _seq: Array = []
var _index := 0
var _limit := 3.0


func _begin() -> void:
	hint = "Type the arrows (arrow keys / WASD) before time runs out"
	var n := 4 if speed < 1.15 else 5
	for i in n:
		_seq.append(DIRS[randi() % 4])
	_limit = 3.2 / speed / Data.QTE_PACE


func _tick(_delta: float) -> void:
	if elapsed >= _limit:
		_finish(0)


func _qte_input(event: InputEvent) -> bool:
	var d := dir_of(event)
	if d == "":
		return false
	if d != _seq[_index]:
		_finish(0)
		return true
	_index += 1
	if _index >= _seq.size():
		_finish(2 if elapsed <= _limit * 0.5 else 1)
	return true


func _draw_qte() -> void:
	var spacing := AREA.size.x / _seq.size()
	for i in _seq.size():
		var c := Vector2(AREA.position.x + spacing * (i + 0.5), AREA.position.y + 14)
		draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), COL_BG)
		var col := COL_GOOD if i < _index else (COL_PERFECT if i == _index else COL_TEXT)
		draw_arrow(c, _seq[i], 8, col)
	var frac := clampf(1.0 - elapsed / _limit, 0.0, 1.0)
	var bar := Rect2(AREA.position.x, AREA.end.y - 4, AREA.size.x, 4)
	draw_rect(bar, COL_BG)
	var half_mark := bar.position.x + bar.size.x * 0.5
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, 4)), COL_PERFECT if frac > 0.5 else COL_GOOD)
	draw_line(Vector2(half_mark, bar.position.y - 2), Vector2(half_mark, bar.end.y + 2), Color.WHITE)
