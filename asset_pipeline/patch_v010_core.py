from pathlib import Path

# 1. Update save_manager.gd
sm_path = Path("/workspace/ribat-raze/scripts/autoload/save_manager.gd")
sm = sm_path.read_text()

if '"onboarding_level1_done"' not in sm:
    old_cos = '\t\t"cosmetics": []\n\t}'
    new_cos = (
        '\t\t"cosmetics": [],\n'
        '\t\t"onboarding_level1_done": false,\n'
        '\t\t"home_tour_done": false,\n'
        '\t\t"seen_weapons": [],\n'
        '\t\t"cards_tab_introduced": false,\n'
        '\t\t"seen_defeated_bosses": []\n'
        '\t}'
    )
    assert old_cos in sm, "old_cos missing"
    sm = sm.replace(old_cos, new_cos, 1)

if "func is_onboarding_level1_done" not in sm:
    old_load = """\tif FileAccess.file_exists(SAVE_PATH):
\t\tvar f := FileAccess.open(SAVE_PATH, FileAccess.READ)
\t\tif f != null:
\t\t\tvar parsed = JSON.parse_string(f.get_as_text())
\t\t\tif typeof(parsed) == TYPE_DICTIONARY:
\t\t\t\tfor k in parsed.keys():
\t\t\t\t\tdata[k] = parsed[k]"""
    new_load = """\tvar had_onboarding_key := false
\tvar had_tour_key := false
\tvar had_seen_weapons := false
\tif FileAccess.file_exists(SAVE_PATH):
\t\tvar f := FileAccess.open(SAVE_PATH, FileAccess.READ)
\t\tif f != null:
\t\t\tvar parsed = JSON.parse_string(f.get_as_text())
\t\t\tif typeof(parsed) == TYPE_DICTIONARY:
\t\t\t\thad_onboarding_key = parsed.has("onboarding_level1_done")
\t\t\t\thad_tour_key = parsed.has("home_tour_done")
\t\t\t\thad_seen_weapons = parsed.has("seen_weapons")
\t\t\t\tfor k in parsed.keys():
\t\t\t\t\tdata[k] = parsed[k]
\tif int(data.get("highest_level", 1)) > 1:
\t\tif not had_onboarding_key:
\t\t\tdata["onboarding_level1_done"] = true
\t\tif not had_tour_key:
\t\t\tdata["home_tour_done"] = true
\t\tif not had_seen_weapons:
\t\t\tvar init_seen: Array = []
\t\t\tfor w in GameData.weapons:
\t\t\t\tif is_weapon_unlocked(str(w["id"])):
\t\t\t\t\tinit_seen.append(str(w["id"]))
\t\t\tdata["seen_weapons"] = init_seen"""
    assert old_load in sm, "old_load not found in save_manager.gd"
    sm = sm.replace(old_load, new_load, 1)

    helpers = """
func is_onboarding_level1_done() -> bool:
\treturn bool(data.get("onboarding_level1_done", false)) or int(data.get("highest_level", 1)) > 1

func mark_onboarding_level1_done() -> void:
\tif not bool(data.get("onboarding_level1_done", false)):
\t\tdata["onboarding_level1_done"] = true
\t\tsave_game()

func is_home_tour_done() -> bool:
\treturn bool(data.get("home_tour_done", false))

func mark_home_tour_done() -> void:
\tif not bool(data.get("home_tour_done", false)):
\t\tdata["home_tour_done"] = true
\t\tsave_game()

func get_unseen_unlocked_weapons() -> Array:
\tvar seen: Array = data.get("seen_weapons", [])
\tvar out: Array = []
\tfor w in GameData.weapons:
\t\tvar wid := str(w["id"])
\t\tif is_weapon_unlocked(wid) and not seen.has(wid):
\t\t\tout.append(wid)
\treturn out

func has_unseen_weapons() -> bool:
\treturn get_unseen_unlocked_weapons().size() > 0

func mark_weapons_seen(ids: Array) -> void:
\tvar seen: Array = data.get("seen_weapons", [])
\tvar changed := false
\tfor wid in ids:
\t\tvar s := str(wid)
\t\tif not seen.has(s):
\t\t\tseen.append(s)
\t\t\tchanged = true
\tif changed:
\t\tdata["seen_weapons"] = seen
\t\tsave_game()

func is_cards_tab_introduced() -> bool:
\treturn bool(data.get("cards_tab_introduced", false))

func mark_cards_tab_introduced() -> void:
\tif not bool(data.get("cards_tab_introduced", false)):
\t\tdata["cards_tab_introduced"] = true
\t\tsave_game()

func get_unseen_defeated_bosses() -> Array:
\tvar defeated: Array = data.get("defeated_bosses", [])
\tvar seen: Array = data.get("seen_defeated_bosses", [])
\tvar out: Array = []
\tfor blv in defeated:
\t\tvar lv := int(blv)
\t\tif not seen.has(lv):
\t\t\tout.append(lv)
\treturn out

func has_unseen_cards() -> bool:
\treturn (not is_cards_tab_introduced()) or get_unseen_defeated_bosses().size() > 0

func mark_defeated_bosses_seen(levels: Array) -> void:
\tvar seen: Array = data.get("seen_defeated_bosses", [])
\tvar changed := false
\tfor blv in levels:
\t\tvar lv := int(blv)
\t\tif not seen.has(lv):
\t\t\tseen.append(lv)
\t\t\tchanged = true
\tif changed:
\t\tdata["seen_defeated_bosses"] = seen
\t\tsave_game()
"""
    sm = sm + "\n" + helpers
    sm_path.write_text(sm)
    print("save_manager.gd updated")

