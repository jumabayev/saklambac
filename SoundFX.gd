extends Node
# Ses efekt sistemi (autoload). SoundFX.play("punch") gibi çağrılır.
# Pool ile aynı anda birden fazla ses çalar (overlap).

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
const POOL_SIZE := 10

func _ready() -> void:
	_load("punch",   "res://assets/sounds/impact/Audio/impactGeneric_light_000.ogg")
	_load("punch2",  "res://assets/sounds/impact/Audio/impactGeneric_light_002.ogg")
	_load("fall",    "res://assets/sounds/impact/Audio/impactGlass_heavy_001.ogg")
	_load("found",   "res://assets/sounds/impact/Audio/impactBell_heavy_000.ogg")
	_load("step1",   "res://assets/sounds/impact/Audio/footstep_concrete_000.ogg")
	_load("step2",   "res://assets/sounds/impact/Audio/footstep_concrete_001.ogg")
	_load("step3",   "res://assets/sounds/impact/Audio/footstep_concrete_002.ogg")
	_load("step4",   "res://assets/sounds/impact/Audio/footstep_concrete_003.ogg")
	_load("whistle", "res://assets/sounds/interface/Audio/bong_001.ogg")
	_load("click",   "res://assets/sounds/interface/Audio/click_001.ogg")
	_load("confirm", "res://assets/sounds/interface/Audio/confirmation_001.ogg")
	_load("pickup",  "res://assets/sounds/interface/Audio/glass_004.ogg")
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

func _load(key: String, path: String) -> void:
	if ResourceLoader.exists(path):
		_sounds[key] = load(path)

func play(snd_name: String, vol_db: float = 0.0) -> void:
	if not _sounds.has(snd_name): return
	for p in _players:
		if not p.playing:
			p.stream = _sounds[snd_name]
			p.volume_db = vol_db
			p.play()
			return
	# pool dolu → en eskisini kes
	var first := _players[0]
	first.stream = _sounds[snd_name]
	first.volume_db = vol_db
	first.play()

func play_random_step() -> void:
	var keys := ["step1", "step2", "step3", "step4"]
	play(keys[randi() % keys.size()], -10.0)
