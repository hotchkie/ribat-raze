from pathlib import Path

p = Path("/workspace/ribat-raze/scripts/ui/home_hub.gd")
s = p.read_text()

# 1. Add new state variables
if "var _pending_weapon_id" not in s:
    old_vars = "var _nav_slots: Dictionary = {}"
    new_vars = """var _nav_slots: Dictionary = {}
var _badge_nodes: Dictionary = {}
var _badge_time: float = 0.0
var _pending_weapon_id: String = ""
var _visible_weapon_card_count: int = 0
var _last_weapon_reveal_ids: Array = []
var _visible_wanted_card_count: int = 0
var _last_card_anim_mode: String = ""
var _card_modal_bg: ColorRect
var _card_modal_vbox: VBoxContainer
var _tour_bg: Control
var _tour_title: Label
var _tour_step_lbl: Label
var _tour_body: Label
var _tour_next_btn: Button
var _tour_step: int = -1
var _tour_active: bool = false"""
    assert old_vars in s, "old_vars missing"
    s = s.replace(old_vars, new_vars, 1)

# 2. Build card viewer modal + tour overlay in _ready
if "_build_card_modal()" not in s:
    s = s.replace(
        "\t_build_settings_modal()",
        "\t_build_settings_modal()\n\t_build_card_modal()\n\t_build_tour_overlay()",
        1
    )

# 3. Animate dock badges in _process
if "_update_dock_badges" not in s:
    s = s.replace(
        "\t_animate_ribat_dock(delta)",
        "\t_animate_ribat_dock(delta)\n\t_update_dock_badges(delta)",
        1
    )

# 4. Add badge dot to weapons & wanted dock slots
if "_badge_nodes[tid]" not in s:
    old_slot = '\t\t_nav_slots[tid] = {"icon": ic, "label": lbl}'
    new_slot = """\t\tif tid == "weapons" or tid == "wanted":
\t\t\tvar bdot := Panel.new()
\t\t\tbdot.set_anchors_preset(Control.PRESET_CENTER_TOP)
\t\t\tbdot.offset_left = 26
\t\t\tbdot.offset_right = 56
\t\t\tbdot.offset_top = 34
\t\t\tbdot.offset_bottom = 64
\t\t\tbdot.pivot_offset = Vector2(15, 15)
\t\t\tbdot.mouse_filter = Control.MOUSE_FILTER_IGNORE
\t\t\tvar bst := StyleBoxFlat.new()
\t\t\tbst.bg_color = Color(0.95, 0.16, 0.14)
\t\t\tbst.border_color = Color(1.0, 0.90, 0.34)
\t\t\tbst.set_border_width_all(3)
\t\t\tbst.set_corner_radius_all(15)
\t\t\tbdot.add_theme_stylebox_override("panel", bst)
\t\t\tbdot.visible = false
\t\t\tslot.add_child(bdot)
\t\t\tvar bl := Label.new()
\t\t\tbl.text = "!"
\t\t\tbl.set_anchors_preset(Control.PRESET_FULL_RECT)
\t\t\tbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
\t\t\tbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
\t\t\tbl.add_theme_font_size_override("font_size", 19)
\t\t\tbl.add_theme_color_override("font_color", Color(1, 1, 1))
\t\t\tbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
\t\t\tbdot.add_child(bl)
\t\t\t_badge_nodes[tid] = bdot
\t\t_nav_slots[tid] = {"icon": ic, "label": lbl}"""
    assert old_slot in s, "old_slot missing"
    s = s.replace(old_slot, new_slot, 1)

# 5. Replace _build_weapons_page() through just before TAB 2: UPGRADES
w_start_marker = "# ==============================================================================\n# TAB 1: WEAPONS"
w_end_marker = "# ==============================================================================\n# TAB 2: UPGRADES"
assert w_start_marker in s and w_end_marker in s, "weapons markers missing"
i0 = s.index(w_start_marker)
i1 = s.index(w_end_marker)

