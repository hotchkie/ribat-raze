extends Node

const AUDIO_DIR := "res://assets/audio/"
const SFX_NAMES := [
	"ambient_desert_wind",
	"cannon_fire",
	"shell_whistle",
	"explosion_small",
	"explosion_heavy",
	"impact_wood",
	"impact_stone",
	"collapse_rumble",
	"fighter_taunt",
	"fighter_fall",
	"ghost_rise",
	"ui_click",
	"victory_fanfare",
	"defeat_sting"
]

var _streams: Dictionary = {}
var _ambient_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _muted: bool = false
var _last_play_ms: Dictionary = {}

func _ready() -> void:
	for sname: String in SFX_NAMES:
		var path: String = AUDIO_DIR + sname + ".wav"
		if ResourceLoader.exists(path):
			var st := ResourceLoader.load(path)
			if st is AudioStream:
				_streams[sname] = st

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.volume_db = -14.0
	_ambient_player.finished.connect(_on_ambient_finished)
	add_child(_ambient_player)

	for i in range(12):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_pool.append(p)

	_muted = bool(SaveManager.data.get("audio_muted", false))
	_apply_mute_state()
	if not _muted:
		_start_ambient()

func get_loaded_count() -> int:
	return _streams.size()

func is_muted() -> bool:
	return _muted

func set_muted(muted: bool) -> void:
	_muted = muted
	SaveManager.data["audio_muted"] = muted
	SaveManager.save_game()
	_apply_mute_state()

func _apply_mute_state() -> void:
	if _muted:
		if _ambient_player != null:
			_ambient_player.stop()
		for p in _sfx_pool:
			p.stop()
	else:
		_start_ambient()

func _start_ambient() -> void:
	if _ambient_player == null or _ambient_player.playing:
		return
	var st: AudioStream = _streams.get("ambient_desert_wind")
	if st != null:
		_ambient_player.stream = st
		_ambient_player.play()

func _on_ambient_finished() -> void:
	if not _muted and _ambient_player != null:
		_ambient_player.play()

func play_sfx(sname: String, volume_db: float = -3.0, pitch_jitter: float = 0.08, min_interval_ms: int = 45) -> void:
	if _muted or not _streams.has(sname) or _sfx_pool.is_empty():
		return
	var now := Time.get_ticks_msec()
	var prev: int = int(_last_play_ms.get(sname, 0))
	if now - prev < min_interval_ms:
		return
	_last_play_ms[sname] = now

	var p: AudioStreamPlayer = _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	p.stream = _streams[sname]
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	p.play()
