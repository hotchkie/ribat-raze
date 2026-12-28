class_name VFXManager
extends Node3D

# Mobile-safe global fragment & spark budgets with pooling so multi-block
# 4-6 story collapses stay smooth and never spike draw calls or physics.
const MAX_ACTIVE_FRAGMENTS := 72
const MAX_ACTIVE_SPARKS := 48
const FRAG_COLLISION_MASK := 1 << 15 # DesertGround only; never touches blocks or fighters

# Material break style table covering all 17 materials in data/materials.json.
const MATERIAL_BREAK_STYLE := {
	"mudbrick": "crumble_earth",
	"adobe": "crumble_earth",
	"stone": "crumble_stone",
	"sandstone": "crumble_stone",
	"brick": "crumble_stone",
	"concrete": "crumble_concrete",
	"reinforced": "crumble_concrete",
	"bunker": "crumble_concrete",
	"steel": "metal_twist",
	"iron": "metal_twist",
	"corrugated": "metal_twist",
	"barrel": "metal_twist",
	"wood": "wood_splinter",
	"crate": "wood_splinter",
	"thatch": "wood_splinter",
	"sandbag": "sandbag_spill",
	"glass": "glass_shatter",
}

var _frag_pool: Array = []
var _active_fragments: Array[RigidBody3D] = []
var _active_sparks: int = 0

var stats := {
	"crumble_fragments_spawned": 0,
	"concrete_rebar_spawned": 0,
	"metal_twists_spawned": 0,
	"metal_sparks_spawned": 0,
	"wood_splinters_spawned": 0,
	"sandbag_spills_spawned": 0,
	"glass_shards_spawned": 0,
	"dust_puffs_spawned": 0,
	"active_fragments": 0,
	"pool_reuses": 0,
	"last_material": "",
	"last_style": "",
}

static func get_break_style(material_id: String) -> String:
	return str(MATERIAL_BREAK_STYLE.get(material_id, "crumble_stone"))

static func is_metal_material(material_id: String) -> bool:
	return get_break_style(material_id) == "metal_twist"

func reset_stats() -> void:
	for k in stats.keys():
		if stats[k] is int:
			stats[k] = 0
		else:
			stats[k] = ""
	stats["active_fragments"] = _active_fragments.size()

func clear_active_effects() -> void:
	for rb in _active_fragments:
		if is_instance_valid(rb):
			_recycle_fragment(rb)
	_active_fragments.clear()
	stats["active_fragments"] = 0

func spawn_explosion(pos: Vector3, radius: float, color: Color = Color(1.0, 0.52, 0.12), style: String = "standard") -> void:
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = max(0.32, radius * 0.34)
	sm.height = sm.radius * 2.0
	flash.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.material_override = mat
	flash.position = pos
	add_child(flash)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 2.3, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(flash.queue_free)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = max(0.28, radius * 0.32)
	tm.outer_radius = max(0.45, radius * 0.50)
	ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	rmat.emission_enabled = true
	rmat.emission = color
	rmat.emission_energy_multiplier = 2.0
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rmat
	ring.position = pos
	ring.rotation_degrees.x = 90.0
	add_child(ring)
	var rtw := create_tween()
	rtw.set_parallel(true)
	rtw.tween_property(ring, "scale", Vector3.ONE * 2.1, 0.30).set_ease(Tween.EASE_OUT)
	rtw.tween_property(rmat, "albedo_color:a", 0.0, 0.30)
	rtw.chain().tween_callback(ring.queue_free)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 5.0
	light.omni_range = radius * 3.2
	light.position = pos + Vector3(0, 0.4, 1.2)
	add_child(light)
	var ltw := create_tween()
	ltw.tween_property(light, "light_energy", 0.0, 0.24)
	ltw.tween_callback(light.queue_free)

	_spawn_particle_burst(pos, radius, color, style)

