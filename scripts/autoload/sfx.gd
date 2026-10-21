extends Node
## Retro sound effects, synthesized at startup (no audio files): Sfx.play("slash").
## Each sound is a few layers (tone sweeps and noise bursts) mixed into a 16-bit AudioStreamWAV.

const RATE := 22050
const VOICES := 8          # sounds that can overlap
const VOLUME_DB := -8.0

# A layer: wave (square | saw | tri | sine | noise), f0 -> f1 Hz sweep, dur and at (seconds),
# vol, decay (how fast it fades: 1 = linear-ish, higher = punchier), lp (noise smoothing 0..1,
# higher = duller), vib (vibrato Hz, for shimmer).
const SOUNDS := {
	# Weapon attacks
	"slash": [{"wave": "noise", "dur": 0.12, "vol": 0.5, "decay": 3.0, "lp": 0.2},
		{"wave": "saw", "f0": 900, "f1": 300, "dur": 0.12, "vol": 0.25, "decay": 2.0}],
	"smash": [{"wave": "noise", "dur": 0.22, "vol": 0.6, "decay": 3.0, "lp": 0.75},
		{"wave": "sine", "f0": 140, "f1": 45, "dur": 0.25, "vol": 0.7, "decay": 2.0}],
	"arrow": [{"wave": "noise", "dur": 0.1, "vol": 0.35, "decay": 2.0, "lp": 0.1},
		{"wave": "tri", "f0": 1400, "f1": 700, "dur": 0.1, "vol": 0.3, "decay": 1.5}],
	# Spells
	"magic": [{"wave": "sine", "f0": 500, "f1": 1300, "dur": 0.28, "vol": 0.4, "decay": 1.5, "vib": 30},
		{"wave": "square", "f0": 1000, "f1": 1600, "dur": 0.2, "vol": 0.1, "decay": 2.0, "at": 0.05}],
	"fire": [{"wave": "noise", "dur": 0.4, "vol": 0.55, "decay": 1.5, "lp": 0.85},
		{"wave": "saw", "f0": 220, "f1": 70, "dur": 0.35, "vol": 0.3, "decay": 2.0}],
	"frost": [{"wave": "tri", "f0": 1600, "f1": 2400, "dur": 0.2, "vol": 0.3, "decay": 2.0},
		{"wave": "sine", "f0": 2600, "f1": 2600, "dur": 0.08, "vol": 0.2, "decay": 3.0, "at": 0.1},
		{"wave": "sine", "f0": 3200, "f1": 3200, "dur": 0.08, "vol": 0.2, "decay": 3.0, "at": 0.17}],
	"poison": [{"wave": "square", "f0": 320, "f1": 180, "dur": 0.25, "vol": 0.2, "decay": 1.5, "vib": 18},
		{"wave": "noise", "dur": 0.15, "vol": 0.2, "decay": 2.0, "lp": 0.6, "at": 0.08}],
	# Friendly effects
	"heal": [{"wave": "sine", "f0": 523, "f1": 523, "dur": 0.1, "vol": 0.35, "decay": 1.5},
		{"wave": "sine", "f0": 659, "f1": 659, "dur": 0.1, "vol": 0.35, "decay": 1.5, "at": 0.08},
		{"wave": "sine", "f0": 784, "f1": 784, "dur": 0.18, "vol": 0.35, "decay": 1.5, "at": 0.16}],
	"buff": [{"wave": "square", "f0": 392, "f1": 392, "dur": 0.08, "vol": 0.15, "decay": 1.5},
		{"wave": "square", "f0": 523, "f1": 523, "dur": 0.08, "vol": 0.15, "decay": 1.5, "at": 0.07},
		{"wave": "square", "f0": 784, "f1": 784, "dur": 0.14, "vol": 0.15, "decay": 1.5, "at": 0.14}],
	"debuff": [{"wave": "square", "f0": 600, "f1": 600, "dur": 0.08, "vol": 0.15, "decay": 1.5},
		{"wave": "square", "f0": 450, "f1": 450, "dur": 0.08, "vol": 0.15, "decay": 1.5, "at": 0.07},
		{"wave": "square", "f0": 300, "f1": 250, "dur": 0.16, "vol": 0.15, "decay": 1.5, "at": 0.14}],
	"summon": [{"wave": "saw", "f0": 150, "f1": 500, "dur": 0.4, "vol": 0.25, "decay": 1.2, "vib": 12}],
	# Getting hit
	"hit": [{"wave": "noise", "dur": 0.07, "vol": 0.5, "decay": 3.0, "lp": 0.4},
		{"wave": "square", "f0": 220, "f1": 110, "dur": 0.08, "vol": 0.25, "decay": 2.0}],
	"hit_heavy": [{"wave": "noise", "dur": 0.15, "vol": 0.6, "decay": 2.5, "lp": 0.6},
		{"wave": "square", "f0": 160, "f1": 60, "dur": 0.18, "vol": 0.35, "decay": 2.0}],
	"death": [{"wave": "square", "f0": 420, "f1": 60, "dur": 0.45, "vol": 0.25, "decay": 1.2}],
	# Evasions and defenses
	"dodge": [{"wave": "noise", "dur": 0.18, "vol": 0.4, "decay": 1.5, "lp": 0.3},
		{"wave": "sine", "f0": 300, "f1": 900, "dur": 0.15, "vol": 0.15, "decay": 1.5}],
	"block": [{"wave": "square", "f0": 900, "f1": 850, "dur": 0.09, "vol": 0.25, "decay": 2.5},
		{"wave": "noise", "dur": 0.06, "vol": 0.4, "decay": 3.0, "lp": 0.1}],
	"parry": [{"wave": "square", "f0": 1500, "f1": 1450, "dur": 0.06, "vol": 0.2, "decay": 2.5},
		{"wave": "sine", "f0": 2200, "f1": 2200, "dur": 0.3, "vol": 0.25, "decay": 2.0, "at": 0.03}],
	"miss": [{"wave": "noise", "dur": 0.15, "vol": 0.25, "decay": 1.5, "lp": 0.5},
		{"wave": "tri", "f0": 300, "f1": 150, "dur": 0.2, "vol": 0.25, "decay": 1.5}],
	# QTE results
	"qte_good": [{"wave": "square", "f0": 660, "f1": 660, "dur": 0.08, "vol": 0.15, "decay": 2.0}],
	"qte_perfect": [{"wave": "square", "f0": 880, "f1": 880, "dur": 0.07, "vol": 0.15, "decay": 1.5},
		{"wave": "square", "f0": 1320, "f1": 1320, "dur": 0.12, "vol": 0.15, "decay": 1.5, "at": 0.06}],
	"qte_miss": [{"wave": "square", "f0": 200, "f1": 140, "dur": 0.14, "vol": 0.15, "decay": 1.5}],
}

