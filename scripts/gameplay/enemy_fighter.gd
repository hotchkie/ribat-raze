class_name EnemyFighter
extends RigidBody3D

signal fighter_eliminated(fighter: EnemyFighter, pos: Vector3)

enum AnimState { ALIVE_IDLE, PATROL_RUN, SHOOT, JUMP, CLIMB, PANIC, STAGGERED, FALLING, RECOVERING, DEAD }

const REGULAR_MODELS: Array[String] = [
	"fighter_01", "fighter_02", "fighter_03", "fighter_04",
	"fighter_05", "fighter_06", "fighter_07", "fighter_08",
	"fighter_09", "fighter_10", "fighter_11", "fighter_12",
	"fighter_13", "fighter_14", "fighter_15", "fighter_16",
]

const BOSS_MODELS: Array[String] = [
	"boss_01_warlord",
	"boss_02_juggernaut",
	"boss_03_emir",
	"boss_04_sniper_captain",
	"boss_05_demolitionist",
	"boss_06_general",
]

const SPRITE_DIR := "res://assets/sprites/fighters/"
const SHEET_COLS := 6
const SHEET_ROWS := 6
const CELL_PX := 192.0
const FLOOR_LINE_PX := 180.0 # Flat invisible floor line inside each 192x192 cell (12px above bottom)

# v0.15.4: fighters are scaled down so a standing fighter fills ~55-65% of a story's
# interior height and heads/helmets never poke through the slab above.
const FIGHTER_SCALE := 0.78
const BOSS_SCALE := 0.66

# Row indices & per-row frame counts: [Idle 4f, Run 6f, Shoot 4f, Jump 4f, Climb 4f, Defeat 4f]
const ROW_IDLE := 0
const ROW_RUN := 1
const ROW_SHOOT := 2
const ROW_JUMP := 3
const ROW_CLIMB := 4
const ROW_DEFEAT := 5
const ROW_FRAME_COUNTS: Array[int] = [4, 6, 4, 4, 4, 4]

static var _sprite_tex_cache: Dictionary = {}

var model_id: String = "fighter_01"

var max_hp: float = 95.0
var hp: float = 95.0
var is_boss: bool = false
var turban_color: Color = Color(0.2, 0.48, 0.22)
var knockdown_threshold: float = 6.5

var _state: AnimState = AnimState.ALIVE_IDLE
var _eliminated: bool = false
var _visual_root: Node3D
var _sprite: Sprite3D
var _base_sprite_y: float = 0.0

# Frame animation playback state
var _anim_row: int = ROW_IDLE
var _anim_frame: int = 0
var _anim_timer: float = 0.0
var _anim_fps: float = 6.5
var _anim_loop: bool = true

# Autonomous pre-attack behavior state
var _action_timer: float = 2.0
var _facing_dir: float = 1.0 # +1.0 = right, -1.0 = left
var _patrol_bounds_ready: bool = false
var _patrol_min_x: float = 0.0
var _patrol_max_x: float = 0.0
var _patrol_speed: float = 1.45
var _climb_phase: float = 0.0
var _look_timer: float = 1.8
var _active_ladder: FortressBlock = null
var _climb_target_y: float = 0.0
var _climb_dest_x: float = 0.0
var _climb_dest_z: float = 0.0
var _climb_speed: float = 1.65
var _climb_cooldown: float = 1.2
var _ladder_scan_timer: float = 0.0

# Combat & physics stability state
var _panic_timer: float = 0.0
var _fall_time: float = 0.0
var _settle_timer: float = 0.0
var _no_floor_time: float = 0.0
var _support_check_timer: float = 0.0
var _crush_check_timer: float = 0.0
var _dot_dps: float = 0.0
var _dot_timer: float = 0.0
var _spawn_y: float = 0.0
var _knockdown_start_y: float = 0.0
var _peak_fall_speed: float = 0.0
var _height: float = 2.14
var _carrier: FortressBlock = null
var _carrier_foot: Vector3 = Vector3.ZERO
var _ride_start_y: float = 0.0
var _ignored_blocks: Array = []

static func _load_fighter_sheet(id_str: String, boss: bool) -> Texture2D:
	var candidates: Array[String] = [
		SPRITE_DIR + id_str + ".png",
		SPRITE_DIR + ("boss_01_warlord.png" if boss else "fighter_01.png"),
	]
	for path in candidates:
		if _sprite_tex_cache.has(path):
			return _sprite_tex_cache[path]
		if ResourceLoader.exists(path):
			var res := ResourceLoader.load(path)
			if res is Texture2D:
				_sprite_tex_cache[path] = res
				return res
	return null

