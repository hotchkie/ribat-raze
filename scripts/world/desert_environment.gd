class_name DesertEnvironment
extends Node3D

# 12 distinct panoramic desert backdrops with exact sampled sand/sky colors & tailored lighting
const BACKDROPS: Array[Dictionary] = [
	{
		"file": "backdrops/bg_01_golden_mesas.jpg",
		"name": "Golden Mesas",
		"sand": Color(0.911, 0.615, 0.291),
		"horizon": Color(0.909, 0.711, 0.537),
		"sky_top": Color(0.248, 0.652, 0.913),
		"sun_color": Color(1.00, 0.95, 0.85),
		"sun_energy": 1.05,
		"ambient": Color(0.70, 0.64, 0.56),
		"ambient_energy": 0.22,
		"shadow_tint": Color(0.46, 0.34, 0.24),
	},
	{
		"file": "backdrops/bg_02_red_canyon.jpg",
		"name": "Red Canyon",
		"sand": Color(0.904, 0.585, 0.248),
		"horizon": Color(0.837, 0.632, 0.495),
		"sky_top": Color(0.242, 0.648, 0.916),
		"sun_color": Color(1.00, 0.92, 0.80),
		"sun_energy": 1.08,
		"ambient": Color(0.72, 0.60, 0.50),
		"ambient_energy": 0.22,
		"shadow_tint": Color(0.48, 0.31, 0.22),
	},
	{
		"file": "backdrops/bg_03_palm_oasis.jpg",
		"name": "Palm Oasis",
		"sand": Color(0.908, 0.595, 0.249),
		"horizon": Color(0.884, 0.689, 0.509),
		"sky_top": Color(0.246, 0.649, 0.915),
		"sun_color": Color(1.00, 0.96, 0.86),
		"sun_energy": 1.05,
		"ambient": Color(0.68, 0.66, 0.58),
		"ambient_energy": 0.22,
		"shadow_tint": Color(0.44, 0.35, 0.24),
	},
	{
		"file": "backdrops/bg_04_sunset_dunes.jpg",
		"name": "Sunset Dunes",
		"sand": Color(0.795, 0.425, 0.157),
		"horizon": Color(0.805, 0.469, 0.266),
		"sky_top": Color(0.502, 0.250, 0.348),
		"sun_color": Color(1.00, 0.72, 0.44),
		"sun_energy": 1.12,
		"ambient": Color(0.66, 0.44, 0.42),
		"ambient_energy": 0.26,
		"shadow_tint": Color(0.42, 0.23, 0.24),
	},
	{
		"file": "backdrops/bg_05_mountain_pass.jpg",
		"name": "Mountain Pass",
		"sand": Color(0.842, 0.564, 0.299),
		"horizon": Color(0.816, 0.626, 0.495),
		"sky_top": Color(0.260, 0.653, 0.909),
		"sun_color": Color(0.99, 0.95, 0.88),
		"sun_energy": 1.04,
		"ambient": Color(0.66, 0.64, 0.60),
		"ambient_energy": 0.22,
		"shadow_tint": Color(0.42, 0.34, 0.28),
	},
	{
		"file": "backdrops/bg_06_ancient_ruins.jpg",
		"name": "Ancient Ruins",
		"sand": Color(0.910, 0.599, 0.256),
		"horizon": Color(0.899, 0.713, 0.538),
		"sky_top": Color(0.246, 0.649, 0.915),
		"sun_color": Color(1.00, 0.94, 0.82),
		"sun_energy": 1.06,
		"ambient": Color(0.70, 0.63, 0.54),
		"ambient_energy": 0.22,
		"shadow_tint": Color(0.46, 0.33, 0.23),
	},
	{
		"file": "backdrops/bg_07_coastal_cliffs.jpg",
		"name": "Coastal Cliffs",
		"sand": Color(0.901, 0.588, 0.248),
		"horizon": Color(0.774, 0.680, 0.569),
		"sky_top": Color(0.240, 0.648, 0.916),
		"sun_color": Color(0.98, 0.96, 0.90),
		"sun_energy": 1.04,
		"ambient": Color(0.64, 0.68, 0.72),
		"ambient_energy": 0.23,
		"shadow_tint": Color(0.40, 0.36, 0.30),
	},
	{
		"file": "backdrops/bg_08_twilight_dunes.jpg",
		"name": "Twilight Dunes",
		"sand": Color(0.588, 0.309, 0.232),
		"horizon": Color(0.594, 0.367, 0.381),
		"sky_top": Color(0.122, 0.135, 0.378),
		"sun_color": Color(0.88, 0.64, 0.66),
		"sun_energy": 0.92,
		"ambient": Color(0.38, 0.34, 0.52),
		"ambient_energy": 0.32,
		"shadow_tint": Color(0.26, 0.20, 0.30),
	},
	{
		"file": "backdrops/bg_09_salt_flats.jpg",
		"name": "Salt Flats",
		"sand": Color(0.903, 0.702, 0.491),
		"horizon": Color(0.930, 0.782, 0.651),
		"sky_top": Color(0.148, 0.581, 0.918),
		"sun_color": Color(1.00, 0.98, 0.93),
		"sun_energy": 1.08,
		"ambient": Color(0.74, 0.72, 0.68),
		"ambient_energy": 0.24,
		"shadow_tint": Color(0.48, 0.42, 0.36),
	},
	{
		"file": "backdrops/bg_10_deep_gorge.jpg",
		"name": "Deep Gorge",
		"sand": Color(0.872, 0.573, 0.273),
		"horizon": Color(0.696, 0.533, 0.445),
		"sky_top": Color(0.270, 0.651, 0.896),
		"sun_color": Color(1.00, 0.93, 0.82),
		"sun_energy": 1.05,
		"ambient": Color(0.64, 0.58, 0.52),
		"ambient_energy": 0.22,
		"shadow_tint": Color(0.42, 0.31, 0.24),
	},
	{
		"file": "backdrops/bg_11_windswept_dunes.jpg",
		"name": "Windswept Dunes",
		"sand": Color(0.867, 0.562, 0.240),
		"horizon": Color(0.863, 0.602, 0.308),
		"sky_top": Color(0.353, 0.611, 0.806),
		"sun_color": Color(1.00, 0.91, 0.76),
		"sun_energy": 1.06,
		"ambient": Color(0.72, 0.62, 0.50),
		"ambient_energy": 0.24,
		"shadow_tint": Color(0.45, 0.32, 0.22),
	},
	{
		"file": "backdrops/bg_12_wadi_foothills.jpg",
		"name": "Wadi Foothills",
		"sand": Color(0.905, 0.588, 0.253),
		"horizon": Color(0.895, 0.696, 0.530),
		"sky_top": Color(0.243, 0.650, 0.917),
		"sun_color": Color(1.00, 0.95, 0.85),
		"sun_energy": 1.05,
		"ambient": Color(0.69, 0.63, 0.55),
		"ambient_energy": 0.22,
		"shadow_tint": Color(0.45, 0.33, 0.23),
	},
]

