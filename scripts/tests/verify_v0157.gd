extends SceneTree

# Run with an isolated HOME/XDG_DATA_HOME to protect the player's save.
# godot --headless --fixed-fps 60 --path . --script res://scripts/tests/verify_v0157.gd
# Add -- --render (without --headless) to capture preview frames.

var game
var sm
var gd
var checks := 0
var failures := 0
var render := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", message)

func steps(n: int) -> void:
	for i in range(n):
		await physics_frame

func load_lv(lv: int) -> void:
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

func angle_of(b) -> float:
	var q: Quaternion = b.global_transform.basis.orthonormalized().get_rotation_quaternion()
	return rad_to_deg(q.angle_to(Quaternion.IDENTITY))

func snapshot() -> Dictionary:
	var blocks := []
	var fighters := []
	for b in game.blocks:
		blocks.append({"node": b, "pos": b.global_position, "basis": b.global_transform.basis})
	for f in game.fighters:
		fighters.append({"node": f, "pos": f.global_position})
	return {"blocks": blocks, "fighters": fighters}

func summary(initial: Dictionary) -> Dictionary:
	var removed := 0
	var collapsed := 0
	var released := 0
	var max_move := 0.0
	var dead := 0
	for e in initial["blocks"]:
		var b = e["node"]
		if not is_instance_valid(b) or b.is_removed():
			removed += 1
		else:
			var d: float = b.global_position.distance_to(e["pos"])
			max_move = maxf(max_move, d)
			if b.is_collapsed() or d > 0.75:
				collapsed += 1
			if not b.freeze:
				released += 1
	for e in initial["fighters"]:
		if not alive(e["node"]):
			dead += 1
	return {
		"blocks": initial["blocks"].size(),
		"removed": removed,
		"collapsed": collapsed,
		"released": released,
		"max_move": snappedf(max_move, 0.001),
		"dead": dead,
		"fighters": initial["fighters"].size()
	}

func shoot(b, damage: float = -1.0) -> void:
	var w: Dictionary = gd.get_weapon("standard")
	var dmg: float = float(w.get("damage", 95)) if damage < 0.0 else damage
	var pos: Vector3 = b.global_position + Vector3(0, 0, b.block_size.z * 0.5)
	game._on_projectile_detonated(pos, w, dmg, Vector3(0, 0, -1), b)

