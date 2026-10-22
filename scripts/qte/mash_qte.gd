extends "res://scripts/qte/qte.gd"
## Mash CLICK to fill the meter before time runs out. Only CLICK counts: clicks and the other
## confirm keys don't, so the meter can't be filled faster by mashing two inputs at once.

const DURATION := 2.2  # seconds at Data.QTE_PACE 1
var _presses := 0
var _target := 12


func _begin() -> void:
	hint = "MASH!"
	_target = int(round(11 * speed))


func _tick(_delta: float) -> void:
	if elapsed >= DURATION / Data.QTE_PACE:
		var ratio := float(_presses) / _target
		_finish(2 if ratio >= 1.0 else (1 if ratio >= 0.6 else 0))


func _qte_input(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	_presses += 1
	if _presses >= _target:
		_finish(2)
	return true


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