# 2. Update game_ui.gd
ui_path = Path("/workspace/ribat-raze/scripts/ui/game_ui.gd")
ui = ui_path.read_text()

if "signal tutorial_dismissed" not in ui:
    ui = ui.replace(
        "signal modal_toggled(is_open: bool)",
        "signal modal_toggled(is_open: bool)\nsignal tutorial_dismissed",
        1
    )

if "var _tutorial_bg:" not in ui:
    ui = ui.replace(
        "var _result_vbox: VBoxContainer",
        "var _result_vbox: VBoxContainer\nvar _tutorial_bg: ColorRect\nvar _aim_hint: PanelContainer\nvar _aim_hint_t: float = 0.0",
        1
    )

if "_build_tutorial_overlay()" not in ui:
    ui = ui.replace(
        "\t_build_result_popup()",
        "\t_build_result_popup()\n\t_build_tutorial_overlay()",
        1
    )

old_sv = "func show_victory(level_num: int, dinar_earned: int, aqeeq_earned: int, shots_left: int, boss_data: Dictionary, newly_unlocked: Array = [], is_replay: bool = false) -> void:"
new_sv = "func show_victory(level_num: int, dinar_earned: int, aqeeq_earned: int, shots_left: int, boss_data: Dictionary, newly_unlocked: Array = [], is_replay: bool = false, onboarding_to_home: bool = false) -> void:"
if old_sv in ui:
    ui = ui.replace(old_sv, new_sv, 1)

old_next = """\tvar next_btn := Button.new()
\tnext_btn.custom_minimum_size = Vector2(320, 82)
\tnext_btn.text = "NEXT LEVEL ▶"
\tnext_btn.add_theme_font_size_override("font_size", 32)
\tnext_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.64, 0.28), Color(1.0, 0.88, 0.34), 18, 4))
\tnext_btn.pressed.connect(func():
\t\tAudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
\t\thide_result()
\t\tnext_level_requested.emit()
\t)
\trow.add_child(next_btn)"""
new_next = """\tvar next_btn := Button.new()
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
if "TOUR HOME BASE" not in ui:
    assert old_next in ui, "old_next not found in game_ui.gd"
    ui = ui.replace(old_next, new_next, 1)

if "func _build_tutorial_overlay" not in ui:
    tut_code = """
func _process(delta: float) -> void:
\tif _aim_hint != null and _aim_hint.visible:
\t\t_aim_hint_t += delta * 4.0
\t\t_aim_hint.modulate.a = 0.78 + 0.22 * sin(_aim_hint_t)

func _build_tutorial_overlay() -> void:
\t_tutorial_bg = ColorRect.new()
\t_tutorial_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
\t_tutorial_bg.color = Color(0.05, 0.07, 0.12, 0.76)
\t_tutorial_bg.visible = false
\tadd_child(_tutorial_bg)

\tvar frame := PanelContainer.new()
\tframe.set_anchors_preset(Control.PRESET_CENTER)
\tframe.offset_left = -450
\tframe.offset_right = 450
\tframe.offset_top = -420
\tframe.offset_bottom = 420
\tvar fst := StyleBoxFlat.new()
\tfst.bg_color = Color(0.92, 0.82, 0.65, 0.99)
\tfst.border_color = Color(0.36, 0.23, 0.11)
\tfst.set_border_width_all(6)
\tfst.set_corner_radius_all(24)
\tfst.content_margin_left = 30
\tfst.content_margin_right = 30
\tfst.content_margin_top = 26
\tfst.content_margin_bottom = 26
\tfst.shadow_color = Color(0, 0, 0, 0.45)
\tfst.shadow_size = 10
\tframe.add_theme_stylebox_override("panel", fst)
\t_tutorial_bg.add_child(frame)

