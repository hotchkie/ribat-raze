class_name HomeHub
extends CanvasLayer

signal play_requested(level_num: int)
signal weapon_selected(weapon_id: String)
signal level_preview_changed(level_num: int)

const ShopStyle = preload("res://scripts/ui/shop_style.gd")

const TAB_ORDER := ["weapons", "home", "wanted", "shop"]
const TAB_LABELS := {
	"weapons": "Weapons",
	"home": "Home",
	"wanted": "Wanted",
	"shop": "Shop"
}
const TAB_ICONS := {
	"weapons": "nav_weapons",
	"home": "dock_ribat_icon",
	"wanted": "nav_wanted",
	"shop": "nav_shop"
}

const OUTLINE_DARK := Color(0.10, 0.14, 0.20)

class CampaignTrailControl extends Control:
	var node_points: Array[Vector2] = []
	var completed_count: int = 0

	func _draw() -> void:
		if node_points.size() < 2:
			return
		# Sample smooth winding desert cobblestone road polyline
		var samples: Array[Vector2] = []
		for i in range(node_points.size() - 1):
			var p0: Vector2 = node_points[i]
			var p1: Vector2 = node_points[i + 1]
			var mid: Vector2 = (p0 + p1) * 0.5
			var ctrl: Vector2 = Vector2(mid.x + (p1.x - p0.x) * 0.22, mid.y)
			var steps: int = 22
			for s in range(steps):
				var t: float = float(s) / float(steps)
				var u: float = 1.0 - t
				samples.append((u * u) * p0 + (2.0 * u * t) * ctrl + (t * t) * p1)
		samples.append(node_points[node_points.size() - 1])

		# 1. Soft warm ground shadow under the road
		draw_polyline(samples, Color(0.36, 0.24, 0.11, 0.34), 60.0, true)
		# 2. Sandstone curb base
		draw_polyline(samples, Color(0.60, 0.44, 0.25, 0.92), 46.0, true)
		# 3. Warm sandy-cream flagstone road bed (#EED9A8)
		draw_polyline(samples, Color(0.93, 0.85, 0.66, 0.98), 36.0, true)
		# 4. Sunlit center flagstone highlight
		draw_polyline(samples, Color(0.97, 0.91, 0.77, 0.75), 20.0, true)

		# 5. Flagstone paver seams & staggered sandstone border boulders on both flanks!
		var seam_col := Color(0.68, 0.53, 0.34, 0.55)
		var rock_dark := Color(0.56, 0.40, 0.22, 0.96)
		var rock_mid := Color(0.76, 0.60, 0.38, 0.98)
		var rock_hi := Color(0.91, 0.79, 0.56, 0.95)
		var rock_outline := Color(0.34, 0.23, 0.12, 0.78)
		var dist_acc: float = 0.0
		var stone_idx: int = 0

		for idx in range(1, samples.size()):
			var a: Vector2 = samples[idx - 1]
			var b: Vector2 = samples[idx]
			var seg: Vector2 = b - a
			var slen: float = seg.length()
			if slen < 0.01:
				continue
			dist_acc += slen
			if dist_acc >= 22.0:
				dist_acc = 0.0
				stone_idx += 1
				var dir: Vector2 = seg / slen
				var nrm: Vector2 = Vector2(-dir.y, dir.x)
				# Subtle flagstone cross-seam across road
				draw_line(b - nrm * 15.0, b + nrm * 15.0, seam_col, 2.2, true)
				# Staggered sandstone border rocks on left & right edges
				for side in [-1.0, 1.0]:
					var jitter: float = 2.0 if ((stone_idx + int(side > 0)) % 2 == 0) else -1.5
					var rpos: Vector2 = b + nrm * (side * (23.5 + jitter))
					var rad: float = 7.4 if (stone_idx % 3 == 0) else 5.8
					draw_circle(rpos + Vector2(1.5, 2.0), rad, Color(0.30, 0.20, 0.09, 0.38))
					draw_circle(rpos, rad + 1.2, rock_outline)
					draw_circle(rpos, rad, rock_dark if (stone_idx % 2 == 0) else rock_mid)
					draw_circle(rpos + Vector2(-1.5, -1.6), rad * 0.52, rock_hi)

var _active_tab: String = "home"
var _selected_level: int = 1
var _map_replay_day: String = ""
var _map_node_count: int = 0
var _map_dragged: bool = false
var _map_press_pos: Vector2 = Vector2.ZERO
var _keep_map_scroll: bool = false
var _saved_map_scroll: int = 0

var _root: Control
var _parchment_bg: TextureRect
var _dinar_label: Label
var _aqeeq_label: Label
var _lives_label: Label
var _regen_timer: float = 0.0
var _weapon_recharge_ui: Dictionary = {}
var _top_bar: HBoxContainer
var _top_bar_bg: Control
var _life_regen_label: Label
var _weapons_scroll: ScrollContainer
var _weapon_detail_bg: ColorRect
var _weapon_detail_frame: PanelContainer
var _weapon_detail_vbox: VBoxContainer
var _weapon_detail_scroll: ScrollContainer
var _weapon_detail_id: String = ""
var _weapon_backdrop_pressed: bool = false
var _detail_charge_label: Label
var _detail_timer_label: Label
var _detail_recharge_button: Button
var _detail_recharge_progress: ProgressBar

var _page_container: Control
var _map_scroll: ScrollContainer
var _active_pin_node: TextureRect
var _play_btn: Button
var _bob_time: float = 0.0
var _ribat_icon: TextureRect
var _ribat_flag: Control
var _ribat_time: float = 0.0
var _ribat_base_scale: float = 1.28

var _nav_slots: Dictionary = {}
var _badge_nodes: Dictionary = {}
var _badge_time: float = 0.0
var _shop_badge: Panel
var _shop_badge_label: Label
var _shop_badge_time: float = 0.0
var _shop_badge_poll: float = 0.0
var _shop_badge_count: int = 0
var _shop_countdown: Label
var _shop_countdown_timer: float = 0.0
var _pending_weapon_id: String = ""
var _visible_weapon_card_count: int = 0
var _last_weapon_reveal_ids: Array = []
var _visible_wanted_card_count: int = 0
var _last_card_anim_mode: String = ""
var _card_modal_bg: ColorRect
var _card_modal_vbox: VBoxContainer
var _card_modal_frame: PanelContainer
var _card_backdrop_pressed := false
var _tour_card: PanelContainer
var _tour_bg: Control
var _tour_title: Label
var _tour_step_lbl: Label
var _tour_body: Label
var _tour_next_btn: Button
var _tour_step: int = -1
var _tour_active: bool = false
var _spotlight_bg: ColorRect
var _spotlight_tween: Tween
var _spotlight_vbox: VBoxContainer
var _spotlight_mode: String = ""
var _spotlight_weapon_id: String = ""
var _spotlight_boss_level: int = -1
var _queued_spotlight_weapons: Array = []
var _settings_bg: ColorRect
var _sound_btn: Button
var _toast_label: Label
var _toast_timer: float = 0.0

func _ready() -> void:
	layer = 20
	_selected_level = clampi(int(SaveManager.data.get("current_level", 1)), 1, max(1, int(SaveManager.data.get("highest_level", 1))))
	_build_shell()
	_build_weapon_detail_modal()
	_build_settings_modal()
	_build_card_modal()
	_build_tour_overlay()
	_build_spotlight_overlay()
	SaveManager.state_changed.connect(refresh_all)
	switch_tab("home")

func _process(delta: float) -> void:
	if not visible:
		return
	if _active_tab == "shop":
		_shop_countdown_timer += delta
		if _shop_countdown_timer >= 1.0:
			_shop_countdown_timer = fmod(_shop_countdown_timer, 1.0)
			_update_shop_countdown()
	_regen_timer += delta
	if _regen_timer >= 1.0:
		_regen_timer = fmod(_regen_timer, 1.0)
		_refresh_top_bar()
		if _active_tab == "home":
			SaveManager.sync_daily_replays()
			if _map_replay_day != SaveManager.daily_replays_day:
				_map_replay_day = SaveManager.daily_replays_day
				if _map_scroll != null and is_instance_valid(_map_scroll):
					_saved_map_scroll = _map_scroll.scroll_vertical
					_keep_map_scroll = true
				SaveManager.save_game(false)
				_rebuild_active_page()
		if _active_tab == "shop":
			if SaveManager.sync_daily_missions():
				SaveManager.save_game(false)
				_rebuild_active_page()
		if _active_tab == "weapons":
			SaveManager.sync_weapon_recharges(GameData.weapons_by_id)
			for wid in _weapon_recharge_ui.keys():
				_refresh_weapon_recharge_card(str(wid))
			_update_weapon_detail_recharge()
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.visible = false
	_animate_ribat_dock(delta)
	_update_dock_badges(delta)
	if _active_tab == "home" and _active_pin_node != null and is_instance_valid(_active_pin_node):
		_bob_time += delta * 3.8
		var bob := sin(_bob_time) * 7.5
		_active_pin_node.position.y = float(_active_pin_node.get_meta("base_y", 0.0)) + bob
		var sc := 1.0 + sin(_bob_time) * 0.045
		_active_pin_node.scale = Vector2(sc, sc)

func get_active_tab() -> String:
	return _active_tab

func get_selected_level() -> int:
	return _selected_level

func get_map_node_count() -> int:
	return _map_node_count

func show_hub() -> void:
	visible = true
	_selected_level = clampi(int(SaveManager.data.get("current_level", 1)), 1, max(1, int(SaveManager.data.get("highest_level", 1))))
	refresh_all()

func hide_hub() -> void:
	visible = false
	_close_weapon_detail()
	_close_card_modal()
	if _settings_bg != null:
		_settings_bg.visible = false

func refresh_all() -> void:
	_refresh_top_bar()
	_rebuild_active_page()

func _style(bg: Color, border: Color, radius: int = 18, bw: int = 4, pad_x: int = 14, pad_y: int = 8, shadow_px: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	if shadow_px > 0:
		s.shadow_color = Color(0.10, 0.12, 0.16, 0.35)
		s.shadow_size = shadow_px
		s.shadow_offset = Vector2(0, shadow_px)
	return s

func _glossy_btn_style(fill: Color, bevel_bottom: Color, radius: int = 24, bw: int = 4) -> StyleBoxFlat:
	return ArcadeStyle.button_style(fill, bevel_bottom, radius, bw, false)

func _icon(alias: String, sz: Vector2 = Vector2(40, 40)) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var tex := AssetLoader.load_texture([alias], "ui")
	if tex != null:
		tr.texture = tex
	return tr

func _outlined_label(txt: String, font_sz: int, col: Color, outline_col: Color = OUTLINE_DARK, outline_sz: int = 6) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline_col)
	l.add_theme_constant_override("outline_size", outline_sz)
	return l

func _show_toast(msg: String) -> void:
	if _toast_label == null:
		return
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.text = msg
	_toast_label.visible = true
	if is_weapon_detail_open():
		_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_toast_label.offset_left = -440
		_toast_label.offset_right = 440
		_toast_label.offset_top = 246
		_toast_label.offset_bottom = 306
	else:
		_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_toast_label.offset_left = -440
		_toast_label.offset_right = 440
		_toast_label.offset_top = -335
		_toast_label.offset_bottom = -275
	_toast_timer = 2.0

