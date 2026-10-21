extends "res://scripts/qte/qte.gd"
## A marker sweeps across a bar; press when it is inside the zone.

const TRAVEL := 0.85  # bar widths per second at speed 1 (before Data.QTE_PACE)

var _t := 0.0
var _dir := 1.0
var _zone := 0.5
var _good := 0.12
var _perfect := 0.035
var _passes := 0
# Where the previous timing bar put its zone, so the next one lands somewhere visibly different.
static var _last_zone := -1.0


func _begin() -> void:
	hint = "Press SPACE / click when the marker is in the zone"
	_good = 0.12 / speed
	# The Perfect zone never spans more than Data.QTE_PERFECT_MAX seconds of marker travel.
	_perfect = minf(0.035 / speed, Data.QTE_PERFECT_MAX / 2.0 * TRAVEL * Data.QTE_PACE * speed)
	# Anywhere along the bar (zone fully on it), and at least a fifth of the bar away from last time.
	var edge := minf(_good + 0.02, 0.4)
	_zone = randf_range(edge, 1.0 - edge)
	for i in 8:
		if absf(_zone - _last_zone) >= 0.2:
			break
		_zone = randf_range(edge, 1.0 - edge)
	_last_zone = _zone
	_t = 0.0


func _tick(delta: float) -> void:
	_t += _dir * delta * TRAVEL * Data.QTE_PACE * speed
	if _t >= 1.0 or _t <= 0.0:
		_t = clampf(_t, 0.0, 1.0)
		_dir = -_dir
		_passes += 1
		if _passes >= 4:
			_finish(0)


func _qte_input(event: InputEvent) -> bool:
	if not is_confirm(event):
		return false
	var d := absf(_t - _zone)
	_finish(2 if d <= _perfect else (1 if d <= _good else 0))
	return true


func _draw_qte() -> void:
	var r := Rect2(AREA.position.x, AREA.position.y + 12, AREA.size.x, 16)
	draw_rect(r, COL_BG)
	draw_rect(Rect2(r.position.x + (_zone - _good) * r.size.x, r.position.y, _good * 2 * r.size.x, r.size.y), COL_GOOD)
	draw_rect(Rect2(r.position.x + (_zone - _perfect) * r.size.x, r.position.y, _perfect * 2 * r.size.x, r.size.y), COL_PERFECT)
	draw_rect(r, Color("8a80c0"), false, 1.0)
	var x := r.position.x + _t * r.size.x
	draw_rect(Rect2(x - 1.5, r.position.y - 5, 3, r.size.y + 10), Color.WHITE)
