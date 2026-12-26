class_name SplashScreen
extends CanvasLayer

signal splash_finished

enum Phase { FADE_IN, MISSILE, EXPLOSION, LOGO_EJECT, DONE }

var current_phase: Phase = Phase.FADE_IN
var phases_visited: Array[String] = []

var _stage: Control
var _bg_intact: TextureRect
var _bg_blasted: TextureRect
var _missile: TextureRect
var _fireball: TextureRect
var _logo: TextureRect
var _shock: ColorRect
var _flash: ColorRect
var _fade: ColorRect
var _skip: Label
var _debris: Array[Dictionary] = []
var _embers: Array[ColorRect] = []

var _elapsed: float = 0.0
var _missile_started: bool = false
var _exploded: bool = false
var _logo_started: bool = false
var _finished: bool = false
var _blast_origin := Vector2(700, 620)

func _ready() -> void:
	layer = 50
	_build()
	_mark_phase(Phase.FADE_IN)

func start_sequence(_env = null, _vfx = null, _world_parent = null, _blocks = null, _fighters = null) -> void:
	_elapsed = 0.0
	_finished = false
	_mark_phase(Phase.FADE_IN)

func _mark_phase(p: Phase) -> void:
	current_phase = p
	var pname: String = Phase.keys()[p]
	if not phases_visited.has(pname):
		phases_visited.append(pname)

func _tex(alias: String) -> Texture2D:
	return AssetLoader.load_texture([alias], "ui")

func _sprite(alias: String, size: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = _tex(alias)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size = size
	tr.pivot_offset = size * 0.5
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func _build() -> void:
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_bg_intact = TextureRect.new()
	_bg_intact.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_intact.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_intact.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_intact.texture = _tex("splash_ribat_intact")
	_bg_intact.pivot_offset = Vector2(540, 960)
	_bg_intact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_bg_intact)

	_bg_blasted = TextureRect.new()
	_bg_blasted.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_blasted.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_blasted.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_blasted.texture = _tex("splash_ribat_blasted")
	_bg_blasted.pivot_offset = Vector2(540, 960)
	_bg_blasted.visible = false
	_bg_blasted.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_bg_blasted)

	_fireball = _sprite("splash_fireball", Vector2(620, 440))
	_fireball.position = _blast_origin - _fireball.size * 0.5
	_fireball.visible = false
	_fireball.scale = Vector2(0.15, 0.15)
	_stage.add_child(_fireball)

	_missile = _sprite("splash_missile", Vector2(280, 200))
	_missile.visible = false
	_missile.rotation_degrees = 38.0
	_stage.add_child(_missile)

	_spawn_debris()

	_shock = ColorRect.new()
	_shock.size = Vector2(80, 80)
	_shock.pivot_offset = Vector2(40, 40)
	_shock.color = Color(1.0, 0.86, 0.42, 0.0)
	_shock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shock.visible = false
	_stage.add_child(_shock)

	_logo = _sprite("ribat_raid_logo", Vector2(920, 480))
	_logo.position = Vector2(80, 1180)
	_logo.pivot_offset = Vector2(460, 240)
	_logo.visible = false
	_logo.scale = Vector2(0.08, 0.08)
	_stage.add_child(_logo)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1.0, 0.92, 0.72, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)

	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.02, 0.03, 0.05, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_skip = Label.new()
	_skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip.offset_left = -320
	_skip.offset_right = -28
	_skip.offset_top = -86
	_skip.offset_bottom = -28
	_skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip.text = "TAP TO SKIP"
	_skip.add_theme_font_size_override("font_size", 24)
	_skip.add_theme_color_override("font_color", Color(1, 0.97, 0.88, 0.85))
	_skip.add_theme_color_override("font_outline_color", Color(0.08, 0.10, 0.16, 0.9))
	_skip.add_theme_constant_override("outline_size", 5)
	_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_skip)

func _spawn_debris() -> void:
	var specs := [
		{"alias": "splash_fighter_1", "size": Vector2(420, 330), "dir": Vector2(-0.85, -0.55), "spin": -220.0, "end": 1.25},
		{"alias": "splash_fighter_2", "size": Vector2(390, 320), "dir": Vector2(-0.95, 0.15), "spin": 180.0, "end": 1.18},
		{"alias": "splash_fighter_3", "size": Vector2(400, 300), "dir": Vector2(0.72, -0.22), "spin": 260.0, "end": 1.32},
		{"alias": "splash_scimitar", "size": Vector2(180, 230), "dir": Vector2(-0.45, -0.85), "spin": 540.0, "end": 1.15},
	]
	var bricks := ["splash_brick_1", "splash_brick_2", "splash_brick_3"]
	for i in range(18):
		var ang := -2.6 + float(i) * 0.28
		specs.append({
			"alias": bricks[i % 3],
			"size": Vector2(78, 78) * randf_range(0.75, 1.25),
			"dir": Vector2(cos(ang), sin(ang) - 0.15),
			"spin": randf_range(-420.0, 420.0),
			"end": randf_range(0.85, 1.35),
		})
	for sp in specs:
		var node := _sprite(str(sp["alias"]), sp["size"])
		node.visible = false
		node.position = _blast_origin - node.size * 0.5
		node.scale = Vector2(0.25, 0.25)
		_stage.add_child(node)
		_debris.append({
			"node": node,
			"dir": (sp["dir"] as Vector2).normalized(),
			"spin": float(sp["spin"]),
			"end": float(sp["end"]),
			"dist": randf_range(420.0, 760.0),
		})

	for i in range(14):
		var e := ColorRect.new()
		e.size = Vector2(randf_range(8, 16), randf_range(8, 16))
		e.color = Color(1.0, randf_range(0.45, 0.8), 0.12, 0.0)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(e)
		_embers.append(e)