# ==============================================================================
# SHELL: PARCHMENT BASE + FLOATING TOP RESOURCE PILLS + GLOSSY BLUE BOTTOM DOCK
# ==============================================================================
func _build_shell() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Warm illustrated desert parchment backdrop for all tabs
	_parchment_bg = TextureRect.new()
	_parchment_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_parchment_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_parchment_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var ptex := AssetLoader.load_texture(["map_parchment_tile"], "ui")
	if ptex != null:
		_parchment_bg.texture = ptex
	_parchment_bg.z_index = -3000
	_root.add_child(_parchment_bg)

	# Main page container (HOME spans full height behind floating pills & dock; sub-tabs use safe margins)
	_page_container = Control.new()
	_page_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_page_container)

	# === ORNATE DARK-GOLD TOP INFO BAR ===
	_top_bar_bg = ShopStyle.HubBar.new(true)
	_top_bar_bg.name = "TopInfoBarBackground"
	_top_bar_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar_bg.offset_bottom = 164
	_root.add_child(_top_bar_bg)

	var top_bar := HBoxContainer.new()
	_top_bar = top_bar
	top_bar.name = "TopInfoBar"
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 16
	top_bar.offset_right = -16
	top_bar.offset_top = 24
	top_bar.offset_bottom = 86
	top_bar.add_theme_constant_override("separation", 10)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top_bar)

	var brand := Control.new()
	brand.name = "RibatRaidBrand"
	brand.custom_minimum_size = Vector2(184, 0)
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var brand_text := ShopStyle.vbox(-3)
	brand_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	brand_text.offset_left = 4
	brand_text.offset_right = -4
	brand_text.offset_top = -6
	brand_text.offset_bottom = 55
	brand_text.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var swords := ShopStyle.art(load("res://assets/ui/shop/brand_scimitars.png"), Vector2(68, 30))
	swords.name = "BrandCrossedScimitars"
	brand_text.add_child(swords)
	for word in ["RIBAT", "RAID"]:
		var word_label: Label = ShopStyle.label(word, 29, ShopStyle.GOLD, true, true)
		word_label.add_theme_color_override("font_outline_color", Color("#100A05"))
		word_label.add_theme_constant_override("outline_size", 3)
		brand_text.add_child(word_label)
	brand.add_child(brand_text)
	top_bar.add_child(brand)

	_dinar_label = _build_resource_pill(top_bar, "coin_dinar", "1200", true, func(): switch_tab("shop"))
	_aqeeq_label = _build_resource_pill(top_bar, "gem_aqeeq", "15", true, func(): switch_tab("shop"))
	_lives_label = _build_resource_pill(top_bar, "heart_life", "3/3", true, _open_shop_life_refill)

	var gear := ShopStyle.RoundControlButton.new("gear")
	gear.name = "SettingsButton"
	gear.tooltip_text = "Settings"
	gear.custom_minimum_size = Vector2(70, 62)
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_open_settings()
	)
	top_bar.add_child(gear)


	# Toast banner
	_toast_label = _outlined_label("", 25, Color(1.0, 0.98, 0.88), OUTLINE_DARK, 5)
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_label.offset_left = -440
	_toast_label.offset_right = 440
	_toast_label.offset_top = -335
	_toast_label.offset_bottom = -275
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_stylebox_override("normal", _style(Color(0.16, 0.64, 0.28, 0.96), OUTLINE_DARK, 18, 4, 16, 8, 4))
	_toast_label.visible = false
	_root.add_child(_toast_label)

	# === ORNATE DARK-GOLD BOTTOM NAVIGATION DOCK ===
	var dock_bg := ShopStyle.HubBar.new(false)
	dock_bg.name = "BottomTabBar"
	dock_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock_bg.offset_left = 0
	dock_bg.offset_right = 0
	dock_bg.offset_top = -154
	dock_bg.offset_bottom = 0
	_root.add_child(dock_bg)

	# 4 icon-driven tabs with Base-Demolish pop-up active icon!
	var nav_row := HBoxContainer.new()
	nav_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	nav_row.offset_left = 8
	nav_row.offset_right = -8
	nav_row.offset_top = -196
	nav_row.offset_bottom = -6
	nav_row.add_theme_constant_override("separation", 4)
	nav_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(nav_row)

	for i in range(TAB_ORDER.size()):
		var tid: String = TAB_ORDER[i]
		var slot := Control.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		nav_row.add_child(slot)

		var tile := ShopStyle.DockTile.new()
		tile.name = "DockPedestal_" + tid
		tile.set_anchors_preset(Control.PRESET_CENTER_TOP)
		tile.offset_left = -128
		tile.offset_right = 128
		tile.offset_top = 4
		tile.offset_bottom = 188
		tile.active = tid == _active_tab
		slot.add_child(tile)

		var btn := Button.new()
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.flat = true
		btn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			switch_tab(tid)
		)
		slot.add_child(btn)

		var ic := _icon(str(TAB_ICONS[tid]), Vector2(104, 104))
		ic.set_anchors_preset(Control.PRESET_CENTER_TOP)
		ic.offset_left = -52
		ic.offset_right = 52
		ic.offset_top = 46
		ic.offset_bottom = 150
		ic.pivot_offset = Vector2(52, 52)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(ic)

		var lbl := _outlined_label(str(TAB_LABELS[tid]), 25, Color("#D8C19A"), Color("#160E08"), 3)
		lbl.add_theme_font_override("font", ShopStyle.font(true))
		lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		lbl.offset_top = -42
		lbl.offset_bottom = -6
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(lbl)

		if tid == "home":
			_ribat_icon = ic
			_ribat_flag = RibatFlagWave.new()
			_ribat_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ribat_flag.set_anchors_preset(Control.PRESET_FULL_RECT)
			ic.add_child(_ribat_flag)
		if tid == "weapons" or tid == "wanted":
			var bdot := Panel.new()
			bdot.set_anchors_preset(Control.PRESET_CENTER_TOP)
			bdot.offset_left = 26
			bdot.offset_right = 56
			bdot.offset_top = 34
			bdot.offset_bottom = 64
			bdot.pivot_offset = Vector2(15, 15)
			bdot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bst := StyleBoxFlat.new()
			bst.bg_color = Color(0.95, 0.16, 0.14)
			bst.border_color = Color(1.0, 0.90, 0.34)
			bst.set_border_width_all(3)
			bst.set_corner_radius_all(15)
			bdot.add_theme_stylebox_override("panel", bst)
			bdot.visible = false
			slot.add_child(bdot)
			var bl := Label.new()
			bl.text = "!"
			bl.set_anchors_preset(Control.PRESET_FULL_RECT)
			bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bl.add_theme_font_size_override("font_size", 19)
			bl.add_theme_color_override("font_color", Color(1, 1, 1))
			bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bdot.add_child(bl)
			_badge_nodes[tid] = bdot
		if tid == "shop":
			_shop_badge = Panel.new()
			_shop_badge.name = "ShopDailyMissionBadge"
			_shop_badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
			_shop_badge.offset_left = 30
			_shop_badge.offset_right = 76
			_shop_badge.offset_top = 22
			_shop_badge.offset_bottom = 68
			_shop_badge.pivot_offset = Vector2(23, 46)
			_shop_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var shop_style := StyleBoxFlat.new()
			shop_style.bg_color = Color(0.91, 0.10, 0.09)
			shop_style.border_color = Color(1.0, 0.84, 0.25)
			shop_style.set_border_width_all(4)
			shop_style.set_corner_radius_all(23)
			shop_style.shadow_color = Color(0.12, 0.05, 0.02, 0.65)
			shop_style.shadow_size = 4
			shop_style.shadow_offset = Vector2(0, 3)
			shop_style.anti_aliasing = true
			_shop_badge.add_theme_stylebox_override("panel", shop_style)
			_shop_badge.set_meta("arcade_card", true)
			_shop_badge.visible = false
			slot.add_child(_shop_badge)
			_shop_badge_label = _outlined_label("!", 25, Color.WHITE, Color(0.40, 0.03, 0.02), 3)
			_shop_badge_label.set_anchors_preset(Control.PRESET_FULL_RECT)
			_shop_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_shop_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_shop_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_shop_badge.add_child(_shop_badge_label)
			_badge_nodes["shop"] = _shop_badge
		_nav_slots[tid] = {"icon": ic, "label": lbl, "tile": tile}

func _build_resource_pill(parent: HBoxContainer, icon_alias: String, initial_txt: String, has_plus: bool, plus_cb: Callable) -> Label:
	var column := ShopStyle.ResourceColumn.new()
	column.custom_minimum_size = Vector2(210, 58)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(column)

	var pill := PanelContainer.new()
	pill.name = "Resource_" + icon_alias
	pill.set_meta("arcade_card", true)
	var st := _style(Color("#2B1D11"), Color("#C89B3C"), 30, 2, 10, 5, 2)
	st.shadow_color = Color(0, 0, 0, 0.45)
	pill.add_theme_stylebox_override("panel", st)
	column.pill = pill
	column.add_child(pill)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 5)
	pill.add_child(hb)
	var ic := _icon(icon_alias, Vector2(40, 40))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)

	var lbl := Label.new()
	lbl.text = initial_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", ShopStyle.font(false))
	lbl.add_theme_font_size_override("font_size", 27)
	lbl.add_theme_color_override("font_color", Color("#FFF0CC"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)

	if has_plus:
		var pbtn := ShopStyle.RoundControlButton.new("plus")
		pbtn.name = "Plus_" + icon_alias
		pbtn.custom_minimum_size = Vector2(36, 36)
		pbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pbtn.tooltip_text = "Life Refill" if icon_alias == "heart_life" else "Open Shop"
		pbtn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			if plus_cb.is_valid():
				plus_cb.call()
		)
		hb.add_child(pbtn)
	if icon_alias == "heart_life":
		_life_regen_label = ShopStyle.label("", 18, ShopStyle.GOLD, true)
		_life_regen_label.name = "LifeRegenCountdown"
		_life_regen_label.visible = false
		var timer_style := _style(Color("#1A120B"), Color("#C89B3C"), 10, 1, 6, 0, 0)
		_life_regen_label.add_theme_stylebox_override("normal", timer_style)
		column.timer = _life_regen_label
		column.add_child(_life_regen_label)
	return lbl

func _open_shop_life_refill() -> void:
	_close_weapon_detail()
	switch_tab("shop")
	await get_tree().process_frame
	if _active_tab != "shop":
		return
	var life := _page_container.find_child("Essential_life_refill", true, false) as Control
	if life != null:
		var tw := life.create_tween()
		tw.tween_property(life, "modulate", Color(1.45, 1.30, 1.05), 0.18)
		tw.tween_property(life, "modulate", Color.WHITE, 0.35)

func _fit_resource_label(lbl: Label) -> void:
	var fs := 27
	if lbl.text.length() >= 7:
		fs = 19
	elif lbl.text.length() == 6:
		fs = 22
	elif lbl.text.length() == 5:
		fs = 25
	lbl.add_theme_font_size_override("font_size", fs)

func _refresh_top_bar() -> void:
	if _dinar_label == null:
		return
	var sec_left := SaveManager.update_life_regen()
	_dinar_label.text = str(int(SaveManager.data.get("dinar", 0)))
	_aqeeq_label.text = str(int(SaveManager.data.get("aqeeq", 0)))
	_fit_resource_label(_dinar_label)
	_fit_resource_label(_aqeeq_label)
	var lives := int(SaveManager.data.get("lives", 3))
	_lives_label.text = "%d/%d" % [lives, SaveManager.MAX_LIVES]
	if is_instance_valid(_life_regen_label):
		_life_regen_label.visible = lives < SaveManager.MAX_LIVES and sec_left > 0
		if _life_regen_label.visible:
			_life_regen_label.text = "+1 life in %02d:%02d" % [int(sec_left / 60), int(sec_left % 60)]

func switch_tab(tab_id: String) -> void:
	# Compatibility for callers that still request the former upgrades page.
	if tab_id == "upgrades":
		tab_id = "weapons"
	if not TAB_ORDER.has(tab_id):
		return
	_close_weapon_detail()
	_close_card_modal()
	_active_tab = tab_id
	for tid: String in TAB_ORDER:
		var entry: Dictionary = _nav_slots.get(tid, {})
		var ic: TextureRect = entry.get("icon")
		var lbl: Label = entry.get("label")
		if ic != null and lbl != null:
			var active := tid == tab_id
			var tile: Control = entry.get("tile")
			if tile != null:
				tile.set("active", active)
			if active:
				ic.offset_top = 12
				ic.offset_bottom = 116
				ic.scale = Vector2(1.08, 1.08)
				if tid == "home":
					_ribat_base_scale = 1.08
				lbl.add_theme_color_override("font_color", Color("#FFE5A0"))
			else:
				ic.offset_top = 48
				ic.offset_bottom = 152
				ic.scale = Vector2(0.88, 0.88)
				if tid == "home":
					_ribat_base_scale = 0.88
				lbl.add_theme_color_override("font_color", Color("#D8C19A"))
			lbl.visible = true
	_rebuild_active_page()

func _polish_arcade_buttons(root: Node) -> void:
	for c in root.get_children():
		if c is Button:
			var b: Button = c
			if not b.flat and not b.has_meta("arcade_polished"):
				b.set_meta("arcade_polished", true)
				var fill := ArcadeStyle.SKY
				var lip := ArcadeStyle.SKY_LIP
				var existing = b.get_theme_stylebox("normal")
				if existing is StyleBoxFlat:
					fill = (existing as StyleBoxFlat).bg_color
					lip = fill.darkened(0.38)
				ArcadeStyle.apply_button(b, fill, lip, 22)
		elif c is PanelContainer or c is Panel:
			# Give weapon / upgrade / shop cards a chunkier beveled lip
			var p: Control = c
			var ps = p.get_theme_stylebox("panel")
			if ps is StyleBoxFlat and not p.has_meta("arcade_card"):
				var sb: StyleBoxFlat = ps
				if sb.border_width_bottom < sb.border_width_top + 4 and sb.bg_color.a > 0.4:
					p.set_meta("arcade_card", true)
					var dup: StyleBoxFlat = sb.duplicate()
					dup.border_color = ArcadeStyle.INK
					dup.border_width_left = maxi(dup.border_width_left, 4)
					dup.border_width_right = maxi(dup.border_width_right, 4)
					dup.border_width_top = maxi(dup.border_width_top, 4)
					dup.border_width_bottom = maxi(dup.border_width_bottom, 10)
					dup.shadow_color = Color(0.06, 0.08, 0.12, 0.45)
					dup.shadow_size = 8
					dup.shadow_offset = Vector2(0, 6)
					p.add_theme_stylebox_override("panel", dup)
		_polish_arcade_buttons(c)

func _rebuild_active_page() -> void:
	if _page_container == null:
		return
	var previous_scroll := 0
	if _active_tab == "weapons" and is_instance_valid(_weapons_scroll) and _weapons_scroll.is_inside_tree():
		previous_scroll = _weapons_scroll.scroll_vertical
	_weapons_scroll = null
	_active_pin_node = null
	_weapon_recharge_ui.clear()
	for c in _page_container.get_children():
		_page_container.remove_child(c)
		c.queue_free()
	match _active_tab:
		"home":
			_build_campaign_map_home()
		"weapons":
			_build_weapons_page()
		"wanted":
			_build_wanted_page()
		"shop":
			_build_shop_page()
	if _active_tab == "weapons" and previous_scroll > 0 and _weapons_scroll != null:
		_restore_weapons_scroll(_weapons_scroll, previous_scroll)
	if is_weapon_detail_open():
		if _active_tab == "weapons":
			_refresh_weapon_detail()
		else:
			_close_weapon_detail()
	_refresh_shop_badge()
	call_deferred("_polish_arcade_buttons", self)