func _spawn_particle_burst(pos: Vector3, radius: float, color: Color, style: String) -> void:
	var count := 10 if style != "smoke" else 16
	for i in range(count):
		var p := MeshInstance3D.new()
		var bm: Mesh = BoxMesh.new() if style != "smoke" else SphereMesh.new()
		var sz := randf_range(0.12, 0.28) if style != "smoke" else randf_range(0.45, 0.90)
		if bm is BoxMesh:
			bm.size = Vector3.ONE * sz
		elif bm is SphereMesh:
			bm.radius = sz
			bm.height = sz * 2.0
		p.mesh = bm
		var pm := StandardMaterial3D.new()
		if style == "smoke":
			pm.albedo_color = Color(0.75, 0.78, 0.82, 0.72)
		elif style == "emp":
			pm.albedo_color = Color(0.25, 0.82, 1.0, 0.95)
			pm.emission_enabled = true
			pm.emission = Color(0.2, 0.8, 1.0)
			pm.emission_energy_multiplier = 2.5
		else:
			pm.albedo_color = color.lerp(Color(0.32, 0.24, 0.16), randf_range(0.0, 0.65))
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		p.material_override = pm
		p.position = pos
		add_child(p)

		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.15, 1.25), randf_range(-0.6, 0.6)).normalized()
		var dist := randf_range(radius * 0.4, radius * 1.25)
		var dur := randf_range(0.40, 0.80) if style != "smoke" else randf_range(1.6, 2.6)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "position", pos + dir * dist, dur).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "rotation_degrees", Vector3(randf_range(-240, 240), randf_range(-240, 240), 0), dur)
		tw.tween_property(pm, "albedo_color:a", 0.0, dur)
		tw.chain().tween_callback(p.queue_free)

func spawn_chip_chunks(pos: Vector3, mat_color: Color, material_id: String = "mudbrick") -> void:
	var style := get_break_style(material_id)
	if style == "metal_twist":
		_spawn_metal_sparks(pos, 6)
		return
	var count := 4
	for i in range(count):
		var chip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		if style == "wood_splinter":
			bm.size = Vector3(randf_range(0.28, 0.52), randf_range(0.06, 0.10), randf_range(0.08, 0.14))
		else:
			bm.size = Vector3(randf_range(0.14, 0.28), randf_range(0.11, 0.22), randf_range(0.14, 0.26))
		chip.mesh = bm
		var m := _make_fragment_material(material_id, mat_color)
		chip.material_override = m
		chip.position = pos + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.3), randf_range(0.2, 0.5))
		add_child(chip)
		var target := Vector3(chip.position.x + randf_range(-1.4, 1.4), maxf(0.1, chip.position.y - randf_range(0.6, 1.8)), chip.position.z + randf_range(0.1, 0.4))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(chip, "position", target, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(chip, "rotation_degrees", Vector3(randf_range(-260, 260), randf_range(-260, 260), 0), 0.45)
		tw.chain().tween_interval(0.45)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.30)
		tw.tween_callback(chip.queue_free)

# Main entry point for every destroyed or collapsing block across all 17 materials.
func spawn_material_break(pos: Vector3, block_size: Vector3, material_id: String, base_color: Color, inherit_vel: Vector3 = Vector3.ZERO, from_collapse: bool = false) -> void:
	var style := get_break_style(material_id)
	stats["last_material"] = material_id
	stats["last_style"] = style

	match style:
		"metal_twist":
			# Metal NEVER crumbles and NEVER spawns dust clouds.
			_spawn_metal_twist(pos, block_size, material_id, base_color, inherit_vel, from_collapse)
		"wood_splinter":
			_spawn_wood_splinters(pos, block_size, material_id, base_color, inherit_vel, from_collapse)
			_spawn_dust_puff(pos, block_size, Color(0.76, 0.63, 0.46, 0.42), 0.65)
		"sandbag_spill":
			_spawn_sandbag_spill(pos, block_size, material_id, base_color, inherit_vel)
			_spawn_dust_puff(pos, block_size, Color(0.84, 0.72, 0.50, 0.55), 0.85)
		"glass_shatter":
			_spawn_glass_shards(pos, block_size, material_id, base_color, inherit_vel)
		"crumble_concrete":
			_spawn_masonry_crumble(pos, block_size, material_id, base_color, inherit_vel, true, from_collapse)
			_spawn_dust_puff(pos, block_size, Color(0.66, 0.66, 0.64, 0.60), 1.05)
		"crumble_earth":
			_spawn_masonry_crumble(pos, block_size, material_id, base_color, inherit_vel, false, from_collapse)
			_spawn_dust_puff(pos, block_size, base_color.lightened(0.22), 1.0)
		_:
			# crumble_stone (stone, sandstone, brick)
			_spawn_masonry_crumble(pos, block_size, material_id, base_color, inherit_vel, false, from_collapse)
			_spawn_dust_puff(pos, block_size, base_color.lightened(0.18), 0.92)

