extends Node

signal state_changed

const SAVE_PATH := "user://save.json"
const MAX_LIVES := 3
const LIFE_REGEN_SECONDS := 1800 # 30 minutes

var data: Dictionary = {}

func _ready() -> void:
	load_save()
	update_life_regen()

func _default_save() -> Dictionary:
	var w_levels := {}
	for w in GameData.weapons:
		w_levels[w["id"]] = 1
	return {
		"current_level": 1,
		"highest_level": 1,
		"dinar": 1200,
		"aqeeq": 15,
		"rank": 1,
		"xp": 0,
		"lives": MAX_LIVES,
		"last_life_loss_unix": 0,
		"weapon_levels": w_levels,
		"selected_weapon": "standard",
		"upgrade_tokens": 0,
		"defeated_bosses": [],
		"claimed_missions": [],
		"stats": {
			"levels_cleared": 0,
			"fighters_eliminated": 0,
			"blocks_destroyed": 0,
			"bosses_defeated": 0,
			"upgrades_bought": 0
		},
		"cosmetics": [],
		"onboarding_level1_done": false,
		"home_tour_done": false,
		"seen_weapons": [],
		"cards_tab_introduced": false,
		"seen_defeated_bosses": []
	}

func load_save() -> void:
	data = _default_save()
	var had_onboarding_key := false
	var had_tour_key := false
	var had_seen_weapons := false
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				had_onboarding_key = parsed.has("onboarding_level1_done")
				had_tour_key = parsed.has("home_tour_done")
				had_seen_weapons = parsed.has("seen_weapons")
				for k in parsed.keys():
					data[k] = parsed[k]
	if int(data.get("highest_level", 1)) > 1:
		if not had_onboarding_key:
			data["onboarding_level1_done"] = true
		if not had_tour_key:
			data["home_tour_done"] = true
		if not had_seen_weapons:
			var init_seen: Array = []
			for w in GameData.weapons:
				if is_weapon_unlocked(str(w["id"])):
					init_seen.append(str(w["id"]))
			data["seen_weapons"] = init_seen
	var wl: Dictionary = data.get("weapon_levels", {})
	for w in GameData.weapons:
		if not wl.has(w["id"]):
			wl[w["id"]] = 1
	data["weapon_levels"] = wl
	# Never allow a locked weapon to remain selected
	var sel := str(data.get("selected_weapon", "standard"))
	if not is_weapon_unlocked(sel):
		data["selected_weapon"] = "standard"

func save_game(emit_sig: bool = true) -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
	if emit_sig:
		state_changed.emit()

func is_weapon_unlocked(weapon_id: String) -> bool:
	var w := GameData.get_weapon(weapon_id)
	var req_level: int = int(w.get("unlock_level", 1))
	return int(data.get("highest_level", 1)) >= req_level

func get_unlocked_weapons() -> Array:
	var out: Array = []
	for w in GameData.weapons:
		if is_weapon_unlocked(str(w["id"])):
			out.append(w)
	return out

func get_newly_unlocked_weapons(prev_highest: int, new_highest: int) -> Array:
	var out: Array = []
	for w in GameData.weapons:
		var req: int = int(w.get("unlock_level", 1))
		if req > prev_highest and req <= new_highest:
			out.append(w)
	return out

func update_life_regen() -> int:
	var lives: int = int(data.get("lives", MAX_LIVES))
	if lives >= MAX_LIVES:
		data["last_life_loss_unix"] = 0
		return 0
	var now: int = int(Time.get_unix_time_from_system())
	var last_ts: int = int(data.get("last_life_loss_unix", now))
	if last_ts <= 0:
		data["last_life_loss_unix"] = now
		return LIFE_REGEN_SECONDS
	var elapsed: int = max(0, now - last_ts)
	if elapsed >= LIFE_REGEN_SECONDS:
		var gained: int = int(elapsed / LIFE_REGEN_SECONDS)
		lives = min(MAX_LIVES, lives + gained)
		data["lives"] = lives
		if lives >= MAX_LIVES:
			data["last_life_loss_unix"] = 0
			save_game()
			return 0
		else:
			data["last_life_loss_unix"] = last_ts + gained * LIFE_REGEN_SECONDS
			save_game()
	return max(0, LIFE_REGEN_SECONDS - (now - int(data["last_life_loss_unix"])))

func consume_life() -> void:
	update_life_regen()
	var lives: int = int(data.get("lives", MAX_LIVES))
	if lives > 0:
		if lives == MAX_LIVES:
			data["last_life_loss_unix"] = int(Time.get_unix_time_from_system())
		data["lives"] = lives - 1
		save_game()

func refill_lives() -> void:
	data["lives"] = MAX_LIVES
	data["last_life_loss_unix"] = 0
	save_game()

func get_weapon_level(weapon_id: String) -> int:
	var wl: Dictionary = data.get("weapon_levels", {})
	return int(wl.get(weapon_id, 1))

func get_weapon_damage(weapon_id: String) -> float:
	var w := GameData.get_weapon(weapon_id)
	var base: float = float(w.get("damage", 95))
	var lvl: int = get_weapon_level(weapon_id)
	return base * (1.0 + (lvl - 1) * 0.15)

func get_upgrade_cost(weapon_id: String) -> int:
	var w := GameData.get_weapon(weapon_id)
	var base_cost: float = float(w.get("upgrade_cost", 500))
	var lvl: int = get_weapon_level(weapon_id)
	return int(round(base_cost * pow(1.5, lvl - 1)))