func setup(floor_pos: Vector3, color_hex: String, boss: bool = false, model_override: String = "") -> void:
	is_boss = boss
	max_hp = 240.0 if boss else 95.0
	hp = max_hp
	knockdown_threshold = 9.0 if boss else 6.5
	turban_color = Color.html(color_hex)
	_support_check_timer = randf_range(0.0, 0.05)
	_patrol_speed = randf_range(0.78, 0.95) if boss else randf_range(0.85, 1.05)

	_height = (2.52 * BOSS_SCALE) if boss else (2.14 * FIGHTER_SCALE)
	position = Vector3(floor_pos.x, floor_pos.y + _height * 0.5, floor_pos.z)
	_spawn_y = position.y
	_knockdown_start_y = position.y
	_patrol_min_x = position.x
	_patrol_max_x = position.x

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

	var chosen_model := model_override
	if chosen_model == "":
		if boss:
			chosen_model = BOSS_MODELS[0]
		else:
			chosen_model = REGULAR_MODELS[randi() % REGULAR_MODELS.size()]
	model_id = chosen_model

	_setup_sprite_visual()

	# Stagger initial facing & autonomous pre-attack actions so scenes look lively immediately
	_facing_dir = 1.0 if randf() < 0.55 else -1.0
	_apply_facing()
	_enter_initial_pre_attack_state()

	add_to_group("enemy_fighters")
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)

func _setup_sprite_visual() -> void:
	_sprite = Sprite3D.new()
	_sprite.name = "FighterSprite2D"
	var tex := _load_fighter_sheet(model_id, is_boss)
	_sprite.texture = tex
	_sprite.hframes = SHEET_COLS
	_sprite.vframes = SHEET_ROWS
	_sprite.frame = 0
	_sprite.centered = true

	# Calibrate pixel_size so standing character matches _height and feet sit flush on the flat floor line
	var stand_px := 160.0 if is_boss else 146.0
	var px_size := _height / stand_px
	_sprite.pixel_size = px_size
	var floor_from_center_px := FLOOR_LINE_PX - (CELL_PX * 0.5) # 180 - 96 = 84px below sprite center
	_base_sprite_y = floor_from_center_px * px_size
	_sprite.position = Vector3(0.0, _base_sprite_y, 0.0)

	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.alpha_scissor_threshold = 0.50
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.shaded = false
	_sprite.double_sided = true
	_sprite.modulate = Color(1.0, 0.98, 0.94, 1.0)
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_sprite)

func _enter_initial_pre_attack_state() -> void:
	var roll := randf()
	if roll < 0.74:
		_set_action(AnimState.ALIVE_IDLE, ROW_IDLE, randf_range(4.5, 5.0), true, randf_range(2.5, 5.5))
	elif roll < 0.86:
		_set_action(AnimState.SHOOT, ROW_SHOOT, 8.0, true, randf_range(0.7, 1.3))
	elif roll < 0.97:
		_set_action(AnimState.PATROL_RUN, ROW_RUN, 7.6, true, randf_range(1.2, 2.2))
	else:
		_set_action(AnimState.JUMP, ROW_JUMP, 7.0, false, 0.65)
	# Randomize starting frame phase so fighters aren't synchronized
	var max_f := ROW_FRAME_COUNTS[_anim_row]
	_anim_frame = randi() % maxi(1, max_f)
	_update_sprite_frame()

func _set_action(new_state: AnimState, row: int, fps: float, loop: bool, duration: float) -> void:
	_state = new_state
	_anim_row = row
	_anim_frame = 0
	_anim_timer = 0.0
	_anim_fps = fps
	_anim_loop = loop
	_action_timer = duration
	_climb_phase = 0.0
	if _sprite != null:
		_sprite.position.y = _base_sprite_y
	_update_sprite_frame()

func _apply_facing() -> void:
	if _sprite != null:
		# Climb is back-view so don't flip awkwardly; all side-view actions flip_h when facing left
		_sprite.flip_h = (_facing_dir < 0.0) and (_anim_row != ROW_CLIMB)

func _update_sprite_frame() -> void:
	if _sprite == null:
		return
	var max_f := ROW_FRAME_COUNTS[_anim_row]
	var clamped_f := clampi(_anim_frame, 0, max_f - 1)
	_sprite.frame = _anim_row * SHEET_COLS + clamped_f
	_apply_facing()

func set_preview_pose(row_idx: int, frame_idx: int, face_right: bool = true) -> void:
	_anim_row = clampi(row_idx, 0, SHEET_ROWS - 1)
	_anim_frame = clampi(frame_idx, 0, ROW_FRAME_COUNTS[_anim_row] - 1)
	_facing_dir = 1.0 if face_right else -1.0
	_update_sprite_frame()

func get_sprite() -> Sprite3D:
	return _sprite

func get_animation_player() -> AnimationPlayer:
	return null