func capture(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	check(err == OK, "capture " + path)
	print("CAPTURE ", path)

func top_beam():
	var beam = null
	for b in game.blocks:
		if is_instance_valid(b) and b.block_size.x > 4.0 and not b.has_meta("layout_ornament"):
			if beam == null or b.global_position.y > beam.global_position.y:
				beam = b
	return beam

func run() -> void:
	seed(157)
	render = "--render" in OS.get_cmdline_user_args()
	if render:
		root.size = Vector2i(1080, 1920)
	sm = root.get_node("SaveManager")
	gd = root.get_node("GameData")
	sm.data = sm._default_save()
	sm.data["onboarding_level1_done"] = true
	sm.data["home_tour_done"] = true
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await steps(2)
	if is_instance_valid(game.splash):
		game.splash.queue_free()
		game.splash = null

	if render:
		await render_previews()
	else:
		await verify()

	print("RESULT checks=", checks, " failures=", failures)
	game.queue_free()
	await steps(2)
	quit(1 if failures > 0 else 0)

func verify() -> void:
	check(is_equal_approx(float(gd.get_weapon("standard")["radius"]), 0.65), "Standard blast radius unchanged")
	check(is_equal_approx(float(gd.get_weapon("he")["radius"]), 1.25), "HE blast radius unchanged")

	for lv in [1, 5, 12, 15, 16, 20]:
		await load_lv(lv)
		var initial := snapshot()
		var max_move := 0.0
		var max_angle := 0.0
		for i in range(120):
			await physics_frame
			for e in initial["blocks"]:
				var b = e["node"]
				if is_instance_valid(b):
					max_move = maxf(max_move, b.global_position.distance_to(e["pos"]))
					var before: Quaternion = (e["basis"] as Basis).orthonormalized().get_rotation_quaternion()
					var after: Quaternion = b.global_transform.basis.orthonormalized().get_rotation_quaternion()
					max_angle = maxf(max_angle, rad_to_deg(before.angle_to(after)))
		var st := summary(initial)
		print("STABILITY level=", lv, " ", st, " max_angle=", max_angle)
		check(max_move < 0.001 and max_angle < 0.1 and st["removed"] == 0 and st["collapsed"] == 0 and st["released"] == 0 and st["dead"] == 0, "Level %d stable before firing" % lv)

	# 13 is the right-hand pillar whose removal recreates the reported screenshot.
	# 15 is the upper right scaffold directly beneath the beam's supporting slab.
	for target_index in [13, 15, 9]:
		await load_lv(16)
		var initial := snapshot()
		var beam = top_beam()
		var start: Vector3 = beam.global_position
		var start_right: Vector3 = beam.global_transform * Vector3(beam.block_size.x * 0.5, 0, 0)
		var riders := []
		for f in game.fighters:
			if f.global_position.y > start.y + beam.block_size.y * 0.5:
				riders.append({"node": f, "y": f.global_position.y, "max_drop": 0.0})
		var target = game.blocks[target_index]
		print("TARGET index=", target_index, " pos=", target.global_position, " size=", target.block_size)
		target.take_damage(10000.0, "standard")
		check(not is_instance_valid(target) or target.is_removed(), "Support removed")
		check(not beam.freeze and not beam.sleeping, "Beam released immediately")

		var max_drop := 0.0
		var max_angle := 0.0
		var max_right_drop := 0.0
		var last_drop := 0.0
		var last_angle := 0.0
		for i in range(180):
			await physics_frame
			if is_instance_valid(beam) and not beam._fade_started:
				last_drop = start.y - beam.global_position.y
				last_angle = angle_of(beam)
				max_drop = maxf(max_drop, last_drop)
				max_angle = maxf(max_angle, last_angle)
				var right_end: Vector3 = beam.global_transform * Vector3(beam.block_size.x * 0.5, 0, 0)
				max_right_drop = maxf(max_right_drop, start_right.y - right_end.y)
			for r in riders:
				if is_instance_valid(r["node"]):
					r["max_drop"] = maxf(float(r["max_drop"]), float(r["y"]) - r["node"].global_position.y)
			if (i + 1) % 30 == 0:
				print("  t=", float(i + 1) / 60.0, " beam_drop=", snappedf(last_drop, 0.001), " angle=", snappedf(last_angle, 0.01))
		var killed := 0
		var drops := []
		for r in riders:
			if not alive(r["node"]):
				killed += 1
			drops.append(snappedf(float(r["max_drop"]), 0.001))
		print("COLLAPSE target=", target_index, " max_drop=", snappedf(max_drop, 0.001), " max_angle=", snappedf(max_angle, 0.01), " right_end_drop=", snappedf(max_right_drop, 0.001), " top_fighters_dead=", killed, "/", riders.size(), " fighter_drops=", drops, " summary=", summary(initial))
		if target_index == 15:
			# The intact pillar below this upper scaffold catches the tilted beam.
			check(max_right_drop > 3.0 and max_angle > 30.0, "Level 16 beam tips onto the lower right pillar")
		else:
			check(max_drop > 2.0 and max_angle > 30.0, "Level 16 beam tips and falls after removing support %d" % target_index)
		check(riders.size() == 3 and killed >= 2, "Fighters on Level 16 beam eliminated")

	# Decorative removal.
	await load_lv(16)
	var initial := snapshot()
	var decor = game.blocks[27]
	decor.take_damage(10000.0, "standard")
	await steps(180)
	var st := summary(initial)
	print("DECORATIVE level=16 ", st)
	check(st["removed"] == 1 and st["collapsed"] == 0 and st["dead"] == 0, "Removing top decoration leaves Level 16 standing")

	# Non-lethal blast directly beside fighters.
	await load_lv(16)
	initial = snapshot()
	for f in game.fighters:
		f.apply_blast(f.global_position, 1000.0, Vector3(10, 10, 10), true)
	var beam = top_beam()
	var hp_before: float = beam.hp
	# A real high-explosive detonation next to a fighter must not kill by splash.
	var nearby = game.fighters[0]
	var he: Dictionary = gd.get_weapon("he")
	game._on_projectile_detonated(nearby.global_position + Vector3(0, 0, 0.1), he, 1.0, Vector3(0, 0, -1), null)
	check(alive(nearby), "High-explosive splash does not kill a nearby fighter")
	shoot(beam)
	await steps(180)
	st = summary(initial)
	print("STANDARD beam chip level=16 hp=", hp_before, "->", beam.hp if is_instance_valid(beam) else 0, " ", st)
	check(st["dead"] == 0 and st["collapsed"] == 0, "Blast and Standard Shell chip do not kill fighters or collapse Level 16")

	for lv in [1, 5, 12, 15, 16, 20]:
		await load_lv(lv)
		initial = snapshot()
		var base = null
		for b in game.blocks:
			if b.has_meta("layout_ornament"):
				continue
			if b.global_position.y - b.block_size.y * 0.5 <= 0.03 and b.is_pillar:
				if base == null or b.block_size.x * b.block_size.z > base.block_size.x * base.block_size.z:
					base = b
		if base == null:
			# Some levels stand on a wide ground slab rather than pillars.
			for b in game.blocks:
				if not b.has_meta("layout_ornament") and b.global_position.y - b.block_size.y * 0.5 <= 0.03 and not b._dependents.is_empty():
					if base == null or b.block_size.x * b.block_size.z > base.block_size.x * base.block_size.z:
						base = b
		if base == null:
			check(false, "Found base for level %d" % lv)
			continue
		print("BASE level=", lv, " index=", game.blocks.find(base), " material=", base.material_id, " pos=", base.global_position, " size=", base.block_size, " hp=", base.hp)
		shoot(base)
		await steps(180)
		st = summary(initial)
		print("STANDARD base level=", lv, " ", st)
		check(int(st["collapsed"]) + int(st["removed"]) < int(initial["blocks"].size() * 0.5), "Single Standard Shell does not destroy level %d" % lv)
		check(int(st["dead"]) < int(initial["fighters"].size()), "Single Standard Shell does not eliminate all fighters on level %d" % lv)

	# Shared header across all four tabs.
	game.enter_home()
	for tab in ["home", "weapons", "wanted", "shop"]:
		game.home_hub.switch_tab(tab)
		await steps(2)
		var hub = game.home_hub
		var bar: HBoxContainer = hub._top_bar
		var widths := []
		for i in range(mini(3, bar.get_child_count())):
			widths.append((bar.get_child(i) as Control).size.x)
		print("HEADER tab=", tab, " children=", bar.get_child_count(), " widths=", widths)
		check(hub.find_child("RibatRaidBrand", true, false) == null, "No duplicate title on " + tab)
		check(bar.get_child_count() == 4, "Header contains three resources and settings on " + tab)
		if widths.size() == 3:
			check(absf(float(widths[0]) - float(widths[1])) < 2.0 and absf(float(widths[1]) - float(widths[2])) < 2.0, "Equal resource widths on " + tab)

func render_previews() -> void:
	await load_lv(16)
	await steps(20)
	await capture("/tmp/rib12/physics_before.png")
	game.blocks[13].take_damage(10000.0, "standard")
	await steps(30)
	await capture("/tmp/rib12/physics_mid.png")
	await steps(30)
	await capture("/tmp/rib12/physics_1s.png")
	await steps(60)
	await capture("/tmp/rib12/physics_2s.png")
	await steps(60)
	await capture("/tmp/rib12/physics_3s.png")

	sm.data["highest_level"] = 16
	sm.data["current_level"] = 16
	sm.data["dinar"] = 5769
	sm.data["aqeeq"] = 65
	sm.data["lives"] = 2
	sm.data["last_life_loss_unix"] = int(Time.get_unix_time_from_system()) - 75
	game.enter_home()
	for tab in ["home", "weapons", "wanted", "shop"]:
		game.home_hub.switch_tab(tab)
		for i in range(12):
			await process_frame
		await capture("/tmp/rib12/ui_" + tab + ".png")