func upgrade_weapon(weapon_id: String, use_token: bool = false) -> bool:
	if not is_weapon_unlocked(weapon_id):
		return false
	var lvl := get_weapon_level(weapon_id)
	if lvl >= 10:
		return false
	if use_token:
		if int(data.get("upgrade_tokens", 0)) <= 0:
			return false
		data["upgrade_tokens"] = int(data["upgrade_tokens"]) - 1
	else:
		var cost := get_upgrade_cost(weapon_id)
		if int(data.get("dinar", 0)) < cost:
			return false
		data["dinar"] = int(data["dinar"]) - cost
	data["weapon_levels"][weapon_id] = lvl + 1
	add_stat("upgrades_bought", 1)
	save_game()
	return true

func add_currency(dinar_delta: int, aqeeq_delta: int = 0) -> void:
	data["dinar"] = max(0, int(data.get("dinar", 0)) + dinar_delta)
	data["aqeeq"] = max(0, int(data.get("aqeeq", 0)) + aqeeq_delta)
	save_game()

func add_xp(amount: int) -> void:
	var xp: int = int(data.get("xp", 0)) + amount
	var rank: int = int(data.get("rank", 1))
	while xp >= rank * 150:
		xp -= rank * 150
		rank += 1
	data["xp"] = xp
	data["rank"] = rank

func add_stat(stat_key: String, amount: int) -> void:
	var st: Dictionary = data.get("stats", {})
	st[stat_key] = int(st.get(stat_key, 0)) + amount
	data["stats"] = st

func is_replay_level(level_num: int) -> bool:
	return level_num < int(data.get("highest_level", 1))

func record_level_clear(level_num: int, dinar_earned: int, aqeeq_earned: int, boss_level: int = -1) -> Array:
	var prev_highest: int = int(data.get("highest_level", 1))
	var replay := level_num < prev_highest
	# Caller passes the full first-clear amounts. Replay pays 33% of those.
	if replay:
		dinar_earned = max(1, int(round(float(dinar_earned) * 0.33)))
		if aqeeq_earned > 0:
			aqeeq_earned = int(round(float(aqeeq_earned) * 0.33))
		else:
			aqeeq_earned = 0
	data["dinar"] = int(data.get("dinar", 0)) + dinar_earned
	data["aqeeq"] = int(data.get("aqeeq", 0)) + aqeeq_earned
	if not replay:
		if level_num >= prev_highest:
			data["highest_level"] = min(300, level_num + 1)
		data["current_level"] = min(300, level_num + 1)
		add_stat("levels_cleared", 1)
		add_xp(80 + level_num * 5)
		if boss_level > 0:
			var defeated: Array = data.get("defeated_bosses", [])
			if not defeated.has(boss_level):
				defeated.append(boss_level)
				data["defeated_bosses"] = defeated
			add_stat("bosses_defeated", 1)
	var unlocked: Array = []
	if not replay:
		unlocked = get_newly_unlocked_weapons(prev_highest, int(data["highest_level"]))
	save_game()
	return unlocked


func is_onboarding_level1_done() -> bool:
	return bool(data.get("onboarding_level1_done", false)) or int(data.get("highest_level", 1)) > 1

func mark_onboarding_level1_done() -> void:
	if not bool(data.get("onboarding_level1_done", false)):
		data["onboarding_level1_done"] = true
		save_game()

func is_home_tour_done() -> bool:
	return bool(data.get("home_tour_done", false))

func mark_home_tour_done() -> void:
	if not bool(data.get("home_tour_done", false)):
		data["home_tour_done"] = true
		save_game()

func get_unseen_unlocked_weapons() -> Array:
	var seen: Array = data.get("seen_weapons", [])
	var out: Array = []
	for w in GameData.weapons:
		var wid := str(w["id"])
		if is_weapon_unlocked(wid) and not seen.has(wid):
			out.append(wid)
	return out

func has_unseen_weapons() -> bool:
	return get_unseen_unlocked_weapons().size() > 0

func mark_weapons_seen(ids: Array) -> void:
	var seen: Array = data.get("seen_weapons", [])
	var changed := false
	for wid in ids:
		var s := str(wid)
		if not seen.has(s):
			seen.append(s)
			changed = true
	if changed:
		data["seen_weapons"] = seen
		save_game(false)

func is_cards_tab_introduced() -> bool:
	return bool(data.get("cards_tab_introduced", false))

func mark_cards_tab_introduced() -> void:
	if not bool(data.get("cards_tab_introduced", false)):
		data["cards_tab_introduced"] = true
		save_game(false)

func get_unseen_defeated_bosses() -> Array:
	var defeated: Array = data.get("defeated_bosses", [])
	var seen: Array = data.get("seen_defeated_bosses", [])
	var out: Array = []
	for blv in defeated:
		var lv := int(blv)
		if not seen.has(lv):
			out.append(lv)
	return out

func has_unseen_cards() -> bool:
	return (not is_cards_tab_introduced()) or get_unseen_defeated_bosses().size() > 0

func mark_defeated_bosses_seen(levels: Array) -> void:
	var seen: Array = data.get("seen_defeated_bosses", [])
	var changed := false
	for blv in levels:
		var lv := int(blv)
		if not seen.has(lv):
			seen.append(lv)
			changed = true
	if changed:
		data["seen_defeated_bosses"] = seen
		save_game(false)

func select_weapon(weapon_id: String) -> void:
	if is_weapon_unlocked(weapon_id):
		data["selected_weapon"] = weapon_id
		save_game()
