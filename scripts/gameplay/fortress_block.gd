class_name FortressBlock
extends RigidBody3D

signal block_destroyed(block: FortressBlock, pos: Vector3, is_explosive: bool)
signal block_damaged(amount: float)
signal block_chipped(pos: Vector3, color: Color)

var material_id: String = "mudbrick"
var model_alias: String = ""
var max_hp: float = 130.0
var hp: float = 130.0
var block_size: Vector3 = Vector3(1.2, 1.2, 1.2)
var base_color: Color = Color(0.78, 0.52, 0.26)
var is_explosive: bool = false
var is_pillar: bool = false
var is_weakened: bool = false
var armor_stripped: bool = false

var _initial_pos: Vector3 = Vector3.ZERO
var _is_collapsed: bool = false
var _fade_started: bool = false
var _fade_wait_timer: float = -1.0
var _ground_tumble_time: float = 0.0
var _support_check_timer: float = 0.0

var _dot_dps: float = 0.0
var _dot_timer: float = 0.0
var _visual_node: Node3D
var _mesh_materials: Array[ShaderMaterial] = []
var _destroyed: bool = false
var _structural_graph: bool = false
var _supports_below: Array = []
var _lateral_left: Array = []
var _lateral_right: Array = []
var _initial_support_area: float = 0.0
var _initial_balanced: bool = true
var _initial_support_min: float = 0.0
var _initial_support_max: float = 0.0

func setup(mat_id: String, sz: Vector3, pos: Vector3, pillar: bool = false, custom_model: String = "", rot_y_deg: float = 0.0) -> void:
	material_id = mat_id
	model_alias = custom_model
	block_size = sz
	is_pillar = pillar
	position = pos
	rotation_degrees.y = rot_y_deg
	_initial_pos = pos
	_support_check_timer = randf_range(0.0, 0.15)

	var mdata := GameData.get_material(mat_id)
	max_hp = float(mdata.get("hp", 130.0))
	if custom_model == "pedestal_heavy":
		max_hp *= 1.45
	elif custom_model == "heavy_beam":
		max_hp *= 1.40
	elif custom_model == "scaffold_xbrace":
		max_hp = 88.0
	elif custom_model == "timber_kneebrace":
		max_hp = 78.0
	elif is_pillar and (mat_id == "mudbrick" or mat_id == "adobe"):
		max_hp *= 1.55
	elif custom_model == "mudbrick_merlon":
		max_hp = 58.0
	elif custom_model == "wooden_ladder" or custom_model == "timber_railing":
		max_hp = 36.0
	elif custom_model == "sandbag_wall" or mat_id == "sandbag":
		max_hp = 68.0
	elif custom_model == "supply_crate" or mat_id == "crate":
		max_hp = 45.0
	elif custom_model == "wood_barrel" or mat_id == "barrel":
		max_hp = 40.0
	hp = max_hp
	mass = max(0.7, float(mdata.get("mass", 2.4)) * (sz.x * sz.y * sz.z) * 0.35)
	base_color = Color.html(str(mdata.get("color", "#C68642")))
	is_explosive = bool(mdata.get("explosive", false))

	var pmat := PhysicsMaterial.new()
	pmat.friction = maxf(1.0, float(mdata.get("friction", 0.85)))
	pmat.bounce = 0.0
	physics_material_override = pmat

	axis_lock_linear_z = false
	axis_lock_angular_x = false
	axis_lock_angular_y = false
	linear_damp = 0.25
	angular_damp = 0.32
	can_sleep = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	add_child(col)

	var glb: Node3D = null
	if custom_model != "":
		glb = AssetLoader.instantiate_model_fit_box([custom_model], sz)
	elif mat_id == "barrel":
		glb = AssetLoader.instantiate_model_fit_box(["wood_barrel", "barrel_wood"], sz)
	elif mat_id == "crate":
		glb = AssetLoader.instantiate_model_fit_box(["supply_crate", "crate_wood"], sz)
	elif mat_id == "sandbag":
		glb = AssetLoader.instantiate_model_fit_box(["sandbag_wall"], sz)
	elif mat_id == "mudbrick":
		glb = AssetLoader.instantiate_model_fit_box(["block_mudbrick"], sz)
	elif mat_id == "adobe":
		glb = AssetLoader.instantiate_model_fit_box(["block_adobe"], sz)
	elif mat_id == "wood":
		glb = AssetLoader.instantiate_model_fit_box(["beam_wood"], sz)

	var outline_w := 0.025
	if custom_model == "wooden_ladder" or custom_model == "timber_railing":
		outline_w = 0.018

	if glb != null:
		_visual_node = glb
		add_child(_visual_node)
		_mesh_materials = AssetLoader.apply_stylized_toon_to_node(_visual_node, outline_w)
	else:
		var mi := MeshInstance3D.new()
		if mat_id == "barrel":
			var cm := CylinderMesh.new()
			cm.top_radius = min(sz.x, sz.z) * 0.46
			cm.bottom_radius = cm.top_radius
			cm.height = sz.y
			mi.mesh = cm
		else:
			var bm := BoxMesh.new()
			bm.size = sz
			mi.mesh = bm
		var shared_mat := AssetLoader.get_block_material(mat_id, base_color)
		var toon_mat := AssetLoader.convert_material_to_toon(shared_mat, outline_w)
		if toon_mat != null:
			mi.material_override = toon_mat
			_mesh_materials.append(toon_mat)
		else:
			mi.material_override = shared_mat.duplicate()
		_visual_node = mi
		add_child(_visual_node)

	fit_visual_to_collider()
	add_to_group("fortress_blocks")
	contact_monitor = true
	max_contacts_reported = 4