new_weapons_block = """# ==============================================================================
# SHARED PARCHMENT FRAME (WEAPONS & MOST WANTED CARDS)
# ==============================================================================
func _make_parchment_frame(title_text: String) -> VBoxContainer:
	var outer := PanelContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 18
	outer.offset_right = -18
	outer.offset_top = 142
	outer.offset_bottom = -172
	var ost := StyleBoxFlat.new()
	ost.bg_color = Color(0.91, 0.80, 0.62, 0.98)
	ost.border_color = Color(0.36, 0.23, 0.11)
	ost.set_border_width_all(6)
	ost.set_corner_radius_all(22)
	ost.content_margin_left = 16
	ost.content_margin_right = 16
	ost.content_margin_top = 14
	ost.content_margin_bottom = 14
	ost.shadow_color = Color(0.08, 0.05, 0.02, 0.42)
	ost.shadow_size = 8
	outer.add_theme_stylebox_override("panel", ost)
	_page_container.add_child(outer)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	outer.add_child(vb)

	var banner := PanelContainer.new()
	banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var bst := StyleBoxFlat.new()
	bst.bg_color = Color(0.07, 0.17, 0.27)
	bst.border_color = Color(0.86, 0.68, 0.26)
	bst.set_border_width_all(4)
	bst.set_corner_radius_all(12)
	bst.content_margin_left = 28
	bst.content_margin_right = 28
	bst.content_margin_top = 8
	bst.content_margin_bottom = 8
	banner.add_theme_stylebox_override("panel", bst)
	vb.add_child(banner)

	var tl := _outlined_label("◆  " + title_text + "  ◆", 30, Color(1.0, 0.96, 0.84), Color(0.04, 0.08, 0.14), 5)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_child(tl)
	return vb

func _animate_card_pop(card: Control, delay: float = 0.0) -> void:
	card.modulate = Color(1.4, 1.25, 0.82, 0.0)
	card.scale = Vector2(0.35, 0.35)
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.08, 1.08), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate", Color(1.22, 1.12, 0.88, 1.0), 0.20)
	tw.set_parallel(false)
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.0, 1.0), 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.18)

func _animate_card_flip_in(card: Control, delay: float = 0.0) -> void:
	card.modulate = Color(1.45, 1.28, 0.75, 0.0)
	card.scale = Vector2(0.06, 1.04)
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.06, 1.02), 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate", Color(1.18, 1.08, 0.88, 1.0), 0.22)
	tw.set_parallel(false)
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.0, 1.0), 0.14)
	tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.18)

func _animate_card_deal_in(card: Control, delay: float = 0.45) -> void:
	card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	card.scale = Vector2(0.55, 0.55)
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.05, 1.05), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.22)
	tw.set_parallel(false)
	tw.tween_property(card, "scale", Vector2(1.0, 1.0), 0.12)

func _load_ui_subpath(rel_path: String) -> Texture2D:
	var full := "res://assets/ui/" + rel_path
	if ResourceLoader.exists(full):
		return load(full) as Texture2D
	return null

# ==============================================================================
# TAB 1: WEAPONS (SELECT WEAPON PARCHMENT CARD GRID — UNLOCKED ONLY!)
# ==============================================================================
const WEAPON_RIBBON_COLORS := {
	"standard": Color(0.08, 0.22, 0.34),
	"he": Color(0.54, 0.17, 0.08),
	"ap": Color(0.28, 0.14, 0.44),
	"incendiary": Color(0.52, 0.10, 0.08),
	"bunker_buster": Color(0.14, 0.32, 0.16),
	"smoke": Color(0.10, 0.28, 0.46),
	"emp": Color(0.07, 0.30, 0.34),
	"cluster": Color(0.46, 0.28, 0.09),
	"thermite": Color(0.44, 0.11, 0.09),
	"flash": Color(0.14, 0.32, 0.48),
}

const WEAPON_BEST_TAGS := {
	"standard": ["LIGHT", "WOOD"],
	"he": ["LIGHT", "STONE"],
	"ap": ["HEAVY", "ARMOR"],
	"incendiary": ["WOOD", "LIGHT"],
	"bunker_buster": ["BUNKER", "STONE"],
	"smoke": ["INFANTRY", "STRUCTURE"],
	"emp": ["VEHICLE", "DRONE"],
	"cluster": ["INFANTRY", "LIGHT"],
	"thermite": ["ARMOR", "METAL"],
	"flash": ["INFANTRY", "DRONE"],
}

func _build_weapons_page() -> void:
	var vb := _make_parchment_frame("SELECT WEAPON")
	var eq_id: String = str(SaveManager.data.get("selected_weapon", "standard"))
	if _pending_weapon_id == "" or not SaveManager.is_weapon_unlocked(_pending_weapon_id):
		_pending_weapon_id = eq_id

	var unlocked_weapons: Array = SaveManager.get_unlocked_weapons()
	var unseen_ids: Array = SaveManager.get_unseen_unlocked_weapons()
	_last_weapon_reveal_ids = unseen_ids.duplicate()
	_visible_weapon_card_count = unlocked_weapons.size()

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)

	var reveal_idx := 0
	for w in unlocked_weapons:
		var wid: String = str(w["id"])
		var is_sel := (wid == _pending_weapon_id)
		var is_eq := (wid == eq_id)
		var dmg := int(round(SaveManager.get_weapon_damage(wid)))
		var wlv := SaveManager.get_weapon_level(wid)
		var ribbon_col: Color = WEAPON_RIBBON_COLORS.get(wid, Color(0.12, 0.22, 0.34))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 344)
		card.pivot_offset = Vector2(230, 172)
		var cst := StyleBoxFlat.new()
		cst.bg_color = Color(0.933, 0.812, 0.627)
		cst.border_color = Color(0.98, 0.78, 0.14) if is_sel else Color(0.46, 0.34, 0.20)
		cst.set_border_width_all(6 if is_sel else 3)
		cst.set_corner_radius_all(14)
		cst.content_margin_left = 10
		cst.content_margin_right = 10
		cst.content_margin_top = 10
		cst.content_margin_bottom = 10
		if is_sel:
			cst.shadow_color = Color(0.98, 0.76, 0.12, 0.55)
			cst.shadow_size = 8
		card.add_theme_stylebox_override("panel", cst)
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		# Colored top title ribbon
		var rib := PanelContainer.new()
		var rst := StyleBoxFlat.new()
		rst.bg_color = ribbon_col
		rst.border_color = Color(0.90, 0.76, 0.42) if is_sel else Color(0.20, 0.14, 0.08)
		rst.set_border_width_all(2)
		rst.set_corner_radius_all(8)
		rst.content_margin_left = 8
		rst.content_margin_right = 8
		rst.content_margin_top = 6
		rst.content_margin_bottom = 6
		rib.add_theme_stylebox_override("panel", rst)
		cv.add_child(rib)

		var rlbl := Label.new()
		var wname := str(w.get("name", wid)).to_upper()
		rlbl.text = wname + ("  ★" if is_eq else "")
		rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlbl.add_theme_font_size_override("font_size", 22)
		rlbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
		rib.add_child(rlbl)

		# Extracted illustrated shell artwork
		var art_box := TextureRect.new()
		art_box.custom_minimum_size = Vector2(0, 146)
		art_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		art_box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art_box.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wtex := _load_ui_subpath("weapon_cards/" + wid + ".png")
		if wtex == null:
			wtex = AssetLoader.load_texture(["weapon_" + wid], "ui")
		art_box.texture = wtex
		cv.add_child(art_box)

		# DAMAGE row with 6 segmented red/brown pips + bold damage number
		var dmg_row := HBoxContainer.new()
		dmg_row.alignment = BoxContainer.ALIGNMENT_CENTER
		dmg_row.add_theme_constant_override("separation", 6)
		cv.add_child(dmg_row)

		var dlbl := Label.new()
		dlbl.text = "DAMAGE"
		dlbl.add_theme_font_size_override("font_size", 17)
		dlbl.add_theme_color_override("font_color", Color(0.24, 0.16, 0.08))
		dmg_row.add_child(dlbl)

		var pips_filled: int = clampi(int(round(float(dmg) / 34.0)), 1, 6)
		for pi in range(6):
			var pip := Panel.new()
			pip.custom_minimum_size = Vector2(20, 18)
			var pst := StyleBoxFlat.new()
			pst.bg_color = Color(0.84, 0.24, 0.12) if pi < pips_filled else Color(0.40, 0.28, 0.18)
			pst.border_color = Color(0.22, 0.14, 0.08)
			pst.set_border_width_all(2)
			pst.set_corner_radius_all(3)
			pip.add_theme_stylebox_override("panel", pst)
			dmg_row.add_child(pip)

		var dnum := Label.new()
		dnum.text = str(dmg)
		dnum.add_theme_font_size_override("font_size", 24)
		dnum.add_theme_color_override("font_color", Color(0.18, 0.12, 0.06))
		dmg_row.add_child(dnum)

		# BEST AGAINST: row with two styled material/target badges
		var ba_lbl := Label.new()
		ba_lbl.text = "BEST AGAINST:  •  LV %d" % wlv
		ba_lbl.add_theme_font_size_override("font_size", 15)
		ba_lbl.add_theme_color_override("font_color", Color(0.32, 0.22, 0.12))
		cv.add_child(ba_lbl)

		var tag_row := HBoxContainer.new()
		tag_row.alignment = BoxContainer.ALIGNMENT_CENTER
		tag_row.add_theme_constant_override("separation", 8)
		cv.add_child(tag_row)

		var tags: Array = WEAPON_BEST_TAGS.get(wid, ["LIGHT", "STONE"])
		for tg in tags:
			var tpanel := PanelContainer.new()
			tpanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var tst := StyleBoxFlat.new()
			tst.bg_color = Color(0.36, 0.30, 0.24)
			tst.border_color = Color(0.20, 0.15, 0.10)
			tst.set_border_width_all(2)
			tst.set_corner_radius_all(6)
			tst.content_margin_left = 8
			tst.content_margin_right = 8
			tst.content_margin_top = 4
			tst.content_margin_bottom = 4
			tpanel.add_theme_stylebox_override("panel", tst)
			tag_row.add_child(tpanel)

			var tlbl := Label.new()
			tlbl.text = str(tg)
			tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tlbl.add_theme_font_size_override("font_size", 16)
			tlbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
			tpanel.add_child(tlbl)

		# Click overlay button covering the card
		var pick_btn := Button.new()
		pick_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		pick_btn.flat = true
		pick_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		var target_wid := wid
		pick_btn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			_pending_weapon_id = target_wid
			_rebuild_active_page()
		)
		card.add_child(pick_btn)

		if unseen_ids.has(wid):
			_animate_card_pop(card, float(reveal_idx) * 0.12)
			reveal_idx += 1

	if not unseen_ids.is_empty():
		SaveManager.mark_weapons_seen(unseen_ids)

	# Bottom action bar with chunky beveled green CONFIRM / EQUIPPED button
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 16)
	vb.add_child(bar)

	var confirm_btn := Button.new()
	confirm_btn.custom_minimum_size = Vector2(420, 74)
	var is_already_eq := (_pending_weapon_id == eq_id)
	confirm_btn.text = "✓ EQUIPPED" if is_already_eq else "CONFIRM"
	confirm_btn.add_theme_font_size_override("font_size", 32)
	confirm_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	confirm_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	confirm_btn.add_theme_constant_override("outline_size", 6)
	confirm_btn.add_theme_stylebox_override("normal", _glossy_btn_style(
		Color(0.16, 0.56, 0.22) if is_already_eq else Color(0.22, 0.72, 0.18),
		Color(0.08, 0.34, 0.12),
		16, 4
	))
	confirm_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -2.0, 0.05, 30)
		var sel_w := GameData.get_weapon(_pending_weapon_id)
		SaveManager.select_weapon(_pending_weapon_id)
		weapon_selected.emit(_pending_weapon_id)
		_show_toast("Equipped %s!" % str(sel_w.get("name", _pending_weapon_id)))
	)
	bar.add_child(confirm_btn)

"""

