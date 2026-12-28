extends Node3D

enum AppState { SPLASH, LOADING, HOME, PLAYING }

var app_state: AppState = AppState.SPLASH

var env: DesertEnvironment
var vfx: VFXManager
var cannon: CannonController
var ui: GameUI
var home_hub: HomeHub
var splash: SplashScreen
var loading: LoadingScreen
var _loading_then_level: int = -1
var fortress_root: Node3D
var projectiles_root: Node3D

var current_level_num: int = 1
var current_level_data: Dictionary = {}
var selected_weapon_id: String = "standard"
var _fired_weapon_id: String = "standard"
var special_ammo_left: Dictionary = {}
var _pending_boss_card_level: int = -1
var _pending_new_weapons: Array = []

var max_stronghold_hp: float = 1000.0
var stronghold_hp: float = 1000.0
var max_armor: float = 200.0
var armor: float = 200.0
var shots_budget: int = 12
var shots_left: int = 12
var total_fighters: int = 0
var eliminated_fighters: int = 0

var blocks: Array[FortressBlock] = []
var fighters: Array[EnemyFighter] = []

var _is_aiming: bool = false
var _modal_open: bool = false
var _level_ended: bool = false
var _life_consumed_this_run: bool = false
var _last_clear_was_replay: bool = false
var _last_dinar_awarded: int = 0
var _last_aqeeq_awarded: int = 0
var _settle_timer: float = 0.0
var _fire_cooldown: float = 0.0

func _ready() -> void:
	env = DesertEnvironment.new()
	add_child(env)

	vfx = VFXManager.new()
	add_child(vfx)

	fortress_root = Node3D.new()
	fortress_root.name = "FortressRoot"
	add_child(fortress_root)

	projectiles_root = Node3D.new()
	projectiles_root.name = "ProjectilesRoot"
	add_child(projectiles_root)

	cannon = CannonController.new()
	cannon.fired.connect(_on_cannon_fired)
	add_child(cannon)

	ui = GameUI.new()
	ui.weapon_selected.connect(_on_weapon_selected)
	ui.instant_recharge_requested.connect(_on_instant_recharge_requested)
	ui.recharge_prompt_opened.connect(func():
		_is_aiming = false
		cannon.clear_trajectory()
	)
	ui.restart_level_requested.connect(func(): start_gameplay(current_level_num))
	ui.next_level_requested.connect(func(): start_gameplay(min(300, current_level_num + 1)))
	ui.home_requested.connect(enter_home)
	ui.modal_toggled.connect(func(open_state: bool): _modal_open = open_state)
	ui.tutorial_dismissed.connect(func(): _modal_open = false)
	ui.set_hud_visible(false)
	add_child(ui)

	home_hub = HomeHub.new()
	home_hub.play_requested.connect(start_gameplay)
	home_hub.weapon_selected.connect(_on_weapon_selected)
	home_hub.level_preview_changed.connect(_load_home_backdrop)
	home_hub.hide_hub()
	add_child(home_hub)

	selected_weapon_id = str(SaveManager.data.get("selected_weapon", "standard"))
	if not SaveManager.is_weapon_unlocked(selected_weapon_id):
		selected_weapon_id = "standard"
	ui.select_weapon(selected_weapon_id)

	_start_splash()

func _start_splash() -> void:
	app_state = AppState.SPLASH
	cannon.visible = false
	cannon.clear_trajectory()
	ui.set_hud_visible(false)
	home_hub.hide_hub()
	env.set_home_mode(false)

	# Build an iconic intact multi-tower Desert Ribat (Lv 10 Boss fortress) for the splash missile strike!
	_build_preview_fortress(10)

	splash = SplashScreen.new()
	splash.splash_finished.connect(_on_splash_finished)
	add_child(splash)
	splash.start_sequence(env, vfx, self, blocks, fighters)

func _on_splash_finished() -> void:
	splash = null
	if not SaveManager.is_onboarding_level1_done():
		_show_loading(1)
	else:
		_show_loading(-1)

