extends Node

const AUDIO_DIR := "res://assets/audio/"

# Multi-variant SFX pools (randomly picked without consecutive repeats + subtle pitch/volume jitter)
const SFX_POOLS := {
	"cannon_fire": 4,
	"shell_whistle": 3,
	"explosion_small": 4,
	"explosion_heavy": 4,
	"impact_wood": 4,
	"impact_stone": 4,
	"collapse_rumble": 4,
	"fighter_defeat": 4,
	"fighter_fall": 4,
	"fighter_taunt": 3,
	"ui_click": 3,
	"coin_pickup": 3,
}

# Single-stream OGG cues (music, ambience, stingers)
const OGG_STREAMS := [
	"ambient_desert_wind",
	"music_home_arabic",
	"music_battle_arabic",
	"victory_fanfare",
	"defeat_sting",
]

const MUSIC_HOME_DB := -10.5
const MUSIC_BATTLE_DB := -11.5
const AMBIENT_HOME_DB := -18.5
const AMBIENT_BATTLE_DB := -13.5
const SILENT_DB := -50.0
const CROSSFADE_SEC := 0.85

var _pools: Dictionary = {}        # sname -> Array[AudioStream]
var _single_streams: Dictionary = {} # sname -> AudioStream
var _last_variant_idx: Dictionary = {}
var _last_play_ms: Dictionary = {}

var _ambient_player: AudioStreamPlayer
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _active_music_is_a: bool = true
var _music_state: String = "" # "home", "battle", or ""
var _music_tween: Tween
var _ambient_tween: Tween

var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _muted: bool = false

func _ready() -> void:
	# Load multi-variant WAV SFX pools
	for sname: String in SFX_POOLS.keys():
		var count: int = int(SFX_POOLS[sname])
		var arr: Array[AudioStream] = []
		for i in range(1, count + 1):
			var path: String = "%s%s_%d.wav" % [AUDIO_DIR, sname, i]
			if ResourceLoader.exists(path):
				var st := ResourceLoader.load(path)
				if st is AudioStream:
					arr.append(st)
		if not arr.is_empty():
			_pools[sname] = arr

	# Load OGG music, ambient, and stinger streams
	for oname: String in OGG_STREAMS:
		var path: String = "%s%s.ogg" % [AUDIO_DIR, oname]
		if ResourceLoader.exists(path):
			var st := ResourceLoader.load(path)
			if st is AudioStream:
				if st is AudioStreamOggVorbis and (oname.begins_with("music_") or oname.begins_with("ambient_")):
					st.loop = true
				_single_streams[oname] = st

	# Ambient desert wind player
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.volume_db = AMBIENT_HOME_DB
	_ambient_player.finished.connect(_on_ambient_finished)
	add_child(_ambient_player)

	# Dual crossfading music players
	_music_a = AudioStreamPlayer.new()
	_music_a.volume_db = SILENT_DB
	_music_a.finished.connect(func(): _on_music_finished(_music_a))
	add_child(_music_a)

	_music_b = AudioStreamPlayer.new()
	_music_b.volume_db = SILENT_DB
	_music_b.finished.connect(func(): _on_music_finished(_music_b))
	add_child(_music_b)

	# SFX polyphony pool
	for i in range(16):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_pool.append(p)

	_muted = bool(SaveManager.data.get("audio_muted", false))
	_apply_mute_state()
	if not _muted:
		_start_ambient()

func get_loaded_count() -> int:
	var total := _single_streams.size()
	for arr in _pools.values():
		total += (arr as Array).size()
	return total

func get_music_state() -> String:
	return _music_state

func is_muted() -> bool:
	return _muted

func set_muted(muted: bool) -> void:
	_muted = muted
	SaveManager.data["audio_muted"] = muted
	SaveManager.save_game()
	_apply_mute_state()

func _apply_mute_state() -> void:
	if _muted:
		if _music_tween != null:
			_music_tween.kill()
		if _ambient_tween != null:
			_ambient_tween.kill()
		if _ambient_player != null:
			_ambient_player.stop()
		if _music_a != null:
			_music_a.stop()
		if _music_b != null:
			_music_b.stop()
		for p in _sfx_pool:
			p.stop()
	else:
		_start_ambient()
		if _music_state != "":
			var target_state := _music_state
			_music_state = ""
			set_music_state(target_state)