s = s[:i0] + new_weapons_block + s[i1:]

# 6. Replace _build_wanted_page() through just before TAB 5: SHOP
c_start_marker = "# ==============================================================================\n# TAB 4: WANTED"
c_end_marker = "# ==============================================================================\n# TAB 5: SHOP"
assert c_start_marker in s and c_end_marker in s, "wanted markers missing"
j0 = s.index(c_start_marker)
j1 = s.index(c_end_marker)

new_wanted_block = """# ==============================================================================
# TAB 4: WANTED (MOST WANTED DECK — DEFEATED CARDS + SINGLE NEXT LOCKED CARD!)
# ==============================================================================
func _build_wanted_page() -> void:
	var defeated: Array = SaveManager.data.get("defeated_bosses", [])
	var vb := _make_parchment_frame("MOST WANTED DECK  •  %d / %d" % [defeated.size(), GameData.bosses.size()])

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	scroll.add_child(grid)

	# Build progressive deck list: ALL defeated bosses + ONLY the single next locked boss!
	var deck_entries: Array = []
	var added_locked := false
	for b in GameData.bosses:
		var blv := int(b.get("level", 10))
		if defeated.has(blv):
			deck_entries.append({"boss": b, "captured": true})
		elif not added_locked:
			deck_entries.append({"boss": b, "captured": false})
			added_locked = true

	_visible_wanted_card_count = deck_entries.size()

	var first_intro := not SaveManager.is_cards_tab_introduced()
	var unseen_def: Array = SaveManager.get_unseen_defeated_bosses()
	_last_card_anim_mode = "none"
	if not unseen_def.is_empty():
		_last_card_anim_mode = "defeated_and_next"
	elif first_intro:
		_last_card_anim_mode = "first_locked"

	var flip_idx := 0
	for entry in deck_entries:
		var b: Dictionary = entry["boss"]
		var captured: bool = bool(entry["captured"])
		var blv := int(b.get("level", 10))

		var card := _make_boss_card_widget(b, captured)
		grid.add_child(card)

		if captured and unseen_def.has(blv):
			_animate_card_flip_in(card, float(flip_idx) * 0.14)
			flip_idx += 1
		elif (not captured) and (not unseen_def.is_empty()):
			_animate_card_deal_in(card, 0.45 + float(flip_idx) * 0.10)
		elif (not captured) and first_intro:
			_animate_card_pop(card, 0.06)

	if first_intro:
		SaveManager.mark_cards_tab_introduced()
	if not unseen_def.is_empty():
		SaveManager.mark_defeated_bosses_seen(unseen_def)

func _make_boss_card_widget(b: Dictionary, captured: bool) -> PanelContainer:
	var blv := int(b.get("level", 10))
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 620)
	card.pivot_offset = Vector2(230, 310)
	var cst := StyleBoxFlat.new()
	cst.bg_color = Color(0.92, 0.84, 0.68) if captured else Color(0.84, 0.77, 0.64)
	cst.border_color = Color(0.86, 0.64, 0.18) if captured else Color(0.38, 0.28, 0.18)
	cst.set_border_width_all(5 if captured else 4)
	cst.set_corner_radius_all(16)
	cst.content_margin_left = 10
	cst.content_margin_right = 10
	cst.content_margin_top = 10
	cst.content_margin_bottom = 10
	cst.shadow_color = Color(0, 0, 0, 0.35)
	cst.shadow_size = 6
	card.add_theme_stylebox_override("panel", cst)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	card.add_child(cv)

	var art_tex: Texture2D = null
	if captured:
		art_tex = _load_ui_subpath("boss_cards/boss_%d_defeated.png" % blv)
	else:
		art_tex = _load_ui_subpath("boss_cards/boss_%d_locked.png" % blv)
		if art_tex == null:
			art_tex = _load_ui_subpath("boss_cards/boss_generic_locked.png")

	if art_tex != null:
		var tr := TextureRect.new()
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.texture = art_tex
		cv.add_child(tr)
	else:
		# Crisp procedural GWOT aged-paper playing card fallback for defeated bosses beyond PDF 8
		cv.add_child(_make_procedural_boss_card(b))

	# Clean bottom status ribbon
	var cap := PanelContainer.new()
	var cap_st := StyleBoxFlat.new()
	cap_st.bg_color = Color(0.10, 0.24, 0.16) if captured else Color(0.24, 0.16, 0.10)
	cap_st.border_color = Color(0.88, 0.70, 0.26) if captured else Color(0.56, 0.42, 0.26)
	cap_st.set_border_width_all(2)
	cap_st.set_corner_radius_all(8)
	cap_st.content_margin_left = 8
	cap_st.content_margin_right = 8
	cap_st.content_margin_top = 6
	cap_st.content_margin_bottom = 6
	cap.add_theme_stylebox_override("panel", cap_st)
	cv.add_child(cap)

	var clbl := Label.new()
	if captured:
		clbl.text = "%s  •  LV %d  •  DEFEATED" % [str(b.get("card_label", "")), blv]
		clbl.add_theme_color_override("font_color", Color(0.96, 0.90, 0.56))
	else:
		clbl.text = "UNKNOWN TARGET  •  LV %d" % blv
		clbl.add_theme_color_override("font_color", Color(0.94, 0.84, 0.68))
	clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clbl.add_theme_font_size_override("font_size", 19)
	cap.add_child(clbl)

	if captured:
		var tap := Button.new()
		tap.set_anchors_preset(Control.PRESET_FULL_RECT)
		tap.flat = true
		tap.mouse_filter = Control.MOUSE_FILTER_PASS
		var boss_copy := b.duplicate(true)
		tap.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			_open_card_modal(boss_copy)
		)
		card.add_child(tap)
	return card

func _make_procedural_boss_card(b: Dictionary) -> PanelContainer:
	var suit_glyph := {"spades": "♠", "clubs": "♣", "hearts": "♥", "diamonds": "♦", "joker": "★"}
	var suit_str := str(b.get("card_suit", "spades"))
	var suit_col_str := str(b.get("suit_color", "black"))
	var rank_str := str(b.get("card_rank", "A"))
	var glyph := str(suit_glyph.get(suit_str, "♠"))
	var pip_color := Color(0.76, 0.12, 0.12) if suit_col_str == "red" else (Color(0.74, 0.54, 0.10) if suit_col_str == "gold" else Color(0.08, 0.08, 0.10))

	var paper := PanelContainer.new()
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pst := StyleBoxFlat.new()
	pst.bg_color = Color(0.93, 0.87, 0.74)
	pst.border_color = Color(0.36, 0.24, 0.12)
	pst.set_border_width_all(4)
	pst.set_corner_radius_all(12)
	pst.content_margin_left = 14
	pst.content_margin_right = 14
	pst.content_margin_top = 12
	pst.content_margin_bottom = 12
	paper.add_theme_stylebox_override("panel", pst)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	paper.add_child(pv)

	var top_r := HBoxContainer.new()
	pv.add_child(top_r)
	var tl_pip := Label.new()
	tl_pip.text = "%s\n%s" % [rank_str, glyph]
	tl_pip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl_pip.add_theme_font_size_override("font_size", 32)
	tl_pip.add_theme_color_override("font_color", pip_color)
	top_r.add_child(tl_pip)

	var hdr := Label.new()
	hdr.text = "MOST WANTED"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", Color(0.34, 0.20, 0.10))
	top_r.add_child(hdr)

	var tr_pip := Label.new()
	tr_pip.text = "%s\n%s" % [rank_str, glyph]
	tr_pip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tr_pip.add_theme_font_size_override("font_size", 32)
	tr_pip.add_theme_color_override("font_color", pip_color)
	top_r.add_child(tr_pip)

	var mid := PanelContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color(0.86, 0.78, 0.62)
	mst.border_color = Color(0.42, 0.30, 0.16)
	mst.set_border_width_all(3)
	mst.set_corner_radius_all(8)
	mst.content_margin_left = 10
	mst.content_margin_right = 10
	mst.content_margin_top = 12
	mst.content_margin_bottom = 12
	mid.add_theme_stylebox_override("panel", mst)
	pv.add_child(mid)

	var mv := VBoxContainer.new()
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.add_theme_constant_override("separation", 8)
	mid.add_child(mv)

	var nm := Label.new()
	nm.text = str(b.get("name", "Commander")).to_upper()
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	nm.add_theme_font_size_override("font_size", 23)
	nm.add_theme_color_override("font_color", Color(0.14, 0.10, 0.06))
	mv.add_child(nm)

	var ttl := Label.new()
	ttl.text = str(b.get("title", ""))
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.autowrap_mode = TextServer.AUTOWRAP_WORD
	ttl.add_theme_font_size_override("font_size", 19)
	ttl.add_theme_color_override("font_color", Color(0.38, 0.24, 0.12))
	mv.add_child(ttl)

	var fort := Label.new()
	fort.text = "Fortress: " + str(b.get("fortress", ""))
	fort.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fort.autowrap_mode = TextServer.AUTOWRAP_WORD
	fort.add_theme_font_size_override("font_size", 17)
	fort.add_theme_color_override("font_color", Color(0.30, 0.24, 0.16))
	mv.add_child(fort)

	var stamp := PanelContainer.new()
	stamp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sst := StyleBoxFlat.new()
	sst.bg_color = Color(0.76, 0.12, 0.10, 0.14)
	sst.border_color = Color(0.74, 0.12, 0.10)
	sst.set_border_width_all(4)
	sst.set_corner_radius_all(6)
	sst.content_margin_left = 14
	sst.content_margin_right = 14
	sst.content_margin_top = 4
	sst.content_margin_bottom = 4
	stamp.add_theme_stylebox_override("panel", sst)
	mv.add_child(stamp)

	var slbl := Label.new()
	slbl.text = "DEFEATED"
	slbl.add_theme_font_size_override("font_size", 24)
	slbl.add_theme_color_override("font_color", Color(0.74, 0.12, 0.10))
	stamp.add_child(slbl)
	return paper

"""