func _show_loading(then_level: int) -> void:
	app_state = AppState.LOADING
	_loading_then_level = then_level
	home_hub.hide_hub()
	ui.set_hud_visible(false)
	loading = LoadingScreen.new()
	loading.loading_finished.connect(_on_loading_finished)
	add_child(loading)

func _on_loading_finished() -> void:
	loading = null
	if _loading_then_level > 0:
		var lv := _loading_then_level
		_loading_then_level = -1
		_begin_gameplay(lv)
	else:
		enter_home()

func enter_home() -> void:
	app_state = AppState.HOME
	AudioManager.set_music_state("home")
	_is_aiming = false
	_modal_open = false
	_level_ended = false
	cannon.visible = false
	cannon.clear_trajectory()
	ui.set_hud_visible(false)
	env.set_home_mode(true)
	home_hub.show_hub()
	_load_home_backdrop(home_hub.get_selected_level())
	if SaveManager.is_onboarding_level1_done() and not SaveManager.is_home_tour_done():
		home_hub.start_home_tour()
	elif _pending_boss_card_level > 0 or not _pending_new_weapons.is_empty():
		var blv := _pending_boss_card_level
		var wids := _pending_new_weapons.duplicate()
		_pending_boss_card_level = -1
		_pending_new_weapons.clear()
		home_hub.present_post_level_unlocks(blv, wids)

func _load_home_backdrop(level_num: int) -> void:
	if app_state != AppState.HOME:
		return
	_build_preview_fortress(level_num)

func _build_preview_fortress(level_num: int) -> void:
	if env != null:
		env.set_level_backdrop(level_num)
	for c in fortress_root.get_children():
		c.queue_free()
	for c in projectiles_root.get_children():
		c.queue_free()
	blocks.clear()
	fighters.clear()
	var lv := GameData.get_level(clampi(level_num, 1, 300))
	var built := FortressBuilder.build_level(
		fortress_root,
		lv,
		func(_a, _b, _c): pass,
		func(_a): pass,
		func(_a, _b): pass
	)
	blocks = built["blocks"]
	fighters = built["fighters"]

func _block_unavailable_replay(level_num: int) -> bool:
	if SaveManager.can_replay_level(level_num):
		return false
	if app_state != AppState.HOME:
		ui.hide_result()
		enter_home()
	if home_hub != null:
		home_hub.notify_replay_limit(level_num)
	return true

func start_gameplay(level_num: int) -> void:
	if _block_unavailable_replay(level_num):
		return
	SaveManager.update_life_regen()
	if int(SaveManager.data.get("lives", 3)) <= 0:
		enter_home()
		if home_hub != null and home_hub.has_method("notify_no_lives"):
			home_hub.notify_no_lives()
		return
	var frontier: int = int(SaveManager.data.get("highest_level", 1))
	if level_num > frontier:
		level_num = frontier
	_show_loading(level_num)

func _begin_gameplay(level_num: int) -> void:
	if _block_unavailable_replay(level_num):
		return
	app_state = AppState.PLAYING
	SaveManager.sync_weapon_recharges(GameData.weapons_by_id)
	AudioManager.set_music_state("battle")
	home_hub.hide_hub()
	env.set_home_mode(false)
	cannon.visible = true
	ui.set_hud_visible(true)
	selected_weapon_id = str(SaveManager.data.get("selected_weapon", "standard"))
	if not SaveManager.is_weapon_unlocked(selected_weapon_id):
		selected_weapon_id = "standard"
	ui.select_weapon(selected_weapon_id)
	load_level(level_num)

