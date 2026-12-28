class_name SplashScreen
extends CanvasLayer

## Cinematic opening splash (~5.0 s video + 0.4 s crossfade), portrait, tap to skip.
## Picture: assets/video/splash_cinematic.ogv (Ogg Theora, 720x1280, 24 fps) played by a
## VideoStreamPlayer over an instant splash_ribat_intact.png backdrop (no black flash).
## Audio: assets/audio/splash_cinematic_intro.wav (5.0 s, 44.1 kHz stereo) on an
## AudioStreamPlayer started together with the video; respects AudioManager mute.
## The RIBAT RAID title reveals at 2.6 s over the clean lower third.

signal splash_finished

enum Phase { FADE_IN, MISSILE, EXPLOSION, LOGO_EJECT, DONE }

const VIDEO_PATH := "res://assets/video/splash_cinematic.ogv"
const INTRO_AUDIO := "res://assets/audio/splash_cinematic_intro.wav"
const LOGO_PATH := "res://assets/ui/ribat_raid_logo.png"
const BACKDROP_ALIAS := "splash_ribat_intact"

const VIDEO_ASPECT := 720.0 / 1280.0
const VIDEO_LEN := 5.0
const T_IMPACT := 26.0 / 24.0
const T_LOGO := 2.60
const LOGO_IN := 0.80
const T_EXIT := 5.0
const EXIT_FADE := 0.40
const SKIP_FADE := 0.28
const AUDIO_DB := -1.0

# Title placement as fractions of the viewport.
const LOGO_WIDTH_FRAC := 0.84
const LOGO_CENTER_Y_FRAC := 0.765

var current_phase: Phase = Phase.FADE_IN
var phases_visited: Array[String] = []

var _root: Control
var _backdrop: TextureRect
var _video_holder: Control
var _video: VideoStreamPlayer
var _logo: TextureRect
var _logo_glow: TextureRect
var _logo_mat: ShaderMaterial
var _vignette: ColorRect
var _skip: Label
var _audio: AudioStreamPlayer

var _elapsed: float = 0.0
var _video_started: bool = false
var _video_done: bool = false
var _logo_started: bool = false
var _exiting: bool = false
var _exit_t: float = 0.0
var _exit_len: float = EXIT_FADE
var _finished: bool = false

var _logo_center := Vector2.ZERO
var _logo_size := Vector2.ZERO

const SHIMMER_SHADER := "
shader_type canvas_item;
uniform float sweep = -0.4;
uniform float strength = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = UV.x * 0.8 + UV.y * 0.2;
	float band = 1.0 - smoothstep(0.0, 0.11, abs(d - sweep));
	float core = 1.0 - smoothstep(0.0, 0.035, abs(d - sweep));
	c.rgb += (vec3(1.0, 0.82, 0.45) * band * 0.42 + vec3(1.0, 0.95, 0.80) * core * 0.38) * strength * c.a;
	COLOR = c;
}
"

# Soft darkening only in the lower third so the title reads over the sand, leaving the
# fortress footage untouched.
const LOWER_SHADE_SHADER := "
shader_type canvas_item;
void fragment() {
	float bot = smoothstep(0.60, 0.80, UV.y) * (1.0 - 0.35 * smoothstep(0.93, 1.0, UV.y));
	COLOR = vec4(0.05, 0.03, 0.02, bot * 0.34);
}
"

func _ready() -> void:
	layer = 70
	_build()
	_mark_phase(Phase.FADE_IN)
	_layout()
	_start_playback()

func start_sequence(_env = null, _vfx = null, _world_parent = null, _blocks = null, _fighters = null) -> void:
	_elapsed = 0.0
	_finished = false
	_mark_phase(Phase.FADE_IN)

func _mark_phase(p: Phase) -> void:
	current_phase = p
	var pname: String = Phase.keys()[p]
	if not phases_visited.has(pname):
		phases_visited.append(pname)

