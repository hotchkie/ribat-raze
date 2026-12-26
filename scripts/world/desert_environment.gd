class_name DesertEnvironment
extends Node3D

var camera: Camera3D
var _camera_base_pos := Vector3(1.8, 8.2, 24.5)
var _camera_look_target := Vector3(0.0, 6.4, 0.0)
var _shake_trauma: float = 0.0
var _home_mode: bool = false
var _home_time: float = 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_setup_sky_and_lighting()
	_setup_camera()
	_setup_ground()
	_setup_panoramic_vista()
	_setup_foreground_rocks()

func set_home_mode(enabled: bool) -> void:
	_home_mode = enabled
	if not enabled and camera != null:
		camera.look_at_from_position(_camera_base_pos, _camera_look_target, Vector3.UP)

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

	# Matching sky-blue (#2E8EE6) zenith seamlessly continuing above the panoramic backdrop!
	var sky := Sky.new()
	var sky_shader := Shader.new()
	sky_shader.code = """
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.180, 0.557, 0.902); // #2E8EE6
uniform vec3 mid_color : source_color = vec3(0.365, 0.686, 0.929);
uniform vec3 horizon_color : source_color = vec3(0.953, 0.855, 0.663);
uniform vec3 ground_color : source_color = vec3(0.886, 0.643, 0.325); // #E2A453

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
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = sky_shader
	sky.sky_material = sky_mat
	env.sky = sky

	# Clean warm ambient + balanced Filmic tonemapping for crisp comic-3D cel-shading
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.64, 0.58)
	env.ambient_light_energy = 0.18
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.96
	env.tonemap_white = 2.4
	env.glow_enabled = false
	env.fog_enabled = false

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Warm golden key sunlight casting crisp comic shadows
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_blur = 1.1
	sun.rotation_degrees = Vector3(-38.0, 34.0, 0.0)
	add_child(sun)

	# Subtle sky fill so shadowed faces keep readable warm-umber tones
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.62, 0.78, 0.96)
	fill.light_energy = 0.12
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-24.0, -135.0, 0.0)
	add_child(fill)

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

	# Smooth, warm, low-contrast golden sand (#E2A453) with subtle wind-grain and Z/distance fade-to-horizon!
	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(180.0, 140.0)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	mesh_inst.mesh = plane
	mesh_inst.position = Vector3(0.0, 0.0, -12.0)

	var sand_shader := Shader.new()
	sand_shader.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec3 sand_base : source_color = vec3(0.820, 0.520, 0.230);     // Warm golden desert sand
uniform vec3 sand_warm : source_color = vec3(0.760, 0.470, 0.195);
uniform vec3 horizon_sand : source_color = vec3(0.852, 0.549, 0.250);  // Seamless match to backdrop bottom edge!

varying vec3 v_wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Ultra-subtle fine wind-grain (NO loud stripes!)
	float grain_fine = noise2d(v_wpos.xz * 1.35);
	float grain_soft = noise2d(vec2(v_wpos.x * 0.12, v_wpos.z * 0.36));
	float n = mix(grain_soft, grain_fine, 0.35);
	vec3 col = mix(sand_warm, sand_base, 0.35 + n * 0.55);

	float z_fade = smoothstep(8.0, 44.0, -v_wpos.z);
	float r_fade = smoothstep(22.0, 56.0, length(v_wpos.xz));
	float h_blend = clamp(max(z_fade, r_fade * 0.85), 0.0, 1.0);
	col = mix(col, horizon_sand, h_blend);

	ALBEDO = col;
	ROUGHNESS = 0.98;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	// Pure irradiance (Godot multiplies ALBEDO * DIFFUSE_LIGHT automatically!)
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float lit = ndl * ATTENUATION;
	float band = smoothstep(0.06, 0.24, lit);
	float z_fade = smoothstep(14.0, 44.0, -v_wpos.z);
	vec3 shad_irrad = vec3(0.32, 0.22, 0.15);
	vec3 lit_irrad  = vec3(0.62, 0.58, 0.54);
	vec3 irrad = mix(shad_irrad, lit_irrad, mix(band, 1.0, z_fade * 0.9));
	DIFFUSE_LIGHT += irrad * LIGHT_COLOR * 0.44;
}
"""
	var sand_mat := ShaderMaterial.new()
	sand_mat.shader = sand_shader
	mesh_inst.material_override = sand_mat
	ground.add_child(mesh_inst)
	add_child(ground)

	# Natural irregular stone-rimmed desert bluff plateau under the ribat (stylized toon + ink outline!)
	var bluff := AssetLoader.instantiate_model(["desert_bluff"], 0.88)
	if bluff != null:
		bluff.position = Vector3(0.0, -0.04, 0.0)
		bluff.scale *= Vector3(1.12, 0.82, 1.12)
		AssetLoader.apply_stylized_toon_to_node(bluff, 0.026)
		add_child(bluff)

func _setup_panoramic_vista() -> void:
	# Large curved unshaded panoramic backdrop cylinder/arc positioned cleanly behind the arena!
	var tex := AssetLoader.load_texture(["desert_vista_backdrop.jpg", "desert_vista_backdrop"], "textures")
	if tex == null:
		push_warning("DesertEnvironment: desert_vista_backdrop.jpg not found!")
		return

	var radius := 68.0
	var center_z := 10.0
	var y_bottom := -12.0
	var y_top := 42.0
	var height := y_top - y_bottom # 54.0m
	# 16:9 aspect ratio (1.778) -> arc_len = 54.0 * 1.778 = 96.0m -> span = 1.412 rad (~81 deg)
	var arc_span := (height * (16.0 / 9.0)) / radius
	var segs := 40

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

		# Triangle 1 (inward facing toward camera at +Z)
		st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(bl)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(br)
		st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(tr)

		# Triangle 2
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
uniform vec3 zenith_sky : source_color = vec3(0.180, 0.557, 0.902); // #2E8EE6

void fragment() {
	vec2 uv = clamp(UV, vec2(0.002), vec2(0.998));
	vec3 col = texture(vista_tex, uv).rgb;
	// Smoothly feather top 6% into exact zenith sky blue so no seam ever shows
	float top_feather = smoothstep(0.06, 0.0, uv.y);
	col = mix(col, zenith_sky, top_feather);
	ALBEDO = col;
}
"""
	var vmat := ShaderMaterial.new()
	vmat.shader = vista_shader
	vmat.set_shader_parameter("vista_tex", tex)
	mi.material_override = vmat
	add_child(mi)

func _setup_foreground_rocks() -> void:
	# Stylized comic-3D sandstone rocks around the foreground perimeter of the fortress base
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