func load_level(level_num: int) -> void:
	if _block_unavailable_replay(clampi(level_num, 1, 300)):
		return
	current_level_num = clampi(level_num, 1, 300)
	if env != null:
		env.set_level_backdrop(current_level_num)
	current_level_data = GameData.get_level(current_level_num)
	_level_ended = false
	_life_consumed_this_run = false
	_settle_timer = 0.0
	shots_budget = max(1, int(current_level_data.get("shot_budget", 12)))
	shots_left = shots_budget
	max_stronghold_hp = float(current_level_data.get("stronghold_hp", 1000))
	stronghold_hp = max_stronghold_hp
	max_armor = float(current_level_data.get("armor", 200))
	armor = max_armor
	cannon.clear_trajectory()
	ui.hide_result()
	ui.close_recharge_prompt()

	for c in fortress_root.get_children():
		c.queue_free()
	for c in projectiles_root.get_children():
		c.queue_free()
	blocks.clear()
	fighters.clear()

	var built := FortressBuilder.build_level(
		fortress_root,
		current_level_data,
		_on_block_destroyed,
		_on_block_damaged,
		_on_fighter_eliminated
	)
	blocks = built["blocks"]
	for b in blocks:
		b.block_chipped.connect(_on_block_chipped)
		b.block_crumbled.connect(_on_block_crumbled)
	fighters = built["fighters"]
	total_fighters = fighters.size()
	# v0.15.4: tight tactical ammo — shots actually needed to clear the ribat plus 1-2 spares.
	shots_budget = FortressBuilder.shot_budget_for(current_level_num, total_fighters, str(built.get("blueprint_id", "")), bool(current_level_data.get("is_boss", false)))
	shots_left = shots_budget
	eliminated_fighters = 0

	var top_y := 0.0
	var min_x := 0.0
	var max_x := 0.0
	for b in blocks:
		if is_instance_valid(b):
			top_y = maxf(top_y, b.position.y + b.block_size.y * 0.5)
			min_x = minf(min_x, b.position.x - b.block_size.x * 0.5)
			max_x = maxf(max_x, b.position.x + b.block_size.x * 0.5)
	var span_x := max_x - min_x
	if env != null and env.has_method("set_gameplay_framing"):
		env.set_gameplay_framing(top_y, span_x)
	if cannon != null and cannon.has_method("set_framing_for_height"):
		cannon.set_framing_for_height(top_y)
	# Tall framing pulls the camera back by different amounts, so park the cannon
	# a fixed distance in front of the camera. Otherwise it drops below the screen
	# on mid-tall ribats (Level 6 / Level 10) or covers the lower stories.
	if top_y >= 8.2 and cannon != null and env != null and env.camera != null:
		var cam: Camera3D = env.camera
		var fwd: Vector3 = -cam.global_transform.basis.z
		var park: Vector3 = cam.global_position + fwd * 6.0
		park.y = cam.global_position.y - 3.2
		cannon.global_position = park

	special_ammo_left.clear()
	SaveManager.sync_weapon_recharges(GameData.weapons_by_id)
	for w in GameData.weapons:
		var lim := int(w.get("per_level_limit", -1))
		if lim > 0:
			special_ammo_left[str(w["id"])] = lim
	ui.rebuild_quick_bar(special_ammo_left)
	if not can_fire_weapon(selected_weapon_id):
		selected_weapon_id = "standard"
		ui.select_weapon("standard", false)
	_refresh_hud()
	ui.hide_aim_hint()
	if current_level_num == 1 and not SaveManager.is_onboarding_level1_done():
		ui.show_level1_tutorial()
	else:
		ui.hide_level1_tutorial()

func _process(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta
	if app_state != AppState.PLAYING or _level_ended:
		return

	if shots_left <= 0 and projectiles_root.get_child_count() == 0:
		_settle_timer += delta
		if _settle_timer >= 3.2:
			_trigger_defeat()
	else:
		_settle_timer = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if app_state != AppState.PLAYING or _modal_open or _level_ended:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_is_aiming = true
				_aim_at_screen_pos(event.position, true)
			elif _is_aiming:
				_is_aiming = false
				_try_fire()
	elif event is InputEventMouseMotion and _is_aiming:
		_aim_at_screen_pos(event.position, true)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_is_aiming = true
			_aim_at_screen_pos(event.position, true)
		elif _is_aiming:
			_is_aiming = false
			_try_fire()
	elif event is InputEventScreenDrag and _is_aiming:
		_aim_at_screen_pos(event.position, true)

func _aim_at_screen_pos(screen_pos: Vector2, show_reticle: bool) -> void:
	if env == null or env.camera == null:
		return
	var ray_orig := env.camera.project_ray_origin(screen_pos)
	var ray_dir := env.camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(ray_orig, ray_orig + ray_dir * 65.0)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)

	var target: Vector3
	if not hit.is_empty():
		target = hit.get("position")
	else:
		if absf(ray_dir.z) < 0.0001:
			return
		var t := -ray_orig.z / ray_dir.z
		if t <= 0.0:
			return
		target = ray_orig + ray_dir * t

	target.x = clampf(target.x, -7.5, 7.5)
	target.y = clampf(target.y, 0.25, 16.0)
	target.z = clampf(target.z, -5.5, 5.5)

	var wdata := GameData.get_weapon(selected_weapon_id)
	cannon.set_aim_target(target, float(wdata.get("speed", 36.0)), show_reticle)