func is_alive() -> bool:
	return _state != AnimState.DEAD and not _eliminated

func get_anim_state_name() -> String:
	return AnimState.keys()[_state]

func trigger_panic() -> void:
	if _state == AnimState.DEAD or _state == AnimState.FALLING or _state == AnimState.STAGGERED or _state == AnimState.RECOVERING or not freeze:
		return
	_panic_timer = 0.72
	_set_action(AnimState.PANIC, ROW_JUMP, 10.0, true, 0.72)

func apply_blast(_blast_pos: Vector3, _blast_dmg: float, _impulse_vec: Vector3, _close_range: bool = false) -> void:
	if _state == AnimState.DEAD:
		return
	# Blast waves only startle fighters. They never deal damage or knock a
	# fighter off an intact deck.
	trigger_panic()

func direct_hit() -> void:
	if _state == AnimState.DEAD:
		return
	hp = 0.0
	_knockdown_physics(AnimState.FALLING)
	_die()

func _on_body_entered(body: Node) -> void:
	if _state == AnimState.DEAD or _state == AnimState.RECOVERING:
		return
	if body is FortressBlock:
		var blk: FortressBlock = body
		if not blk.freeze and not blk.is_removed():
			var rel_vel := (blk.linear_velocity - linear_velocity).length()
			var momentum := blk.mass * rel_vel
			var downward_crush := blk.linear_velocity.y < -2.2 and blk.global_position.y > global_position.y + 0.15
			if momentum >= 6.0 or (downward_crush and blk.mass >= 0.8):
				var crush_dmg := blk.mass * maxf(rel_vel, 3.5) * 12.0
				take_damage(crush_dmg, true)
				if _state == AnimState.DEAD:
					return
			# Any collapsing piece that comes down onto the fighter's head / shoulders crushes them,
			# even when it is only tipping slowly.
			if _block_presses_on_head(blk):
				crush_kill()

func crush_kill() -> void:
	if _state == AnimState.DEAD:
		return
	hp = 0.0
	_knockdown_physics(AnimState.FALLING)
	_die()

func _block_world_aabb(blk: FortressBlock) -> AABB:
	var h := blk.block_size * 0.5
	var aabb := AABB(-h, blk.block_size)
	return blk.global_transform * aabb

func _block_bottom_at(blk: FortressBlock, px: float, pz: float) -> float:
	# Lowest point of the (possibly tilted) block on the vertical line through (px, pz).
	var inv := blk.global_transform.affine_inverse()
	var h := blk.block_size * 0.5
	var best := INF
	var o := inv * Vector3(px, 0.0, pz)
	var d := inv.basis * Vector3(0.0, 1.0, 0.0)
	var tmin := -INF
	var tmax := INF
	for ax in range(3):
		var oa: float = o[ax]
		var da: float = d[ax]
		var ha: float = h[ax]
		if absf(da) < 0.00001:
			if oa < -ha or oa > ha:
				return INF
		else:
			var t1 := (-ha - oa) / da
			var t2 := (ha - oa) / da
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
	if tmin > tmax:
		return INF
	return tmin

func _block_presses_on_head(blk: FortressBlock) -> bool:
	if blk == null or not is_instance_valid(blk) or blk.freeze or blk.is_removed():
		return false
	if blk.model_alias == "wooden_ladder" or blk == _carrier:
		return false
	var foot := global_position.y - _height * 0.5
	var h := blk.block_size * 0.5
	# Test the actual oriented block against the fighter's upper body.
	# A long tilted beam's bounding box covers a lot of empty space.
	for height_frac in [0.62, 0.78, 0.94, 1.04]:
		for off in [Vector3.ZERO, Vector3(0.18, 0, 0), Vector3(-0.18, 0, 0), Vector3(0, 0, 0.15), Vector3(0, 0, -0.15)]:
			var point: Vector3 = Vector3(global_position.x, foot + _height * float(height_frac), global_position.z) + off
			var l := blk.to_local(point)
			if absf(l.x) <= h.x + 0.04 and absf(l.y) <= h.y + 0.04 and absf(l.z) <= h.z + 0.04:
				var point_vel := blk.linear_velocity + blk.angular_velocity.cross(point - blk.global_position)
				if point_vel.y < -0.6:
					return true
	return false

func _check_overhead_crush() -> void:
	if _state == AnimState.DEAD or _state == AnimState.RECOVERING or not is_inside_tree():
		return
	for n in get_tree().get_nodes_in_group("fortress_blocks"):
		if n is FortressBlock:
			var blk: FortressBlock = n
			if blk.freeze or blk.is_removed() or blk == _carrier:
				continue
			if blk.get_parent() != get_parent():
				continue
			# Releasing a stable-looking ceiling is harmless until it actually moves.
			if blk.global_position.distance_to(blk._initial_pos) < 0.20 and blk.global_transform.basis.y.normalized().dot(Vector3.UP) > 0.995:
				continue
			if _block_presses_on_head(blk):
				crush_kill()
				return