func wake_physics() -> void:
	if freeze and not _fade_started:
		freeze = false
		sleeping = false

func is_collapsed() -> bool:
	return _is_collapsed

func distance_to_surface(world_pos: Vector3) -> float:
	var local := to_local(world_pos)
	var half := block_size * 0.5
	var clamped := Vector3(
		clampf(local.x, -half.x, half.x),
		clampf(local.y, -half.y, half.y),
		clampf(local.z, -half.z, half.z)
	)
	return local.distance_to(clamped)

func _has_support_below() -> bool:
	var bottom_y := global_position.y - block_size.y * 0.5
	if bottom_y <= 0.25:
		return true
	var space := get_world_3d().direct_space_state
	# Sample the whole footprint, including the outer edges. Long cross-platforms
	# (lintels, bridges, upper decks) are often supported only near their ends, and
	# the old 40%-of-half-size samples landed in the open span, so those platforms
	# were treated as unsupported and woke up / fell before any shot was fired.
	var offsets: Array[Vector3] = []
	var fx := [0.0]
	for k in range(1, 26):
		var fv := float(k) * 0.02
		fx.append(-fv)
		fx.append(fv)
	fx.append(-0.497)
	fx.append(0.497)
	var fz := [0.0, -0.20, 0.20, -0.40, 0.40]
	var basis_rot := global_transform.basis.orthonormalized()
	for ax in fx:
		for az in fz:
			var local := Vector3(block_size.x * ax, 0.0, block_size.z * az)
			offsets.append(basis_rot * local)
	var exclude := [get_rid()]
	for off in offsets:
		var from := Vector3(global_position.x + off.x, bottom_y + 0.12, global_position.z + off.z)
		var to := Vector3(global_position.x + off.x, bottom_y - 0.45, global_position.z + off.z)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = exclude
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var col_obj = hit.get("collider")
			if col_obj is StaticBody3D:
				return true
			if col_obj is FortressBlock and col_obj.freeze:
				return true
	return false

func _has_lateral_support() -> bool:
	# Lintels / window heads are carried by the piers on either side, not by anything below.
	var space := get_world_3d().direct_space_state
	var ext := global_transform.basis.get_scale().abs()
	var half_x := block_size.x * 0.5 * ext.x
	var half_y := block_size.y * 0.5 * ext.y
	var bx := global_transform.basis.x.normalized()
	var hits := 0
	for side in [-1.0, 1.0]:
		for fy in [-0.2, 0.2]:
			var from: Vector3 = global_position + Vector3(0.0, half_y * fy, 0.0) + bx * (side * (half_x - 0.05))
			var to: Vector3 = global_position + Vector3(0.0, half_y * fy, 0.0) + bx * (side * (half_x + 0.18))
			var q := PhysicsRayQueryParameters3D.create(from, to)
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var col_obj = hit.get("collider")
			if col_obj is StaticBody3D or (col_obj is FortressBlock and (col_obj as FortressBlock).freeze and not (col_obj as FortressBlock).has_meta("decorative_pane")):
				hits += 1
				break
	return hits >= 2

