import json
from pathlib import Path

# 1. Update data/weapons.json with v0.11.0 unlock_level (all by Lv 200) & per_level_limit
w_path = Path("/workspace/ribat-raze/data/weapons.json")
weapons = json.loads(w_path.read_text())

schedule = {
    "standard":      (1,   -1),
    "he":            (15,   3),
    "incendiary":    (35,   2),
    "ap":            (55,   2),
    "smoke":         (80,   2),
    "flash":         (105,  2),
    "cluster":       (130,  1),
    "emp":           (155,  2),
    "thermite":      (180,  1),
    "bunker_buster": (200,  1),
}

for w in weapons:
    wid = w["id"]
    assert wid in schedule, f"Unknown weapon {wid}"
    ulv, lim = schedule[wid]
    w["unlock_level"] = ulv
    w["per_level_limit"] = lim

# Sort weapons by unlock_level for crisp progression order
weapons.sort(key=lambda x: int(x["unlock_level"]))
w_path.write_text(json.dumps(weapons, indent=2) + "\n")
print("Updated weapons.json:", [(w["id"], w["unlock_level"], w["per_level_limit"]) for w in weapons])

# 2. Clean bosses.json weapon_reward so it never contradicts weapons.json
b_path = Path("/workspace/ribat-raze/data/bosses.json")
bosses = json.loads(b_path.read_text())
unlock_by_level = {int(w["unlock_level"]): w["id"] for w in weapons if int(w["unlock_level"]) > 1}
for b in bosses:
    b["weapon_reward"] = unlock_by_level.get(int(b["level"]), "")
b_path.write_text(json.dumps(bosses, indent=2, ensure_ascii=False) + "\n")
print("Updated bosses.json weapon_reward:", [(b["level"], b["weapon_reward"]) for b in bosses if b["weapon_reward"]])

# 3. Update scripts/ui/game_ui.gd (per-level special ammo pills, disabled empty slots, victory CONTINUE -> Home)
ui_path = Path("/workspace/ribat-raze/scripts/ui/game_ui.gd")
ui = ui_path.read_text()

if "var _quick_ammo_labels" not in ui:
    ui = ui.replace(
        "var _quick_buttons: Dictionary = {}",
        "var _quick_buttons: Dictionary = {}\nvar _quick_ammo_labels: Dictionary = {}\nvar _ammo_map: Dictionary = {}",
        1
    )

old_qb = """func rebuild_quick_bar() -> void:
\tif _left_slots == null or _right_slots == null:
\t\treturn
\tfor c in _left_slots.get_children():
\t\tc.queue_free()
\tfor c in _right_slots.get_children():
\t\tc.queue_free()
\t_quick_buttons.clear()

\tvar unlocked := SaveManager.get_unlocked_weapons()
\tif not SaveManager.is_weapon_unlocked(_selected_weapon_id):
\t\t_selected_weapon_id = "standard"

\tvar left_cap: int = mini(2, unlocked.size())
\tfor i in range(left_cap):
\t\t_add_weapon_slot(_left_slots, unlocked[i])
\tif unlocked.size() > 2:
\t\tvar right_cap: int = mini(4, unlocked.size())
\t\tfor i in range(2, right_cap):
\t\t\t_add_weapon_slot(_right_slots, unlocked[i])

\tvar rst := Button.new()
\trst.custom_minimum_size = Vector2(150, 74)
\trst.text = "↺"
\trst.add_theme_font_size_override("font_size", 38)
\trst.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.56, 0.95), Color(0.10, 0.22, 0.40), 18, 4))
\trst.pressed.connect(func():
\t\tAudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
\t\trestart_level_requested.emit()
\t)
\t_right_slots.add_child(rst)
\t_update_quick_selection()

func _add_weapon_slot(parent: VBoxContainer, w: Dictionary) -> void:
\tvar wid := str(w["id"])
\tvar btn := Button.new()
\tbtn.custom_minimum_size = Vector2(150, 128)
\tvar ic := _icon_rect("weapon_" + wid, Vector2(104, 104))
\tic.set_anchors_preset(Control.PRESET_CENTER)
\tic.offset_left = -52
\tic.offset_right = 52
\tic.offset_top = -52
\tic.offset_bottom = 52
\tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
\tbtn.add_child(ic)
\tbtn.pressed.connect(func():
\t\tAudioManager.play_sfx("ui_click", -3.0, 0.06, 30)
\t\tselect_weapon(wid)
\t)
\tparent.add_child(btn)
\t_quick_buttons[wid] = btn

func select_weapon(weapon_id: String) -> void:
\tif not SaveManager.is_weapon_unlocked(weapon_id):
\t\treturn
\t_selected_weapon_id = weapon_id
\tSaveManager.data["selected_weapon"] = weapon_id
\tSaveManager.save_game()
\t_update_quick_selection()
\tweapon_selected.emit(weapon_id)

func _update_quick_selection() -> void:
\tfor wid in _quick_buttons.keys():
\t\tvar b: Button = _quick_buttons[wid]
\t\tif wid == _selected_weapon_id:
\t\t\tb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.96, 0.76, 0.14), Color(1.0, 0.96, 0.76), 20, 5))
\t\telse:
\t\t\tb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.56, 0.95), Color(0.10, 0.22, 0.40), 20, 4))"""

