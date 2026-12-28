class_name FortressBuilder
extends Node

# Concept-art vibrant turban colorways:
# Emerald Green (grunt), Royal Purple (heavy), Burnt Orange (sniper), Crimson Red (commander)
const TURBAN_COLORS := ["#2D6A3E", "#7B3F8C", "#D97724", "#B62A24"]

# 16 distinct architectural blueprint families so Levels 1-10 are individually curated
# and every level 1-300 has a unique silhouette, footprint, and demolition strategy.
const NON_BOSS_BLUEPRINTS := [
	"single_deck_gatehouse",
	"l_corner_watchtower",
	"twin_pillars_timber_bridge",
	"staggered_split_outpost",
	"courtyard_arch_twin_parapets",
	"stepped_mudbrick_ziggurat",
	"sniper_perch_supply_depot",
	"double_deck_concept_ribat",
	"tri_tower_wall",
	"bridged_twin_bastions",
	"fortified_caravan_arch",
	"stacked_scaffolding_keep",
	"split_compound_bunker",
	"elevated_rampart_battery",
	"tall_scaffolding_keep",
	"twin_high_towers_lintel",
	"stepped_five_story_citadel",
	"central_spire_keep",
	"asymmetric_aqueduct_fort",
	"hanging_valley_monastery",
	"stepped_amphitheater_wall",
	"grand_bazaar_colonnade",
	"oasis_watertower_citadel",
	"desert_lighthouse_bastion",
	"citadel_gate_barbican",
]

# v0.15.4 concealed / tactical desert ribat archetypes inspired by the player's references.
const NEW_ARCHETYPES := [
	"fortified_bunker_keep",
	"minaret_braced_ramps",
	"canyon_gorge_towers",
	"tiered_cistern_compound",
	"highrise_partition_scaffold",
	"enclosed_desert_compound",
	"cliff_canyon_outpost",
]

# Early campaign showcase order (Levels 1-12): tutorial gatehouse, then the seven new
# concealed archetypes, then mixed classics. No mirrored duplicates back-to-back.
const EARLY_SHOWCASE := {
	1: "single_deck_gatehouse",
	2: "fortified_bunker_keep",
	3: "minaret_braced_ramps",
	4: "canyon_gorge_towers",
	5: "highrise_partition_scaffold",
	6: "enclosed_desert_compound",
	7: "tiered_cistern_compound",
	8: "cliff_canyon_outpost",
	9: "double_deck_concept_ribat",
	10: "highrise_partition_scaffold",
	11: "canyon_gorge_towers",
	12: "fortified_bunker_keep",
}

# Progressive ribat material / architecture tiers (milestone = first level of the tier).
const RIBAT_TIERS := [
	{"start": 1, "name": "Mudbrick & Timber"},
	{"start": 11, "name": "Adobe & Weathered Timber"},
	{"start": 25, "name": "Dressed Sandstone"},
	{"start": 45, "name": "Brick & Desert Glass"},
	{"start": 75, "name": "Corrugated Metal Framing"},
	{"start": 115, "name": "Reinforced Concrete & Steel"},
	{"start": 160, "name": "Armored Iron Bunker"},
]

const STORY_STRETCH := 1.72

static func ribat_tier_index(lv: int) -> int:
	var idx := 0
	for i in range(RIBAT_TIERS.size()):
		if lv >= int(RIBAT_TIERS[i]["start"]):
			idx = i
	return idx

static func ribat_tier_name(lv: int) -> String:
	return str(RIBAT_TIERS[ribat_tier_index(lv)]["name"])

static func get_level_blueprint_id(lv: int, is_boss: bool) -> String:
	var cand := _base_blueprint_id(lv, is_boss)
	if lv <= 1:
		return cand
	var prev_boss := (lv - 1) % 10 == 0
	var prev := get_level_blueprint_id(lv - 1, prev_boss)
	if cand == prev:
		var pool: Array = NON_BOSS_BLUEPRINTS.duplicate()
		pool.append_array(NEW_ARCHETYPES)
		if is_boss:
			pool = ["highrise_partition_scaffold", "stepped_five_story_citadel", "tiered_cistern_compound", "fortified_bunker_keep", "enclosed_desert_compound"]
		var n := pool.size()
		var idx := pool.find(cand)
		if idx < 0:
			idx = 0
		for step in range(1, n + 1):
			var alt := str(pool[(idx + step) % n])
			if alt != prev:
				cand = alt
				break
	return cand

static func _base_blueprint_id(lv: int, is_boss: bool) -> String:
	if EARLY_SHOWCASE.has(lv):
		return str(EARLY_SHOWCASE[lv])
	if is_boss:
		var boss_cycle := ["highrise_partition_scaffold", "stepped_five_story_citadel", "tiered_cistern_compound", "fortified_bunker_keep", "enclosed_desert_compound"]
		return boss_cycle[int(lv / 10) % boss_cycle.size()]
	# Levels 13+: cycle through classics + new archetypes.
	var pool: Array = NON_BOSS_BLUEPRINTS.duplicate()
	pool.append_array(NEW_ARCHETYPES)
	var n := pool.size()
	var idx := posmod(lv * 7 + int(lv / 5) * 3, n)
	return str(pool[idx])

static func _raw_cycle_id(lv: int, pool: Array) -> String:
	if EARLY_SHOWCASE.has(lv):
		return str(EARLY_SHOWCASE[lv])
	if lv % 10 == 0:
		return "boss_%d" % lv
	var n := pool.size()
	return str(pool[posmod(lv * 7 + int(lv / 5) * 3, n)])

static func build_level(parent: Node3D, level_data: Dictionary, on_block_destroyed: Callable, on_block_damaged: Callable, on_fighter_eliminated: Callable) -> Dictionary:
	var blocks: Array[FortressBlock] = []
	var fighters: Array[EnemyFighter] = []

	var lv: int = int(level_data.get("level", 1))
	var mats: Array = level_data.get("materials", ["mudbrick", "wood"])
	var tier := ribat_tier_index(lv)
	var tier_primary: String = ["mudbrick", "adobe", "sandstone", "brick", "corrugated", "reinforced", "bunker"][tier]
	var tier_accent: String = ["adobe", "mudbrick", "sandstone", "sandstone", "steel", "steel", "iron"][tier]
	mats = [tier_primary, "wood", tier_accent]
	var primary := str(mats[0])
	var secondary := str(mats[1]) if mats.size() > 1 else "wood"
	var accent := str(mats[2]) if mats.size() > 2 else ("adobe" if primary == "mudbrick" else primary)
	var is_boss := bool(level_data.get("is_boss", false))
	var target_figs := int(level_data.get("figures", 5))

	# Deterministic per-level RNG so the same level always builds identically,
	# while every level 1..300 gets distinct mirror/width/height/prop variations.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lv * 7919 + 104729)
	# v0.15.4 hybrid: layouts are authored in world space from layout_spec; no random
	# left-right mirroring (reversed/recycled ribats) and no random width jitter.
	var spec := _spec_for(level_data)
	var mirror: float = 1.0
	var width_scale: float = 1.0
	var extra_tier: int = 0 if lv <= 10 else (1 if (lv >= 25 and rng.randf() < 0.45) else 0)

	var bp := get_level_blueprint_id(lv, is_boss)
	if spec.has("family"):
		bp = str(spec["family"])
	elif is_boss:
		bp = "boss_citadel"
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
		"tier": tier,
	}

	match bp:
		"single_deck_gatehouse":
			_build_single_deck_gatehouse(ctx, primary, secondary, accent, target_figs)
		"l_corner_watchtower":
			_build_l_corner_watchtower(ctx, primary, secondary, accent, target_figs)
		"twin_pillars_timber_bridge":
			_build_twin_pillars_timber_bridge(ctx, primary, secondary, accent, target_figs)
		"staggered_split_outpost":
			_build_staggered_split_outpost(ctx, primary, secondary, accent, target_figs)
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
		"fortified_bunker_keep":
			_build_fortified_bunker_keep(ctx, primary, secondary, accent, target_figs, is_boss)
		"minaret_braced_ramps":
			_build_minaret_braced_ramps(ctx, primary, secondary, accent, target_figs)
		"canyon_gorge_towers":
			_build_canyon_gorge_towers(ctx, primary, secondary, accent, target_figs)
		"tiered_cistern_compound":
			_build_tiered_cistern_compound(ctx, primary, secondary, accent, target_figs, is_boss)
		"highrise_partition_scaffold":
			_build_highrise_partition_scaffold(ctx, primary, secondary, accent, target_figs, is_boss)
		"enclosed_desert_compound":
			_build_enclosed_desert_compound(ctx, primary, secondary, accent, target_figs, is_boss)
		"cliff_canyon_outpost":
			_build_cliff_canyon_outpost(ctx, primary, secondary, accent, target_figs)
		"central_spire_keep":
			_build_central_spire_keep(ctx, primary, secondary, accent, target_figs)
		"asymmetric_aqueduct_fort":
			_build_asymmetric_aqueduct_fort(ctx, primary, secondary, accent, target_figs)
		"hanging_valley_monastery":
			_build_hanging_valley_monastery(ctx, primary, secondary, accent, target_figs)
		"stepped_amphitheater_wall":
			_build_stepped_amphitheater_wall(ctx, primary, secondary, accent, target_figs)
		"grand_bazaar_colonnade":
			_build_grand_bazaar_colonnade(ctx, primary, secondary, accent, target_figs)
		"oasis_watertower_citadel":
			_build_oasis_watertower_citadel(ctx, primary, secondary, accent, target_figs)
		"desert_lighthouse_bastion":
			_build_desert_lighthouse_bastion(ctx, primary, secondary, accent, target_figs)
		"citadel_gate_barbican":
			_build_citadel_gate_barbican(ctx, primary, secondary, accent, target_figs)
		"boss_citadel":
			_build_boss_citadel_spec(ctx, primary, accent, target_figs, spec)
		_:
			_build_double_deck_concept_ribat(ctx, primary, secondary, accent, target_figs)

	_apply_story_stretch(parent, blocks, fighters)
	if not spec.is_empty() and bp != "boss_citadel":
		_apply_layout_spec(ctx, spec, primary, accent)
	if not spec.is_empty():
		_build_flank_bastion(ctx, -1.0, int(spec.get("flank_left", 0)), primary, accent)
		_build_flank_bastion(ctx, 1.0, int(spec.get("flank_right", 0)), primary, accent)
	_apply_material_tier_visuals(lv, blocks)
	_finalize_structure(ctx, lv)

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
	# Never spawn an oversized single-body tall tower/column block (>2.25m pre-stretch,
	# ~3.87m post-stretch). Split automatically into stacked, individually simulated courses
	# so hits chip/break sections and cause realistic partial collapses instead of tipping as one stick.
	var splittable_model := custom_model in ["", "block_mudbrick", "block_adobe", "block_stone", "block_bunker", "block_armor", "beam_wood", "heavy_beam"]
	if splittable_model and sz.y > 2.25:
		var courses := _spawn_stacked_column(ctx, mat_id, sz, pos, is_pillar, 1.75, custom_model, rot_y_deg)
		return courses[0]
	var b := FortressBlock.new()
	var tier: int = int(ctx.get("tier", 0))
	# Higher tiers swap light timber framing for dark steel I-beam / truss bracing.
	if mat_id == "wood" and tier >= 5 and custom_model != "wooden_ladder":
		mat_id = "steel"
	if mat_id == "wood" and tier == 4 and custom_model == "scaffold_xbrace":
		mat_id = "corrugated"
	var mpos := Vector3(_mx(ctx, pos.x), pos.y, pos.z)
	var mrot := rot_y_deg if float(ctx["mirror"]) > 0.0 else -rot_y_deg
	b.setup(mat_id, sz, mpos, is_pillar, custom_model, mrot)
	b.block_destroyed.connect(ctx["on_block_destroyed"])
	b.block_damaged.connect(ctx["on_block_damaged"])
	ctx["parent"].add_child(b)
	ctx["blocks"].append(b)
	return b

static func _spawn_stacked_column(ctx: Dictionary, mat_id: String, sz: Vector3, pos: Vector3, is_pillar: bool = true, max_course_h: float = 1.65, custom_model: String = "", rot_y_deg: float = 0.0) -> Array[FortressBlock]:
	var courses := maxi(1, int(ceil(sz.y / max_course_h)))
	var ch := sz.y / float(courses)
	var y0 := pos.y - sz.y * 0.5
	var out: Array[FortressBlock] = []
	for i in range(courses):
		var cy := y0 + (float(i) + 0.5) * ch
		var blk := _spawn_block(ctx, mat_id, Vector3(sz.x, ch, sz.z), Vector3(pos.x, cy, pos.z), is_pillar, custom_model, rot_y_deg)
		out.append(blk)
	return out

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
		rblk.set_meta("removed_prop", true)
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


# ─────────────────────────────────────────────────────────────────────────────
# v0.15.4 post-build passes: taller stories (headroom) + material tier visuals
# ─────────────────────────────────────────────────────────────────────────────
static func _apply_story_stretch(parent: Node3D, blocks: Array, fighters: Array) -> void:
	var s := STORY_STRETCH
	for b in blocks:
		if is_instance_valid(b):
			b.apply_vertical_stretch(s)
	for c in parent.get_children():
		if c is HangingBanner:
			c.position.y *= s
	for f in fighters:
		if not is_instance_valid(f):
			continue
		var foot: float = f.position.y - f._height * 0.5
		f.position.y = foot * s + f._height * 0.5
		f._spawn_y = f.position.y
		f._knockdown_start_y = f.position.y

static func _apply_material_tier_visuals(lv: int, blocks: Array) -> void:
	var tier := ribat_tier_index(lv)
	for b in blocks:
		if not is_instance_valid(b):
			continue
		var m: String = b.material_id
		if m in ["crate", "barrel", "sandbag", "glass"]:
			continue
		if b.model_alias in ["wooden_ladder", "timber_railing"]:
			continue
		# Tier trims: horizontal banding / panel lines that make each tier read distinctly.
		if tier == 2 and m == "sandstone":
			_add_bands(b, 2, Color(0.62, 0.46, 0.28), 0.035)
		elif tier == 3 and m == "brick":
			_add_bands(b, 4, Color(0.86, 0.78, 0.66), 0.022)
		elif tier == 4 and m == "corrugated":
			_add_ridges(b, Color(0.42, 0.44, 0.40))
		elif tier >= 5 and m == "steel":
			_add_bands(b, 1, Color(0.16, 0.17, 0.20), 0.06)
		elif tier == 5 and m == "reinforced":
			_add_bands(b, 2, Color(0.36, 0.38, 0.42), 0.03)
		elif tier >= 6 and (m == "bunker" or m == "iron"):
			_add_rivets(b)

static func _trim_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	return mat

static func _add_bands(b: FortressBlock, count: int, color: Color, thickness: float) -> void:
	var sz: Vector3 = b.block_size
	if sz.y < 0.5:
		return
	for i in range(count):
		var t := float(i + 1) / float(count + 1)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(sz.x * 1.012, thickness, sz.z * 1.012)
		mi.mesh = bm
		mi.material_override = _trim_material(color)
		mi.position = Vector3(0.0, -sz.y * 0.5 + sz.y * t, 0.0)
		b.add_child(mi)