func wake_physics() -> void:
	_knockdown_physics(AnimState.FALLING)

func _release_ladder() -> void:
	if _active_ladder != null and is_instance_valid(_active_ladder):
		_active_ladder.set_meta("in_use", false)
	_active_ladder = null

func _find_reachable_ladder() -> Dictionary:
	if _climb_cooldown > 0.0 or not freeze or not is_inside_tree():
		return {"valid": false}
	var tree := get_tree()
	if tree == null:
		return {"valid": false}
	var ladders := tree.get_nodes_in_group("ribat_ladders")
	if ladders.is_empty():
		return {"valid": false}
	var foot_y := global_position.y - _height * 0.5
	for node in ladders:
		if not (node is FortressBlock) or not is_instance_valid(node):
			continue
		var blk: FortressBlock = node
		if not blk.freeze or blk.is_collapsed():
			continue
		if bool(blk.get_meta("in_use", false)):
			continue
		var lx := blk.global_position.x
		var lz := blk.global_position.z
		if absf(global_position.x - lx) > 0.95 or absf(global_position.z - lz) > 1.85:
			continue
		var bot_y := float(blk.get_meta("ladder_bottom_y", blk.global_position.y - blk.block_size.y * 0.5))
		var top_y := float(blk.get_meta("ladder_top_y", blk.global_position.y + blk.block_size.y * 0.5))
		var dest_y := -999.0
		if absf(foot_y - bot_y) <= 0.48:
			dest_y = top_y
		elif absf(foot_y - top_y) <= 0.48:
			dest_y = bot_y
		else:
			continue
		var dest_z := 0.40 if dest_y <= 0.25 else 0.0
		var cand_offsets := [0.0, -0.65, 0.65, -1.15, 1.15]
		for dx in cand_offsets:
			var cx: float = lx + dx
			var q := _query_floor_at_point(cx, dest_y, dest_z, 20.0)
			if bool(q.get("valid", false)):
				return {
					"valid": true,
					"ladder": blk,
					"target_y": float(q.get("y", dest_y)),
					"dest_x": cx,
					"dest_z": dest_z,
				}
	return {"valid": false}

func _start_ladder_climb(info: Dictionary) -> void:
	var blk: FortressBlock = info["ladder"]
	if blk == null or not is_instance_valid(blk):
		return
	_active_ladder = blk
	_active_ladder.set_meta("in_use", true)
	_climb_target_y = float(info["target_y"])
	_climb_dest_x = float(info["dest_x"])
	_climb_dest_z = float(info["dest_z"])
	# Stand cleanly on the camera-facing side of the ladder so rails/rungs never slice through the climber
	global_position.z = blk.global_position.z + blk.block_size.z * 0.5 + 0.24
	_set_action(AnimState.CLIMB, ROW_CLIMB, 7.8, true, 6.0)


# --- Riding released structures ------------------------------------------------

func _fighter_bounds() -> AABB:
	var r := 0.42 if is_boss else 0.35
	return AABB(global_position - Vector3(r, _height * 0.5, r), Vector3(r * 2.0, _height, r * 2.0))

func _intersects_block(blk: FortressBlock, tolerance: float = 0.04) -> bool:
	var fb := _fighter_bounds()
	if not FortressBlock.bounds_overlap(fb, blk.world_bounds(), tolerance):
		return false
	# Compare in the block's local space so tilted beams are handled accurately.
	var inv := blk.global_transform.affine_inverse()
	var local_box: AABB = inv * fb
	var own := AABB(-blk.block_size * 0.5, blk.block_size)
	return FortressBlock.bounds_overlap(local_box, own, tolerance)

func _stands_on(blk: FortressBlock) -> bool:
	var foot := global_position - Vector3.UP * _height * 0.5
	var l := blk.to_local(foot)
	var h := blk.block_size * 0.5
	return absf(l.x) <= h.x + 0.18 and absf(l.z) <= h.z + 0.18 and l.y >= h.y - 0.30 and l.y <= h.y + 0.50

func _ignore_block(blk: FortressBlock) -> void:
	if not _ignored_blocks.has(blk):
		_ignored_blocks.append(blk)
	add_collision_exception_with(blk)
	blk.add_collision_exception_with(self)

func _restore_separated_blocks() -> void:
	for i in range(_ignored_blocks.size() - 1, -1, -1):
		var o = _ignored_blocks[i]
		if o == null or not is_instance_valid(o):
			_ignored_blocks.remove_at(i)
			continue
		var blk := o as FortressBlock
		if blk == _carrier and not blk.is_removed():
			continue
		if blk.is_removed() or not _intersects_block(blk, -0.03):
			remove_collision_exception_with(blk)
			blk.remove_collision_exception_with(self)
			_ignored_blocks.remove_at(i)