\tvar vb := VBoxContainer.new()
\tvb.alignment = BoxContainer.ALIGNMENT_CENTER
\tvb.add_theme_constant_override("separation", 20)
\tframe.add_child(vb)

\tvar hdr := PanelContainer.new()
\tvar hst := StyleBoxFlat.new()
\thst.bg_color = Color(0.08, 0.17, 0.28)
\thst.border_color = Color(0.88, 0.68, 0.26)
\thst.set_border_width_all(4)
\thst.set_corner_radius_all(14)
\thst.content_margin_left = 20
\thst.content_margin_right = 20
\thst.content_margin_top = 12
\thst.content_margin_bottom = 12
\thdr.add_theme_stylebox_override("panel", hst)
\tvb.add_child(hdr)

\tvar hlbl := Label.new()
\thlbl.text = "◆  HOW TO PLAY  ◆"
\thlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
\thlbl.add_theme_font_size_override("font_size", 38)
\thlbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.66))
\thdr.add_child(hlbl)

\tvar sub := Label.new()
\tsub.text = "WELCOME TO RIBAT RAZE — LEVEL 1 BRIEFING"
\tsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
\tsub.add_theme_font_size_override("font_size", 22)
\tsub.add_theme_color_override("font_color", Color(0.36, 0.22, 0.10))
\tvb.add_child(sub)

\tvar steps := [
\t\t["1. DRAG OR TAP TO AIM", "Drag anywhere on the battlefield to aim your siege cannon along the golden trajectory arc, then release to fire."],
\t\t["2. TOPPLE THE RIBAT", "Aim for lower pillars and wooden supports to collapse the fortress and take out every fighter inside!"],
\t]
\tfor stp in steps:
\t\tvar box := PanelContainer.new()
\t\tvar bst := StyleBoxFlat.new()
\t\tbst.bg_color = Color(0.96, 0.89, 0.76)
\t\tbst.border_color = Color(0.50, 0.36, 0.20)
\t\tbst.set_border_width_all(3)
\t\tbst.set_corner_radius_all(14)
\t\tbst.content_margin_left = 20
\t\tbst.content_margin_right = 20
\t\tbst.content_margin_top = 14
\t\tbst.content_margin_bottom = 14
\t\tbox.add_theme_stylebox_override("panel", bst)
\t\tvb.add_child(box)

\t\tvar svb := VBoxContainer.new()
\t\tsvb.add_theme_constant_override("separation", 6)
\t\tbox.add_child(svb)

\t\tvar stitle := Label.new()
\t\tstitle.text = str(stp[0])
\t\tstitle.add_theme_font_size_override("font_size", 26)
\t\tstitle.add_theme_color_override("font_color", Color(0.10, 0.20, 0.32))
\t\tsvb.add_child(stitle)

\t\tvar sbody := Label.new()
\t\tsbody.text = str(stp[1])
\t\tsbody.autowrap_mode = TextServer.AUTOWRAP_WORD
\t\tsbody.add_theme_font_size_override("font_size", 22)
\t\tsbody.add_theme_color_override("font_color", Color(0.24, 0.18, 0.12))
\t\tsvb.add_child(sbody)

\tvar go_btn := Button.new()
\tgo_btn.custom_minimum_size = Vector2(420, 86)
\tgo_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
\tgo_btn.text = "START FIRING!"
\tgo_btn.add_theme_font_size_override("font_size", 36)
\tgo_btn.add_theme_color_override("font_color", Color(1, 1, 1))
\tgo_btn.add_theme_color_override("font_outline_color", Color(0.08, 0.12, 0.18))
\tgo_btn.add_theme_constant_override("outline_size", 6)
\tvar gbst := StyleBoxFlat.new()
\tgbst.bg_color = Color(0.18, 0.62, 0.20)
\tgbst.border_color = Color(0.88, 0.72, 0.26)
\tgbst.set_border_width_all(4)
\tgbst.set_corner_radius_all(16)
\tgo_btn.add_theme_stylebox_override("normal", gbst)
\tgo_btn.pressed.connect(func():
\t\tAudioManager.play_sfx("ui_click", -2.0, 0.04, 30)
\t\thide_level1_tutorial()
\t\tshow_aim_hint()
\t\ttutorial_dismissed.emit()
\t)
\tvb.add_child(go_btn)

