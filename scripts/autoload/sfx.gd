extends Node
## Sound effects: Sfx.play("slash") plays res://assets/sounds/slash.wav. Add or replace a sound by
## dropping in a WAV with that name (the current ones are retro bleeps, 16-bit 22 kHz mono).

const SOUND_DIR := "res://assets/sounds/"
const VOICES := 8          # sounds that can overlap
const VOLUME_DB := -8.0

var _streams := {}  # id -> AudioStream (null: no such sound), loaded on first play
var _players: Array = []
var _next := 0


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


## Play a sound (slightly varied in pitch so repeats don't sound identical). An unknown or empty
## id plays nothing.
func play(id: String, pitch := 1.0) -> void:
	var s := stream(id)
	if s == null:
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = s
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


func stream(id: String) -> AudioStream:
	if not _streams.has(id):
		var path := SOUND_DIR + id + ".wav"
		_streams[id] = load(path) if id != "" and ResourceLoader.exists(path) else null
	return _streams[id]
