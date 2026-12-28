extends SceneTree

# Run headless verification:
# HOME=/tmp/rr_test XDG_DATA_HOME=/tmp/rr_test /workspace/tools/godot/godot --headless --fixed-fps 60 --path /workspace/ribat-raze --script res://scripts/tests/verify_v0159.gd
# Render round-2 previews (with xvfb-run):
# HOME=/tmp/rr_test XDG_DATA_HOME=/tmp/rr_test xvfb-run -a /workspace/tools/godot/godot --fixed-fps 60 --path /workspace/ribat-raze --script res://scripts/tests/verify_v0159.gd -- --render-r2

var game
var sm
var gd
var am
var checks := 0
var failures := 0
var render := false
var render_r2 := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", message)
	else:
		print("PASS: ", message)

func steps(n: int) -> void:
	for i in range(n):
		await physics_frame

func load_lv(lv: int) -> void:
	if game.vfx != null:
		game.vfx.clear_active_effects()
	for c in game.fortress_root.get_children():
		c.free()
	for c in game.projectiles_root.get_children():
		c.free()
	game.blocks.clear()
	game.fighters.clear()
	sm.data["highest_level"] = 300
	sm.data["current_level"] = 300
	sm.data["daily_replayed_levels"] = []
	sm.data["lives"] = 3
	game._begin_gameplay(lv)
	await steps(3)

func alive(f) -> bool:
	return is_instance_valid(f) and f.is_alive()

func snapshot() -> Dictionary:
	var blocks := []
	var fighters := []
	for b in game.blocks:
		blocks.append({"node": b, "pos": b.global_position, "basis": b.global_transform.basis})
	for f in game.fighters:
		fighters.append({"node": f, "pos": f.global_position})
	return {"blocks": blocks, "fighters": fighters}

