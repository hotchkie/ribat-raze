class_name EnemyFighter
extends RigidBody3D

signal fighter_eliminated(fighter: EnemyFighter, pos: Vector3)

enum AnimState { ALIVE_IDLE, TAUNT, PANIC, STAGGERED, FALLING, RECOVERING, DEAD }

var max_hp: float = 95.0
var hp: float = 95.0
var is_boss: bool = false
var turban_color: Color = Color(0.2, 0.48, 0.22)
var knockdown_threshold: float = 6.5

var _state: AnimState = AnimState.ALIVE_IDLE
var _eliminated: bool = false
var _visual_root: Node3D
var _anim_player: AnimationPlayer
var _taunt_timer: float = 5.0
var _panic_timer: float = 0.0
var _fall_time: float = 0.0
var _settle_timer: float = 0.0
var _no_floor_time: float = 0.0
var _support_check_timer: float = 0.0
var _dot_dps: float = 0.0
var _dot_timer: float = 0.0
var _spawn_y: float = 0.0
var _knockdown_start_y: float = 0.0
var _peak_fall_speed: float = 0.0
var _height: float = 2.08

func setup(floor_pos: Vector3, color_hex: String, boss: bool = false) -> void:
	is_boss = boss
	max_hp = 240.0 if boss else 95.0
	hp = max_hp
	knockdown_threshold = 9.0 if boss else 6.5
	turban_color = Color.html(color_hex)
	_taunt_timer = randf_range(3.5, 8.0)
	_support_check_timer = randf_range(0.0, 0.05)

	_height = 2.45 if boss else 2.08
	position = Vector3(floor_pos.x, floor_pos.y + _height * 0.5, floor_pos.z)
	_spawn_y = position.y
	_knockdown_start_y = position.y

	mass = 1.6 if boss else 1.0
	axis_lock_linear_z = false
	axis_lock_angular_x = false
	axis_lock_angular_y = false
	linear_damp = 0.42
	angular_damp = 2.8
	can_sleep = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42 if boss else 0.35
	cap.height = _height
	col.shape = cap
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.position = Vector3(0.0, -_height * 0.5, 0.0)
	add_child(_visual_root)

	var variant := "fighter_grunt"
	var hex_up := color_hex.to_upper()
	if boss or hex_up == "#B62A24" or hex_up == "#B82D24" or hex_up == "#9E1B1B" or hex_up == "#22252A":
		variant = "fighter_commander"
	elif hex_up == "#7B3F8C" or hex_up == "#7C3BA8":
		variant = "fighter_heavy"
	elif hex_up == "#D97724" or hex_up == "#D86E1F" or hex_up == "#B58D59":
		variant = "fighter_sniper"

	var model_aliases: Array[String] = []
	if boss:
		model_aliases = ["fighter_commander", "boss_commander", "fighter_grunt"]
	else:
		model_aliases = [variant, "fighter_grunt", "fighter_green"]

	var glb := AssetLoader.instantiate_model(model_aliases, _height)
	if glb != null:
		glb.rotation_degrees.y = 0.0
		_visual_root.add_child(glb)
		AssetLoader.apply_stylized_toon_to_node(glb, 0.018)
		_setup_animations(glb)

	add_to_group("enemy_fighters")
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)

func _setup_animations(root: Node) -> void:
	_anim_player = _find_animation_player(root)
	if _anim_player == null:
		return
	for loop_name in ["idle", "fall"]:
		if _anim_player.has_animation(loop_name):
			_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
	for once_name in ["taunt", "panic", "death"]:
		if _anim_player.has_animation(once_name):
			_anim_player.get_animation(once_name).loop_mode = Animation.LOOP_NONE
	_anim_player.animation_finished.connect(_on_animation_finished)

	_state = AnimState.ALIVE_IDLE
	if _anim_player.has_animation("idle"):
		_anim_player.play("idle", 0.0, randf_range(0.92, 1.12))
		var idle_len := _anim_player.get_animation("idle").length
		if idle_len > 0.05:
			_anim_player.seek(randf_range(0.0, idle_len), true)

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func get_animation_player() -> AnimationPlayer:
	return _anim_player