\t_aim_hint = PanelContainer.new()
\t_aim_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
\t_aim_hint.offset_left = -330
\t_aim_hint.offset_right = 330
\t_aim_hint.offset_top = -340
\t_aim_hint.offset_bottom = -268
\t_aim_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
\t_aim_hint.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.16, 0.26, 0.92), Color(0.95, 0.76, 0.24), 20, 4))
\t_aim_hint.visible = false
\tadd_child(_aim_hint)

\tvar ahl := Label.new()
\tahl.text = "🎯 DRAG & RELEASE TO AIM YOUR FIRST SHOT!"
\tahl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
\tahl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
\tahl.add_theme_font_size_override("font_size", 24)
\tahl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.56))
\tahl.mouse_filter = Control.MOUSE_FILTER_IGNORE
\t_aim_hint.add_child(ahl)

func show_level1_tutorial() -> void:
\tif _tutorial_bg != null:
\t\t_tutorial_bg.visible = true
\t\tmodal_toggled.emit(true)

func hide_level1_tutorial() -> void:
\tif _tutorial_bg != null:
\t\t_tutorial_bg.visible = false
\t\tmodal_toggled.emit(false)

func is_tutorial_visible() -> bool:
\treturn _tutorial_bg != null and _tutorial_bg.visible

func show_aim_hint() -> void:
\tif _aim_hint != null:
\t\t_aim_hint.visible = true

func hide_aim_hint() -> void:
\tif _aim_hint != null:
\t\t_aim_hint.visible = false
"""
    ui = ui + "\n" + tut_code
    ui_path.write_text(ui)
    print("game_ui.gd updated")

# 3. Update main.gd
m_path = Path("/workspace/ribat-raze/scripts/main.gd")
m = m_path.read_text()

if "tutorial_dismissed" not in m:
    m = m.replace(
        "\tui.modal_toggled.connect(func(open_state: bool): _modal_open = open_state)",
        "\tui.modal_toggled.connect(func(open_state: bool): _modal_open = open_state)\n\tui.tutorial_dismissed.connect(func(): _modal_open = false)",
        1
    )

old_sf = """func _on_splash_finished() -> void:
\tsplash = null
\t_show_loading(-1)"""
new_sf = """func _on_splash_finished() -> void:
\tsplash = null
\tif not SaveManager.is_onboarding_level1_done():
\t\t_show_loading(1)
\telse:
\t\t_show_loading(-1)"""
if "is_onboarding_level1_done" not in m:
    assert old_sf in m, "old_sf not found in main.gd"
    m = m.replace(old_sf, new_sf, 1)

old_ll = """\tui.rebuild_quick_bar()
\t_refresh_hud()"""
new_ll = """\tui.rebuild_quick_bar()
\t_refresh_hud()
\tui.hide_aim_hint()
\tif current_level_num == 1 and not SaveManager.is_onboarding_level1_done():
\t\tui.show_level1_tutorial()
\telse:
\t\tui.hide_level1_tutorial()"""
if "show_level1_tutorial" not in m:
    assert old_ll in m, "old_ll not found in main.gd"
    m = m.replace(old_ll, new_ll, 1)

if "ui.hide_aim_hint()" not in m.split("func _try_fire()")[1][:300]:
    m = m.replace(
        "\tshots_left -= 1\n\t_fire_cooldown = 0.25",
        "\tshots_left -= 1\n\t_fire_cooldown = 0.25\n\tui.hide_aim_hint()",
        1
    )

old_vic = "\tui.show_victory(current_level_num, dinar_earned, aqeeq_earned, shots_left, boss_data, newly_unlocked, replay)"
new_vic = """\tvar to_home_tour := false
\tif current_level_num == 1 and not SaveManager.is_home_tour_done():
\t\tSaveManager.mark_onboarding_level1_done()
\t\tto_home_tour = true
\tui.show_victory(current_level_num, dinar_earned, aqeeq_earned, shots_left, boss_data, newly_unlocked, replay, to_home_tour)"""
if "to_home_tour" not in m:
    assert old_vic in m, "old_vic not found in main.gd"
    m = m.replace(old_vic, new_vic, 1)

old_eh = """\thome_hub.show_hub()
\t_load_home_backdrop(home_hub.get_selected_level())"""
new_eh = """\thome_hub.show_hub()
\t_load_home_backdrop(home_hub.get_selected_level())
\tif SaveManager.is_onboarding_level1_done() and not SaveManager.is_home_tour_done():
\t\thome_hub.start_home_tour()"""
if "start_home_tour" not in m:
    assert old_eh in m, "old_eh not found in main.gd"
    m = m.replace(old_eh, new_eh, 1)

m_path.write_text(m)
print("main.gd updated")
