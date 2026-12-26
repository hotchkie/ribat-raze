class_name DesertEnvironment
extends Node3D

var camera: Camera3D
var _camera_base_pos := Vector3(1.8, 8.2, 24.5)
var _camera_look_target := Vector3(0.0, 6.4, 0.0)
var _shake_trauma: float = 0.0
var _home_mode: bool = false
var _home_time: float = 0.0
var _rng := RandomNumberGenerator.new()
var _clouds: Array[Node3D] = []

func _ready() -> void:
	_rng.randomize()
	_setup_sky_and_lighting()
	_setup_camera()
	_setup_ground()
	_setup_background_scenery()
	_setup_clouds()

func set_home_mode(enabled: bool) -> void:
	_home_mode = enabled
	if not enabled and camera != null:
		camera.look_at_from_position(_camera_base_pos, _camera_look_target, Vector3.UP)

func _process(delta: float) -> void:
	for cl in _clouds:
		if is_instance_valid(cl):
			cl.position.x += delta * 0.48
			if cl.position.x > 46.0:
				cl.position.x = -46.0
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

	# Custom vibrant sunlit desert sky shader (cerulean upper -> azure mid -> creamy-gold horizon + glowing sun!)
	var sky := Sky.new()
	var sky_shader := Shader.new()
	sky_shader.code = """
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.14, 0.54, 0.92);
uniform vec3 mid_color : source_color = vec3(0.46, 0.78, 0.96);
uniform vec3 horizon_color : source_color = vec3(0.97, 0.85, 0.61);
uniform vec3 ground_color : source_color = vec3(0.82, 0.63, 0.38);
uniform vec3 sun_dir = vec3(-0.42, 0.34, -0.84);

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 col;
	if (y >= 0.0) {
		float t_mid = smoothstep(0.0, 0.20, y);
		float t_top = smoothstep(0.16, 0.62, y);
		col = mix(horizon_color, mid_color, t_mid);
		col = mix(col, top_color, t_top);
	} else {
		col = mix(horizon_color, ground_color, smoothstep(0.0, -0.25, y));
	}
	vec3 sdir = normalize(sun_dir);
	float sdot = max(dot(d, sdir), 0.0);
	float sun_disc = smoothstep(0.9965, 0.9988, sdot);
	float sun_halo = pow(sdot, 18.0) * 0.42 + pow(sdot, 5.0) * 0.14;
	col += vec3(1.0, 0.92, 0.72) * sun_halo;
	col = mix(col, vec3(1.0, 0.97, 0.86), sun_disc);
	COLOR = col;
}
"""
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = sky_shader
	sky.sky_material = sky_mat
	env.sky = sky

	# Rich warm-sunlit ambient + Filmic tonemapping (cohesive illustrated 3D mobile-game look!)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.62, 0.72)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.84
	env.tonemap_white = 2.0
	env.glow_enabled = false
	# Very light golden desert atmospheric haze (never turns the sky gray!)
	env.fog_enabled = true
	env.fog_light_color = Color(0.92, 0.78, 0.56)
	env.fog_density = 0.0005
	env.fog_sky_affect = 0.0

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Warm golden key sunlight casting crisp readable shadows
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.93, 0.80)
	sun.light_energy = 1.06
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.shadow_blur = 1.35
	sun.rotation_degrees = Vector3(-40.0, 36.0, 0.0)
	add_child(sun)

	# Cool cerulean sky fill from opposite side for sculpted 3D form separation
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.58, 0.78, 0.98)
	fill.light_energy = 0.24
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-26.0, -135.0, 0.0)
	add_child(fill)

	# Subtle warm desert sand bounce rim light from below-front
	var bounce := DirectionalLight3D.new()
	bounce.light_color = Color(0.98, 0.76, 0.48)
	bounce.light_energy = 0.12
	bounce.shadow_enabled = false
	bounce.rotation_degrees = Vector3(22.0, 15.0, 0.0)
	add_child(bounce)

func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 52.0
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

	var mesh_inst := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(220.0, 2.0, 220.0)
	mesh_inst.mesh = plane
	mesh_inst.position = Vector3(0.0, -1.0, 0.0)
	var sand_mat := AssetLoader.get_block_material("desert_sand", Color(0.90, 0.72, 0.44)).duplicate() as StandardMaterial3D
	sand_mat.albedo_color = Color(0.78, 0.60, 0.38)
	sand_mat.roughness = 0.90
	sand_mat.uv1_scale = Vector3(0.09, 0.09, 0.09)
	mesh_inst.material_override = sand_mat
	ground.add_child(mesh_inst)
	add_child(ground)

	# Natural irregular stone-rimmed desert bluff plateau under the ribat (replaces flat tiled rectangle!)
	var bluff := AssetLoader.instantiate_model(["desert_bluff"], 0.88)
	if bluff != null:
		bluff.position = Vector3(0.0, -0.04, 0.0)
		bluff.scale *= Vector3(1.12, 0.82, 1.12)
		add_child(bluff)

