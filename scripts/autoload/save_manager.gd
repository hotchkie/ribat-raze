extends Node

signal state_changed

const SAVE_PATH := "user://save.json"
const MAX_LIVES := 3
const LIFE_REGEN_SECONDS := 1800 # 30 minutes

var data: Dictionary = {}
var debug_local_date_override: String = ""

var daily_replays_day: String:
	get:
		return str(data.get("daily_replays_day", ""))
	set(value):
		data["daily_replays_day"] = value

var daily_replayed_levels: Array:
	get:
		var value = data.get("daily_replayed_levels", [])
		return value if value is Array else []
	set(value):
		data["daily_replayed_levels"] = value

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
		"weapon_charges": {},
		"selected_weapon": "standard",
		"upgrade_tokens": 0,
		"defeated_bosses": [],
		"claimed_missions": [],
		"daily_missions": {"date": "", "progress": {}, "claimed": [], "bonus_claimed": false},
		"daily_replays_day": "",
		"daily_replayed_levels": [],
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
	sync_weapon_recharges(GameData.weapons_by_id)
	sync_daily_missions()
	sync_daily_replays()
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

# ==============================================================================
# REAL-TIME SPECIAL WEAPON RECHARGE (WALL CLOCK, INCLUDING WHILE APP IS CLOSED)
# ==============================================================================
func is_recharging_weapon(weapon_id: String) -> bool:
	if weapon_id == "standard" or not GameData.weapons_by_id.has(weapon_id):
		return false
	var w: Dictionary = GameData.weapons_by_id[weapon_id]
	return int(w.get("recharge_seconds", 0)) > 0 and int(w.get("max_charges", -1)) > 0

func sync_weapon_recharges(weapons_by_id: Dictionary) -> void:
	var existing = data.get("weapon_charges", {})
	var changed := false
	if typeof(existing) != TYPE_DICTIONARY:
		existing = {}
		changed = true
	var all_charges: Dictionary = existing
	data["weapon_charges"] = all_charges
	var now := int(Time.get_unix_time_from_system())

	for key in weapons_by_id.keys():
		var wid := str(key)
		var w: Dictionary = weapons_by_id[key]
		var max_c := int(w.get("max_charges", -1))
		var duration := int(w.get("recharge_seconds", 0))
		if wid == "standard" or max_c <= 0 or duration <= 0:
			continue
		if not is_weapon_unlocked(wid):
			continue
		if not all_charges.has(wid) or typeof(all_charges[wid]) != TYPE_DICTIONARY:
			all_charges[wid] = {"charges": max_c, "next_recharge_ts": 0}
			changed = true
			continue

		var state: Dictionary = all_charges[wid]
		var charges := clampi(int(state.get("charges", max_c)), 0, max_c)
		var next_ts := int(state.get("next_recharge_ts", 0))
		var before_c := int(state.get("charges", max_c))
		var before_ts := next_ts

		if charges >= max_c:
			charges = max_c
			next_ts = 0
		elif next_ts <= 0:
			next_ts = now + duration
		elif now >= next_ts:
			var gained := 1 + int((now - next_ts) / duration)
			charges = mini(max_c, charges + gained)
			if charges >= max_c:
				next_ts = 0
			else:
				next_ts += gained * duration
		elif next_ts - now > duration:
			# Keep the countdown bounded if the device clock was moved backwards.
			next_ts = now + duration

		if charges != before_c or next_ts != before_ts or not state.has("charges") or not state.has("next_recharge_ts"):
			state["charges"] = charges
			state["next_recharge_ts"] = next_ts
			changed = true

	if changed:
		# UI timers refresh in place; avoid rebuilding the whole home page.
		save_game(false)

func get_weapon_charges(weapon_id: String) -> int:
	if weapon_id == "standard":
		return -1
	if not is_recharging_weapon(weapon_id):
		return 0
	sync_weapon_recharges(GameData.weapons_by_id)
	var all_charges: Dictionary = data.get("weapon_charges", {})
	if not all_charges.has(weapon_id):
		return 0
	return int(all_charges[weapon_id].get("charges", 0))