func _full_rect(node: Control) -> void:
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build() -> void:
	_root = Control.new()
	_root.name = "SplashRoot"
	_full_rect(_root)
	add_child(_root)

	var base := ColorRect.new()
	_full_rect(base)
	base.color = Color(0.035, 0.022, 0.016, 1.0)
	_root.add_child(base)

	# Instant frame-0 backdrop: the intact ribat, covered like the video.
	_backdrop = TextureRect.new()
	_backdrop.name = "Backdrop"
	_full_rect(_backdrop)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.texture = AssetLoader.load_texture([BACKDROP_ALIAS], "ui")
	_root.add_child(_backdrop)

	# Holder is positioned/sized by _layout() so the 9:16 video center-covers any aspect.
	_video_holder = Control.new()
	_video_holder.name = "VideoHolder"
	_video_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_holder.clip_contents = false
	_root.add_child(_video_holder)

	_video = VideoStreamPlayer.new()
	_video.name = "CinematicVideo"
	_video.set_anchors_preset(Control.PRESET_FULL_RECT)
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.volume_db = -80.0  # the .ogv is video-only; soundtrack comes from the AudioStreamPlayer
	if ResourceLoader.exists(VIDEO_PATH):
		var vs = ResourceLoader.load(VIDEO_PATH)
		if vs is VideoStream:
			_video.stream = vs
	_video.finished.connect(_on_video_finished)
	_video_holder.add_child(_video)

	_vignette = ColorRect.new()
	_full_rect(_vignette)
	var vs_shader := Shader.new()
	vs_shader.code = LOWER_SHADE_SHADER
	var vm := ShaderMaterial.new()
	vm.shader = vs_shader
	_vignette.material = vm
	_vignette.color = Color.WHITE
	_root.add_child(_vignette)

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_logo_glow = TextureRect.new()
	_logo_glow.name = "LogoGlow"
	_logo_glow.texture = _radial_texture(256, Color(1.0, 0.70, 0.30, 0.55), Color(1.0, 0.5, 0.15, 0.0))
	_logo_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_glow.material = add_mat
	_logo_glow.visible = false
	_root.add_child(_logo_glow)

	_logo = TextureRect.new()
	_logo.name = "Logo"
	if ResourceLoader.exists(LOGO_PATH):
		_logo.texture = load(LOGO_PATH)
	else:
		_logo.texture = AssetLoader.load_texture(["ribat_raid_logo"], "ui")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.visible = false
	var sh := Shader.new()
	sh.code = SHIMMER_SHADER
	_logo_mat = ShaderMaterial.new()
	_logo_mat.shader = sh
	_logo.material = _logo_mat
	_root.add_child(_logo)

	_skip = Label.new()
	_skip.name = "SkipHint"
	_skip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_skip.offset_top = -120
	_skip.offset_bottom = -60
	_skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip.text = "TAP TO SKIP"
	_skip.add_theme_font_size_override("font_size", 26)
	_skip.add_theme_color_override("font_color", Color(1, 0.95, 0.84, 0.42))
	_skip.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.6))
	_skip.add_theme_constant_override("outline_size", 4)
	_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip.modulate.a = 0.0
	_root.add_child(_skip)

	_root.resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)