var camera: Camera3D
# Orbit ~18° to the left of the old frontal view so the ribat shows its side faces and depth.
var _camera_base_pos := Vector3(-5.86, 8.2, 23.86)
var _camera_look_target := Vector3(0.0, 6.4, 0.0)
var _shake_trauma: float = 0.0
var _home_mode: bool = false
var _home_time: float = 0.0
var _rng := RandomNumberGenerator.new()

var _world_env: Environment
var _sky_mat: ShaderMaterial
var _sun_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _sand_mat: ShaderMaterial
var _vista_mat: ShaderMaterial
var _current_backdrop_idx: int = -1

func _ready() -> void:
	_rng.randomize()
	_setup_sky_and_lighting()
	_setup_camera()
	_setup_ground()
	_setup_panoramic_vista()
	_setup_foreground_rocks()
	set_level_backdrop(1)

func set_gameplay_framing(height: float, width: float = 8.0) -> void:
	# Base 3/4 view, orbited ~18° to the left.
	var angled := Vector3(-5.86, 8.2, 23.86)
	var look := Vector3(0.0, 6.4, 0.0)
	var short_ribat := height < 6.6
	var tall_ribat := height >= 8.2
	if short_ribat:
		var away := (angled - look)
		away.y = 0.0
		if away.length() > 0.01:
			angled += away.normalized() * 2.4
		angled.y += 1.15
		look.y = 2.15
	elif tall_ribat:
		# Pull back just enough that a 4–6 story ribat fits from ground to rooftop.
		var fit := clampf((height - 7.4) * 1.55 + (width - 8.0) * 0.35, 1.2, 8.5)
		var away_t := (angled - look)
		away_t.y = 0.0
		if away_t.length() > 0.01:
			angled += away_t.normalized() * fit
		look.y = height * 0.46
		angled.y = look.y + 2.4
	_camera_base_pos = angled
	_camera_look_target = look
	if camera != null and not _home_mode:
		camera.look_at_from_position(_camera_base_pos, _camera_look_target, Vector3.UP)

func set_home_mode(enabled: bool) -> void:
	_home_mode = enabled
	if not enabled and camera != null:
		camera.look_at_from_position(_camera_base_pos, _camera_look_target, Vector3.UP)