# Legacy fallback kept for any direct callers.
func spawn_rubble(pos: Vector3, mat_color: Color, material_id: String = "mudbrick", block_size: Vector3 = Vector3(1.2, 1.2, 1.2)) -> void:
	spawn_material_break(pos, block_size, material_id, mat_color, Vector3.ZERO, false)

func _budget_count(desired: int) -> int:
	var avail := MAX_ACTIVE_FRAGMENTS - _active_fragments.size()
	if avail <= 0:
		# Recycle oldest active fragments gently if completely saturated during huge collapses
		var steal := mini(2, _active_fragments.size())
		for _i in range(steal):
			var old_rb: RigidBody3D = _active_fragments.pop_front()
			if is_instance_valid(old_rb):
				_recycle_fragment(old_rb)
		avail = MAX_ACTIVE_FRAGMENTS - _active_fragments.size()
	return clampi(desired, 0, avail)

func _acquire_fragment() -> RigidBody3D:
	var rb: RigidBody3D = null
	while not _frag_pool.is_empty():
		var cand = _frag_pool.pop_back()
		if cand != null and is_instance_valid(cand):
			rb = cand
			stats["pool_reuses"] = int(stats["pool_reuses"]) + 1
			break
	if rb == null:
		rb = RigidBody3D.new()
		rb.collision_layer = 0
		rb.collision_mask = FRAG_COLLISION_MASK
		rb.can_sleep = true
		var pmat := PhysicsMaterial.new()
		pmat.friction = 0.82
		pmat.bounce = 0.14
		rb.physics_material_override = pmat
		var col := CollisionShape3D.new()
		col.name = "Col"
		col.shape = BoxShape3D.new()
		rb.add_child(col)
		var mesh_holder := Node3D.new()
		mesh_holder.name = "Visuals"
		rb.add_child(mesh_holder)
		add_child(rb)
	else:
		rb.visible = true
		rb.freeze = false
		rb.sleeping = false
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.rotation = Vector3.ZERO
		rb.scale = Vector3.ONE
		var vh: Node = rb.get_node_or_null("Visuals")
		if vh != null:
			for c in vh.get_children():
				c.queue_free()
	rb.set_meta("frag_gen", int(rb.get_meta("frag_gen", 0)) + 1)
	_active_fragments.append(rb)
	stats["active_fragments"] = _active_fragments.size()
	return rb

func _recycle_fragment(rb: RigidBody3D) -> void:
	if not is_instance_valid(rb):
		return
	_active_fragments.erase(rb)
	rb.visible = false
	rb.freeze = true
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.position = Vector3(0.0, -50.0, 0.0)
	var vh: Node = rb.get_node_or_null("Visuals")
	if vh != null:
		for c in vh.get_children():
			c.queue_free()
	if _frag_pool.size() < MAX_ACTIVE_FRAGMENTS:
		_frag_pool.append(rb)
	else:
		rb.queue_free()
	stats["active_fragments"] = _active_fragments.size()

