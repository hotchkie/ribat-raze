class_name VFXManager
extends Node3D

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

func spawn_chip_chunks(pos: Vector3, mat_color: Color) -> void:
	# Chunky masonry/wood splinters flying off a damaged (not yet destroyed) block
	for i in range(5):
		var chip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.14, 0.28), randf_range(0.11, 0.22), randf_range(0.14, 0.26))
		chip.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = mat_color.darkened(randf_range(0.05, 0.25))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		chip.material_override = m
		chip.position = pos + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.3), randf_range(0.2, 0.5))
		add_child(chip)
		var target := Vector3(chip.position.x + randf_range(-1.4, 1.4), maxf(0.1, chip.position.y - randf_range(0.6, 1.8)), chip.position.z + randf_range(0.1, 0.4))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(chip, "position", target, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(chip, "rotation_degrees", Vector3(randf_range(-260, 260), randf_range(-260, 260), 0), 0.45)
		tw.chain().tween_interval(0.55)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.35)
		tw.tween_callback(chip.queue_free)

func spawn_rubble(pos: Vector3, mat_color: Color) -> void:
	# 3 small tumbling debris chunks that settle and fade out after 1.0s
	for i in range(3):
		var rb := RigidBody3D.new()
		rb.mass = 0.35
		rb.axis_lock_linear_z = true
		rb.collision_layer = 0
		# Decorative rubble only collides with the ground; it must never hold up blocks.
		rb.collision_mask = 1 << 15
		rb.position = pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.3), randf_range(-0.15, 0.15))

		var sz := Vector3(randf_range(0.24, 0.42), randf_range(0.20, 0.36), randf_range(0.24, 0.40))
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		col.shape = bs
		rb.add_child(col)

		var chunk := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		chunk.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = mat_color.darkened(randf_range(0.05, 0.28))
		m.roughness = 0.9
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		chunk.material_override = m
		rb.add_child(chunk)
		add_child(rb)

		rb.apply_central_impulse(Vector3(randf_range(-2.2, 2.6), randf_range(1.0, 3.2), 0.0))
		rb.apply_torque_impulse(Vector3(0.0, 0.0, randf_range(-2.5, 2.5)))

		var tw := create_tween()
		tw.tween_interval(1.0)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(rb.queue_free)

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

	# Soft small rising dust/spirit wisp
	var puff := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.38
	sph.radial_segments = 10
	sph.rings = 6
	puff.mesh = sph
	puff.material_override = mat
	root_wisp.add_child(puff)

	# Two tiny trailing translucent motes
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