# ==============================================================================
# TAB 3 (CENTER): HOME — SCROLLABLE WINDING DESERT CAMPAIGN MAP!
# ==============================================================================
func _build_campaign_map_home() -> void:
	SaveManager.sync_daily_replays()
	_map_replay_day = SaveManager.daily_replays_day
	var highest: int = clampi(int(SaveManager.data.get("highest_level", 1)), 1, 300)
	_selected_level = clampi(_selected_level, 1, highest)
	var max_shown: int = mini(300, maxi(highest + 8, 12))
	_map_node_count = max_shown

	var step_y: float = 278.0
	var top_pad: float = 340.0
	var bottom_pad: float = 420.0
	var map_h: float = top_pad + bottom_pad + float(max_shown - 1) * step_y

	_map_scroll = ScrollContainer.new()
	_map_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_scroll.offset_top = 0
	_map_scroll.offset_bottom = -148
	_map_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_map_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_map_scroll.follow_focus = false
	_map_scroll.scroll_deadzone = 12
	_map_scroll.gui_input.connect(_on_map_scroll_input)
	_page_container.add_child(_map_scroll)

	var canvas := Control.new()
	canvas.custom_minimum_size = Vector2(1080, map_h)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_scroll.add_child(canvas)

	# Seamless vertically tiled parchment desert map
	var tile_tex := AssetLoader.load_texture(["map_parchment_tile"], "ui")
	if tile_tex != null:
		var num_tiles: int = int(ceil(map_h / 1920.0)) + 1
		for ti in range(num_tiles):
			var bg := TextureRect.new()
			bg.texture = tile_tex
			bg.position = Vector2(0, ti * 1920.0)
			bg.z_index = -2000
			bg.size = Vector2(1080, 1920)
			bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			bg.stretch_mode = TextureRect.STRETCH_SCALE
			bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			canvas.add_child(bg)

	# Compute smooth sinusoidal S-curve coordinates (Level 1 at bottom, climbing upward!)
	var trail := CampaignTrailControl.new()
	trail.size = Vector2(1080, map_h)
	trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trail.completed_count = maxi(0, highest - 1)
	trail.z_index = -2001
	canvas.add_child(trail)

	var pts: Array[Vector2] = []
	for lv_i in range(1, max_shown + 1):
		var y_pos: float = map_h - bottom_pad - float(lv_i - 1) * step_y
		var x_pos: float = 540.0 + sin(float(lv_i - 1) * 0.95) * 265.0
		pts.append(Vector2(x_pos, y_pos))
	trail.node_points = pts
	trail.queue_redraw()

	# Place mini islands, outlined level numbers, and glossy pins along the trail
	var regular_islands := ["island_desert", "island_oasis", "island_canyon"]
	var selected_y: float = map_h * 0.5
	for lv_i in range(1, max_shown + 1):
		var pt: Vector2 = pts[lv_i - 1]
		var is_boss: bool = (lv_i % 10 == 0)
		var unlocked: bool = (lv_i <= highest)
		var completed: bool = (lv_i < highest)
		var is_selected: bool = (lv_i == _selected_level)
		if is_selected:
			selected_y = pt.y

		var isl_alias: String
		if not unlocked:
			isl_alias = "island_locked"
		elif is_boss:
			isl_alias = "island_boss"
		else:
			isl_alias = regular_islands[(lv_i - 1) % regular_islands.size()]

		var node_btn := Button.new()
		node_btn.flat = true
		node_btn.position = Vector2(pt.x - 140.0, pt.y - 165.0)
		node_btn.size = Vector2(280.0, 260.0)
		node_btn.disabled = false
		node_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		node_btn.focus_mode = Control.FOCUS_NONE
		var target_lv: int = lv_i
		var can_play: bool = unlocked
		node_btn.pressed.connect(func():
			if _map_dragged or not can_play:
				return
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			if not SaveManager.can_replay_level(target_lv):
				if _selected_level != target_lv:
					if _map_scroll != null and is_instance_valid(_map_scroll):
						_saved_map_scroll = _map_scroll.scroll_vertical
						_keep_map_scroll = true
					_selected_level = target_lv
					level_preview_changed.emit(_selected_level)
					_rebuild_active_page()
				notify_replay_limit(target_lv)
				return
			if _selected_level == target_lv:
				_launch_selected_level()
			else:
				if _map_scroll != null and is_instance_valid(_map_scroll):
					_saved_map_scroll = _map_scroll.scroll_vertical
					_keep_map_scroll = true
				_selected_level = target_lv
				level_preview_changed.emit(_selected_level)
				_rebuild_active_page()
		)
		node_btn.name = "LevelNode%d" % lv_i
		canvas.add_child(node_btn)
		# v0.15.4: preceding (lower-numbered) levels always draw in front of the higher-numbered
		# levels above them, so a lower island/pin is never hidden behind the next castle up.
		node_btn.z_as_relative = false
		node_btn.z_index = -1500 + clampi(max_shown - lv_i, 0, 400)

		# Illustrated miniature desert ribat island (larger on Boss citadels!)
		var isl_w: float = 310.0 if is_boss else 270.0
		var isl_h: float = 232.0 if is_boss else 202.0
		var isl := _icon(isl_alias, Vector2(isl_w, isl_h))
		isl.position = Vector2((280.0 - isl_w) * 0.5, 58.0 if is_boss else 66.0)
		isl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node_btn.add_child(isl)

		# Bold white outlined level number seated neatly on island base
		var num_lbl := _outlined_label(str(lv_i), 38, Color(1, 1, 1) if unlocked else Color(0.86, 0.88, 0.92), OUTLINE_DARK, 7)
		num_lbl.position = Vector2(0.0, 214.0)
		num_lbl.size = Vector2(280.0, 46.0)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node_btn.add_child(num_lbl)

		# Glossy teardrop map pin perched cleanly above the ribat towers (never covering the fortress!)
		var pin_alias: String
		if not unlocked:
			pin_alias = "pin_locked"
		elif is_boss:
			pin_alias = "pin_boss_done" if completed else "pin_boss_active"
		else:
			pin_alias = "pin_completed" if completed else "pin_current"

		var pin := _icon(pin_alias, Vector2(114, 136))
		var pin_y: float = -48.0 if is_selected else -36.0
		pin.position = Vector2(83.0, pin_y)
		pin.pivot_offset = Vector2(57.0, 124.0)
		pin.set_meta("base_y", pin_y)
		pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node_btn.add_child(pin)

		if is_selected:
			_active_pin_node = pin
			var ring := Panel.new()
			ring.position = Vector2(58.0, pin_y - 8.0)
			ring.size = Vector2(164.0, 164.0)
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rs := StyleBoxFlat.new()
			rs.bg_color = Color(1, 1, 1, 0)
			rs.border_color = Color(1.0, 0.86, 0.22, 0.98)
			rs.set_border_width_all(7)
			rs.set_corner_radius_all(82)
			ring.add_theme_stylebox_override("panel", rs)
			# Keep the selected highlight ring + active pin in the foreground above later islands
			# Ring + pin stay in front of their own island but share the node's level ordering,
			# so preceding levels still render over the selected highlight.
			ring.z_as_relative = true
			ring.z_index = 1
			pin.z_as_relative = true
			pin.z_index = 2
			node_btn.add_child(ring)
			node_btn.move_child(ring, pin.get_index())

		if not SaveManager.can_replay_level(lv_i):
			isl.modulate = Color(0.62, 0.62, 0.66, 1.0)
			pin.modulate = Color(0.62, 0.62, 0.66, 1.0)
			node_btn.tooltip_text = "Level %d already replayed today — resets at midnight" % lv_i
			var replay_lbl := _outlined_label("Replayed Today", 23, Color(1.0, 0.88, 0.65), OUTLINE_DARK, 6)
			replay_lbl.name = "ReplayedToday"
			replay_lbl.position = Vector2(20.0, 174.0)
			replay_lbl.size = Vector2(240.0, 34.0)
			replay_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			replay_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			replay_lbl.add_theme_stylebox_override("normal", _style(Color(0.12, 0.10, 0.08, 0.88), Color(0.75, 0.60, 0.32), 10, 2, 6, 2, 2))
			replay_lbl.position = Vector2(45.0, 145.0)
			replay_lbl.size = Vector2(190.0, 34.0)
			node_btn.add_child(replay_lbl)

		if completed:
			var star := _outlined_label("★", 28, Color(1.0, 0.90, 0.28), OUTLINE_DARK, 5)
			star.position = Vector2(168.0, 8.0)
			star.size = Vector2(48.0, 36.0)
			star.mouse_filter = Control.MOUSE_FILTER_IGNORE
			node_btn.add_child(star)

	# Opening Home centers the current frontier. Selecting a pin keeps the scroll position.
	if _keep_map_scroll:
		_keep_map_scroll = false
		call_deferred("_restore_map_scroll")
	else:
		call_deferred("_center_map_on_y", selected_y)

	# Compact crisp RIBAT RAID logo perched neatly below top pills
	var logo := _icon("ribat_raid_logo", Vector2(360, 168))
	logo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	logo.offset_left = -180
	logo.offset_right = 180
	logo.offset_top = 136
	logo.offset_bottom = 304
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_container.add_child(logo)

	# Compact Equipped Weapon Quick Chip floating above the Play button
	var eq_id: String = str(SaveManager.data.get("selected_weapon", "standard"))
	var eq_w := GameData.get_weapon(eq_id)
	var eq_chip := Button.new()
	eq_chip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	eq_chip.offset_left = -195
	eq_chip.offset_right = 195
	eq_chip.offset_top = -362
	eq_chip.offset_bottom = -302
	eq_chip.add_theme_stylebox_override("normal", _style(Color(0.99, 0.97, 0.91, 0.96), OUTLINE_DARK, 28, 3, 12, 6, 3))
	eq_chip.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		switch_tab("weapons")
	)
	_page_container.add_child(eq_chip)

	var eq_hb := HBoxContainer.new()
	eq_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	eq_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	eq_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eq_hb.add_theme_constant_override("separation", 8)
	eq_chip.add_child(eq_hb)
	eq_hb.add_child(_icon("weapon_" + eq_id, Vector2(40, 40)))
	var eq_txt := Label.new()
	eq_txt.text = "%s • LV %d" % [str(eq_w.get("name", "Standard")), SaveManager.get_weapon_level(eq_id)]
	eq_txt.add_theme_font_size_override("font_size", 22)
	eq_txt.add_theme_color_override("font_color", Color(0.14, 0.18, 0.26))
	eq_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eq_hb.add_child(eq_txt)

	# Big Chunky Glossy Lime-Green "Level X" Play Button (Base Demolish signature!)
	var is_sel_boss: bool = (_selected_level % 10 == 0)
	_play_btn = Button.new()
	_play_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_play_btn.offset_left = -250
	_play_btn.offset_right = 250
	_play_btn.offset_top = -290
	_play_btn.offset_bottom = -182
	var replaying := SaveManager.is_replay_level(_selected_level)
	if replaying:
		_play_btn.text = "Replay Level %d\n33%% Reward" % _selected_level
		_play_btn.add_theme_font_size_override("font_size", 36)
	else:
		_play_btn.text = ("BOSS • Level %d" % _selected_level) if is_sel_boss else ("Level %d" % _selected_level)
		_play_btn.add_theme_font_size_override("font_size", 46)
	_play_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	_play_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	_play_btn.add_theme_constant_override("outline_size", 8)
	_play_btn.add_theme_stylebox_override("normal", _glossy_btn_style(
		Color(0.92, 0.28, 0.18) if is_sel_boss else Color(0.24, 0.82, 0.16),
		Color(0.56, 0.12, 0.08) if is_sel_boss else Color(0.12, 0.50, 0.08),
		28, 5
	))
	_play_btn.add_theme_stylebox_override("hover", _glossy_btn_style(
		Color(0.98, 0.36, 0.24) if is_sel_boss else Color(0.32, 0.88, 0.22),
		Color(0.62, 0.16, 0.10) if is_sel_boss else Color(0.16, 0.58, 0.10),
		28, 5
	))
	if not SaveManager.can_replay_level(_selected_level):
		_play_btn.text = "Replayed Today\nResets at midnight"
		_play_btn.add_theme_font_size_override("font_size", 32)
		_play_btn.disabled = true
		_play_btn.add_theme_stylebox_override("disabled", _glossy_btn_style(Color(0.30, 0.29, 0.28), Color(0.16, 0.15, 0.14), 28, 5))
		_play_btn.add_theme_color_override("font_disabled_color", Color(0.88, 0.84, 0.76))
	_play_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -2.0, 0.04, 30)
		_launch_selected_level()
	)
	_page_container.add_child(_play_btn)

	if _selected_level != highest:
		var snap := Button.new()
		snap.text = "Current Level %d" % highest
		snap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		snap.offset_left = -150
		snap.offset_right = 150
		snap.offset_top = -400
		snap.offset_bottom = -348
		snap.add_theme_font_size_override("font_size", 22)
		snap.add_theme_color_override("font_color", Color(1, 1, 1))
		snap.add_theme_stylebox_override("normal", _style(Color(0.16, 0.42, 0.78, 0.96), OUTLINE_DARK, 22, 3, 10, 4, 2))
		snap.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			_selected_level = highest
			_keep_map_scroll = false
			level_preview_changed.emit(_selected_level)
			_rebuild_active_page()
		)
		_page_container.add_child(snap)

func _center_map_on_y(target_y: float) -> void:
	if _map_scroll != null and is_instance_valid(_map_scroll):
		var view_h: float = maxf(600.0, _map_scroll.size.y)
		_map_scroll.scroll_vertical = int(maxf(0.0, target_y - view_h * 0.52))

func _restore_map_scroll() -> void:
	if _map_scroll != null and is_instance_valid(_map_scroll):
		_map_scroll.scroll_vertical = _saved_map_scroll

func _on_map_scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_map_dragged = false
			_map_press_pos = event.position
		elif _map_press_pos.distance_to(event.position) > 18.0:
			_map_dragged = true
	elif event is InputEventScreenTouch:
		if event.pressed:
			_map_dragged = false
			_map_press_pos = event.position
		elif _map_press_pos.distance_to(event.position) > 18.0:
			_map_dragged = true
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if _map_press_pos.distance_to(event.position) > 18.0:
			_map_dragged = true
	elif event is InputEventScreenDrag:
		if _map_press_pos.distance_to(event.position) > 18.0:
			_map_dragged = true

func notify_no_lives() -> void:
	_show_toast("No lives left! Refill in Shop or wait for regen.")
	switch_tab("shop")

func notify_replay_limit(level_num: int) -> void:
	_show_toast("Level %d already replayed today — resets at midnight" % level_num)
	if _toast_label != null:
		_toast_label.offset_top = -470
		_toast_label.offset_bottom = -410
	_toast_timer = 3.0

func _launch_selected_level() -> void:
	if not SaveManager.can_replay_level(_selected_level):
		notify_replay_limit(_selected_level)
		return
	if int(SaveManager.data.get("lives", 3)) <= 0:
		_show_toast("No lives left! Refill in Shop or wait for regen.")
		switch_tab("shop")
		return
	play_requested.emit(_selected_level)

# Helper to frame sub-tabs neatly between floating top pills & bottom dock
func _make_subtab_vbox(title_text: String) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 22
	vb.offset_right = -22
	vb.offset_top = 160
	vb.offset_bottom = -176
	vb.add_theme_constant_override("separation", 14)
	_page_container.add_child(vb)

	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", _style(Color(0.14, 0.56, 0.92), OUTLINE_DARK, 22, 4, 16, 10, 4))
	vb.add_child(banner)
	var tl := _outlined_label(title_text, 30, Color(1, 1, 1), OUTLINE_DARK, 6)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_child(tl)
	return vb

# ==============================================================================
# SHARED PARCHMENT FRAME (WEAPONS & MOST WANTED CARDS)
# ==============================================================================
func _make_parchment_frame(title_text: String) -> VBoxContainer:
	var outer := PanelContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.offset_left = 18
	outer.offset_right = -18
	outer.offset_top = 158
	outer.offset_bottom = -194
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
# TAB 1: WEAPONS (WEAPON GRID, RECHARGE & UPGRADES)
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

func _make_quartermaster_page(page_name: String, title_text: String, subtitle: String) -> VBoxContainer:
	var backdrop := TextureRect.new()
	backdrop.name = page_name + "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.texture = load("res://assets/ui/shop/shop_bg.png")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_container.add_child(backdrop)

	var vb := ShopStyle.vbox(12)
	vb.name = page_name + "Page"
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 24
	vb.offset_right = -24
	vb.offset_top = 158
	vb.offset_bottom = -194
	_page_container.add_child(vb)

	var header := ShopStyle.Frame.new("header", Vector4(100, 10, 100, 10))
	header.name = page_name + "Header"
	header.custom_minimum_size.y = 104
	var hv := ShopStyle.vbox(0)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	var title: Label = ShopStyle.label("❖  " + title_text + "  ❖", 43, ShopStyle.GOLD, true, true)
	title.add_theme_color_override("font_outline_color", Color("#0C0804"))
	title.add_theme_constant_override("outline_size", 3)
	hv.add_child(title)
	hv.add_child(ShopStyle.label("❖  " + subtitle + "  ❖", 21, Color("#CDB17D"), true))
	header.set_body(hv)
	vb.add_child(header)
	return vb

func _decorate_quartermaster_modal(panel: PanelContainer, padding: int) -> void:
	var deco := ShopStyle.Frame.new("modal", Vector4.ZERO)
	deco.name = "QuartermasterModalFrame"
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parent := panel.get_parent()
	parent.add_child(deco)
	parent.move_child(deco, panel.get_index())
	deco.anchor_left = panel.anchor_left
	deco.anchor_top = panel.anchor_top
	deco.anchor_right = panel.anchor_right
	deco.anchor_bottom = panel.anchor_bottom
	deco.offset_left = panel.offset_left
	deco.offset_top = panel.offset_top
	deco.offset_right = panel.offset_right
	deco.offset_bottom = panel.offset_bottom
	var st := StyleBoxEmpty.new()
	st.content_margin_left = padding
	st.content_margin_right = padding
	st.content_margin_top = padding
	st.content_margin_bottom = padding
	panel.set_meta("arcade_card", true)
	panel.add_theme_stylebox_override("panel", st)
	var sync := func():
		deco.position = panel.position
		deco.size = panel.size
	panel.resized.connect(sync)

func _qm_art_panel(art: TextureRect) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_meta("arcade_card", true)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(Color("#21170E"), Color("#8E682E"), 10, 2, 3, 3))
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.clip_contents = true
	panel.clip_contents = true
	panel.add_child(art)
	return panel