func _schedule_fragment_fade(rb: RigidBody3D, mats: Array[StandardMaterial3D], settle_wait: float = 1.0, fade_dur: float = 0.40) -> void:
	var gen := int(rb.get_meta("frag_gen", 0))
	var tw := create_tween()
	tw.tween_interval(settle_wait)
	tw.tween_callback(func():
		if not is_instance_valid(rb) or int(rb.get_meta("frag_gen", -1)) != gen:
			return
		var ftw := create_tween()
		ftw.set_parallel(true)
		for m in mats:
			if m != null:
				ftw.tween_property(m, "albedo_color:a", 0.0, fade_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		ftw.chain().tween_callback(func():
			if is_instance_valid(rb) and int(rb.get_meta("frag_gen", -1)) == gen:
				_recycle_fragment(rb)
		)
	)

func _make_fragment_material(material_id: String, base_color: Color, metallic: float = 0.0, roughness: float = 0.88, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var shared := AssetLoader.get_block_material(material_id, base_color)
	if shared != null and shared.albedo_texture != null:
		m.albedo_texture = shared.albedo_texture
		m.uv1_triplanar = true
		m.uv1_world_triplanar = false
		# Match the parent block's object-space tile size so fragments keep the
		# same brick scale and stay locked to the fragment as it tumbles.
		var tile := 0.42
		if material_id in ["wood", "thatch", "brick", "mudbrick"]:
			tile = 0.48
		elif material_id in ["sandstone", "adobe", "stone"]:
			tile = 0.38
		m.uv1_scale = Vector3(tile, tile, tile)
		m.albedo_color = Color(1.0, 1.0, 1.0, alpha).darkened(randf_range(0.02, 0.16))
	else:
		m.albedo_color = base_color.darkened(randf_range(0.04, 0.22))
		m.albedo_color.a = alpha
	m.roughness = roughness
	m.metallic = metallic
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _spawn_masonry_crumble(pos: Vector3, block_size: Vector3, material_id: String, base_color: Color, inherit_vel: Vector3, with_rebar: bool, from_collapse: bool) -> void:
	var vol := block_size.x * block_size.y * block_size.z
	var desired := clampi(int(round(4.5 + sqrt(maxf(vol, 0.5)) * 1.4)), 4, 10)
	if from_collapse:
		desired = clampi(desired - 1, 4, 7)
	var count := _budget_count(desired)
	var half := block_size * 0.36
	var rebar_mat: StandardMaterial3D = null
	if with_rebar:
		rebar_mat = StandardMaterial3D.new()
		rebar_mat.albedo_color = Color(0.22, 0.20, 0.19, 1.0)
		rebar_mat.metallic = 0.72
		rebar_mat.roughness = 0.48
		rebar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	for i in range(count):
		var rb := _acquire_fragment()
		rb.mass = 0.42 if with_rebar else 0.32
		var off := Vector3(
			randf_range(-half.x, half.x),
			randf_range(-half.y, half.y),
			randf_range(-half.z * 0.6, half.z * 0.6)
		)
		rb.position = pos + off
		rb.position.y = maxf(rb.position.y, 0.16)

		var sx := clampf(block_size.x * randf_range(0.18, 0.38), 0.18, 0.56)
		var sy := clampf(block_size.y * randf_range(0.18, 0.36), 0.16, 0.50)
		var sz := clampf(block_size.z * randf_range(0.18, 0.36), 0.18, 0.50)
		if material_id == "brick":
			sx *= 1.25
			sy *= 0.72
		var frag_sz := Vector3(sx, sy, sz)

		var col: CollisionShape3D = rb.get_node("Col")
		(col.shape as BoxShape3D).size = frag_sz

		var vh: Node3D = rb.get_node("Visuals")
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = frag_sz
		mi.mesh = bm
		var mat := _make_fragment_material(material_id, base_color, 0.0, 0.92)
		mi.material_override = mat
		vh.add_child(mi)

		var mats: Array[StandardMaterial3D] = [mat]
		# Exposed rebar rods sticking out of concrete / reinforced / bunker chunks
		if with_rebar and i < 3:
			var rod := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(frag_sz.x * 1.9, 0.045, 0.045)
			rod.mesh = rm
			var r_clone: StandardMaterial3D = rebar_mat.duplicate()
			rod.material_override = r_clone
			rod.rotation_degrees = Vector3(randf_range(-18, 18), randf_range(-24, 24), randf_range(-22, 22))
			vh.add_child(rod)
			mats.append(r_clone)
			stats["concrete_rebar_spawned"] = int(stats["concrete_rebar_spawned"]) + 1

		var spread := Vector3(randf_range(-2.6, 2.6), randf_range(0.9, 3.3), randf_range(-1.1, 1.4))
		if from_collapse:
			spread *= 0.55
		rb.linear_velocity = inherit_vel * 0.55
		rb.apply_central_impulse(spread * rb.mass)
		rb.apply_torque_impulse(Vector3(randf_range(-2.2, 2.2), randf_range(-2.2, 2.2), randf_range(-3.2, 3.2)) * rb.mass)
		_schedule_fragment_fade(rb, mats, randf_range(0.95, 1.35), 0.38)
		stats["crumble_fragments_spawned"] = int(stats["crumble_fragments_spawned"]) + 1

func _spawn_wood_splinters(pos: Vector3, block_size: Vector3, material_id: String, base_color: Color, inherit_vel: Vector3, from_collapse: bool) -> void:
	var desired := 6 if not from_collapse else 5
	var count := _budget_count(desired)
	var half := block_size * 0.35
	var long_x := block_size.x >= block_size.y

	for i in range(count):
		var rb := _acquire_fragment()
		rb.mass = 0.22
		rb.position = pos + Vector3(randf_range(-half.x, half.x), randf_range(-half.y, half.y), randf_range(-half.z * 0.5, half.z * 0.5))
		rb.position.y = maxf(rb.position.y, 0.12)

		var plank_len := clampf(maxf(block_size.x, block_size.y) * randf_range(0.28, 0.58), 0.42, 1.05)
		var plank_t := randf_range(0.06, 0.12)
		var plank_w := randf_range(0.11, 0.22)
		var frag_sz := Vector3(plank_len, plank_t, plank_w) if long_x else Vector3(plank_w, plank_len, plank_t)

		var col: CollisionShape3D = rb.get_node("Col")
		(col.shape as BoxShape3D).size = frag_sz

		var vh: Node3D = rb.get_node("Visuals")
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = frag_sz
		mi.mesh = bm
		var mat := _make_fragment_material(material_id, base_color, 0.0, 0.85)
		mi.material_override = mat
		vh.add_child(mi)

		var spread := Vector3(randf_range(-3.0, 3.0), randf_range(1.2, 3.6), randf_range(-1.0, 1.3))
		if from_collapse:
			spread *= 0.55
		rb.linear_velocity = inherit_vel * 0.55
		rb.apply_central_impulse(spread * rb.mass)
		rb.apply_torque_impulse(Vector3(randf_range(-3.5, 3.5), randf_range(-3.5, 3.5), randf_range(-4.5, 4.5)) * rb.mass)
		_schedule_fragment_fade(rb, [mat], randf_range(0.95, 1.30), 0.35)
		stats["wood_splinters_spawned"] = int(stats["wood_splinters_spawned"]) + 1

func _spawn_metal_twist(pos: Vector3, block_size: Vector3, material_id: String, base_color: Color, inherit_vel: Vector3, from_collapse: bool) -> void:
	# Metal NEVER crumbles into chunks and NEVER emits a dust cloud.
	# Instead it bends/twists/buckles into 1-2 hinged jagged plates + bright sparks,
	# then falls and fades intact.
	var halves := 2 if (not from_collapse and maxf(block_size.x, block_size.y) >= 1.1) else 1
	var count := _budget_count(halves)
	for i in range(count):
		var rb := _acquire_fragment()
		rb.mass = 0.85
		var side := -1.0 if i == 0 else 1.0
		var half_sz := Vector3(
			maxf(0.28, block_size.x * (0.52 if halves == 2 else 0.92)),
			maxf(0.18, block_size.y * 0.88),
			maxf(0.16, block_size.z * 0.88)
		)
		rb.position = pos + Vector3(side * block_size.x * (0.22 if halves == 2 else 0.0), randf_range(-0.08, 0.12), 0.0)
		rb.position.y = maxf(rb.position.y, half_sz.y * 0.5 + 0.05)

		var col: CollisionShape3D = rb.get_node("Col")
		(col.shape as BoxShape3D).size = half_sz

		# Build a visibly buckled / V-hinged & twisted pair of welded metal sub-plates
		var vh: Node3D = rb.get_node("Visuals")
		var mat := _make_fragment_material(material_id, base_color, 0.72, 0.36)
		var sub_len := maxf(0.18, half_sz.x * 0.54)
		var bend_deg := randf_range(22.0, 44.0) * side
		var twist_deg := randf_range(-18.0, 18.0)

		var p1 := MeshInstance3D.new()
		var b1 := BoxMesh.new()
		b1.size = Vector3(sub_len, half_sz.y, half_sz.z)
		p1.mesh = b1
		p1.material_override = mat
		p1.position = Vector3(-sub_len * 0.42, 0.0, 0.0)
		p1.rotation_degrees = Vector3(twist_deg * 0.5, bend_deg * 0.45, bend_deg * 0.55)
		vh.add_child(p1)

		var p2 := MeshInstance3D.new()
		var b2 := BoxMesh.new()
		b2.size = Vector3(sub_len, half_sz.y * 0.94, half_sz.z)
		p2.mesh = b2
		p2.material_override = mat
		p2.position = Vector3(sub_len * 0.42, 0.04, 0.03)
		p2.rotation_degrees = Vector3(-twist_deg * 0.7, -bend_deg * 0.45, -bend_deg * 0.55)
		vh.add_child(p2)

		rb.linear_velocity = inherit_vel * 0.65
		rb.apply_central_impulse(Vector3(side * randf_range(1.2, 2.8), randf_range(1.0, 2.4), randf_range(-0.4, 0.6)) * rb.mass)
		rb.apply_torque_impulse(Vector3(randf_range(-1.8, 1.8), randf_range(-1.8, 1.8), -side * randf_range(2.2, 4.0)) * rb.mass)
		_schedule_fragment_fade(rb, [mat], 1.15, 0.45)
		stats["metal_twists_spawned"] = int(stats["metal_twists_spawned"]) + 1

	_spawn_metal_sparks(pos, 10 if not from_collapse else 5)

func _spawn_metal_sparks(pos: Vector3, desired: int) -> void:
	var avail := MAX_ACTIVE_SPARKS - _active_sparks
	var count := clampi(desired, 0, avail)
	for i in range(count):
		_active_sparks += 1
		stats["metal_sparks_spawned"] = int(stats["metal_sparks_spawned"]) + 1
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.16, 0.34), 0.035, 0.035)
		sp.mesh = bm
		var sm := StandardMaterial3D.new()
		var col := Color(1.0, randf_range(0.68, 0.94), randf_range(0.18, 0.42), 1.0)
		sm.albedo_color = col
		sm.emission_enabled = true
		sm.emission = col
		sm.emission_energy_multiplier = 3.6
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sp.material_override = sm
		sp.position = pos + Vector3(randf_range(-0.25, 0.25), randf_range(-0.15, 0.25), randf_range(-0.1, 0.25))
		add_child(sp)
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.25, 1.35), randf_range(-0.5, 0.7)).normalized()
		var target := sp.position + dir * randf_range(1.1, 2.8)
		target.y = maxf(0.08, target.y - 0.6)
		var dur := randf_range(0.22, 0.42)
		sp.rotation_degrees = Vector3(randf_range(-80, 80), randf_range(-80, 80), randf_range(-80, 80))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "position", target, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sm, "albedo_color:a", 0.0, dur)
		tw.chain().tween_callback(func():
			_active_sparks = maxi(0, _active_sparks - 1)
			if is_instance_valid(sp):
				sp.queue_free()
		)

