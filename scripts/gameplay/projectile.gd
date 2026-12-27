class_name ShellProjectile
extends Node3D

signal detonated(pos: Vector3, weapon_data: Dictionary, base_damage: float, impact_dir: Vector3, direct_hit_body: Object)
signal cluster_split_requested(pos: Vector3, vel: Vector3, weapon_data: Dictionary, base_damage: float)

var weapon_data: Dictionary = {}
var base_damage: float = 95.0
var velocity: Vector3 = Vector3.ZERO
var gravity: float = 18.0
var is_bomblet: bool = false

var _pierce_left: int = 0
var _burrow_delay: float = 0.0
var _burrowing: bool = false
var _has_split: bool = false
var _age: float = 0.0
var _hit_ids: Dictionary = {}
var _visual: Node3D
var _burrow_target: Object = null

func setup(start_pos: Vector3, launch_vel: Vector3, wdata: Dictionary, dmg: float, bomblet: bool = false) -> void:
	position = start_pos
	velocity = launch_vel
	weapon_data = wdata
	base_damage = dmg
	is_bomblet = bomblet

	var special := str(wdata.get("special", "balanced"))
	if special == "pierce":
		_pierce_left = int(wdata.get("pierce_count", 2))
	elif special == "bunker_burrow":
		_pierce_left = 1

	_build_visual()

func _build_visual() -> void:
	var wid := str(weapon_data.get("id", "standard"))
	var target_h := 0.38 if is_bomblet else 0.65
	var glb := AssetLoader.instantiate_model(["shell_" + wid, "shell_standard"], target_h)
	if glb != null:
		# Rotate +X shell mesh to point along -Z forward
		glb.rotation_degrees.y = 90.0
		_visual = glb
		add_child(_visual)
	else:
		var body := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.18 if is_bomblet else 0.28
		sm.height = sm.radius * 2.0
		body.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.html(str(weapon_data.get("shell_color", "#4F6D3A")))
		mat.metallic = 0.6
		mat.roughness = 0.3
		body.material_override = mat
		_visual = body
		add_child(_visual)

func _physics_process(delta: float) -> void:
	_age += delta
	if _age > 5.0 or position.y < -6.0 or position.z < -45.0:
		queue_free()
		return

	if _burrowing:
		_burrow_delay -= delta
		position += velocity * delta * 0.22
		if _burrow_delay <= 0.0:
			_explode(position, _burrow_target if is_instance_valid(_burrow_target) else null)
		return

	# Cluster shell splits mid-flight approaching the fortress
	if not is_bomblet and not _has_split and str(weapon_data.get("special", "")) == "cluster_split":
		if _age > 0.32 and position.z < 7.5:
			_has_split = true
			cluster_split_requested.emit(position, velocity, weapon_data, base_damage)
			queue_free()
			return

	var next_vel := velocity + Vector3(0.0, -gravity * delta, 0.0)
	var next_pos := position + (velocity + next_vel) * 0.5 * delta

	if velocity.length_squared() > 0.2:
		look_at(position + velocity.normalized(), Vector3.UP)

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(position, next_pos)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)

	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		var hit_pos: Vector3 = hit.get("position", next_pos)
		var cid := collider.get_instance_id() if collider != null else 0

		if collider is FortressBlock and not _hit_ids.has(cid):
			_hit_ids[cid] = true
			var special := str(weapon_data.get("special", "balanced"))
			if special == "pierce" and _pierce_left > 0:
				_pierce_left -= 1
				var aff: Dictionary = weapon_data.get("affinity", {})
				var mult := float(aff.get(collider.material_id, 1.0))
				collider.take_damage(base_damage * 0.9, str(weapon_data.get("id", "ap")), mult, false)
				position = hit_pos + velocity.normalized() * 0.45
				velocity = next_vel * 0.86
				return
			elif special == "bunker_burrow" and _pierce_left > 0:
				_pierce_left -= 1
				var aff2: Dictionary = weapon_data.get("affinity", {})
				var mult2 := float(aff2.get(collider.material_id, 1.5))
				collider.take_damage(base_damage * 0.6, "bunker_buster", mult2, false)
				_burrowing = true
				_burrow_target = collider
				_burrow_delay = 0.14
				position = hit_pos
				return
		_explode(hit_pos, collider)
		return

	position = next_pos
	velocity = next_vel

func _explode(pos: Vector3, direct_hit_body: Object = null) -> void:
	detonated.emit(pos, weapon_data, base_damage, velocity.normalized(), direct_hit_body)
	queue_free()