s = s[:j0] + new_wanted_block + s[j1:]

# 7. Append dock badge updater, card viewer modal, and 5-step Guided Home Tour at the end before RibatFlagWave
flag_marker = "class RibatFlagWave extends Control:"
assert flag_marker in s, "RibatFlagWave missing"

extra_methods = """
func _update_dock_badges(delta: float) -> void:
	_badge_time += delta * 5.2
	var pulse := 1.0 + sin(_badge_time) * 0.12
	var w_dot: Control = _badge_nodes.get("weapons")
	if w_dot != null and is_instance_valid(w_dot):
		w_dot.visible = SaveManager.has_unseen_weapons() and _active_tab != "weapons"
		if w_dot.visible:
			w_dot.scale = Vector2(pulse, pulse)
	var c_dot: Control = _badge_nodes.get("wanted")
	if c_dot != null and is_instance_valid(c_dot):
		c_dot.visible = SaveManager.has_unseen_cards() and _active_tab != "wanted"
		if c_dot.visible:
			c_dot.scale = Vector2(pulse, pulse)

func _build_card_modal() -> void:
	_card_modal_bg = ColorRect.new()
	_card_modal_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card_modal_bg.color = Color(0.04, 0.06, 0.10, 0.82)
	_card_modal_bg.visible = false
	_root.add_child(_card_modal_bg)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.offset_left = -430
	frame.offset_right = 430
	frame.offset_top = -650
	frame.offset_bottom = 650
	frame.add_theme_stylebox_override("panel", _style(Color(0.92, 0.82, 0.64), Color(0.86, 0.66, 0.22), 24, 6, 22, 22, 10))
	_card_modal_bg.add_child(frame)

	_card_modal_vbox = VBoxContainer.new()
	_card_modal_vbox.add_theme_constant_override("separation", 12)
	frame.add_child(_card_modal_vbox)

func _open_card_modal(b: Dictionary) -> void:
	if _card_modal_vbox == null:
		return
	for c in _card_modal_vbox.get_children():
		c.queue_free()

	var blv := int(b.get("level", 10))
	var art_tex := _load_ui_subpath("boss_cards/boss_%d_defeated.png" % blv)
	if art_tex != null:
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(0, 860)
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = art_tex
		_card_modal_vbox.add_child(tr)
	else:
		var proc := _make_procedural_boss_card(b)
		proc.custom_minimum_size = Vector2(0, 820)
		_card_modal_vbox.add_child(proc)

	var nm := Label.new()
	nm.text = "%s  —  %s" % [str(b.get("card_label", "")), str(b.get("name", ""))]
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	nm.add_theme_font_size_override("font_size", 28)
	nm.add_theme_color_override("font_color", Color(0.14, 0.10, 0.06))
	_card_modal_vbox.add_child(nm)

	var meta := Label.new()
	meta.text = "%s • Fortress: %s • Boss LV %d" % [str(b.get("title", "")), str(b.get("fortress", "")), blv]
	meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD
	meta.add_theme_font_size_override("font_size", 21)
	meta.add_theme_color_override("font_color", Color(0.36, 0.24, 0.12))
	_card_modal_vbox.add_child(meta)

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(300, 72)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.text = "CLOSE"
	close_btn.add_theme_font_size_override("font_size", 28)
	close_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	close_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.16, 0.42, 0.72), Color(0.08, 0.22, 0.42), 16, 4))
	close_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_card_modal_bg.visible = false
	)
	_card_modal_vbox.add_child(close_btn)
	_card_modal_bg.visible = true

const TOUR_STEPS := [
	{
		"tab": "home",
		"title": "CAMPAIGN MAP",
		"body": "Scroll back & forth along the desert road — tap any cleared level to replay it for 33% rewards, or hit Play to advance!"
	},
	{
		"tab": "weapons",
		"title": "WEAPONS ARSENAL",
		"body": "Equip and review your unlocked shells here — new weapons appear as you advance through the campaign!"
	},
	{
		"tab": "upgrades",
		"title": "CANNON UPGRADES",
		"body": "Spend Dinar coins here to boost Cannon Power, Blast Damage, and shell effectiveness."
	},
	{
		"tab": "wanted",
		"title": "MOST WANTED DECK",
		"body": "Defeat a Boss every 10 levels to claim their Most Wanted card and reveal the next target!"
	},
	{
		"tab": "shop",
		"title": "QUARTERMASTER SHOP",
		"body": "Stock up on Dinar, Aqeeq gems, and instant life refills whenever you need reinforcements."
	},
]

func _build_tour_overlay() -> void:
	_tour_bg = Control.new()
	_tour_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tour_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_tour_bg.visible = false
	_root.add_child(_tour_bg)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.04, 0.07, 0.12, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_tour_bg.add_child(shade)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -460
	card.offset_right = 460
	card.offset_top = -540
	card.offset_bottom = -200
	card.add_theme_stylebox_override("panel", _style(Color(0.94, 0.85, 0.68, 0.99), Color(0.88, 0.68, 0.24), 22, 6, 24, 20, 10))
	_tour_bg.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var top_r := HBoxContainer.new()
	vb.add_child(top_r)

	_tour_title = Label.new()
	_tour_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tour_title.add_theme_font_size_override("font_size", 30)
	_tour_title.add_theme_color_override("font_color", Color(0.08, 0.18, 0.30))
	top_r.add_child(_tour_title)

	_tour_step_lbl = Label.new()
	_tour_step_lbl.add_theme_font_size_override("font_size", 22)
	_tour_step_lbl.add_theme_color_override("font_color", Color(0.46, 0.30, 0.12))
	top_r.add_child(_tour_step_lbl)

	_tour_body = Label.new()
	_tour_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	_tour_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tour_body.add_theme_font_size_override("font_size", 24)
	_tour_body.add_theme_color_override("font_color", Color(0.20, 0.14, 0.08))
	vb.add_child(_tour_body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 14)
	vb.add_child(btn_row)

	var skip_btn := Button.new()
	skip_btn.custom_minimum_size = Vector2(180, 68)
	skip_btn.text = "SKIP"
	skip_btn.add_theme_font_size_override("font_size", 24)
	skip_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	skip_btn.add_theme_stylebox_override("normal", _style(Color(0.36, 0.40, 0.48), OUTLINE_DARK, 14, 3, 10, 6))
	skip_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		finish_home_tour()
	)
	btn_row.add_child(skip_btn)

	_tour_next_btn = Button.new()
	_tour_next_btn.custom_minimum_size = Vector2(260, 68)
	_tour_next_btn.text = "NEXT ▶"
	_tour_next_btn.add_theme_font_size_override("font_size", 26)
	_tour_next_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	_tour_next_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.22, 0.74, 0.18), Color(0.10, 0.42, 0.08), 14, 4))
	_tour_next_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -2.0, 0.05, 30)
		advance_home_tour()
	)
	btn_row.add_child(_tour_next_btn)

func start_home_tour() -> void:
	if _tour_active:
		return
	_tour_active = true
	_tour_step = 0
	if _tour_bg != null:
		_tour_bg.visible = true
	_apply_tour_step()

func advance_home_tour() -> void:
	if not _tour_active:
		return
	_tour_step += 1
	if _tour_step >= TOUR_STEPS.size():
		finish_home_tour()
	else:
		_apply_tour_step()

func finish_home_tour() -> void:
	_tour_active = false
	_tour_step = -1
	if _tour_bg != null:
		_tour_bg.visible = false
	SaveManager.mark_home_tour_done()
	switch_tab("home")

func is_tour_active() -> bool:
	return _tour_active

func _apply_tour_step() -> void:
	var st: Dictionary = TOUR_STEPS[_tour_step]
	switch_tab(str(st["tab"]))
	_tour_title.text = str(st["title"])
	_tour_step_lbl.text = "%d / %d" % [_tour_step + 1, TOUR_STEPS.size()]
	_tour_body.text = str(st["body"])
	_tour_next_btn.text = "LET'S PLAY! ▶" if (_tour_step == TOUR_STEPS.size() - 1) else "NEXT ▶"

"""

if "func start_home_tour" not in s:
    s = s.replace(flag_marker, extra_methods + flag_marker, 1)

p.write_text(s)
print("home_hub.gd patched successfully, lines:", len(s.splitlines()))

# Bump version to 0.10.0 / code 4
ep = Path("/workspace/ribat-raze/export_presets.cfg")
ep.write_text(ep.read_text().replace('version/code=3', 'version/code=4').replace('version/name="0.9.0"', 'version/name="0.10.0"'))
pg = Path("/workspace/ribat-raze/project.godot")
pg.write_text(pg.read_text().replace('v0.9.0', 'v0.10.0'))
print("Versions bumped to 0.10.0 (code 4)")