func _spawn_sandbag_spill(pos: Vector3, block_size: Vector3, material_id: String, base_color: Color, inherit_vel: Vector3) -> void:
	# Slumped torn burlap sack halves + spilling sand stream
	var count := _budget_count(3)
	for i in range(count):
		var rb := _acquire_fragment()
		rb.mass = 0.28
		var side := float(i - 1)
		rb.position = pos + Vector3(side * block_size.x * 0.22, randf_range(-0.08, 0.12), randf_range(-0.1, 0.1))
		rb.position.y = maxf(rb.position.y, 0.14)
		var sz := Vector3(clampf(block_size.x * 0.36, 0.24, 0.55), clampf(block_size.y * 0.42, 0.14, 0.28), clampf(block_size.z * 0.48, 0.22, 0.44))
		var col: CollisionShape3D = rb.get_node("Col")
		(col.shape as BoxShape3D).size = sz
		var vh: Node3D = rb.get_node("Visuals")
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		var mat := _make_fragment_material(material_id, base_color, 0.0, 0.96)
		mi.material_override = mat
		vh.add_child(mi)
		rb.linear_velocity = inherit_vel * 0.35
		rb.apply_central_impulse(Vector3(side * randf_range(0.5, 1.4), randf_range(0.3, 1.1), randf_range(-0.3, 0.4)) * rb.mass)
		_schedule_fragment_fade(rb, [mat], 1.0, 0.40)
		stats["sandbag_spills_spawned"] = int(stats["sandbag_spills_spawned"]) + 1

	# Fast-falling sand grains spilling out of the torn burlap
	for _j in range(8):
		var grain := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = randf_range(0.06, 0.11)
		sph.height = sph.radius * 2.0
		sph.radial_segments = 6
		sph.rings = 4
		grain.mesh = sph
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.86, 0.72, 0.46, 0.92)
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		grain.material_override = gm
		grain.position = pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.2), randf_range(-0.15, 0.25))
		add_child(grain)
		var dst := Vector3(grain.position.x + randf_range(-0.7, 0.7), 0.06, grain.position.z + randf_range(-0.3, 0.4))
		var dur := randf_range(0.32, 0.58)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(grain, "position", dst, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(gm, "albedo_color:a", 0.0, dur + 0.18)
		tw.chain().tween_callback(grain.queue_free)

func _spawn_glass_shards(pos: Vector3, block_size: Vector3, material_id: String, base_color: Color, inherit_vel: Vector3) -> void:
	var count := _budget_count(7)
	for i in range(count):
		var rb := _acquire_fragment()
		rb.mass = 0.12
		rb.position = pos + Vector3(randf_range(-0.3, 0.3), randf_range(-0.25, 0.25), randf_range(-0.1, 0.2))
		rb.position.y = maxf(rb.position.y, 0.12)
		var sz := Vector3(randf_range(0.14, 0.30), randf_range(0.14, 0.28), 0.035)
		var col: CollisionShape3D = rb.get_node("Col")
		(col.shape as BoxShape3D).size = sz
		var vh: Node3D = rb.get_node("Visuals")
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		var mat := _make_fragment_material(material_id, base_color.lightened(0.25), 0.15, 0.12, 0.72)
		mi.material_override = mat
		vh.add_child(mi)
		rb.linear_velocity = inherit_vel * 0.5
		rb.apply_central_impulse(Vector3(randf_range(-2.8, 2.8), randf_range(0.8, 2.6), randf_range(-0.8, 1.0)) * rb.mass)
		rb.apply_torque_impulse(Vector3(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-3.0, 3.0)) * rb.mass)
		_schedule_fragment_fade(rb, [mat], 0.85, 0.30)
		stats["glass_shards_spawned"] = int(stats["glass_shards_spawned"]) + 1

