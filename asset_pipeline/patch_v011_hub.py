from pathlib import Path

p = Path("/workspace/ribat-raze/scripts/ui/home_hub.gd")
s = p.read_text()

# 1. Add spotlight state variables
if "var _spotlight_bg" not in s:
    s = s.replace(
        "var _tour_active: bool = false",
        """var _tour_active: bool = false
var _spotlight_bg: ColorRect
var _spotlight_vbox: VBoxContainer
var _spotlight_mode: String = ""
var _spotlight_weapon_id: String = ""
var _spotlight_boss_level: int = -1
var _queued_spotlight_weapons: Array = []""",
        1
    )

# 2. Build spotlight overlay in _ready
if "_build_spotlight_overlay()" not in s:
    s = s.replace(
        "\t_build_tour_overlay()",
        "\t_build_tour_overlay()\n\t_build_spotlight_overlay()",
        1
    )

# 3. Add per-level limit pill to each weapon card in _build_weapons_page()
if "LIMIT: %d / LEVEL" not in s:
    old_ba = """\t\t# BEST AGAINST: row with two styled material/target badges
\t\tvar ba_lbl := Label.new()
\t\tba_lbl.text = "BEST AGAINST:  •  LV %d" % wlv"""
    new_ba = """\t\t# Per-level strategic ammo limit pill
\t\tvar lim := int(w.get("per_level_limit", -1))
\t\tvar lim_pill := PanelContainer.new()
\t\tvar lpst := StyleBoxFlat.new()
\t\tlpst.bg_color = Color(0.10, 0.24, 0.36) if lim < 0 else Color(0.56, 0.16, 0.10)
\t\tlpst.border_color = Color(0.88, 0.72, 0.28)
\t\tlpst.set_border_width_all(2)
\t\tlpst.set_corner_radius_all(8)
\t\tlpst.content_margin_left = 8
\t\tlpst.content_margin_right = 8
\t\tlpst.content_margin_top = 3
\t\tlpst.content_margin_bottom = 3
\t\tlim_pill.add_theme_stylebox_override("panel", lpst)
\t\tcv.add_child(lim_pill)

\t\tvar lim_lbl := Label.new()
\t\tlim_lbl.text = "CORE  •  ALL SHOTS" if lim < 0 else ("LIMIT: %d / LEVEL" % lim)
\t\tlim_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
\t\tlim_lbl.add_theme_font_size_override("font_size", 16)
\t\tlim_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
\t\tlim_pill.add_child(lim_lbl)

\t\t# BEST AGAINST: row with two styled material/target badges
\t\tvar ba_lbl := Label.new()
\t\tba_lbl.text = "BEST AGAINST:  •  LV %d" % wlv"""
    assert old_ba in s, "old_ba not found in home_hub.gd"
    s = s.replace(old_ba, new_ba, 1)
    s = s.replace("card.custom_minimum_size = Vector2(0, 344)", "card.custom_minimum_size = Vector2(0, 384)", 1)

# 4. Append Spotlight Overlay & Post-Level Unlock Presentation before RibatFlagWave
flag_marker = "class RibatFlagWave extends Control:"
assert flag_marker in s, "RibatFlagWave missing"