func _setup_background_scenery() -> void:
	# 1. Sweeping S-curved golden sand dunes (left, center-mid, right)
	var dune_placements := [
		[Vector3(-22.0, -0.4, -26.0), Vector3(1.15, 1.05, 1.0), 8.0],
		[Vector3( 14.0, -0.5, -34.0), Vector3(1.30, 1.20, 1.1), -6.0],
		[Vector3(-36.0, -0.4, -14.0), Vector3(0.90, 0.85, 0.9), 22.0],
		[Vector3( 36.0, -0.4, -16.0), Vector3(0.95, 0.90, 0.9), -18.0],
	]
	for d in dune_placements:
		var dn := AssetLoader.instantiate_model(["desert_dune_ridge"], 6.2)
		if dn != null:
			dn.position = d[0]
			dn.scale *= d[1]
			dn.rotation_degrees.y = d[2]
			add_child(dn)

	# 2. Dramatic jagged erosion-carved sandstone canyon & mesa mountain ranges (NO CONES!)
	var mesa_r := AssetLoader.instantiate_model(["desert_mesa_range"], 18.5)
	if mesa_r != null:
		mesa_r.position = Vector3(24.0, -0.5, -48.0)
		mesa_r.rotation_degrees.y = -14.0
		add_child(mesa_r)

	var mesa_l := AssetLoader.instantiate_model(["desert_mesa_left"], 14.5)
	if mesa_l != null:
		mesa_l.position = Vector3(-28.0, -0.5, -52.0)
		mesa_l.rotation_degrees.y = 12.0
		add_child(mesa_l)

	var mesa_far := AssetLoader.instantiate_model(["desert_mesa_range"], 11.5)
	if mesa_far != null:
		mesa_far.position = Vector3(-4.0, -0.5, -62.0)
		mesa_far.rotation_degrees.y = 4.0
		add_child(mesa_far)

	# 3. Desert oasis palm tree clusters (right midground like concept art + subtle left distant pair)
	var palm_specs := [
		[Vector3(14.5, -0.1, -13.5), 6.2, -18.0],
		[Vector3(16.8, -0.1, -16.5), 5.1,  35.0],
		[Vector3(12.2, -0.1, -18.0), 4.6, 110.0],
		[Vector3(-16.5, -0.1, -17.0), 5.4, 24.0],
		[Vector3(-18.8, -0.1, -20.0), 4.5, -42.0],
	]
	for p in palm_specs:
		var palm := AssetLoader.instantiate_model(["desert_palm"], p[1])
		if palm != null:
			palm.position = p[0]
			palm.rotation_degrees.y = p[2]
			add_child(palm)

	# 4. Sculpted sandstone boulders & desert scrub framing the vista
	var boulder_specs := [
		[Vector3(-11.5, -0.15,  4.2), 1.45,  15.0],
		[Vector3( 11.8, -0.15,  3.8), 1.55, -28.0],
		[Vector3(-14.2, -0.15, -6.5), 2.10,  42.0],
		[Vector3( 13.5, -0.15, -8.2), 2.25, -55.0],
		[Vector3( -9.8, -0.15, -11.5), 1.80,  75.0],
		[Vector3(  9.5, -0.15, -12.0), 1.70, 120.0],
	]
	for b in boulder_specs:
		var bld := AssetLoader.instantiate_model(["desert_boulder"], b[1])
		if bld != null:
			bld.position = b[0]
			bld.rotation_degrees.y = b[2]
			add_child(bld)

func _setup_clouds() -> void:
	# Position sculpted stylized fluffy white clouds directly inside the upper sky frustum!
	var cloud_specs := [
		[Vector3(-18.0, 14.2, -36.0), 2.8,  5.0],
		[Vector3( 11.5, 16.0, -40.0), 3.4, -8.0],
		[Vector3( -2.5, 18.2, -45.0), 3.0,  3.0],
		[Vector3( 28.0, 13.0, -34.0), 2.6, -12.0],
		[Vector3(-34.0, 15.5, -42.0), 3.1, 10.0],
	]
	for cs in cloud_specs:
		var cl := AssetLoader.instantiate_model(["fluffy_cloud"], cs[1])
		if cl != null:
			cl.position = cs[0]
			cl.rotation_degrees.y = cs[2]
			add_child(cl)
			_clouds.append(cl)