func get_special_ammo_left(weapon_id: String) -> int:
	var w := GameData.get_weapon(weapon_id)
	var lim := int(w.get("per_level_limit", -1))
	if lim < 0:
		return -1
	return int(special_ammo_left.get(weapon_id, 0))

func can_fire_weapon(weapon_id: String) -> bool:
	if not SaveManager.is_weapon_unlocked(weapon_id):
		return false
	if SaveManager.is_recharging_weapon(weapon_id) and SaveManager.get_weapon_charges(weapon_id) <= 0:
		return false
	var lim := get_special_ammo_left(weapon_id)
	return lim < 0 or lim > 0

func _try_fire() -> void:
	if shots_left <= 0 or _fire_cooldown > 0.0 or _modal_open or _level_ended:
		return
	if not can_fire_weapon(selected_weapon_id):
		selected_weapon_id = "standard"
		ui.select_weapon("standard", false)
		return
	if SaveManager.is_recharging_weapon(selected_weapon_id):
		if not SaveManager.consume_weapon_charge(selected_weapon_id):
			selected_weapon_id = "standard"
			ui.select_weapon("standard", false)
			return
	_fired_weapon_id = selected_weapon_id
	shots_left -= 1
	if special_ammo_left.has(_fired_weapon_id):
		var rem := maxi(0, int(special_ammo_left[_fired_weapon_id]) - 1)
		special_ammo_left[_fired_weapon_id] = rem
		ui.update_quick_ammo(special_ammo_left)
		if rem <= 0 or (SaveManager.is_recharging_weapon(_fired_weapon_id) and SaveManager.get_weapon_charges(_fired_weapon_id) <= 0):
			selected_weapon_id = "standard"
			ui.select_weapon("standard", false)
	_fire_cooldown = 0.35
	ui.hide_aim_hint()
	cannon.fire()
	_refresh_hud()

func _on_weapon_selected(weapon_id: String) -> void:
	if SaveManager.is_weapon_unlocked(weapon_id):
		if app_state == AppState.PLAYING and not can_fire_weapon(weapon_id):
			selected_weapon_id = "standard"
			ui.select_weapon("standard", false)
		else:
			selected_weapon_id = weapon_id

func _on_instant_recharge_requested(weapon_id: String) -> void:
	if app_state != AppState.PLAYING or _level_ended:
		return
	var result := SaveManager.instant_recharge_weapon(weapon_id)
	if bool(result.get("ok", false)):
		# A purchased charge must be immediately usable, even after reaching this level's limit.
		if special_ammo_left.has(weapon_id) and int(special_ammo_left[weapon_id]) <= 0:
			special_ammo_left[weapon_id] = 1
		ui.close_recharge_prompt()
		ui.update_quick_ammo(special_ammo_left)
		ui.select_weapon(weapon_id)
		AudioManager.play_sfx("ui_click", -2.0, 0.05, 30)
	else:
		ui.show_recharge_feedback(result)

func _on_cannon_fired(muzzle_pos: Vector3, launch_vel: Vector3) -> void:
	var wid := _fired_weapon_id if _fired_weapon_id != "" else selected_weapon_id
	var wdata := GameData.get_weapon(wid)
	var dmg := SaveManager.get_weapon_damage(wid)
	_spawn_projectile(muzzle_pos, launch_vel, wdata, dmg, false)
	vfx.spawn_explosion(muzzle_pos, 0.75, Color(1.0, 0.75, 0.28), "standard")
	env.add_camera_shake(0.24)
	AudioManager.play_sfx("cannon_fire", -1.5, 0.06, 80)
	AudioManager.play_sfx("shell_whistle", -9.0, 0.08, 120)