func _build_weapons_page() -> void:
	var vb := _make_quartermaster_page("Weapons", "ARMORY", "ORDNANCE · UPGRADE · RECHARGE")
	_weapon_recharge_ui.clear()
	SaveManager.sync_weapon_recharges(GameData.weapons_by_id)
	var eq_id: String = str(SaveManager.data.get("selected_weapon", "standard"))
	_pending_weapon_id = eq_id

	var unlocked_weapons: Array = SaveManager.get_unlocked_weapons()
	var unseen_ids: Array = SaveManager.get_unseen_unlocked_weapons()
	_last_weapon_reveal_ids = unseen_ids.duplicate()
	_visible_weapon_card_count = unlocked_weapons.size()

	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 12)
	vb.add_child(hint_row)
	var hint_panel := ShopStyle.Frame.new("essential", Vector4(16, 8, 16, 8))
	hint_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_panel.custom_minimum_size.y = 58
	hint_row.add_child(hint_panel)
	var hint: Label = ShopStyle.label("Tap a weapon for details, recharge & upgrades", 22, ShopStyle.CREAM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_panel.set_body(hint)
	var tokens := int(SaveManager.data.get("upgrade_tokens", 0))
	var token_pill := ShopStyle.Frame.new("essential", Vector4(12, 4, 16, 4))
	token_pill.name = "UpgradeTokenBadge"
	token_pill.custom_minimum_size = Vector2(220, 58)
	var token_row := ShopStyle.hbox(8)
	token_row.add_child(ShopStyle.art(load("res://assets/ui/shop/essential_token.png"), Vector2(48, 48)))
	var token_label: Label = ShopStyle.label("Tokens: %d" % tokens, 23, ShopStyle.GOLD, true)
	token_label.clip_text = false
	token_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	token_row.add_child(token_label)
	token_pill.set_body(token_row)
	hint_row.add_child(token_pill)

	var scroll := ScrollContainer.new()
	scroll.name = "WeaponsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	vb.add_child(scroll)
	_weapons_scroll = scroll

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 14)
	scroll.add_child(margin)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 22)
	margin.add_child(list)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 18)
	list.add_child(grid)

	var reveal_idx := 0
	for w in unlocked_weapons:
		var wid: String = str(w["id"])
		var is_eq := (wid == eq_id)
		var wlv := SaveManager.get_weapon_level(wid)
		var card := ShopStyle.Frame.new("equipped" if is_eq else "pack", Vector4(16, 16, 16, 16))
		card.name = "WeaponCard_" + wid
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 400)
		card.pivot_offset = Vector2(230, 175)
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 10)
		card.set_body(cv)

		var rlbl: Label = ShopStyle.label(str(w.get("name", wid)).to_upper(), 26, ShopStyle.GOLD, true, true)
		rlbl.custom_minimum_size.y = 38
		cv.add_child(rlbl)

		var art_holder := Control.new()
		art_holder.custom_minimum_size = Vector2(0, 235)
		art_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(art_holder)
		var art_box := _wd_art(wid)
		var art_panel := _qm_art_panel(art_box)
		art_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		art_holder.add_child(art_panel)

		if is_eq:
			var eq_badge := _wd_badge("★ EQUIPPED", Color("#E8BE5C"), Color("#281806"), 19)
			eq_badge.position = Vector2(8, 8)
			art_holder.add_child(eq_badge)

		var badges := HBoxContainer.new()
		badges.add_theme_constant_override("separation", 10)
		cv.add_child(badges)
		var level_badge := _wd_badge("Lv %d" % wlv, Color("#3D2B17"), ShopStyle.GOLD, 23)
		level_badge.name = "LevelBadge"
		level_badge.custom_minimum_size = Vector2(112, 52)
		badges.add_child(level_badge)

		var status_pill := PanelContainer.new()
		status_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_pill.custom_minimum_size = Vector2(0, 52)
		status_pill.set_meta("arcade_card", true)
		badges.add_child(status_pill)
		var status := _wd_label("", 22, Color.WHITE, true)
		status_pill.add_child(status)

		if SaveManager.is_recharging_weapon(wid):
			_weapon_recharge_ui[wid] = {"status": status, "pill": status_pill}
			_refresh_weapon_recharge_card(wid)
		else:
			status.text = "Unlimited • Ready"
			status.add_theme_color_override("font_color", Color(0.80, 1.0, 0.70))
			status_pill.add_theme_stylebox_override("panel", _style(Color("#1D351C"), Color("#668A3D"), 10, 2, 6, 3))

		_wd_ignore_mouse(cv)
		var pick_btn := Button.new()
		pick_btn.name = "OpenWeapon_" + wid
		pick_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		pick_btn.flat = true
		pick_btn.focus_mode = Control.FOCUS_NONE
		pick_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		pick_btn.tooltip_text = "View %s" % str(w.get("name", wid))
		var target_wid := wid
		pick_btn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			_open_weapon_detail(target_wid)
		)
		card.add_overlay(pick_btn)

		if unseen_ids.has(wid):
			_animate_card_pop(card, float(reveal_idx) * 0.12)
			reveal_idx += 1

	if not unseen_ids.is_empty():
		SaveManager.mark_weapons_seen(unseen_ids)

	var locked: Array = []
	for w in GameData.weapons:
		if not SaveManager.is_weapon_unlocked(str(w["id"])):
			locked.append(w)
	if not locked.is_empty():
		var locked_panel := ShopStyle.Frame.new("panel", Vector4(16, 16, 16, 16))
		locked_panel.name = "LockedWeapons"
		list.add_child(locked_panel)
		var locked_box := ShopStyle.vbox(14)
		locked_panel.set_body(locked_box)
		locked_box.add_child(ShopStyle.label("—  ❖  UNLOCK WITH CAMPAIGN PROGRESS  ❖  —", 23, ShopStyle.GOLD, true, true))
		var locked_grid := GridContainer.new()
		locked_grid.columns = 2
		locked_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		locked_grid.add_theme_constant_override("h_separation", 12)
		locked_grid.add_theme_constant_override("v_separation", 12)
		locked_grid.mouse_filter = Control.MOUSE_FILTER_PASS
		locked_box.add_child(locked_grid)
		for w in locked:
			var wid := str(w["id"])
			var lp := ShopStyle.Frame.new("locked", Vector4(12, 10, 12, 10))
			lp.name = "LockedWeapon_" + wid
			lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			locked_grid.add_child(lp)
			var row := ShopStyle.hbox(12)
			lp.set_body(row)
			var ic := _wd_art(wid)
			ic.custom_minimum_size = Vector2(112, 64)
			ic.modulate = Color(0.62, 0.57, 0.50, 0.85)
			row.add_child(ic)
			var info := ShopStyle.vbox(2)
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_child(info)
			info.add_child(ShopStyle.label(str(w.get("name", wid)), 22, ShopStyle.CREAM))
			info.add_child(ShopStyle.label("Locked • Level %d" % int(w.get("unlock_level", 1)), 19, Color("#CDB17D")))

func _refresh_weapon_recharge_card(wid: String) -> void:
	if not _weapon_recharge_ui.has(wid):
		return
	var entry: Dictionary = _weapon_recharge_ui[wid]
	var status = entry.get("status")
	var pill = entry.get("pill")
	if not is_instance_valid(status) or not is_instance_valid(pill):
		return
	var w := GameData.get_weapon(wid)
	var charges := SaveManager.get_weapon_charges(wid)
	var max_c := int(w.get("max_charges", 1))
	var full := charges >= max_c
	if full:
		(status as Label).text = "Ready • %d/%d" % [charges, max_c]
		(status as Label).add_theme_color_override("font_color", Color(0.80, 1.0, 0.70))
	else:
		var timer := SaveManager.format_recharge_time(SaveManager.get_weapon_recharge_remaining_sec(wid))
		(status as Label).text = "%d/%d • %s" % [charges, max_c, timer]
		(status as Label).add_theme_color_override("font_color", Color(1.0, 0.90, 0.52))
	(pill as PanelContainer).add_theme_stylebox_override("panel", _style(
		Color("#1D351C") if full else Color("#35213D"),
		Color("#668A3D") if full else Color("#A77D32"),
		10, 2, 6, 3
	))

func _restore_weapons_scroll(scroll: ScrollContainer, value: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(scroll) and scroll == _weapons_scroll:
		scroll.scroll_vertical = value

# ==============================================================================
# WEAPON DETAIL OVERLAY: INFO + RECHARGE + UPGRADES + EQUIP
# ==============================================================================
func _wd_label(txt: String, font_sz: int, col: Color, centered: bool = false, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", ShopStyle.font(false))
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _wd_panel(bg: Color, border: Color, radius: int = 16, pad: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_meta("arcade_card", true)
	var st := _style(bg, border, mini(radius, 10), 2, pad, 12)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 3
	p.add_theme_stylebox_override("panel", st)
	p.draw.connect(func():
		if p.size.x > 20 and p.size.y > 20:
			p.draw_rect(Rect2(Vector2(5, 5), p.size - Vector2(10, 10)), Color(border.r, border.g, border.b, 0.28), false, 1.0)
			for corner in [Vector2(5, 5), Vector2(p.size.x - 5, 5), Vector2(5, p.size.y - 5), p.size - Vector2(5, 5)]:
				ShopStyle.diamond(p, corner, 3.5, border)
	)
	return p

func _wd_badge(txt: String, bg: Color, fg: Color, font_sz: int = 21) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_meta("arcade_card", true)
	p.add_theme_stylebox_override("panel", _style(bg, Color("#C89B3C") if bg.v < 0.65 else Color("#FFE5A0"), 8, 1, 12, 5))
	p.add_child(_wd_label(txt, font_sz, fg, true))
	return p

func _wd_ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in node.get_children():
		_wd_ignore_mouse(c)

func _wd_art(wid: String) -> TextureRect:
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var blended := "res://assets/ui/shop/weapon_art/" + wid + ".png"
	if ResourceLoader.exists(blended):
		art.texture = load(blended)
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		return art
	var tex := _load_ui_subpath("weapon_cards/" + wid + ".png")
	if tex == null:
		tex = AssetLoader.load_texture(["weapon_" + wid], "ui")
	if tex != null and _load_ui_subpath("weapon_cards/" + wid + ".png") == tex:
		# The illustrated cards include a remnant of their original title ribbon.
		var cropped := AtlasTexture.new()
		cropped.atlas = tex
		cropped.region = Rect2(0, 7, tex.get_width(), tex.get_height() - 7)
		cropped.filter_clip = true
		tex = cropped
	art.texture = tex
	return art

func _wd_button(node_name: String, txt: String, fill: Color, lip: Color, cb: Callable, icon_alias: String = "", height: int = 76, font_sz: int = 28) -> Button:
	var kind := "gold"
	if node_name == "WeaponDetailRecharge":
		kind = "purple"
	elif node_name == "WeaponDetailUpgrade":
		kind = "green"
	if txt == "MAX LEVEL" or txt == "✓ EQUIPPED":
		kind = "muted"
	var b: Button = ShopStyle.button(node_name, txt, kind, height, font_sz)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	if icon_alias != "":
		b.text = ""
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.offset_bottom = -5
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(center)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		center.add_child(row)
		var col := Color("#281806") if kind == "gold" else Color.WHITE
		var l: Label = ShopStyle.label(txt, font_sz, col, true)
		l.clip_text = false
		if kind != "gold":
			l.add_theme_color_override("font_outline_color", Color("#3D185C") if kind == "purple" else Color("#14551A"))
			l.add_theme_constant_override("outline_size", 4)
		else:
			l.add_theme_color_override("font_shadow_color", Color(1, 0.93, 0.65, 0.5))
		row.add_child(l)
		row.add_child(_icon(icon_alias, Vector2(38, 38)))
		_wd_ignore_mouse(center)
	return b

func _build_weapon_detail_modal() -> void:
	_weapon_detail_bg = ColorRect.new()
	_weapon_detail_bg.name = "WeaponDetailOverlay"
	_weapon_detail_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weapon_detail_bg.color = Color(0.03, 0.025, 0.02, 0.76)
	_weapon_detail_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_weapon_detail_bg.visible = false
	_root.add_child(_weapon_detail_bg)
	_weapon_detail_bg.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_weapon_backdrop_pressed = true
			elif _weapon_backdrop_pressed:
				_weapon_backdrop_pressed = false
				_close_weapon_detail()
			_weapon_detail_bg.accept_event()
	)

	_weapon_detail_frame = PanelContainer.new()
	_weapon_detail_frame.name = "WeaponDetailFrame"
	_weapon_detail_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weapon_detail_frame.offset_left = 48
	_weapon_detail_frame.offset_right = -48
	_weapon_detail_frame.offset_top = 160
	_weapon_detail_frame.offset_bottom = -42
	_weapon_detail_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_weapon_detail_frame.set_meta("arcade_card", true)
	var fs := _style(Color(0.20, 0.135, 0.085), Color(0.94, 0.73, 0.30), 28, 5, 26, 20, 14)
	fs.border_width_bottom = 9
	_weapon_detail_frame.add_theme_stylebox_override("panel", fs)
	_weapon_detail_bg.add_child(_weapon_detail_frame)
	_decorate_quartermaster_modal(_weapon_detail_frame, 26)

	var sheen := TextureRect.new()
	sheen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheen.stretch_mode = TextureRect.STRETCH_SCALE
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 1.0])
	gradient.colors = PackedColorArray([Color(1.0, 0.82, 0.52, 0.13), Color(1.0, 0.82, 0.52, 0.04), Color(0.0, 0.0, 0.0, 0.16)])
	var gt := GradientTexture2D.new()
	gt.gradient = gradient
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 16
	gt.height = 256
	sheen.texture = gt
	_weapon_detail_frame.add_child(sheen)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	_weapon_detail_frame.add_child(outer)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer.add_child(header)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(68, 68)
	header.add_child(balance)
	var title: Label = ShopStyle.label("❖  WEAPON DETAILS  ❖", 32, ShopStyle.GOLD, true, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := _wd_button("CloseWeaponDetail", "×", Color(0.65, 0.25, 0.14), Color(0.32, 0.10, 0.06), _close_weapon_detail, "", 68, 42)
	close.custom_minimum_size = Vector2(68, 68)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.tooltip_text = "Close"
	header.add_child(close)

	var sep := HSeparator.new()
	var sep_style := StyleBoxLine.new()
	sep_style.color = Color(0.65, 0.47, 0.22)
	sep_style.thickness = 2
	sep.add_theme_stylebox_override("separator", sep_style)
	outer.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.name = "WeaponDetailScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	_weapon_detail_scroll = scroll

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 4)
	pad.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(pad)
	_weapon_detail_vbox = VBoxContainer.new()
	_weapon_detail_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapon_detail_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_weapon_detail_vbox.add_theme_constant_override("separation", 14)
	pad.add_child(_weapon_detail_vbox)