new_qb = """func rebuild_quick_bar(ammo_map: Dictionary = {}) -> void:
\tif _left_slots == null or _right_slots == null:
\t\treturn
\tif not ammo_map.is_empty():
\t\t_ammo_map = ammo_map.duplicate()
\tfor c in _left_slots.get_children():
\t\tc.queue_free()
\tfor c in _right_slots.get_children():
\t\tc.queue_free()
\t_quick_buttons.clear()
\t_quick_ammo_labels.clear()

\tvar unlocked := SaveManager.get_unlocked_weapons()
\tif not SaveManager.is_weapon_unlocked(_selected_weapon_id):
\t\t_selected_weapon_id = "standard"

\t# Ensure standard + currently selected special weapon are always shown among the 4 quick slots
\tvar shown: Array = []
\tfor w in unlocked:
\t\tif str(w["id"]) == "standard":
\t\t\tshown.append(w)
\t\t\tbreak
\tif _selected_weapon_id != "standard":
\t\tfor w in unlocked:
\t\t\tif str(w["id"]) == _selected_weapon_id:
\t\t\t\tshown.append(w)
\t\t\t\tbreak
\tfor w in unlocked:
\t\tif shown.size() >= 4:
\t\t\tbreak
\t\tvar wid := str(w["id"])
\t\tvar dup := false
\t\tfor s_w in shown:
\t\t\tif str(s_w["id"]) == wid:
\t\t\t\tdup = true
\t\t\t\tbreak
\t\tif not dup:
\t\t\tshown.append(w)

\tvar left_cap: int = mini(2, shown.size())
\tfor i in range(left_cap):
\t\t_add_weapon_slot(_left_slots, shown[i])
\tif shown.size() > 2:
\t\tfor i in range(2, shown.size()):
\t\t\t_add_weapon_slot(_right_slots, shown[i])

\tvar rst := Button.new()
\trst.custom_minimum_size = Vector2(150, 74)
\trst.text = "↺"
\trst.add_theme_font_size_override("font_size", 38)
\trst.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.56, 0.95), Color(0.10, 0.22, 0.40), 18, 4))
\trst.pressed.connect(func():
\t\tAudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
\t\trestart_level_requested.emit()
\t)
\t_right_slots.add_child(rst)
\tupdate_quick_ammo(_ammo_map)

func _add_weapon_slot(parent: VBoxContainer, w: Dictionary) -> void:
\tvar wid := str(w["id"])
\tvar btn := Button.new()
\tbtn.custom_minimum_size = Vector2(150, 128)
\tvar ic := _icon_rect("weapon_" + wid, Vector2(96, 96))
\tic.set_anchors_preset(Control.PRESET_CENTER)
\tic.offset_left = -48
\tic.offset_right = 48
\tic.offset_top = -54
\tic.offset_bottom = 42
\tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
\tbtn.add_child(ic)

\tvar pill := PanelContainer.new()
\tpill.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
\tpill.offset_left = 10
\tpill.offset_right = -10
\tpill.offset_top = -34
\tpill.offset_bottom = -4
\tpill.mouse_filter = Control.MOUSE_FILTER_IGNORE
\tvar pst := StyleBoxFlat.new()
\tpst.bg_color = Color(0.08, 0.14, 0.22, 0.92)
\tpst.border_color = Color(0.88, 0.72, 0.28)
\tpst.set_border_width_all(2)
\tpst.set_corner_radius_all(8)
\tpill.add_theme_stylebox_override("panel", pst)
\tbtn.add_child(pill)

\tvar albl := Label.new()
\talbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
\talbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
\talbl.add_theme_font_size_override("font_size", 19)
\talbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
\talbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
\tpill.add_child(albl)

\tbtn.pressed.connect(func():
\t\tif btn.disabled:
\t\t\treturn
\t\tAudioManager.play_sfx("ui_click", -3.0, 0.06, 30)
\t\tselect_weapon(wid)
\t)
\tparent.add_child(btn)
\t_quick_buttons[wid] = btn
\t_quick_ammo_labels[wid] = albl

func update_quick_ammo(ammo_map: Dictionary) -> void:
\t_ammo_map = ammo_map.duplicate()
\tfor wid in _quick_buttons.keys():
\t\tvar b: Button = _quick_buttons[wid]
\t\tvar albl: Label = _quick_ammo_labels.get(wid)
\t\tvar w := GameData.get_weapon(wid)
\t\tvar lim := int(w.get("per_level_limit", -1))
\t\tif lim < 0:
\t\t\tb.disabled = false
\t\t\tb.modulate = Color(1, 1, 1, 1)
\t\t\tif albl != null:
\t\t\t\talbl.text = "∞"
\t\t\t\talbl.add_theme_color_override("font_color", Color(0.84, 0.96, 1.0))
\t\telse:
\t\t\tvar left := int(_ammo_map.get(wid, lim))
\t\t\tvar empty := (left <= 0)
\t\t\tb.disabled = empty
\t\t\tb.modulate = Color(0.55, 0.55, 0.58, 0.80) if empty else Color(1, 1, 1, 1)
\t\t\tif albl != null:
\t\t\t\talbl.text = "%d/%d" % [left, lim]
\t\t\t\talbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.36) if empty else Color(1.0, 0.92, 0.46))
\t_update_quick_selection()

func select_weapon(weapon_id: String, persist_save: bool = true) -> void:
\tif not SaveManager.is_weapon_unlocked(weapon_id):
\t\treturn
\tvar w := GameData.get_weapon(weapon_id)
\tvar lim := int(w.get("per_level_limit", -1))
\tif lim > 0 and _ammo_map.has(weapon_id) and int(_ammo_map[weapon_id]) <= 0:
\t\tweapon_id = "standard"
\t_selected_weapon_id = weapon_id
\tif persist_save:
\t\tSaveManager.data["selected_weapon"] = weapon_id
\t\tSaveManager.save_game(false)
\t_update_quick_selection()
\tweapon_selected.emit(weapon_id)

func _update_quick_selection() -> void:
\tfor wid in _quick_buttons.keys():
\t\tvar b: Button = _quick_buttons[wid]
\t\tif b.disabled:
\t\t\tb.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.30, 0.32, 0.36), Color(0.18, 0.20, 0.24), 20, 3))
\t\telif wid == _selected_weapon_id:
\t\t\tb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.96, 0.76, 0.14), Color(1.0, 0.96, 0.76), 20, 5))
\t\telse:
\t\t\tb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.56, 0.95), Color(0.10, 0.22, 0.40), 20, 4))"""

