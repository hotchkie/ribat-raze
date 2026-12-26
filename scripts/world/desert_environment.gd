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
			cl.position.x += delta * 0.65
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
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	# Rich clear desert blue sky (no blown-out pure white glare!)
	sky_mat.sky_top_color = Color(0.14, 0.50, 0.92)
	sky_mat.sky_horizon_color = Color(0.55, 0.82, 0.98)
	sky_mat.sky_curve = 0.08
	sky_mat.ground_horizon_color = Color(0.76, 0.60, 0.40)
	sky_mat.ground_bottom_color = Color(0.54, 0.40, 0.26)
	sky_mat.sky_energy_multiplier = 1.15
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.sky = sky

	# Balanced non-washed-out ambient & Filmic tonemapper
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.40, 0.44, 0.52)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.82
	env.tonemap_white = 1.8
	env.glow_enabled = false
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.72, 0.64)
	env.fog_density = 0.0022

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Warm directional key sunlight with crisp readable shadows
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.12
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.shadow_blur = 1.3
	sun.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	add_child(sun)

	# Subtle cool sky fill light (no shadows, never washes out dark tunics/steel)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.68, 0.80, 0.96)
	fill.light_energy = 0.20
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-28.0, -135.0, 0.0)
	add_child(fill)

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
	box.size = Vector3(180.0, 2.0, 180.0)
	col.shape = box
	col.position = Vector3(0.0, -1.0, 0.0)
	ground.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(180.0, 2.0, 180.0)
	mesh_inst.mesh = plane
	mesh_inst.position = Vector3(0.0, -1.0, 0.0)
	var sand_mat := AssetLoader.get_block_material("desert_sand", Color(0.76, 0.58, 0.36)).duplicate() as StandardMaterial3D
	sand_mat.albedo_color = Color(0.78, 0.62, 0.42)
	sand_mat.roughness = 0.92
	sand_mat.uv1_scale = Vector3(0.10, 0.10, 0.10)
	mesh_inst.material_override = sand_mat
	ground.add_child(mesh_inst)
	add_child(ground)

	# Warm sandstone-terracotta fortress courtyard plaza (zero white glare!)
	var plaza := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(15.5, 0.24, 13.5)
	plaza.mesh = pm
	plaza.position = Vector3(0.0, -0.09, 0.0)
	var plaza_mat := AssetLoader.get_block_material("stone", Color(0.68, 0.54, 0.38)).duplicate() as StandardMaterial3D
	plaza_mat.albedo_color = Color(0.68, 0.54, 0.38)
	plaza_mat.roughness = 0.90
	plaza_mat.uv1_scale = Vector3(0.28, 0.28, 0.28)
	plaza.material_override = plaza_mat
	add_child(plaza)

func _setup_background_scenery() -> void:
	var dune_mat := StandardMaterial3D.new()
	dune_mat.albedo_color = Color(0.74, 0.55, 0.34)
	dune_mat.roughness = 0.96

	var mesa_mat := StandardMaterial3D.new()
	mesa_mat.albedo_color = Color(0.58, 0.40, 0.26)
	mesa_mat.roughness = 0.94

	var dune_specs := [
		[Vector3(-28, 2.0, -34), Vector3(32, 6.5, 14)],
		[Vector3(8, 2.5, -42), Vector3(44, 8.5, 16)],
		[Vector3(34, 2.0, -32), Vector3(30, 7.0, 14)],
	]
	for spec in dune_specs:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 1.0
		m.mesh = sm
		m.position = spec[0]
		m.scale = spec[1]
		m.material_override = dune_mat
		add_child(m)

	var mesa_specs := [
		[Vector3(-24, 6.5, -52), Vector3(14, 13, 10)],
		[Vector3(22, 8.0, -56), Vector3(16, 16, 12)],
		[Vector3(0, 5.0, -64), Vector3(20, 10, 12)],
	]
	for spec in mesa_specs:
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.55
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 8
		m.mesh = cm
		m.position = spec[0]
		m.scale = spec[1]
		m.material_override = mesa_mat
		add_child(m)


func _setup_clouds() -> void:
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.98, 0.98, 1.0, 0.92)
	cmat.roughness = 1.0
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var cloud_positions := [
		Vector3(-22.0, 23.0, -34.0),
		Vector3(14.0, 26.5, -40.0),
		Vector3(-6.0, 29.0, -46.0),
		Vector3(32.0, 21.5, -32.0),
	]
	for cp in cloud_positions:
		var root := Node3D.new()
		root.position = cp
		for puff in [
			[Vector3(-2.6, -0.3, 0.0), Vector3(3.2, 1.6, 1.8)],
			[Vector3(0.0, 0.4, 0.0), Vector3(4.2, 2.2, 2.2)],
			[Vector3(2.8, -0.2, 0.0), Vector3(3.0, 1.5, 1.7)],
		]:
			var m := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 1.0
			m.mesh = sm
			m.position = puff[0]
			m.scale = puff[1]
			m.material_override = cmat
			root.add_child(m)
		add_child(root)
		_clouds.append(root)