func is_alive() -> bool:
	return _state != AnimState.DEAD and not _eliminated

func get_anim_state_name() -> String:
	return AnimState.keys()[_state]

func _on_animation_finished(anim_name: StringName) -> void:
	if _state == AnimState.DEAD:
		if _anim_player != null:
			_anim_player.stop(false)
		return
	if String(anim_name) == "taunt" and _state == AnimState.TAUNT and freeze:
		_state = AnimState.ALIVE_IDLE
		if _anim_player != null and _anim_player.has_animation("idle"):
			_anim_player.play("idle", 0.18, randf_range(0.92, 1.12))

func trigger_panic() -> void:
	if _state == AnimState.DEAD or _state == AnimState.FALLING or _state == AnimState.STAGGERED or _state == AnimState.RECOVERING or not freeze:
		return
	_state = AnimState.PANIC
	_panic_timer = 0.70
	if _anim_player != null and _anim_player.has_animation("panic"):
		_anim_player.play("panic", 0.08, 1.15)

func apply_blast(blast_pos: Vector3, blast_dmg: float, impulse_vec: Vector3, close_range: bool = false) -> void:
	if _state == AnimState.DEAD:
		return
	hp -= blast_dmg
	if hp <= 0.0:
		_knockdown_physics(AnimState.FALLING)
		apply_central_impulse(impulse_vec)
		_die()
		return

	# Non-lethal blast: check if impulse is strong enough to throw the fighter off combat balance!
	var imp_mag := impulse_vec.length()
	if close_range or imp_mag >= knockdown_threshold:
		_knockdown_physics(AnimState.STAGGERED)
		apply_central_impulse(impulse_vec)
		var torque_axis := impulse_vec.cross(Vector3.UP)
		if torque_axis.length_squared() > 0.01:
			apply_torque_impulse(torque_axis.normalized() * clampf(imp_mag * 0.25, 0.8, 3.2))
	else:
		# Braced combat stance absorbs light blast shockwaves without tipping over!
		trigger_panic()

func _on_body_entered(body: Node) -> void:
	if _state == AnimState.DEAD or _state == AnimState.RECOVERING:
		return
	if body is FortressBlock:
		var blk: FortressBlock = body
		if not blk.freeze:
			var rel_vel := (blk.linear_velocity - linear_velocity).length()
			var momentum := blk.mass * rel_vel
			var downward_crush := blk.linear_velocity.y < -2.2 and blk.global_position.y > global_position.y + 0.15
			# Only heavy falling/colliding masonry crushes a fighter!
			if momentum >= 6.0 or (downward_crush and blk.mass >= 0.8):
				var crush_dmg := blk.mass * maxf(rel_vel, 3.5) * 12.0
				take_damage(crush_dmg, true)

func wake_physics() -> void:
	_knockdown_physics(AnimState.FALLING)

func _knockdown_physics(target_state: AnimState) -> void:
	if _state == AnimState.DEAD:
		return
	if freeze:
		freeze = false
		sleeping = false
		_state = target_state
		_fall_time = 0.0
		_settle_timer = 0.0
		_knockdown_start_y = global_position.y
		_peak_fall_speed = 0.0
		if _anim_player != null and _anim_player.has_animation("fall"):
			_anim_player.play("fall", 0.10, 1.15)
		AudioManager.play_sfx("fighter_fall", -6.0, 0.12, 240)