var _streams := {}
var _players: Array = []
var _next := 0


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.volume_db = VOLUME_DB
		add_child(p)
		_players.append(p)
	for id in SOUNDS:
		_streams[id] = _synth(SOUNDS[id])


## Play a sound (slightly varied in pitch so repeats don't sound identical).
func play(id: String, pitch := 1.0) -> void:
	if not _streams.has(id):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[id]
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


func stream(id: String) -> AudioStreamWAV:
	return _streams.get(id)


func _synth(layers: Array) -> AudioStreamWAV:
	var length := 0.0
	for l in layers:
		length = maxf(length, l.get("at", 0.0) + l.dur)
	var n := int(length * RATE) + 1
	var mix := PackedFloat32Array()
	mix.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(layers)
	for l in layers:
		var start := int(l.get("at", 0.0) * RATE)
		var count := int(l.dur * RATE)
		var phase := 0.0
		var smooth := 0.0
		for i in count:
			var t := float(i) / count
			var f: float = lerpf(l.get("f0", 0.0), l.get("f1", 0.0), t)
			if l.has("vib"):
				f *= 1.0 + 0.04 * sin(TAU * l.vib * i / RATE)
			phase = fmod(phase + f / RATE, 1.0)
			var v := 0.0
			match l.wave:
				"square": v = 1.0 if phase < 0.5 else -1.0
				"saw": v = phase * 2.0 - 1.0
				"tri": v = 1.0 - 4.0 * absf(phase - 0.5)
				"sine": v = sin(TAU * phase)
				"noise":
					smooth = lerpf(rng.randf_range(-1.0, 1.0), smooth, l.get("lp", 0.0))
					v = smooth
			var env := pow(1.0 - t, l.get("decay", 1.0)) * minf(1.0, i / (RATE * 0.003))  # 3 ms attack, no click
			if start + i < n:
				mix[start + i] += v * env * l.vol
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