func _open_weapon_detail(wid: String) -> void:
	if _active_tab != "weapons" or not GameData.weapons_by_id.has(wid) or not SaveManager.is_weapon_unlocked(wid):
		return
	_weapon_detail_id = wid
	_weapon_backdrop_pressed = false
	_weapon_detail_bg.visible = true
	_weapon_detail_bg.z_index = 10
	if _top_bar != null:
		_top_bar.z_index = 11
	if _top_bar_bg != null:
		_top_bar_bg.z_index = 11
	_toast_label.z_index = 12
	_weapon_detail_scroll.scroll_vertical = 0
	_refresh_weapon_detail()

func _close_weapon_detail() -> void:
	_weapon_detail_id = ""
	_weapon_backdrop_pressed = false
	if _weapon_detail_bg != null:
		_weapon_detail_bg.visible = false
		_weapon_detail_bg.z_index = 0
	if _top_bar != null:
		_top_bar.z_index = 0
	if _top_bar_bg != null:
		_top_bar_bg.z_index = 0
	if _toast_label != null:
		_toast_label.z_index = 0

func is_weapon_detail_open() -> bool:
	return _weapon_detail_bg != null and _weapon_detail_bg.visible

func _unhandled_key_input(event: InputEvent) -> void:
	if visible and _card_modal_bg != null and _card_modal_bg.visible and event.is_action_pressed("ui_cancel"):
		if not _tour_active:
			_close_card_modal()
		get_viewport().set_input_as_handled()
		return
	if visible and is_weapon_detail_open() and event.is_action_pressed("ui_cancel"):
		_close_weapon_detail()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible and _card_modal_bg != null and _card_modal_bg.visible:
		if not _tour_active:
			_close_card_modal()
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible and is_weapon_detail_open():
		_close_weapon_detail()

func _wd_special_text(w: Dictionary) -> String:
	match str(w.get("special", "balanced")):
		"high_radius":
			return "Wide concussive blast with %.2fx knockback" % float(w.get("impulse_multiplier", 1.0))
		"fire_dot":
			return "Burns targets for %d damage/sec over %.1f sec" % [int(w.get("dot_dps", 0)), float(w.get("dot_duration", 0))]
		"pierce":
			return "Pierces up to %d structural targets" % int(w.get("pierce_count", 2))
		"smoke_weaken":
			return "Weakens structures: +%d%% follow-up damage for %d sec" % [int(round((float(w.get("weaken_multiplier", 1.0)) - 1.0) * 100.0)), int(w.get("duration", 0))]
		"flash_impulse":
			return "Blinding shockwave with %.1fx knockback" % float(w.get("impulse_multiplier", 1.0))
		"cluster_split":
			return "Splits into %d bomblets across a wide area" % int(w.get("bomblet_count", 5))
		"emp_shock":
			return "Strips fortress armor and destabilizes metal plating"
		"thermite_melt":
			return "Melts armor for %d damage/sec over %.1f sec" % [int(w.get("dot_dps", 0)), float(w.get("dot_duration", 0))]
		"bunker_burrow":
			return "Burrows through outer armor, then detonates inside"
		_:
			return "Focused impact with %.2fx knockback" % float(w.get("impulse_multiplier", 1.0))

func _wd_affinity_row(caption: String, tags: Array, good: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := _wd_label(caption, 22, Color(0.91, 0.82, 0.65))
	l.custom_minimum_size = Vector2(190, 42)
	row.add_child(l)
	var values: Array = tags if not tags.is_empty() else ["NONE"]
	for tag in values:
		var badge := _wd_badge(
			str(tag),
			Color(0.12, 0.34, 0.20) if good else (Color(0.46, 0.17, 0.12) if not tags.is_empty() else Color(0.30, 0.25, 0.19)),
			Color(0.80, 1.0, 0.75) if good else Color(1.0, 0.84, 0.73),
			21
		)
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(badge)
	return row

func _wd_section(caption: String) -> VBoxContainer:
	var panel := _wd_panel(Color(0.15, 0.105, 0.07), Color(0.53, 0.38, 0.20), 18, 18)
	_weapon_detail_vbox.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	v.add_child(ShopStyle.label(caption, 25, ShopStyle.GOLD, false, true))
	return v

func _refresh_weapon_detail() -> void:
	if not is_weapon_detail_open() or _weapon_detail_id == "":
		return
	var wid := _weapon_detail_id
	var w := GameData.get_weapon(wid)
	for c in _weapon_detail_vbox.get_children():
		_weapon_detail_vbox.remove_child(c)
		c.queue_free()
	_detail_charge_label = null
	_detail_timer_label = null
	_detail_recharge_button = null
	_detail_recharge_progress = null

	var lvl := SaveManager.get_weapon_level(wid)
	var cream := Color(1.0, 0.94, 0.80)
	var muted := Color(0.87, 0.78, 0.63)

	# Hero artwork and identity
	var hero := ShopStyle.Frame.new("pack", Vector4(14, 14, 14, 14))
	hero.custom_minimum_size = Vector2(0, 280)
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_weapon_detail_vbox.add_child(hero)
	var art := _wd_art(wid)
	art.name = "WeaponDetailArt"
	hero.set_body(_qm_art_panel(art))

	var identity := HBoxContainer.new()
	identity.add_theme_constant_override("separation", 14)
	_weapon_detail_vbox.add_child(identity)
	var nm: Label = ShopStyle.label(str(w.get("name", wid)).to_upper(), 40, ShopStyle.GOLD, false, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_child(nm)
	var level_badge := _wd_badge("Lv %d" % lvl, Color(0.46, 0.31, 0.12), Color(1.0, 0.90, 0.57), 28)
	level_badge.name = "WeaponDetailLevel"
	level_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.add_child(level_badge)

	var desc := _wd_label(str(w.get("description", "")), 24, muted, false, true)
	_weapon_detail_vbox.add_child(desc)
	_weapon_detail_vbox.add_child(_wd_affinity_row("BEST AGAINST", w.get("best_against", []), true))
	_weapon_detail_vbox.add_child(_wd_affinity_row("WEAK AGAINST", w.get("weak_against", []), false))

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 12)
	_weapon_detail_vbox.add_child(stats)
	var cur_dmg := int(round(SaveManager.get_weapon_damage(wid)))
	var stat_values := [
		["DAMAGE", str(cur_dmg)],
		["BLAST RADIUS", "%.2f m" % float(w.get("radius", 1.5))],
		["VELOCITY", "%d m/s" % int(w.get("speed", 0))]
	]
	for st in stat_values:
		var sp := _wd_panel(Color(0.28, 0.19, 0.12), Color(0.53, 0.38, 0.20), 14, 8)
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats.add_child(sp)
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 2)
		sp.add_child(sv)
		sv.add_child(_wd_label(str(st[0]), 19, muted, true))
		sv.add_child(_wd_label(str(st[1]), 32, cream, true))

	var effect := _wd_label("Special effect: " + _wd_special_text(w), 23, Color(1.0, 0.87, 0.62), false, true)
	_weapon_detail_vbox.add_child(effect)

	# Recharge
	var recharge := _wd_section("RECHARGE")
	if SaveManager.is_recharging_weapon(wid):
		var charge_row := HBoxContainer.new()
		recharge.add_child(charge_row)
		_detail_charge_label = _wd_label("", 28, cream)
		_detail_charge_label.name = "WeaponDetailCharges"
		_detail_charge_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		charge_row.add_child(_detail_charge_label)
		_detail_timer_label = _wd_label("", 30, Color(1.0, 0.87, 0.45))
		_detail_timer_label.name = "WeaponDetailTimer"
		_detail_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		charge_row.add_child(_detail_timer_label)

		_detail_recharge_progress = ProgressBar.new()
		_detail_recharge_progress.custom_minimum_size = Vector2(0, 20)
		_detail_recharge_progress.show_percentage = false
		_detail_recharge_progress.min_value = 0
		_detail_recharge_progress.max_value = 1
		_detail_recharge_progress.step = 0.001
		_detail_recharge_progress.add_theme_stylebox_override("background", _style(Color(0.08, 0.06, 0.04), Color(0.35, 0.25, 0.14), 7, 1, 0, 0))
		_detail_recharge_progress.add_theme_stylebox_override("fill", _style(Color("#E8B94F"), Color("#F3D078"), 7, 0, 0, 0))
		recharge.add_child(_detail_recharge_progress)

		var lim := int(w.get("per_level_limit", -1))
		var rate := "Restores 1 charge every %d min" % int(int(w.get("recharge_seconds", 0)) / 60)
		if lim >= 0:
			rate += "  •  Limit: %d per level" % lim
		recharge.add_child(_wd_label(rate, 21, muted, false, true))
		var aq_cost := int(w.get("instant_aqeeq_cost", 0))
		_detail_recharge_button = _wd_button(
			"WeaponDetailRecharge",
			"Instant Recharge (%d Aqeeq)" % aq_cost,
			Color(0.48, 0.29, 0.76), Color(0.25, 0.12, 0.43),
			func(): _on_home_instant_recharge(wid),
			"gem_aqeeq", 76, 28
		)
		recharge.add_child(_detail_recharge_button)
		_update_weapon_detail_recharge()
	else:
		recharge.add_child(_wd_label("Unlimited • Always Ready", 29, Color(0.72, 0.96, 0.60), true))

	# Upgrade
	var upgrade := _wd_section("UPGRADE")
	var cost := SaveManager.get_upgrade_cost(wid)
	if lvl >= 10:
		upgrade.add_child(_wd_label("Lv 10  •  Maximum level reached  •  Damage %d" % cur_dmg, 25, cream, true, true))
		var max_btn := _wd_button("WeaponDetailUpgrade", "MAX LEVEL", Color(0.4, 0.4, 0.4), Color(0.2, 0.2, 0.2), func(): pass)
		max_btn.disabled = true
		upgrade.add_child(max_btn)
	else:
		var next_dmg := int(round(float(w.get("damage", 95)) * (1.0 + lvl * 0.20)))
		var preview := HBoxContainer.new()
		preview.add_theme_constant_override("separation", 12)
		upgrade.add_child(preview)
		var levels := _wd_label("Lv %d → Lv %d" % [lvl, lvl + 1], 27, cream)
		levels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview.add_child(levels)
		preview.add_child(_wd_label("Damage %d → %d" % [cur_dmg, next_dmg], 27, Color(0.73, 0.96, 0.58)))
		upgrade.add_child(_wd_label("Damage +%d  •  Blast radius and velocity unchanged" % (next_dmg - cur_dmg), 21, muted, false, true))

		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 12)
		upgrade.add_child(buttons)
		var up := _wd_button(
			"WeaponDetailUpgrade", "Upgrade (%d Dinar)" % cost,
			Color(0.22, 0.65, 0.20), Color(0.10, 0.35, 0.09),
			func(): _on_detail_upgrade(wid, false),
			"coin_dinar", 76, 28
		)
		buttons.add_child(up)
		var tokens := int(SaveManager.data.get("upgrade_tokens", 0))
		if tokens > 0:
			up.custom_minimum_size.x = 480
			var tok := _wd_button(
				"WeaponDetailToken", "Use Token (%d)" % tokens,
				Color(0.76, 0.51, 0.12), Color(0.40, 0.25, 0.05),
				func(): _on_detail_upgrade(wid, true), "", 76, 23
			)
			buttons.add_child(tok)

	var equipped := str(SaveManager.data.get("selected_weapon", "standard")) == wid
	var equip := _wd_button(
		"WeaponDetailEquip",
		"✓ EQUIPPED" if equipped else "EQUIP WEAPON",
		Color(0.20, 0.35, 0.40) if equipped else Color(0.12, 0.48, 0.78),
		Color(0.08, 0.17, 0.22),
		func():
			AudioManager.play_sfx("ui_click", -2.0, 0.05, 30)
			_pending_weapon_id = wid
			SaveManager.select_weapon(wid)
			weapon_selected.emit(wid)
			_show_toast("Equipped %s!" % str(w.get("name", wid))),
		"", 72, 27
	)
	equip.disabled = equipped
	_weapon_detail_vbox.add_child(equip)
	_wd_pass_scroll_input(_weapon_detail_vbox)

func _wd_pass_scroll_input(node: Node) -> void:
	for c in node.get_children():
		if c is Button:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		elif c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		_wd_pass_scroll_input(c)

func _update_weapon_detail_recharge() -> void:
	if not is_weapon_detail_open() or not SaveManager.is_recharging_weapon(_weapon_detail_id):
		return
	if not is_instance_valid(_detail_charge_label):
		return
	var wid := _weapon_detail_id
	var w := GameData.get_weapon(wid)
	var charges := SaveManager.get_weapon_charges(wid)
	var max_c := int(w.get("max_charges", 1))
	var remaining := SaveManager.get_weapon_recharge_remaining_sec(wid)
	var full := charges >= max_c
	_detail_charge_label.text = "Charges: %d / %d" % [charges, max_c]
	_detail_timer_label.text = "Fully charged" if full else "Next charge: %s" % SaveManager.format_recharge_time(remaining)
	_detail_recharge_progress.value = 1.0 if full else clampf(1.0 - float(remaining) / maxf(1.0, float(w.get("recharge_seconds", 1))), 0.0, 1.0)
	_detail_recharge_button.disabled = full
	_detail_recharge_button.modulate = Color(0.65, 0.65, 0.65, 0.8) if full else Color.WHITE

func _on_detail_upgrade(wid: String, use_token: bool) -> void:
	var cost := SaveManager.get_upgrade_cost(wid)
	var wname := str(GameData.get_weapon(wid).get("name", wid))
	if SaveManager.upgrade_weapon(wid, use_token):
		AudioManager.play_sfx("victory_fanfare", -5.0, 0.04, 80)
		refresh_all()
		if use_token:
			_show_toast("Token upgrade: %s Lv %d!" % [wname, SaveManager.get_weapon_level(wid)])
		else:
			_show_toast("%s upgraded to Lv %d! -%d Dinar" % [wname, SaveManager.get_weapon_level(wid), cost])
	else:
		refresh_all()
		if SaveManager.get_weapon_level(wid) >= 10:
			_show_toast("%s is already at maximum level." % wname)
		elif use_token:
			_show_toast("No upgrade tokens available.")
		else:
			_show_toast("Not enough Dinar! Need %d." % cost)

func _on_home_instant_recharge(wid: String) -> void:
	AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
	var result := SaveManager.instant_recharge_weapon(wid)
	_refresh_top_bar()
	_refresh_weapon_recharge_card(wid)
	_update_weapon_detail_recharge()
	var wname := str(GameData.get_weapon(wid).get("name", wid))
	if bool(result.get("ok", false)):
		_show_toast("%s recharged! -%d Aqeeq" % [wname, int(result.get("cost", 0))])
	elif str(result.get("reason", "")) == "insufficient_aqeeq":
		_show_toast("Not enough Aqeeq! Need %d." % int(result.get("cost", 0)))
	elif str(result.get("reason", "")) == "full":
		_show_toast("%s is already fully charged." % wname)
	else:
		_show_toast("This weapon cannot be recharged right now.")