func _spawn_projectile(pos: Vector3, vel: Vector3, wdata: Dictionary, dmg: float, is_bomblet: bool) -> void:
	var proj := ShellProjectile.new()
	proj.setup(pos, vel, wdata, dmg, is_bomblet)
	proj.detonated.connect(_on_projectile_detonated)
	proj.cluster_split_requested.connect(_on_cluster_split)
	projectiles_root.add_child(proj)

func _on_cluster_split(pos: Vector3, vel: Vector3, wdata: Dictionary, base_dmg: float) -> void:
	vfx.spawn_explosion(pos, 1.1, Color(1.0, 0.65, 0.15), "standard")
	var count := int(wdata.get("bomblet_count", 5))
	for i in range(count):
		var ang := float(i) / float(count) * TAU
		var spread := Vector3(cos(ang) * 3.2, -randf_range(0.5, 1.8), sin(ang) * 2.2)
		_spawn_projectile(pos, vel + spread, wdata, base_dmg * 0.44, true)

func _blocks_touch(a: FortressBlock, b: FortressBlock) -> bool:
	var aa := AABB(-a.block_size * 0.5, a.block_size)
	var bb := AABB(-b.block_size * 0.5, b.block_size)
	aa = a.global_transform * aa
	bb = b.global_transform * bb
	var d := Vector3.ZERO
	for k in range(3):
		d[k] = maxf(0.0, maxf(bb.position[k] - aa.end[k], aa.position[k] - bb.end[k]))
	return d.length() <= 0.06

func _refresh_structure() -> void:
	# Bottom-up propagation releases every piece whose balance was lost.
	# Balanced towers remain fixed so a local hit cannot topple the whole ribat.
	var ordered: Array = []
	for b in blocks:
		if is_instance_valid(b) and not b.is_removed():
			if b.freeze:
				ordered.append(b)
			else:
				b.wake_physics()
	ordered.sort_custom(func(a, b): return a._initial_pos.y < b._initial_pos.y)
	for _pass in range(maxi(2, ordered.size())):
		var changed := false
		for b in ordered:
			if is_instance_valid(b) and b.freeze:
				b.check_structural_support()
				if not b.freeze:
					changed = true
		if not changed:
			break