assert old_qb in ui, "old_qb not found in game_ui.gd"
ui = ui.replace(old_qb, new_qb, 1)

# Victory CTA always returns to Home Page (CONTINUE ▶ / TOUR HOME BASE ▶)
old_vbtn = """\tvar next_btn := Button.new()
\tnext_btn.custom_minimum_size = Vector2(340 if onboarding_to_home else 320, 82)
\tnext_btn.text = "TOUR HOME BASE ▶" if onboarding_to_home else "NEXT LEVEL ▶"
\tnext_btn.add_theme_font_size_override("font_size", 28 if onboarding_to_home else 32)
\tnext_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.64, 0.28), Color(1.0, 0.88, 0.34), 18, 4))
\tnext_btn.pressed.connect(func():
\t\tAudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
\t\thide_result()
\t\tif onboarding_to_home:
\t\t\thome_requested.emit()
\t\telse:
\t\t\tnext_level_requested.emit()
\t)
\trow.add_child(next_btn)"""

new_vbtn = """\tvar next_btn := Button.new()
\tnext_btn.custom_minimum_size = Vector2(360, 82)
\tnext_btn.text = "TOUR HOME BASE ▶" if onboarding_to_home else "CONTINUE ▶"
\tnext_btn.add_theme_font_size_override("font_size", 28 if onboarding_to_home else 32)
\tnext_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.64, 0.28), Color(1.0, 0.88, 0.34), 18, 4))
\tnext_btn.pressed.connect(func():
\t\tAudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
\t\thide_result()
\t\thome_requested.emit()
\t)
\trow.add_child(next_btn)"""

