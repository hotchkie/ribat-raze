class_name FortressBuilder
extends Node

# Concept-art vibrant turban colorways:
# Emerald Green (grunt), Royal Purple (heavy), Burnt Orange (sniper), Crimson Red (commander)
const TURBAN_COLORS := ["#2D6A3E", "#7B3F8C", "#D97724", "#B62A24"]

# 16 distinct architectural blueprint families so Levels 1-10 are individually curated
# and every level 1-300 has a unique silhouette, footprint, and demolition strategy.
const NON_BOSS_BLUEPRINTS := [
	"single_deck_gatehouse",       # Lv 1
	"l_corner_watchtower",         # Lv 2
	"twin_pillars_timber_bridge",  # Lv 3
	"staggered_split_outpost",     # Lv 4
	"cantilevered_overhang_fort",  # Lv 5
	"courtyard_arch_twin_parapets",# Lv 6
	"stepped_mudbrick_ziggurat",   # Lv 7
	"sniper_perch_supply_depot",   # Lv 8
	"double_deck_concept_ribat",   # Lv 9 (concept-art showcase!)
	"tri_tower_wall",              # Lv 11+
	"bridged_twin_bastions",       # Lv 12+
	"fortified_caravan_arch",      # Lv 13+
	"stacked_scaffolding_keep",    # Lv 14+
	"split_compound_bunker",       # Lv 15+
	"elevated_rampart_battery",    # Lv 16+
	"tall_scaffolding_keep",
	"twin_high_towers_lintel",
	"stepped_five_story_citadel",
	"highrise_cantilever_rampart",
]

static func get_level_blueprint_id(lv: int, is_boss: bool) -> String:
	if is_boss:
		return "boss_citadel_%d" % (int(lv / 10) % 4)
	if lv == 5:
		return "tall_scaffolding_keep"
	if lv == 6:
		return "twin_high_towers_lintel"
	if lv >= 1 and lv <= 9:
		return NON_BOSS_BLUEPRINTS[lv - 1]
	# Levels 11+: deterministic non-consecutive cycle across all 15 non-boss families
	# Skip boss multiples of 10 so every non-boss level index advances cleanly
	var non_boss_idx := lv - int((lv - 1) / 10) - 1
	var cycle := int(non_boss_idx / NON_BOSS_BLUEPRINTS.size())
	var stride_idx := (non_boss_idx + cycle * 3) % NON_BOSS_BLUEPRINTS.size()
	return NON_BOSS_BLUEPRINTS[stride_idx]

static func build_level(parent: Node3D, level_data: Dictionary, on_block_destroyed: Callable, on_block_damaged: Callable, on_fighter_eliminated: Callable) -> Dictionary:
	var blocks: Array[FortressBlock] = []
	var fighters: Array[EnemyFighter] = []

	var lv: int = int(level_data.get("level", 1))
	var mats: Array = level_data.get("materials", ["mudbrick", "wood"])
	var primary := str(mats[0]) if mats.size() > 0 else "mudbrick"
	var secondary := str(mats[1]) if mats.size() > 1 else "wood"
	var accent := str(mats[2]) if mats.size() > 2 else ("adobe" if primary == "mudbrick" else primary)
	var is_boss := bool(level_data.get("is_boss", false))
	var target_figs := int(level_data.get("figures", 5))

	# Deterministic per-level RNG so the same level always builds identically,
	# while every level 1..300 gets distinct mirror/width/height/prop variations.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lv * 7919 + 104729)
	var mirror: float = 1.0
	if lv >= 11:
		mirror = -1.0 if rng.randi() % 2 == 1 else 1.0
	var width_scale: float = 1.0 if lv <= 10 else rng.randf_range(0.92, 1.12)
	var extra_tier: int = 0 if lv <= 10 else (1 if (lv >= 25 and rng.randf() < 0.45) else 0)

	var bp := get_level_blueprint_id(lv, is_boss)
	var ctx := {
		"parent": parent,
		"blocks": blocks,
		"fighters": fighters,
		"on_block_destroyed": on_block_destroyed,
		"on_block_damaged": on_block_damaged,
		"on_fighter_eliminated": on_fighter_eliminated,
		"turban_idx": lv % TURBAN_COLORS.size(),
		"fighter_roster": _build_shuffled_roster(rng),
		"fighter_cursor": 0,
		"rng": rng,
		"mirror": mirror,
		"wscale": width_scale,
		"extra_tier": extra_tier,
		"level": lv,
		"blueprint": bp,
	}

	if is_boss:
		var boss_variant := int(lv / 10) % 4
		if lv == 10 or boss_variant == 1:
			_build_stepped_five_story_citadel(ctx, primary, secondary, accent, target_figs)
		elif boss_variant == 2:
			_build_highrise_cantilever_rampart(ctx, primary, secondary, accent, target_figs)
		elif boss_variant == 3:
			_build_tall_scaffolding_keep(ctx, primary, secondary, accent, target_figs)
		else:
			_build_boss_citadel(ctx, primary, secondary, accent, target_figs)
	else:
		match bp:
			"single_deck_gatehouse":
				_build_single_deck_gatehouse(ctx, primary, secondary, accent, target_figs)
			"l_corner_watchtower":
				_build_l_corner_watchtower(ctx, primary, secondary, accent, target_figs)
			"twin_pillars_timber_bridge":
				_build_twin_pillars_timber_bridge(ctx, primary, secondary, accent, target_figs)
			"staggered_split_outpost":
				_build_staggered_split_outpost(ctx, primary, secondary, accent, target_figs)
			"cantilevered_overhang_fort":
				_build_cantilevered_overhang_fort(ctx, primary, secondary, accent, target_figs)
			"courtyard_arch_twin_parapets":
				_build_courtyard_arch_twin_parapets(ctx, primary, secondary, accent, target_figs)
			"stepped_mudbrick_ziggurat":
				_build_stepped_mudbrick_ziggurat(ctx, primary, secondary, accent, target_figs)
			"sniper_perch_supply_depot":
				_build_sniper_perch_supply_depot(ctx, primary, secondary, accent, target_figs)
			"double_deck_concept_ribat":
				_build_double_deck_concept_ribat(ctx, primary, secondary, accent, target_figs)
			"tri_tower_wall":
				_build_tri_tower_wall(ctx, primary, secondary, accent, target_figs)
			"bridged_twin_bastions":
				_build_bridged_twin_bastions(ctx, primary, secondary, accent, target_figs)
			"fortified_caravan_arch":
				_build_fortified_caravan_arch(ctx, primary, secondary, accent, target_figs)
			"stacked_scaffolding_keep":
				_build_stacked_scaffolding_keep(ctx, primary, secondary, accent, target_figs)
			"split_compound_bunker":
				_build_split_compound_bunker(ctx, primary, secondary, accent, target_figs)
			"elevated_rampart_battery":
				_build_elevated_rampart_battery(ctx, primary, secondary, accent, target_figs)
			"tall_scaffolding_keep":
				_build_tall_scaffolding_keep(ctx, primary, secondary, accent, target_figs)
			"twin_high_towers_lintel":
				_build_twin_high_towers_lintel(ctx, primary, secondary, accent, target_figs)
			"stepped_five_story_citadel":
				_build_stepped_five_story_citadel(ctx, primary, secondary, accent, target_figs)
			"highrise_cantilever_rampart":
				_build_highrise_cantilever_rampart(ctx, primary, secondary, accent, target_figs)
			_:
				_build_double_deck_concept_ribat(ctx, primary, secondary, accent, target_figs)

	# Ground the fortress perimeter with purely visual desert agave tufts & clay pots
	_spawn_perimeter_agave(ctx)

	return {
		"blocks": blocks,
		"fighters": fighters,
		"blueprint_id": bp,
	}

# ─────────────────────────────────────────────────────────────────────────────
# Low-level helpers (all mirror-aware via _mx so mirrored variants stay 100% flush)
# ─────────────────────────────────────────────────────────────────────────────

static func _mx(ctx: Dictionary, x: float) -> float:
	return x * float(ctx["mirror"]) * float(ctx["wscale"])

static func _slab_model(wall_mat: String) -> String:
	return "slab_stone" if (wall_mat == "stone" or wall_mat == "concrete" or wall_mat == "bunker") else "slab_mudbrick"

