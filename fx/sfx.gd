class_name Sfx
extends Node
## Placeholder sound effects synthesized in code at startup (no audio files needed yet).
## Each named sound is one or more layers played together; the shield reflect is the most
## layered so it cuts through chaos. Replace with real assets in assets/audio later.

const MIX_RATE: int = 22050
const VOICES: int = 12

## Master volume for all placeholder sounds.
@export var volume_db: float = -10.0

var world: GameWorld
var _sounds: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_voice: int = 0


func _ready() -> void:
	for i: int in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# name -> layers. _tone(freq_from, freq_to, seconds, volume, noise 0..1, square wave)
	_sounds = {
		"shoot": [_tone(900.0, 220.0, 0.09, 0.5, 0.25, true), _tone(160.0, 60.0, 0.07, 0.6, 0.5, false)],
		"wall": [_tone(1400.0, 500.0, 0.05, 0.3, 0.8, false)],
		"hit": [_tone(240.0, 55.0, 0.14, 0.9, 0.55, false), _tone(1200.0, 300.0, 0.05, 0.3, 0.3, true)],
		"reflect": [_tone(2400.0, 1700.0, 0.22, 0.6, 0.0, false), _tone(1200.0, 2400.0, 0.08, 0.45, 0.0, true),
			_tone(200.0, 50.0, 0.16, 0.9, 0.5, false), _tone(6000.0, 3000.0, 0.03, 0.5, 1.0, false)],
		"roll": [_tone(500.0, 250.0, 0.12, 0.2, 0.9, false)],
		"grab": [_tone(420.0, 880.0, 0.08, 0.5, 0.0, true), _tone(150.0, 90.0, 0.06, 0.5, 0.4, false)],
		"throw": [_tone(380.0, 760.0, 0.1, 0.45, 0.2, true)],
		"jump": [_tone(320.0, 520.0, 0.07, 0.22, 0.0, false)],
		"land": [_tone(130.0, 60.0, 0.07, 0.35, 0.6, false)],
		"death": [_tone(500.0, 40.0, 0.45, 0.9, 0.4, true), _tone(120.0, 30.0, 0.5, 0.9, 0.7, false)],
		"pellet": [_tone(1500.0, 600.0, 0.04, 0.35, 0.3, true), _tone(220.0, 90.0, 0.04, 0.4, 0.6, false)],
		"beam": [_tone(2600.0, 300.0, 0.3, 0.6, 0.05, true), _tone(140.0, 40.0, 0.3, 0.9, 0.4, false),
			_tone(5000.0, 2000.0, 0.06, 0.4, 1.0, false)],
		"charge": [_tone(520.0, 620.0, 0.06, 0.25, 0.0, false)],
		"explode": [_tone(180.0, 30.0, 0.5, 1.0, 0.85, false), _tone(900.0, 80.0, 0.2, 0.6, 0.6, true)],
		"pickup": [_tone(660.0, 1320.0, 0.12, 0.4, 0.0, true)],
		"switch": [_tone(900.0, 1200.0, 0.04, 0.3, 0.1, true)],
		"reload": [_tone(300.0, 200.0, 0.05, 0.35, 0.5, true), _tone(1100.0, 900.0, 0.04, 0.2, 0.2, true)],
		"dry": [_tone(1800.0, 1400.0, 0.025, 0.3, 0.6, true)],
		"punch": [_tone(300.0, 90.0, 0.07, 0.6, 0.6, false), _tone(900.0, 400.0, 0.03, 0.25, 0.4, true)],
		"win": [_tone(660.0, 660.0, 0.5, 0.4, 0.0, true), _tone(990.0, 990.0, 0.6, 0.35, 0.0, false)],
	}


## Plays every layer of `sound_name`. Pitch drops with slow motion so sound follows time.
func play(sound_name: String, pitch: float = 1.0) -> void:
	if not _sounds.has(sound_name):
		return
	var time_pitch: float = 1.0
	if world != null:
		time_pitch = lerpf(0.55, 1.0, clampf(world.time_scale / maxf(world.normal_time_scale, 0.01), 0.0, 1.0))
	var layers: Array = _sounds[sound_name]
	for layer: AudioStreamWAV in layers:
		var p: AudioStreamPlayer = _players[_next_voice]
		_next_voice = (_next_voice + 1) % VOICES
		p.stream = layer
		p.volume_db = volume_db
		p.pitch_scale = maxf(pitch * time_pitch, 0.05)
		p.play()


## A short decaying tone sweeping from freq_from to freq_to, optionally mixed with noise.
static func _tone(freq_from: float, freq_to: float, seconds: float, volume: float,
		noise: float, square: bool) -> AudioStreamWAV:
	var count: int = maxi(int(seconds * MIX_RATE), 1)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var phase: float = 0.0
	for i: int in count:
		var t: float = float(i) / float(count)
		phase += lerpf(freq_from, freq_to, t) / float(MIX_RATE)
		var wave: float = sin(phase * TAU)
		if square:
			wave = 0.6 if wave >= 0.0 else -0.6
		var sample: float = lerpf(wave, rng.randf_range(-1.0, 1.0), noise)
		var envelope: float = (1.0 - t) * (1.0 - t) * minf(float(i) / 30.0, 1.0)
		data.encode_s16(i * 2, int(clampf(sample * envelope * volume, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