func _start_ambient() -> void:
	if _ambient_player == null or _ambient_player.playing:
		return
	var st: AudioStream = _single_streams.get("ambient_desert_wind")
	if st != null:
		_ambient_player.stream = st
		_ambient_player.volume_db = AMBIENT_BATTLE_DB if _music_state == "battle" else AMBIENT_HOME_DB
		_ambient_player.play()

func _on_ambient_finished() -> void:
	if not _muted and _ambient_player != null and _ambient_player.stream != null:
		_ambient_player.play()

func _on_music_finished(player: AudioStreamPlayer) -> void:
	if _muted or player == null or player.stream == null:
		return
	var active_p := _music_a if _active_music_is_a else _music_b
	if player == active_p and _music_state != "":
		player.play()

func set_music_state(mode: String) -> void:
	if mode == _music_state:
		return
	_music_state = mode

	# Smoothly adjust desert wind ambience level for home vs siege battle
	if _ambient_player != null and not _muted:
		_start_ambient()
		var target_amb := AMBIENT_BATTLE_DB if mode == "battle" else AMBIENT_HOME_DB
		if _ambient_tween != null:
			_ambient_tween.kill()
		_ambient_tween = create_tween()
		_ambient_tween.tween_property(_ambient_player, "volume_db", target_amb, CROSSFADE_SEC)

	if _muted:
		return

	var stream_key := ""
	var target_db := MUSIC_HOME_DB
	if mode == "home":
		stream_key = "music_home_arabic"
		target_db = MUSIC_HOME_DB
	elif mode == "battle":
		stream_key = "music_battle_arabic"
		target_db = MUSIC_BATTLE_DB

	var incoming_stream: AudioStream = _single_streams.get(stream_key) if stream_key != "" else null
	var outgoing := _music_a if _active_music_is_a else _music_b
	var incoming := _music_b if _active_music_is_a else _music_a
	_active_music_is_a = not _active_music_is_a

	if _music_tween != null:
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.set_parallel(true)

	if outgoing.playing:
		_music_tween.tween_property(outgoing, "volume_db", SILENT_DB, CROSSFADE_SEC)
		_music_tween.chain().tween_callback(outgoing.stop)

	if incoming_stream != null:
		incoming.stream = incoming_stream
		incoming.volume_db = SILENT_DB
		incoming.play()
		_music_tween.set_parallel(true)
		_music_tween.tween_property(incoming, "volume_db", target_db, CROSSFADE_SEC)

func play_sfx(sname: String, volume_db: float = -3.0, pitch_jitter: float = 0.07, min_interval_ms: int = 45) -> void:
	if _muted or _sfx_pool.is_empty():
		return

	# Backwards-compat redirect: never play any spooky ghost sound
	var key := "fighter_defeat" if sname == "ghost_rise" else sname

	var stream: AudioStream = null
	var is_pooled := false
	if _pools.has(key):
		var arr: Array = _pools[key]
		if arr.is_empty():
			return
		is_pooled = true
		var prev_idx: int = int(_last_variant_idx.get(key, -1))
		var idx: int = randi() % arr.size()
		if arr.size() > 1 and idx == prev_idx:
			idx = (idx + 1 + (randi() % (arr.size() - 1))) % arr.size()
		_last_variant_idx[key] = idx
		stream = arr[idx]
	elif _single_streams.has(key):
		stream = _single_streams[key]
	else:
		return

	var now := Time.get_ticks_msec()
	var prev_ms: int = int(_last_play_ms.get(key, 0))
	if now - prev_ms < min_interval_ms:
		return
	_last_play_ms[key] = now

	var p: AudioStreamPlayer = _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	p.stream = stream
	var vol_jitter := randf_range(-1.1, 0.7) if is_pooled else 0.0
	p.volume_db = volume_db + vol_jitter
	var pj := clampf(pitch_jitter, 0.0, 0.08)
	p.pitch_scale = randf_range(1.0 - pj, 1.0 + pj) if pj > 0.0 else 1.0
	p.play()