func on_block_released(blk: FortressBlock) -> void:
	if not is_alive() or not is_inside_tree():
		return
	if _state == AnimState.CLIMB:
		if _active_ladder == blk:
			_ignore_block(blk)
			_release_ladder()
			_knockdown_physics(AnimState.FALLING)
		elif _intersects_block(blk):
			_ignore_block(blk)
		return
	if freeze and _state != AnimState.RECOVERING and _carrier == null and _stands_on(blk):
		_carrier = blk
		var foot := global_position - Vector3.UP * _height * 0.5
		_carrier_foot = blk.to_local(foot)
		_ride_start_y = global_position.y
		_ignore_block(blk)
		return
	if _intersects_block(blk):
		_ignore_block(blk)

func on_moving_block(blk: FortressBlock) -> void:
	if not is_alive() or not is_inside_tree() or blk.is_removed():
		return
	if blk == _carrier or _ignored_blocks.has(blk):
		return
	var moved := blk.global_position.distance_to(blk._initial_pos)
	var tilted := blk.global_transform.basis.y.normalized().dot(Vector3.UP) < 0.999
	if moved < 0.015 and not tilted:
		return
	if not FortressBlock.bounds_overlap(blk.world_bounds().grow(0.15), _fighter_bounds()):
		return
	if not _actual_fighter_contact(blk):
		return
	if freeze and _state != AnimState.RECOVERING:
		if _carrier == null and _stands_on(blk):
			on_block_released(blk)
			return
		if _block_presses_on_head(blk):
			_ignore_block(blk)
			crush_kill()
			return
		# A standing fighter must never act as an immovable support for debris.
		_ignore_block(blk)
		if _carrier != null:
			_detach_from_carrier()
		else:
			_knockdown_physics(AnimState.STAGGERED)
		linear_velocity += blk.linear_velocity * 0.35
	elif not freeze and _actual_fighter_contact(blk, -0.12):
		# Deep overlap: let the fighter pass out rather than stopping the block.
		_ignore_block(blk)

func _actual_fighter_contact(blk: FortressBlock, margin: float = 0.04) -> bool:
	var h := blk.block_size * 0.5
	var r := 0.30 if is_boss else 0.25
	for k in range(5):
		var y := -_height * 0.5 + 0.20 + (_height - 0.40) * float(k) / 4.0
		for off in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
			var point: Vector3 = global_position + Vector3(0, y, 0) + off
			var l := blk.to_local(point)
			if absf(l.x) <= h.x + margin and absf(l.y) <= h.y + margin and absf(l.z) <= h.z + margin:
				return true
	return false

func _update_carrier() -> void:
	if _carrier == null:
		return
	if not is_instance_valid(_carrier) or _carrier.is_removed():
		_detach_from_carrier()
		return
	var foot: Vector3 = _carrier.global_transform * _carrier_foot
	global_position = foot + Vector3.UP * _height * 0.5
	var tilt := rad_to_deg(acos(clampf(_carrier.global_transform.basis.y.normalized().dot(Vector3.UP), -1.0, 1.0)))
	var drop := _ride_start_y - global_position.y
	if tilt >= 26.0 or drop >= 1.1 or _carrier.linear_velocity.y < -3.5:
		_detach_from_carrier()
		return
	# Once a mildly shifted carrier comes to rest, stand normally again.
	if _carrier._released_time > 0.6 and _carrier.linear_velocity.length() < 0.08 and _carrier.angular_velocity.length() < 0.08:
		var settled_carrier := _carrier
		_carrier = null
		_patrol_bounds_ready = false
		_spawn_y = global_position.y
		# Restore contact with the settled floor; the fighter is standing on it.
		remove_collision_exception_with(settled_carrier)
		settled_carrier.remove_collision_exception_with(self)
		_ignored_blocks.erase(settled_carrier)

func _detach_from_carrier() -> void:
	var carrier = _carrier
	_carrier = null
	if not is_alive():
		return
	var velocity := Vector3.ZERO
	if carrier != null and is_instance_valid(carrier):
		var blk := carrier as FortressBlock
		velocity = blk.linear_velocity + blk.angular_velocity.cross(global_position - blk.global_position)
	_knockdown_physics(AnimState.FALLING)
	_knockdown_start_y = maxf(_knockdown_start_y, _ride_start_y)
	linear_velocity = velocity
	_peak_fall_speed = maxf(0.0, -velocity.y)

# ------------------------------------------------------------------------------

