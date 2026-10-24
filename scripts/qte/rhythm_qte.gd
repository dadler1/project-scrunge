extends "res://scripts/qte/qte.gd"
## [b]rhythm_qte.gd[/b]: Defense rhythm. Each hit of the enemy attack is a note that slides toward
## the strike line and lands on the attack's beat; press CLICK as each one lands. Heavy attacks are
## big notes with a wider window, light ones small with a tighter one, and the hero's DEF widens
## every window. Pressing off-beat fumbles the next note. `results` holds each hit's grade (0 Miss,
## 1 Hit, 2 Perfect, 3 Parry: the tightest sliver of the Perfect window, when `parry` is on). Emits
## beat(i) when a note reaches the line and judged(i, q) as it is graded, so the battlefield can
## animate the attacker and the hero in time with the minigame.
##
## [b]Relationships:[/b] extends res://scripts/qte/qte.gd; a QTE (extends qte.gd) for every defense;
## built by combat_ui.gd, which listens to beat and judged to animate the attacker and the hero.[br]
## [b]Functions:[/b] configure, _begin, _autoplay, _auto_grade, _overall, _tick, _judge, _qte_input,
## _finish, _px_per_sec, _draw_qte.

signal beat(index: int)
signal judged(index: int, quality: int)

const LEAD_IN := 0.55     # extra time before the first beat
const PX_PER_SEC := 150.0

var beats: Array = [1.0]
var force := "normal"
var def_stat := 0.0
var results: Array = []
var _times: Array = []
var _judged := 0          # notes judged so far
var _beat_sent := 0       # notes whose beat signal has fired
var _good := 0.14
var _perfect := 0.06
var _marks: Array = []    # [{"q", "t"}] result flashes at the strike line


## [b]configure[/b](beat_list: Array, attack_force: String, hero_def: float) -> Control[br]
## Sets the attack's beats, its force and the hero's DEF before the QTE starts.[br]
## [b]Inputs:[/b][br]
## - [param beat_list] (Array): when each hit lands, in seconds[br]
## - [param attack_force] (String): light, normal or heavy[br]
## - [param hero_def] (float): the defending hero's DEF[br]
## [b]Outputs:[/b] Control: the QTE itself, for chaining
func configure(beat_list: Array, attack_force: String, hero_def: float) -> Control:
	beats = beat_list
	force = attack_force
	def_stat = hero_def
	return self


## [b]_begin[/b]() -> void[br]
## Works out the Hit and Perfect windows (wider for heavy attacks and more DEF; Perfect capped) and
## when each note lands.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _begin() -> void:
	var widen: float = Data.DEFENSE_FORCE_WINDOW.get(force, 1.0) * (1.0 + def_stat * Data.DEF_WINDOW_BONUS) / speed / Data.QTE_PACE
	_good = Data.DEFENSE_WINDOW[0] * widen
	# DEF widens the Hit window, but Perfect never spans more than Data.QTE_PERFECT_MAX.
	_perfect = minf(Data.DEFENSE_WINDOW[1] * widen, Data.QTE_PERFECT_MAX / 2.0)
	# Notes come Data.QTE_PACE times faster (the attack's beats squeezed together).
	_times = beats.map(func(b): return (LEAD_IN + b) / Data.QTE_PACE)
	var n := _times.size()
	hint = "CLICK as each hit lands (%d hit%s)" % [n, "" if n == 1 else "s"]


## [b]_autoplay[/b]() -> void[br]
## Autoplay tests: grades each note at random as its beat comes (or all at once after
## --auto_delay).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _autoplay() -> void:
	# Debug: --auto_delay=<seconds> holds autoplayed QTEs on screen (for screenshots).
	var delay := float(Net.args.get("auto_delay", "-1"))
	if delay < 0.0:
		# Play along in real time so the battlefield animations line up.
		for i in _times.size():
			await get_tree().create_timer(maxf(0.0, _times[i] - elapsed)).timeout
			if done or not is_inside_tree():
				return
			if _judged == i:
				_judge(_auto_grade())
		return
	await get_tree().create_timer(delay).timeout
	while not done and _judged < _times.size():
		_judge(_auto_grade())


## [b]_auto_grade[/b]() -> int[br]
## Autoplay tests: a random grade for one note (25% Perfect, 50% Hit, 25% Miss; some Perfects are
## Parries when parrying is on).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] int: the grade
func _auto_grade() -> int:
	var roll := randf()
	if parry and roll < 0.08:
		return PARRY
	return 2 if roll < 0.25 else (1 if roll < 0.75 else 0)


## [b]_overall[/b]() -> int[br]
## The defense's overall result: the notes' grades averaged and rounded.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] int: 0, 1 or 2 (0 with no notes)
func _overall() -> int:
	if results.is_empty():
		return 0
	var total := 0
	for r in results:
		total += mini(r, 2)  # a Parry counts as a Perfect here
	return int(round(float(total) / results.size()))


