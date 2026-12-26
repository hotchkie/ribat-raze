class_name EnemyFighter
extends RigidBody3D

signal fighter_eliminated(fighter: EnemyFighter, pos: Vector3)

enum AnimState { ALIVE_IDLE, TAUNT, PANIC, FALLING, DEAD }

var max_hp: float = 95.0
var hp: float = 95.0
var is_boss: bool = false
var turban_color: Color = Color(0.2, 0.48, 0.22)

var _state: AnimState = AnimState.ALIVE_IDLE
var _eliminated: bool = false
var _visual_root: Node3D
var _anim_player: AnimationPlayer
var _taunt_timer: float = 5.0
var _panic_timer: float = 0.0
var _fall_time: float = 0.0
var _support_check_timer: float = 0.0
var _dot_dps: float = 0.0
var _dot_timer: float = 0.0
var _spawn_y: float = 0.0
var _height: float = 1.62

func setup(floor_pos: Vector3, color_hex: String, boss: bool = false) -> void:
	is_boss = boss
	max_hp = 240.0 if boss else 95.0
	hp = max_hp
	turban_color = Color.html(color_hex)
	_taunt_timer = randf_range(3.5, 8.0)
	_support_check_timer = randf_range(0.0, 0.06)

	_height = 1.92 if boss else 1.62
	position = Vector3(floor_pos.x, floor_pos.y + _height * 0.5, floor_pos.z)
	_spawn_y = position.y

	mass = 1.6 if boss else 1.0
	axis_lock_linear_z = false
	axis_lock_angular_x = false
	axis_lock_angular_y = false
	linear_damp = 0.35
	angular_damp = 2.4
	can_sleep = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36 if boss else 0.30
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
	if _state == AnimState.DEAD or _state == AnimState.FALLING or not freeze:
		return
	_state = AnimState.PANIC
	_panic_timer = 0.70
	if _anim_player != null and _anim_player.has_animation("panic"):
		_anim_player.play("panic", 0.08, 1.15)

func _on_body_entered(body: Node) -> void:
	if _state == AnimState.DEAD:
		return
	if body is FortressBlock:
		var blk: FortressBlock = body
		if not blk.freeze:
			var rel_vel := (blk.linear_velocity - linear_velocity).length()
			var downward_crush := blk.linear_velocity.y < -1.5 and blk.global_position.y > global_position.y - 0.15
			if rel_vel > 2.2 or downward_crush:
				wake_physics()
				var crush_dmg := blk.mass * maxf(rel_vel, 3.2) * 8.0
				take_damage(crush_dmg)

func wake_physics() -> void:
	if _state == AnimState.DEAD:
		return
	if freeze:
		freeze = false
		sleeping = false
		_state = AnimState.FALLING
		_fall_time = 0.0
		if _anim_player != null and _anim_player.has_animation("fall"):
			_anim_player.play("fall", 0.10, 1.15)
		AudioManager.play_sfx("fighter_fall", -6.0, 0.12, 240)

func _has_solid_floor_below() -> bool:
	var foot_y := global_position.y - _height * 0.5
	if foot_y <= 0.18:
		return true
	var space := get_world_3d().direct_space_state
	var exclude := [get_rid()]
	var offsets := [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.16, 0.0, 0.16),
		Vector3(-0.16, 0.0, 0.16),
		Vector3(0.16, 0.0, -0.16),
		Vector3(-0.16, 0.0, -0.16),
	]
	for off in offsets:
		var from := Vector3(global_position.x + off.x, foot_y + 0.35, global_position.z + off.z)
		var to := Vector3(global_position.x + off.x, foot_y - 0.40, global_position.z + off.z)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = exclude
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var col_obj = hit.get("collider")
			if col_obj is StaticBody3D:
				return true
			if col_obj is FortressBlock:
				var blk: FortressBlock = col_obj
				var up_dot := blk.global_transform.basis.y.normalized().dot(Vector3.UP)
				if blk.freeze and up_dot >= cos(deg_to_rad(18.0)):
					return true
	return false

func _process(delta: float) -> void:
	if _state == AnimState.DEAD:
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
	if _state == AnimState.DEAD:
		return
	if _dot_timer > 0.0:
		_dot_timer -= delta
		take_damage(_dot_dps * delta)
		if _state == AnimState.DEAD:
			return

	# Continuous support check while standing so fighters NEVER float in mid-air!
	if freeze:
		_support_check_timer += delta
		if _support_check_timer >= 0.08:
			_support_check_timer = 0.0
			if not _has_solid_floor_below():
				wake_physics()
				apply_central_impulse(Vector3(0.0, -0.65, 0.0))
		return

	_fall_time += delta
	var spd := linear_velocity.length()
	var drop := _spawn_y - global_position.y
	var tilted := global_transform.basis.y.normalized().dot(Vector3.UP) < cos(deg_to_rad(45.0))

	if global_position.y < -3.0:
		_die()
		return

	if spd > 4.8 and get_contact_count() > 0:
		take_damage(spd * 15.0)
		return

	if _fall_time > 0.25 and ((spd < 1.2 and (drop > 0.9 or tilted)) or (get_contact_count() > 0 and drop > 1.2)):
		_die()
		return

func take_damage(amount: float) -> void:
	if _state == AnimState.DEAD:
		return
	wake_physics()
	hp -= amount
	if hp <= 0.0:
		_die()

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
