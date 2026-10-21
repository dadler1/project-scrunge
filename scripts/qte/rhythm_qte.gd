extends "res://scripts/qte/qte.gd"
## Defense rhythm. Each hit of the enemy attack is a note that slides toward the strike line
## and lands on the attack's beat. Heavy attacks are big, slow notes; light ones are small.
##   Dodge / Combat Roll: press the arrow shown on the FIRST note as it lands (later notes
##     can't be dodged). Light attacks give a smaller window, heavy attacks a bigger one.
##   Rest: press SPACE on the FIRST note (the hit still lands in full).
##   Block / Shield Wall / Ward / Parry / Counter: press on every note. Pressing off-beat
##     fumbles the next note.
## The hero's DEF widens every window. `results` holds each note's quality (0 Miss, 1 Good,
## 2 Perfect). Emits beat(i) when a note reaches the line and judged(i, q) as it is scored, so
## the battlefield can animate the attacker and the hero in time with the minigame.

signal beat(index: int)
signal judged(index: int, quality: int)

const LEAD_IN := 0.55     # extra time before the first beat
const PX_PER_SEC := 150.0

var defense := "block"
var beats: Array = [1.0]
var force := "normal"
var def_stat := 0.0
var results: Array = []
var _times: Array = []
var _judged := 0          # notes judged so far
var _beat_sent := 0       # notes whose beat signal has fired
var _to_judge := 1        # dodges only judge the first note
var _first_only := false
var _arrow := false       # dodges: press the arrow shown on the note instead of SPACE
var _dir := ""
var _good := 0.14
var _perfect := 0.06
var _marks: Array = []    # [{"q", "t"}] result flashes at the strike line


func configure(defense_id: String, beat_list: Array, attack_force: String, hero_def: float) -> Control:
	defense = defense_id
	beats = beat_list
	force = attack_force
	def_stat = hero_def
	return self


func _begin() -> void:
	var d: Dictionary = Data.DEFENSES.get(defense, Data.DEFENSES.block)
	_first_only = d.get("first_only", false)
	_arrow = d.get("arrow", false)
	var widen := (1.0 + def_stat * Data.DEF_WINDOW_BONUS) / speed / Data.QTE_PACE
	if _arrow:
		widen *= Data.DODGE_FORCE_WINDOW.get(force, 1.0)
	_good = d.window[0] * widen
	# DEF widens Good, but Perfect never spans more than Data.QTE_PERFECT_MAX.
	_perfect = minf(d.window[1] * widen, Data.QTE_PERFECT_MAX / 2.0)
	# Notes come Data.QTE_PACE times faster (the attack's beats squeezed together).
	_times = beats.map(func(b): return (LEAD_IN + b) / Data.QTE_PACE)
	_to_judge = 1 if _first_only else _times.size()
	_dir = DIRS[randi() % 4]
	var n := _times.size()
	var hits := "%d hit%s" % [n, "" if n == 1 else "s"]
	if _arrow:
		hint = "Press the ARROW on the first note! (%s attack)" % force
	elif _first_only:
		hint = "Catch your breath: press SPACE on the first note"
	elif defense == "parry":
		hint = "Tight! Press SPACE exactly on every note (%s)" % hits
	else:
		hint = "Press SPACE on every note (%s)" % hits


func _autoplay() -> void:
	# Debug: --auto_delay=<seconds> holds autoplayed QTEs on screen (for screenshots).
	var delay := float(Net.args.get("auto_delay", "-1"))
	if delay < 0.0:
		# Play along in real time so the battlefield animations line up.
		for i in _times.size():
			await get_tree().create_timer(maxf(0.0, _times[i] - elapsed)).timeout
			if done or not is_inside_tree():
				return
			if i < _to_judge and _judged == i:
				var roll := randf()
				_judge(2 if roll < 0.25 else (1 if roll < 0.75 else 0))
		return
	await get_tree().create_timer(delay).timeout
	while not done and _judged < _to_judge:
		var roll := randf()
		_judge(2 if roll < 0.25 else (1 if roll < 0.75 else 0))


func _overall() -> int:
	if results.is_empty():
		return 0
	if _first_only:
		return results[0]
	var total := 0
	for r in results:
		total += r
	return int(round(float(total) / results.size()))