func _spawn_dust_puff(pos: Vector3, block_size: Vector3, dust_color: Color, intensity: float = 1.0) -> void:
	stats["dust_puffs_spawned"] = int(stats["dust_puffs_spawned"]) + 1
	var count := 4
	var base_r := clampf(maxf(block_size.x, block_size.y) * 0.26 * intensity, 0.24, 0.72)
	for i in range(count):
		var puff := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = base_r * randf_range(0.75, 1.25)
		sph.height = sph.radius * 1.8
		sph.radial_segments = 8
		sph.rings = 5
		puff.mesh = sph
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(dust_color.r, dust_color.g, dust_color.b, clampf(0.46 * intensity, 0.22, 0.62))
		pm.roughness = 1.0
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff.material_override = pm
		puff.position = pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.15, 0.25), randf_range(-0.1, 0.35))
		add_child(puff)
		var dst := puff.position + Vector3(randf_range(-0.7, 0.7), randf_range(0.45, 1.15), randf_range(-0.2, 0.35))
		var dur := randf_range(0.55, 0.90)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "position", dst, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3.ONE * randf_range(1.7, 2.4), dur).set_ease(Tween.EASE_OUT)
		tw.tween_property(pm, "albedo_color:a", 0.0, dur)
		tw.chain().tween_callback(puff.queue_free)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var f := _find_anim_player(child)
		if f != null:
			return f
	return null