# ==============================================================================
# TAB 4: WANTED (MOST WANTED DECK — DEFEATED CARDS + SINGLE NEXT LOCKED CARD!)
# ==============================================================================
func _build_wanted_page() -> void:
	var defeated: Array = SaveManager.data.get("defeated_bosses", [])
	var vb := _make_quartermaster_page("Wanted", "MOST WANTED", "BOUNTIES · BOSSES · HONORS")

	var next_boss: Dictionary = {}
	for boss in GameData.bosses:
		if not defeated.has(int(boss.get("level", 10))):
			next_boss = boss
			break
	var progress_panel := ShopStyle.Frame.new("essential", Vector4(18, 12, 18, 12))
	progress_panel.name = "WantedProgress"
	vb.add_child(progress_panel)
	var progress_row := ShopStyle.hbox(16)
	progress_panel.set_body(progress_row)
	progress_row.add_child(ShopStyle.art(load("res://assets/ui/shop/mission_defeat.png"), Vector2(72, 72)))
	var progress_info := ShopStyle.vbox(6)
	progress_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_info.alignment = BoxContainer.ALIGNMENT_CENTER
	progress_row.add_child(progress_info)
	var progress_top := ShopStyle.hbox(10)
	progress_info.add_child(progress_top)
	var defeated_label: Label = ShopStyle.label("%d / %d BOSSES DEFEATED" % [defeated.size(), GameData.bosses.size()], 24, ShopStyle.GOLD, false, true)
	defeated_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_top.add_child(defeated_label)
	progress_info.add_child(ShopStyle.progress(defeated.size(), GameData.bosses.size()))
	var bounty := ShopStyle.hbox(8)
	progress_info.add_child(bounty)
	if not next_boss.is_empty():
		var next_label: Label = ShopStyle.label("Next bounty • Level %d" % int(next_boss.get("level", 10)), 21, ShopStyle.CREAM)
		next_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bounty.add_child(next_label)
		bounty.add_child(ShopStyle.art(_shop_currency_icon("coin_dinar"), Vector2(28, 28)))
		var din: Label = ShopStyle.label(ShopStyle.number(int(next_boss.get("dinar", 0))), 22, ShopStyle.GOLD)
		din.clip_text = false
		bounty.add_child(din)
		bounty.add_child(ShopStyle.art(_shop_currency_icon("gem_aqeeq"), Vector2(28, 28)))
		var aq: Label = ShopStyle.label(ShopStyle.number(int(next_boss.get("aqeeq", 0))), 22, Color("#E8C5FA"))
		aq.clip_text = false
		bounty.add_child(aq)
	else:
		bounty.add_child(ShopStyle.label("Every fortress boss has been defeated.", 21, ShopStyle.CREAM))

	var scroll := ScrollContainer.new()
	scroll.name = "WantedScroll"
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var grid := GridContainer.new()
	grid.name = "WantedGrid"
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

func _make_boss_card_widget(b: Dictionary, captured: bool) -> ShopStyle.Frame:
	var blv := int(b.get("level", 10))
	var card := ShopStyle.Frame.new("pack" if captured else "locked", Vector4(16, 16, 16, 16))
	card.name = "WantedCard_%d" % blv
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 648)
	card.pivot_offset = Vector2(250, 340)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	card.set_body(cv)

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
	cap.set_meta("arcade_card", true)
	var cap_st := StyleBoxFlat.new()
	cap_st.bg_color = Color("#1D351C") if captured else Color("#2B1D11")
	cap_st.border_color = Color("#C89B3C") if captured else Color("#80602E")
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
	clbl.add_theme_font_override("font", ShopStyle.font(false))
	clbl.add_theme_font_size_override("font_size", 19)
	cap.add_child(clbl)

	var tap := Button.new()
	tap.name = ("OpenWantedCard_%d" if captured else "OpenLockedWantedCard_%d") % blv
	tap.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap.flat = true
	tap.mouse_filter = Control.MOUSE_FILTER_PASS
	var boss_copy := b.duplicate(true)
	tap.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_open_card_modal(boss_copy)
	)
	card.add_overlay(tap)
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
	tl_pip.text = "%s
%s" % [rank_str, glyph]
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
	tr_pip.text = "%s
%s" % [rank_str, glyph]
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

# ==============================================================================
# TAB 5: SHOP (QUARTERMASTER STORE + MISSIONS & BOUNTIES)
# ==============================================================================
func _shop_currency_icon(alias: String) -> Texture2D:
	return AssetLoader.load_texture([alias], "ui")

func _shop_purchase_button(it: Dictionary, height: int = 54, fs: int = 27) -> Button:
	var price_usd := str(it.get("price_usd", ""))
	var b: Button = ShopStyle.button("Buy_" + str(it.get("id", "item")), price_usd, "gold", height, fs)
	if price_usd == "":
		var cost := int(it.get("aqeeq_cost", 0))
		var alias := "gem_aqeeq"
		if not it.has("aqeeq_cost") and it.has("dinar_cost"):
			cost = int(it.get("dinar_cost", 0))
			alias = "coin_dinar"
		ShopStyle.add_button_currency(b, ShopStyle.number(cost), _shop_currency_icon(alias), fs)
		b.tooltip_text = "%d %s" % [cost, "Aqeeq" if alias == "gem_aqeeq" else "Dinar"]
	b.pressed.connect(func(): _handle_store_purchase(it))
	return b

func _shop_seconds_until_midnight() -> int:
	var now := Time.get_time_dict_from_system()
	return 86400 - (int(now["hour"]) * 3600 + int(now["minute"]) * 60 + int(now["second"]))

func _update_shop_countdown() -> void:
	if not is_instance_valid(_shop_countdown) or _shop_countdown.is_queued_for_deletion():
		return
	var remaining := _shop_seconds_until_midnight()
	_shop_countdown.text = "REFRESH IN: %02d:%02d:%02d" % [remaining / 3600, (remaining % 3600) / 60, remaining % 60]

func _build_shop_page() -> void:
	var backdrop := TextureRect.new()
	backdrop.name = "ShopBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.texture = load("res://assets/ui/shop/shop_bg.png")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_container.add_child(backdrop)

	var vb := ShopStyle.vbox(10)
	vb.name = "ShopPage"
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 24
	vb.offset_right = -24
	vb.offset_top = 158
	vb.offset_bottom = -194
	_page_container.add_child(vb)

	var header := ShopStyle.Frame.new("header", Vector4(100, 10, 100, 10))
	header.name = "ShopHeader"
	header.custom_minimum_size.y = 104
	var hv := ShopStyle.vbox(0)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	var title: Label = ShopStyle.label("QUARTERMASTER SHOP", 43, ShopStyle.GOLD, true, true)
	title.add_theme_color_override("font_outline_color", Color("#0C0804"))
	title.add_theme_constant_override("outline_size", 3)
	hv.add_child(title)
	hv.add_child(ShopStyle.label("❖  GEAR · GLORY · SURVIVE  ❖", 21, Color("#CDB17D"), true))
	header.set_body(hv)
	vb.add_child(header)

	var scroll := ScrollContainer.new()
	scroll.name = "ShopScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	vb.add_child(scroll)

	var list := ShopStyle.vbox(12)
	list.name = "ShopList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	var primary := ShopStyle.vbox(12)
	primary.name = "ShopPrimary"
	primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(primary)
	var fit_primary := func():
		primary.custom_minimum_size.y = maxf(0.0, scroll.size.y - 2.0)
	scroll.resized.connect(fit_primary)
	fit_primary.call()

	var items: Array = GameData.economy.get("store_items", [])
	var packs: Array = []
	var essentials: Array = []
	var extras: Array = []
	for it in items:
		var itype := str(it.get("type", ""))
		if itype == "aqeeq":
			packs.append(it)
		elif itype == "lives" or itype == "token":
			essentials.append(it)
		else:
			extras.append(it)

	var pack_titles := {"aqeeq_small": "SMALL AQEEQ POUCH", "aqeeq_medium": "MEDIUM CHEST", "aqeeq_large": "ROYAL VAULT"}
	var pack_textures := {
		"aqeeq_small": load("res://assets/ui/shop/pack_pouch.png"),
		"aqeeq_medium": load("res://assets/ui/shop/pack_chest.png"),
		"aqeeq_large": load("res://assets/ui/shop/pack_vault.png")
	}
	for start in range(0, packs.size(), 3):
		var pack_margin := MarginContainer.new()
		pack_margin.add_theme_constant_override("margin_top", 22)
		pack_margin.add_theme_constant_override("margin_left", 2)
		pack_margin.add_theme_constant_override("margin_right", 2)
		pack_margin.mouse_filter = Control.MOUSE_FILTER_PASS
		primary.add_child(pack_margin)
		var pack_row := ShopStyle.hbox(14)
		pack_margin.add_child(pack_row)
		for i in range(start, mini(start + 3, packs.size())):
			var it: Dictionary = packs[i]
			var id := str(it.get("id", ""))
			var card := ShopStyle.Frame.new("pack", Vector4(16, 28, 16, 14))
			card.name = "Pack_" + id
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pack_row.add_child(card)
			var cv := ShopStyle.vbox(2)
			cv.add_child(ShopStyle.label(str(pack_titles.get(id, str(it.get("name", "Aqeeq")).to_upper())), 23, ShopStyle.GOLD, true, true))
			var texture: Texture2D = pack_textures.get(id, _shop_currency_icon("gem_aqeeq"))
			var picture: TextureRect = ShopStyle.art(texture, Vector2(0, 190))
			picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cv.add_child(picture)
			var amount_center := CenterContainer.new()
			amount_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var amount_row := ShopStyle.hbox(9)
			amount_center.add_child(amount_row)
			amount_row.add_child(ShopStyle.art(_shop_currency_icon("gem_aqeeq"), Vector2(38, 38)))
			var amount: Label = ShopStyle.label("+" + ShopStyle.number(int(it.get("amount", 0))), 38, Color("#FFF0CC"), true)
			amount.clip_text = false
			amount_row.add_child(amount)
			cv.add_child(amount_center)
			var gap := Control.new()
			gap.custom_minimum_size.y = 4
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cv.add_child(gap)
			cv.add_child(_shop_purchase_button(it, 56, 29))
			card.set_body(cv)
			card.add_crest(ShopStyle.Crest.new(i + 1))

	var essential_panel := ShopStyle.Frame.new("panel", Vector4(14, 10, 14, 14))
	essential_panel.name = "ShopEssentials"
	primary.add_child(essential_panel)
	var ev := ShopStyle.vbox(8)
	essential_panel.set_body(ev)
	ev.add_child(ShopStyle.label("—  ❖  ESSENTIALS  ❖  —", 25, ShopStyle.GOLD, true, true))
	var erow := ShopStyle.hbox(12)
	ev.add_child(erow)
	for it in essentials:
		var is_life := str(it.get("type", "")) == "lives"
		var card := ShopStyle.Frame.new("essential", Vector4(12, 10, 14, 10))
		card.name = "Essential_" + str(it.get("id", ""))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		erow.add_child(card)
		var row := ShopStyle.hbox(10)
		card.set_body(row)
		var tex: Texture2D
		if is_life:
			tex = load("res://assets/ui/shop/essential_heart.png")
		else:
			tex = load("res://assets/ui/shop/essential_token.png")
		row.add_child(ShopStyle.art(tex, Vector2(132, 132)))
		var info := ShopStyle.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(info)
		info.add_child(ShopStyle.label("LIFE REFILL" if is_life else "WEAPON UPGRADE TOKEN", 22, ShopStyle.GOLD, false, true))
		info.add_child(ShopStyle.label("Refill all lives instantly" if is_life else "Upgrade your weapons", 21, ShopStyle.CREAM))
		var spacer := Control.new()
		spacer.custom_minimum_size.y = 5
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(spacer)
		info.add_child(_shop_purchase_button(it, 50, 26))

	var daily_panel := ShopStyle.Frame.new("panel", Vector4(14, 12, 14, 14))
	daily_panel.name = "ShopDailyMissions"
	daily_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	primary.add_child(daily_panel)
	var dv := ShopStyle.vbox(7)
	daily_panel.set_body(dv)

	var dh := ShopStyle.hbox(12)
	dh.custom_minimum_size.y = 76
	dv.add_child(dh)
	var fortress: TextureRect = ShopStyle.art(load("res://assets/ui/shop/daily_fortress.png"), Vector2(76, 76))
	fortress.name = "DailyFortress"
	dh.add_child(fortress)
	dh.add_child(ShopStyle.Sun.new())
	var daily_title: Label = ShopStyle.label("DAILY MISSIONS", 29, ShopStyle.GOLD, false, true)
	daily_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(daily_title)
	_shop_countdown = ShopStyle.label("", 22, ShopStyle.CREAM)
	_shop_countdown.name = "DailyRefreshCountdown"
	_shop_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shop_countdown.custom_minimum_size.x = 292
	dh.add_child(_shop_countdown)
	_update_shop_countdown()

	var missions: Array = GameData.economy.get("missions", [])
	SaveManager.sync_daily_missions()
	var mission_day := str(SaveManager.data["daily_missions"]["date"])
	var claimed: Array = SaveManager.data["daily_missions"]["claimed"]
	_add_daily_missions_bonus(dv, mission_day)
	for m in missions:
		var mid := str(m.get("id", ""))
		var target := int(m.get("target", 1))
		var metric := str(m.get("metric", "levels_cleared"))
		var cur := SaveManager.get_daily_mission_progress(metric)
		var is_claimed := claimed.has(mid)
		var can_claim := cur >= target and not is_claimed

		var mcard := ShopStyle.Frame.new("claimable" if can_claim else "mission", Vector4(12, 6, 12, 6))
		mcard.name = "Mission_" + mid
		mcard.size_flags_vertical = Control.SIZE_EXPAND_FILL
		dv.add_child(mcard)
		var mrow := ShopStyle.hbox(14)
		mcard.set_body(mrow)
		var emblem: Texture2D
		if metric == "fighters_eliminated" or metric == "bosses_defeated":
			emblem = load("res://assets/ui/shop/mission_defeat.png")
		elif metric == "levels_cleared" or metric == "wins" or metric == "upgrades_bought":
			emblem = load("res://assets/ui/shop/mission_win.png")
		else:
			emblem = load("res://assets/ui/shop/mission_coin.png")
		mrow.add_child(ShopStyle.art(emblem, Vector2(70, 70)))

		var mv := ShopStyle.vbox(0)
		mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mv.alignment = BoxContainer.ALIGNMENT_CENTER
		mrow.add_child(mv)
		var top := ShopStyle.hbox(6)
		mv.add_child(top)
		var mt: Label = ShopStyle.label(str(m.get("title", "Mission")), 25, Color("#FFF0CC"))
		mt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(mt)
		top.add_child(ShopStyle.art(_shop_currency_icon("coin_dinar"), Vector2(27, 27)))
		var reward: Label = ShopStyle.label("+" + ShopStyle.number(int(m.get("reward_dinar", 0))), 23, ShopStyle.GOLD)
		reward.clip_text = false
		top.add_child(reward)
		mv.add_child(ShopStyle.label(str(m.get("desc", "")), 20, ShopStyle.MUTED))
		var pr := ShopStyle.hbox(10)
		mv.add_child(pr)
		pr.add_child(ShopStyle.progress(cur, target))
		var count: Label = ShopStyle.label("%d/%d" % [mini(cur, target), target], 19, ShopStyle.CREAM)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.custom_minimum_size.x = 62
		pr.add_child(count)

		var state := "claimed" if is_claimed else ("green" if can_claim else "muted")
		var cbtn: Button = ShopStyle.button("ClaimMission_" + mid, "CLAIMED" if is_claimed else ("✓ CLAIM" if can_claim else "CLAIM"), state, 52, 23)
		cbtn.custom_minimum_size.x = 166
		cbtn.disabled = not can_claim
		if can_claim:
			cbtn.pressed.connect(func():
				var scroll_pos := scroll.scroll_vertical
				if not SaveManager.claim_daily_mission(mid, mission_day):
					_rebuild_active_page()
					_show_toast("This mission reward is not available.")
					return
				_restore_shop_scroll.call_deferred(scroll_pos)
				AudioManager.play_sfx("coin_pickup", -2.5, 0.06, 60)
				AudioManager.play_sfx("victory_fanfare", -4.0, 0.04, 80)
				_show_toast("Claimed " + str(m.get("title", "Mission")) + "!")
			)
		mrow.add_child(cbtn)


	# Preserve the remaining store inventory below the featured daily content.
	if not extras.is_empty():
		var extra_panel := ShopStyle.Frame.new("panel", Vector4(14, 12, 14, 14))
		extra_panel.name = "ShopMoreSupplies"
		list.add_child(extra_panel)
		var xv := ShopStyle.vbox(8)
		extra_panel.set_body(xv)
		xv.add_child(ShopStyle.label("—  ❖  MORE SUPPLIES  ❖  —", 25, ShopStyle.GOLD, true, true))
		for it in extras:
			var card := ShopStyle.Frame.new("essential", Vector4(14, 10, 14, 10))
			xv.add_child(card)
			var row := ShopStyle.hbox(14)
			card.set_body(row)
			var alias := "coin_dinar" if str(it.get("type", "")) == "dinar" else "rank_shield"
			row.add_child(ShopStyle.art(_shop_currency_icon(alias), Vector2(60, 60)))
			var nm: Label = ShopStyle.label(str(it.get("name", "Item")), 25, ShopStyle.CREAM)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(nm)
			var buy := _shop_purchase_button(it, 54, 26)
			buy.custom_minimum_size.x = 180
			row.add_child(buy)

