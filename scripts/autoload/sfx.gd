extends Node
## [b]sfx.gd[/b]: Sound effects: Sfx.play("slash") plays res://assets/sounds/slash.wav. Add or
## replace a sound by dropping in a WAV with that name (the current ones are retro bleeps, 16-bit 22
## kHz mono).
##
## [b]Relationships:[/b] extends Node; autoload used wherever a sound plays (combat_ui.gd, the QTEs,
## speech_text.gd, shop_event.gd...).[br]
## [b]Functions:[/b] _ready, play, stream.

const SOUND_DIR := "res://assets/sounds/"
const VOICES := 8          # sounds that can overlap
const VOLUME_DB := -8.0

var _streams := {}  # id -> AudioStream (null: no such sound), loaded on first play
var _players: Array = []
var _next := 0


## [b]_ready[/b]() -> void[br]
## Creates the pool of audio players that sounds share.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.volume_db = VOLUME_DB
		add_child(p)
		_players.append(p)
	# Load every sound up front, so the first play of each is instant.
	for f in ResourceLoader.list_directory(SOUND_DIR):
		if f.get_extension() == "wav":
			stream(f.get_basename())


## [b]play[/b](id: String, pitch: float) -> void[br]
## Play a sound (slightly varied in pitch so repeats don't sound identical). An unknown or empty id
## plays nothing.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the sound's name (its WAV file without .wav)[br]
## - [param pitch] (float) (optional, default 1.0): the pitch multiplier[br]
## [b]Outputs:[/b] none.
func play(id: String, pitch := 1.0) -> void:
	var s := stream(id)
	if s == null:
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = s
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


## [b]stream[/b](id: String) -> AudioStream[br]
## The sound's audio, loaded once and kept.[br]
## [b]Inputs:[/b][br]
## - [param id] (String): the sound's name[br]
## [b]Outputs:[/b] AudioStream: the AudioStream, or null when there's no such file
func stream(id: String) -> AudioStream:
	if not _streams.has(id):
		var path := SOUND_DIR + id + ".wav"
		_streams[id] = load(path) if id != "" and ResourceLoader.exists(path) else null
	return _streams[id]