## [b]_tick[/b](_delta: float) -> void[br]
## Sends beat for notes reaching the line, marks notes that passed it unplayed as Misses, and
## finishes after the last one.[br]
## [b]Inputs:[/b][br]
## - [param _delta] (float): seconds since the last frame (unused)[br]
## [b]Outputs:[/b] none.
func _tick(_delta: float) -> void:
	while _beat_sent < _times.size() and elapsed >= _times[_beat_sent]:
		beat.emit(_beat_sent)
		_beat_sent += 1
	# Notes that pass the line unanswered are misses (autoplay with a hold delay excepted).
	var holding: bool = Net.autoplay and float(Net.args.get("auto_delay", "-1")) >= 0.0
	while not holding and _judged < _times.size() and elapsed > _times[_judged] + _good:
		_judge(0)
	if _judged >= _times.size() and elapsed > _times[-1] + 0.15 and not done:
		while results.size() < _times.size():
			results.append(0)
		_finish(_overall())


## [b]_judge[/b](q: int) -> void[br]
## Grades the next note and tells the battlefield (judged).[br]
## [b]Inputs:[/b][br]
## - [param q] (int): the grade: 0 Miss, 1 Hit, 2 Perfect, 3 Parry[br]
## [b]Outputs:[/b] none.
func _judge(q: int) -> void:
	results.append(q)
	Sfx.play(RESULT_SOUND[q])  # instant feedback on every note
	_marks.append({"q": q, "t": elapsed})
	judged.emit(_judged, q)
	_judged += 1


## [b]_qte_input[/b](event: InputEvent) -> bool[br]
## A click grades the next note by how far off its beat it is.[br]
## [b]Inputs:[/b][br]
## - [param event] (InputEvent): the input event[br]
## [b]Outputs:[/b] bool: true when it was a click
func _qte_input(event: InputEvent) -> bool:
	if _judged >= _times.size():
		return false
	var t: float = _times[_judged]
	var dt := absf(elapsed - t)
	if not is_confirm(event):
		return false
	if dt <= _perfect * parry_share("rhythm"):
		_judge(PARRY)
	else:
		_judge(2 if dt <= _perfect else (1 if dt <= _good else 0))
	return true


## [b]_finish[/b](quality: int) -> void[br]
## Ends the defense: shows how many notes landed ("PERFECT!" when all were Perfect), then emits
## finished.[br]
## [b]Inputs:[/b][br]
## - [param quality] (int): the overall result (see _overall)[br]
## [b]Outputs:[/b] none.
func _finish(quality: int) -> void:
	if done:
		return
	done = true
	var landed := results.filter(func(r): return r > 0).size()
	var parries := results.filter(func(r): return r == PARRY).size()
	_result_text = "%d/%d %s" % [landed, results.size(), "PERFECT!" if results.all(func(r): return r >= 2) else "on beat"]
	_result_color = RESULT_COLOR[quality]
	if parries > 0:
		_result_text = "PARRY! " + _result_text if parries == results.size() else _result_text + " (%d parried)" % parries
		_result_color = PARRY_COLOR
		Sfx.play("parry")
	queue_redraw()
	await get_tree().create_timer(0.55).timeout
	finished.emit(quality)


## [b]_px_per_sec[/b]() -> float[br]
## Notes slide faster at a faster pace (same distance, less time).[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] float: pixels per second the notes slide at
func _px_per_sec() -> float:
	return PX_PER_SEC * Data.QTE_PACE


## [b]_draw_qte[/b]() -> void[br]
## Draws the lane, the strike line, the notes (big for heavy hits, small for light ones) and the
## grade flashes.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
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
	if parry:
		var parry_w := maxf(1.5, perf_w * parry_share("rhythm"))  # never hidden under the strike line
		draw_rect(Rect2(strike_x - parry_w, lane.position.y, parry_w * 2, lane.size.y), PARRY_COLOR)
	draw_line(Vector2(strike_x, lane.position.y - 3), Vector2(strike_x, lane.end.y + 3), Color.WHITE, 1.0)
	for i in _times.size():
		if i < _judged:
			continue
		var x: float = strike_x + (_times[i] - elapsed) * _px_per_sec()
		if x > lane.end.x + 12:
			continue
		var r: float = {"heavy": 9.0, "normal": 6.5, "light": 5.0}.get(force, 6.5)
		var col := Color("ff8a5c") if force == "heavy" else Color("e0d8ff")
		draw_circle(Vector2(x, cy), r, Color.BLACK)
		draw_circle(Vector2(x, cy), r - 1.5, col)
	for m in _marks:
		var age: float = elapsed - m.t
		if age < 0.5:
			var c: Color = RESULT_COLOR[m.q]
			c.a = 1.0 - age / 0.5
			draw_arc(Vector2(strike_x, cy), 8.0 + age * 20.0, 0, TAU, 16, c, 2.0)
	var font := get_theme_default_font()
	var note := "%d hit%s - %s   DEF %d widens timing" % [_times.size(), "" if _times.size() == 1 else "s", force.to_upper(), int(def_stat)]
	draw_string(font, Vector2(AREA.position.x, AREA.end.y + 8), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color("b0a8e0"))
