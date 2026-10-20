extends "res://scripts/qte/qte.gd"
## Defense rhythm. Each hit of the enemy attack is a note that slides toward the strike line
## and lands on the attack's beat. Heavy attacks are big, slow notes.
##   Dodge: press the arrow shown on the FIRST note as it lands (later notes can't be dodged).
##   Block / Parry / Counter: press on every note. Pressing off-beat fumbles the next note.
## `results` holds the quality of each note (0 Miss, 1 Good, 2 Perfect).

const LEAD_IN := 0.55     # extra time before the first beat
const PX_PER_SEC := 150.0

var defense := "block"
var beats: Array = [1.0]
var heavy := false
var results: Array = []
var _times: Array = []
var _judged := 0          # notes judged so far
var _to_judge := 1        # dodge only judges the first note
var _dir := ""
var _good := 0.14
var _perfect := 0.06
var _marks: Array = []    # [{"x", "q", "t"}] result flashes at the strike line


func configure(defense_id: String, beat_list: Array, is_heavy: bool) -> Control:
	defense = defense_id
	beats = beat_list
	heavy = is_heavy
	return self


func _begin() -> void:
	var window: Array = Data.DEFENSES.get(defense, Data.DEFENSES.block).window
	_good = window[0] / speed
	_perfect = window[1] / speed
	_times = beats.map(func(b): return LEAD_IN + b)
	_to_judge = 1 if defense == "dodge" else _times.size()
	_dir = DIRS[randi() % 4]
	match defense:
		"dodge": hint = "Press the ARROW on the first note as it hits the line!"
		"block": hint = "Press SPACE on every note (%d hit%s)" % [_times.size(), "" if _times.size() == 1 else "s"]
		"parry": hint = "Tight! Press SPACE exactly on every note"
		"counter": hint = "Press SPACE on every note to strike back"


func _autoplay() -> void:
	# Debug: --auto_delay=<seconds> holds autoplayed QTEs on screen (for screenshots).
	await get_tree().create_timer(float(Net.args.get("auto_delay", randf_range(0.4, 0.9)))).timeout
	if done:
		return
	results = []
	for i in _times.size():
		var roll := randf()
		results.append(2 if roll < 0.25 else (1 if roll < 0.75 else 0))
	_finish(_overall())


func _overall() -> int:
	if results.is_empty():
		return 0
	if defense == "dodge":
		return results[0]
	var total := 0
	for r in results:
		total += r
	return int(round(float(total) / results.size()))


func _tick(_delta: float) -> void:
	# Notes that pass the line unanswered are misses.
	while _judged < _to_judge and elapsed > _times[_judged] + _good:
		_judge(0)
	if _judged >= _to_judge and elapsed > _times[-1] + 0.15 and not done:
		while results.size() < _times.size():
			results.append(0)
		_finish(_overall())


func _judge(q: int) -> void:
	results.append(q)
	_marks.append({"q": q, "t": elapsed})
	_judged += 1


func _qte_input(event: InputEvent) -> bool:
	if _judged >= _to_judge:
		return false
	var t: float = _times[_judged]
	var dt := absf(elapsed - t)
	if defense == "dodge":
		var d := dir_of(event)
		if d == "":
			return false
		_judge(0 if d != _dir or dt > _good else (2 if dt <= _perfect else 1))
		return true
	if not is_confirm(event):
		return false
	_judge(2 if dt <= _perfect else (1 if dt <= _good else 0))
	return true


func _finish(quality: int) -> void:
	if done:
		return
	done = true
	if defense == "dodge":
		_result_text = ["HIT!", "DODGED", "DODGED!"][quality]
	else:
		var landed := results.filter(func(r): return r > 0).size()
		_result_text = "%d/%d %s" % [landed, results.size(), "PERFECT!" if results.all(func(r): return r == 2) else "on beat"]
	_result_color = [Color("ff6b6b"), Color("7ee081"), COL_PERFECT][quality]
	queue_redraw()
	await get_tree().create_timer(0.55).timeout
	finished.emit(quality)


func _draw_qte() -> void:
	var lane := Rect2(AREA.position.x, AREA.position.y + 6, AREA.size.x, 28)
	draw_rect(lane, COL_BG)
	draw_rect(lane, Color("8a80c0"), false, 1.0)
	var strike_x := lane.position.x + 26.0
	var cy := lane.get_center().y
	# Strike line with Good/Perfect zones.
	var good_w := _good * PX_PER_SEC
	var perf_w := _perfect * PX_PER_SEC
	draw_rect(Rect2(strike_x - good_w, lane.position.y, good_w * 2, lane.size.y), Color(COL_GOOD, 0.45))
	draw_rect(Rect2(strike_x - perf_w, lane.position.y, perf_w * 2, lane.size.y), Color(COL_PERFECT, 0.45))
	draw_line(Vector2(strike_x, lane.position.y - 3), Vector2(strike_x, lane.end.y + 3), Color.WHITE, 1.0)
	for i in _times.size():
		if i < _judged:
			continue
		var x: float = strike_x + (_times[i] - elapsed) * PX_PER_SEC
		if x > lane.end.x + 12:
			continue
		var r := 9.0 if heavy else 6.0
		var dodgeable := defense != "dodge" or i == 0
		var col := Color("ff8a5c") if heavy else Color("e0d8ff")
		if not dodgeable:
			col = Color(0.5, 0.3, 0.35, 0.8)  # later hits can't be dodged
		draw_circle(Vector2(x, cy), r, Color.BLACK)
		draw_circle(Vector2(x, cy), r - 1.5, col)
		if defense == "dodge" and i == 0:
			draw_arrow(Vector2(x, cy), _dir, r - 2.0, Color("1b1830"))
	for m in _marks:
		var age: float = elapsed - m.t
		if age < 0.5:
			var c: Color = [Color("ff6b6b"), Color("7ee081"), COL_PERFECT][m.q]
			c.a = 1.0 - age / 0.5
			draw_arc(Vector2(strike_x, cy), 8.0 + age * 20.0, 0, TAU, 16, c, 2.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(AREA.position.x, AREA.end.y + 8), "%d hit%s%s" % [_times.size(), "" if _times.size() == 1 else "s",
		"  HEAVY" if heavy else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("b0a8e0"))