func _input(event: InputEvent) -> void:
	if _finished:
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		skip_to_home()
		get_viewport().set_input_as_handled()

func skip_to_home() -> void:
	if _finished:
		return
	_mark_phase(Phase.DONE)
	_finish()

func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	var t := _elapsed

	# Gentle zoom
	var zoom := 1.0 + clampf(t / 3.3, 0.0, 1.0) * 0.06
	_bg_intact.scale = Vector2(zoom, zoom)
	_bg_blasted.scale = Vector2(zoom, zoom)

	if t < 0.75:
		_fade.color.a = clampf(1.0 - t / 0.55, 0.0, 1.0)
	elif t < 3.05:
		_fade.color.a = 0.0

	if t >= 0.75 and not _missile_started:
		_missile_started = true
		_mark_phase(Phase.MISSILE)
		_missile.visible = true
		AudioManager.play_sfx("shell_whistle", -2.0, 0.03, 40)

	if _missile.visible and t >= 0.75 and t < 1.20:
		var u := clampf((t - 0.75) / 0.45, 0.0, 1.0)
		var start := Vector2(-180, 180)
		var end := _blast_origin - _missile.size * 0.5
		_missile.position = start.lerp(end, u)
		_missile.rotation_degrees = 42.0

	if t >= 1.20 and not _exploded:
		_exploded = true
		_mark_phase(Phase.EXPLOSION)
		_missile.visible = false
		_bg_intact.visible = false
		_bg_blasted.visible = true
		_fireball.visible = true
		_flash.color = Color(1.0, 0.94, 0.78, 0.85)
		AudioManager.play_sfx("explosion_heavy", 0.0, 0.03, 40)
		AudioManager.play_sfx("collapse_rumble", -2.0, 0.04, 40)
		AudioManager.play_sfx("fighter_fall", -2.0, 0.05, 40)
		for d in _debris:
			(d["node"] as TextureRect).visible = true

	if _flash.color.a > 0.0:
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 2.6)

	if _exploded:
		var shake := 0.0
		if t < 1.55:
			shake = (1.55 - t) * 28.0
		_stage.position = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
		var ft := clampf((t - 1.20) / 0.55, 0.0, 1.0)
		var fs := lerpf(0.18, 1.25, 1.0 - pow(1.0 - ft, 2.2))
		_fireball.scale = Vector2(fs, fs)
		_fireball.modulate.a = 1.0 if t < 2.7 else clampf(1.0 - (t - 2.7) / 0.5, 0.35, 1.0)
		_update_debris(t)
		_update_embers(t)

	if t >= 1.85 and not _logo_started:
		_logo_started = true
		_mark_phase(Phase.LOGO_EJECT)
		_logo.visible = true
		_shock.visible = true
		AudioManager.play_sfx("cannon_fire", -1.0, 0.02, 40)
		AudioManager.play_sfx("victory_fanfare", -6.0, 0.0, 80)

	if _logo_started:
		var lt := clampf((t - 1.85) / 0.70, 0.0, 1.0)
		var sc: float
		if lt < 0.72:
			sc = lerpf(0.08, 1.12, 1.0 - pow(1.0 - lt / 0.72, 3.0))
		else:
			sc = lerpf(1.12, 1.0, (lt - 0.72) / 0.28)
		if t > 2.55:
			sc = 1.0 + sin((t - 2.55) * 3.2) * 0.018
		_logo.scale = Vector2(sc, sc)
		_logo.rotation_degrees = lerpf(-8.0, 0.0, lt)
		_logo.modulate.a = clampf(lt * 3.0, 0.0, 1.0)
		var ring := lerpf(0.4, 8.0, lt)
		_shock.scale = Vector2(ring, ring)
		_shock.position = Vector2(540, 1420) - _shock.size * 0.5
		_shock.color.a = (1.0 - lt) * 0.35

	if t >= 3.05:
		_fade.color.a = clampf((t - 3.05) / 0.25, 0.0, 1.0)
	if t >= 3.30:
		_mark_phase(Phase.DONE)
		_finish()

func _update_debris(t: float) -> void:
	var u := clampf((t - 1.20) / 1.15, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - u, 2.4)
	for d in _debris:
		var node: TextureRect = d["node"]
		var dir: Vector2 = d["dir"]
		var dist: float = float(d["dist"]) * ease
		var arc := Vector2(0, -80.0 * sin(u * PI))
		var center := _blast_origin + dir * dist + arc
		node.position = center - node.size * 0.5
		var sc := lerpf(0.25, float(d["end"]), ease)
		node.scale = Vector2(sc, sc)
		node.rotation_degrees = float(d["spin"]) * ease
		node.modulate.a = 1.0

func _update_embers(t: float) -> void:
	if not _exploded:
		return
	var u := t - 1.20
	for i in range(_embers.size()):
		var e := _embers[i]
		var ang := float(i) * 0.7
		e.position = _blast_origin + Vector2(cos(ang + u) * (40.0 + u * 90.0), -u * 70.0 + sin(ang) * 30.0)
		e.color.a = clampf(0.85 - u * 0.22, 0.0, 0.85)

func _finish() -> void:
	_finished = true
	splash_finished.emit()
	queue_free()