func _on_projectile_detonated(pos: Vector3, wdata: Dictionary, base_dmg: float, impact_dir: Vector3 = Vector3(0, 0, -1), direct_hit_body: Object = null) -> void:
	var radius := float(wdata.get("radius", 0.65))
	var special := str(wdata.get("special", "balanced"))
	var wid := str(wdata.get("id", "standard"))
	var accent := Color.html(str(wdata.get("accent_color", "#FF6B1A")))
	var vfx_style := "smoke" if special == "smoke_weaken" else ("emp" if special == "emp_shock" else "standard")

	vfx.spawn_explosion(pos, maxf(radius, 0.85), accent, vfx_style)
	env.add_camera_shake(clampf(radius * 0.24, 0.12, 0.40))
	if radius >= 1.2 or wid == "barrel_blast":
		AudioManager.play_sfx("explosion_heavy", -1.0, 0.08, 60)
	else:
		AudioManager.play_sfx("explosion_small", -2.0, 0.10, 60)

	if special == "emp_shock" and armor > 0.0:
		armor = max(0.0, armor - base_dmg * 1.4)

	var aff: Dictionary = wdata.get("affinity", {})
	var impulse_mult := float(wdata.get("impulse_multiplier", 1.0))
	var target: FortressBlock = null
	if direct_hit_body != null and is_instance_valid(direct_hit_body):
		if direct_hit_body is FortressBlock:
			target = direct_hit_body as FortressBlock
		elif direct_hit_body is EnemyFighter:
			(direct_hit_body as EnemyFighter).direct_hit()

	# A direct hit on a fighter or a delayed/barrel blast affects only the nearest
	# structural piece at full strength.
	if target == null and direct_hit_body == null:
		var nearest := radius
		for b in blocks:
			if is_instance_valid(b) and not b.is_removed():
				var d: float = b.distance_to_surface(pos)
				if d <= nearest:
					nearest = d
					target = b

	var broad := wid in ["he", "barrel_blast", "cluster", "smoke", "flash", "emp"]
	var neighbor_fraction := 0.45 if broad else 0.25
	for b in blocks:
		if not is_instance_valid(b) or b.is_removed():
			continue
		var is_direct: bool = target != null and b == target
		var surf_dist: float = b.distance_to_surface(pos)
		var affected := is_direct
		if not affected:
			if target != null:
				affected = _blocks_touch(target, b)
				# Wide specialist shells retain a little extra reach, still local.
				if not affected and broad and surf_dist <= radius * 0.65:
					affected = true
			else:
				affected = surf_dist <= minf(radius, 0.55)
		if not affected:
			continue

		var falloff := 1.0 if is_direct else neighbor_fraction
		var mult := float(aff.get(b.material_id, 1.0))
		if special == "smoke_weaken":
			b.apply_weaken()
		elif special == "emp_shock":
			b.apply_emp()
		elif special == "fire_dot":
			b.apply_dot(float(wdata.get("dot_dps", 32.0)) * falloff, float(wdata.get("dot_duration", 4.5)), Color(1.0, 0.42, 0.08))
		elif special == "thermite_melt":
			b.apply_dot(float(wdata.get("dot_dps", 48.0)) * falloff, float(wdata.get("dot_duration", 4.0)), Color(1.0, 0.85, 0.35))

		var damage := base_dmg * falloff
		# Standard and other focused shells chip adjacent load-bearing pieces;
		# removing those pieces still requires aiming at them.
		if not is_direct and not broad and b.material_id not in ["glass", "crate"]:
			var effective := damage * mult * (1.5 if b.is_weakened else 1.0) * (1.35 if b.armor_stripped else 1.0)
			if effective >= b.hp:
				damage = maxf(0.0, b.hp - 1.0) / maxf(0.001, mult * (1.5 if b.is_weakened else 1.0) * (1.35 if b.armor_stripped else 1.0))
		b.take_damage(damage, wid, mult, false, pos)

		# Only already-loose debris receives a small blast impulse. Intact,
		# supported masonry stays fixed until its supports are removed.
		if is_instance_valid(b) and not b.is_removed() and not b.freeze:
			var push_dir := b.global_position - pos
			if push_dir.length_squared() < 0.01:
				push_dir = impact_dir
			b.apply_central_impulse(push_dir.normalized() * b.mass * 0.65 * impulse_mult * falloff)

	for f in fighters:
		if not is_instance_valid(f) or not f.is_alive():
			continue
		var dist: float = f.global_position.distance_to(pos)
		if dist <= maxf(radius, 0.8):
			f.apply_blast(pos, 0.0, Vector3.ZERO, false)
		elif dist <= 7.0:
			f.trigger_panic()

	_refresh_structure()
	_refresh_hud()

func _on_block_chipped(pos: Vector3, color: Color, mat_id: String = "mudbrick") -> void:
	vfx.spawn_chip_chunks(pos, color, mat_id)

func _on_block_crumbled(block: FortressBlock, pos: Vector3, vel: Vector3) -> void:
	vfx.spawn_material_break(pos, block.block_size, block.material_id, block.base_color, vel, true)

func _on_block_damaged(amount: float) -> void:
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.35)
		armor -= absorbed
		stronghold_hp = max(0.0, stronghold_hp - (amount - absorbed) * 0.35)
	else:
		stronghold_hp = max(0.0, stronghold_hp - amount * 0.42)
	_refresh_hud()
	# Victory is only awarded when every fighter is eliminated.