static func _spawn_block(ctx: Dictionary, mat_id: String, sz: Vector3, pos: Vector3, is_pillar: bool = false, custom_model: String = "", rot_y_deg: float = 0.0) -> FortressBlock:
	var b := FortressBlock.new()
	var mpos := Vector3(_mx(ctx, pos.x), pos.y, pos.z)
	var mrot := rot_y_deg if float(ctx["mirror"]) > 0.0 else -rot_y_deg
	b.setup(mat_id, sz, mpos, is_pillar, custom_model, mrot)
	b.block_destroyed.connect(ctx["on_block_destroyed"])
	b.block_damaged.connect(ctx["on_block_damaged"])
	ctx["parent"].add_child(b)
	ctx["blocks"].append(b)
	return b

static func _build_shuffled_roster(rng: RandomNumberGenerator) -> Array[String]:
	var roster: Array[String] = EnemyFighter.REGULAR_MODELS.duplicate()
	for i in range(roster.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := roster[i]
		roster[i] = roster[j]
		roster[j] = tmp
	return roster

static func _spawn_fighter(ctx: Dictionary, floor_pos: Vector3, boss: bool = false, force_color: String = "") -> EnemyFighter:
	var f := EnemyFighter.new()
	var idx: int = int(ctx["turban_idx"])
	var color_hex: String = "#B62A24" if boss else (force_color if force_color != "" else TURBAN_COLORS[idx % TURBAN_COLORS.size()])
	ctx["turban_idx"] = idx + 1

	var model_id := ""
	if boss:
		var lv_num: int = int(ctx.get("level", 10))
		var boss_idx := posmod(maxi(0, int(lv_num / 10) - 1), EnemyFighter.BOSS_MODELS.size())
		model_id = EnemyFighter.BOSS_MODELS[boss_idx]
	else:
		var roster: Array = ctx.get("fighter_roster", EnemyFighter.REGULAR_MODELS)
		var cur: int = int(ctx.get("fighter_cursor", 0))
		model_id = str(roster[cur % roster.size()])
		ctx["fighter_cursor"] = cur + 1

	var mpos := Vector3(_mx(ctx, floor_pos.x), floor_pos.y, floor_pos.z)
	f.setup(mpos, color_hex, boss, model_id)
	f.fighter_eliminated.connect(ctx["on_fighter_eliminated"])
	ctx["parent"].add_child(f)
	ctx["fighters"].append(f)
	return f

static func _spawn_banner(ctx: Dictionary, pos: Vector3, support_block: FortressBlock = null) -> HangingBanner:
	var hb := HangingBanner.new()
	hb.setup(Vector3(_mx(ctx, pos.x), pos.y, pos.z), support_block)
	ctx["parent"].add_child(hb)
	return hb

static func _spawn_sandbag(ctx: Dictionary, x: float, floor_y: float, z: float, width: float = 1.55) -> FortressBlock:
	return _spawn_block(ctx, "sandbag", Vector3(width, 0.56, 0.62), Vector3(x, floor_y + 0.28, z), false, "sandbag_wall")

static func _spawn_crate(ctx: Dictionary, x: float, floor_y: float, z: float, sz: float = 0.76) -> FortressBlock:
	return _spawn_block(ctx, "crate", Vector3(sz, sz, sz), Vector3(x, floor_y + sz * 0.5, z), false, "supply_crate")

static func _spawn_barrel(ctx: Dictionary, x: float, floor_y: float, z: float) -> FortressBlock:
	return _spawn_block(ctx, "barrel", Vector3(0.68, 0.96, 0.68), Vector3(x, floor_y + 0.48, z), false, "wood_barrel")

static func _spawn_ladder(ctx: Dictionary, x: float, floor_y: float, z: float, h: float = 2.45) -> FortressBlock:
	var b := _spawn_block(ctx, "wood", Vector3(0.76, h, 0.28), Vector3(x, floor_y + h * 0.5, z), false, "wooden_ladder")
	b.add_to_group("ribat_ladders")
	b.set_meta("ladder_bottom_y", floor_y)
	b.set_meta("ladder_top_y", floor_y + h)
	b.set_meta("in_use", false)
	return b

static func _spawn_railing(ctx: Dictionary, x: float, floor_y: float, z: float, width: float = 1.85) -> FortressBlock:
	return _spawn_block(ctx, "wood", Vector3(width, 0.72, 0.22), Vector3(x, floor_y + 0.36, z), false, "timber_railing")

static func _spawn_merlon(ctx: Dictionary, wall_mat: String, x: float, floor_y: float, z: float, width: float = 1.55) -> FortressBlock:
	return _spawn_block(ctx, wall_mat, Vector3(width, 1.00, 0.56), Vector3(x, floor_y + 0.50, z), false, "mudbrick_merlon")

static func _spawn_kneebrace(ctx: Dictionary, x: float, floor_y: float, z: float, h: float = 2.25, flip: bool = false) -> FortressBlock:
	return _spawn_block(ctx, "wood", Vector3(1.25, h, 2.05), Vector3(x, floor_y + h * 0.5, z), true, "timber_kneebrace", 180.0 if flip else 0.0)

static func _spawn_perimeter_agave(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var positions := [
		Vector3(-5.2, 0.0, 2.2),
		Vector3(-3.8, 0.0, 3.0),
		Vector3(4.9, 0.0, 2.4),
		Vector3(3.4, 0.0, 3.1),
		Vector3(-5.6, 0.0, -1.2),
		Vector3(5.5, 0.0, -1.0),
	]
	var parent: Node3D = ctx["parent"]
	var count := rng.randi_range(4, positions.size())
	for i in range(count):
		var p: Vector3 = positions[i]
		var inst := AssetLoader.instantiate_model(["desert_agave"], rng.randf_range(0.75, 1.15))
		if inst != null:
			inst.position = Vector3(p.x + rng.randf_range(-0.35, 0.35), 0.0, p.z + rng.randf_range(-0.25, 0.25))
			inst.rotation_degrees.y = rng.randf_range(0.0, 360.0)
			AssetLoader.apply_stylized_toon_to_node(inst, 0.020)
			parent.add_child(inst)

static func _clear_prop_clipping_for_spot(ctx: Dictionary, floor_pos: Vector3) -> void:
	var fx := _mx(ctx, floor_pos.x)
	var fy := floor_pos.y
	var fz := floor_pos.z
	var blocks_arr: Array = ctx["blocks"]
	var to_remove: Array[FortressBlock] = []
	for blk in blocks_arr:
		if not is_instance_valid(blk):
			continue
		var is_prop: bool = blk.material_id in ["crate", "barrel", "sandbag"] or blk.model_alias in ["supply_crate", "wood_barrel", "sandbag_wall"]
		if not is_prop:
			continue
		var blk_bot_y: float = blk.position.y - blk.block_size.y * 0.5
		if absf(blk_bot_y - fy) > 0.65:
			continue
		var dx: float = blk.position.x - fx
		var dz: float = blk.position.z - fz
		var min_x: float = blk.block_size.x * 0.5 + 0.52
		var min_z: float = blk.block_size.z * 0.5 + 0.52
		if blk.material_id == "sandbag" or blk.model_alias == "sandbag_wall":
			# Keep sandbags cleanly in front (waist-high), never intersecting the fighter
			if absf(dx) < min_x and absf(dz) < 0.68:
				var target_z := fz + 0.96
				# Don't shove the sandbag into a railing or parapet sitting behind it.
				var blocked := false
				for other in blocks_arr:
					if other == blk or not is_instance_valid(other):
						continue
					if other.model_alias != "timber_railing" and other.model_alias != "mudbrick_merlon":
						continue
					if absf(other.position.y - blk.position.y) > (other.block_size.y + blk.block_size.y) * 0.5:
						continue
					if absf(other.position.x - blk.position.x) >= (other.block_size.x + blk.block_size.x) * 0.5:
						continue
					var gap: float = absf(other.position.z - target_z)
					if gap < (other.block_size.z + blk.block_size.z) * 0.5 + 0.02:
						blocked = true
						break
				if not blocked:
					blk.position.z = target_z
					blk._initial_pos = blk.position
		else:
			# Crates/barrels must never intersect or directly bury a fighter from the camera's view
			var overlapping: bool = (absf(dx) < min_x and absf(dz) < min_z)
			var blocking_front: bool = (absf(dx) < (blk.block_size.x * 0.5 + 0.35) and dz >= -0.15 and dz <= 1.25)
			if overlapping or blocking_front:
				to_remove.append(blk)
	# Removing a lower prop would leave anything stacked on it unsupported, so drop those too.
	var grew := true
	while grew:
		grew = false
		for blk in blocks_arr:
			if not is_instance_valid(blk) or blk in to_remove:
				continue
			var is_prop2: bool = blk.material_id in ["crate", "barrel", "sandbag"] or blk.model_alias in ["supply_crate", "wood_barrel", "sandbag_wall"]
			if not is_prop2:
				continue
			var bot: float = blk.position.y - blk.block_size.y * 0.5
			for gone in to_remove:
				var gone_top: float = gone.position.y + gone.block_size.y * 0.5
				if absf(bot - gone_top) > 0.12:
					continue
				if absf(blk.position.x - gone.position.x) < (blk.block_size.x + gone.block_size.x) * 0.5 and absf(blk.position.z - gone.position.z) < (blk.block_size.z + gone.block_size.z) * 0.5:
					to_remove.append(blk)
					grew = true
					break
	for rblk in to_remove:
		blocks_arr.erase(rblk)
		rblk.queue_free()

static func _place_fighters(ctx: Dictionary, spots: Array[Vector3], count: int, boss_spot: Vector3 = Vector3.INF) -> void:
	var remaining := count
	if boss_spot != Vector3.INF:
		_clear_prop_clipping_for_spot(ctx, boss_spot)
		_spawn_fighter(ctx, boss_spot, true, "#B62A24")
		remaining = maxi(1, remaining - 1)
	var limit: int = mini(remaining, spots.size())
	for i in range(limit):
		_clear_prop_clipping_for_spot(ctx, spots[i])
		_spawn_fighter(ctx, spots[i], false)

# ─────────────────────────────────────────────────────────────────────────────
# 1. LEVEL 1: Single-Deck Gatehouse (approachable, crisp, 1-shot-collapsible weak points)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_single_deck_gatehouse(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	# Two stout mudbrick gate piers + diagonal timber knee-braces supporting an overhanging deck
	_spawn_block(ctx, wall_mat, Vector3(1.55, 2.35, 1.75), Vector3(-1.85, 1.175, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(1.55, 2.35, 1.75), Vector3(1.85, 1.175, 0.0), true)
	_spawn_kneebrace(ctx, -3.1, 0.0, 0.0, 2.35, false)
	_spawn_kneebrace(ctx, 3.1, 0.0, 0.0, 2.35, true)

	# Continuous timber-and-adobe upper deck (y = 2.35 -> 2.75)
	var deck := _spawn_block(ctx, accent_mat, Vector3(7.4, 0.40, 2.2), Vector3(0.0, 2.55, 0.0), false, slab)
	var deck_y := 2.75

	# Battlement parapet merlons + center cover wall + skull banner (gives fighters real missile cover!)
	_spawn_merlon(ctx, wall_mat, -2.45, deck_y, 0.80, 1.65)
	_spawn_merlon(ctx, wall_mat, 0.0, deck_y, 0.82, 1.85)
	_spawn_merlon(ctx, wall_mat, 2.45, deck_y, 0.80, 1.65)
	_spawn_banner(ctx, Vector3(-1.85, 1.75, 1.02), deck)

	# Wooden ladder reaching the deck + cleanly placed ground sandbags & side props (no clipping!)
	_spawn_ladder(ctx, -0.75, 0.0, 1.18, deck_y)
	_spawn_sandbag(ctx, 0.20, 0.0, 1.48, 1.50)
	_spawn_sandbag(ctx, -2.95, 0.0, 1.45, 1.30)
	_spawn_crate(ctx, 3.25, 0.0, 1.10, 0.72)
	_spawn_barrel(ctx, -3.25, 0.0, 0.95)

	# 4-5 fighters cleanly grounded on the deck behind parapets & under the arch behind waist-high sandbags
	spots.append(Vector3(-1.85, deck_y, -0.05))
	spots.append(Vector3(0.0, deck_y, -0.10))
	spots.append(Vector3(1.85, deck_y, -0.05))
	spots.append(Vector3(0.20, 0.0, 0.42))
	spots.append(Vector3(-2.85, 0.0, 0.52))
	_place_fighters(ctx, spots, clampi(fig_count, 3, 5))

# ─────────────────────────────────────────────────────────────────────────────
# 2. LEVEL 2: L-Shaped Corner Watchtower (asymmetric tall left tower + low right timber deck)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_l_corner_watchtower(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	# Left 2-story watchtower (x = -2.2)
	_spawn_block(ctx, wall_mat, Vector3(2.5, 2.4, 2.3), Vector3(-2.2, 1.2, 0.0), true)
	var l1_slab := _spawn_block(ctx, accent_mat, Vector3(2.9, 0.36, 2.5), Vector3(-2.2, 2.58, 0.0), false, slab)
	_spawn_block(ctx, "wood", Vector3(2.0, 2.2, 2.0), Vector3(-2.2, 3.86, 0.0), true, "scaffold_xbrace")
	var l2_slab := _spawn_block(ctx, wall_mat, Vector3(3.0, 0.38, 2.6), Vector3(-2.2, 5.15, 0.0), false, slab)
	_spawn_merlon(ctx, wall_mat, -2.2, 5.34, 0.95, 2.4)
	_spawn_banner(ctx, Vector3(-2.2, 4.45, 1.35), l2_slab)
	spots.append(Vector3(-2.2, 5.34, -0.15))

	# Low right timber deck (x = +1.7) supported by knee-braces + brick end pier
	_spawn_kneebrace(ctx, 0.25, 0.0, 0.0, 2.4, false)
	_spawn_block(ctx, wall_mat, Vector3(1.5, 2.4, 2.0), Vector3(3.05, 1.2, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(4.4, 0.36, 2.3), Vector3(1.65, 2.58, 0.0), false, slab)
	_spawn_merlon(ctx, wall_mat, 1.35, 2.76, 0.84, 2.05)
	_spawn_sandbag(ctx, 2.90, 2.76, 0.82, 1.35)
	spots.append(Vector3(1.30, 2.76, -0.05))
	spots.append(Vector3(2.85, 2.76, -0.10))

	# Connecting wooden ladder reaching deck + clean archway fighter with side supply props
	_spawn_ladder(ctx, -0.55, 0.0, 1.22, 2.76)
	_spawn_crate(ctx, 4.15, 0.0, 0.85, 0.74)
	_spawn_crate(ctx, -3.75, 0.0, 1.05, 0.72)
	_spawn_barrel(ctx, 0.55, 0.0, 0.30)
	_spawn_sandbag(ctx, 1.65, 0.0, 1.48, 1.50)
	_spawn_sandbag(ctx, -2.2, 0.0, 1.55, 1.55)
	spots.append(Vector3(1.65, 0.0, 0.42))
	spots.append(Vector3(-0.35, 2.76, 0.0))
	_place_fighters(ctx, spots, clampi(fig_count, 4, 5))

# ─────────────────────────────────────────────────────────────────────────────
# 3. LEVEL 3: Twin Mini-Pillars & Suspended Timber Bridge
# ─────────────────────────────────────────────────────────────────────────────
static func _build_twin_pillars_timber_bridge(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	for side in [-1.0, 1.0]:
		var px: float = side * 3.05
		_spawn_block(ctx, wall_mat, Vector3(2.1, 1.4, 2.1), Vector3(px, 0.7, 0.0), true, "pedestal_heavy")
		_spawn_block(ctx, "wood", Vector3(1.65, 2.1, 1.65), Vector3(px, 2.45, 0.0), true, "scaffold_xbrace")
		_spawn_block(ctx, wall_mat, Vector3(2.35, 0.36, 2.35), Vector3(px, 3.68, 0.0), false, slab)
		_spawn_merlon(ctx, wall_mat, px, 3.86, 0.85, 1.9)
		spots.append(Vector3(px, 3.86, -0.1))

	# Suspended timber bridge spanning the gap between the twin piers
	var bridge := _spawn_block(ctx, "wood", Vector3(5.2, 0.48, 1.85), Vector3(0.0, 4.10, 0.0), false, "beam_wood")
	_spawn_railing(ctx, 0.0, 4.34, 0.76, 3.2)
	_spawn_banner(ctx, Vector3(0.0, 3.65, 1.05), bridge)
	spots.append(Vector3(-0.9, 4.34, -0.05))
	spots.append(Vector3(0.9, 4.34, -0.05))

	# Ground courtyard barricade & explosive barrel right under the bridge
	_spawn_sandbag(ctx, 0.0, 0.0, 1.35, 1.75)
	_spawn_barrel(ctx, 0.0, 0.0, 0.15)
	_spawn_crate(ctx, -1.25, 0.0, 0.45, 0.74)
	_spawn_ladder(ctx, -1.85, 0.0, 1.15, 3.7)
	spots.append(Vector3(0.0, 0.0, 0.65))
	_place_fighters(ctx, spots, clampi(fig_count, 4, 5))

# ─────────────────────────────────────────────────────────────────────────────
# 4. LEVEL 4: Staggered Split-Level Outpost (low left bunker + high right keep)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_staggered_split_outpost(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	# Low left adobe & sandbag bunker (x = -2.6)
	_spawn_block(ctx, accent_mat, Vector3(1.1, 1.95, 1.9), Vector3(-3.65, 0.975, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(1.1, 1.95, 1.9), Vector3(-1.35, 0.975, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(3.8, 0.36, 2.2), Vector3(-2.5, 2.13, 0.0), false, slab)
	_spawn_sandbag(ctx, -2.5, 2.31, 0.76, 1.85)
	_spawn_sandbag(ctx, -2.5, 0.0, 1.25, 1.65)
	spots.append(Vector3(-2.5, 2.31, -0.1))
	spots.append(Vector3(-2.5, 0.0, 0.35))

	# High right crenellated keep (x = +2.1)
	_spawn_block(ctx, wall_mat, Vector3(1.25, 2.35, 2.1), Vector3(0.85, 1.175, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(1.25, 2.35, 2.1), Vector3(3.35, 1.175, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(4.1, 0.38, 2.35), Vector3(2.1, 2.54, 0.0), false, slab)
	_spawn_kneebrace(ctx, 0.80, 2.73, 0.0, 2.25, false)
	_spawn_kneebrace(ctx, 3.40, 2.73, 0.0, 2.25, true)
	var keep_roof := _spawn_block(ctx, wall_mat, Vector3(4.3, 0.40, 2.45), Vector3(2.1, 5.18, 0.0), false, slab)
	_spawn_merlon(ctx, wall_mat, 1.2, 5.38, 0.88, 1.55)
	_spawn_merlon(ctx, wall_mat, 3.0, 5.38, 0.88, 1.55)
	_spawn_banner(ctx, Vector3(2.1, 4.65, 1.32), keep_roof)
	spots.append(Vector3(1.3, 5.38, -0.1))
	spots.append(Vector3(2.9, 5.38, -0.1))
	spots.append(Vector3(2.1, 2.73, 0.1))

	_spawn_ladder(ctx, -0.25, 0.0, 1.18, 2.55)
	_spawn_ladder(ctx, 0.55, 2.73, 1.15, 2.45)
	_spawn_barrel(ctx, 2.1, 0.0, 0.2)
	_spawn_crate(ctx, -0.1, 0.0, -0.3, 0.78)
	_place_fighters(ctx, spots, clampi(fig_count, 4, 5))

# ─────────────────────────────────────────────────────────────────────────────
# 5. LEVEL 5: Cantilevered Overhang Fort (central brick core + twin knee-braced wings)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_cantilevered_overhang_fort(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	# Central mudbrick core (x = 0)
	_spawn_block(ctx, wall_mat, Vector3(2.9, 2.45, 2.3), Vector3(0.0, 1.225, 0.0), true)
	# Twin diagonal knee-braced timber wings on left & right
	_spawn_kneebrace(ctx, -2.55, 0.0, 0.0, 2.45, false)
	_spawn_kneebrace(ctx, 2.55, 0.0, 0.0, 2.45, true)
	_spawn_block(ctx, accent_mat, Vector3(7.6, 0.38, 2.4), Vector3(0.0, 2.64, 0.0), false, slab)
	_spawn_railing(ctx, -2.65, 2.83, 0.96, 1.8)
	_spawn_railing(ctx, 2.65, 2.83, 0.96, 1.8)
	spots.append(Vector3(-2.65, 2.83, -0.05))
	spots.append(Vector3(2.65, 2.83, -0.05))

	# Upper central turret perched on the main deck
	_spawn_block(ctx, "wood", Vector3(2.2, 2.2, 2.0), Vector3(0.0, 3.93, 0.0), true, "scaffold_xbrace")
	var top_slab := _spawn_block(ctx, wall_mat, Vector3(3.3, 0.40, 2.4), Vector3(0.0, 5.23, 0.0), false, slab)
	_spawn_merlon(ctx, wall_mat, -0.85, 5.43, 0.88, 1.35)
	_spawn_merlon(ctx, wall_mat, 0.85, 5.43, 0.88, 1.35)
	_spawn_banner(ctx, Vector3(0.0, 4.55, 1.30), top_slab)
	spots.append(Vector3(-0.7, 5.43, -0.1))
	spots.append(Vector3(0.7, 5.43, -0.1))

	# Ground supply barrels & sandbags under the wings
	_spawn_barrel(ctx, -2.2, 0.0, 0.55)
	_spawn_crate(ctx, 2.15, 0.0, 0.55, 0.78)
	_spawn_sandbag(ctx, 0.0, 0.0, 1.55, 1.75)
	_spawn_ladder(ctx, -1.25, 0.0, 1.24, 2.65)
	spots.append(Vector3(0.0, 0.0, 0.95))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

# ─────────────────────────────────────────────────────────────────────────────
# 6. LEVEL 6: Courtyard Arch & Twin Parapets
# ─────────────────────────────────────────────────────────────────────────────
static func _build_courtyard_arch_twin_parapets(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	for side in [-1.0, 1.0]:
		var tx: float = side * 3.15
		_spawn_block(ctx, wall_mat, Vector3(2.25, 2.55, 2.3), Vector3(tx, 1.275, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(2.55, 0.36, 2.45), Vector3(tx, 2.73, 0.0), false, slab)
		_spawn_block(ctx, wall_mat, Vector3(1.85, 2.15, 1.95), Vector3(tx, 3.985, 0.0), true)
		var cap := _spawn_block(ctx, wall_mat, Vector3(2.5, 0.38, 2.4), Vector3(tx, 5.25, 0.0), false, slab)
		_spawn_merlon(ctx, wall_mat, tx, 5.44, 0.88, 2.1)
		_spawn_banner(ctx, Vector3(tx, 2.25, 1.28), cap)
		spots.append(Vector3(tx, 5.44, -0.1))

	# Wide central archway lintel + parapet walkway
	_spawn_block(ctx, wall_mat, Vector3(4.6, 0.82, 2.1), Vector3(0.0, 3.32, 0.0), false, "heavy_beam")
	_spawn_railing(ctx, 0.0, 3.73, 0.86, 3.2)
	_spawn_sandbag(ctx, 0.0, 3.73, 0.45, 1.55)
	spots.append(Vector3(-1.05, 3.73, -0.15))
	spots.append(Vector3(1.05, 3.73, -0.15))

	# Ground courtyard crates, barrels & ladders
	_spawn_barrel(ctx, -0.85, 0.0, 0.15)
	_spawn_crate(ctx, 0.85, 0.0, 0.25, 0.78)
	_spawn_sandbag(ctx, 0.0, 0.0, 1.45, 1.85)
	_spawn_ladder(ctx, -1.75, 0.0, 1.2, 2.7)
	spots.append(Vector3(0.0, 0.0, 0.65))
	spots.append(Vector3(0.0, 3.73, -0.35))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

# ─────────────────────────────────────────────────────────────────────────────
# 7. LEVEL 7: Stepped Mudbrick Ziggurat (3-tier asymmetric stepped compound)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_stepped_mudbrick_ziggurat(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	# Tier 1: 3 wide ground piers (x = -3.4, 0.0, +3.4)
	for gx in [-3.4, 0.0, 3.4]:
		_spawn_block(ctx, "wood" if gx == 0.0 else wall_mat, Vector3(1.65, 2.25, 2.15), Vector3(gx, 1.125, 0.0), true, "scaffold_xbrace" if gx == 0.0 else "")
	_spawn_block(ctx, accent_mat, Vector3(9.0, 0.38, 2.45), Vector3(0.0, 2.44, 0.0), false, slab)
	_spawn_railing(ctx, -3.55, 2.63, 0.96, 1.65)
	_spawn_sandbag(ctx, 3.55, 2.63, 0.75, 1.55)
	spots.append(Vector3(-3.5, 2.63, -0.1))
	spots.append(Vector3(3.5, 2.63, -0.1))

	# Tier 2: middle 2-pier level (x = -1.7, +1.7)
	_spawn_block(ctx, wall_mat, Vector3(1.55, 2.15, 2.0), Vector3(-1.7, 3.705, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(1.55, 2.15, 2.0), Vector3(1.7, 3.705, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(5.6, 0.38, 2.3), Vector3(0.0, 4.97, 0.0), false, slab)
	_spawn_railing(ctx, 0.0, 5.16, 0.90, 2.2)
	spots.append(Vector3(-1.75, 5.16, -0.1))
	spots.append(Vector3(1.75, 5.16, -0.1))

	# Tier 3: crowning apex keep
	_spawn_block(ctx, "wood", Vector3(1.85, 1.95, 1.85), Vector3(0.0, 6.135, 0.0), true, "scaffold_xbrace")
	var apex := _spawn_block(ctx, wall_mat, Vector3(2.8, 0.42, 2.2), Vector3(0.0, 7.32, 0.0), false, slab)
	_spawn_merlon(ctx, wall_mat, 0.0, 7.53, 0.82, 2.2)
	_spawn_banner(ctx, Vector3(0.0, 6.75, 1.22), apex)
	spots.append(Vector3(0.0, 7.53, -0.1))

	# Ladders & ground props
	_spawn_ladder(ctx, -1.7, 0.0, 1.22, 2.45)
	_spawn_ladder(ctx, 1.15, 2.63, 1.15, 2.35)
	_spawn_barrel(ctx, 1.6, 0.0, 0.25)
	_spawn_crate(ctx, -1.6, 0.0, 0.25, 0.78)
	spots.append(Vector3(0.0, 2.63, 0.05))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

# ─────────────────────────────────────────────────────────────────────────────
# 8. LEVEL 8: Sniper Perch & Supply Depot (tall narrow tower + crate/sandbag shed)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_sniper_perch_supply_depot(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	# Tall narrow timber-braced sniper tower on the right (x = +2.6)
	_spawn_block(ctx, wall_mat, Vector3(2.35, 1.45, 2.35), Vector3(2.6, 0.725, 0.0), true, "pedestal_heavy")
	var ty := 1.45
	var top_slab: FortressBlock = null
	for bay in range(3):
		_spawn_block(ctx, "wood", Vector3(1.85, 1.85, 1.85), Vector3(2.6, ty + 0.925, 0.0), true, "scaffold_xbrace")
		ty += 1.85
		top_slab = _spawn_block(ctx, wall_mat, Vector3(2.45, 0.36, 2.45), Vector3(2.6, ty + 0.18, 0.0), false, slab)
		ty += 0.36
		if bay == 1 or bay == 2:
			spots.append(Vector3(2.6, ty, -0.05))
	_spawn_merlon(ctx, wall_mat, 2.6, ty, 0.92, 2.0)
	_spawn_banner(ctx, Vector3(2.6, ty - 0.65, 1.32), top_slab)

	# Low wide supply depot shed on the left (x = -2.1)
	_spawn_block(ctx, accent_mat, Vector3(1.2, 2.25, 2.1), Vector3(-3.85, 1.125, 0.0), true)
	_spawn_kneebrace(ctx, -0.45, 0.0, 0.0, 2.25, true)
	_spawn_block(ctx, "wood", Vector3(5.2, 0.38, 2.4), Vector3(-2.1, 2.44, 0.0), false, "beam_wood")
	_spawn_railing(ctx, -2.1, 2.63, 0.95, 3.6)
	_spawn_sandbag(ctx, -3.1, 2.63, 0.55, 1.45)
	spots.append(Vector3(-3.0, 2.63, -0.15))
	spots.append(Vector3(-1.2, 2.63, -0.05))

	# Rich supply depot interior: stacked crates + explosive barrels + sandbag wall
	_spawn_crate(ctx, -2.6, 0.0, 0.1, 0.82)
	_spawn_crate(ctx, -1.7, 0.0, 0.1, 0.82)
	_spawn_crate(ctx, -2.15, 0.82, 0.1, 0.72)
	_spawn_barrel(ctx, -0.8, 0.0, 0.35)
	_spawn_barrel(ctx, 1.0, 0.0, 0.45)
	_spawn_sandbag(ctx, -2.1, 0.0, 1.45, 1.85)
	_spawn_ladder(ctx, 0.75, 0.0, 1.18, 2.55)
	spots.append(Vector3(-2.1, 0.0, 0.82))
	spots.append(Vector3(0.45, 0.0, 0.45))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

# ─────────────────────────────────────────────────────────────────────────────
# 9. LEVEL 9: Double-Deck Timber-and-Brick Ribat (DIRECTLY INSPIRED BY CONCEPT ART!)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_double_deck_concept_ribat(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []

	# Ground Story (y = 0 -> 2.45): Left timber overhang + central mudbrick bastion + right open arch bay
	_spawn_kneebrace(ctx, -4.15, 0.0, 0.0, 2.45, false)
	_spawn_block(ctx, wall_mat, Vector3(2.35, 2.45, 2.35), Vector3(-1.35, 1.225, 0.0), true)
	_spawn_kneebrace(ctx, 1.55, 0.0, 0.0, 2.45, false)
	_spawn_block(ctx, wall_mat, Vector3(2.1, 2.45, 2.35), Vector3(3.85, 1.225, 0.0), true)

	# Full-width First Floor Timber Deck (y = 2.45 -> 2.85)
	var deck1_l := _spawn_block(ctx, "wood", Vector3(5.2, 0.40, 2.55), Vector3(-2.2, 2.65, 0.0), false, "beam_wood")
	var deck1_r := _spawn_block(ctx, "wood", Vector3(5.2, 0.40, 2.55), Vector3(2.75, 2.65, 0.0), false, "beam_wood")
	var y1 := 2.85

	# Second Story (y = 2.85 -> 5.30): Left mudbrick turret + middle timber walkway + right adobe wall + mini watch-box
	_spawn_block(ctx, wall_mat, Vector3(2.45, 2.45, 2.25), Vector3(-3.35, y1 + 1.225, 0.0), true)
	_spawn_kneebrace(ctx, -1.35, y1, 0.0, 2.45, true)
	_spawn_kneebrace(ctx, 1.25, y1, 0.0, 2.45, false)
	_spawn_block(ctx, accent_mat, Vector3(2.5, 2.45, 2.25), Vector3(3.35, y1 + 1.225, 0.0), true)

	# Upper Roof Slabs (y = 5.30 -> 5.70)
	var roof_l := _spawn_block(ctx, wall_mat, Vector3(3.5, 0.40, 2.45), Vector3(-2.8, y1 + 2.65, 0.0), false, slab)
	var roof_m := _spawn_block(ctx, "wood", Vector3(3.4, 0.36, 2.3), Vector3(0.15, y1 + 2.63, 0.0), false, "beam_wood")
	var roof_r := _spawn_block(ctx, accent_mat, Vector3(3.2, 0.40, 2.45), Vector3(3.3, y1 + 2.65, 0.0), false, slab)
	var y2 := y1 + 2.85

	# Crenellated mudbrick merlons & wooden railings matching concept art silhouette
	_spawn_merlon(ctx, wall_mat, -3.55, y2, 0.90, 1.75)
	_spawn_railing(ctx, 0.15, y2, 0.92, 2.8)
	_spawn_merlon(ctx, accent_mat, 3.35, y2, 0.90, 1.9)

	# Iconic Crimson Skull Banners hanging across both levels (matching concept art!)
	_spawn_banner(ctx, Vector3(-3.35, y1 + 1.35, 1.25), roof_l)
	_spawn_banner(ctx, Vector3(2.85, y1 + 1.35, 1.25), roof_r)
	_spawn_banner(ctx, Vector3(4.15, 1.55, 1.28), deck1_r)

	# Twin Wooden Ladders connecting ground -> deck1 -> roof (matching concept art!)
	_spawn_ladder(ctx, -2.55, 0.0, 1.32, 2.75)
	_spawn_ladder(ctx, -1.25, y1, 1.25, 2.75)

	# Stacked Sandbag Barricades (upper right + ground right, just like concept art!)
	_spawn_sandbag(ctx, 1.75, y1, 0.88, 1.65)
	_spawn_sandbag(ctx, 2.65, 0.0, 1.35, 1.75)

	# Wooden Crates & Barrels on both decks & courtyard
	_spawn_barrel(ctx, -3.45, y1, 0.55)
	_spawn_crate(ctx, -0.35, y1, 0.45, 0.72)
	_spawn_crate(ctx, -1.35, 0.0, 1.48, 0.74)
	_spawn_barrel(ctx, 0.25, 0.0, 0.35)

	# 6 fighters across all 3 elevations (Emerald, Purple, Orange, Crimson!)
	spots.append(Vector3(-3.2, y2, -0.1))   # Top-left grunt
	spots.append(Vector3(0.25, y2, -0.05))  # Top-mid heavy (purple)
	spots.append(Vector3(-2.15, y1, 0.05))  # Mid-left sniper (orange)
	spots.append(Vector3(1.85, y1, -0.05))  # Mid-right commander (crimson) behind sandbags
	spots.append(Vector3(-3.55, 0.0, 0.65)) # Ground-left grunt
	spots.append(Vector3(2.65, 0.0, 0.55))  # Ground-right heavy behind sandbags
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

# ─────────────────────────────────────────────────────────────────────────────
# 10. BOSS CITADEL (Levels 10, 20, 30... — unique seeded variations per Boss!)
# ─────────────────────────────────────────────────────────────────────────────
static func _build_boss_citadel(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var rng: RandomNumberGenerator = ctx["rng"]
	var spots: Array[Vector3] = []
	var tower_bays := 2 + (int(ctx["level"]) / 30) % 2 # 2 or 3 bays high (cleanly visible in camera!)

	# Twin armored flank towers + central fortified gatehouse
	var top_y := 0.0
	for side in [-1.0, 1.0]:
		var tx: float = side * 3.65
		_spawn_block(ctx, accent_mat, Vector3(2.4, 1.5, 2.4), Vector3(tx, 0.75, 0.0), true, "pedestal_heavy")
		var y := 1.5
		for b in range(tower_bays):
			var mat := "wood" if b % 2 == 0 else wall_mat
			var mdl := "scaffold_xbrace" if mat == "wood" else ""
			_spawn_block(ctx, mat, Vector3(1.95, 1.95, 1.95), Vector3(tx, y + 0.975, 0.0), true, mdl)
			y += 1.95
			_spawn_block(ctx, accent_mat, Vector3(2.5, 0.36, 2.5), Vector3(tx, y + 0.18, 0.0), false, slab)
			y += 0.36
			spots.append(Vector3(tx, y, -0.05))
		_spawn_merlon(ctx, accent_mat, tx, y, 0.92, 2.1)
		top_y = y

	# Central double-deck stronghold bridge + Boss Throne
	_spawn_block(ctx, wall_mat, Vector3(1.5, 2.4, 2.2), Vector3(-1.3, 1.2, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(1.5, 2.4, 2.2), Vector3(1.3, 1.2, 0.0), true)
	var mid_deck := _spawn_block(ctx, accent_mat, Vector3(4.8, 0.40, 2.4), Vector3(0.0, 2.60, 0.0), false, slab)
	_spawn_sandbag(ctx, 0.0, 2.80, 0.85, 1.85)
	spots.append(Vector3(-1.1, 2.80, -0.1))
	spots.append(Vector3(1.1, 2.80, -0.1))

	# Upper Boss Lintel & Throne spanning the twin flank towers
	var lintel_y := top_y + 0.48
	var boss_lintel := _spawn_block(ctx, accent_mat, Vector3(9.2, 0.96, 2.2), Vector3(0.0, lintel_y, 0.0), false, "heavy_beam")
	var roof_y := lintel_y + 0.48
	_spawn_block(ctx, accent_mat, Vector3(2.4, 0.72, 2.1), Vector3(0.0, roof_y + 0.36, 0.0), false, "pedestal_heavy")
	var boss_spot := Vector3(0.0, roof_y + 0.72, 0.0)
	_spawn_railing(ctx, -2.1, roof_y, 0.86, 1.8)
	_spawn_railing(ctx, 2.1, roof_y, 0.86, 1.8)

	# Crimson Skull Banners & ladders & courtyard barrels
	_spawn_banner(ctx, Vector3(0.0, lintel_y - 0.15, 1.22), boss_lintel)
	_spawn_banner(ctx, Vector3(-3.65, 2.35, 1.32), mid_deck)
	_spawn_banner(ctx, Vector3(3.65, 2.35, 1.32), mid_deck)
	_spawn_ladder(ctx, -2.2, 0.0, 1.22, 2.65)
	_spawn_ladder(ctx, 2.2, 0.0, 1.22, 2.65)
	_spawn_barrel(ctx, 0.0, 0.0, 0.25)
	_spawn_crate(ctx, rng.randf_range(-0.6, 0.6), 0.0, 1.25, 0.78)
	_spawn_sandbag(ctx, -1.65, 0.0, 1.45, 1.45)
	_spawn_sandbag(ctx, 1.65, 0.0, 1.45, 1.45)
	spots.append(Vector3(0.0, 0.0, 0.85))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 7), boss_spot)

# ─────────────────────────────────────────────────────────────────────────────
# 11-16: ADDITIONAL BLUEPRINT FAMILIES FOR LEVELS 11..300
# ─────────────────────────────────────────────────────────────────────────────

static func _build_tri_tower_wall(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	for tx in [-3.8, 0.0, 3.8]:
		var h_bays := 2 if tx == 0.0 else 1
		_spawn_block(ctx, wall_mat, Vector3(1.9, 2.25, 2.1), Vector3(tx, 1.125, 0.0), true)
		var y := 2.25
		_spawn_block(ctx, accent_mat, Vector3(2.2, 0.36, 2.3), Vector3(tx, y + 0.18, 0.0), false, slab)
		y += 0.36
		for _b in range(h_bays):
			_spawn_block(ctx, "wood", Vector3(1.65, 1.9, 1.8), Vector3(tx, y + 0.95, 0.0), true, "scaffold_xbrace")
			y += 1.9
			var cap := _spawn_block(ctx, wall_mat, Vector3(2.25, 0.38, 2.3), Vector3(tx, y + 0.19, 0.0), false, slab)
			y += 0.38
			if tx == 0.0 and _b == h_bays - 1:
				_spawn_banner(ctx, Vector3(0.0, y - 0.6, 1.25), cap)
		_spawn_merlon(ctx, wall_mat, tx, y, 0.85, 1.8)
		spots.append(Vector3(tx, y, -0.05))
	# Twin timber bridges at y = 2.61
	_spawn_block(ctx, "wood", Vector3(2.4, 0.36, 1.9), Vector3(-1.9, 2.79, 0.0), false, "beam_wood")
	_spawn_block(ctx, "wood", Vector3(2.4, 0.36, 1.9), Vector3(1.9, 2.79, 0.0), false, "beam_wood")
	_spawn_railing(ctx, -1.9, 2.97, 0.78, 1.9)
	_spawn_railing(ctx, 1.9, 2.97, 0.78, 1.9)
	spots.append(Vector3(-1.9, 2.97, -0.05))
	spots.append(Vector3(1.9, 2.97, -0.05))
	_spawn_barrel(ctx, -1.9, 0.0, 0.3)
	_spawn_crate(ctx, 1.9, 0.0, 0.3, 0.78)
	_spawn_ladder(ctx, -1.1, 0.0, 1.15, 2.8)
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

static func _build_bridged_twin_bastions(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Left taller bastion (3 tiers) & right compact bastion (2 tiers) linked by double-deck skybridge
	for side_cfg in [[-3.15, 3], [3.15, 2]]:
		var tx: float = float(side_cfg[0])
		var tiers: int = int(side_cfg[1])
		var y := 0.0
		for t in range(tiers):
			var mat := wall_mat if t % 2 == 0 else "wood"
			_spawn_block(ctx, mat, Vector3(2.05, 2.0, 2.1), Vector3(tx, y + 1.0, 0.0), true, "scaffold_xbrace" if mat == "wood" else "")
			y += 2.0
			_spawn_block(ctx, accent_mat, Vector3(2.45, 0.36, 2.35), Vector3(tx, y + 0.18, 0.0), false, slab)
			y += 0.36
		_spawn_merlon(ctx, wall_mat, tx, y, 0.88, 2.0)
		spots.append(Vector3(tx, y, -0.05))
	# Two stacked skybridges at y = 2.36 and y = 4.72.
	# Bastion positions spread with the per-level width scale but block sizes do not,
	# so fixed-length bridges stopped short of (or barely touched) the bastion slabs
	# on wide variants and dropped on level start. Size each bridge from the actual
	# bastion spacing so both ends always bear ~0.5m onto the supporting slabs.
	var ws: float = float(ctx["wscale"]);
	var inner_edge: float = 3.15 * ws - 1.225
	var bridge_len: float = maxf(4.6, 2.0 * (inner_edge + 0.55))
	var hi_len: float = maxf(4.8, 2.0 * (inner_edge + 0.55))
	_spawn_block(ctx, "wood", Vector3(bridge_len, 0.38, 1.9), Vector3(0.0, 2.55, 0.0), false, "beam_wood")
	var hi_br := _spawn_block(ctx, wall_mat, Vector3(hi_len, 0.56, 2.0), Vector3(0.0, 5.00, 0.0), false, "heavy_beam")
	_spawn_railing(ctx, 0.0, 2.74, 0.78, 3.0)
	_spawn_sandbag(ctx, 0.0, 5.28, 0.65, 1.65)
	_spawn_banner(ctx, Vector3(0.0, 4.75, 1.15), hi_br)
	spots.append(Vector3(-0.9, 5.28, -0.1))
	spots.append(Vector3(0.9, 5.28, -0.1))
	spots.append(Vector3(0.0, 2.74, -0.05))
	_spawn_ladder(ctx, -1.65, 0.0, 1.15, 2.55)
	_spawn_barrel(ctx, 0.0, 0.0, 0.25)
	_spawn_sandbag(ctx, 0.0, 0.0, 1.45, 1.75)
	spots.append(Vector3(0.0, 0.0, 0.75))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

static func _build_fortified_caravan_arch(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Grand wide caravan gate with knee-braced outer watch decks
	_spawn_kneebrace(ctx, -4.1, 0.0, 0.0, 2.55, false)
	_spawn_block(ctx, wall_mat, Vector3(1.9, 2.55, 2.3), Vector3(-2.3, 1.275, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(1.9, 2.55, 2.3), Vector3(2.3, 1.275, 0.0), true)
	_spawn_kneebrace(ctx, 4.1, 0.0, 0.0, 2.55, true)
	var arch := _spawn_block(ctx, wall_mat, Vector3(9.4, 0.65, 2.45), Vector3(0.0, 2.875, 0.0), false, "heavy_beam")
	var y1 := 3.20
	_spawn_railing(ctx, -3.55, y1, 0.96, 1.8)
	_spawn_railing(ctx, 3.55, y1, 0.96, 1.8)
	spots.append(Vector3(-3.5, y1, -0.05))
	spots.append(Vector3(3.5, y1, -0.05))
	# Central gatehouse tower above the arch
	_spawn_block(ctx, accent_mat, Vector3(1.4, 2.15, 2.0), Vector3(-1.35, y1 + 1.075, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(1.4, 2.15, 2.0), Vector3(1.35, y1 + 1.075, 0.0), true)
	var top := _spawn_block(ctx, wall_mat, Vector3(4.5, 0.42, 2.3), Vector3(0.0, y1 + 2.36, 0.0), false, slab)
	_spawn_merlon(ctx, wall_mat, -1.15, y1 + 2.57, 0.88, 1.6)
	_spawn_merlon(ctx, wall_mat, 1.15, y1 + 2.57, 0.88, 1.6)
	_spawn_banner(ctx, Vector3(0.0, 2.75, 1.35), arch)
	_spawn_banner(ctx, Vector3(0.0, y1 + 1.95, 1.25), top)
	spots.append(Vector3(-1.1, y1 + 2.57, -0.1))
	spots.append(Vector3(1.1, y1 + 2.57, -0.1))
	spots.append(Vector3(0.0, y1, 0.05))
	_spawn_crate(ctx, -0.6, 0.0, 0.2, 0.8)
	_spawn_barrel(ctx, 0.6, 0.0, 0.2)
	_spawn_ladder(ctx, -1.3, 0.0, 1.25, 3.1)
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

static func _build_stacked_scaffolding_keep(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# 3-story timber scaffolding outer frame around a mudbrick core
	for sx in [-3.1, 3.1]:
		_spawn_block(ctx, wall_mat, Vector3(2.0, 1.3, 2.1), Vector3(sx, 0.65, 0.0), true, "pedestal_heavy")
		var y := 1.3
		for bay in range(3):
			_spawn_block(ctx, "wood", Vector3(1.7, 1.75, 1.7), Vector3(sx, y + 0.875, 0.0), true, "scaffold_xbrace")
			y += 1.75
			_spawn_block(ctx, accent_mat, Vector3(2.15, 0.34, 2.15), Vector3(sx, y + 0.17, 0.0), false, slab)
			y += 0.34
			if bay == 0 or bay == 2:
				spots.append(Vector3(sx, y, 0.0))
	var crown := _spawn_block(ctx, wall_mat, Vector3(8.4, 0.85, 2.1), Vector3(0.0, 7.995, 0.0), false, "heavy_beam")
	_spawn_merlon(ctx, wall_mat, -2.4, 8.42, 0.8, 1.7)
	_spawn_merlon(ctx, wall_mat, 2.4, 8.42, 0.8, 1.7)
	_spawn_banner(ctx, Vector3(0.0, 7.85, 1.18), crown)
	spots.append(Vector3(0.0, 8.42, 0.0))
	# Inner 2-story mudbrick core
	_spawn_block(ctx, wall_mat, Vector3(2.6, 2.2, 2.0), Vector3(0.0, 1.1, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(3.0, 0.36, 2.2), Vector3(0.0, 2.38, 0.0), false, slab)
	_spawn_sandbag(ctx, 0.0, 2.56, 0.72, 1.65)
	spots.append(Vector3(0.0, 2.56, -0.1))
	_spawn_barrel(ctx, -1.7, 0.0, 0.55)
	_spawn_crate(ctx, 1.7, 0.0, 0.55, 0.76)
	_spawn_ladder(ctx, -1.55, 0.0, 1.15, 2.45)
	_place_fighters(ctx, spots, clampi(fig_count, 5, 7))

static func _build_split_compound_bunker(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Two independent fortified compounds with a volatile explosive depot in the center gap
	for side in [-1.0, 1.0]:
		var cx: float = side * 3.1
		_spawn_block(ctx, wall_mat, Vector3(1.15, 2.25, 2.1), Vector3(cx - 1.05, 1.125, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(1.15, 2.25, 2.1), Vector3(cx + 1.05, 1.125, 0.0), true)
		var d1 := _spawn_block(ctx, accent_mat, Vector3(3.5, 0.38, 2.3), Vector3(cx, 2.44, 0.0), false, slab)
		_spawn_block(ctx, "wood", Vector3(1.85, 2.0, 1.85), Vector3(cx, 3.63, 0.0), true, "scaffold_xbrace")
		var d2 := _spawn_block(ctx, wall_mat, Vector3(2.8, 0.38, 2.2), Vector3(cx, 4.82, 0.0), false, slab)
		_spawn_merlon(ctx, wall_mat, cx, 5.01, 0.85, 2.1)
		_spawn_banner(ctx, Vector3(cx, 4.35, 1.22), d2)
		_spawn_sandbag(ctx, cx, 0.0, 1.35, 1.55)
		spots.append(Vector3(cx, 5.01, -0.1))
		spots.append(Vector3(cx, 0.0, 0.55))
		_spawn_ladder(ctx, cx - side * 1.15, 0.0, 1.18, 2.45)
	# Central volatile depot
	_spawn_crate(ctx, -0.45, 0.0, 0.1, 0.82)
	_spawn_crate(ctx, 0.45, 0.0, 0.1, 0.82)
	_spawn_barrel(ctx, 0.0, 0.82, 0.1)
	_spawn_sandbag(ctx, 0.0, 0.0, 1.25, 1.65)
	spots.append(Vector3(0.0, 0.0, 0.65))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))

static func _build_elevated_rampart_battery(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Wide elevated adobe gun-deck resting on 4 timber knee-braced stilts + 3 ladders
	for sx in [-3.6, -1.2, 1.2, 3.6]:
		var use_brick: bool = absf(sx) < 2.0
		if use_brick:
			_spawn_block(ctx, wall_mat, Vector3(1.25, 2.55, 2.1), Vector3(sx, 1.275, 0.0), true)
		else:
			_spawn_kneebrace(ctx, sx, 0.0, 0.0, 2.55, sx > 0.0)
	var rampart := _spawn_block(ctx, accent_mat, Vector3(9.0, 0.44, 2.5), Vector3(0.0, 2.77, 0.0), false, slab)
	var y1 := 2.99
	# Continuous crenellated parapet + sandbag gun nests + raised command turret
	_spawn_merlon(ctx, wall_mat, -3.3, y1, 0.92, 1.75)
	_spawn_sandbag(ctx, -1.1, y1, 0.88, 1.6)
	_spawn_sandbag(ctx, 1.1, y1, 0.88, 1.6)
	_spawn_merlon(ctx, wall_mat, 3.3, y1, 0.92, 1.75)
	_spawn_banner(ctx, Vector3(-1.2, 2.15, 1.28), rampart)
	_spawn_banner(ctx, Vector3(1.2, 2.15, 1.28), rampart)
	# Rear command box
	_spawn_block(ctx, wall_mat, Vector3(2.4, 2.15, 1.9), Vector3(0.0, y1 + 1.075, -0.1), true)
	_spawn_block(ctx, wall_mat, Vector3(2.9, 0.38, 2.2), Vector3(0.0, y1 + 2.34, -0.1), false, slab)
	_spawn_merlon(ctx, wall_mat, 0.0, y1 + 2.53, 0.72, 2.1)
	spots.append(Vector3(0.0, y1 + 2.53, -0.15))
	spots.append(Vector3(-3.2, y1, -0.1))
	spots.append(Vector3(-1.3, y1, 0.1))
	spots.append(Vector3(1.3, y1, 0.1))
	spots.append(Vector3(3.2, y1, -0.1))
	# Triple ladders & ground barrels
	_spawn_ladder(ctx, -2.4, 0.0, 1.28, 2.9)
	_spawn_ladder(ctx, 0.0, 0.0, 1.28, 2.9)
	_spawn_ladder(ctx, 2.4, 0.0, 1.28, 2.9)
	_spawn_barrel(ctx, -4.6, 0.0, 0.6)
	_spawn_crate(ctx, 4.6, 0.0, 0.6, 0.76)
	_place_fighters(ctx, spots, clampi(fig_count, 5, 6))


# ─────────────────────────────────────────────────────────────────────────────
# Tall 4–6 story archetypes
# ─────────────────────────────────────────────────────────────────────────────
static func _build_tall_scaffolding_keep(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Two cross-braced scaffold towers, 5 stacked bays, crowned by a heavy lintel
	for sx in [-2.85, 2.85]:
		_spawn_block(ctx, wall_mat, Vector3(2.05, 1.15, 2.15), Vector3(sx, 0.575, 0.0), true, "pedestal_heavy")
		var y := 1.15
		for bay in range(5):
			_spawn_block(ctx, "wood", Vector3(1.72, 1.62, 1.72), Vector3(sx, y + 0.81, 0.0), true, "scaffold_xbrace")
			y += 1.62
			_spawn_block(ctx, accent_mat, Vector3(2.15, 0.32, 2.15), Vector3(sx, y + 0.16, 0.0), false, slab)
			y += 0.32
			# bay 4 is the tower top; the heavy lintel sits directly on it, so no fighter there
			if bay == 1 or bay == 3:
				spots.append(Vector3(sx, y, -0.05))
		_spawn_ladder(ctx, sx, 0.0, 1.22, 3.05)
	# Heavy overhead lintel resting on both tower tops
	var crown_y := 1.15 + 5.0 * 1.94
	var crown := _spawn_block(ctx, wall_mat, Vector3(8.1, 0.78, 2.15), Vector3(0.0, crown_y + 0.39, 0.0), false, "heavy_beam")
	_spawn_merlon(ctx, wall_mat, -2.2, crown_y + 0.78, 0.78, 1.6)
	_spawn_merlon(ctx, wall_mat, 2.2, crown_y + 0.78, 0.78, 1.6)
	_spawn_banner(ctx, Vector3(0.0, crown_y - 0.15, 1.2), crown)
	spots.append(Vector3(-2.85, crown_y + 0.78, -0.05))
	spots.append(Vector3(2.85, crown_y + 0.78, -0.05))
	# Ground courtyard fighter behind waist-high sandbags
	_spawn_sandbag(ctx, 0.0, 0.0, 1.45, 1.6)
	spots.append(Vector3(0.0, 0.0, 0.42))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_twin_high_towers_lintel(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	var story := 1.85
	for sx in [-3.05, 3.05]:
		var y := 0.0
		for s in range(4):
			var h := 1.55 if s == 0 else story
			_spawn_block(ctx, wall_mat if s % 2 == 0 else "wood", Vector3(1.85, h, 1.95), Vector3(sx, y + h * 0.5, 0.0), true, "scaffold_xbrace" if s % 2 == 1 else "")
			y += h
			_spawn_block(ctx, accent_mat, Vector3(2.25, 0.32, 2.2), Vector3(sx, y + 0.16, 0.0), false, slab)
			y += 0.32
			if s == 1 or s == 3:
				spots.append(Vector3(sx, y, -0.05))
		_spawn_merlon(ctx, wall_mat, sx, y, 0.8, 1.5)
	var top := 1.55 + 3.0 * story + 4.0 * 0.32
	var lintel := _spawn_block(ctx, wall_mat, Vector3(8.5, 0.72, 2.05), Vector3(0.0, top + 0.36, 0.0), false, "heavy_beam")
	_spawn_banner(ctx, Vector3(-3.05, top - 0.7, 1.22), lintel)
	spots.append(Vector3(0.0, top + 0.72, 0.0))
	# Central stacked core under the lintel, not touching it, so the lintel is carried by the towers
	_spawn_block(ctx, wall_mat, Vector3(2.3, 2.3, 2.0), Vector3(0.0, 1.15, 0.0), true)
	_spawn_block(ctx, "wood", Vector3(1.9, 1.8, 1.8), Vector3(0.0, 3.2, 0.0), true, "scaffold_xbrace")
	_spawn_block(ctx, accent_mat, Vector3(2.5, 0.32, 2.1), Vector3(0.0, 4.26, 0.0), false, slab)
	spots.append(Vector3(0.0, 4.42, -0.05))
	_spawn_sandbag(ctx, 0.0, 0.0, 1.5, 1.45)
	_spawn_ladder(ctx, -1.45, 0.0, 1.2, 4.3)
	spots.append(Vector3(1.35, 0.0, 0.45))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_stepped_five_story_citadel(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Stepped 5-story citadel: wide base, narrowing stacked stories, load-bearing core
	var widths := [7.4, 6.2, 5.0, 3.8, 2.8]
	var y := 0.0
	var top_slab: FortressBlock = null
	for i in range(widths.size()):
		var w: float = widths[i]
		var h := 1.7
		_spawn_block(ctx, wall_mat if i % 2 == 0 else accent_mat, Vector3(w, h, 2.25), Vector3(0.0, y + h * 0.5, 0.0), true)
		y += h
		top_slab = _spawn_block(ctx, accent_mat, Vector3(w + 0.35, 0.30, 2.4), Vector3(0.0, y + 0.15, 0.0), false, slab)
		y += 0.30
		if i < widths.size() - 1:
			var ledge: float = (w - widths[i + 1]) * 0.5
			if ledge > 0.7:
				spots.append(Vector3(-(widths[i + 1] * 0.5 + ledge * 0.45), y, -0.05))
				if i % 2 == 0:
					_spawn_merlon(ctx, wall_mat, widths[i + 1] * 0.5 + ledge * 0.45, y, 0.85, minf(1.3, ledge))
	_spawn_merlon(ctx, wall_mat, 0.0, y, 0.75, 1.8)
	spots.append(Vector3(-0.55, y, -0.05))
	spots.append(Vector3(0.55, y, -0.05))
	spots.append(Vector3(-1.6, 4.0, -0.05))
	spots.append(Vector3(1.6, 6.0, -0.05))
	_spawn_banner(ctx, Vector3(0.0, y - 1.6, 1.28), top_slab)
	_spawn_sandbag(ctx, -4.3, 0.0, 1.4, 1.3)
	_spawn_ladder(ctx, 4.15, 0.0, 1.22, 2.0)
	spots.append(Vector3(-4.2, 0.0, 0.5))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_highrise_cantilever_rampart(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Tall left pier stack supporting cantilevered decks stepping to the right
	var y := 0.0
	var banner_host: FortressBlock = null
	for s in range(5):
		var h := 1.55
		_spawn_block(ctx, "wood" if s % 2 == 1 else wall_mat, Vector3(2.15, h, 2.05), Vector3(-2.6, y + h * 0.5, 0.0), true, "scaffold_xbrace" if s % 2 == 1 else "")
		y += h
		var deck_w := 5.6 if s < 4 else 4.4
		var deck_x := -2.6 + deck_w * 0.5 - 1.05
		var deck_blk := _spawn_block(ctx, accent_mat, Vector3(deck_w, 0.32, 2.25), Vector3(deck_x, y + 0.16, 0.0), false, slab)
		if s == 1:
			banner_host = deck_blk
		y += 0.32
		spots.append(Vector3(deck_x + 0.7, y, -0.05))
		if s == 2 or s == 4:
			_spawn_merlon(ctx, wall_mat, deck_x + 1.1, y, 0.82, 1.45)
	# Right support column under the lowest cantilever so the first deck is stable, upper decks cantilever from the pier
	_spawn_block(ctx, wall_mat, Vector3(1.45, 1.55, 1.9), Vector3(2.35, 0.775, 0.0), true)
	_spawn_banner(ctx, Vector3(-2.6, 3.4, 1.2), banner_host)
	_spawn_ladder(ctx, -0.3, 0.0, 1.22, 1.87)
	_spawn_sandbag(ctx, 0.6, 0.0, 1.45, 1.4)
	spots.append(Vector3(0.55, 0.0, 0.42))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))