func _add_daily_missions_bonus(list: VBoxContainer, mission_day: String) -> void:
	var summary := SaveManager.get_daily_missions_summary()
	var completed := int(summary["completed"])
	var claimed_count := int(summary["claimed"])
	var total := int(summary["total"])
	var bonus_claimed := bool(summary["bonus_claimed"])
	var can_claim := bool(summary["can_claim_bonus"])
	var reward := int(GameData.economy.get("daily_missions_bonus_aqeeq", 15))

	var card := ShopStyle.Frame.new("bonus", Vector4(16, 10, 12, 10))
	card.name = "DailyMissionsBonus"
	list.add_child(card)
	var row := ShopStyle.hbox(14)
	card.set_body(row)
	row.add_child(ShopStyle.art(_shop_currency_icon("gem_aqeeq"), Vector2(66, 66)))

	var titles := ShopStyle.vbox(2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(titles)
	titles.add_child(ShopStyle.label("Complete All %d Dailies  →  +%d Aqeeq" % [total, reward], 25, Color("#FFE3A3")))
	var progress_label: Label = ShopStyle.label("", 20, Color("#E8D5EF"))
	progress_label.name = "DailyMissionsProgress"
	if bonus_claimed:
		progress_label.text = "Bonus claimed. New daily missions start at midnight."
	elif can_claim:
		progress_label.text = "All mission rewards claimed. Collect your bonus!"
	else:
		progress_label.text = "%d/%d complete · %d/%d rewards claimed" % [completed, total, claimed_count, total]
	titles.add_child(progress_label)
	var bar: ProgressBar = ShopStyle.progress(claimed_count, total, true)
	bar.custom_minimum_size.y = 10
	titles.add_child(bar)

	var btn: Button = ShopStyle.button("ClaimDailyMissionsBonus", "CLAIMED" if bonus_claimed else ("✓ CLAIM" if can_claim else "CLAIM"), "claimed" if bonus_claimed else ("green" if can_claim else "muted"), 54, 23)
	btn.custom_minimum_size.x = 166
	btn.disabled = not can_claim
	btn.pressed.connect(func():
		var parent_scroll := list.get_parent() as ScrollContainer
		var ancestor: Node = list.get_parent()
		while ancestor != null and parent_scroll == null:
			parent_scroll = ancestor as ScrollContainer
			ancestor = ancestor.get_parent()
		var scroll_pos := parent_scroll.scroll_vertical if parent_scroll != null else 0
		if SaveManager.claim_daily_missions_bonus(mission_day):
			_restore_shop_scroll.call_deferred(scroll_pos)
			AudioManager.play_sfx("coin_pickup", -2.5, 0.06, 60)
			_show_toast("Daily missions bonus! +%d Aqeeq" % reward)
		else:
			_rebuild_active_page()
			_show_toast("Daily missions bonus is not available.")
	)
	row.add_child(btn)

func _restore_shop_scroll(scroll_pos: int) -> void:
	if _active_tab != "shop" or _page_container == null:
		return
	await get_tree().process_frame
	if _active_tab != "shop":
		return
	for c in _page_container.get_children():
		if c.is_queued_for_deletion():
			continue
		var scrolls := c.find_children("*", "ScrollContainer", true, false)
		if not scrolls.is_empty():
			(scrolls[0] as ScrollContainer).scroll_vertical = scroll_pos
			return

func _handle_store_purchase(it: Dictionary) -> void:
	var itype := str(it.get("type", ""))
	var amt := int(it.get("amount", 1))
	var aq_cost := int(it.get("aqeeq_cost", 0))
	if itype == "aqeeq":
		SaveManager.add_currency(0, amt)
		AudioManager.play_sfx("victory_fanfare", -4.0, 0.04, 80)
		_show_toast("Added +%d Aqeeq Gems!" % amt)
		return
	var cur_aq := int(SaveManager.data.get("aqeeq", 0))
	if cur_aq < aq_cost:
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_show_toast("Not enough Aqeeq! Need %d." % aq_cost)
		return
	SaveManager.data["aqeeq"] = cur_aq - aq_cost
	if itype == "lives":
		SaveManager.refill_lives()
		_show_toast("Lives refilled to 3/3!")
	elif itype == "token":
		SaveManager.data["upgrade_tokens"] = int(SaveManager.data.get("upgrade_tokens", 0)) + amt
		SaveManager.save_game()
		_show_toast("+%d Weapon Upgrade Token!" % amt)
	elif itype == "dinar":
		SaveManager.add_currency(amt, 0)
		_show_toast("+%d Dinar Coins!" % amt)
	elif itype == "cosmetic":
		var cos_arr: Array = SaveManager.data.get("cosmetics", [])
		var cid := str(it.get("id", "cosmetic"))
		if not cos_arr.has(cid):
			cos_arr.append(cid)
			SaveManager.data["cosmetics"] = cos_arr
		SaveManager.save_game()
		_show_toast("Unlocked " + str(it.get("name", "Cosmetic")) + "!")
	AudioManager.play_sfx("victory_fanfare", -4.0, 0.04, 80)

# ==============================================================================
# SETTINGS MODAL (STRICTLY AUDIO MUTE & RESET SAVE)
# ==============================================================================
func _build_settings_modal() -> void:
	_settings_bg = ColorRect.new()
	_settings_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_bg.color = Color(0.06, 0.08, 0.12, 0.72)
	_settings_bg.visible = false
	add_child(_settings_bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -310
	panel.offset_right = 310
	panel.offset_top = -220
	panel.offset_bottom = 220
	panel.add_theme_stylebox_override("panel", _style(Color(1.0, 0.97, 0.90), OUTLINE_DARK, 28, 5, 24, 22, 6))
	_settings_bg.add_child(panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	panel.add_child(vb)

	var title := _outlined_label("SETTINGS", 36, Color(1.0, 0.88, 0.34), OUTLINE_DARK, 6)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	_sound_btn = Button.new()
	_sound_btn.custom_minimum_size = Vector2(0, 74)
	_sound_btn.add_theme_font_size_override("font_size", 26)
	_sound_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	_sound_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	_sound_btn.add_theme_constant_override("outline_size", 5)
	_sound_btn.pressed.connect(func():
		AudioManager.set_muted(not AudioManager.is_muted())
		_refresh_sound_btn()
		if not AudioManager.is_muted():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
	)
	vb.add_child(_sound_btn)

	var reset_btn := Button.new()
	reset_btn.custom_minimum_size = Vector2(0, 70)
	reset_btn.text = "RESET SAVE PROGRESS"
	reset_btn.add_theme_font_size_override("font_size", 24)
	reset_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	reset_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	reset_btn.add_theme_constant_override("outline_size", 5)
	reset_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.86, 0.24, 0.20), Color(0.54, 0.10, 0.08), 18, 4))
	reset_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		SaveManager.data = SaveManager._default_save()
		SaveManager.save_game()
		_selected_level = 1
		level_preview_changed.emit(1)
		_settings_bg.visible = false
		_show_toast("Progress reset to Level 1.")
	)
	vb.add_child(reset_btn)

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(0, 70)
	close_btn.text = "CLOSE"
	close_btn.add_theme_font_size_override("font_size", 26)
	close_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	close_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	close_btn.add_theme_constant_override("outline_size", 5)
	close_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.16, 0.62, 0.96), Color(0.08, 0.36, 0.68), 18, 4))
	close_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_settings_bg.visible = false
	)
	vb.add_child(close_btn)

func _open_settings() -> void:
	_refresh_sound_btn()
	_settings_bg.visible = true

func _refresh_sound_btn() -> void:
	if _sound_btn == null:
		return
	var muted := AudioManager.is_muted()
	_sound_btn.text = "🔇 SOUND: OFF" if muted else "🔊 SOUND: ON"
	_sound_btn.add_theme_stylebox_override("normal", _glossy_btn_style(
		Color(0.76, 0.28, 0.24) if muted else Color(0.24, 0.80, 0.16),
		Color(0.46, 0.12, 0.10) if muted else Color(0.12, 0.48, 0.08),
		18, 4
	))


func _animate_ribat_dock(delta: float) -> void:
	if _ribat_icon == null or not is_instance_valid(_ribat_icon):
		return
	_ribat_time += delta
	var active := _active_tab == "home"
	var speed := 4.6 if active else 2.4
	var bob := sin(_ribat_time * speed) * (5.0 if active else 2.0)
	var pulse := 1.0 + sin(_ribat_time * speed) * (0.045 if active else 0.018)
	_ribat_icon.scale = Vector2(_ribat_base_scale * pulse, _ribat_base_scale * pulse)
	_ribat_icon.rotation_degrees = sin(_ribat_time * (3.2 if active else 1.6)) * (3.2 if active else 1.2)
	# Keep the bob inside the dock slot by offsetting from the layout top.
	var base_top := 12.0 if active else 48.0
	_ribat_icon.offset_top = base_top + bob
	_ribat_icon.offset_bottom = base_top + 104.0 + bob
	var glint := 0.5 + 0.5 * sin(_ribat_time * (5.5 if active else 2.6))
	_ribat_icon.modulate = Color(1.0, 0.96 + glint * 0.04, 0.88 + glint * 0.10)
	if _ribat_flag != null and is_instance_valid(_ribat_flag):
		_ribat_flag.set("wave_time", _ribat_time * (7.0 if active else 3.4))
		_ribat_flag.queue_redraw()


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
	_animate_shop_badge(delta)

func _refresh_shop_badge() -> void:
	if _shop_badge == null or not is_instance_valid(_shop_badge):
		return
	var summary := SaveManager.get_daily_missions_summary()
	var daily: Dictionary = SaveManager.data["daily_missions"]
	var claimed: Array = daily.get("claimed", [])
	var progress: Dictionary = daily.get("progress", {})
	var count := 0
	for m in GameData.economy.get("missions", []):
		if not claimed.has(str(m.get("id", ""))) and int(progress.get(str(m.get("metric", "levels_cleared")), 0)) >= int(m.get("target", 1)):
			count += 1
	if bool(summary.get("can_claim_bonus", false)):
		count += 1
	if count > 0 and _shop_badge_count == 0:
		_shop_badge_time = 0.0
	_shop_badge_count = count
	_shop_badge.visible = count > 0
	_shop_badge_label.text = str(count)
	if count == 0:
		_shop_badge_time = 0.0
		_shop_badge.scale = Vector2.ONE
	_position_shop_badge(0.0 if count == 0 else _shop_badge_hop())

func _shop_badge_hop() -> float:
	var phase := fmod(_shop_badge_time, 1.6)
	if phase < 0.55:
		return sin(PI * phase / 0.55) * 18.0
	return 0.0

func _position_shop_badge(hop: float) -> void:
	var active := _active_tab == "shop"
	var left := 68.0 if active else 42.0
	var top := 22.0 if active else 35.0
	_shop_badge.offset_left = left
	_shop_badge.offset_right = left + 46.0
	_shop_badge.offset_top = top - hop
	_shop_badge.offset_bottom = top + 46.0 - hop

func _animate_shop_badge(delta: float) -> void:
	if _shop_badge == null or not is_instance_valid(_shop_badge):
		return
	_shop_badge_poll += delta
	if _shop_badge_poll >= 0.25:
		_shop_badge_poll = 0.0
		_refresh_shop_badge()
	if not _shop_badge.visible:
		_shop_badge.scale = Vector2.ONE
		return
	_shop_badge_time = fmod(_shop_badge_time + delta, 1.6)
	_position_shop_badge(_shop_badge_hop())
	var phase := _shop_badge_time
	if phase < 0.55:
		var stretch := sin(PI * phase / 0.55)
		_shop_badge.scale = Vector2(1.0 - 0.06 * stretch, 1.0 + 0.12 * stretch)
	elif phase < 0.78:
		var squash := sin(PI * (phase - 0.55) / 0.23)
		_shop_badge.scale = Vector2(1.0 + 0.14 * squash, 1.0 - 0.12 * squash)
	else:
		_shop_badge.scale = Vector2.ONE

func _build_card_modal() -> void:
	_card_modal_bg = ColorRect.new()
	_card_modal_bg.name = "WantedDetailOverlay"
	_card_modal_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card_modal_bg.color = Color(0.03, 0.025, 0.02, 0.76)
	_card_modal_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_modal_bg.visible = false
	_root.add_child(_card_modal_bg)
	_card_modal_bg.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_card_backdrop_pressed = true
			elif _card_backdrop_pressed:
				_card_backdrop_pressed = false
				if not _tour_active:
					_close_card_modal()
			_card_modal_bg.accept_event()
	)

	var frame := PanelContainer.new()
	frame.name = "WantedDetailFrame"
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 48
	frame.offset_right = -48
	frame.offset_top = 160
	frame.offset_bottom = -42
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_modal_bg.add_child(frame)
	_decorate_quartermaster_modal(frame, 26)
	_card_modal_frame = frame

	_card_modal_vbox = VBoxContainer.new()
	_card_modal_vbox.add_theme_constant_override("separation", 14)
	frame.add_child(_card_modal_vbox)

func _is_wanted_boss_defeated(blv: int) -> bool:
	for defeated in SaveManager.data.get("defeated_bosses", []):
		if int(defeated) == blv:
			return true
	return false