func _query_floor_below(max_tilt_deg: float = 28.0) -> Dictionary:
	var foot_y := global_position.y - _height * 0.5
	if foot_y <= 0.22:
		return {"valid": true, "y": 0.0}
	var space := get_world_3d().direct_space_state
	var exclude := [get_rid()]
	var offsets := [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.20, 0.0, 0.20),
		Vector3(-0.20, 0.0, 0.20),
		Vector3(0.20, 0.0, -0.20),
		Vector3(-0.20, 0.0, -0.20),
	]
	var cos_limit := cos(deg_to_rad(max_tilt_deg))
	for off in offsets:
		var from := Vector3(global_position.x + off.x, foot_y + 0.45, global_position.z + off.z)
		var to := Vector3(global_position.x + off.x, foot_y - 0.55, global_position.z + off.z)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = exclude
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var col_obj = hit.get("collider")
			var hit_pos: Vector3 = hit.get("position", Vector3(global_position.x, foot_y, global_position.z))
			if col_obj is StaticBody3D:
				return {"valid": true, "y": hit_pos.y}
			if col_obj is FortressBlock:
				var blk: FortressBlock = col_obj
				if not blk.is_collapsed():
					var up_dot := blk.global_transform.basis.y.normalized().dot(Vector3.UP)
					# Allow standing on settled or slightly vibrating decks (< 28 deg tilt, not plummeting!)
					if up_dot >= cos_limit and blk.linear_velocity.y > -2.5:
						return {"valid": true, "y": hit_pos.y}
	return {"valid": false, "y": foot_y}

func _has_solid_floor_below() -> bool:
	return bool(_query_floor_below(28.0).get("valid", false))

func _query_recovery_surface() -> Dictionary:
	# When knocked down, check vertically below center-of-mass for a stable surface to stand back up on!
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(global_position.x, global_position.y + 0.6, global_position.z),
		Vector3(global_position.x, global_position.y - 1.5, global_position.z)
	)
	q.exclude = [get_rid()]
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col_obj = hit.get("collider")
		var hit_pos: Vector3 = hit.get("position", global_position)
		if col_obj is StaticBody3D:
			return {"valid": true, "y": hit_pos.y}
		if col_obj is FortressBlock:
			var blk: FortressBlock = col_obj
			if not blk.is_collapsed():
				var up_dot := blk.global_transform.basis.y.normalized().dot(Vector3.UP)
				if up_dot >= cos(deg_to_rad(28.0)) and blk.linear_velocity.length() < 1.2:
					return {"valid": true, "y": hit_pos.y}
	if global_position.y <= 1.2:
		return {"valid": true, "y": 0.0}
	return {"valid": false, "y": 0.0}

func _begin_get_up(surface_y: float) -> void:
	if _state == AnimState.DEAD or _state == AnimState.RECOVERING:
		return
	_state = AnimState.RECOVERING
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

	var stand_pos := Vector3(global_position.x, surface_y + _height * 0.5, global_position.z)
	_spawn_y = stand_pos.y
	_knockdown_start_y = stand_pos.y
	_fall_time = 0.0
	_settle_timer = 0.0
	_peak_fall_speed = 0.0
	_no_floor_time = 0.0

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", stand_pos, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "rotation", Vector3.ZERO, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(_finish_get_up)

func _finish_get_up() -> void:
	if _state != AnimState.RECOVERING:
		return
	rotation = Vector3.ZERO
	_state = AnimState.TAUNT
	if _anim_player != null and _anim_player.has_animation("taunt"):
		_anim_player.play("taunt", 0.12, 1.1)
		AudioManager.play_sfx("fighter_taunt", -9.0, 0.12, 700)
	else:
		_state = AnimState.ALIVE_IDLE