static func _add_ridges(b: FortressBlock, color: Color) -> void:
	var sz: Vector3 = b.block_size
	var n: int = clampi(int(sz.x / 0.28), 2, 14)
	for i in range(n):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, sz.y * 0.96, sz.z * 1.02)
		mi.mesh = bm
		mi.material_override = _trim_material(color)
		mi.position = Vector3(-sz.x * 0.5 + sz.x * (float(i) + 0.5) / float(n), 0.0, 0.0)
		b.add_child(mi)

static func _add_rivets(b: FortressBlock) -> void:
	var sz: Vector3 = b.block_size
	if sz.x < 0.6 or sz.y < 0.6:
		return
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.06
			sm.height = 0.12
			mi.mesh = sm
			mi.material_override = _trim_material(Color(0.62, 0.64, 0.68))
			mi.position = Vector3(sx * (sz.x * 0.5 - 0.14), sy * (sz.y * 0.5 - 0.14), sz.z * 0.5 + 0.01)
			b.add_child(mi)

# Windowed front wall: left pier, right pier, sill and lintel around a see-through window.
# Returns nothing; spawns 4 blocks. Window opening is centered on x.
static func _spawn_window_wall(ctx: Dictionary, mat: String, x: float, floor_y: float, width: float, height: float, depth: float, win_w: float = 0.9, z: float = 0.0) -> void:
	var pier: float = maxf(0.25, (width - win_w) * 0.5)
	var sill_h: float = height * 0.30
	var lintel_h: float = height * 0.22
	var mid_h: float = height - sill_h - lintel_h
	_spawn_block(ctx, mat, Vector3(pier, height, depth), Vector3(x - width * 0.5 + pier * 0.5, floor_y + height * 0.5, z), true)
	_spawn_block(ctx, mat, Vector3(pier, height, depth), Vector3(x + width * 0.5 - pier * 0.5, floor_y + height * 0.5, z), true)
	_spawn_block(ctx, mat, Vector3(win_w, sill_h, depth), Vector3(x, floor_y + sill_h * 0.5, z), false)
	var lint := _spawn_block(ctx, mat, Vector3(win_w, lintel_h, depth), Vector3(x, floor_y + height - lintel_h * 0.5, z), false)
	lint.set_meta("lintel", true)
	var tier: int = int(ctx.get("tier", 0))
	if tier >= 3:
		# Shuttered / translucent desert glass pane filling the window
		var pane := _spawn_block(ctx, "glass", Vector3(win_w, mid_h, 0.08), Vector3(x, floor_y + sill_h + mid_h * 0.5, z + depth * 0.5 - 0.05), false)
		pane.set_meta("decorative_pane", true)

static func _spawn_iron_gate(ctx: Dictionary, x: float, floor_y: float, width: float, height: float, z: float) -> FortressBlock:
	var tier: int = int(ctx.get("tier", 0))
	var mat := "iron" if tier >= 5 else "steel"
	var g := _spawn_block(ctx, mat, Vector3(width, height, 0.22), Vector3(x, floor_y + height * 0.5, z), false)
	for i in range(3):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.07, height * 0.92, 0.26)
		mi.mesh = bm
		mi.material_override = _trim_material(Color(0.12, 0.12, 0.14))
		mi.position = Vector3(-width * 0.3 + width * 0.3 * float(i), 0.0, 0.0)
		g.add_child(mi)
	var stripe := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(width * 0.9, 0.16, 0.27)
	stripe.mesh = sb
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.92, 0.74, 0.16)
	stripe.material_override = smat
	stripe.position = Vector3(0.0, -height * 0.25, 0.0)
	g.add_child(stripe)
	return g

static func _spawn_cistern(ctx: Dictionary, x: float, floor_y: float, radius: float, height: float) -> FortressBlock:
	var tier: int = int(ctx.get("tier", 0))
	var mat := "steel" if tier >= 4 else "adobe"
	var c := _spawn_block(ctx, mat, Vector3(radius * 2.0, height, radius * 2.0), Vector3(x, floor_y + height * 0.5, -0.1), false)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.98
	cm.bottom_radius = radius * 0.98
	cm.height = height * 0.98
	mi.mesh = cm
	var col := Color(0.16, 0.46, 0.78) if tier < 5 else Color(0.36, 0.42, 0.48)
	mi.material_override = _trim_material(col)
	c.add_child(mi)
	return c

static func _tier_roof_mat(ctx: Dictionary, fallback: String) -> String:
	var tier: int = int(ctx.get("tier", 0))
	if tier == 0:
		return "thatch"
	return fallback