assert old_vbtn in ui, "old_vbtn not found in game_ui.gd"
ui = ui.replace(old_vbtn, new_vbtn, 1)

ui_path.write_text(ui)
print("game_ui.gd updated")

# 4. Update scripts/main.gd (per-level special ammo limits + auto-fallback + post-level pending celebration queue)
m_path = Path("/workspace/ribat-raze/scripts/main.gd")
m = m_path.read_text()

if "var special_ammo_left:" not in m:
    m = m.replace(
        "var selected_weapon_id: String = \"standard\"",
        "var selected_weapon_id: String = \"standard\"\nvar _fired_weapon_id: String = \"standard\"\nvar special_ammo_left: Dictionary = {}\nvar _pending_boss_card_level: int = -1\nvar _pending_new_weapons: Array = []",
        1
    )

# Initialize special_ammo_left on every load_level
old_ll = """\tui.rebuild_quick_bar()
\t_refresh_hud()"""
new_ll = """\tspecial_ammo_left.clear()
\tfor w in GameData.weapons:
\t\tvar lim := int(w.get("per_level_limit", -1))
\t\tif lim > 0:
\t\t\tspecial_ammo_left[str(w["id"])] = lim
\tui.rebuild_quick_bar(special_ammo_left)
\t_refresh_hud()"""
assert old_ll in m, "old_ll not found in main.gd"
m = m.replace(old_ll, new_ll, 1)

# Update _try_fire, _on_weapon_selected, _on_cannon_fired
old_fire = """func _try_fire() -> void:
\tif shots_left <= 0 or _fire_cooldown > 0.0:
\t\treturn
\tshots_left -= 1
\t_fire_cooldown = 0.35
\tcannon.fire()
\t_refresh_hud()

func _on_weapon_selected(weapon_id: String) -> void:
\tif SaveManager.is_weapon_unlocked(weapon_id):
\t\tselected_weapon_id = weapon_id

func _on_cannon_fired(muzzle_pos: Vector3, launch_vel: Vector3) -> void:
\tvar wdata := GameData.get_weapon(selected_weapon_id)
\tvar dmg := SaveManager.get_weapon_damage(selected_weapon_id)"""