func _knockdown_physics(target_state: AnimState) -> void:
	_carrier = null
	_release_ladder()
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
		_anim_row = ROW_DEFEAT
		_anim_frame = 0
		_anim_timer = 0.0
		_anim_fps = 6.0
		_anim_loop = false
		if _sprite != null:
			_sprite.position.y = _base_sprite_y
		_update_sprite_frame()
		AudioManager.play_sfx("fighter_fall", -6.0, 0.12, 240)


func _floor_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	# Fighters are not floors. A lower fighter's head can poke into the slab above
	# because story spacing is shorter than a fighter, so skip those hits and keep going.
	var exclude: Array[RID] = [get_rid()]
	for _i in range(6):
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = exclude
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col_obj = hit.get("collider")
		if col_obj is EnemyFighter:
			exclude.append(col_obj.get_rid())
			continue
		return hit
	return {}

func _query_floor_at_point(px: float, py_foot: float, pz: float, max_tilt_deg: float = 28.0) -> Dictionary:
	if py_foot <= 0.22:
		return {"valid": true, "y": 0.0}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {"valid": true, "y": py_foot}
	var from := Vector3(px, py_foot + 0.45, pz)
	var to := Vector3(px, py_foot - 0.55, pz)
	var hit := _floor_ray(space, from, to)
	if not hit.is_empty():
		var col_obj = hit.get("collider")
		var hit_pos: Vector3 = hit.get("position", Vector3(px, py_foot, pz))
		if absf(hit_pos.y - py_foot) > 0.42:
			return {"valid": false, "y": py_foot}
		if col_obj is StaticBody3D:
			return {"valid": true, "y": hit_pos.y}
		if col_obj is FortressBlock:
			var blk: FortressBlock = col_obj
			if not blk.is_collapsed():
				var up_dot := blk.global_transform.basis.y.normalized().dot(Vector3.UP)
				if up_dot >= cos(deg_to_rad(max_tilt_deg)) and blk.linear_velocity.y > -2.5:
					return {"valid": true, "y": hit_pos.y}
	return {"valid": false, "y": py_foot}

func _has_side_obstacle(from_x: float, to_x: float) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var mid_y := global_position.y
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(from_x, mid_y, global_position.z),
		Vector3(to_x, mid_y, global_position.z)
	)
	q.exclude = [get_rid()]
	q.collide_with_bodies = true
	q.collide_with_areas = false
	return not space.intersect_ray(q).is_empty()

func _compute_safe_patrol_bounds() -> void:
	_patrol_bounds_ready = true
	var foot_y := global_position.y - _height * 0.5
	var origin_x := global_position.x
	var step := 0.25
	var max_reach := 2.6
	var edge_margin := 0.50

	var right_x := origin_x
	var d := step
	while d <= max_reach:
		var tx := origin_x + d
		if _has_side_obstacle(right_x, tx + 0.35):
			break
		if not bool(_query_floor_at_point(tx + edge_margin, foot_y, global_position.z, 22.0).get("valid", false)):
			break
		right_x = tx
		d += step

	var left_x := origin_x
	d = step
	while d <= max_reach:
		var tx := origin_x - d
		if _has_side_obstacle(left_x, tx - 0.35):
			break
		if not bool(_query_floor_at_point(tx - edge_margin, foot_y, global_position.z, 22.0).get("valid", false)):
			break
		left_x = tx
		d += step

	_patrol_min_x = left_x
	_patrol_max_x = right_x

func _query_floor_below(max_tilt_deg: float = 28.0) -> Dictionary:
	var foot_y := global_position.y - _height * 0.5
	if foot_y <= 0.22:
		return {"valid": true, "y": 0.0}
	var space := get_world_3d().direct_space_state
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
		var hit := _floor_ray(space, from, to)
		if not hit.is_empty():
			var col_obj = hit.get("collider")
			var hit_pos: Vector3 = hit.get("position", Vector3(global_position.x, foot_y, global_position.z))
			if col_obj is StaticBody3D:
				return {"valid": true, "y": hit_pos.y}
			if col_obj is FortressBlock:
				var blk: FortressBlock = col_obj
				if not blk.is_collapsed():
					var up_dot := blk.global_transform.basis.y.normalized().dot(Vector3.UP)
					if up_dot >= cos_limit and blk.linear_velocity.y > -2.5:
						return {"valid": true, "y": hit_pos.y}
	return {"valid": false, "y": foot_y}

func _has_solid_floor_below() -> bool:
	return bool(_query_floor_below(28.0).get("valid", false))

func _query_recovery_surface() -> Dictionary:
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
	_carrier = null
	_state = AnimState.RECOVERING
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_patrol_bounds_ready = false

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
	_set_action(AnimState.SHOOT, ROW_SHOOT, 10.0, true, 0.85)
	AudioManager.play_sfx("fighter_taunt", -9.0, 0.12, 700)