func _physics_process(delta: float) -> void:
	if _destroyed or _fade_started:
		return

	if _dot_timer > 0.0:
		_dot_timer -= delta
		take_damage(_dot_dps * delta, "fire", 1.0, false)
		if _destroyed:
			return

	# Periodic support check so upper blocks NEVER float in mid-air after supports collapse!
	if freeze:
		_support_check_timer += delta
		if _support_check_timer >= 0.15:
			_support_check_timer = 0.0
			check_structural_support()
		return

	var drop := _initial_pos.y - global_position.y
	var horiz := Vector2(global_position.x - _initial_pos.x, global_position.z - _initial_pos.z).length()
	var up_dot := global_transform.basis.y.normalized().dot(Vector3.UP)
	var tilted_3d := up_dot < cos(deg_to_rad(35.0))

	if not _is_collapsed:
		if drop >= 1.35 or tilted_3d or (horiz >= 1.5 and drop >= 0.45):
			_is_collapsed = true
			AudioManager.play_sfx("collapse_rumble", -7.0, 0.12, 320)

	if _is_collapsed:
		if _fade_wait_timer < 0.0:
			var settled := linear_velocity.length() < 1.35 and angular_velocity.length() < 1.8
			if global_position.y < 1.4:
				_ground_tumble_time += delta
			if settled or _ground_tumble_time >= 0.5:
				_fade_wait_timer = 1.0
		else:
			_fade_wait_timer -= delta
			if _fade_wait_timer <= 0.0:
				_begin_collapse_fade()
				return

	if linear_velocity.length() > 9.0 and get_contact_count() > 0:
		take_damage(linear_velocity.length() * 1.4 * delta * 8.0, "impact", 1.0, false)