# ─────────────────────────────────────────────────────────────────────────────
# NEW 1: Fortified Bunker Keep — armored lower bunker with window cutouts hiding
# fighters, upper enclosed windowed rooms, twin hanging counterweight trays.
# ─────────────────────────────────────────────────────────────────────────────
static func _build_fortified_bunker_keep(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int, boss: bool = false) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	var bunker_mat := "iron" if int(ctx.get("tier", 0)) >= 5 else ("steel" if int(ctx.get("tier", 0)) >= 4 else wall_mat)

	# Lower armored bunker: floor, side walls, windowed front, roof slab
	_spawn_block(ctx, bunker_mat, Vector3(5.2, 0.30, 2.4), Vector3(0.0, 0.15, 0.0), false, slab)
	var base_y := 0.30
	var bunker_h := 1.75
	_spawn_block(ctx, bunker_mat, Vector3(0.55, bunker_h, 2.3), Vector3(-2.32, base_y + bunker_h * 0.5, 0.0), true)
	_spawn_block(ctx, bunker_mat, Vector3(0.55, bunker_h, 2.3), Vector3(2.32, base_y + bunker_h * 0.5, 0.0), true)
	_spawn_block(ctx, bunker_mat, Vector3(4.1, bunker_h, 0.35), Vector3(0.0, base_y + bunker_h * 0.5, -1.0), true)
	_spawn_window_wall(ctx, bunker_mat, -1.05, base_y, 2.0, bunker_h, 0.30, 0.95, 1.0)
	_spawn_window_wall(ctx, bunker_mat, 1.05, base_y, 2.0, bunker_h, 0.30, 0.95, 1.0)
	spots.append(Vector3(-1.05, base_y, -0.25))
	spots.append(Vector3(1.05, base_y, -0.25))
	var roof1_y := base_y + bunker_h
	_spawn_block(ctx, accent_mat, Vector3(5.6, 0.32, 2.6), Vector3(0.0, roof1_y + 0.16, 0.0), false, slab)
	var deck1 := roof1_y + 0.32

	# Mid platform with side posts carrying the counterweight beam
	var mid_h := 1.75
	_spawn_block(ctx, "wood", Vector3(0.42, mid_h, 0.42), Vector3(-2.35, deck1 + mid_h * 0.5, 0.75), true)
	_spawn_block(ctx, "wood", Vector3(0.42, mid_h, 0.42), Vector3(2.35, deck1 + mid_h * 0.5, 0.75), true)
	_spawn_block(ctx, wall_mat, Vector3(0.6, mid_h, 1.9), Vector3(0.0, deck1 + mid_h * 0.5, -0.1), true)
	var beam_y := deck1 + mid_h
	var beam := _spawn_block(ctx, "wood", Vector3(8.6, 0.30, 0.55), Vector3(0.0, beam_y + 0.15, 0.75), false, "heavy_beam")
	# Counterweight trays hanging from the beam ends on timber hangers
	for sx in [-3.85, 3.85]:
		var h1 := _spawn_block(ctx, "wood", Vector3(0.16, 0.95, 0.16), Vector3(sx - 0.55, beam_y - 0.475, 0.75), false)
		var h2 := _spawn_block(ctx, "wood", Vector3(0.16, 0.95, 0.16), Vector3(sx + 0.55, beam_y - 0.475, 0.75), false)
		var tray := _spawn_block(ctx, "wood", Vector3(1.6, 0.18, 1.3), Vector3(sx, beam_y - 0.95 - 0.09, 0.75), false, "beam_wood")
		var wgt := _spawn_block(ctx, "stone" if int(ctx.get("tier", 0)) >= 2 else "mudbrick", Vector3(0.62, 0.62, 0.62), Vector3(sx, beam_y - 0.95 + 0.31, 0.75), false)
		for hb in [h1, h2, tray, wgt]:
			hb.set_meta("anchored", true)
			hb.set_meta("anchor_host", beam)

	# Upper enclosed windowed rooms (two stacked)
	var y := beam_y + 0.30
	for room in range(2):
		var rw := 3.6 if room == 0 else 3.0
		var rh := 1.75
		_spawn_block(ctx, accent_mat, Vector3(rw + 0.4, 0.26, 2.3), Vector3(0.0, y + 0.13, 0.0), false, slab)
		var fy := y + 0.26
		_spawn_block(ctx, wall_mat, Vector3(0.42, rh, 2.1), Vector3(-rw * 0.5, fy + rh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.42, rh, 2.1), Vector3(rw * 0.5, fy + rh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(rw, rh, 0.3), Vector3(0.0, fy + rh * 0.5, -0.95), true)
		_spawn_window_wall(ctx, wall_mat, 0.0, fy, rw - 0.42, rh, 0.26, 1.1, 0.95)
		spots.append(Vector3(0.0, fy, -0.3))
		y = fy + rh
	var roof_mat := _tier_roof_mat(ctx, accent_mat)
	var top := _spawn_block(ctx, roof_mat, Vector3(3.8, 0.30, 2.5), Vector3(0.0, y + 0.15, 0.0), false, slab)
	_spawn_merlon(ctx, wall_mat, 0.0, y + 0.30, 0.85, 1.6)
	spots.append(Vector3(0.0, y + 0.30, -0.1))
	_spawn_banner(ctx, Vector3(0.0, deck1 + 0.9, 1.25), beam)
	_spawn_ladder(ctx, 3.0, 0.0, 1.25, deck1)
	_spawn_sandbag(ctx, -3.4, 0.0, 1.5, 1.3)
	spots.append(Vector3(-3.4, 0.0, 0.55))
	if boss:
		_place_fighters(ctx, spots, clampi(fig_count, 5, 7), Vector3(0.0, y + 0.30, -0.1))
	else:
		_place_fighters(ctx, spots, clampi(fig_count, 4, 6))

# ─────────────────────────────────────────────────────────────────────────────
# NEW 2: Minaret & Braced Ramps — heavy stone minaret carrying stacked ramp decks
# held by visible diagonal knee-braces.
# ─────────────────────────────────────────────────────────────────────────────
static func _build_minaret_braced_ramps(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# RIGHT: Tall segmented Minaret Spire (paired foundation blocks + 5 stacked masonry courses)
	# Hitting one base block destabilizes/partially collapses upper courses instead of tipping as one stick.
	var mx := 3.3
	_spawn_block(ctx, accent_mat, Vector3(1.55, 0.48, 2.6), Vector3(mx - 0.78, 0.24, 0.0), true, slab)
	_spawn_block(ctx, accent_mat, Vector3(1.55, 0.48, 2.6), Vector3(mx + 0.78, 0.24, 0.0), true, slab)
	var y := 0.48
	# Lower tower base split into 2 side-by-side masonry piers (2 courses high)
	for c_i in range(2):
		var ch := 1.45
		_spawn_block(ctx, wall_mat, Vector3(1.12, ch, 2.2), Vector3(mx - 0.58, y + ch * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(1.12, ch, 2.2), Vector3(mx + 0.58, y + ch * 0.5, 0.0), true)
		y += ch
	_spawn_block(ctx, accent_mat, Vector3(2.65, 0.30, 2.55), Vector3(mx, y + 0.15, 0.0), false, slab)
	y += 0.30
	# Upper minaret shaft: 3 individually simulated stacked courses tapering slightly
	var upper_courses := [
		{"w": 2.15, "h": 1.50},
		{"w": 1.98, "h": 1.50},
		{"w": 1.82, "h": 1.45},
	]
	for uc in upper_courses:
		var uw: float = uc["w"]
		var uh: float = uc["h"]
		_spawn_block(ctx, wall_mat, Vector3(uw, uh, uw), Vector3(mx, y + uh * 0.5, 0.0), true)
		y += uh
	# Lantern balcony & merlons atop the spire
	_spawn_block(ctx, accent_mat, Vector3(2.45, 0.32, 2.45), Vector3(mx, y + 0.16, 0.0), false, slab)
	y += 0.32
	_spawn_merlon(ctx, wall_mat, mx, y, 0.92, 1.55)
	spots.append(Vector3(mx, y, -0.15))

	# LEFT: Low 2-story vaulted courtyard gatehouse (completely distinct massing on the left)
	var lx := -3.1
	var gh := 1.65
	_spawn_block(ctx, wall_mat, Vector3(1.25, gh, 2.2), Vector3(lx - 1.55, gh * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(1.25, gh, 2.2), Vector3(lx + 1.55, gh * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(4.65, 0.30, 2.4), Vector3(lx, gh + 0.15, 0.0), false, slab)
	var ly1 := gh + 0.30
	_spawn_sandbag(ctx, lx - 0.95, ly1, 0.85, 1.45)
	spots.append(Vector3(lx - 0.95, ly1, -0.15))
	spots.append(Vector3(lx + 0.85, ly1, -0.15))
	# Second story guardhouse on the far-left corner
	var gh2 := 1.55
	_spawn_block(ctx, wall_mat, Vector3(0.45, gh2, 2.0), Vector3(lx - 1.85, ly1 + gh2 * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(0.45, gh2, 2.0), Vector3(lx + 0.05, ly1 + gh2 * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(2.65, 0.28, 2.3), Vector3(lx - 0.90, ly1 + gh2 + 0.14, 0.0), false, slab)
	var ly2 := ly1 + gh2 + 0.28
	_spawn_railing(ctx, lx - 0.90, ly2, 0.88, 1.95)
	spots.append(Vector3(lx - 0.90, ly2, -0.15))

	# CENTER: High timber skybridge linking the courtyard gatehouse to the minaret mid-balcony
	var by := 3.38
	_spawn_block(ctx, "wood", Vector3(0.36, 1.43, 0.36), Vector3(-0.75, ly1 + 0.715, -0.65), true)
	_spawn_block(ctx, "wood", Vector3(0.36, 1.43, 0.36), Vector3(-0.75, ly1 + 0.715, 0.65), true)
	_spawn_block(ctx, "wood", Vector3(0.36, by, 0.36), Vector3(1.15, by * 0.5, -0.65), true)
	_spawn_block(ctx, "wood", Vector3(0.36, by, 0.36), Vector3(1.15, by * 0.5, 0.65), true)
	var bridge := _spawn_block(ctx, "wood", Vector3(4.15, 0.28, 2.05), Vector3(0.25, by + 0.14, 0.0), false, "beam_wood")
	var bfy := by + 0.28
	_spawn_railing(ctx, 0.25, bfy, 0.85, 3.2)
	_spawn_banner(ctx, Vector3(0.25, by - 0.55, 1.05), bridge)
	spots.append(Vector3(0.25, bfy, -0.15))

	# Ground courtyard props & defender
	_spawn_ladder(ctx, -0.95, 0.0, 1.20, ly1)
	_spawn_crate(ctx, -3.1, 0.0, 0.55, 0.74)
	_spawn_barrel(ctx, 0.15, 0.0, 0.85)
	spots.append(Vector3(-3.1, 0.0, -0.25))
	spots.append(Vector3(1.35, 0.0, 0.45))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 7))

# ─────────────────────────────────────────────────────────────────────────────
# NEW 3: Canyon Gorge Towers — twin rocky desert cliff mesas split by a chasm,
# enclosed windowed sandstone towers, sloped-look timber bridge across the gorge.
# ─────────────────────────────────────────────────────────────────────────────
static func _build_canyon_gorge_towers(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	var cliff_mat := "sandstone" if int(ctx.get("tier", 0)) < 5 else wall_mat
	var left_top := 2.6
	var right_top := 1.9
	# Left mesa (stepped rock)
	_spawn_block(ctx, cliff_mat, Vector3(4.0, 1.4, 3.0), Vector3(-3.6, 0.7, -0.1), true)
	_spawn_block(ctx, cliff_mat, Vector3(3.5, left_top - 1.4, 2.7), Vector3(-3.7, 1.4 + (left_top - 1.4) * 0.5, -0.1), true)
	# Right mesa
	_spawn_block(ctx, cliff_mat, Vector3(3.6, right_top, 2.9), Vector3(3.8, right_top * 0.5, -0.1), true)

	# Left tower: two enclosed windowed stories
	var lx := -3.7
	var y := left_top
	for st in range(2):
		var h := 1.75
		_spawn_block(ctx, wall_mat, Vector3(0.45, h, 2.1), Vector3(lx - 1.05, y + h * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.45, h, 2.1), Vector3(lx + 1.05, y + h * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(1.7, h, 0.3), Vector3(lx, y + h * 0.5, -0.95), true)
		_spawn_window_wall(ctx, wall_mat, lx, y, 1.7, h, 0.26, 0.9, 0.95)
		spots.append(Vector3(lx, y, -0.3))
		y += h
		_spawn_block(ctx, accent_mat, Vector3(2.9, 0.28, 2.4), Vector3(lx, y + 0.14, 0.0), false, slab)
		y += 0.28
	_spawn_block(ctx, _tier_roof_mat(ctx, wall_mat), Vector3(3.2, 0.5, 2.6), Vector3(lx, y + 0.25, 0.0), false)
	spots.append(Vector3(lx, y + 0.5, -0.1))

	# Right tower: enclosed windowed stories
	var rx := 3.8
	y = right_top
	for st in range(2):
		var h := 1.75
		_spawn_block(ctx, wall_mat, Vector3(0.45, h, 2.1), Vector3(rx - 1.0, y + h * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.45, h, 2.1), Vector3(rx + 1.0, y + h * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(1.6, h, 0.3), Vector3(rx, y + h * 0.5, -0.95), true)
		_spawn_window_wall(ctx, wall_mat, rx, y, 1.6, h, 0.26, 0.85, 0.95)
		spots.append(Vector3(rx, y, -0.3))
		y += h
		_spawn_block(ctx, accent_mat, Vector3(2.8, 0.28, 2.4), Vector3(rx, y + 0.14, 0.0), false, slab)
		y += 0.28
	_spawn_block(ctx, _tier_roof_mat(ctx, wall_mat), Vector3(3.1, 0.5, 2.6), Vector3(rx, y + 0.25, 0.0), false)

	# Timber bridge across the gorge, resting on the left cliff lip and a trestle pier on the right mesa
	var bridge_y := left_top
	var bx0 := -2.05
	var bx1 := 2.75
	# trestle pier rising from the right mesa to the bridge underside
	_spawn_block(ctx, "wood", Vector3(0.34, bridge_y - right_top, 0.34), Vector3(bx1 - 0.35, right_top + (bridge_y - right_top) * 0.5, -0.35), true)
	_spawn_block(ctx, "wood", Vector3(0.34, bridge_y - right_top, 0.34), Vector3(bx1 - 0.35, right_top + (bridge_y - right_top) * 0.5, 0.95), true)
	# central trestle from the gorge floor
	_spawn_block(ctx, "wood", Vector3(0.32, bridge_y, 0.32), Vector3(0.0, bridge_y * 0.5, -0.35), true)
	_spawn_block(ctx, "wood", Vector3(0.32, bridge_y, 0.32), Vector3(0.0, bridge_y * 0.5, 0.95), true)
	var bridge := _spawn_block(ctx, "wood", Vector3(bx1 - bx0, 0.24, 1.6), Vector3((bx0 + bx1) * 0.5, bridge_y + 0.12, 0.3), false, "beam_wood")
	_spawn_railing(ctx, (bx0 + bx1) * 0.5, bridge_y + 0.24, 1.02, (bx1 - bx0) * 0.85)
	spots.append(Vector3(-0.6, bridge_y + 0.24, 0.3))
	spots.append(Vector3(0.8, bridge_y + 0.24, 0.3))
	# fighter on left cliff ledge beside tower
	spots.append(Vector3(lx + 0.1, left_top, 1.0))
	_spawn_crate(ctx, 0.0, 0.0, 1.4, 0.7)
	_place_fighters(ctx, spots, clampi(fig_count, 5, 7))

# ─────────────────────────────────────────────────────────────────────────────
# NEW 4: Tiered Cistern Compound — front iron blast gate, tiered guardhouse,
# twin elevated cistern towers on tall columns behind.
# ─────────────────────────────────────────────────────────────────────────────
static func _build_tiered_cistern_compound(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int, boss: bool = false) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Front fortified gate wall with iron blast gate in the middle
	_spawn_block(ctx, accent_mat, Vector3(8.6, 0.3, 2.6), Vector3(0.0, 0.15, 0.0), false, slab)
	var base := 0.3
	var gate_h := 1.8
	_spawn_block(ctx, wall_mat, Vector3(1.3, gate_h, 2.2), Vector3(-3.5, base + gate_h * 0.5, 0.1), true)
	_spawn_block(ctx, wall_mat, Vector3(1.3, gate_h, 2.2), Vector3(3.5, base + gate_h * 0.5, 0.1), true)
	_spawn_iron_gate(ctx, 0.0, base, 2.2, gate_h, 0.95)
	_spawn_block(ctx, wall_mat, Vector3(2.2, gate_h, 0.35), Vector3(0.0, base + gate_h * 0.5, -1.0), true)
	spots.append(Vector3(-1.6, base, -0.2))
	spots.append(Vector3(1.6, base, -0.2))
	var deck := base + gate_h
	_spawn_block(ctx, accent_mat, Vector3(8.8, 0.32, 2.6), Vector3(0.0, deck + 0.16, 0.0), false, slab)
	var d1 := deck + 0.32

	# Front tiered guardhouse on the left of the deck, columns on the right
	var gh := 1.7
	_spawn_block(ctx, wall_mat, Vector3(0.45, gh, 1.9), Vector3(-3.3, d1 + gh * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(0.45, gh, 1.9), Vector3(-1.3, d1 + gh * 0.5, 0.0), true)
	_spawn_window_wall(ctx, wall_mat, -2.3, d1, 1.6, gh, 0.24, 0.9, 0.9)
	spots.append(Vector3(-2.3, d1, -0.2))
	_spawn_block(ctx, accent_mat, Vector3(2.9, 0.28, 2.2), Vector3(-2.3, d1 + gh + 0.14, 0.0), false, slab)
	spots.append(Vector3(-2.3, d1 + gh + 0.28, -0.1))

	# Twin elevated cistern towers behind/right on tall columns
	for i in range(2):
		var cx := 0.9 + float(i) * 2.5
		var col_h := 2.3 + float(i) * 0.9
		_spawn_block(ctx, wall_mat, Vector3(0.55, col_h, 0.55), Vector3(cx - 0.55, d1 + col_h * 0.5, -0.1), true)
		_spawn_block(ctx, wall_mat, Vector3(0.55, col_h, 0.55), Vector3(cx + 0.55, d1 + col_h * 0.5, -0.1), true)
		var plat := d1 + col_h
		_spawn_block(ctx, accent_mat, Vector3(2.2, 0.28, 2.2), Vector3(cx, plat + 0.14, -0.1), false, slab)
		_spawn_cistern(ctx, cx, plat + 0.28, 0.78, 1.25)
		spots.append(Vector3(cx + (0.85 if i == 1 else -0.85), d1, 0.2))
	_spawn_ladder(ctx, -4.4, 0.0, 1.3, d1)
	_spawn_banner(ctx, Vector3(3.5, base + 0.9, 1.25), null)	# banner
	if boss:
		_place_fighters(ctx, spots, clampi(fig_count, 5, 8), Vector3(-2.3, d1 + gh + 0.28, -0.1))
	else:
		_place_fighters(ctx, spots, clampi(fig_count, 5, 7))

# ─────────────────────────────────────────────────────────────────────────────
# NEW 5: High-Rise Partition Scaffold — 5-story brick-pillar scaffold with interior
# stairs, concealing timber partition walls and fighters tucked behind cover.
# ─────────────────────────────────────────────────────────────────────────────
static func _build_highrise_partition_scaffold(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int, boss: bool = false) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	var cols := [-3.6, -1.2, 1.2, 3.6]
	var story := 1.8
	var slab_t := 0.28
	var y := 0.0
	var floors: Array[float] = []
	for st in range(5):
		for ci in range(cols.size()):
			var cx: float = cols[ci]
			# outer columns are stout brick piers, inner ones lighter
			var cw := 0.62 if (ci == 0 or ci == 3) else 0.5
			_spawn_block(ctx, wall_mat, Vector3(cw, story, cw + 1.2), Vector3(cx, y + story * 0.5, -0.1), true)
		y += story
		var w := 8.4 if st < 4 else 8.8
		_spawn_block(ctx, accent_mat, Vector3(w, slab_t, 2.4), Vector3(0.0, y + slab_t * 0.5, 0.0), false, slab)
		y += slab_t
		floors.append(y)
		# concealing partition walls / cover on alternating bays
		var fy := y
		if st == 0:
			_spawn_block(ctx, "wood", Vector3(1.9, 1.35, 0.18), Vector3(-2.4, fy + 0.675, 0.75), false, "beam_wood")
			_spawn_block(ctx, "wood", Vector3(1.9, 1.35, 0.18), Vector3(2.4, fy + 0.675, 0.75), false, "beam_wood")
			spots.append(Vector3(-2.4, fy, -0.35))
			spots.append(Vector3(2.4, fy, -0.35))
			spots.append(Vector3(0.0, fy, -0.2))
		elif st == 1:
			_spawn_block(ctx, wall_mat, Vector3(1.6, 1.2, 0.4), Vector3(0.0, fy + 0.6, 0.8), false)
			_spawn_block(ctx, "wood", Vector3(1.7, 1.35, 0.18), Vector3(-2.4, fy + 0.675, 0.75), false, "beam_wood")
			spots.append(Vector3(-2.4, fy, -0.35))
			spots.append(Vector3(0.0, fy, -0.3))
			spots.append(Vector3(2.4, fy, -0.1))
		elif st == 2:
			_spawn_window_wall(ctx, wall_mat, 2.4, fy, 1.9, 1.45, 0.26, 0.8, 0.85)
			_spawn_block(ctx, "wood", Vector3(1.9, 1.35, 0.18), Vector3(-2.4, fy + 0.675, 0.75), false, "beam_wood")
			spots.append(Vector3(2.4, fy, -0.35))
			spots.append(Vector3(-2.4, fy, -0.35))
		elif st == 3:
			_spawn_block(ctx, "wood", Vector3(2.0, 1.35, 0.18), Vector3(0.0, fy + 0.675, 0.75), false, "beam_wood")
			spots.append(Vector3(0.0, fy, -0.35))
			spots.append(Vector3(-2.5, fy, -0.1))
			spots.append(Vector3(2.5, fy, -0.1))
		else:
			_spawn_merlon(ctx, wall_mat, -3.2, fy, 0.9, 1.4)
			_spawn_merlon(ctx, wall_mat, 3.2, fy, 0.9, 1.4)
			spots.append(Vector3(-1.2, fy, -0.1))
			spots.append(Vector3(1.2, fy, -0.1))
	# Interior stairs (stepped blocks) between ground and first floor, visual only support-safe on ground
	for i in range(4):
		var sh := 0.42 * float(i + 1)
		_spawn_block(ctx, "wood", Vector3(0.5, sh, 0.9), Vector3(-0.75 + float(i) * 0.5, sh * 0.5, -0.55), false, "beam_wood")
	# Front blast gates flanking the scaffold
	_spawn_iron_gate(ctx, -4.9, 0.0, 1.3, 3.2, 0.9)
	_spawn_iron_gate(ctx, 4.9, 0.0, 1.3, 3.2, 0.9)
	_spawn_ladder(ctx, 0.0, 0.0, 1.25, floors[0])
	spots.append(Vector3(0.0, 0.0, 0.35))
	if boss:
		_place_fighters(ctx, spots, clampi(fig_count, 7, 10), Vector3(0.0, floors[4], -0.1))
	else:
		_place_fighters(ctx, spots, clampi(fig_count, 6, 9))

# ─────────────────────────────────────────────────────────────────────────────
# NEW 6: Enclosed Desert Compound — asymmetric multi-room walled compound with
# stone + timber walls, shuttered windows and a rooftop parapet balcony.
# ─────────────────────────────────────────────────────────────────────────────
static func _build_enclosed_desert_compound(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int, boss: bool = false) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Ground floor room (left-heavy), stone
	var h := 1.8
	_spawn_block(ctx, accent_mat, Vector3(7.6, 0.26, 2.5), Vector3(-0.4, 0.13, 0.0), false, slab)
	var g := 0.26
	_spawn_block(ctx, wall_mat, Vector3(0.5, h, 2.3), Vector3(-3.9, g + h * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(0.5, h, 2.3), Vector3(0.6, g + h * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(4.0, h, 0.3), Vector3(-1.65, g + h * 0.5, -1.0), true)
	_spawn_window_wall(ctx, wall_mat, -2.7, g, 1.9, h, 0.26, 0.8, 1.0)
	_spawn_window_wall(ctx, "wood", -0.6, g, 1.9, h, 0.22, 0.8, 1.0)
	spots.append(Vector3(-2.7, g, -0.3))
	spots.append(Vector3(-0.6, g, -0.3))
	# Right ground annex: timber room with door
	_spawn_block(ctx, "wood", Vector3(0.36, h, 2.1), Vector3(3.1, g + h * 0.5, 0.0), true)
	_spawn_block(ctx, "wood", Vector3(2.2, h, 0.22), Vector3(1.85, g + h * 0.5, 0.95), false, "beam_wood")
	spots.append(Vector3(1.9, g, -0.3))
	var d1 := g + h
	_spawn_block(ctx, accent_mat, Vector3(8.0, 0.28, 2.6), Vector3(-0.2, d1 + 0.14, 0.0), false, slab)
	var f1 := d1 + 0.28

	# Second story: enclosed timber/stone rooms shifted right
	_spawn_block(ctx, "wood", Vector3(0.36, h, 2.1), Vector3(-2.6, f1 + h * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(0.46, h, 2.2), Vector3(0.2, f1 + h * 0.5, 0.0), true)
	_spawn_block(ctx, "wood", Vector3(0.36, h, 2.1), Vector3(3.0, f1 + h * 0.5, 0.0), true)
	_spawn_block(ctx, "wood", Vector3(5.6, h, 0.24), Vector3(0.2, f1 + h * 0.5, -1.0), false, "beam_wood")
	_spawn_window_wall(ctx, "wood", -1.2, f1, 2.2, h, 0.2, 1.0, 0.95)
	_spawn_window_wall(ctx, wall_mat, 1.6, f1, 2.2, h, 0.24, 1.0, 0.95)
	spots.append(Vector3(-1.2, f1, -0.3))
	spots.append(Vector3(1.6, f1, -0.3))
	# Left balcony
	_spawn_railing(ctx, -3.4, f1, 1.05, 1.2)
	spots.append(Vector3(-3.35, f1, 0.1))
	var d2 := f1 + h
	_spawn_block(ctx, accent_mat, Vector3(6.4, 0.28, 2.5), Vector3(0.3, d2 + 0.14, 0.0), false, slab)
	var f2 := d2 + 0.28

	# Rooftop room with pitched-look cap + parapet balcony
	_spawn_block(ctx, wall_mat, Vector3(0.44, h, 2.1), Vector3(-0.9, f2 + h * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(0.44, h, 2.1), Vector3(1.9, f2 + h * 0.5, 0.0), true)
	_spawn_window_wall(ctx, "wood", 0.5, f2, 2.4, h, 0.2, 1.0, 0.95)
	spots.append(Vector3(0.5, f2, -0.3))
	_spawn_railing(ctx, 2.9, f2, 1.05, 1.1)
	spots.append(Vector3(2.9, f2, 0.0))
	var top := f2 + h
	_spawn_block(ctx, _tier_roof_mat(ctx, accent_mat), Vector3(3.8, 0.34, 2.5), Vector3(0.5, top + 0.17, 0.0), false, slab)
	_spawn_block(ctx, _tier_roof_mat(ctx, wall_mat), Vector3(2.6, 0.36, 2.2), Vector3(0.5, top + 0.34 + 0.18, 0.0), false)
	_spawn_ladder(ctx, -4.6, 0.0, 1.3, f1)
	_spawn_crate(ctx, 4.4, 0.0, 1.0, 0.72)
	if boss:
		_place_fighters(ctx, spots, clampi(fig_count, 6, 9), Vector3(0.5, f2, -0.3))
	else:
		_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

# ─────────────────────────────────────────────────────────────────────────────
# NEW 7: Cliff Canyon Outpost — sheer canyon cliff on the left, multi-story outpost
# anchored into the rock with brackets and diagonal knee-braces, brick cover
# parapets and an enclosed upper watch room.
# ─────────────────────────────────────────────────────────────────────────────
static func _build_cliff_canyon_outpost(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	var cliff_mat := "sandstone" if int(ctx.get("tier", 0)) < 5 else wall_mat

	# RIGHT BANK: Stepped sandstone cliff strata (5 individually simulated stacked courses, NO giant monolith!)
	var cx_r := 4.75
	var c0 := _spawn_block(ctx, cliff_mat, Vector3(2.5, 1.55, 3.0), Vector3(cx_r, 0.775, -0.15), true)
	var c1 := _spawn_block(ctx, cliff_mat, Vector3(2.3, 1.55, 2.85), Vector3(cx_r + 0.08, 1.55 + 0.775, -0.18), true)
	var c2 := _spawn_block(ctx, cliff_mat, Vector3(2.1, 1.55, 2.7), Vector3(cx_r + 0.14, 3.10 + 0.775, -0.22), true)
	var c3 := _spawn_block(ctx, cliff_mat, Vector3(1.85, 1.50, 2.5), Vector3(cx_r + 0.22, 4.65 + 0.75, -0.26), true)
	_spawn_block(ctx, accent_mat, Vector3(2.15, 0.28, 2.55), Vector3(cx_r + 0.20, 6.15 + 0.14, -0.26), false, slab)
	_spawn_merlon(ctx, wall_mat, cx_r + 0.20, 6.43, 0.75, 1.45)
	spots.append(Vector3(cx_r + 0.15, 6.43, -0.25))

	# LEFT BANK: Wide low fortified sandstone bunker platform (2 stories, flat battlement roof)
	var lx := -3.85
	var bh1 := 1.60
	_spawn_block(ctx, cliff_mat, Vector3(1.45, bh1, 2.6), Vector3(lx - 1.15, bh1 * 0.5, -0.1), true)
	_spawn_block(ctx, cliff_mat, Vector3(1.45, bh1, 2.6), Vector3(lx + 1.15, bh1 * 0.5, -0.1), true)
	_spawn_block(ctx, accent_mat, Vector3(4.15, 0.30, 2.65), Vector3(lx, bh1 + 0.15, -0.1), false, slab)
	var lfy1 := bh1 + 0.30
	_spawn_block(ctx, wall_mat, Vector3(1.35, 0.90, 0.42), Vector3(lx - 0.95, lfy1 + 0.45, 0.95), false)
	_spawn_sandbag(ctx, lx + 0.85, lfy1, 0.92, 1.45)
	spots.append(Vector3(lx - 0.85, lfy1, -0.2))
	spots.append(Vector3(lx + 0.85, lfy1, -0.2))

	# CENTER GORGE: Elevated timber trestle bridge + central 2-story watch-loft spanning x = -1.7 .. +3.5
	var slab_t := 0.26
	var d1_y := 1.90
	var d2_y := 3.95
	# Central canyon trestle timber posts carrying the bridge span
	for px in [-1.55, 0.85, 3.05]:
		_spawn_block(ctx, "wood", Vector3(0.36, d1_y, 0.36), Vector3(px, d1_y * 0.5, -0.72), true)
		_spawn_block(ctx, "wood", Vector3(0.36, d1_y, 0.36), Vector3(px, d1_y * 0.5, 0.72), true)
	# Steel anchor bracket + diagonal knee-brace bolted into the right sandstone cliff strata
	var br0 := _spawn_kneebrace(ctx, 2.95, d1_y - 1.40, 0.65, 1.40, false)
	br0.set_meta("anchored", true)
	br0.set_meta("anchor_host", c0)
	var bk0 := _spawn_block(ctx, "steel", Vector3(0.22, 0.62, 1.45), Vector3(3.45, d1_y - 0.31, -0.15), false)
	bk0.set_meta("anchored", true)
	bk0.set_meta("anchor_host", c0)
	# Lower canyon trestle deck
	_spawn_block(ctx, "wood", Vector3(5.30, slab_t, 2.25), Vector3(0.85, d1_y + slab_t * 0.5, 0.0), false, "beam_wood")
	var df1 := d1_y + slab_t
	_spawn_railing(ctx, 0.85, df1, 0.95, 3.6)
	spots.append(Vector3(-0.35, df1, -0.15))
	spots.append(Vector3(1.95, df1, -0.15))

	# Upper central watch-loft sitting over the canyon center (x = -0.9 .. +3.5)
	var post2_h := d2_y - df1
	for px2 in [-0.75, 1.15, 3.05]:
		_spawn_block(ctx, "wood", Vector3(0.36, post2_h, 0.36), Vector3(px2, df1 + post2_h * 0.5, -0.70), true)
		_spawn_block(ctx, "wood", Vector3(0.36, post2_h, 0.36), Vector3(px2, df1 + post2_h * 0.5, 0.70), true)
	var br1 := _spawn_kneebrace(ctx, 3.00, d2_y - 1.45, 0.65, 1.45, false)
	br1.set_meta("anchored", true)
	br1.set_meta("anchor_host", c2)
	var bk1 := _spawn_block(ctx, "steel", Vector3(0.22, 0.62, 1.45), Vector3(3.55, d2_y - 0.31, -0.20), false)
	bk1.set_meta("anchored", true)
	bk1.set_meta("anchor_host", c2)
	_spawn_block(ctx, "wood", Vector3(4.65, slab_t, 2.20), Vector3(1.25, d2_y + slab_t * 0.5, 0.0), false, "beam_wood")
	var df2 := d2_y + slab_t
	# Enclosed watch room perched atop the center bridge
	var rh := 1.65
	_spawn_block(ctx, wall_mat, Vector3(0.38, rh, 1.95), Vector3(-0.35, df2 + rh * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(0.38, rh, 1.95), Vector3(2.35, df2 + rh * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(2.32, rh, 0.26), Vector3(1.00, df2 + rh * 0.5, -0.88), true)
	_spawn_window_wall(ctx, wall_mat, 1.00, df2, 2.32, rh, 0.22, 1.15, 0.88)
	spots.append(Vector3(1.00, df2, -0.25))
	var ry := df2 + rh
	_spawn_block(ctx, accent_mat, Vector3(3.35, 0.28, 2.30), Vector3(1.00, ry + 0.14, 0.0), false, slab)
	spots.append(Vector3(1.00, ry + 0.28, 0.0))

	_spawn_ladder(ctx, 1.85, 0.0, 1.18, df1)
	_spawn_barrel(ctx, -0.35, 0.0, 0.90)
	_spawn_crate(ctx, 0.85, 0.0, 0.85, 0.72)
	spots.append(Vector3(-3.85, 0.0, 0.55))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

# ─────────────────────────────────────────────────────────────────────────────
# 8 ADDITIONAL DISTINCT ARCHETYPES (ensuring zero repeats within 30 levels!)
# ─────────────────────────────────────────────────────────────────────────────

static func _build_central_spire_keep(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Wide 2-story stepped base flanking a tall central 5-story segmented spire
	var h1 := 1.60
	for px in [-4.4, -2.0, 2.0, 4.4]:
		_spawn_block(ctx, wall_mat, Vector3(1.15, h1, 2.2), Vector3(px, h1 * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(4.1, 0.30, 2.4), Vector3(-3.2, h1 + 0.15, 0.0), false, slab)
	_spawn_block(ctx, accent_mat, Vector3(4.1, 0.30, 2.4), Vector3(3.2, h1 + 0.15, 0.0), false, slab)
	_spawn_block(ctx, accent_mat, Vector3(3.2, 0.30, 2.4), Vector3(0.0, h1 + 0.15, 0.0), false, slab)
	var y1 := h1 + 0.30
	_spawn_sandbag(ctx, -3.5, y1, 0.85, 1.5)
	_spawn_sandbag(ctx, 3.5, y1, 0.85, 1.5)
	spots.append(Vector3(-3.5, y1, -0.15))
	spots.append(Vector3(3.5, y1, -0.15))
	# Central segmented spire (4 upper stories)
	var y := y1
	var spire_widths := [2.5, 2.1, 1.75]
	for sw in spire_widths:
		var sh := 1.50
		_spawn_block(ctx, wall_mat, Vector3(sw * 0.45, sh, 2.0), Vector3(-sw * 0.28, y + sh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(sw * 0.45, sh, 2.0), Vector3(sw * 0.28, y + sh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(sw + 0.45, 0.28, 2.25), Vector3(0.0, y + sh + 0.14, 0.0), false, slab)
		y += sh + 0.28
		spots.append(Vector3(0.0, y, -0.15))
	_spawn_merlon(ctx, wall_mat, 0.0, y, 0.85, 1.5)
	_spawn_barrel(ctx, 0.0, 0.0, 0.85)
	spots.append(Vector3(-1.2, 0.0, 0.4))
	spots.append(Vector3(1.2, 0.0, 0.4))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_asymmetric_aqueduct_fort(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# 3-arch masonry aqueduct spanning left-to-right + tall 4-story gate tower on far RIGHT
	var ah := 1.85
	for px in [-5.0, -2.0, 1.0, 4.0]:
		_spawn_block(ctx, wall_mat, Vector3(1.10, ah, 2.2), Vector3(px, ah * 0.5, 0.0), true)
	for cx in [-3.5, -0.5, 2.5]:
		_spawn_block(ctx, accent_mat, Vector3(3.15, 0.34, 2.35), Vector3(cx, ah + 0.17, 0.0), false, slab)
	var y1 := ah + 0.34
	# Open upper timber catwalk on the left two arches
	_spawn_railing(ctx, -3.5, y1, 0.90, 2.4)
	_spawn_railing(ctx, -0.5, y1, 0.90, 2.4)
	spots.append(Vector3(-3.5, y1, -0.15))
	spots.append(Vector3(-0.5, y1, -0.15))
	# Tall 3-story tower perched ONLY on the far-right piers (x = 1.0 .. 4.0)
	var ty := y1
	for s in range(3):
		var sh := 1.45
		_spawn_block(ctx, wall_mat, Vector3(0.55, sh, 2.0), Vector3(1.35, ty + sh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.55, sh, 2.0), Vector3(3.85, ty + sh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(3.40, 0.28, 2.30), Vector3(2.60, ty + sh + 0.14, 0.0), false, slab)
		ty += sh + 0.28
		spots.append(Vector3(2.60, ty, -0.15))
	_spawn_merlon(ctx, wall_mat, 2.60, ty, 0.88, 1.8)
	_spawn_barrel(ctx, -3.5, 0.0, 0.7)
	_spawn_crate(ctx, -0.5, 0.0, 0.7, 0.75)
	spots.append(Vector3(2.5, 0.0, 0.5))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_hanging_valley_monastery(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Twin outer masonry bastions supporting a high central 2-story suspended timber hall
	var bh := 1.75
	for side in [-1.0, 1.0]:
		var bx: float = float(side) * 4.4
		_spawn_block(ctx, wall_mat, Vector3(2.2, bh, 2.4), Vector3(bx, bh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(2.5, 0.30, 2.55), Vector3(bx, bh + 0.15, 0.0), false, slab)
		_spawn_sandbag(ctx, bx, bh + 0.30, 0.90, 1.55)
		spots.append(Vector3(bx, bh + 0.30, -0.15))
	# Tall timber stilts in the center carrying the elevated hall
	var hy := 2.95
	for px in [-2.6, 0.0, 2.6]:
		_spawn_block(ctx, "wood", Vector3(0.40, hy, 0.40), Vector3(px, hy * 0.5, -0.75), true)
		_spawn_block(ctx, "wood", Vector3(0.40, hy, 0.40), Vector3(px, hy * 0.5, 0.75), true)
	_spawn_block(ctx, "wood", Vector3(6.8, 0.30, 2.3), Vector3(0.0, hy + 0.15, 0.0), false, "beam_wood")
	var fy1 := hy + 0.30
	spots.append(Vector3(-1.5, fy1, -0.15))
	spots.append(Vector3(1.5, fy1, -0.15))
	# Upper sanctuary deck above the suspended hall
	var sh := 1.55
	for px2 in [-2.4, 2.4]:
		_spawn_block(ctx, wall_mat, Vector3(0.48, sh, 2.0), Vector3(px2, fy1 + sh * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(5.6, 0.30, 2.35), Vector3(0.0, fy1 + sh + 0.15, 0.0), false, slab)
	var fy2 := fy1 + sh + 0.30
	_spawn_railing(ctx, 0.0, fy2, 0.90, 3.8)
	spots.append(Vector3(0.0, fy2, -0.15))
	_spawn_barrel(ctx, -1.2, 0.0, 0.75)
	_spawn_barrel(ctx, 1.2, 0.0, 0.75)
	spots.append(Vector3(0.0, 0.0, 0.45))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_stepped_amphitheater_wall(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Ascending 4-tier staircase rising steadily from far left (1 story) to far right (4 stories)
	var cols := [
		{"x": -4.2, "stories": 1},
		{"x": -1.4, "stories": 2},
		{"x": 1.4, "stories": 3},
		{"x": 4.2, "stories": 4},
	]
	for col in cols:
		var cx: float = col["x"]
		var st: int = col["stories"]
		var y := 0.0
		for s in range(st):
			var h := 1.48
			_spawn_block(ctx, wall_mat, Vector3(0.65, h, 2.15), Vector3(cx - 0.85, y + h * 0.5, 0.0), true)
			_spawn_block(ctx, wall_mat, Vector3(0.65, h, 2.15), Vector3(cx + 0.85, y + h * 0.5, 0.0), true)
			_spawn_block(ctx, accent_mat, Vector3(2.65, 0.28, 2.35), Vector3(cx, y + h + 0.14, 0.0), false, slab)
			y += h + 0.28
			if s == st - 1 or (st >= 3 and s == st - 2):
				spots.append(Vector3(cx, y, -0.15))
		_spawn_merlon(ctx, wall_mat, cx, y, 0.88, 1.55)
	_spawn_crate(ctx, -4.2, 0.0, 0.85, 0.72)
	_spawn_barrel(ctx, -1.4, 0.0, 0.85)
	spots.append(Vector3(1.4, 0.0, 0.5))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_grand_bazaar_colonnade(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Full-width 5-pillar ground colonnade carrying a continuous masonry entablature,
	# topped by two asymmetric offset pavilions (tall left, mid right)
	var h1 := 1.70
	for px in [-4.8, -2.4, 0.0, 2.4, 4.8]:
		_spawn_block(ctx, wall_mat, Vector3(0.85, h1, 2.15), Vector3(px, h1 * 0.5, 0.0), true)
	for cx in [-3.6, -1.2, 1.2, 3.6]:
		_spawn_block(ctx, accent_mat, Vector3(2.50, 0.30, 2.35), Vector3(cx, h1 + 0.15, 0.0), false, slab)
	var y1 := h1 + 0.30
	spots.append(Vector3(0.0, y1, -0.15))
	# Tall 3-story pavilion on LEFT (x = -3.4)
	var ly := y1
	for _s in range(2):
		var sh := 1.48
		_spawn_block(ctx, wall_mat, Vector3(0.55, sh, 2.0), Vector3(-4.5, ly + sh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.55, sh, 2.0), Vector3(-2.3, ly + sh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(3.0, 0.28, 2.3), Vector3(-3.4, ly + sh + 0.14, 0.0), false, slab)
		ly += sh + 0.28
		spots.append(Vector3(-3.4, ly, -0.15))
	_spawn_merlon(ctx, wall_mat, -3.4, ly, 0.85, 1.6)
	# Compact 1-story timber watch pavilion on RIGHT (x = +2.8)
	var rh := 1.50
	_spawn_block(ctx, "wood", Vector3(0.38, rh, 1.9), Vector3(1.6, y1 + rh * 0.5, 0.0), true)
	_spawn_block(ctx, "wood", Vector3(0.38, rh, 1.9), Vector3(4.0, y1 + rh * 0.5, 0.0), true)
	_spawn_block(ctx, "wood", Vector3(3.1, 0.26, 2.2), Vector3(2.8, y1 + rh + 0.13, 0.0), false, "beam_wood")
	spots.append(Vector3(2.8, y1 + rh + 0.26, -0.15))
	spots.append(Vector3(2.8, y1, -0.15))
	_spawn_barrel(ctx, -1.2, 0.0, 0.85)
	_spawn_crate(ctx, 1.2, 0.0, 0.85, 0.72)
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_oasis_watertower_citadel(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Central elevated water-tower cistern on 4-story frame, low bunker left, timber watch scaffold right
	var h1 := 1.65
	for px in [-1.8, 0.4]:
		_spawn_block(ctx, wall_mat, Vector3(0.65, h1, 2.1), Vector3(px, h1 * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(3.1, 0.30, 2.35), Vector3(-0.7, h1 + 0.15, 0.0), false, slab)
	var y := h1 + 0.30
	for _s in range(2):
		var sh := 1.45
		_spawn_block(ctx, "wood", Vector3(0.38, sh, 1.9), Vector3(-1.7, y + sh * 0.5, 0.0), true)
		_spawn_block(ctx, "wood", Vector3(0.38, sh, 1.9), Vector3(0.3, y + sh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(2.8, 0.28, 2.25), Vector3(-0.7, y + sh + 0.14, 0.0), false, slab)
		y += sh + 0.28
		spots.append(Vector3(-0.7, y, -0.15))
	_spawn_cistern(ctx, -0.7, y, 0.95, 1.35)
	# Left low supply bastion
	_spawn_block(ctx, wall_mat, Vector3(2.1, 1.45, 2.2), Vector3(-4.4, 0.725, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(2.4, 0.28, 2.4), Vector3(-4.4, 1.59, 0.0), false, slab)
	_spawn_sandbag(ctx, -4.4, 1.73, 0.85, 1.5)
	spots.append(Vector3(-4.4, 1.73, -0.15))
	# Right 3-story timber watch scaffold
	var ry := 0.0
	for _r in range(3):
		var rh := 1.50
		_spawn_block(ctx, "wood", Vector3(0.36, rh, 1.95), Vector3(2.5, ry + rh * 0.5, 0.0), true)
		_spawn_block(ctx, "wood", Vector3(0.36, rh, 1.95), Vector3(4.9, ry + rh * 0.5, 0.0), true)
		_spawn_block(ctx, "wood", Vector3(3.0, 0.26, 2.2), Vector3(3.7, ry + rh + 0.13, 0.0), false, "beam_wood")
		ry += rh + 0.26
		spots.append(Vector3(3.7, ry, -0.15))
	_spawn_railing(ctx, 3.7, ry, 0.88, 2.2)
	_spawn_barrel(ctx, 1.4, 0.0, 0.85)
	spots.append(Vector3(-0.7, 0.0, 0.5))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_desert_lighthouse_bastion(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Massive 5-story segmented stepped beacon tower on far LEFT + ground curtain wall + 2-story depot RIGHT
	var lx := -4.0
	var ly := 0.0
	var tiers := [
		{"w": 2.8, "h": 1.55},
		{"w": 2.5, "h": 1.50},
		{"w": 2.2, "h": 1.45},
		{"w": 1.9, "h": 1.45},
	]
	for t in tiers:
		var tw: float = t["w"]
		var th: float = t["h"]
		_spawn_block(ctx, wall_mat, Vector3(tw * 0.46, th, 2.2), Vector3(lx - tw * 0.26, ly + th * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(tw * 0.46, th, 2.2), Vector3(lx + tw * 0.26, ly + th * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(tw + 0.35, 0.28, 2.4), Vector3(lx, ly + th + 0.14, 0.0), false, slab)
		ly += th + 0.28
		if tw <= 2.2:
			spots.append(Vector3(lx, ly, -0.15))
	_spawn_merlon(ctx, wall_mat, lx, ly, 0.88, 1.55)
	# Ground-level fortified curtain wall connecting left lighthouse to right depot
	_spawn_block(ctx, wall_mat, Vector3(4.2, 1.45, 1.85), Vector3(0.0, 0.725, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(4.5, 0.28, 2.15), Vector3(0.0, 1.59, 0.0), false, slab)
	_spawn_sandbag(ctx, 0.0, 1.73, 0.75, 1.8)
	spots.append(Vector3(0.0, 1.73, -0.15))
	# Compact 2-story ammo depot on far RIGHT
	var rx := 4.1
	var ry := 0.0
	for _s in range(2):
		var rh := 1.55
		_spawn_block(ctx, wall_mat, Vector3(0.65, rh, 2.1), Vector3(rx - 0.95, ry + rh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.65, rh, 2.1), Vector3(rx + 0.95, ry + rh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(2.85, 0.28, 2.3), Vector3(rx, ry + rh + 0.14, 0.0), false, slab)
		ry += rh + 0.28
		spots.append(Vector3(rx, ry, -0.15))
	_spawn_barrel(ctx, rx, 0.0, 0.65)
	_spawn_crate(ctx, -1.6, 0.0, 1.15, 0.72)
	spots.append(Vector3(1.6, 0.0, 1.05))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func _build_citadel_gate_barbican(ctx: Dictionary, wall_mat: String, _beam_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Tall twin-pier central gatehouse (4 stories with central portal) flanked by low outer wing walls
	var h1 := 1.75
	_spawn_block(ctx, wall_mat, Vector3(1.35, h1, 2.35), Vector3(-1.65, h1 * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(1.35, h1, 2.35), Vector3(1.65, h1 * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(5.0, 0.34, 2.55), Vector3(0.0, h1 + 0.17, 0.0), false, slab)
	var y := h1 + 0.34
	spots.append(Vector3(0.0, y, -0.15))
	# Two more upper gatehouse stories
	for s in range(2):
		var sh := 1.50
		var dx := 1.55 - float(s) * 0.22
		_spawn_block(ctx, wall_mat, Vector3(0.95, sh, 2.15), Vector3(-dx, y + sh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.95, sh, 2.15), Vector3(dx, y + sh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(dx * 2.0 + 1.45, 0.30, 2.35), Vector3(0.0, y + sh + 0.15, 0.0), false, slab)
		y += sh + 0.30
		spots.append(Vector3(0.0, y, -0.15))
	_spawn_merlon(ctx, wall_mat, -0.9, y, 0.88, 1.35)
	_spawn_merlon(ctx, wall_mat, 0.9, y, 0.88, 1.35)
	# Low outer flanking bastions (left & right)
	for side in [-1.0, 1.0]:
		var fx: float = float(side) * 4.7
		_spawn_block(ctx, wall_mat, Vector3(2.1, 1.35, 2.1), Vector3(fx, 0.675, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(2.35, 0.26, 2.3), Vector3(fx, 1.48, 0.0), false, slab)
		_spawn_sandbag(ctx, fx, 1.61, 0.82, 1.45)
		spots.append(Vector3(fx, 1.61, -0.15))
	_spawn_barrel(ctx, 0.0, 0.0, 0.55)
	spots.append(Vector3(-3.2, 0.0, 0.5))
	spots.append(Vector3(3.2, 0.0, 0.5))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 8))

static func shot_budget_for(lv: int, figs: int, bp: String, boss: bool) -> int:
	var complex := bp in ["highrise_partition_scaffold", "stepped_five_story_citadel", "tall_scaffolding_keep", "twin_high_towers_lintel", "cliff_canyon_outpost", "enclosed_desert_compound", "tiered_cistern_compound", "fortified_bunker_keep"]
	var needed := int(ceil(float(figs) * 0.55)) + (2 if complex else 1)
	var budget := needed + 2
	if lv <= 4:
		budget = clampi(budget, 4, 6)
	elif boss or figs >= 9 or complex and figs >= 8:
		budget = clampi(budget, 7, 11)
	else:
		budget = clampi(budget, 5, 8)
	# Later fortified pieces take repeated hits; give a modest allowance while
	# keeping weapon upgrades valuable.
	var tier := ribat_tier_index(lv)
	if tier >= 2:
		budget += mini(4, tier)
	return budget


# ─────────────────────────────────────────────────────────────────────────────
# v0.15.4 hybrid 300-unique-levels: every level carries a deterministic
# layout_spec in data/levels.json (family + crown/wing variations, or a bespoke
# boss citadel spec). Ornaments are placed on free roof surfaces found by
# scanning the already-built, settled geometry, so the base structure stays stable.
# ─────────────────────────────────────────────────────────────────────────────

# Front-flank bastions: a left and a right desert bastion standing on the sand in
# front of the ribat. Their heights / roof styles come from layout_spec
# (flank_left, flank_right) and give every level a distinct, non-mirrorable silhouette.
static func _build_flank_bastion(ctx: Dictionary, side: float, code: int, wall_mat: String, accent_mat: String) -> void:
	if code <= 0:
		return
	var x := side * 5.3
	var z := 2.7
	var stories := 1 + (code - 1) % 4          # 1..4
	var roof := int((code - 1) / 4) % 6         # roof / cap style
	var w := 1.35
	_orn(ctx, accent_mat, Vector3(w + 0.25, 0.24, w + 0.25), Vector3(x, 0.12, z), _slab_model(wall_mat))
	var y := 0.24
	for s in range(stories):
		var h := 1.15
		if s == 0:
			_orn(ctx, wall_mat, Vector3(w, h, w), Vector3(x, y + h * 0.5, z), "", true)
		else:
			# upper stories: enclosed room with a window slit facing the camera
			_orn(ctx, wall_mat, Vector3(0.22, h, w - 0.1), Vector3(x - w * 0.5 + 0.11, y + h * 0.5, z), "", true)
			_orn(ctx, wall_mat, Vector3(0.22, h, w - 0.1), Vector3(x + w * 0.5 - 0.11, y + h * 0.5, z), "", true)
			_orn(ctx, wall_mat, Vector3(w - 0.44, h, 0.2), Vector3(x, y + h * 0.5, z - w * 0.5 + 0.1), "", true)
			_orn(ctx, wall_mat, Vector3(w - 0.44, h * 0.35, 0.18), Vector3(x, y + h * 0.175, z + w * 0.5 - 0.09))
			var lintel := _orn(ctx, wall_mat, Vector3(w - 0.44, h * 0.2, 0.18), Vector3(x, y + h - h * 0.1, z + w * 0.5 - 0.09))
			lintel.set_meta("lintel", true)
		y += h
		if s < stories - 1:
			_orn(ctx, accent_mat, Vector3(w + 0.2, 0.18, w + 0.2), Vector3(x, y + 0.09, z), _slab_model(wall_mat))
			y += 0.18
	_orn(ctx, accent_mat, Vector3(w + 0.3, 0.2, w + 0.3), Vector3(x, y + 0.1, z), _slab_model(wall_mat))
	y += 0.2
	match roof:
		0:
			_orn(ctx, wall_mat, Vector3(0.5, 0.55, 0.4), Vector3(x - 0.38, y + 0.275, z + 0.4), "mudbrick_merlon")
			_orn(ctx, wall_mat, Vector3(0.5, 0.55, 0.4), Vector3(x + 0.38, y + 0.275, z + 0.4), "mudbrick_merlon")
		1:
			_orn(ctx, wall_mat, Vector3(1.0, 0.45, 1.0), Vector3(x, y + 0.225, z))
			_orn(ctx, accent_mat, Vector3(0.6, 0.35, 0.6), Vector3(x, y + 0.45 + 0.175, z))
		2:
			var mast := _orn(ctx, "wood", Vector3(0.1, 1.5, 0.1), Vector3(x, y + 0.75, z))
			var flag := _orn(ctx, "wood", Vector3(0.6, 0.42, 0.05), Vector3(x - side * 0.36, y + 1.5 - 0.3, z))
			flag.set_meta("anchored", true)
			flag.set_meta("anchor_host", mast)
		3:
			_orn(ctx, wall_mat, Vector3(0.9, 0.7, 0.9), Vector3(x, y + 0.35, z), "", true)
			_orn(ctx, _tier_roof_mat(ctx, accent_mat), Vector3(1.2, 0.18, 1.2), Vector3(x, y + 0.7 + 0.09, z), _slab_model(wall_mat))
		4:
			_spawn_cistern(ctx, x, y, 0.55, 0.9)
			var last: FortressBlock = ctx["blocks"][ctx["blocks"].size() - 1]
			last.position.z = z
			last.set_meta("layout_ornament", true)
		_:
			_orn(ctx, "barrel", Vector3(0.62, 0.86, 0.62), Vector3(x - 0.3, y + 0.43, z), "wood_barrel")
			_orn(ctx, "crate", Vector3(0.6, 0.6, 0.6), Vector3(x + 0.36, y + 0.3, z), "supply_crate")

static func _spec_for(level_data: Dictionary) -> Dictionary:
	var s = level_data.get("layout_spec", {})
	if s is Dictionary:
		return s
	return {}

static func _aabb_of(b: FortressBlock) -> AABB:
	var sz := b.block_size
	return AABB(b.position - sz * 0.5, sz)

static func _support_patches(ctx: Dictionary, w: float, d: float) -> Array:
	# Free rectangular patches (x, top, z, host) on upward-facing surfaces that can hold a w x d footprint.
	var blocks: Array = ctx["blocks"]
	var fighters: Array = ctx["fighters"]
	var live: Array = []
	for b in blocks:
		if is_instance_valid(b) and not b.has_meta("removed_prop") and not b.has_meta("decorative_pane"):
			live.append(b)
	var out: Array = []
	for host in live:
		if host.model_alias in ["wooden_ladder", "timber_kneebrace"]:
			continue
		var hb := _aabb_of(host)
		if hb.size.x < w + 0.02 or hb.size.z < d + 0.02:
			continue
		var top: float = hb.end.y
		var x_lo: float = hb.position.x + w * 0.5
		var x_hi: float = hb.end.x - w * 0.5
		var zc_candidates: Array = []
		zc_candidates.append(host.position.z)
		zc_candidates.append(hb.end.z - d * 0.5)
		zc_candidates.append(hb.position.z + d * 0.5)
		for z in zc_candidates:
			var steps := 13
			for i in range(steps):
				var x: float = lerpf(x_lo, x_hi, float(i) / float(steps - 1))
				var foot := AABB(Vector3(x - w * 0.5, top - 0.02, z - d * 0.5), Vector3(w, 0.04, d))
				# footprint must be supported: covered by host (allow depth overhang on narrow hosts)
				var cand := AABB(Vector3(x - w * 0.5, top + 0.015, z - d * 0.5), Vector3(w, 5.5, d))
				var ok := true
				for o in live:
					if o == host:
						continue
					var ob := _aabb_of(o)
					if ob.end.y <= top + 0.03:
						continue
					if cand.intersects(ob.grow(0.02)):
						ok = false
						break
					# another block exactly at this top covering the spot is fine
				if ok:
					for f in fighters:
						if not is_instance_valid(f):
							continue
						var fh: float = f._height
						var fb := AABB(f.position - Vector3(0.4, fh * 0.5, 0.4), Vector3(0.8, fh, 0.8))
						if fb.end.y <= top + 0.03:
							continue
						if cand.intersects(fb.grow(0.04)):
							ok = false
							break
				if ok:
					out.append({"x": x, "y": top, "z": z, "host": host, "area": hb.size.x * hb.size.z})
				var _f := foot
	return out

static func _pick_patch(patches: Array, prefer_side: int, used: Array, w: float) -> Dictionary:
	var best := {}
	var best_score := -1.0e9
	for p in patches:
		var clash := false
		for u in used:
			if absf(float(u["x"]) - float(p["x"])) < (w + float(u["w"])) * 0.5 + 0.15 and absf(float(u["y"]) - float(p["y"])) < 3.0:
				clash = true
				break
		if clash:
			continue
		var score: float = float(p["y"]) * 3.0
		if prefer_side < 0:
			score -= float(p["x"]) * 0.6
		elif prefer_side > 0:
			score += float(p["x"]) * 0.6
		else:
			score -= absf(float(p["x"])) * 0.6
		if score > best_score:
			best_score = score
			best = p
	return best

static func _orn(ctx: Dictionary, mat: String, sz: Vector3, pos: Vector3, model: String = "", pillar: bool = false) -> FortressBlock:
	var b := _spawn_block(ctx, mat, sz, pos, pillar, model)
	b.set_meta("layout_ornament", true)
	return b

static func _build_crown(ctx: Dictionary, spot: Dictionary, style: String, stories: int, wall_mat: String, accent_mat: String, side: int) -> void:
	var x: float = spot["x"]
	var y: float = spot["y"]
	var z: float = spot["z"]
	var tier: int = int(ctx.get("tier", 0))
	match style:
		"watch_hut":
			var h := 1.55
			var hw := 1.7
			_orn(ctx, wall_mat, Vector3(0.26, h, 1.2), Vector3(x - hw * 0.5, y + h * 0.5, z), "", true)
			_orn(ctx, wall_mat, Vector3(0.26, h, 1.2), Vector3(x + hw * 0.5, y + h * 0.5, z), "", true)
			_orn(ctx, wall_mat, Vector3(hw, h, 0.22), Vector3(x, y + h * 0.5, z - 0.49), "", true)
			_orn(ctx, accent_mat, Vector3(hw + 0.5, 0.24, 1.6), Vector3(x, y + h + 0.12, z), _slab_model(wall_mat))
			if stories >= 2:
				var y2 := y + h + 0.24
				_orn(ctx, wall_mat, Vector3(0.9, 0.7, 0.9), Vector3(x, y2 + 0.35, z), "", true)
				_orn(ctx, _tier_roof_mat(ctx, accent_mat), Vector3(1.4, 0.22, 1.3), Vector3(x, y2 + 0.7 + 0.11, z), _slab_model(wall_mat))
		"twin_merlons":
			var mh := 0.95
			_orn(ctx, wall_mat, Vector3(0.62, mh, 0.56), Vector3(x - 0.62, y + mh * 0.5, z), "mudbrick_merlon")
			_orn(ctx, wall_mat, Vector3(0.62, mh, 0.56), Vector3(x + 0.62, y + mh * 0.5, z), "mudbrick_merlon")
			if stories >= 2:
				_orn(ctx, accent_mat, Vector3(1.9, 0.22, 0.6), Vector3(x, y + mh + 0.11, z), "heavy_beam")
				_orn(ctx, wall_mat, Vector3(0.5, 0.6, 0.5), Vector3(x, y + mh + 0.22 + 0.3, z), "mudbrick_merlon")
		"flag_mast":
			var mh := 1.9 + 0.5 * float(stories - 1)
			var mast := _orn(ctx, "wood", Vector3(0.12, mh, 0.12), Vector3(x, y + mh * 0.5, z))
			var dir := -1.0 if side < 0 else 1.0
			var spar := _orn(ctx, "wood", Vector3(1.0, 0.1, 0.1), Vector3(x + dir * 0.5, y + mh - 0.12, z))
			spar.set_meta("anchored", true)
			spar.set_meta("anchor_host", mast)
			var flag := _orn(ctx, "wood", Vector3(0.8, 0.55, 0.06), Vector3(x + dir * 0.52, y + mh - 0.12 - 0.05 - 0.275, z))
			flag.set_meta("anchored", true)
			flag.set_meta("anchor_host", mast)
		"stepped_dome":
			var base_w := 2.0
			_orn(ctx, accent_mat, Vector3(base_w, 0.26, 1.6), Vector3(x, y + 0.13, z), _slab_model(wall_mat))
			_orn(ctx, wall_mat, Vector3(base_w * 0.7, 0.55, 1.2), Vector3(x, y + 0.26 + 0.275, z))
			_orn(ctx, accent_mat, Vector3(base_w * 0.42, 0.42, 0.8), Vector3(x, y + 0.81 + 0.21, z))
			if stories >= 2:
				_orn(ctx, "wood", Vector3(0.1, 0.6, 0.1), Vector3(x, y + 1.23 + 0.3, z))
		"signal_tower":
			var h := 1.3 * float(stories) + 0.4
			_orn(ctx, wall_mat, Vector3(1.15, h, 1.15), Vector3(x, y + h * 0.5, z), "", true)
			_orn(ctx, accent_mat, Vector3(1.55, 0.24, 1.5), Vector3(x, y + h + 0.12, z), _slab_model(wall_mat))
			_orn(ctx, wall_mat, Vector3(0.5, 0.55, 0.45), Vector3(x + (0.4 if side >= 0 else -0.4), y + h + 0.24 + 0.275, z), "mudbrick_merlon")
		"water_tank":
			# Cistern standing directly on a solid plinth (no thin legs) so it stays supported.
			_orn(ctx, accent_mat, Vector3(1.5, 0.22, 1.45), Vector3(x, y + 0.11, z), _slab_model(wall_mat))
			_spawn_cistern(ctx, x, y + 0.22, 0.66, 1.05 + 0.4 * float(stories - 1))
			var last: FortressBlock = ctx["blocks"][ctx["blocks"].size() - 1]
			last.set_meta("layout_ornament", true)
		_:
			pass

static func _build_wing(ctx: Dictionary, spot: Dictionary, style: String, wall_mat: String, accent_mat: String, side: int) -> void:
	var x: float = spot["x"]
	var y: float = spot["y"]
	var z: float = spot["z"]
	match style:
		"watch_post":
			_orn(ctx, wall_mat, Vector3(1.1, 0.85, 1.0), Vector3(x, y + 0.425, z), "", true)
			_orn(ctx, accent_mat, Vector3(1.4, 0.2, 1.25), Vector3(x, y + 0.85 + 0.1, z), _slab_model(wall_mat))
		"stair_stack":
			for i in range(3):
				var h := 0.36 * float(i + 1)
				var sx := x + (float(i) - 1.0) * 0.5 * (1.0 if side >= 0 else -1.0)
				_orn(ctx, accent_mat, Vector3(0.5, h, 0.9), Vector3(sx, y + h * 0.5, z), "beam_wood")
		"banner_pole":
			var mast := _orn(ctx, "wood", Vector3(0.12, 2.0, 0.12), Vector3(x, y + 1.0, z))
			var dir := -1.0 if side < 0 else 1.0
			var flag := _orn(ctx, "wood", Vector3(0.7, 0.9, 0.06), Vector3(x + dir * 0.42, y + 2.0 - 0.55, z))
			flag.set_meta("anchored", true)
			flag.set_meta("anchor_host", mast)
		_:
			pass

static func _crown_dims(style: String) -> Vector2:
	match style:
		"watch_hut":
			return Vector2(2.2, 1.5)
		"twin_merlons":
			return Vector2(1.9, 0.6)
		"flag_mast":
			return Vector2(0.5, 0.3)
		"stepped_dome":
			return Vector2(2.0, 1.6)
		"signal_tower":
			return Vector2(1.55, 1.5)
		"water_tank":
			return Vector2(1.5, 1.5)
	return Vector2(0.5, 0.3)

static func _wing_dims(style: String) -> Vector2:
	match style:
		"watch_post":
			return Vector2(1.45, 1.25)
		"stair_stack":
			return Vector2(1.55, 0.95)
		"banner_pole":
			return Vector2(0.5, 0.3)
	return Vector2(0.5, 0.3)

static func _place_feature(ctx: Dictionary, style: String, dims: Vector2, side: int, used: Array, is_crown: bool, stories: int, wall_mat: String, accent_mat: String) -> String:
	# Try the requested style, then progressively smaller fallbacks, so every requested
	# variation lands somewhere visible instead of silently vanishing.
	var tries: Array = [[style, dims]]
	if dims.x > 1.0:
		tries.append(["twin_merlons" if is_crown else "watch_post", Vector2(1.45, 0.6)])
		tries.append(["signal_tower" if is_crown else "watch_post", Vector2(1.2, 1.0)])
	tries.append(["flag_mast" if is_crown else "banner_pole", Vector2(0.45, 0.28)])
	for t in tries:
		var st: String = t[0]
		var dm: Vector2 = t[1]
		var patches := _support_patches(ctx, dm.x, dm.y)
		var p := _pick_patch(patches, side, used, dm.x)
		if p.is_empty():
			continue
		if is_crown:
			_build_crown(ctx, p, st, stories, wall_mat, accent_mat, side)
		else:
			_build_wing(ctx, p, st, wall_mat, accent_mat, side)
		used.append({"x": p["x"], "y": p["y"], "w": dm.x})
		return st
	return ""

static func _apply_layout_spec(ctx: Dictionary, spec: Dictionary, wall_mat: String, accent_mat: String) -> void:
	if spec.is_empty():
		return
	var crown := str(spec.get("crown", "none"))
	var side := int(spec.get("crown_side", 0))
	var stories := int(spec.get("crown_stories", 1))
	var wl := str(spec.get("wing_left", "none"))
	var wr := str(spec.get("wing_right", "none"))
	var used: Array = []
	var placed: Array = []
	if crown != "none":
		placed.append(_place_feature(ctx, crown, _crown_dims(crown), side, used, true, stories, wall_mat, accent_mat))
	if wl != "none":
		placed.append(_place_feature(ctx, wl, _wing_dims(wl), -1, used, false, 1, wall_mat, accent_mat))
	if wr != "none":
		placed.append(_place_feature(ctx, wr, _wing_dims(wr), 1, used, false, 1, wall_mat, accent_mat))
	ctx["layout_placed"] = placed

# ─────────────────────────────────────────────────────────────────────────────
# Bespoke Boss Citadels (Lv 10, 20, ... 300): 30 distinct multi-wing specs.
# Flank towers of independent heights, central keep style, roof/throne style,
# optional third tower, counterweights and blast gates.
# ─────────────────────────────────────────────────────────────────────────────
static func _boss_tower(ctx: Dictionary, tx: float, bays: int, wall_mat: String, accent_mat: String, spots: Array[Vector3], enclosed_top: bool) -> float:
	var slab := _slab_model(wall_mat)
	_spawn_block(ctx, accent_mat, Vector3(2.4, 1.5, 2.4), Vector3(tx, 0.75, 0.0), true, "pedestal_heavy")
	var y := 1.5
	for b in range(bays):
		var mat := "wood" if b % 2 == 0 else wall_mat
		var mdl := "scaffold_xbrace" if mat == "wood" else ""
		_spawn_block(ctx, mat, Vector3(1.95, 1.95, 1.95), Vector3(tx, y + 0.975, 0.0), true, mdl)
		y += 1.95
		_spawn_block(ctx, accent_mat, Vector3(2.5, 0.36, 2.5), Vector3(tx, y + 0.18, 0.0), false, slab)
		y += 0.36
		spots.append(Vector3(tx, y, -0.05))
	if enclosed_top:
		var h := 1.7
		_spawn_block(ctx, wall_mat, Vector3(0.36, h, 2.0), Vector3(tx - 0.95, y + h * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.36, h, 2.0), Vector3(tx + 0.95, y + h * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(1.6, h, 0.26), Vector3(tx, y + h * 0.5, -0.9), true)
		_spawn_window_wall(ctx, wall_mat, tx, y, 1.6, h, 0.22, 0.8, 0.9)
		y += h
		_spawn_block(ctx, _tier_roof_mat(ctx, accent_mat), Vector3(2.6, 0.3, 2.4), Vector3(tx, y + 0.15, 0.0), false, slab)
		y += 0.3
	else:
		_spawn_merlon(ctx, accent_mat, tx, y, 0.92, 2.1)
	return y


static func _build_boss_ziggurat_citadel(ctx: Dictionary, wall_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Broad 1-story outer terraces + tall 5-story central stepped pyramid peak
	var h1 := 1.55
	for px in [-5.0, -2.5, 0.0, 2.5, 5.0]:
		_spawn_block(ctx, wall_mat, Vector3(1.15, h1, 2.3), Vector3(px, h1 * 0.5, 0.0), true)
	for cx in [-3.75, -1.25, 1.25, 3.75]:
		_spawn_block(ctx, accent_mat, Vector3(2.55, 0.30, 2.45), Vector3(cx, h1 + 0.15, 0.0), false, slab)
	var y := h1 + 0.30
	_spawn_sandbag(ctx, -4.4, y, 0.85, 1.5)
	_spawn_sandbag(ctx, 4.4, y, 0.85, 1.5)
	spots.append(Vector3(-4.4, y, -0.15))
	spots.append(Vector3(4.4, y, -0.15))
	# Step 2 (width ~6.6)
	var h2 := 1.50
	for px2 in [-2.8, 0.0, 2.8]:
		_spawn_block(ctx, wall_mat, Vector3(1.0, h2, 2.2), Vector3(px2, y + h2 * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(6.8, 0.30, 2.4), Vector3(0.0, y + h2 + 0.15, 0.0), false, slab)
	y += h2 + 0.30
	spots.append(Vector3(-2.3, y, -0.15))
	spots.append(Vector3(2.3, y, -0.15))
	# Step 3 (width ~4.4)
	var h3 := 1.50
	for px3 in [-1.5, 1.5]:
		_spawn_block(ctx, wall_mat, Vector3(0.95, h3, 2.1), Vector3(px3, y + h3 * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(4.4, 0.30, 2.3), Vector3(0.0, y + h3 + 0.15, 0.0), false, slab)
	y += h3 + 0.30
	spots.append(Vector3(-1.3, y, -0.15))
	spots.append(Vector3(1.3, y, -0.15))
	# Step 4 summit throne (width ~2.6)
	var h4 := 1.45
	_spawn_block(ctx, wall_mat, Vector3(0.65, h4, 2.0), Vector3(-0.85, y + h4 * 0.5, 0.0), true)
	_spawn_block(ctx, wall_mat, Vector3(0.65, h4, 2.0), Vector3(0.85, y + h4 * 0.5, 0.0), true)
	_spawn_block(ctx, accent_mat, Vector3(2.8, 0.32, 2.25), Vector3(0.0, y + h4 + 0.16, 0.0), false, slab)
	y += h4 + 0.32
	_spawn_merlon(ctx, wall_mat, 0.0, y, 0.88, 1.8)
	var boss_spot := Vector3(0.0, y, -0.15)
	_spawn_barrel(ctx, -1.25, 0.0, 0.85)
	_spawn_barrel(ctx, 1.25, 0.0, 0.85)
	spots.append(Vector3(-3.75, 0.0, 0.45))
	spots.append(Vector3(3.75, 0.0, 0.45))
	_place_fighters(ctx, spots, clampi(fig_count, 7, 11), boss_spot)

static func _build_boss_asymmetric_megakeep(ctx: Dictionary, wall_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Colossal 5-story segmented fortress keep on far LEFT stepping down to a right gatehouse
	var lx := -3.85
	var ly := 0.0
	for s in range(4):
		var sh := 1.50
		var w := 3.1 - float(s) * 0.25
		_spawn_block(ctx, wall_mat, Vector3(w * 0.45, sh, 2.25), Vector3(lx - w * 0.26, ly + sh * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(w * 0.45, sh, 2.25), Vector3(lx + w * 0.26, ly + sh * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(w + 0.45, 0.30, 2.45), Vector3(lx, ly + sh + 0.15, 0.0), false, slab)
		ly += sh + 0.30
		if s >= 1:
			spots.append(Vector3(lx, ly, -0.15))
	_spawn_merlon(ctx, wall_mat, lx, ly, 0.90, 1.8)
	var boss_spot := Vector3(lx, ly, -0.15)
	# Mid-center 3-story stepped garrison
	var my := 0.0
	for s2 in range(3):
		var sh2 := 1.48
		_spawn_block(ctx, wall_mat, Vector3(0.65, sh2, 2.15), Vector3(-1.1, my + sh2 * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.65, sh2, 2.15), Vector3(1.5, my + sh2 * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(3.45, 0.28, 2.35), Vector3(0.2, my + sh2 + 0.14, 0.0), false, slab)
		my += sh2 + 0.28
		spots.append(Vector3(0.2, my, -0.15))
	# Right 2-story flanking battery
	var ry := 0.0
	for _s3 in range(2):
		var sh3 := 1.50
		_spawn_block(ctx, wall_mat, Vector3(0.65, sh3, 2.15), Vector3(2.8, ry + sh3 * 0.5, 0.0), true)
		_spawn_block(ctx, wall_mat, Vector3(0.65, sh3, 2.15), Vector3(5.0, ry + sh3 * 0.5, 0.0), true)
		_spawn_block(ctx, accent_mat, Vector3(3.05, 0.28, 2.35), Vector3(3.9, ry + sh3 + 0.14, 0.0), false, slab)
		ry += sh3 + 0.28
		spots.append(Vector3(3.9, ry, -0.15))
	_spawn_sandbag(ctx, 3.9, ry, 0.85, 1.6)
	_spawn_barrel(ctx, 0.2, 0.0, 0.85)
	_spawn_barrel(ctx, 3.9, 0.0, 0.85)
	spots.append(Vector3(0.2, 0.0, 0.45))
	spots.append(Vector3(3.9, 0.0, 0.45))
	_place_fighters(ctx, spots, clampi(fig_count, 7, 11), boss_spot)

static func _build_boss_twin_spire_skybridge(ctx: Dictionary, wall_mat: String, accent_mat: String, fig_count: int) -> void:
	var slab := _slab_model(wall_mat)
	var spots: Array[Vector3] = []
	# Two tall 4-story outer spires far apart at x = -4.6 and +4.6 with a high skybridge over an open plaza
	var spire_top := 0.0
	for side in [-1.0, 1.0]:
		var sx: float = float(side) * 4.55
		var y := 0.0
		for s in range(4):
			var sh := 1.48
			_spawn_block(ctx, wall_mat, Vector3(0.85, sh, 2.15), Vector3(sx - 0.52, y + sh * 0.5, 0.0), true)
			_spawn_block(ctx, wall_mat, Vector3(0.85, sh, 2.15), Vector3(sx + 0.52, y + sh * 0.5, 0.0), true)
			_spawn_block(ctx, accent_mat, Vector3(2.35, 0.28, 2.35), Vector3(sx, y + sh + 0.14, 0.0), false, slab)
			y += sh + 0.28
			if s >= 1:
				spots.append(Vector3(sx, y, -0.15))
		_spawn_merlon(ctx, wall_mat, sx, y, 0.88, 1.6)
		spire_top = y
	# Central tall timber trestle piers supporting a high skybridge at y = 3.52 (2nd-story level)
	var by := 3.52
	for px in [-2.2, 2.2]:
		_spawn_block(ctx, "wood", Vector3(0.42, by, 0.42), Vector3(px, by * 0.5, -0.72), true)
		_spawn_block(ctx, "wood", Vector3(0.42, by, 0.42), Vector3(px, by * 0.5, 0.72), true)
	var bridge := _spawn_block(ctx, accent_mat, Vector3(7.2, 0.36, 2.25), Vector3(0.0, by + 0.18, 0.0), false, "heavy_beam")
	var bfy := by + 0.36
	_spawn_railing(ctx, 0.0, bfy, 0.90, 4.8)
	_spawn_banner(ctx, Vector3(0.0, by - 0.65, 1.12), bridge)
	spots.append(Vector3(-1.6, bfy, -0.15))
	spots.append(Vector3(1.6, bfy, -0.15))
	var boss_spot := Vector3(0.0, bfy, -0.15)
	# Open ground plaza with barrels & defenders
	_spawn_barrel(ctx, -1.0, 0.0, 0.75)
	_spawn_barrel(ctx, 1.0, 0.0, 0.75)
	spots.append(Vector3(0.0, 0.0, 0.35))
	spots.append(Vector3(-2.6, 0.0, 0.45))
	spots.append(Vector3(2.6, 0.0, 0.45))
	_place_fighters(ctx, spots, clampi(fig_count, 7, 11), boss_spot)

static func _build_boss_citadel_spec(ctx: Dictionary, wall_mat: String, accent_mat: String, fig_count: int, spec: Dictionary) -> void:
	var lv_num: int = int(ctx.get("level", 10))
	var boss_style := posmod(maxi(0, int(lv_num / 10) - 1), 4)
	if boss_style == 1:
		_build_boss_ziggurat_citadel(ctx, wall_mat, accent_mat, fig_count)
		return
	elif boss_style == 2:
		_build_boss_asymmetric_megakeep(ctx, wall_mat, accent_mat, fig_count)
		return
	elif boss_style == 3:
		_build_boss_twin_spire_skybridge(ctx, wall_mat, accent_mat, fig_count)
		return
	var slab := _slab_model(wall_mat)
	var rng: RandomNumberGenerator = ctx["rng"]
	var spots: Array[Vector3] = []
	var bays_l := int(spec.get("tower_bays_left", 2))
	var bays_r := int(spec.get("tower_bays_right", 2))
	var center := str(spec.get("center_style", "gatehouse"))
	var roof := str(spec.get("roof_style", "throne_lintel"))
	var third := bool(spec.get("third_tower", false))
	var variant := int(spec.get("boss_variant", 0))
	var tier := int(ctx.get("tier", 0))

	var left_top := _boss_tower(ctx, -3.65, bays_l, wall_mat, accent_mat, spots, roof == "twin_turrets" or variant % 7 == 5)
	var right_top := _boss_tower(ctx, 3.65, bays_r, wall_mat, accent_mat, spots, roof == "twin_turrets" or variant % 7 == 6)
	var low_top := minf(left_top, right_top)
	var high_top := maxf(left_top, right_top)

	# Central keep between the flank towers
	var keep_mat := wall_mat
	if center == "blast_gate":
		keep_mat = "iron" if tier >= 5 else ("steel" if tier >= 4 else wall_mat)
	_spawn_block(ctx, keep_mat, Vector3(1.3, 2.4, 2.2), Vector3(-1.25, 1.2, 0.0), true)
	_spawn_block(ctx, keep_mat, Vector3(1.3, 2.4, 2.2), Vector3(1.25, 1.2, 0.0), true)
	if center == "blast_gate":
		_spawn_iron_gate(ctx, 0.0, 0.0, 1.2, 2.3, 0.95)
		_spawn_block(ctx, keep_mat, Vector3(1.2, 2.4, 0.3), Vector3(0.0, 1.2, -0.95), true)
		spots.append(Vector3(0.0, 0.0, -0.2))
	elif center == "counterweight_keep":
		_spawn_block(ctx, wall_mat, Vector3(1.2, 2.4, 0.3), Vector3(0.0, 1.2, -0.95), true)
		spots.append(Vector3(0.0, 0.0, -0.1))
	var mid_deck := _spawn_block(ctx, accent_mat, Vector3(4.6, 0.40, 2.4), Vector3(0.0, 2.60, 0.0), false, slab)
	var mid_floor := 2.80
	match center:
		"enclosed_keep", "stepped_keep":
			var h := 1.7
			_spawn_block(ctx, wall_mat, Vector3(0.36, h, 2.0), Vector3(-1.7, mid_floor + h * 0.5, 0.0), true)
			_spawn_block(ctx, wall_mat, Vector3(0.36, h, 2.0), Vector3(1.7, mid_floor + h * 0.5, 0.0), true)
			_spawn_block(ctx, wall_mat, Vector3(3.1, h, 0.26), Vector3(0.0, mid_floor + h * 0.5, -0.9), true)
			_spawn_window_wall(ctx, wall_mat, -0.8, mid_floor, 1.5, h, 0.22, 0.75, 0.9)
			_spawn_window_wall(ctx, wall_mat, 0.8, mid_floor, 1.5, h, 0.22, 0.75, 0.9)
			spots.append(Vector3(-0.8, mid_floor, -0.25))
			spots.append(Vector3(0.8, mid_floor, -0.25))
			var ry := mid_floor + h
			_spawn_block(ctx, accent_mat, Vector3(4.2, 0.28, 2.3), Vector3(0.0, ry + 0.14, 0.0), false, slab)
			if center == "stepped_keep":
				_spawn_block(ctx, wall_mat, Vector3(1.6, 1.1, 1.5), Vector3(0.0, ry + 0.28 + 0.55, 0.0), true)
				spots.append(Vector3(0.0, ry + 0.28 + 1.1, 0.0))
			else:
				spots.append(Vector3(0.0, ry + 0.28, 0.0))
		"counterweight_keep":
			var post := _spawn_block(ctx, "wood", Vector3(0.3, 1.75, 0.3), Vector3(0.0, mid_floor + 0.875, 0.8), true)
			var beam := _spawn_block(ctx, "wood", Vector3(4.2, 0.26, 0.5), Vector3(0.0, mid_floor + 1.75 + 0.13, 0.8), false, "heavy_beam")
			beam.set_meta("anchored", true)
			beam.set_meta("anchor_host", post)
			for sx in [-1.75, 1.75]:
				var hang := _spawn_block(ctx, "wood", Vector3(0.14, 0.8, 0.14), Vector3(sx, mid_floor + 1.75 - 0.4, 0.8), false)
				var wgt := _spawn_block(ctx, "stone" if tier >= 2 else "mudbrick", Vector3(0.6, 0.6, 0.6), Vector3(sx, mid_floor + 1.75 - 0.8 - 0.3, 0.8), false)
				for hb in [hang, wgt]:
					hb.set_meta("anchored", true)
					hb.set_meta("anchor_host", beam)
			_spawn_sandbag(ctx, 0.0, mid_floor, -0.6, 1.6)
			spots.append(Vector3(-0.9, mid_floor, -0.2))
			spots.append(Vector3(0.9, mid_floor, -0.2))
		_:
			_spawn_sandbag(ctx, 0.0, mid_floor, 0.85, 1.85)
			spots.append(Vector3(-1.1, mid_floor, -0.1))
			spots.append(Vector3(1.1, mid_floor, -0.1))

	# Roof / throne: a lintel resting on the LOWER flank tower, tied into the taller tower's side.
	var lintel_h := 0.96
	var lintel_y := low_top + lintel_h * 0.5
	var boss_lintel := _spawn_block(ctx, accent_mat, Vector3(9.2, lintel_h, 2.2), Vector3(0.0, lintel_y, 0.0), false, "heavy_beam")
	var roof_y := low_top + lintel_h
	var boss_spot := Vector3(0.0, roof_y + 0.72, 0.0)
	match roof:
		"enclosed_throne":
			var h := 1.75
			_spawn_block(ctx, wall_mat, Vector3(0.36, h, 2.0), Vector3(-1.6, roof_y + h * 0.5, 0.0), true)
			_spawn_block(ctx, wall_mat, Vector3(0.36, h, 2.0), Vector3(1.6, roof_y + h * 0.5, 0.0), true)
			_spawn_block(ctx, wall_mat, Vector3(2.9, h, 0.26), Vector3(0.0, roof_y + h * 0.5, -0.9), true)
			_spawn_window_wall(ctx, wall_mat, 0.0, roof_y, 2.9, h, 0.22, 1.2, 0.9)
			_spawn_block(ctx, _tier_roof_mat(ctx, accent_mat), Vector3(3.9, 0.3, 2.4), Vector3(0.0, roof_y + h + 0.15, 0.0), false, slab)
			boss_spot = Vector3(0.0, roof_y, -0.2)
		"dome_keep":
			_spawn_block(ctx, accent_mat, Vector3(2.8, 0.4, 2.2), Vector3(0.0, roof_y + 0.2, 0.0), false, "pedestal_heavy")
			_spawn_block(ctx, wall_mat, Vector3(2.0, 0.7, 1.7), Vector3(0.0, roof_y + 0.4 + 0.35, 0.0))
			_spawn_block(ctx, accent_mat, Vector3(1.2, 0.5, 1.1), Vector3(0.0, roof_y + 1.1 + 0.25, 0.0))
			boss_spot = Vector3(1.9, roof_y, 0.0)
			_spawn_railing(ctx, -2.3, roof_y, 0.86, 1.6)
		"banner_gallery":
			_spawn_block(ctx, accent_mat, Vector3(2.4, 0.72, 2.1), Vector3(0.0, roof_y + 0.36, 0.0), false, "pedestal_heavy")
			for sx in [-3.2, 3.2]:
				var mast := _spawn_block(ctx, "wood", Vector3(0.14, 2.2, 0.14), Vector3(sx, roof_y + 1.1, 0.6), false)
				_spawn_banner(ctx, Vector3(sx, roof_y + 1.3, 0.72), mast)
			_spawn_railing(ctx, -1.9, roof_y, 0.86, 1.2)
			_spawn_railing(ctx, 1.9, roof_y, 0.86, 1.2)
		"armored_deck":
			var plate := "iron" if tier >= 4 else "steel"
			_spawn_block(ctx, plate, Vector3(4.6, 0.3, 2.2), Vector3(0.0, roof_y + 0.15, 0.0), false)
			_spawn_block(ctx, accent_mat, Vector3(2.0, 0.6, 1.8), Vector3(0.0, roof_y + 0.3 + 0.3, 0.0), false, "pedestal_heavy")
			boss_spot = Vector3(0.0, roof_y + 0.9, 0.0)
			_spawn_merlon(ctx, plate, -2.6, roof_y + 0.3, 0.8, 1.0)
			_spawn_merlon(ctx, plate, 2.6, roof_y + 0.3, 0.8, 1.0)
		"twin_turrets":
			_spawn_block(ctx, accent_mat, Vector3(2.4, 0.72, 2.1), Vector3(0.0, roof_y + 0.36, 0.0), false, "pedestal_heavy")
			_spawn_railing(ctx, -2.1, roof_y, 0.86, 1.8)
			_spawn_railing(ctx, 2.1, roof_y, 0.86, 1.8)
		_:
			_spawn_block(ctx, accent_mat, Vector3(2.4, 0.72, 2.1), Vector3(0.0, roof_y + 0.36, 0.0), false, "pedestal_heavy")
			_spawn_railing(ctx, -2.1, roof_y, 0.86, 1.8)
			_spawn_railing(ctx, 2.1, roof_y, 0.86, 1.8)

	# Taller tower rises above the throne deck: cap it with a variant accent.
	if high_top > low_top + 0.5:
		var hx := -3.65 if left_top > right_top else 3.65
		if variant % 2 == 0:
			_spawn_cistern(ctx, hx, high_top, 0.7, 1.2)
		else:
			var mast := _spawn_block(ctx, "wood", Vector3(0.14, 1.8, 0.14), Vector3(hx, high_top + 0.9, 0.5), false)
			_spawn_banner(ctx, Vector3(hx, high_top + 1.0, 0.62), mast)

	if third:
		# Rear third tower behind the keep, rising past the mid deck.
		pass

	_spawn_banner(ctx, Vector3(0.0, lintel_y - 0.15, 1.22), boss_lintel)
	_spawn_banner(ctx, Vector3(-3.65, 2.35, 1.32), mid_deck)
	_spawn_banner(ctx, Vector3(3.65, 2.35, 1.32), mid_deck)
	_spawn_ladder(ctx, -2.2, 0.0, 1.22, 2.65)
	_spawn_ladder(ctx, 2.2, 0.0, 1.22, 2.65)
	if center != "blast_gate" and center != "counterweight_keep":
		_spawn_barrel(ctx, 0.0, 0.0, 0.25)
	_spawn_crate(ctx, rng.randf_range(-0.6, 0.6), 0.0, 1.25, 0.78)
	_spawn_sandbag(ctx, -1.65, 0.0, 1.45, 1.45)
	_spawn_sandbag(ctx, 1.65, 0.0, 1.45, 1.45)
	spots.append(Vector3(0.0, 0.0, 0.85))
	_place_fighters(ctx, spots, clampi(fig_count, 5, 9), boss_spot)



# Final pass: every visual matches its collider, and the completed fortress records
# which pieces actually carry each block.
static func _finalize_structure(ctx: Dictionary, lv: int) -> void:
	var blocks: Array = ctx["blocks"]
	var parent: Node3D = ctx["parent"]
	var live: Array = []
	for b in blocks:
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			live.append(b)

	# Close any accidental small placement gaps without moving authored openings.
	live.sort_custom(func(a, b): return a.position.y - a.block_size.y * 0.5 < b.position.y - b.block_size.y * 0.5)
	for i in range(live.size()):
		var b: FortressBlock = live[i]
		var a := b.initial_bounds()
		if a.position.y > 0.001 and a.position.y <= 0.12:
			b.position.y -= a.position.y
			b._initial_pos = b.position
		elif a.position.y > 0.12:
			var best_gap := INF
			for j in range(i):
				var o: FortressBlock = live[j]
				var ob := o.initial_bounds()
				var ox := minf(a.end.x, ob.end.x) - maxf(a.position.x, ob.position.x)
				var oz := minf(a.end.z, ob.end.z) - maxf(a.position.z, ob.position.z)
				if ox > 0.03 and oz > 0.03:
					var gap := a.position.y - ob.end.y
					if gap >= -0.005 and gap < best_gap:
						best_gap = gap
			if best_gap > 0.001 and best_gap <= 0.12:
				b.position.y -= best_gap
				b._initial_pos = b.position
		b._initial_pos = b.position
		b.fit_visual_to_collider()
		_apply_level_durability(b, lv)

	var bounds: Array = []
	for b in live:
		bounds.append(b.initial_bounds())
	for i in range(live.size()):
		live[i].register_structure(live, bounds, i)

	for c in parent.get_children():
		if c is HangingBanner:
			_attach_banner(c, live, bounds)
	for f in ctx["fighters"]:
		if is_instance_valid(f):
			_settle_fighter_spawn(f, live, bounds, ctx["fighters"])


static func _apply_level_durability(b: FortressBlock, lv: int) -> void:
	if b.material_id in ["crate", "barrel", "sandbag", "glass"] or b.model_alias in ["wooden_ladder", "timber_railing"]:
		return
	var tier := ribat_tier_index(lv)
	if lv <= 10:
		# Early supports come out cleanly when struck directly; the puzzle is
		# choosing which pieces to remove.
		var standard := GameData.get_weapon("standard")
		var aff: Dictionary = standard.get("affinity", {})
		var dmg := float(standard.get("damage", 95)) * float(aff.get(b.material_id, 1.0))
		if b.is_pillar or b.model_alias in ["scaffold_xbrace", "timber_kneebrace"]:
			var hits := 1
			if b.model_alias in ["pedestal_heavy", "heavy_beam"]:
				hits = 2
			elif lv >= 6 and b.material_id in ["mudbrick", "adobe"] and b.block_size.x >= 1.8:
				hits = 2
			b.max_hp = dmg * (float(hits) - 0.1)
		elif b.model_alias != "mudbrick_merlon":
			b.max_hp = minf(b.max_hp, dmg * 1.5)
	else:
		# Progressive fortification applies to every structural piece, including
		# scaffolds whose model-specific HP was previously fixed.
		var tier_hp := [130.0, 210.0, 245.0, 280.0, 310.0, 345.0, 380.0]
		var target: float = tier_hp[tier]
		if lv > 160:
			target += 40.0 * clampf(float(lv - 160) / 140.0, 0.0, 1.0)
		if b.material_id in ["wood", "thatch"]:
			target *= 0.78
		elif b.material_id in ["steel", "iron"]:
			target *= 1.08
		if b.model_alias in ["pedestal_heavy", "heavy_beam"]:
			target *= 1.15
		elif b.model_alias == "mudbrick_merlon":
			target *= 0.55
		elif not b.is_pillar:
			target *= 0.85
		b.max_hp = target
	b.hp = b.max_hp


static func _box_separation(a: AABB, b: AABB) -> float:
	var d := Vector3.ZERO
	for k in range(3):
		d[k] = maxf(0.0, maxf(b.position[k] - a.end[k], a.position[k] - b.end[k]))
	return d.length()

static func _attach_banner(bn: HangingBanner, blocks: Array, bounds: Array) -> void:
	var visual := AABB()
	var found := false
	for c in bn.get_children():
		if c is Node3D:
			var acc: Array = []
			_collect_banner_bounds(c, (c as Node3D).transform, acc)
			for bb in acc:
				visual = bb if not found else visual.merge(bb)
				found = true
	if not found:
		return
	var world := AABB(bn.position + visual.position, visual.size)
	var best := -1
	var best_score := INF
	for i in range(blocks.size()):
		var b: FortressBlock = blocks[i]
		if b.material_id in ["crate", "barrel", "sandbag", "glass"] or b.model_alias in ["wooden_ladder", "timber_railing"]:
			continue
		var ob: AABB = bounds[i]
		var score := _box_separation(world, ob)
		# Prefer the upper part of the banner to meet a wall or deck.
		var top := Vector3(world.get_center().x, world.end.y - 0.08, world.position.z)
		var clamped := Vector3(clampf(top.x, ob.position.x, ob.end.x), clampf(top.y, ob.position.y, ob.end.y), clampf(top.z, ob.position.z, ob.end.z))
		score += top.distance_to(clamped) * 0.35
		if b == bn.attached_block:
			score -= 0.15
		if score < best_score:
			best_score = score
			best = i
	if best < 0:
		return
	var host: FortressBlock = blocks[best]
	var hb: AABB = bounds[best]
	var shift := Vector3.ZERO
	# Bring the banner into contact, keeping it in front of the supporting face.
	if world.get_center().x < hb.position.x + 0.12:
		shift.x = hb.position.x + 0.12 - world.get_center().x
	elif world.get_center().x > hb.end.x - 0.12:
		shift.x = hb.end.x - 0.12 - world.get_center().x
	if world.end.y < hb.position.y + 0.12:
		shift.y = hb.position.y + 0.12 - world.end.y
	elif world.position.y > hb.end.y - 0.12:
		shift.y = hb.end.y - 0.12 - world.position.y
	shift.z = hb.end.z - world.position.z - 0.005
	# If the banner is already mounted across its host, avoid unnecessary sideways moves.
	var overlap_x := minf(world.end.x, hb.end.x) - maxf(world.position.x, hb.position.x)
	if overlap_x >= minf(0.25, hb.size.x * 0.5):
		shift.x = 0.0
	bn.position += shift
	bn.attached_block = host

static func _collect_banner_bounds(n: Node, xf: Transform3D, acc: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		acc.append(xf * (n as MeshInstance3D).mesh.get_aabb())
	for c in n.get_children():
		var t := xf
		if c is Node3D:
			t = xf * (c as Node3D).transform
		_collect_banner_bounds(c, t, acc)


static func _fighter_floor(x: float, foot: float, z: float, blocks: Array, bounds: Array) -> float:
	var best := -INF
	if absf(foot) <= 0.12:
		best = 0.0
	for i in range(blocks.size()):
		var b: AABB = bounds[i]
		if x >= b.position.x + 0.04 and x <= b.end.x - 0.04 and z >= b.position.z + 0.04 and z <= b.end.z - 0.04:
			if absf(b.end.y - foot) <= 0.12:
				if best == -INF or absf(b.end.y - foot) < absf(best - foot):
					best = b.end.y
	return best

static func _fighter_clip_score(x: float, foot: float, z: float, h: float, blocks: Array, bounds: Array) -> float:
	var score := 0.0
	var r := 0.20
	for i in range(blocks.size()):
		var blk: FortressBlock = blocks[i]
		var b: AABB = bounds[i]
		var ox := minf(b.end.x, x + r) - maxf(b.position.x, x - r)
		var oz := minf(b.end.z, z + r) - maxf(b.position.z, z - r)
		var oy := minf(b.end.y, foot + h) - maxf(b.position.y, foot + 0.04)
		if ox <= 0.015 or oz <= 0.015 or oy <= 0.04:
			continue
		# Open timber frames intentionally conceal fighters standing inside them.
		if blk.model_alias in ["scaffold_xbrace", "timber_kneebrace"] and b.position.y <= foot + 0.15:
			continue
		if blk.model_alias in ["wooden_ladder", "timber_railing"]:
			continue
		score += ox * oz * oy
	return score

static func _settle_fighter_spawn(f: EnemyFighter, blocks: Array, bounds: Array, all_fighters: Array) -> void:
	var h := f._height
	var x := f.position.x
	var z := f.position.z
	var foot := f.position.y - h * 0.5
	var floor_y := _fighter_floor(x, foot, z, blocks, bounds)
	var original_score := _fighter_clip_score(x, foot if floor_y == -INF else floor_y, z, h, blocks, bounds)
	if floor_y != -INF and original_score <= 0.0001:
		f.position.y = floor_y + h * 0.5
		f._spawn_y = f.position.y
		f._knockdown_start_y = f.position.y
		return

	var best_pos := Vector3(x, foot, z)
	var best_cost := INF
	var found := false
	for radius_step in range(0, 13):
		var radius := float(radius_step) * 0.20
		var count := 1 if radius_step == 0 else 16
		for k in range(count):
			var ang := TAU * float(k) / float(count)
			var cx := x + cos(ang) * radius
			var cz := z + sin(ang) * radius
			var cy := _fighter_floor(cx, foot, cz, blocks, bounds)
			if cy == -INF:
				continue
			if _fighter_clip_score(cx, cy, cz, h, blocks, bounds) > 0.0001:
				continue
			var cost := radius
			for other in all_fighters:
				if other != f and is_instance_valid(other):
					var op: Vector3 = other.position
					if absf((op.y - other._height * 0.5) - cy) < 0.5 and Vector2(op.x - cx, op.z - cz).length() < 0.45:
						cost += 1.5
			if cost < best_cost:
				best_cost = cost
				best_pos = Vector3(cx, cy, cz)
				found = true
		if found and radius >= best_cost:
			break
	if not found:
		# The original floor may be completely occupied by a later structural
		# feature. Use the nearest clear surface elsewhere in this ribat.
		var surfaces: Array = [AABB(Vector3(-5.0, -0.1, -1.0), Vector3(10.0, 0.1, 2.5))]
		surfaces.append_array(bounds)
		for idx in range(surfaces.size()):
			if idx > 0:
				var blk: FortressBlock = blocks[idx - 1]
				if blk.model_alias in ["wooden_ladder", "timber_railing", "mudbrick_merlon"] or blk.material_id in ["glass", "barrel"]:
					continue
			var sb: AABB = surfaces[idx]
			for ix in range(5):
				for iz in range(3):
					var cx := lerpf(sb.position.x + 0.15, sb.end.x - 0.15, float(ix) / 4.0)
					var cz := lerpf(sb.position.z + 0.15, sb.end.z - 0.15, float(iz) / 2.0)
					var cy := sb.end.y
					var candidate := Vector3(cx, cy, cz)
					var cost := candidate.distance_to(Vector3(x, foot, z))
					for other in all_fighters:
						if other != f and is_instance_valid(other):
							var op: Vector3 = other.position
							if absf((op.y - other._height * 0.5) - cy) < 0.5 and Vector2(op.x - cx, op.z - cz).length() < 0.45:
								cost += 1.5
					if cost >= best_cost:
						continue
					if _fighter_clip_score(cx, cy, cz, h, blocks, bounds) > 0.0001:
						continue
					best_cost = cost
					best_pos = candidate
					found = true
	if found:
		f.position = Vector3(best_pos.x, best_pos.y + h * 0.5, best_pos.z)
		f._patrol_min_x = f.position.x
		f._patrol_max_x = f.position.x
	elif floor_y != -INF:
		f.position.y = floor_y + h * 0.5
	f._spawn_y = f.position.y
	f._knockdown_start_y = f.position.y