func _pick_next_random_pre_attack_action() -> void:
	var can_patrol := (_patrol_max_x - _patrol_min_x) >= 0.70
	var r := randf()
	if r < 0.68:
		# Calm watchful idle / breathing, with an occasional look-around (turn in place, no running)
		_look_timer = randf_range(1.1, 2.6)
		_set_action(AnimState.ALIVE_IDLE, ROW_IDLE, randf_range(4.5, 5.0), true, randf_range(2.5, 5.5))
	elif r < 0.85 and can_patrol:
		# Short, slower stroll to reposition
		if global_position.x <= _patrol_min_x + 0.18:
			_facing_dir = 1.0
		elif global_position.x >= _patrol_max_x - 0.18:
			_facing_dir = -1.0
		elif randf() < 0.5:
			_facing_dir = -_facing_dir
		_patrol_speed = randf_range(0.78, 0.95) if is_boss else randf_range(0.85, 1.05)
		_set_action(AnimState.PATROL_RUN, ROW_RUN, randf_range(7.2, 8.0), true, randf_range(1.2, 2.2))
	elif r < 0.95:
		# Occasional shooting burst
		if randf() < 0.4:
			_facing_dir = -_facing_dir
		_set_action(AnimState.SHOOT, ROW_SHOOT, randf_range(8.0, 9.5), true, randf_range(0.75, 1.35))
	else:
		# Rare accents: climb only at a real ladder endpoint (cooldown prevents chain-climbing), else a small hop
		var ladder_info := _find_reachable_ladder()
		if bool(ladder_info.get("valid", false)) and randf() < 0.28:
			_start_ladder_climb(ladder_info)
		elif randf() < 0.55:
			_set_action(AnimState.JUMP, ROW_JUMP, 7.0, false, 0.65)
		else:
			_look_timer = randf_range(1.1, 2.6)
			_set_action(AnimState.ALIVE_IDLE, ROW_IDLE, randf_range(4.5, 5.0), true, randf_range(2.5, 5.5))

func _advance_sprite_animation(delta: float) -> void:
	if _sprite == null or _anim_fps <= 0.0:
		return
	var max_f := ROW_FRAME_COUNTS[_anim_row]
	_anim_timer += delta
	var step_t := 1.0 / _anim_fps
	while _anim_timer >= step_t:
		_anim_timer -= step_t
		if _anim_loop:
			_anim_frame = (_anim_frame + 1) % max_f
		else:
			if _anim_frame < max_f - 1:
				_anim_frame += 1
	_update_sprite_frame()

func _process(delta: float) -> void:
	_advance_sprite_animation(delta)

	if _state == AnimState.DEAD or _state == AnimState.RECOVERING:
		return
	if _carrier != null:
		return

	if _state == AnimState.PANIC:
		_panic_timer -= delta
		if _panic_timer <= 0.0 and freeze:
			_set_action(AnimState.ALIVE_IDLE, ROW_IDLE, 6.5, true, randf_range(1.2, 2.4))
		return

	if not freeze:
		return

	if _climb_cooldown > 0.0:
		_climb_cooldown = maxf(0.0, _climb_cooldown - delta)

	# Autonomous pre-attack behavior while standing on an intact ribat deck
	if _state == AnimState.CLIMB:
		if _active_ladder == null or not is_instance_valid(_active_ladder) or not _active_ladder.freeze or _active_ladder.is_collapsed():
			_release_ladder()
			_knockdown_physics(AnimState.FALLING)
			return
		var target_center_y := _climb_target_y + _height * 0.5
		global_position.x = move_toward(global_position.x, _active_ladder.global_position.x, 3.2 * delta)
		global_position.y = move_toward(global_position.y, target_center_y, _climb_speed * delta)
		if absf(global_position.y - target_center_y) <= 0.06:
			global_position = Vector3(_climb_dest_x, target_center_y, _climb_dest_z)
			_spawn_y = global_position.y
			_knockdown_start_y = global_position.y
			_release_ladder()
			_patrol_bounds_ready = false
			_climb_cooldown = randf_range(8.0, 14.0)
			_look_timer = randf_range(1.1, 2.6)
			_set_action(AnimState.ALIVE_IDLE, ROW_IDLE, randf_range(4.5, 5.0), true, randf_range(2.5, 4.5))
		return
	elif _state == AnimState.ALIVE_IDLE:
		# Occasional calm look-around: turn to face the other way after a pause, without moving
		_look_timer -= delta
		if _look_timer <= 0.0:
			_look_timer = randf_range(1.6, 3.4)
			if randf() < 0.55:
				_facing_dir = -_facing_dir
				_apply_facing()
	elif _state == AnimState.PATROL_RUN:
		var span := _patrol_max_x - _patrol_min_x
		if span >= 0.70:
			var next_x := global_position.x + _facing_dir * _patrol_speed * delta
			if next_x >= _patrol_max_x:
				next_x = _patrol_max_x
				_facing_dir = -1.0
				_apply_facing()
			elif next_x <= _patrol_min_x:
				next_x = _patrol_min_x
				_facing_dir = 1.0
				_apply_facing()
			global_position.x = next_x
			_ladder_scan_timer += delta
			if _ladder_scan_timer >= 0.35:
				_ladder_scan_timer = 0.0
				var linfo := _find_reachable_ladder()
				if bool(linfo.get("valid", false)) and randf() < 0.26:
					_start_ladder_climb(linfo)
					return
		else:
			# Narrow perch: switch to idle or shoot instead of running in place
			_set_action(AnimState.ALIVE_IDLE, ROW_IDLE, randf_range(4.5, 5.0), true, randf_range(2.5, 4.5))

	_action_timer -= delta
	if _action_timer <= 0.0:
		_pick_next_random_pre_attack_action()