new_fire = """func get_special_ammo_left(weapon_id: String) -> int:
\tvar w := GameData.get_weapon(weapon_id)
\tvar lim := int(w.get("per_level_limit", -1))
\tif lim < 0:
\t\treturn -1
\treturn int(special_ammo_left.get(weapon_id, 0))

func can_fire_weapon(weapon_id: String) -> bool:
\tif not SaveManager.is_weapon_unlocked(weapon_id):
\t\treturn false
\tvar lim := get_special_ammo_left(weapon_id)
\treturn lim < 0 or lim > 0

func _try_fire() -> void:
\tif shots_left <= 0 or _fire_cooldown > 0.0:
\t\treturn
\tif not can_fire_weapon(selected_weapon_id):
\t\tselected_weapon_id = "standard"
\t\tui.select_weapon("standard", false)
\t\treturn
\t_fired_weapon_id = selected_weapon_id
\tshots_left -= 1
\tif special_ammo_left.has(_fired_weapon_id):
\t\tvar rem := maxi(0, int(special_ammo_left[_fired_weapon_id]) - 1)
\t\tspecial_ammo_left[_fired_weapon_id] = rem
\t\tui.update_quick_ammo(special_ammo_left)
\t\tif rem <= 0:
\t\t\tselected_weapon_id = "standard"
\t\t\tui.select_weapon("standard", false)
\t_fire_cooldown = 0.35
\tui.hide_aim_hint()
\tcannon.fire()
\t_refresh_hud()

func _on_weapon_selected(weapon_id: String) -> void:
\tif SaveManager.is_weapon_unlocked(weapon_id):
\t\tif app_state == AppState.PLAYING and not can_fire_weapon(weapon_id):
\t\t\tselected_weapon_id = "standard"
\t\t\tui.select_weapon("standard", false)
\t\telse:
\t\t\tselected_weapon_id = weapon_id

func _on_cannon_fired(muzzle_pos: Vector3, launch_vel: Vector3) -> void:
\tvar wid := _fired_weapon_id if _fired_weapon_id != "" else selected_weapon_id
\tvar wdata := GameData.get_weapon(wid)
\tvar dmg := SaveManager.get_weapon_damage(wid)"""

assert old_fire in m, "old_fire not found in main.gd"
m = m.replace(old_fire, new_fire, 1)

# Queue pending boss card & new weapon celebrations in _trigger_victory
old_rec = """\tvar replay := SaveManager.is_replay_level(current_level_num)
\t_last_clear_was_replay = replay
\t# record_level_clear applies the 33% replay cut, so pass the full first-clear amounts.
\tvar newly_unlocked: Array = SaveManager.record_level_clear(current_level_num, dinar_earned, aqeeq_earned, current_level_num if (not boss_data.is_empty() and not replay) else -1)"""

new_rec = """\tvar replay := SaveManager.is_replay_level(current_level_num)
\t_last_clear_was_replay = replay
\tvar prev_defeated: Array = SaveManager.data.get("defeated_bosses", []).duplicate()
\t# record_level_clear applies the 33% replay cut, so pass the full first-clear amounts.
\tvar newly_unlocked: Array = SaveManager.record_level_clear(current_level_num, dinar_earned, aqeeq_earned, current_level_num if (not boss_data.is_empty() and not replay) else -1)
\tif not replay:
\t\tif not boss_data.is_empty() and not prev_defeated.has(current_level_num):
\t\t\t_pending_boss_card_level = current_level_num
\t\tfor w in newly_unlocked:
\t\t\tvar wid := str(w.get("id", ""))
\t\t\tif wid != "" and not _pending_new_weapons.has(wid):
\t\t\t\t_pending_new_weapons.append(wid)"""

assert old_rec in m, "old_rec not found in main.gd"
m = m.replace(old_rec, new_rec, 1)

# Route enter_home to pending celebrations (Wanted -> Weapons chain) or Home Map
old_eh = """\tif SaveManager.is_onboarding_level1_done() and not SaveManager.is_home_tour_done():
\t\thome_hub.start_home_tour()"""
new_eh = """\tif SaveManager.is_onboarding_level1_done() and not SaveManager.is_home_tour_done():
\t\thome_hub.start_home_tour()
\telif _pending_boss_card_level > 0 or not _pending_new_weapons.is_empty():
\t\tvar blv := _pending_boss_card_level
\t\tvar wids := _pending_new_weapons.duplicate()
\t\t_pending_boss_card_level = -1
\t\t_pending_new_weapons.clear()
\t\thome_hub.present_post_level_unlocks(blv, wids)"""

assert old_eh in m, "old_eh not found in main.gd"
m = m.replace(old_eh, new_eh, 1)

m_path.write_text(m)
print("main.gd updated")