spotlight_code = """
# ==============================================================================
# POST-LEVEL CELEBRATION SPOTLIGHTS (BOSS CARD FLIP & NEW WEAPON UNLOCKED!)
# ==============================================================================
func _build_spotlight_overlay() -> void:
	_spotlight_bg = ColorRect.new()
	_spotlight_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_spotlight_bg.color = Color(0.04, 0.06, 0.11, 0.84)
	_spotlight_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_spotlight_bg.visible = false
	_root.add_child(_spotlight_bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_spotlight_bg.add_child(center)

	var glow := PanelContainer.new()
	glow.custom_minimum_size = Vector2(880, 0)
	var gst := StyleBoxFlat.new()
	gst.bg_color = Color(0.93, 0.84, 0.66, 0.99)
	gst.border_color = Color(0.98, 0.78, 0.18)
	gst.set_border_width_all(8)
	gst.set_corner_radius_all(28)
	gst.content_margin_left = 30
	gst.content_margin_right = 30
	gst.content_margin_top = 26
	gst.content_margin_bottom = 26
	gst.shadow_color = Color(1.0, 0.78, 0.16, 0.55)
	gst.shadow_size = 24
	glow.add_theme_stylebox_override("panel", gst)
	center.add_child(glow)

	_spotlight_vbox = VBoxContainer.new()
	_spotlight_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_spotlight_vbox.add_theme_constant_override("separation", 16)
	glow.add_child(_spotlight_vbox)

func present_post_level_unlocks(boss_lv: int, new_weapon_ids: Array) -> void:
	_queued_spotlight_weapons = []
	for wid in new_weapon_ids:
		var sw := str(wid)
		if sw != "" and not _queued_spotlight_weapons.has(sw):
			_queued_spotlight_weapons.append(sw)
	if boss_lv > 0:
		switch_tab("wanted")
		_show_boss_defeated_spotlight(boss_lv)
	elif not _queued_spotlight_weapons.is_empty():
		var first_w := str(_queued_spotlight_weapons.pop_front())
		switch_tab("weapons")
		_show_weapon_unlocked_spotlight(first_w)

func is_weapon_spotlight_active() -> bool:
	return _spotlight_bg != null and _spotlight_bg.visible and _spotlight_mode == "weapon"

func get_spotlight_weapon_id() -> String:
	return _spotlight_weapon_id

func is_boss_spotlight_active() -> bool:
	return _spotlight_bg != null and _spotlight_bg.visible and _spotlight_mode == "boss"

func get_spotlight_boss_level() -> int:
	return _spotlight_boss_level

func _show_weapon_unlocked_spotlight(wid: String) -> void:
	if _spotlight_vbox == null:
		return
	for c in _spotlight_vbox.get_children():
		c.queue_free()

	var w := GameData.get_weapon(wid)
	_spotlight_mode = "weapon"
	_spotlight_weapon_id = wid
	_spotlight_boss_level = -1
	_spotlight_bg.visible = true
	_spotlight_bg.modulate.a = 0.0
	create_tween().tween_property(_spotlight_bg, "modulate:a", 1.0, 0.22)
	AudioManager.play_sfx("victory_fanfare", -2.0, 0.0, 200)

	# Gold/Navy header banner
	var hdr := PanelContainer.new()
	var hst := StyleBoxFlat.new()
	hst.bg_color = Color(0.08, 0.17, 0.28)
	hst.border_color = Color(0.98, 0.78, 0.18)
	hst.set_border_width_all(4)
	hst.set_corner_radius_all(14)
	hst.content_margin_left = 20
	hst.content_margin_right = 20
	hst.content_margin_top = 12
	hst.content_margin_bottom = 12
	hdr.add_theme_stylebox_override("panel", hst)
	_spotlight_vbox.add_child(hdr)

	var hlbl := _outlined_label("★  NEW WEAPON UNLOCKED!  ★", 36, Color(1.0, 0.92, 0.42), OUTLINE_DARK, 6)
	hlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_child(hlbl)

	# Large center-screen animated weapon card replica
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 480)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.pivot_offset = Vector2(320, 240)
	var cst := StyleBoxFlat.new()
	cst.bg_color = Color(0.933, 0.812, 0.627)
	cst.border_color = Color(0.98, 0.76, 0.14)
	cst.set_border_width_all(6)
	cst.set_corner_radius_all(18)
	cst.content_margin_left = 20
	cst.content_margin_right = 20
	cst.content_margin_top = 16
	cst.content_margin_bottom = 16
	cst.shadow_color = Color(1.0, 0.78, 0.16, 0.50)
	cst.shadow_size = 14
	card.add_theme_stylebox_override("panel", cst)
	_spotlight_vbox.add_child(card)

	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 12)
	card.add_child(cv)

	var rib := PanelContainer.new()
	var rst := StyleBoxFlat.new()
	rst.bg_color = WEAPON_RIBBON_COLORS.get(wid, Color(0.12, 0.22, 0.34))
	rst.border_color = Color(0.96, 0.80, 0.36)
	rst.set_border_width_all(3)
	rst.set_corner_radius_all(10)
	rst.content_margin_left = 14
	rst.content_margin_right = 14
	rst.content_margin_top = 8
	rst.content_margin_bottom = 8
	rib.add_theme_stylebox_override("panel", rst)
	cv.add_child(rib)

	var rlbl := Label.new()
	rlbl.text = str(w.get("name", wid)).to_upper()
	rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rlbl.add_theme_font_size_override("font_size", 32)
	rlbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	rib.add_child(rlbl)

	var art := TextureRect.new()
	art.custom_minimum_size = Vector2(0, 210)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var wtex := _load_ui_subpath("weapon_cards/" + wid + ".png")
	if wtex == null:
		wtex = AssetLoader.load_texture(["weapon_" + wid], "ui")
	art.texture = wtex
	cv.add_child(art)

	var lim := int(w.get("per_level_limit", -1))
	var lim_pill := PanelContainer.new()
	lim_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var lpst := StyleBoxFlat.new()
	lpst.bg_color = Color(0.10, 0.24, 0.36) if lim < 0 else Color(0.62, 0.16, 0.10)
	lpst.border_color = Color(0.96, 0.78, 0.24)
	lpst.set_border_width_all(3)
	lpst.set_corner_radius_all(10)
	lpst.content_margin_left = 18
	lpst.content_margin_right = 18
	lpst.content_margin_top = 6
	lpst.content_margin_bottom = 6
	lim_pill.add_theme_stylebox_override("panel", lpst)
	cv.add_child(lim_pill)

	var lim_lbl := Label.new()
	lim_lbl.text = "CORE  •  ALL SHOTS" if lim < 0 else ("STRATEGIC LIMIT: %d / LEVEL" % lim)
	lim_lbl.add_theme_font_size_override("font_size", 22)
	lim_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.70))
	lim_pill.add_child(lim_lbl)

	var desc := Label.new()
	desc.text = str(w.get("description", ""))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc.add_theme_font_size_override("font_size", 21)
	desc.add_theme_color_override("font_color", Color(0.22, 0.15, 0.09))
	cv.add_child(desc)

	# Elastic pop-in + golden flash animation
	card.scale = Vector2(0.15, 0.15)
	card.modulate = Color(1.5, 1.35, 0.85, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.12, 1.12), 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate", Color(1.25, 1.15, 0.90, 1.0), 0.24)
	tw.set_parallel(false)
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.0, 1.0), 0.18).set_trans(Tween.TRANS_SINE)
	tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.22)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	_spotlight_vbox.add_child(btn_row)

	var keep_btn := Button.new()
	keep_btn.custom_minimum_size = Vector2(280, 76)
	keep_btn.text = "ADD TO ARSENAL"
	keep_btn.add_theme_font_size_override("font_size", 24)
	keep_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	keep_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.18, 0.42, 0.72), Color(0.08, 0.22, 0.42), 16, 4))
	keep_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -2.0, 0.04, 30)
		dismiss_weapon_spotlight(false)
	)
	btn_row.add_child(keep_btn)

	var eq_btn := Button.new()
	eq_btn.custom_minimum_size = Vector2(360, 76)
	eq_btn.text = "EQUIP & CONTINUE ▶"
	eq_btn.add_theme_font_size_override("font_size", 26)
	eq_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	eq_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	eq_btn.add_theme_constant_override("outline_size", 5)
	eq_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.22, 0.74, 0.18), Color(0.10, 0.42, 0.08), 16, 4))
	eq_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -2.0, 0.04, 30)
		dismiss_weapon_spotlight(true)
	)
	btn_row.add_child(eq_btn)

func dismiss_weapon_spotlight(equip: bool = false) -> void:
	var wid := _spotlight_weapon_id
	if equip and wid != "":
		_pending_weapon_id = wid
		SaveManager.select_weapon(wid)
		weapon_selected.emit(wid)
	SaveManager.mark_weapons_seen([wid])
	_spotlight_mode = ""
	_spotlight_weapon_id = ""
	if not _queued_spotlight_weapons.is_empty():
		var next_w := str(_queued_spotlight_weapons.pop_front())
		_show_weapon_unlocked_spotlight(next_w)
		return
	if _spotlight_bg != null:
		_spotlight_bg.visible = false
	_rebuild_active_page()

func _show_boss_defeated_spotlight(boss_lv: int) -> void:
	if _spotlight_vbox == null:
		return
	for c in _spotlight_vbox.get_children():
		c.queue_free()

	var b := GameData.get_boss_for_level(boss_lv)
	_spotlight_mode = "boss"
	_spotlight_boss_level = boss_lv
	_spotlight_weapon_id = ""
	_spotlight_bg.visible = true
	_spotlight_bg.modulate.a = 0.0
	create_tween().tween_property(_spotlight_bg, "modulate:a", 1.0, 0.22)
	AudioManager.play_sfx("victory_fanfare", -1.5, 0.0, 200)

	var hdr := PanelContainer.new()
	var hst := StyleBoxFlat.new()
	hst.bg_color = Color(0.42, 0.10, 0.08)
	hst.border_color = Color(0.98, 0.78, 0.18)
	hst.set_border_width_all(4)
	hst.set_corner_radius_all(14)
	hst.content_margin_left = 20
	hst.content_margin_right = 20
	hst.content_margin_top = 12
	hst.content_margin_bottom = 12
	hdr.add_theme_stylebox_override("panel", hst)
	_spotlight_vbox.add_child(hdr)

	var hlbl := _outlined_label("★  BOSS CAPTURED!  ★", 38, Color(1.0, 0.92, 0.42), OUTLINE_DARK, 6)
	hlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_child(hlbl)

	# Large center playing card that flips from Locked silhouette -> Defeated portrait!
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(520, 740)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_spotlight_vbox.add_child(holder)

	var locked_tex := _load_ui_subpath("boss_cards/boss_%d_locked.png" % boss_lv)
	if locked_tex == null:
		locked_tex = _load_ui_subpath("boss_cards/boss_generic_locked.png")
	var def_tex := _load_ui_subpath("boss_cards/boss_%d_defeated.png" % boss_lv)

	var card_node: Control
	if def_tex != null:
		var tr := TextureRect.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.pivot_offset = Vector2(260, 370)
		tr.texture = locked_tex if locked_tex != null else def_tex
		holder.add_child(tr)
		card_node = tr
	else:
		var proc := _make_procedural_boss_card(b)
		proc.set_anchors_preset(Control.PRESET_FULL_RECT)
		proc.pivot_offset = Vector2(260, 370)
		holder.add_child(proc)
		card_node = proc

	# Crimson DEFEATED stamp slamming down over card corner
	var stamp := PanelContainer.new()
	stamp.position = Vector2(120, 560)
	stamp.size = Vector2(280, 74)
	stamp.pivot_offset = Vector2(140, 37)
	stamp.rotation_degrees = -8.0
	var sst := StyleBoxFlat.new()
	sst.bg_color = Color(0.76, 0.10, 0.08, 0.90)
	sst.border_color = Color(1.0, 0.90, 0.60)
	sst.set_border_width_all(4)
	sst.set_corner_radius_all(10)
	stamp.add_theme_stylebox_override("panel", sst)
	stamp.modulate.a = 0.0
	stamp.scale = Vector2(2.2, 2.2)
	holder.add_child(stamp)

	var slbl := _outlined_label("DEFEATED", 36, Color(1.0, 0.96, 0.88), Color(0.28, 0.02, 0.02), 5)
	slbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stamp.add_child(slbl)

	# Flip choreography: start locked -> shake -> scale.x to 0 -> swap to Defeated -> scale.x to 1.08 -> 1.0 -> DEFEATED stamp slam!
	card_node.scale = Vector2(0.85, 0.85)
	var tw := create_tween()
	tw.tween_property(card_node, "scale", Vector2(1.0, 1.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card_node, "rotation_degrees", -4.0, 0.06)
	tw.tween_property(card_node, "rotation_degrees", 4.0, 0.06)
	tw.tween_property(card_node, "rotation_degrees", 0.0, 0.05)
	tw.tween_property(card_node, "scale:x", 0.02, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if card_node is TextureRect and def_tex != null:
			(card_node as TextureRect).texture = def_tex
		card_node.modulate = Color(1.5, 1.35, 0.82, 1.0)
	)
	tw.set_parallel(true)
	tw.tween_property(card_node, "scale:x", 1.08, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card_node, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.26)
	tw.set_parallel(false)
	tw.tween_property(card_node, "scale:x", 1.0, 0.10)
	tw.set_parallel(true)
	tw.tween_property(stamp, "modulate:a", 1.0, 0.12)
	tw.tween_property(stamp, "scale", Vector2(1.0, 1.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var nm := Label.new()
	nm.text = "%s  —  %s" % [str(b.get("card_label", "")), str(b.get("name", "Boss"))]
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	nm.add_theme_font_size_override("font_size", 28)
	nm.add_theme_color_override("font_color", Color(0.14, 0.10, 0.06))
	_spotlight_vbox.add_child(nm)

	var sub := Label.new()
	sub.text = "%s  •  Fortress: %s" % [str(b.get("title", "")), str(b.get("fortress", ""))]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD
	sub.add_theme_font_size_override("font_size", 21)
	sub.add_theme_color_override("font_color", Color(0.36, 0.24, 0.12))
	_spotlight_vbox.add_child(sub)

	var collect_btn := Button.new()
	collect_btn.custom_minimum_size = Vector2(400, 80)
	collect_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	collect_btn.text = "COLLECT CARD ▶"
	collect_btn.add_theme_font_size_override("font_size", 30)
	collect_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	collect_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	collect_btn.add_theme_constant_override("outline_size", 5)
	collect_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.22, 0.74, 0.18), Color(0.10, 0.42, 0.08), 16, 4))
	collect_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -2.0, 0.04, 30)
		dismiss_boss_spotlight()
	)
	_spotlight_vbox.add_child(collect_btn)

func dismiss_boss_spotlight() -> void:
	var blv := _spotlight_boss_level
	if blv > 0:
		SaveManager.mark_cards_tab_introduced()
		SaveManager.mark_defeated_bosses_seen([blv])
	_spotlight_mode = ""
	_spotlight_boss_level = -1
	if _spotlight_bg != null:
		_spotlight_bg.visible = false
	_show_toast("NEXT TARGET ADDED TO WANTED DECK!")
	if not _queued_spotlight_weapons.is_empty():
		var next_w := str(_queued_spotlight_weapons.pop_front())
		switch_tab("weapons")
		_show_weapon_unlocked_spotlight(next_w)
	else:
		_rebuild_active_page()

"""

if "func present_post_level_unlocks" not in s:
    s = s.replace(flag_marker, spotlight_code + flag_marker, 1)

p.write_text(s)
print("home_hub.gd updated with v0.11.0 spotlights & limits, lines:", len(s.splitlines()))

# Bump version to 0.11.0 / code 5
ep = Path("/workspace/ribat-raze/export_presets.cfg")
ep.write_text(ep.read_text().replace('version/code=4', 'version/code=5').replace('version/name="0.10.0"', 'version/name="0.11.0"'))
pg = Path("/workspace/ribat-raze/project.godot")
pg.write_text(pg.read_text().replace('v0.10.0', 'v0.11.0'))
print("Versions bumped to 0.11.0 (code 5)")