func set_level_backdrop(level_num: int) -> void:
	var idx := posmod(level_num - 1, BACKDROPS.size())
	if idx == _current_backdrop_idx:
		return
	_current_backdrop_idx = idx
	var bd: Dictionary = BACKDROPS[idx]

	var tex := AssetLoader.load_texture([str(bd["file"]), "desert_vista_backdrop.jpg"], "textures")
	var sand_col: Color = bd["sand"]
	var horizon_col: Color = bd["horizon"]
	var sky_top: Color = bd["sky_top"]
	var sky_mid: Color = sky_top.lerp(horizon_col, 0.35)
	var shad_tint: Color = bd["shadow_tint"]

	if _vista_mat != null:
		if tex != null:
			_vista_mat.set_shader_parameter("vista_tex", tex)
		_vista_mat.set_shader_parameter("zenith_sky", sky_top)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("top_color", sky_top)
		_sky_mat.set_shader_parameter("mid_color", sky_mid)
		_sky_mat.set_shader_parameter("horizon_color", horizon_col)
		_sky_mat.set_shader_parameter("ground_color", sand_col)

	if _sand_mat != null:
		if tex != null:
			_sand_mat.set_shader_parameter("vista_tex", tex)
			_sand_mat.set_shader_parameter("use_vista_tex", true)
		_sand_mat.set_shader_parameter("sand_base", Color(sand_col.r * 0.78, sand_col.g * 0.72, sand_col.b * 0.68))
		_sand_mat.set_shader_parameter("sand_warm", Color(sand_col.r * 0.70, sand_col.g * 0.64, sand_col.b * 0.58))
		_sand_mat.set_shader_parameter("horizon_sand", sand_col)
		_sand_mat.set_shader_parameter("shadow_tint", shad_tint)
		if _sun_light != null:
			_sand_mat.set_shader_parameter("sun_dir", _sun_light.global_transform.basis.z.normalized())

	if _sun_light != null:
		_sun_light.light_color = bd["sun_color"]
		_sun_light.light_energy = float(bd["sun_energy"])

	if _world_env != null:
		_world_env.ambient_light_color = bd["ambient"]
		_world_env.ambient_light_energy = float(bd["ambient_energy"])

func _process(delta: float) -> void:
	if _home_mode and camera != null:
		_home_time += delta
		var sway := Vector3(sin(_home_time * 0.42) * 1.15, cos(_home_time * 0.30) * 0.28, sin(_home_time * 0.25) * 0.45)
		var pos := _camera_base_pos + Vector3(0.0, 0.5, 1.2) + sway
		camera.look_at_from_position(pos, _camera_look_target + Vector3(0.0, 0.6, 0.0), Vector3.UP)
		return
	if _shake_trauma > 0.0:
		_shake_trauma = max(0.0, _shake_trauma - delta * 2.5)
		var amount := _shake_trauma * _shake_trauma * 0.52
		camera.position = _camera_base_pos + Vector3(
			_rng.randf_range(-amount, amount),
			_rng.randf_range(-amount, amount),
			0.0
		)
	else:
		camera.position = _camera_base_pos

func add_camera_shake(trauma: float) -> void:
	_shake_trauma = clampf(_shake_trauma + trauma, 0.0, 1.0)

func _setup_sky_and_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_shader := Shader.new()
	sky_shader.code = """
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.248, 0.652, 0.913);
uniform vec3 mid_color : source_color = vec3(0.470, 0.680, 0.800);
uniform vec3 horizon_color : source_color = vec3(0.909, 0.711, 0.537);
uniform vec3 ground_color : source_color = vec3(0.911, 0.615, 0.291);

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 col;
	if (y >= 0.0) {
		float t_mid = smoothstep(0.0, 0.18, y);
		float t_top = smoothstep(0.14, 0.45, y);
		col = mix(horizon_color, mid_color, t_mid);
		col = mix(col, top_color, t_top);
	} else {
		col = mix(horizon_color, ground_color, smoothstep(0.0, -0.18, y));
	}
	COLOR = col;
}
"""
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = sky_shader
	sky.sky_material = _sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.64, 0.56)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.90
	env.tonemap_white = 2.8
	env.glow_enabled = false
	env.fog_enabled = false

	_world_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	_sun_light = DirectionalLight3D.new()
	_sun_light.light_color = Color(1.0, 0.95, 0.85)
	_sun_light.light_energy = 1.05
	_sun_light.shadow_enabled = true
	_sun_light.shadow_bias = 0.04
	_sun_light.shadow_blur = 1.1
	_sun_light.rotation_degrees = Vector3(-38.0, 34.0, 0.0)
	add_child(_sun_light)

	_fill_light = DirectionalLight3D.new()
	_fill_light.light_color = Color(0.62, 0.78, 0.96)
	_fill_light.light_energy = 0.14
	_fill_light.shadow_enabled = false
	_fill_light.rotation_degrees = Vector3(-24.0, -135.0, 0.0)
	add_child(_fill_light)

