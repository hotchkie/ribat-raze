class_name HangingBanner
extends RigidBody3D

# Tracks its supporting FortressBlock so the banner NEVER floats in mid-air when the wall/lintel collapses!

var attached_block: FortressBlock = null
var _detached: bool = false
var _fade_started: bool = false
var _check_timer: float = 0.0
var _ground_timer: float = 0.0
var _mesh_materials: Array[StandardMaterial3D] = []

func setup(pos: Vector3, support_block: FortressBlock = null) -> void:
	position = pos
	attached_block = support_block
	mass = 0.35
	linear_damp = 0.3
	angular_damp = 0.5
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.9, 1.4, 0.14)
	col.shape = bs
	add_child(col)

	var bglb := AssetLoader.instantiate_model(["banner_skull"], 1.55)
	if bglb != null:
		bglb.position.y = -0.75
		add_child(bglb)
		_collect_materials(bglb)

func _collect_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup := mat.duplicate() as StandardMaterial3D
					mi.set_surface_override_material(s, dup)
					_mesh_materials.append(dup)
	for child in node.get_children():
		_collect_materials(child)

func detach_and_fall() -> void:
	if _detached:
		return
	_detached = true
	freeze = false
	sleeping = false
	apply_central_impulse(Vector3(randf_range(-0.6, 0.6), -0.8, randf_range(-0.4, 0.8)))
	apply_torque_impulse(Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-0.8, 0.8)))

func _physics_process(delta: float) -> void:
	if _fade_started:
		return
	if not _detached:
		_check_timer += delta
		if _check_timer >= 0.10:
			_check_timer = 0.0
			if not is_instance_valid(attached_block):
				detach_and_fall()
				return
			if not attached_block.freeze:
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
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tw.tween_property(m, "albedo_color:a", 0.0, 0.35)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()
