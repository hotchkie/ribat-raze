class_name CannonController
extends Node3D

signal fired(muzzle_pos: Vector3, launch_vel: Vector3)

var base_node: Node3D
var barrel_pivot: Node3D
var barrel_mesh_root: Node3D
var muzzle_point: Marker3D
var trajectory_root: Node3D
var aim_reticle: MeshInstance3D

var _launch_vel: Vector3 = Vector3(0.0, 6.0, -34.0)
var _gravity: float = 18.0
var _recoil_offset: float = 0.0
var _dots: Array[MeshInstance3D] = []

func _ready() -> void:
	# Mounted prominently at bottom-center foreground of the portrait camera, facing -Z!
	# Kept on the angled camera sightline so the cannon stays bottom-center.
	position = Vector3(-4.59, 5.45, 18.65)
	_build_cannon()
	_build_trajectory_dots()
	_build_reticle()
	set_aim_target(Vector3(0.0, 5.2, 2.0), 36.0, false)
	clear_trajectory()

func _build_cannon() -> void:
	base_node = Node3D.new()
	base_node.position = Vector3(0.0, -0.82, 0.0)
	add_child(base_node)

	var base_glb := AssetLoader.instantiate_model(["cannon_base"], 1.15)
	if base_glb != null:
		AssetLoader.apply_stylized_toon_to_node(base_glb, 0.016)
		base_node.add_child(base_glb)

	barrel_pivot = Node3D.new()
	barrel_pivot.position = Vector3(0.0, 0.08, 0.0)
	add_child(barrel_pivot)

	barrel_mesh_root = Node3D.new()
	barrel_pivot.add_child(barrel_mesh_root)

	var barrel_glb := AssetLoader.instantiate_model(["cannon_barrel"], 1.05)
	if barrel_glb != null:
		# Center barrel on trunnion pivot
		barrel_glb.position = Vector3(0.0, -0.45, 0.0)
		AssetLoader.apply_stylized_toon_to_node(barrel_glb, 0.016)
		barrel_mesh_root.add_child(barrel_glb)

	muzzle_point = Marker3D.new()
	muzzle_point.position = Vector3(0.0, 0.0, -1.75)
	barrel_mesh_root.add_child(muzzle_point)

func _build_trajectory_dots() -> void:
	trajectory_root = Node3D.new()
	add_child(trajectory_root)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(1.0, 0.90, 0.38, 0.88)
	dmat.emission_enabled = true
	dmat.emission = Color(1.0, 0.82, 0.25)
	dmat.emission_energy_multiplier = 2.0
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for i in range(14):
		var dot := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := lerpf(0.11, 0.06, float(i) / 14.0)
		sm.radius = r
		sm.height = r * 2.0
		dot.mesh = sm
		dot.material_override = dmat
		trajectory_root.add_child(dot)
		_dots.append(dot)

func _build_reticle() -> void:
	aim_reticle = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.34
	tm.outer_radius = 0.48
	aim_reticle.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.28, 0.16, 0.92)
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.35, 0.15)
	rmat.emission_energy_multiplier = 2.4
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_reticle.material_override = rmat
	aim_reticle.rotation_degrees.x = 90.0
	aim_reticle.visible = false
	add_child(aim_reticle)

func _process(delta: float) -> void:
	if _recoil_offset > 0.001:
		_recoil_offset = lerpf(_recoil_offset, 0.0, min(1.0, delta * 13.0))
		barrel_mesh_root.position.z = _recoil_offset
	else:
		barrel_mesh_root.position.z = 0.0

func set_aim_target(world_target: Vector3, shell_speed: float, show_reticle: bool = false) -> void:
	# Solve from the muzzle, which is where the shell actually spawns.
	# The muzzle moves when the barrel turns, so refine the solution a few times.
	var speed := clampf(shell_speed, 28.0, 48.0)
	var flight_t := 0.6
	var origin := barrel_pivot.global_position
	for _i in range(4):
		origin = muzzle_point.global_position
		var delta_vec := world_target - origin
		var horiz_vec := Vector3(delta_vec.x, 0.0, delta_vec.z)
		var dist := maxf(3.0, horiz_vec.length())
		flight_t = clampf(dist / speed, 0.25, 1.35)
		var vx := delta_vec.x / flight_t
		var vz := delta_vec.z / flight_t
		var vy := (delta_vec.y + 0.5 * _gravity * flight_t * flight_t) / flight_t
		_launch_vel = Vector3(vx, vy, vz)
		var look_pt := barrel_pivot.global_position + _launch_vel.normalized() * 6.0
		barrel_pivot.look_at(look_pt, Vector3.UP)

	if aim_reticle != null:
		aim_reticle.visible = show_reticle
		aim_reticle.global_position = world_target + Vector3(0.0, 0.0, 0.35)

	if show_reticle:
		_update_trajectory_preview(flight_t)
	else:
		clear_trajectory()

func _update_trajectory_preview(total_t: float) -> void:
	var start := muzzle_point.global_position
	for i in range(_dots.size()):
		var frac := float(i + 1) / float(_dots.size())
		var t := frac * total_t
		var p := start + _launch_vel * t + Vector3(0.0, -0.5 * _gravity * t * t, 0.0)
		_dots[i].global_position = p
		_dots[i].visible = p.y >= 0.0

func get_launch_velocity() -> Vector3:
	return _launch_vel

func clear_trajectory() -> void:
	for d in _dots:
		if is_instance_valid(d):
			d.visible = false
	if aim_reticle != null:
		aim_reticle.visible = false

func is_trajectory_visible() -> bool:
	for d in _dots:
		if is_instance_valid(d) and d.visible:
			return true
	return false

func fire() -> void:
	_recoil_offset = 0.42
	barrel_mesh_root.position.z = _recoil_offset
	clear_trajectory()
	fired.emit(muzzle_point.global_position, _launch_vel)

func set_short_framing(short_ribat: bool) -> void:
	set_framing_for_height(4.0 if short_ribat else 7.0)

func set_framing_for_height(height: float) -> void:
	# Stay on the angled sightline. Short ribats sit farther back; tall ribats
	# drop the cannon to the bottom edge so it does not cover the lower stories.
	if height < 6.6:
		position = Vector3(-5.15, 5.15, 21.05)
	elif height >= 8.2:
		position = Vector3(-6.35, 3.15, 25.4)
	else:
		position = Vector3(-4.59, 5.45, 18.65)