func _radial_texture(size: int, inner: Color, outer: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([inner, outer])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = size
	gt.height = size
	return gt

## Center-cover the 9:16 video over the viewport without stretching (tall 9:19.5 phones
## crop the left/right edges slightly; wider screens crop top/bottom).
func _layout() -> void:
	if _root == null or _video_holder == null:
		return
	var vp := _root.size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = get_viewport().get_visible_rect().size
	var s := vp.x / VIDEO_ASPECT
	var cover := Vector2(vp.x, s)
	if s < vp.y:
		cover = Vector2(vp.y * VIDEO_ASPECT, vp.y)
	_video_holder.size = cover
	_video_holder.position = (vp - cover) * 0.5

	var lw := vp.x * LOGO_WIDTH_FRAC
	var aspect := 1129.0 / 577.0
	if _logo.texture != null and _logo.texture.get_height() > 0:
		aspect = float(_logo.texture.get_width()) / float(_logo.texture.get_height())
	var lh := lw / aspect
	# Keep the title inside the lower third band even on short/wide viewports.
	_logo_size = Vector2(lw, lh)
	_logo_center = Vector2(vp.x * 0.5, vp.y * LOGO_CENTER_Y_FRAC)
	_logo.size = _logo_size
	_logo.pivot_offset = _logo_size * 0.5
	_logo_glow.size = Vector2(lw * 1.35, lh * 1.7)
	_logo_glow.pivot_offset = _logo_glow.size * 0.5
	_logo_glow.position = _logo_center - _logo_glow.size * 0.5
	_place_logo(0.0, 1.0)

func _start_playback() -> void:
	_audio = AudioStreamPlayer.new()
	_audio.name = "CinematicIntro"
	add_child(_audio)
	if ResourceLoader.exists(INTRO_AUDIO):
		var st := ResourceLoader.load(INTRO_AUDIO)
		if st is AudioStream:
			_audio.stream = st
	_audio.volume_db = AUDIO_DB
	if _video.stream != null:
		_video.play()
		_video_started = true
	if _audio.stream != null and not AudioManager.is_muted():
		_audio.play()

func _on_video_finished() -> void:
	_video_done = true

func _playback_time() -> float:
	# Follow the video clock so the title and audio cues stay locked to the footage.
	if _video_started and _video.is_playing():
		var vt := _video.stream_position
		if vt > 0.0:
			return vt
	return _elapsed

func _input(event: InputEvent) -> void:
	if _finished or _exiting:
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		skip_to_home()
		get_viewport().set_input_as_handled()

func skip_to_home() -> void:
	if _finished or _exiting:
		return
	_begin_exit(SKIP_FADE)

func _begin_exit(length: float) -> void:
	_exiting = true
	_exit_t = 0.0
	_exit_len = length
	_mark_phase(Phase.DONE)
	# Hand off now so the next screen is built underneath while the splash crossfades out.
	splash_finished.emit()

func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	var t := _elapsed if _exiting else _playback_time()
	if not _exiting:
		t = maxf(t, 0.0)

	if t >= T_IMPACT:
		_mark_phase(Phase.EXPLOSION)
	elif t >= 0.3:
		_mark_phase(Phase.MISSILE)

	_update_logo(t)
	_skip.modulate.a = clampf((t - 1.9) / 0.6, 0.0, 1.0)

	if not _exiting and (t >= T_EXIT or (_video_done and _elapsed > 1.0) or _elapsed >= VIDEO_LEN + 1.5):
		_begin_exit(EXIT_FADE)

	if _exiting:
		_exit_t += delta
		var k := clampf(_exit_t / _exit_len, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		_root.modulate.a = 1.0 - e
		if _audio != null and _audio.playing:
			_audio.volume_db = lerpf(AUDIO_DB, -48.0, e)
		if k >= 1.0:
			_finish()

func _place_logo(rise: float, sc: float) -> void:
	_logo.scale = Vector2(sc, sc)
	_logo.position = _logo_center - _logo_size * 0.5 + Vector2(0.0, rise)

func _update_logo(t: float) -> void:
	if t >= T_LOGO and not _logo_started:
		_logo_started = true
		_mark_phase(Phase.LOGO_EJECT)
		_logo.visible = true
		_logo_glow.visible = true
	if not _logo_started:
		return
	var lt := clampf((t - T_LOGO) / LOGO_IN, 0.0, 1.0)
	# weighty ease-out with a tiny settle
	var ease := 1.0 - pow(1.0 - lt, 3.0)
	var sc := lerpf(0.84, 1.0, ease)
	if lt >= 1.0:
		sc = 1.0 + sin((t - T_LOGO - LOGO_IN) * 1.6) * 0.006
	_place_logo(lerpf(54.0, 0.0, ease), sc)
	_logo.modulate.a = clampf(lt * 1.7, 0.0, 1.0)
	_logo_glow.modulate.a = _logo.modulate.a * (0.55 + 0.15 * sin(t * 2.0))
	_logo_glow.scale = Vector2(sc, sc)
	# golden specular sweep across the letters just after they land
	var sw := clampf((t - (T_LOGO + 0.50)) / 0.90, 0.0, 1.0)
	_logo_mat.set_shader_parameter("sweep", lerpf(-0.25, 1.25, sw))
	_logo_mat.set_shader_parameter("strength", sin(sw * PI) if sw > 0.0 and sw < 1.0 else 0.0)

func _finish() -> void:
	if _finished:
		return
	_finished = true
	if _video != null:
		_video.stop()
	if _audio != null:
		_audio.stop()
	queue_free()