func spawn_ghost(pos: Vector3) -> void:
	# Subtle, understated defeat confirmation wisp (low opacity, small, quick fade)
	var root_wisp := Node3D.new()
	root_wisp.position = pos + Vector3(0.0, 0.45, 0.0)
	add_child(root_wisp)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.90, 0.84, 0.34)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = false

	var puff := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.38
	sph.radial_segments = 10
	sph.rings = 6
	puff.mesh = sph
	puff.material_override = mat
	root_wisp.add_child(puff)

	for i in range(2):
		var mote := MeshInstance3D.new()
		var ms := SphereMesh.new()
		ms.radius = 0.09
		ms.height = 0.14
		ms.radial_segments = 8
		ms.rings = 4
		mote.mesh = ms
		mote.material_override = mat
		mote.position = Vector3(randf_range(-0.18, 0.18), -0.10 - float(i) * 0.12, randf_range(-0.10, 0.10))
		root_wisp.add_child(mote)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(root_wisp, "position:y", pos.y + 1.55, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(root_wisp, "position:x", pos.x + randf_range(-0.18, 0.18), 0.65).set_trans(Tween.TRANS_SINE)
	tw.tween_property(root_wisp, "scale", Vector3(0.65, 0.95, 0.65), 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root_wisp.queue_free)