func _on_block_destroyed(block: FortressBlock, pos: Vector3, is_explosive: bool) -> void:
	vfx.spawn_material_break(pos, block.block_size, block.material_id, block.base_color, block.linear_velocity, false)
	SaveManager.add_stat("blocks_destroyed", 1)

	block.collision_layer = 0
	block.collision_mask = 0
	_refresh_structure()
	# Fighters fall only when the surface beneath them is actually lost.

	if is_explosive:
		var barrel_weapon := {
			"id": "barrel_blast",
			"radius": 1.15,
			"special": "high_radius",
			"impulse_multiplier": 1.0,
			"accent_color": "#FF5500",
			"affinity": {"mudbrick": 1.5, "adobe": 1.5, "wood": 1.9, "infantry": 1.7}
		}
		call_deferred("_on_projectile_detonated", pos, barrel_weapon, 120.0, Vector3(0, 0.3, -1))

func _on_fighter_eliminated(fighter: EnemyFighter, pos: Vector3) -> void:
	vfx.spawn_ghost(pos)
	AudioManager.play_sfx("fighter_defeat", -7.0, 0.06, 160)
	SaveManager.add_stat("fighters_eliminated", 1)
	eliminated_fighters += 1
	fighters.erase(fighter)
	_refresh_hud()
	if _alive_fighters_count() <= 0 and not _level_ended:
		_trigger_victory()

func _alive_fighters_count() -> int:
	var c := 0
	for f in fighters:
		if is_instance_valid(f):
			c += 1
	return c

func _refresh_hud() -> void:
	if ui == null:
		return
	ui.update_battle_hud(
		current_level_num,
		str(current_level_data.get("name", "Desert Ribat")),
		stronghold_hp,
		max_stronghold_hp,
		eliminated_fighters,
		total_fighters,
		shots_left
	)

func _trigger_victory() -> void:
	if _level_ended:
		return
	if _block_unavailable_replay(current_level_num):
		return
	_level_ended = true
	ui.close_recharge_prompt()
	var base_dinar := float(current_level_data.get("base_dinar", 100))
	var diff := float(current_level_data.get("difficulty_factor", 1.0))
	var unused_ratio := float(shots_left) / float(max(1, shots_budget))
	var dinar_earned := int(round(base_dinar * diff * (1.0 + 0.2 * unused_ratio)))

	var boss_data := GameData.get_boss_for_level(current_level_num)
	var aqeeq_earned := int(boss_data.get("aqeeq", 0)) if not boss_data.is_empty() else 0
	if not boss_data.is_empty():
		dinar_earned += int(boss_data.get("dinar", 0))

	var replay := SaveManager.is_replay_level(current_level_num)
	_last_clear_was_replay = replay
	var prev_defeated: Array = SaveManager.data.get("defeated_bosses", []).duplicate()
	# record_level_clear applies the 33% replay cut, so pass the full first-clear amounts.
	var newly_unlocked: Array = SaveManager.record_level_clear(current_level_num, dinar_earned, aqeeq_earned, current_level_num if not boss_data.is_empty() else -1)
	if not replay:
		if not boss_data.is_empty() and not prev_defeated.has(current_level_num):
			_pending_boss_card_level = current_level_num
		for w in newly_unlocked:
			var wid := str(w.get("id", ""))
			if wid != "" and not _pending_new_weapons.has(wid):
				_pending_new_weapons.append(wid)
	if replay:
		dinar_earned = max(1, int(round(float(dinar_earned) * 0.33)))
		aqeeq_earned = 0
	_last_dinar_awarded = dinar_earned
	_last_aqeeq_awarded = aqeeq_earned
	ui.rebuild_quick_bar()
	AudioManager.play_sfx("victory_fanfare", -1.5, 0.0, 500)
	var to_home_tour := false
	if current_level_num == 1 and not SaveManager.is_home_tour_done():
		SaveManager.mark_onboarding_level1_done()
		to_home_tour = true
	ui.show_victory(current_level_num, dinar_earned, aqeeq_earned, shots_left, boss_data, newly_unlocked, replay, to_home_tour)

func _trigger_defeat() -> void:
	if _level_ended:
		return
	_level_ended = true
	ui.close_recharge_prompt()
	if not _life_consumed_this_run:
		_life_consumed_this_run = true
		SaveManager.consume_life()
	AudioManager.play_sfx("defeat_sting", -2.0, 0.0, 500)
	ui.show_defeat(current_level_num)