func get_weapon_recharge_remaining_sec(weapon_id: String) -> int:
	if not is_recharging_weapon(weapon_id):
		return 0
	sync_weapon_recharges(GameData.weapons_by_id)
	var all_charges: Dictionary = data.get("weapon_charges", {})
	if not all_charges.has(weapon_id):
		return 0
	var state: Dictionary = all_charges[weapon_id]
	var max_c := int(GameData.weapons_by_id[weapon_id].get("max_charges", -1))
	if int(state.get("charges", 0)) >= max_c:
		return 0
	return maxi(0, int(state.get("next_recharge_ts", 0)) - int(Time.get_unix_time_from_system()))

func consume_weapon_charge(weapon_id: String) -> bool:
	if weapon_id == "standard":
		return true
	if not is_recharging_weapon(weapon_id) or not is_weapon_unlocked(weapon_id):
		return false
	var charges := get_weapon_charges(weapon_id)
	if charges <= 0:
		return false
	var w: Dictionary = GameData.weapons_by_id[weapon_id]
	var state: Dictionary = data["weapon_charges"][weapon_id]
	if charges >= int(w["max_charges"]):
		state["next_recharge_ts"] = int(Time.get_unix_time_from_system()) + int(w["recharge_seconds"])
	state["charges"] = charges - 1
	save_game(false)
	return true

func instant_recharge_weapon(weapon_id: String) -> Dictionary:
	var balance := int(data.get("aqeeq", 0))
	if not is_recharging_weapon(weapon_id):
		return {"ok": false, "reason": "unavailable", "cost": 0, "remaining_aqeeq": balance}
	var w: Dictionary = GameData.weapons_by_id[weapon_id]
	var cost := int(w.get("instant_aqeeq_cost", 0))
	if not is_weapon_unlocked(weapon_id):
		return {"ok": false, "reason": "locked", "cost": cost, "remaining_aqeeq": balance}
	var charges := get_weapon_charges(weapon_id)
	var max_c := int(w["max_charges"])
	if charges >= max_c:
		return {"ok": false, "reason": "full", "cost": cost, "remaining_aqeeq": balance}
	if balance < cost:
		return {"ok": false, "reason": "insufficient_aqeeq", "cost": cost, "remaining_aqeeq": balance}

	var state: Dictionary = data["weapon_charges"][weapon_id]
	var restored := max_c if max_c == 1 else charges + 1
	state["charges"] = restored
	if restored >= max_c:
		state["next_recharge_ts"] = 0
	data["aqeeq"] = balance - cost
	save_game(false)
	return {"ok": true, "reason": "", "cost": cost, "remaining_aqeeq": balance - cost}

func format_recharge_time(seconds: int) -> String:
	var s := maxi(0, seconds)
	return "%02d:%02d" % [int(s / 60), s % 60]

func get_weapon_level(weapon_id: String) -> int:
	var wl: Dictionary = data.get("weapon_levels", {})
	return int(wl.get(weapon_id, 1))

func get_weapon_damage(weapon_id: String) -> float:
	var w := GameData.get_weapon(weapon_id)
	var base: float = float(w.get("damage", 95))
	var lvl: int = get_weapon_level(weapon_id)
	return base * (1.0 + (lvl - 1) * 0.20)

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
	_add_daily_mission_progress(stat_key, amount)

# ==============================================================================
# DAILY MISSIONS (RESET AT LOCAL MIDNIGHT)
# ==============================================================================
func get_local_day() -> String:
	if debug_local_date_override != "":
		return debug_local_date_override
	return Time.get_date_string_from_system()

func sync_daily_replays() -> bool:
	var today := get_local_day()
	var stored := daily_replays_day
	if stored == "" or today > stored:
		daily_replays_day = today
		daily_replayed_levels = []
		return true
	if not (data.get("daily_replayed_levels", null) is Array):
		daily_replayed_levels = []
	return false

func has_replayed_level_today(level_num: int) -> bool:
	sync_daily_replays()
	for lv in daily_replayed_levels:
		if int(lv) == level_num:
			return true
	return false

func can_replay_level(level_num: int) -> bool:
	if not is_replay_level(level_num):
		return true
	return not has_replayed_level_today(level_num)

func mark_level_replayed_today(level_num: int) -> void:
	if not is_replay_level(level_num) or has_replayed_level_today(level_num):
		return
	var replayed: Array = daily_replayed_levels.duplicate()
	replayed.append(level_num)
	daily_replayed_levels = replayed
	save_game(false)