func _physics_process(delta: float) -> void:
	if _state == AnimState.DEAD:
		return
	_restore_separated_blocks()
	if _state == AnimState.RECOVERING:
		return

	if _carrier != null:
		_update_carrier()
		_crush_check_timer += delta
		if _crush_check_timer >= 0.08:
			_crush_check_timer = 0.0
			_check_overhead_crush()
		return

	if freeze:
		if _state == AnimState.CLIMB:
			if _active_ladder == null or not is_instance_valid(_active_ladder) or not _active_ladder.freeze or _active_ladder.is_collapsed():
				_release_ladder()
				_knockdown_physics(AnimState.FALLING)
			return
		if not _patrol_bounds_ready:
			_compute_safe_patrol_bounds()
		_crush_check_timer += delta
		if _crush_check_timer >= 0.08:
			_crush_check_timer = 0.0
			_check_overhead_crush()
			if _state == AnimState.DEAD:
				return
		_support_check_timer += delta
		if _support_check_timer >= 0.05:
			var step := _support_check_timer
			_support_check_timer = 0.0
			var floor_q := _query_floor_below(28.0)
			if not bool(floor_q.get("valid", false)):
				_no_floor_time += step
				if _no_floor_time >= 0.15:
					_knockdown_physics(AnimState.FALLING)
					apply_central_impulse(Vector3(0.0, -0.8, 0.0))
			else:
				_no_floor_time = 0.0
				# Keep boots flush: if the surface settled lower (or the fighter was left hovering
				# just above it) drop the fighter straight down onto the surface.
				if _state != AnimState.CLIMB and _state != AnimState.JUMP:
					var surf_y := float(floor_q.get("y", 0.0))
					var foot_y := global_position.y - _height * 0.5
					var gap := foot_y - surf_y
					if gap > 0.025 and gap <= 0.60:
						global_position.y -= gap
						_spawn_y = global_position.y
		return

	# Unfrozen (STAGGERED or FALLING): track drop height, fall speed, and settling!
	_crush_check_timer += delta
	if _crush_check_timer >= 0.08:
		_crush_check_timer = 0.0
		_check_overhead_crush()
		if _state == AnimState.DEAD:
			return
	_fall_time += delta
	if linear_velocity.y < 0.0:
		_peak_fall_speed = maxf(_peak_fall_speed, -linear_velocity.y)

	var spd := linear_velocity.length()
	var ang_spd := angular_velocity.length()
	var total_drop := _knockdown_start_y - global_position.y

	if global_position.y < -3.0:
		_die()
		return

	if get_contact_count() > 0:
		if _peak_fall_speed >= 4.8 and total_drop >= 1.25:
			_die()
			return
		if total_drop >= 2.0 and spd < 2.2:
			_die()
			return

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

func apply_dot(_dps: float, _duration: float) -> void:
	# Incendiary and smoke effects damage structures, not fighters.
	_dot_dps = 0.0
	_dot_timer = 0.0

func _die() -> void:
	_carrier = null
	_release_ladder()
	if _state == AnimState.DEAD:
		return
	_state = AnimState.DEAD
	# Play 4-frame Taking Damage / Defeat sequence once and hold frame 4 flat on the ground
	_anim_row = ROW_DEFEAT
	_anim_frame = 0
	_anim_timer = 0.0
	_anim_fps = 8.5
	_anim_loop = false
	if _sprite != null:
		_sprite.position.y = _base_sprite_y
	_update_sprite_frame()

	angular_velocity = Vector3.ZERO
	linear_velocity *= 0.2
	collision_layer = 0
	collision_mask = 1

	var tw := create_tween()
	tw.tween_interval(0.95)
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