func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 52.0
	camera.far = 260.0
	camera.position = _camera_base_pos
	camera.look_at_from_position(_camera_base_pos, _camera_look_target, Vector3.UP)
	camera.current = true
	add_child(camera)

func _setup_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "DesertGround"
	# Layer 16 lets decorative rubble land without colliding with the fortress.
	ground.collision_layer = 1 | (1 << 15)
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.95
	phys_mat.bounce = 0.04
	ground.physics_material_override = phys_mat

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(220.0, 2.0, 220.0)
	col.shape = box
	col.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(col)

	# Alpha-feathered foreground sand plane that dissolves smoothly into the painted backdrop
	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(110.0, 72.0)
	plane.subdivide_width = 12
	plane.subdivide_depth = 16
	mesh_inst.mesh = plane
	mesh_inst.position = Vector3(0.0, 0.0, 6.0) # covers z = -30 .. +42

	var sand_shader := ResourceLoader.load("res://assets/shaders/sand_ground.gdshader") as Shader
	_sand_mat = ShaderMaterial.new()
	_sand_mat.shader = sand_shader
	_sand_mat.render_priority = -2
	mesh_inst.material_override = _sand_mat
	ground.add_child(mesh_inst)
	add_child(ground)

	# Seamless alpha-feathered desert sand directly under the ribat (no yellow bluff disk!)

func _setup_panoramic_vista() -> void:
	# Curved unshaded panoramic backdrop positioned lower so its painted desert floor
	# extends seamlessly behind and below the far alpha-feathered edge of the 3D sand plane!
	var radius := 66.0
	var center_z := 10.0
	var y_bottom := -19.5
	var y_top := 36.5
	var height := y_top - y_bottom # 56.0m
	# 16:9 aspect ratio (1.778) -> arc_len = 56.0 * 1.778 = 99.5m -> span = 1.508 rad (~86 deg)
	var arc_span := (height * (16.0 / 9.0)) / radius
	var segs := 44

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := -arc_span * 0.5 + u0 * arc_span
		var a1 := -arc_span * 0.5 + u1 * arc_span

		var x0 := sin(a0) * radius
		var z0 := center_z - cos(a0) * radius
		var x1 := sin(a1) * radius
		var z1 := center_z - cos(a1) * radius

		var bl := Vector3(x0, y_bottom, z0)
		var br := Vector3(x1, y_bottom, z1)
		var tl := Vector3(x0, y_top, z0)
		var tr := Vector3(x1, y_top, z1)

		var n0 := Vector3(-sin(a0), 0.0, cos(a0))
		var n1 := Vector3(-sin(a1), 0.0, cos(a1))

		st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(bl)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(br)
		st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(tr)

		st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(bl)
		st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(tr)
		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(tl)

	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "PanoramicDesertVista"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var vista_shader := Shader.new()
	vista_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D vista_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 zenith_sky : source_color = vec3(0.248, 0.652, 0.913);

void fragment() {
	vec2 uv = clamp(UV, vec2(0.002), vec2(0.998));
	vec3 col = texture(vista_tex, uv).rgb;
	// Smoothly feather top 6% into exact zenith sky color so no seam ever shows
	float top_feather = smoothstep(0.06, 0.0, uv.y);
	col = mix(col, zenith_sky, top_feather);
	ALBEDO = col;
}
"""
	_vista_mat = ShaderMaterial.new()
	_vista_mat.shader = vista_shader
	_vista_mat.render_priority = -3
	mi.material_override = _vista_mat
	add_child(mi)

func _setup_foreground_rocks() -> void:
	var boulder_specs := [
		[Vector3(-9.2, -0.10,  4.4), 1.30,  15.0],
		[Vector3( 9.5, -0.10,  4.0), 1.40, -28.0],
		[Vector3(-11.4, -0.10, -4.2), 1.65,  42.0],
		[Vector3( 11.2, -0.10, -4.8), 1.75, -55.0],
	]
	for b in boulder_specs:
		var bld := AssetLoader.instantiate_model(["desert_boulder"], b[1])
		if bld != null:
			bld.position = b[0]
			bld.rotation_degrees.y = b[2]
			AssetLoader.apply_stylized_toon_to_node(bld, 0.026)
			add_child(bld)
