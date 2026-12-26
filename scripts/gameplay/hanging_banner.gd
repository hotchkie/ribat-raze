class_name HangingBanner
extends RigidBody3D

var attached_block: FortressBlock = null
var _detached: bool = false
var _ground_timer: float = 0.0
var _fade_started: bool = false
var _check_timer: float = 0.0
var _mesh_materials: Array[ShaderMaterial] = []
var _host_local := Transform3D.IDENTITY
var _bound_to_host: bool = false

func setup(pos: Vector3, host: FortressBlock) -> void:
	attached_block = host
	position = pos
	mass = 0.35
	linear_damp = 0.4
	angular_damp = 0.8
	can_sleep = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.9, 1.4, 0.14)
	col.shape = bs
	add_child(col)

	# Banners are pinned to their host wall/deck: they ride the host's transform and
	# never fall on spawn. They only detach once the host breaks, wakes, or tilts.
	collision_layer = 0
	collision_mask = 0
	call_deferred("_bind_to_host")

	var bglb := AssetLoader.instantiate_model(["banner_skull"], 1.55)
	if bglb != null:
		bglb.position.y = -0.75
		add_child(bglb)
		_mesh_materials = AssetLoader.apply_stylized_toon_to_node(bglb, 0.018)

func _bind_to_host() -> void:
	if _detached or not is_instance_valid(attached_block) or not is_inside_tree():
		return
	_host_local = attached_block.global_transform.affine_inverse() * global_transform
	_bound_to_host = true

func detach_and_fall() -> void:
	if _detached:
		return
	_detached = true
	collision_layer = 1
	collision_mask = 1
	freeze = false
	sleeping = false
	apply_central_impulse(Vector3(randf_range(-0.6, 0.6), -0.8, randf_range(-0.4, 0.8)))
	apply_torque_impulse(Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-0.8, 0.8)))

func _physics_process(delta: float) -> void:
	if _fade_started:
		return
	if not _detached:
		if _bound_to_host and is_instance_valid(attached_block) and attached_block.is_inside_tree():
			global_transform = attached_block.global_transform * _host_local
		_check_timer += delta
		if _check_timer >= 0.10:
			_check_timer = 0.0
			if not is_instance_valid(attached_block):
				detach_and_fall()
				return
			# A host that merely woke up but is still standing (small settle) keeps its banner.
			# Detach only when the host has actually dropped, shifted, or tilted.
			var host_drop: float = attached_block._initial_pos.y - attached_block.global_position.y
			var host_shift := Vector2(
				attached_block.global_position.x - attached_block._initial_pos.x,
				attached_block.global_position.z - attached_block._initial_pos.z
			).length()
			if host_drop >= 0.45 or host_shift >= 0.60 or attached_block.is_collapsed():
				detach_and_fall()
				return
			var up_dot := attached_block.global_transform.basis.y.normalized().dot(Vector3.UP)
			if up_dot < cos(deg_to_rad(18.0)):
				detach_and_fall()
				return
	else:
		if global_position.y < 1.8 or linear_velocity.length() < 0.8:
			_ground_timer += delta
			if _ground_timer >= 1.0:
				_begin_fade()

func _begin_fade() -> void:
	if _fade_started:
		return
	_fade_started = true
	collision_layer = 0
	collision_mask = 0
	freeze = true
	if not _mesh_materials.is_empty():
		var tw := create_tween()
		tw.set_parallel(true)
		for m in _mesh_materials:
			AssetLoader.prepare_toon_material_for_fade(m)
			tw.tween_property(m, "shader_parameter/alpha", 0.0, 0.35)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()