func _process(delta: float) -> void:
	if _state == AnimState.DEAD or _state == AnimState.RECOVERING:
		return
	if _state == AnimState.PANIC:
		_panic_timer -= delta
		if _panic_timer <= 0.0 and freeze:
			_state = AnimState.ALIVE_IDLE
			if _anim_player != null and _anim_player.has_animation("idle"):
				_anim_player.play("idle", 0.18, randf_range(0.92, 1.12))
	elif _state == AnimState.ALIVE_IDLE and freeze:
		_taunt_timer -= delta
		if _taunt_timer <= 0.0:
			_taunt_timer = randf_range(4.0, 8.5)
			if _anim_player != null and _anim_player.has_animation("taunt"):
				_state = AnimState.TAUNT
				_anim_player.play("taunt", 0.14, randf_range(0.95, 1.12))
				AudioManager.play_sfx("fighter_taunt", -10.0, 0.14, 900)

func _physics_process(delta: float) -> void:
	if _state == AnimState.DEAD or _state == AnimState.RECOVERING:
		return
	if _dot_timer > 0.0:
		_dot_timer -= delta
		take_damage(_dot_dps * delta, false)
		if _state == AnimState.DEAD:
			return

	# Solid combat balance while standing: only fall if floor truly disappears or tilts > 28 deg for > 0.15s!
	if freeze:
		_support_check_timer += delta
		if _support_check_timer >= 0.05:
			var step := _support_check_timer
			_support_check_timer = 0.0
			if not _has_solid_floor_below():
				_no_floor_time += step
				if _no_floor_time >= 0.15:
					_knockdown_physics(AnimState.FALLING)
					apply_central_impulse(Vector3(0.0, -0.8, 0.0))
			else:
				_no_floor_time = 0.0
		return

	# Unfrozen (STAGGERED or FALLING): track drop height, fall speed, and settling!
	_fall_time += delta
	if linear_velocity.y < 0.0:
		_peak_fall_speed = maxf(_peak_fall_speed, -linear_velocity.y)

	var spd := linear_velocity.length()
	var ang_spd := angular_velocity.length()
	var total_drop := _knockdown_start_y - global_position.y

	if global_position.y < -3.0:
		_die()
		return

	# True lethal fall condition: real fall distance (>= 2.0m) OR high-speed impact (>= 4.8 m/s) from a real drop!
	if get_contact_count() > 0:
		if _peak_fall_speed >= 4.8 and total_drop >= 1.25:
			_die()
			return
		if total_drop >= 2.0 and spd < 2.2:
			_die()
			return

	# Check if fighter has settled on a still-standing surface -> GET BACK UP!
	if spd < 0.95 and ang_spd < 1.25:
		_settle_timer += delta
		if _settle_timer >= 0.85:
			if total_drop >= 2.0:
				_die()
				return
			var surf := _query_recovery_surface()
			if bool(surf.get("valid", false)):
				_begin_get_up(float(surf.get("y", 0.0)))
			else:
				_settle_timer = 0.0
	else:
		_settle_timer = 0.0

func take_damage(amount: float, knock_down: bool = false) -> void:
	if _state == AnimState.DEAD:
		return
	hp -= amount
	if hp <= 0.0:
		_knockdown_physics(AnimState.FALLING)
		_die()
		return
	if knock_down:
		_knockdown_physics(AnimState.STAGGERED)

func apply_dot(dps: float, duration: float) -> void:
	_dot_dps = max(_dot_dps, dps)
	_dot_timer = max(_dot_timer, duration)

func _die() -> void:
	if _state == AnimState.DEAD:
		return
	_state = AnimState.DEAD
	if _anim_player != null:
		_anim_player.stop()
		if _anim_player.has_animation("death"):
			_anim_player.get_animation("death").loop_mode = Animation.LOOP_NONE
			_anim_player.play("death", 0.08, 1.15)

	angular_velocity = Vector3.ZERO
	linear_velocity *= 0.2
	collision_layer = 0
	collision_mask = 1

	var tw := create_tween()
	tw.tween_interval(0.75)
	tw.tween_callback(_finish_elimination)

func _finish_elimination() -> void:
	if _eliminated:
		return
	_eliminated = true
	var pos := global_position
	fighter_eliminated.emit(self, pos)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
