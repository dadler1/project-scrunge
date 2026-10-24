extends RichTextLabel
## [b]speech_text.gd[/b]: Words a creature says, written beside it (no bubble): the letters type out
## with a little voice blip, move in the speaker's style while shown, then fade. Add it next to the
## speaker and call say(). Styles (Data's "voice" on a speaker): "goo", gross and wiggly (slimes,
## goblins, the Mire King): wobbly letters that droop and drip. More styles (a robot's vibrating
## text...) slot into STYLES later; a style that isn't there yet speaks as "goo".
##
## [b]Relationships:[/b] extends RichTextLabel; used by event_base.gd (event speakers), combat_ui.gd
## (talking monsters) and shop_event.gd (the merchant); plays Sfx blips; holds the inner class
## _Goo.[br]
## [b]Functions:[/b] _init, say, _process.

const STYLES := {
	"goo": {"color": Color("c6ee86"), "outline": Color("1a2a10"), "cps": 26.0, "blip": "talk_goo", "every": 2},
}
const FADE := 0.6

var _style: Dictionary = STYLES.goo
var _shown := 0.0      # letters typed so far
var _left := 0.0       # seconds before it fades (after typing); < 0: stays
var _blips := 0


## [b]_init[/b]() -> void[br]
## Sets the label up for animated speech (BBCode, sized to its text, ignores the mouse) and installs
## the goo effect.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _init() -> void:
	bbcode_enabled = true
	fit_content = true
	scroll_active = false
	autowrap_mode = TextServer.AUTOWRAP_WORD
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	install_effect(_Goo.new())


## [b]say[/b](text: String, style: String, hold: float, width: float) -> void[br]
## Say text in a style for `hold` seconds after it's typed out (0 or less: until freed). width:
## where the words wrap.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): what's said[br]
## - [param style] (String) (optional, default "goo"): the speaker's voice (a STYLES key; unknown
##   ones use goo)[br]
## - [param hold] (float) (optional, default 3.5): seconds it stays after typing out (0 or less:
##   until freed)[br]
## - [param width] (float) (optional, default 150.0): where the words wrap[br]
## [b]Outputs:[/b] none.
func say(text: String, style := "goo", hold := 3.5, width := 150.0) -> void:
	_style = STYLES.get(style, STYLES.goo)
	custom_minimum_size.x = width
	size.x = width
	add_theme_font_size_override("normal_font_size", 9)
	add_theme_color_override("default_color", _style.color)
	add_theme_color_override("font_outline_color", _style.outline)
	add_theme_constant_override("outline_size", 3)
	self.text = text.replace("[", "[lb]")  # no [goo] wiggle for now (too much); _Goo stays installed for later
	visible_characters = 0
	_shown = 0.0
	_left = hold if hold > 0.0 else -1.0
	_blips = 0
	modulate.a = 1.0


## [b]_process[/b](delta: float) -> void[br]
## Types the line out letter by letter with a voice blip every few letters, then counts down and
## fades it out.[br]
## [b]Inputs:[/b][br]
## - [param delta] (float): seconds since the last frame[br]
## [b]Outputs:[/b] none.
func _process(delta: float) -> void:
	var total := get_total_character_count()
	if visible_characters >= 0 and visible_characters < total:
		_shown += delta * float(_style.cps)
		visible_characters = mini(int(_shown), total)
		var n := visible_characters / int(_style.every)
		if n > _blips:
			_blips = n
			Sfx.play(_style.blip, randf_range(0.85, 1.2))
		if visible_characters >= total:
			visible_characters = -1  # all of it
		return
	if _left < 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		modulate.a = maxf(0.0, modulate.a - delta / FADE)
		if modulate.a <= 0.0:
			queue_free()


## [b]_Goo[/b]: The [goo] text effect: each letter wobbles on its own beat, now and then sags and
## drips down, and its colour sloshes between sickly greens.
##
## [b]Relationships:[/b] extends RichTextEffect; installed by the script on every SpeechText.[br]
## [b]Functions:[/b] _process_custom_fx.
class _Goo extends RichTextEffect:
	var bbcode := "goo"

	## [b]_process_custom_fx[/b](fx: CharFXTransform) -> bool[br]
	## Moves and tints one letter for this frame.[br]
	## [b]Inputs:[/b][br]
	## - [param fx] (CharFXTransform): the letter being drawn (its offset, colour and timing)[br]
	## [b]Outputs:[/b] bool: true, so the letter is drawn
	func _process_custom_fx(fx: CharFXTransform) -> bool:
		var t := fx.elapsed_time
		var i := float(fx.relative_index)
		var droop := maxf(0.0, sin(t * 1.1 + i * 2.9) - 0.82) * 14.0  # an occasional drip
		fx.offset = Vector2(sin(t * 3.1 + i * 1.7) * 0.7, sin(t * 4.3 + i * 0.9) * 1.6 + droop)
		var slosh := 0.5 + 0.5 * sin(t * 2.0 + i * 0.6)
		fx.color = fx.color.lerp(Color(0.55, 0.85, 0.3, fx.color.a), 0.25 * slosh)
		return true