func _tick(_delta: float) -> void:
	while _beat_sent < _times.size() and elapsed >= _times[_beat_sent]:
		beat.emit(_beat_sent)
		_beat_sent += 1
	# Notes that pass the line unanswered are misses (autoplay with a hold delay excepted).
	var holding: bool = Net.autoplay and float(Net.args.get("auto_delay", "-1")) >= 0.0
	while not holding and _judged < _to_judge and elapsed > _times[_judged] + _good:
		_judge(0)
	if _judged >= _to_judge and elapsed > _times[-1] + 0.15 and not done:
		while results.size() < _times.size():
			results.append(0)
		_finish(_overall())


func _judge(q: int) -> void:
	results.append(q)
	Sfx.play(["qte_miss", "qte_good", "qte_perfect"][q])  # instant feedback on every note
	_marks.append({"q": q, "t": elapsed})
	judged.emit(_judged, q)
	_judged += 1


func _qte_input(event: InputEvent) -> bool:
	if _judged >= _to_judge:
		return false
	var t: float = _times[_judged]
	var dt := absf(elapsed - t)
	if _arrow:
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
	if _arrow:
		_result_text = ["HIT!", "DODGED", "DODGED!"][quality]
	elif _first_only:
		var gain: Array = Data.DEFENSES.get(defense, {}).get("stamina_gain", [0, 0, 0])
		_result_text = ["WINDED", "+%d" % gain[1], "+%d!" % gain[2]][quality]
		_result_icon = Art.sprite("i_stamina") if quality > 0 else null
	else:
		var landed := results.filter(func(r): return r > 0).size()
		_result_text = "%d/%d %s" % [landed, results.size(), "PERFECT!" if results.all(func(r): return r == 2) else "on beat"]
	_result_color = [Color("ff6b6b"), Color("7ee081"), COL_PERFECT][quality]
	queue_redraw()
	await get_tree().create_timer(0.55).timeout
	finished.emit(quality)


## Notes slide faster at a faster pace (same distance, less time).
func _px_per_sec() -> float:
	return PX_PER_SEC * Data.QTE_PACE


func _draw_qte() -> void:
	var lane := Rect2(AREA.position.x, AREA.position.y + 6, AREA.size.x, 28)
	draw_rect(lane, COL_BG)
	draw_rect(lane, Color("8a80c0"), false, 1.0)
	var strike_x := lane.position.x + 26.0
	var cy := lane.get_center().y
	# Strike line with Good/Perfect zones.
	var good_w := _good * _px_per_sec()
	var perf_w := _perfect * _px_per_sec()
	draw_rect(Rect2(strike_x - good_w, lane.position.y, good_w * 2, lane.size.y), Color(COL_GOOD, 0.45))
	draw_rect(Rect2(strike_x - perf_w, lane.position.y, perf_w * 2, lane.size.y), Color(COL_PERFECT, 0.45))
	draw_line(Vector2(strike_x, lane.position.y - 3), Vector2(strike_x, lane.end.y + 3), Color.WHITE, 1.0)
	for i in _times.size():
		if i < _judged:
			continue
		var x: float = strike_x + (_times[i] - elapsed) * _px_per_sec()
		if x > lane.end.x + 12:
			continue
		var r: float = {"heavy": 9.0, "normal": 6.5, "light": 5.0}.get(force, 6.5)
		var judged_note := not _first_only or i == 0
		var col := Color("ff8a5c") if force == "heavy" else Color("e0d8ff")
		if not judged_note:
			col = Color(0.5, 0.3, 0.35, 0.8)  # later hits can't be dodged
		draw_circle(Vector2(x, cy), r, Color.BLACK)
		draw_circle(Vector2(x, cy), r - 1.5, col)
		if _arrow and i == 0:
			draw_arrow(Vector2(x, cy), _dir, r - 2.0, Color("1b1830"))
	for m in _marks:
		var age: float = elapsed - m.t
		if age < 0.5:
			var c: Color = [Color("ff6b6b"), Color("7ee081"), COL_PERFECT][m.q]
			c.a = 1.0 - age / 0.5
			draw_arc(Vector2(strike_x, cy), 8.0 + age * 20.0, 0, TAU, 16, c, 2.0)
	var font := get_theme_default_font()
	var note := "%d hit%s - %s" % [_times.size(), "" if _times.size() == 1 else "s", force.to_upper()]
	if _arrow:
		note += " (dodge window %d%%)" % round(Data.DODGE_FORCE_WINDOW.get(force, 1.0) * 100)
	note += "   DEF %d widens timing" % int(def_stat)
	draw_string(font, Vector2(AREA.position.x, AREA.end.y + 8), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color("b0a8e0"))