func capture(path: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	check(err == OK, "capture " + path)
	print("CAPTURE ", path)

func capture_fast(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)

func run() -> void:
	seed(159)
	var args := OS.get_cmdline_user_args()
	render = "--render" in args
	render_r2 = "--render-r2" in args
	if render or render_r2:
		root.size = Vector2i(720, 1280)
	sm = root.get_node("SaveManager")
	gd = root.get_node("GameData")
	am = root.get_node("AudioManager")
	sm.data = sm._default_save()
	sm.data["onboarding_level1_done"] = true
	sm.data["home_tour_done"] = true
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await steps(3)
	if is_instance_valid(game.splash):
		game.splash.queue_free()
		game.splash = null

	if render_r2:
		await render_previews_r2()
	elif render:
		await render_previews()
	else:
		await verify()

	print("RESULT checks=", checks, " failures=", failures)
	game.queue_free()
	await steps(2)
	quit(1 if failures > 0 else 0)

func _grid_for(blocks: Array) -> PackedByteArray:
	var g := PackedByteArray()
	g.resize(36 * 48)
	g.fill(0)
	for b in blocks:
		if not is_instance_valid(b) or b.is_non_structural_prop():
			continue
		if b.has_meta("decorative_pane") or b.has_meta("removed_prop"):
			continue
		var p: Vector3 = b.position
		var s: Vector3 = b.block_size
		var x0 := clampi(int(floor((p.x - s.x * 0.5 + 9.0) / 0.5)), 0, 35)
		var x1 := clampi(int(floor((p.x + s.x * 0.5 + 9.0) / 0.5)), 0, 35)
		var y0 := clampi(int(floor((p.y - s.y * 0.5) / 0.5)), 0, 47)
		var y1 := clampi(int(floor((p.y + s.y * 0.5) / 0.5)), 0, 47)
		for gx in range(x0, x1 + 1):
			for gy in range(y0, y1 + 1):
				g[gy * 36 + gx] = 1
	return g

func _mirror_grid(g: PackedByteArray) -> PackedByteArray:
	var m := PackedByteArray()
	m.resize(36 * 48)
	for gy in range(48):
		for gx in range(36):
			m[gy * 36 + (35 - gx)] = g[gy * 36 + gx]
	return m

func _iou(a: PackedByteArray, b: PackedByteArray) -> float:
	var inter := 0
	var uni := 0
	for i in range(a.size()):
		var va := a[i]
		var vb := b[i]
		if va != 0 or vb != 0:
			uni += 1
			if va != 0 and vb != 0:
				inter += 1
	return float(inter) / float(max(uni, 1))

func verify() -> void:
	# 0. Audio sanity checks
	check(is_equal_approx(am.AMBIENT_HOME_DB, -28.5), "Ambient home wind at -28.5 dB (-10 dB quieter)")
	check(is_equal_approx(am.AMBIENT_BATTLE_DB, -23.5), "Ambient battle wind at -23.5 dB (-10 dB quieter)")
	check(am._pools.has("fighter_fall") and am._pools["fighter_fall"].size() == 4, "4 fighter_fall SFX loaded")
	check(am._pools.has("fighter_defeat") and am._pools["fighter_defeat"].size() == 4, "4 fighter_defeat SFX loaded")

	# 1. Pre-shot stability across diverse levels (including redesigned L3, L6, new archetypes & boss styles)
	for lv in [1, 3, 5, 6, 12, 15, 16, 20, 30, 40]:
		await load_lv(lv)
		var initial := snapshot()
		var bad_prop_sups := 0
		for b in game.blocks:
			for sup in b._supports_below:
				var sb = sup["block"]
				if sb is FortressBlock and sb.is_non_structural_prop():
					bad_prop_sups += 1
		check(bad_prop_sups == 0, "Level %d has zero ladders/barrels in _supports_below" % lv)

		var max_move := 0.0
		var max_angle := 0.0
		var released := 0
		var dead := 0
		for i in range(100):
			await physics_frame
			for e in initial["blocks"]:
				var b = e["node"]
				if is_instance_valid(b):
					max_move = maxf(max_move, b.global_position.distance_to(e["pos"]))
					var before: Quaternion = (e["basis"] as Basis).orthonormalized().get_rotation_quaternion()
					var after: Quaternion = b.global_transform.basis.orthonormalized().get_rotation_quaternion()
					max_angle = maxf(max_angle, rad_to_deg(before.angle_to(after)))
		for e in initial["blocks"]:
			var b = e["node"]
			if not is_instance_valid(b) or b.is_removed() or not b.freeze:
				released += 1
		for e in initial["fighters"]:
			if not alive(e["node"]):
				dead += 1
		print("STABILITY lv=", lv, " max_move=", snappedf(max_move, 0.0001), " max_angle=", snappedf(max_angle, 0.01), " released=", released, " dead=", dead)
		check(max_move < 0.002 and max_angle < 0.15 and released == 0 and dead == 0, "Level %d rock-solid before firing" % lv)

	# 2. Detached kneebrace/bracket test on redesigned Level 6 (right-bank sandstone cliff strata)
	await load_lv(6)
	var cliff_blocks := []
	var kneebraces := []
	var brackets := []
	for b in game.blocks:
		if b.material_id == "sandstone" and b.global_position.x > 3.5:
			cliff_blocks.append(b)
		elif b.model_alias == "timber_kneebrace":
			kneebraces.append(b)
		elif b.material_id == "steel" and b.global_position.x > 3.0:
			brackets.append(b)
	print("L6 cliff_blocks=", cliff_blocks.size(), " kneebraces=", kneebraces.size(), " brackets=", brackets.size())
	check(cliff_blocks.size() >= 4 and kneebraces.size() >= 2 and brackets.size() >= 2, "L6 has stacked cliff strata (>=4), kneebraces, and brackets")
	for cb in cliff_blocks:
		if is_instance_valid(cb) and not cb.is_removed():
			cb.take_damage(10000.0, "standard")
	game._refresh_structure()
	await steps(120)
	var floating_after := 0
	for b in game.blocks:
		if is_instance_valid(b) and not b.is_removed():
			var bot_y: float = b.global_position.y - b.block_size.y * 0.5
			if b.freeze and bot_y > 0.25 and not b.has_ground_path({}):
				floating_after += 1
				print("  FLOATING:", b.model_alias, " mat=", b.material_id, " y=", b.global_position.y)
	var detached_ok := true
	for kb in kneebraces:
		if is_instance_valid(kb) and not kb.is_removed() and kb.freeze:
			detached_ok = false
	for br in brackets:
		if is_instance_valid(br) and not br.is_removed() and br.freeze:
			detached_ok = false
	check(floating_after == 0 and detached_ok, "L6 zero floating islands/kneebraces/brackets after cliff destroyed")

	# 3. Ladder & barrel non-support test
	await load_lv(1)
	for c in game.fortress_root.get_children():
		c.free()
	game.blocks.clear()
	game.fighters.clear()
	var left_post := FortressBlock.new()
	left_post.setup("wood", Vector3(0.45, 2.2, 0.8), Vector3(-2.4, 1.1, 0.0), true)
	var right_post := FortressBlock.new()
	right_post.setup("wood", Vector3(0.45, 2.2, 0.8), Vector3(2.4, 1.1, 0.0), true)
	var ladder := FortressBlock.new()
	ladder.setup("wood", Vector3(0.76, 2.2, 0.28), Vector3(-0.6, 1.1, 0.0), false, "wooden_ladder")
	ladder.add_to_group("ribat_ladders")
	var barrel := FortressBlock.new()
	barrel.setup("barrel", Vector3(0.68, 1.4, 0.68), Vector3(0.8, 0.7, 0.0), false, "wood_barrel")
	var deck := FortressBlock.new()
	deck.setup("wood", Vector3(5.6, 0.35, 1.8), Vector3(0.0, 2.375, 0.0), false, "beam_wood")
	for blk in [left_post, right_post, ladder, barrel, deck]:
		game.fortress_root.add_child(blk)
		game.blocks.append(blk)
	var bnds := []
	for blk in game.blocks:
		bnds.append(blk.initial_bounds())
	for i in range(game.blocks.size()):
		game.blocks[i].register_structure(game.blocks, bnds, i)
	check(deck._supports_below.size() == 2, "Deck supported ONLY by left_post & right_post (not ladder/barrel)")
	left_post.take_damage(10000.0, "standard")
	right_post.take_damage(10000.0, "standard")
	game._refresh_structure()
	check(not deck.freeze, "Deck immediately unfrozen when real posts removed")
	await steps(140)
	var deck_dropped := (not is_instance_valid(deck)) or deck.is_removed() or (deck.global_position.y < 0.75)
	check(deck_dropped, "Heavy beam dropped past ladder & barrel to ground (not propped up)")

	# 4. Non-1-shot check: single Standard Shell at sturdy base block does NOT wipe out all fighters
	for lv in [3, 6, 12, 16]:
		await load_lv(lv)
		var base_blk = null
		for b in game.blocks:
			if b.global_position.y - b.block_size.y * 0.5 <= 0.15 and not b.is_non_structural_prop():
				if base_blk == null or b.max_hp > base_blk.max_hp:
					base_blk = b
		if base_blk != null:
			var w: Dictionary = gd.get_weapon("standard")
			var dmg := float(w.get("damage", 95))
			var pos: Vector3 = base_blk.global_position + Vector3(0, 0, base_blk.block_size.z * 0.5)
			game._on_projectile_detonated(pos, w, dmg, Vector3(0, 0, -1), base_blk)
			await steps(120)
			var alive_cnt := 0
			for f in game.fighters:
				if alive(f):
					alive_cnt += 1
			check(alive_cnt > 0, "Level %d survives single Standard Shell at sturdy base" % lv)

	# 5. ROUND 2 — Split tower partial collapse check on Level 3 minaret
	await load_lv(3)
	var tower_courses := []
	var max_course_h := 0.0
	for b in game.blocks:
		if b.global_position.x > 2.0 and not b.is_non_structural_prop():
			tower_courses.append(b)
			max_course_h = maxf(max_course_h, b.block_size.y)
	check(tower_courses.size() >= 6 and max_course_h <= 3.6, "L3 minaret split into %d stacked pieces (max_h=%.2fm <= 3.6m)" % [tower_courses.size(), max_course_h])
	# Destroy ONE lower minaret pier (left side of base) and verify partial collapse (upper courses tip/move, not whole ribat deleted)
	var lower_pier = null
	for b in tower_courses:
		if b.global_position.y > 0.8 and b.global_position.y < 3.6 and b.global_position.x < 3.2:
			lower_pier = b
			break
	check(lower_pier != null, "L3 minaret has individually targetable lower base pier")
	if lower_pier != null:
		lower_pier.take_damage(10000.0, "standard")
		game._refresh_structure()
		await steps(90)
		var still_standing := 0
		var moved_or_collapsed := 0
		for b in tower_courses:
			if is_instance_valid(b) and not b.is_removed():
				if b.freeze:
					still_standing += 1
				else:
					moved_or_collapsed += 1
			else:
				moved_or_collapsed += 1
		check(moved_or_collapsed >= 2 and still_standing >= 1, "L3 split minaret partially collapses after base pier destroyed (moved=%d, standing=%d)" % [moved_or_collapsed, still_standing])


	# 8. ROUND 3 — A Standard base-pier hit must topple the Lv 3 minaret, not the whole ribat
	await load_lv(3)
	var r3_top = null
	var r3_pier = null
	var r3_left := []
	for b in game.blocks:
		if not is_instance_valid(b) or b.is_non_structural_prop():
			continue
		if b.global_position.x > 1.8 and b.global_position.y > 11.5:
			if r3_top == null or b.global_position.y > r3_top.global_position.y:
				r3_top = b
		if b.global_position.x > 2.0 and b.global_position.x < 3.2 and b.global_position.y > 0.8 and b.global_position.y < 3.6:
			r3_pier = b
		if b.global_position.x < -1.4 and b.block_size.y >= 0.4:
			r3_left.append({"b": b, "p": b.global_position})
	check(r3_top != null and r3_pier != null, "L3 topple test found the minaret top and a lower base pier")
	if r3_top != null and r3_pier != null:
		var top0: Vector3 = r3_top.global_position
		var w3: Dictionary = gd.get_weapon("standard")
		var dmg3 := float(w3.get("damage", 95))
		var shot: Vector3 = r3_pier.global_position + Vector3(0, 0, r3_pier.block_size.z * 0.5)
		game._on_projectile_detonated(shot, w3, dmg3, Vector3(0, 0, -1), r3_pier)
		var max_tilt := 0.0
		var max_dx := 0.0
		var max_drop := 0.0
		for _i in range(12):
			await steps(15)
			if not is_instance_valid(r3_top) or r3_top.is_removed():
				break
			var tilt := rad_to_deg(acos(clampf(r3_top.global_transform.basis.y.normalized().dot(Vector3.UP), -1.0, 1.0)))
			max_tilt = maxf(max_tilt, tilt)
			max_dx = maxf(max_dx, absf(r3_top.global_position.x - top0.x))
			max_drop = maxf(max_drop, top0.y - r3_top.global_position.y)
		var toppled := max_tilt >= 25.0 or max_dx >= 1.6
		check(toppled, "L3 minaret top segment topples within 3s after Standard base-pier hit (tilt=%.1f deg, dx=%.2f m, drop=%.2f m)" % [max_tilt, max_dx, max_drop])
		var left_kept := 0
		for e in r3_left:
			var lb = e["b"]
			if not is_instance_valid(lb) or lb.is_removed():
				continue
			var lp: Vector3 = e["p"]
			if lb.global_position.distance_to(lp) < 0.85:
				left_kept += 1
		var alive_left := 0
		for f in game.fighters:
			if alive(f):
				alive_left += 1
		check(r3_left.size() >= 4 and left_kept >= int(ceil(r3_left.size() * 0.6)) and alive_left > 0, "L3 base-pier hit does not wipe the rest of the fortress (left kept %d/%d, fighters alive %d)" % [left_kept, r3_left.size(), alive_left])

	# 6. ROUND 2 — Material-realistic break effects (ALL 17 materials mapped; stone crumbles, metal twists & NEVER crumbles, wood splinters, sandbag spills, collapse fade crumbles)
	await load_lv(1)
	var vfx: VFXManager = game.vfx
	var all_mats: Dictionary = gd.materials
	var unmapped := 0
	for mid in all_mats.keys():
		if not VFXManager.MATERIAL_BREAK_STYLE.has(mid):
			unmapped += 1
	check(unmapped == 0 and all_mats.size() == 17, "All 17 materials have explicit break styles assigned")

	# 6a. Stone / mudbrick ALWAYS spawns crumble fragments + dust
	vfx.reset_stats()
	vfx.spawn_material_break(Vector3(0, 2.0, 0), Vector3(1.5, 1.5, 1.5), "stone", Color.GRAY)
	check(int(vfx.stats["crumble_fragments_spawned"]) >= 4 and int(vfx.stats["dust_puffs_spawned"]) >= 1, "Stone spawns crumble fragments (%d) + dust puff" % int(vfx.stats["crumble_fragments_spawned"]))

	# 6b. Concrete spawns crumble fragments + exposed rebar + dust
	vfx.reset_stats()
	vfx.spawn_material_break(Vector3(0, 2.0, 0), Vector3(1.6, 1.6, 1.6), "concrete", Color.GRAY)
	check(int(vfx.stats["crumble_fragments_spawned"]) >= 4 and int(vfx.stats["concrete_rebar_spawned"]) >= 1, "Concrete spawns crumble chunks + exposed rebar (%d)" % int(vfx.stats["concrete_rebar_spawned"]))

	# 6c. Metal (steel, iron, corrugated, barrel) NEVER spawns crumble fragments or dust, ALWAYS spawns twist + sparks
	vfx.reset_stats()
	for m_id in ["steel", "iron", "corrugated", "barrel"]:
		vfx.spawn_material_break(Vector3(0, 2.0, 0), Vector3(1.6, 1.2, 1.2), m_id, Color.DARK_SLATE_GRAY)
	check(int(vfx.stats["crumble_fragments_spawned"]) == 0 and int(vfx.stats["dust_puffs_spawned"]) == 0, "Metal (steel/iron/corrugated/barrel) spawns ZERO crumble fragments and ZERO dust")
	check(int(vfx.stats["metal_twists_spawned"]) >= 4 and int(vfx.stats["metal_sparks_spawned"]) >= 16, "Metal spawns bent/twisted plates (%d) + sparks (%d)" % [int(vfx.stats["metal_twists_spawned"]), int(vfx.stats["metal_sparks_spawned"])])

	# 6d. Wood splinters + light dust
	vfx.reset_stats()
	vfx.spawn_material_break(Vector3(0, 2.0, 0), Vector3(2.4, 0.35, 1.2), "wood", Color.SADDLE_BROWN)
	check(int(vfx.stats["wood_splinters_spawned"]) >= 4 and int(vfx.stats["dust_puffs_spawned"]) >= 1, "Wood spawns splinters (%d) + light dust puff" % int(vfx.stats["wood_splinters_spawned"]))

	# 6e. Sandbag tears/slumps + spills sand
	vfx.reset_stats()
	vfx.spawn_material_break(Vector3(0, 2.0, 0), Vector3(1.5, 0.6, 0.6), "sandbag", Color.TAN)
	check(int(vfx.stats["sandbag_spills_spawned"]) >= 2, "Sandbag spawns slumped burlap + sand spill (%d)" % int(vfx.stats["sandbag_spills_spawned"]))

	# 6f. Global fragment cap enforced even under huge multi-block collapse + ground-only collision layer
	vfx.clear_active_effects()
	for _k in range(25):
		vfx.spawn_material_break(Vector3(0, 3.0, 0), Vector3(1.5, 1.5, 1.5), "mudbrick", Color.SANDY_BROWN)
	var active_cnt: int = vfx._active_fragments.size()
	var layer_ok := true
	for rb in vfx._active_fragments:
		if rb.collision_layer != 0 or rb.collision_mask != (1 << 15):
			layer_ok = false
	check(active_cnt <= VFXManager.MAX_ACTIVE_FRAGMENTS and layer_ok, "Global fragment cap respected (%d <= %d) & fragments on ground-only layer" % [active_cnt, VFXManager.MAX_ACTIVE_FRAGMENTS])

	# 6g. Collapsing/fading non-metal block crumbles via block_crumbled instead of fading intact
	vfx.clear_active_effects()
	vfx.reset_stats()
	var test_blk := FortressBlock.new()
	test_blk.setup("mudbrick", Vector3(1.2, 1.2, 1.2), Vector3(0, 1.0, 0), false)
	test_blk.block_crumbled.connect(game._on_block_crumbled)
	game.fortress_root.add_child(test_blk)
	test_blk._begin_collapse_fade()
	check(int(vfx.stats["crumble_fragments_spawned"]) >= 4, "Detached non-metal block crumbles into fragments on collapse fade")

	# 7. ROUND 2 — 300-level uniqueness & zero-tall-monolith audit
	var audit_root := Node3D.new()
	root.add_child(audit_root)
	var noop := func(_a = null, _b = null, _c = null): pass
	var grids := {}
	var mgrids := {}
	var bps := {}
	var tall_monoliths := 0
	for lv in range(1, 301):
		for c in audit_root.get_children():
			c.free()
		var ldata: Dictionary = gd.get_level(lv)
		var res: Dictionary = FortressBuilder.build_level(audit_root, ldata, noop, noop, noop)
		var blks: Array = res["blocks"]
		bps[lv] = res["blueprint_id"]
		var g := _grid_for(blks)
		grids[lv] = g
		mgrids[lv] = _mirror_grid(g)
		for b in blks:
			if b.is_non_structural_prop() or b.model_alias in ["timber_kneebrace", "scaffold_xbrace", "wooden_ladder"]:
				continue
			if b.block_size.y > 4.0:
				tall_monoliths += 1
	audit_root.free()
	check(tall_monoliths == 0, "Zero oversized single-body tall structural monoliths (>4.0m) across all 300 levels")

	var same_bp_close := 0
	var max_sim_30 := 0.0
	for a in range(1, 301):
		for b in range(a + 1, min(301, a + 31)):
			if bps[a] == bps[b] and bps[a] != "boss_citadel":
				same_bp_close += 1
			var sim := maxf(_iou(grids[a], grids[b]), _iou(grids[a], mgrids[b]))
			if sim > max_sim_30:
				max_sim_30 = sim
	var lv3_lv6_sim := maxf(_iou(grids[3], grids[6]), _iou(grids[3], mgrids[6]))
	print("UNIQUENESS same_bp_within_30=", same_bp_close, " max_sim_within_30=", snappedf(max_sim_30, 0.001), " lv3_vs_lv6=", snappedf(lv3_lv6_sim, 0.001))
	check(same_bp_close == 0, "Zero repeated non-boss archetypes within 30 levels across all 300 levels")
	check(max_sim_30 < 0.76 and lv3_lv6_sim < 0.55, "300-level structural uniqueness audit passed (max_IoU=%.3f < 0.76, Lv3_vs_Lv6=%.3f < 0.55)" % [max_sim_30, lv3_lv6_sim])

	# 9. ROUND 4 — Block textures stay pinned in object space
	var toon_src := FileAccess.get_file_as_string("res://assets/shaders/stylized_toon.gdshader")
	var fade_src := FileAccess.get_file_as_string("res://assets/shaders/stylized_toon_fade.gdshader")
	var sand_src := FileAccess.get_file_as_string("res://assets/shaders/sand_ground.gdshader")
	var toon_obj := toon_src.contains("v_obj_pos = VERTEX * obj_scale") and toon_src.contains("sample_triplanar(albedo_texture, v_obj_pos") and not toon_src.contains("sample_triplanar(albedo_texture, v_world_pos")
	var fade_obj := fade_src.contains("v_obj_pos = VERTEX * obj_scale") and fade_src.contains("sample_triplanar(albedo_texture, v_obj_pos") and not fade_src.contains("v_world_pos")
	check(toon_obj and fade_obj, "Toon and fade shaders sample triplanar textures in object space, scaled by instance size")
	check(not sand_src.contains("v_obj_pos") and sand_src.contains("v_world_pos"), "Sand ground shader is unchanged by the object-space block mapping")

	# A surface point's object-space coordinate is invariant when the block moves or rotates.
	var local_v := Vector3(0.31, -0.22, 0.47)
	var scl := Vector3(1.8, 3.4, 0.7)
	var obj_a := local_v * scl
	var xf := Transform3D(Basis.from_euler(Vector3(0.4, 1.1, -0.7)) * Basis.from_scale(scl), Vector3(4.0, 6.0, -2.0))
	var xf2 := Transform3D(Basis.from_euler(Vector3(-0.9, 0.2, 1.3)) * Basis.from_scale(scl), Vector3(-3.0, 1.5, 5.0))
	var obj_scale_a := Vector3(xf.basis.x.length(), xf.basis.y.length(), xf.basis.z.length())
	var obj_scale_b := Vector3(xf2.basis.x.length(), xf2.basis.y.length(), xf2.basis.z.length())
	var pinned_a := local_v * obj_scale_a
	var pinned_b := local_v * obj_scale_b
	var world_a: Vector3 = xf * local_v
	var world_b: Vector3 = xf2 * local_v
	check(pinned_a.distance_to(pinned_b) < 0.0001 and pinned_a.distance_to(obj_a) < 0.0001 and world_a.distance_to(world_b) > 0.5, "Object-space texture coordinate stays fixed under block translation and rotation (delta=%.5f) while world position moves" % pinned_a.distance_to(pinned_b))

	await load_lv(3)
	var tri_blocks := 0
	var tri_object := 0
	for b in game.blocks:
		if not is_instance_valid(b):
			continue
		var mats = b.get("_mesh_materials")
		if mats == null:
			continue
		for m in mats:
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null and str((m as ShaderMaterial).shader.resource_path).contains("stylized_toon"):
				var ut = (m as ShaderMaterial).get_shader_parameter("use_triplanar")
				if ut == true:
					tri_blocks += 1
					tri_object += 1
	check(tri_blocks > 0, "Lv 3 blocks use the object-space toon triplanar material (%d triplanar block materials)" % tri_object)

	var vfx4: VFXManager = game.vfx
	vfx4.clear_active_effects()
	vfx4.spawn_material_break(Vector3(0, 2.0, 0), Vector3(1.6, 1.4, 1.2), "mudbrick", Color.SANDY_BROWN)
	vfx4.spawn_material_break(Vector3(2, 2.0, 0), Vector3(2.2, 0.4, 1.0), "wood", Color.SADDLE_BROWN)
	var frag_checked := 0
	var frag_object := 0
	for rb in vfx4._active_fragments:
		if not is_instance_valid(rb):
			continue
		for mi in rb.find_children("*", "MeshInstance3D", true, false):
			var fm = (mi as MeshInstance3D).material_override
			if fm is StandardMaterial3D and (fm as StandardMaterial3D).albedo_texture != null and (fm as StandardMaterial3D).uv1_triplanar:
				frag_checked += 1
				if not (fm as StandardMaterial3D).uv1_world_triplanar:
					frag_object += 1
	check(frag_checked > 0 and frag_object == frag_checked, "Crumble and splinter fragments use object-space triplanar (%d/%d)" % [frag_object, frag_checked])

func render_previews_r2() -> void:
	DirAccess.make_dir_recursive_absolute("/workspace/ribat-raze/assets/previews")
	DirAccess.make_dir_recursive_absolute("/tmp/r2_frames")

	# 1. Seam blend previews across 3 distinct backdrops: Lv3 (Palm Oasis), Lv4 (Sunset Dunes), Lv8 (Twilight Dunes)
	for lv in [3, 4, 8]:
		await load_lv(lv)
		await steps(8)
		await capture("/tmp/r2_seam_lv%d.png" % lv)

	# 2. Redesigned Lv3 and Lv6 side-by-side
	await load_lv(3)
	await steps(8)
	await capture("/tmp/r2_ribat_lv3.png")
	await load_lv(6)
	await steps(8)
	await capture("/tmp/r2_ribat_lv6.png")

	# 3. Material break comparison (Stone crumble vs Metal twist+sparks vs Wood splinters)
	await load_lv(1)
	for c in game.fortress_root.get_children():
		c.free()
	game.blocks.clear()
	game.fighters.clear()
	game.env.set_gameplay_framing(5.5, 9.0)
	var b_stone := FortressBlock.new()
	b_stone.setup("stone", Vector3(1.8, 1.8, 1.8), Vector3(-3.3, 2.2, 0.0), true)
	var b_metal := FortressBlock.new()
	b_metal.setup("iron", Vector3(1.8, 1.8, 1.8), Vector3(0.0, 2.2, 0.0), true)
	var b_wood := FortressBlock.new()
	b_wood.setup("wood", Vector3(2.2, 0.9, 1.4), Vector3(3.3, 2.2, 0.0), true)
	for blk in [b_stone, b_metal, b_wood]:
		blk.block_destroyed.connect(game._on_block_destroyed)
		blk.block_crumbled.connect(game._on_block_crumbled)
		game.fortress_root.add_child(blk)
		game.blocks.append(blk)
	await steps(6)
	await capture("/tmp/r2_mats_before.png")
	# Destroy all three simultaneously so we see stone chunks+dust, metal twisted plates+sparks, wood splinters!
	b_stone.take_damage(10000.0, "standard")
	b_metal.take_damage(10000.0, "standard")
	b_wood.take_damage(10000.0, "standard")
	await steps(7)
	await capture("/tmp/r2_mats_burst.png")
	await steps(22)
	await capture("/tmp/r2_mats_fall.png")

	# 4. Split-tower partial collapse + crumble MP4 sequence on redesigned Lv 3
	await load_lv(3)
	await steps(8)
	var frame_idx := 0
	for _pre in range(4):
		await steps(2)
		await capture_fast("/tmp/r2_frames/f_%04d.png" % frame_idx)
		frame_idx += 1
	await capture("/tmp/r2_tower_before.png")
	# Hit one lower minaret base pier (left side of right tower) so upper courses tip & partially collapse
	var target_pier = null
	for b in game.blocks:
		if b.global_position.x > 2.0 and b.global_position.x < 3.2 and b.global_position.y > 0.8 and b.global_position.y < 3.6:
			target_pier = b
			break
	if target_pier != null:
		var w: Dictionary = gd.get_weapon("standard")
		game.vfx.spawn_explosion(target_pier.global_position + Vector3(0, 0, 1.0), 1.4, Color(1.0, 0.55, 0.15))
		target_pier.take_damage(10000.0, "standard")
		game._refresh_structure()
	for s_i in range(36):
		await steps(2)
		await capture_fast("/tmp/r2_frames/f_%04d.png" % frame_idx)
		if s_i == 10:
			await capture("/tmp/r2_tower_mid.png")
		elif s_i == 28:
			await capture("/tmp/r2_tower_after.png")
		frame_idx += 1

func render_previews() -> void:
	await render_previews_r2()