func sync_daily_missions() -> bool:
	var today := get_local_day()
	var existing = data.get("daily_missions", {})
	if typeof(existing) != TYPE_DICTIONARY:
		existing = {}
	var daily: Dictionary = existing
	var stored := str(daily.get("date", ""))
	if stored == "" or today > stored:
		data["daily_missions"] = {"date": today, "progress": {}, "claimed": [], "bonus_claimed": false}
		return true
	if typeof(daily.get("progress")) != TYPE_DICTIONARY:
		daily["progress"] = {}
	if typeof(daily.get("claimed")) != TYPE_ARRAY:
		daily["claimed"] = []
	if not daily.has("bonus_claimed"):
		daily["bonus_claimed"] = false
	data["daily_missions"] = daily
	return false

func _add_daily_mission_progress(metric: String, amount: int) -> void:
	sync_daily_missions()
	var progress: Dictionary = data["daily_missions"]["progress"]
	progress[metric] = int(progress.get(metric, 0)) + amount

func get_daily_mission_progress(metric: String) -> int:
	sync_daily_missions()
	return int(data["daily_missions"]["progress"].get(metric, 0))

func claim_daily_mission(mission_id: String, expected_date: String = "") -> bool:
	sync_daily_missions()
	var daily: Dictionary = data["daily_missions"]
	if expected_date != "" and expected_date != str(daily["date"]):
		return false
	for m in GameData.economy.get("missions", []):
		if str(m.get("id", "")) != mission_id:
			continue
		var claimed: Array = daily["claimed"]
		if claimed.has(mission_id):
			return false
		var cur := int(daily["progress"].get(str(m.get("metric", "levels_cleared")), 0))
		if cur < int(m.get("target", 1)):
			return false
		claimed.append(mission_id)
		data["dinar"] = int(data.get("dinar", 0)) + int(m.get("reward_dinar", 0))
		save_game()
		return true
	return false

func get_daily_missions_summary() -> Dictionary:
	sync_daily_missions()
	var daily: Dictionary = data["daily_missions"]
	var missions: Array = GameData.economy.get("missions", [])
	var completed := 0
	var claimed_count := 0
	for m in missions:
		var cur := int(daily["progress"].get(str(m.get("metric", "levels_cleared")), 0))
		if cur >= int(m.get("target", 1)):
			completed += 1
		if (daily["claimed"] as Array).has(str(m.get("id", ""))):
			claimed_count += 1
	var bonus_claimed := bool(daily.get("bonus_claimed", false))
	return {
		"completed": completed,
		"claimed": claimed_count,
		"total": missions.size(),
		"bonus_claimed": bonus_claimed,
		"can_claim_bonus": missions.size() > 0 and claimed_count == missions.size() and not bonus_claimed
	}

func claim_daily_missions_bonus(expected_date: String = "") -> bool:
	sync_daily_missions()
	var daily: Dictionary = data["daily_missions"]
	if expected_date != "" and expected_date != str(daily["date"]):
		return false
	var summary := get_daily_missions_summary()
	if not bool(summary["can_claim_bonus"]):
		return false
	daily["bonus_claimed"] = true
	data["aqeeq"] = int(data.get("aqeeq", 0)) + int(GameData.economy.get("daily_missions_bonus_aqeeq", 15))
	save_game()
	return true

func is_replay_level(level_num: int) -> bool:
	if level_num < int(data.get("highest_level", 1)):
		return true
	# The final level has no next level, so use its recorded boss defeat.
	if level_num == 300:
		for defeated in data.get("defeated_bosses", []):
			if int(defeated) == 300:
				return true
	return false

func record_level_clear(level_num: int, dinar_earned: int, aqeeq_earned: int, boss_level: int = -1) -> Array:
	if not can_replay_level(level_num):
		return []
	var prev_highest: int = int(data.get("highest_level", 1))
	var replay := is_replay_level(level_num)
	# Caller passes the full first-clear amounts. Replay pays 33% of those.
	if replay:
		dinar_earned = max(1, int(round(float(dinar_earned) * 0.33)))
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
	if replay:
		var replayed: Array = daily_replayed_levels.duplicate()
		replayed.append(level_num)
		daily_replayed_levels = replayed
		_add_daily_mission_progress("levels_cleared", 1)
		if boss_level > 0:
			_add_daily_mission_progress("bosses_defeated", 1)
	var unlocked: Array = []
	if not replay:
		unlocked = get_newly_unlocked_weapons(prev_highest, int(data["highest_level"]))
	sync_weapon_recharges(GameData.weapons_by_id)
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