func _close_card_modal() -> void:
	_card_backdrop_pressed = false
	if _card_modal_bg != null:
		_card_modal_bg.visible = false
		_card_modal_bg.z_index = 0
	if not is_weapon_detail_open():
		if _top_bar != null:
			_top_bar.z_index = 0
		if _top_bar_bg != null:
			_top_bar_bg.z_index = 0
		if _toast_label != null:
			_toast_label.z_index = 0

func _wanted_suit_pill(b: Dictionary) -> PanelContainer:
	var suit := str(b.get("card_suit", "spades"))
	var color_name := str(b.get("suit_color", "black"))
	var fg := Color("#15110D")
	if color_name == "red" or suit in ["hearts", "diamonds"]:
		fg = Color("#B51E24")
	var text := str(b.get("card_label", ""))
	if suit != "joker":
		text += "   " + suit.to_upper()
	var pill := _wd_badge(text, Color("#F1E2BF"), fg, 25)
	pill.name = "WantedSuitPill"
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return pill

func _layout_card_modal() -> void:
	if not is_instance_valid(_card_modal_frame):
		return
	var captured := bool(_card_modal_bg.get_meta("captured", false))
	var deco := _card_modal_bg.get_node("QuartermasterModalFrame") as Control
	var offsets := Vector4(48, 160, -48, -42)
	if not captured:
		var vp := _card_modal_bg.size
		if vp.x <= 0 or vp.y <= 0:
			vp = Vector2(1080, 1920)
		var w := 860.0
		var h := 980.0
		var x := (vp.x - w) * 0.5
		var y := (vp.y - h) * 0.5
		if _tour_active:
			y = 330.0
		offsets = Vector4(x, y, x + w - vp.x, y + h - vp.y)
	for c in [_card_modal_frame, deco]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.offset_left = offsets.x
		c.offset_top = offsets.y
		c.offset_right = offsets.z
		c.offset_bottom = offsets.w

func _open_card_modal(b: Dictionary) -> void:
	if _card_modal_vbox == null:
		return
	for c in _card_modal_vbox.get_children():
		_card_modal_vbox.remove_child(c)
		c.queue_free()

	var blv := int(b.get("level", 10))
	var captured := _is_wanted_boss_defeated(blv)
	_card_modal_bg.set_meta("boss_level", blv)
	_card_modal_bg.set_meta("captured", captured)

	_layout_card_modal()

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_card_modal_vbox.add_child(header)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(68, 68)
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(balance)
	var title: Label = ShopStyle.label("❖  WANTED DOSSIER  ❖" if captured else "❖  CLASSIFIED INTEL  ❖", 32, ShopStyle.GOLD, true, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_x: Button = ShopStyle.button("CloseWantedCardX", "×", "gold", 68, 42)
	close_x.custom_minimum_size = Vector2(68, 68)
	close_x.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_x.tooltip_text = "Close"
	close_x.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_close_card_modal()
	)
	header.add_child(close_x)

	var sep := HSeparator.new()
	var sep_style := StyleBoxLine.new()
	sep_style.color = Color(0.65, 0.47, 0.22)
	sep_style.thickness = 2
	sep.add_theme_stylebox_override("separator", sep_style)
	_card_modal_vbox.add_child(sep)

	var nm := _wd_label(str(b.get("name", "Commander")).to_upper() if captured else "UNKNOWN COMMANDER", 38 if captured else 36, ShopStyle.GOLD, true, true)
	nm.name = "WantedDetailName"
	nm.add_theme_font_override("font", ShopStyle.font(true))
	nm.add_theme_color_override("font_outline_color", Color("#0C0804"))
	nm.add_theme_constant_override("outline_size", 2)
	_card_modal_vbox.add_child(nm)

	if captured:
		var identity := HBoxContainer.new()
		identity.alignment = BoxContainer.ALIGNMENT_CENTER
		identity.add_theme_constant_override("separation", 16)
		identity.add_child(_wanted_suit_pill(b))
		var rank_title := _wd_label(str(b.get("title", "")), 25, ShopStyle.CREAM, true)
		identity.add_child(rank_title)
		_card_modal_vbox.add_child(identity)
		var era := _wd_label(str(b.get("era", "")), 25, Color("#CDB17D"), true, true)
		era.name = "WantedDetailEra"
		_card_modal_vbox.add_child(era)

	var art_frame := ShopStyle.Frame.new("pack", Vector4(14, 14, 14, 14))
	art_frame.name = "WantedDetailArtFrame"
	art_frame.custom_minimum_size = Vector2(0, 300 if captured else 280)
	art_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_modal_vbox.add_child(art_frame)
	var art_tex := _load_ui_subpath("boss_cards/boss_%d_%s.png" % [blv, "defeated" if captured else "locked"])
	if art_tex == null and not captured:
		art_tex = _load_ui_subpath("boss_cards/boss_generic_locked.png")
	if art_tex != null:
		var tr := TextureRect.new()
		tr.name = "WantedDetailArt"
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.texture = art_tex
		art_frame.set_body(tr)
	else:
		var proc := _make_procedural_boss_card(b)
		proc.name = "WantedDetailArt"
		art_frame.set_body(proc)

	if captured:
		var strip := ShopStyle.Frame.new("essential", Vector4(20, 12, 20, 12))
		strip.name = "WantedBountyStrip"
		strip.custom_minimum_size.y = 100
		_card_modal_vbox.add_child(strip)
		var row := ShopStyle.hbox(12)
		strip.set_body(row)
		var status_box := ShopStyle.vbox(2)
		status_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_box.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(status_box)
		var status := _wd_label("✓ Defeated at Level %d" % blv, 27, Color("#B5E58B"))
		status.name = "WantedDetailStatus"
		status_box.add_child(status)
		status_box.add_child(_wd_label(str(b.get("fortress", "")), 22, ShopStyle.MUTED))

		var bounty_box := ShopStyle.vbox(4)
		bounty_box.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(bounty_box)
		bounty_box.add_child(_wd_label("FIRST-CLEAR BOUNTY", 19, Color("#CDB17D"), true))
		var rewards := ShopStyle.hbox(8)
		rewards.alignment = BoxContainer.ALIGNMENT_CENTER
		bounty_box.add_child(rewards)
		rewards.add_child(ShopStyle.art(_shop_currency_icon("coin_dinar"), Vector2(32, 32)))
		var din := _wd_label(ShopStyle.number(int(b.get("dinar", 0))), 25, ShopStyle.GOLD)
		rewards.add_child(din)
		rewards.add_child(_wd_label("+", 23, ShopStyle.CREAM))
		rewards.add_child(ShopStyle.art(_shop_currency_icon("gem_aqeeq"), Vector2(32, 32)))
		rewards.add_child(_wd_label("%d Aqeeq" % int(b.get("aqeeq", 0)), 25, Color("#E8C5FA")))

	var dossier := ShopStyle.Frame.new("panel", Vector4(26, 20, 26, 22))
	dossier.name = "WantedHistoricalDossier"
	dossier.custom_minimum_size.y = 380 if captured else 210
	_card_modal_vbox.add_child(dossier)
	var dv := ShopStyle.vbox(12)
	dossier.set_body(dv)
	dv.add_child(ShopStyle.label("❖  HISTORICAL DOSSIER  ❖" if captured else "❖  DOSSIER LOCKED  ❖", 26, ShopStyle.GOLD, true, true))
	var history_scroll := ScrollContainer.new()
	history_scroll.name = "WantedHistoryScroll"
	history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	history_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(history_scroll)
	var history_text := str(b.get("history", b.get("bio", "")))
	if not captured:
		history_text = "Target Classified — Defeat Level %d to unmask this commander and unlock their historical dossier." % blv
	var history := _wd_label(history_text, 27 if captured else 28, ShopStyle.CREAM, not captured, true)
	history.name = "WantedHistoryText"
	history.vertical_alignment = VERTICAL_ALIGNMENT_TOP if captured else VERTICAL_ALIGNMENT_CENTER
	history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history.size_flags_vertical = Control.SIZE_EXPAND_FILL
	history.add_theme_constant_override("line_spacing", 5)
	history_scroll.add_child(history)

	var close_btn: Button = ShopStyle.button("CloseWantedCard", "CLOSE", "gold", 72, 28)
	close_btn.custom_minimum_size = Vector2(0, 72)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_close_card_modal()
	)
	_card_modal_vbox.add_child(close_btn)
	_card_backdrop_pressed = false
	_card_modal_bg.visible = true
	_card_modal_bg.z_index = 10
	if _top_bar != null:
		_top_bar.z_index = 11
	if _top_bar_bg != null:
		_top_bar_bg.z_index = 11
	if _toast_label != null:
		_toast_label.z_index = 12
	call_deferred("_layout_card_modal")

const TOUR_STEPS := [
	{
		"tab": "home",
		"title": "CAMPAIGN MAP",
		"body": "Scroll back & forth along the desert road — tap any cleared level to replay it for 33% rewards, or hit Play to advance!"
	},
	{
		"tab": "weapons",
		"title": "WEAPONS ARMORY",
		"body": "Your Armory shows each weapon's level and whether it is ready or recharging. Tap any unlocked weapon to open its details. New weapons unlock as you advance through the campaign."
	},
	{
		"tab": "weapons",
		"detail": "weapon",
		"title": "WEAPON DETAILS",
		"body": "Tap any weapon to see its stats, strengths, and weaknesses. Special weapons show a live recharge timer and offer Aqeeq instant recharge. Upgrade damage with Dinar or Upgrade Tokens, and equip your favorite weapon here."
	},
	{
		"tab": "wanted",
		"title": "MOST WANTED DECK",
		"body": "Defeat a Boss every 10 levels to claim their Most Wanted card and reveal the next target!"
	},
	{
		"tab": "wanted",
		"detail": "wanted",
		"title": "WANTED DOSSIERS",
		"body": "Tap any defeated boss card to open its details, view your bounty, and read that historical commander's dossier. Locked commanders remain classified until you defeat them."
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
	shade.color = Color(0.03, 0.025, 0.02, 0.30)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_tour_bg.add_child(shade)

	var card := PanelContainer.new()
	card.name = "TourCard"
	_tour_card = card
	card.set_meta("arcade_card", true)
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -460
	card.offset_right = 460
	card.offset_top = -540
	card.offset_bottom = -200
	card.add_theme_stylebox_override("panel", _style(Color("#24180F"), Color("#D4A843"), 18, 4, 24, 20, 10))
	_tour_bg.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var top_r := HBoxContainer.new()
	vb.add_child(top_r)

	_tour_title = Label.new()
	_tour_title.add_theme_font_override("font", ShopStyle.font(true))
	_tour_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tour_title.add_theme_font_size_override("font_size", 30)
	_tour_title.add_theme_color_override("font_color", ShopStyle.GOLD)
	top_r.add_child(_tour_title)

	_tour_step_lbl = Label.new()
	_tour_step_lbl.add_theme_font_size_override("font_size", 22)
	_tour_step_lbl.add_theme_color_override("font_color", ShopStyle.MUTED)
	top_r.add_child(_tour_step_lbl)

	_tour_body = Label.new()
	_tour_body.add_theme_font_override("font", ShopStyle.font(false))
	_tour_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	_tour_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tour_body.add_theme_font_size_override("font_size", 24)
	_tour_body.add_theme_color_override("font_color", ShopStyle.CREAM)
	vb.add_child(_tour_body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 14)
	vb.add_child(btn_row)

	var skip_btn: Button = ShopStyle.button("TourSkip", "SKIP", "muted", 68, 24)
	skip_btn.custom_minimum_size = Vector2(180, 68)
	skip_btn.text = "SKIP"
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		skip_btn.add_theme_color_override(key, ShopStyle.CREAM)
	skip_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		finish_home_tour()
	)
	btn_row.add_child(skip_btn)

	_tour_next_btn = ShopStyle.button("TourNext", "NEXT ▶", "gold", 68, 26)
	_tour_next_btn.custom_minimum_size = Vector2(260, 68)
	_tour_next_btn.text = "NEXT ▶"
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
	if not _tour_active:
		return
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
	var detail := str(st.get("detail", ""))
	if detail == "weapon":
		var chosen := ""
		var selected := str(SaveManager.data.get("selected_weapon", "standard"))
		for w in GameData.weapons:
			var wid := str(w["id"])
			if SaveManager.is_weapon_unlocked(wid) and SaveManager.is_recharging_weapon(wid):
				chosen = wid
				break
		if chosen == "":
			chosen = selected if SaveManager.is_weapon_unlocked(selected) else "standard"
		_open_weapon_detail(chosen)
	elif detail == "wanted":
		var chosen_boss: Dictionary = {}
		for boss in GameData.bosses:
			if _is_wanted_boss_defeated(int(boss["level"])):
				chosen_boss = boss
		if chosen_boss.is_empty() and not GameData.bosses.is_empty():
			chosen_boss = GameData.bosses[0]
		if not chosen_boss.is_empty():
			_open_card_modal(chosen_boss)

	_tour_title.text = str(st["title"])
	_tour_step_lbl.text = "%d / %d" % [_tour_step + 1, TOUR_STEPS.size()]
	_tour_body.text = str(st["body"])
	_tour_next_btn.text = "LET'S PLAY! ▶" if (_tour_step == TOUR_STEPS.size() - 1) else "NEXT ▶"
	_tour_bg.z_index = 20
	var top := 1380.0
	var bottom := 1720.0
	if detail == "weapon":
		top = 650.0
		bottom = 950.0
	elif detail == "wanted":
		if bool(_card_modal_bg.get_meta("captured", false)):
			top = 850.0
			bottom = 1150.0
		else:
			top = 1340.0
			bottom = 1640.0
	_tour_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tour_card.offset_left = -460
	_tour_card.offset_right = 460
	_tour_card.offset_top = top
	_tour_card.offset_bottom = bottom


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
	if _spotlight_tween != null and _spotlight_tween.is_valid():
		_spotlight_tween.kill()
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
	_spotlight_tween = tw
	tw.tween_callback(func():
		if not is_instance_valid(card_node):
			return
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
	if _spotlight_tween != null and _spotlight_tween.is_valid():
		_spotlight_tween.kill()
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

class RibatFlagWave extends Control:
	var wave_time: float = 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 8.0 or h < 8.0:
			return
		# Pennant is drawn from the baked flagpole on the tallest tower.
		var pole := Vector2(w * 0.475, h * 0.075)
		var pts := PackedVector2Array()
		var steps := 8
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var x := pole.x + t * w * 0.22
			var y := pole.y + sin(wave_time + t * 4.2) * (2.0 + t * 4.5) + t * h * 0.015
			pts.append(Vector2(x, y))
		for i in range(steps, -1, -1):
			var t := float(i) / float(steps)
			var x := pole.x + t * w * 0.22
			var y := pole.y + h * 0.075 + sin(wave_time + t * 4.2 + 0.6) * (2.0 + t * 4.0)
			pts.append(Vector2(x, y))
		var outline := PackedVector2Array()
		var center := Vector2.ZERO
		for p in pts:
			center += p
		center /= float(pts.size())
		for p in pts:
			outline.append(center + (p - center) * 1.16)
		draw_colored_polygon(outline, Color(0.12, 0.08, 0.06, 0.95))
		draw_colored_polygon(pts, Color(0.86, 0.16, 0.12, 0.98))