func _begin_collapse_fade() -> void:
	if _fade_started or _destroyed:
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
			tw.tween_property(m, "shader_parameter/alpha", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()

func take_damage(raw_damage: float, weapon_id: String, affinity_mult: float = 1.0, wake_neighbors: bool = true, hit_pos: Vector3 = Vector3.INF) -> void:
	if _destroyed or _fade_started:
		return
	var mult := affinity_mult
	if is_weakened:
		mult *= 1.5
	if armor_stripped:
		mult *= 1.35
	var dmg := raw_damage * mult
	hp -= dmg
	block_damaged.emit(dmg)

	# Chipping a supported piece never releases it. Only removal or loss of
	# load-bearing support starts a collapse.
	if hp <= 0.0:
		_destroy()
	else:
		_update_damage_visual(dmg, hit_pos)

func apply_dot(dps: float, duration: float, tint: Color) -> void:
	_dot_dps = max(_dot_dps, dps)
	_dot_timer = max(_dot_timer, duration)
	for m in _mesh_materials:
		m.set_shader_parameter("emission_color", tint)
		m.set_shader_parameter("emission_energy", 0.85)

func apply_weaken() -> void:
	is_weakened = true
	for m in _mesh_materials:
		var cur = m.get_shader_parameter("albedo_color")
		var c: Color = cur if cur is Color else Color.WHITE
		m.set_shader_parameter("albedo_color", c.lerp(Color(0.65, 0.72, 0.78), 0.35))

func apply_emp() -> void:
	armor_stripped = true
	for m in _mesh_materials:
		m.set_shader_parameter("emission_color", Color(0.2, 0.78, 1.0))
		m.set_shader_parameter("emission_energy", 0.65)

func _update_damage_visual(dmg: float, hit_pos: Vector3 = Vector3.INF) -> void:
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	var damage_frac := clampf(1.0 - ratio, 0.0, 1.0)
	for m in _mesh_materials:
		m.set_shader_parameter("damage_amount", damage_frac)
		var use_tex := bool(m.get_shader_parameter("use_albedo_texture"))
		if use_tex:
			m.set_shader_parameter("albedo_color", Color.WHITE.lerp(Color(0.55, 0.42, 0.30), damage_frac * 0.55))
		else:
			m.set_shader_parameter("albedo_color", base_color.darkened(damage_frac * 0.38))
	if dmg >= 8.0:
		var chip_pos := hit_pos if hit_pos != Vector3.INF else global_position
		block_chipped.emit(chip_pos, base_color)

func _destroy() -> void:
	if _destroyed:
		return
	_destroyed = true
	var pos := global_position
	if material_id == "wood" or model_alias == "scaffold_xbrace":
		AudioManager.play_sfx("impact_wood", -2.0, 0.10, 60)
	else:
		AudioManager.play_sfx("impact_stone", -3.0, 0.10, 60)
	block_destroyed.emit(self, pos, is_explosive)
	queue_free()

# v0.15.4: stretch this block vertically (taller stories => generous headroom).
func apply_vertical_stretch(s: float) -> void:
	if absf(s - 1.0) < 0.001:
		return
	block_size.y *= s
	position.y *= s
	_initial_pos = position
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var bs: BoxShape3D = (c as CollisionShape3D).shape
			bs.size = Vector3(bs.size.x, bs.size.y * s, bs.size.z)
	if _visual_node != null:
		_visual_node.scale.y *= s
		_visual_node.position.y *= s
		fit_visual_to_collider()
	if has_meta("ladder_bottom_y"):
		set_meta("ladder_bottom_y", float(get_meta("ladder_bottom_y")) * s)
		set_meta("ladder_top_y", float(get_meta("ladder_top_y")) * s)
	var mdata := GameData.get_material(material_id)
	mass = max(0.7, float(mdata.get("mass", 2.4)) * (block_size.x * block_size.y * block_size.z) * 0.35)


func is_removed() -> bool:
	return _destroyed or _fade_started or is_queued_for_deletion()

func _collect_visual(n: Node, xf: Transform3D, acc: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var bb: AABB = xf * (n as MeshInstance3D).mesh.get_aabb()
		if acc.is_empty():
			acc.append(bb)
		else:
			acc[0] = (acc[0] as AABB).merge(bb)
	for c in n.get_children():
		var child_xf := xf
		if c is Node3D:
			child_xf = xf * (c as Node3D).transform
		_collect_visual(c, child_xf, acc)

func get_visual_bounds() -> AABB:
	var acc: Array = []
	if _visual_node != null:
		_collect_visual(_visual_node, _visual_node.transform, acc)
	return acc[0] if not acc.is_empty() else AABB()

func fit_visual_to_collider() -> void:
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			(c as CollisionShape3D).position = Vector3.ZERO
			((c as CollisionShape3D).shape as BoxShape3D).size = block_size
	if _visual_node == null:
		return
	var bb := get_visual_bounds()
	if bb.size.x <= 0.00001 or bb.size.y <= 0.00001 or bb.size.z <= 0.00001:
		return
	var factor := block_size / bb.size
	var correction := Transform3D(Basis.from_scale(factor), -bb.get_center() * factor)
	_visual_node.transform = correction * _visual_node.transform

func resize_block(new_size: Vector3) -> void:
	block_size = new_size
	fit_visual_to_collider()

func initial_bounds() -> AABB:
	var c := absf(cos(rotation.y))
	var sn := absf(sin(rotation.y))
	var e := Vector3(c * block_size.x + sn * block_size.z, block_size.y, sn * block_size.x + c * block_size.z)
	return AABB(position - e * 0.5, e)

func register_structure(all_blocks: Array, bounds: Array, index: int) -> void:
	_structural_graph = true
	_supports_below.clear()
	_lateral_left.clear()
	_lateral_right.clear()
	var a: AABB = bounds[index]
	for j in range(all_blocks.size()):
		if j == index:
			continue
		var o: FortressBlock = all_blocks[j]
		var b: AABB = bounds[j]
		var ox := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
		var oz := minf(a.end.z, b.end.z) - maxf(a.position.z, b.position.z)
		var oy := minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
		if ox > 0.03 and oz > 0.03 and absf(a.position.y - b.end.y) <= 0.03 and not o.has_meta("decorative_pane"):
			_supports_below.append({"block": o, "min": maxf(a.position.x, b.position.x), "max": minf(a.end.x, b.end.x), "area": ox * oz})
		if oy > 0.05 and oz > 0.02 and not o.has_meta("decorative_pane"):
			if absf(a.position.x - b.end.x) <= 0.04:
				_lateral_left.append(o)
			elif absf(b.position.x - a.end.x) <= 0.04:
				_lateral_right.append(o)
	_initial_support_area = 0.0
	_initial_support_min = INF
	_initial_support_max = -INF
	for sup in _supports_below:
		_initial_support_area += float(sup["area"])
		_initial_support_min = minf(_initial_support_min, float(sup["min"]))
		_initial_support_max = maxf(_initial_support_max, float(sup["max"]))
	var margin := maxf(0.10, block_size.x * 0.035)
	_initial_balanced = position.x >= _initial_support_min - margin and position.x <= _initial_support_max + margin

static func _standing(o) -> bool:
	if o == null or not is_instance_valid(o):
		return false
	return o is FortressBlock and not (o as FortressBlock).is_removed() and (o as FortressBlock).freeze and not (o as FortressBlock).is_collapsed()

func check_structural_support() -> void:
	if not freeze or is_removed():
		return
	if not _structural_graph:
		if has_meta("anchored"):
			if has_meta("anchor_host") and not _standing(get_meta("anchor_host")):
				remove_meta("anchored")
		if not has_meta("anchored") and not _has_support_below() and not (has_meta("lintel") and _has_lateral_support()):
			wake_physics()
			AudioManager.play_sfx("collapse_rumble", -8.0, 0.1, 350)
		return

	if _initial_pos.y - block_size.y * 0.5 <= 0.03:
		return
	if has_meta("anchored"):
		if not has_meta("anchor_host"):
			return
		if _standing(get_meta("anchor_host")):
			return
		remove_meta("anchored")

	var remaining := 0
	var area := 0.0
	var lo := INF
	var hi := -INF
	for sup in _supports_below:
		if _standing(sup["block"]):
			remaining += 1
			area += float(sup["area"])
			lo = minf(lo, float(sup["min"]))
			hi = maxf(hi, float(sup["max"]))

	var stable := false
	if remaining > 0:
		if remaining == _supports_below.size():
			stable = true
		else:
			var margin := maxf(0.10, block_size.x * 0.035)
			var cx := _initial_pos.x
			if _initial_balanced:
				stable = cx >= lo - margin and cx <= hi + margin
			else:
				# Preserve authored cantilevers only while most of their original
				# attachment remains.
				stable = area >= _initial_support_area * 0.65
			if stable and area < _initial_support_area * 0.22:
				stable = false

	if not stable and (has_meta("lintel") or has_meta("decorative_pane")):
		var left := false
		var right := false
		for o in _lateral_left:
			if _standing(o):
				left = true
		for o in _lateral_right:
			if _standing(o):
				right = true
		if left and right:
			stable = true
		elif has_meta("decorative_pane") and (left or right or remaining > 0):
			stable = true

	if not stable:
		wake_physics()
		AudioManager.play_sfx("collapse_rumble", -8.0, 0.1, 350)
		if remaining > 0:
			# Tip toward the side that lost its load-bearing supports.
			var support_mid := (lo + hi) * 0.5
			var dir := signf(_initial_pos.x - support_mid)
			if absf(dir) < 0.1:
				for sup in _supports_below:
					if not _standing(sup["block"]):
						var mid := (float(sup["min"]) + float(sup["max"])) * 0.5
						dir = signf(mid - _initial_pos.x)
						break
			if absf(dir) < 0.1:
				dir = 1.0
			angular_velocity = Vector3(0.0, 0.0, -dir * 0.65)
