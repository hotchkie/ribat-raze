class_name HomeHub
extends CanvasLayer

signal play_requested(level_num: int)
signal weapon_selected(weapon_id: String)
signal level_preview_changed(level_num: int)

const TAB_ORDER := ["weapons", "upgrades", "home", "wanted", "shop"]
const TAB_LABELS := {
	"weapons": "Weapons",
	"upgrades": "Upgrades",
	"home": "Home",
	"wanted": "Wanted",
	"shop": "Shop"
}
const TAB_ICONS := {
	"weapons": "nav_weapons",
	"upgrades": "nav_upgrades",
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
	_build_settings_modal()
	_build_card_modal()
	_build_tour_overlay()
	_build_spotlight_overlay()
	SaveManager.state_changed.connect(refresh_all)
	switch_tab("home")

func _process(delta: float) -> void:
	if not visible:
		return
	_regen_timer += delta
	if _regen_timer >= 1.0:
		_regen_timer = 0.0
		_refresh_top_bar()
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
	_toast_label.text = msg
	_toast_label.visible = true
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
	_root.add_child(_parchment_bg)

	# Main page container (HOME spans full height behind floating pills & dock; sub-tabs use safe margins)
	_page_container = Control.new()
	_page_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_page_container)

	# === FLOATING TOP RESOURCE BAR (NO HEAVY DARK BAR!) ===
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 24
	top_bar.offset_right = -24
	top_bar.offset_top = 48
	top_bar.offset_bottom = 128
	top_bar.add_theme_constant_override("separation", 14)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top_bar)

	_dinar_label = _build_resource_pill(top_bar, "coin_dinar", "1200", true, func(): switch_tab("shop"))
	_aqeeq_label = _build_resource_pill(top_bar, "gem_aqeeq", "15", false, Callable())
	_lives_label = _build_resource_pill(top_bar, "heart_life", "3/3", true, func(): switch_tab("shop"))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	# Glossy bright-blue Settings gear button (matching Base Demolish!)
	var gear := Button.new()
	gear.custom_minimum_size = Vector2(82, 80)
	gear.text = "⚙"
	gear.add_theme_font_size_override("font_size", 42)
	gear.add_theme_color_override("font_color", Color(1, 1, 1))
	gear.add_theme_color_override("font_outline_color", OUTLINE_DARK)
	gear.add_theme_constant_override("outline_size", 6)
	gear.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.14, 0.62, 0.98), Color(0.06, 0.34, 0.66), 20, 4))
	gear.add_theme_stylebox_override("hover", _glossy_btn_style(Color(0.24, 0.70, 1.0), Color(0.08, 0.40, 0.74), 20, 4))
	gear.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		_open_settings()
	)
	top_bar.add_child(gear)

	# Toast banner
	_toast_label = _outlined_label("", 25, Color(1.0, 0.98, 0.88), OUTLINE_DARK, 5)
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_label.offset_left = -360
	_toast_label.offset_right = 360
	_toast_label.offset_top = -335
	_toast_label.offset_bottom = -275
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_stylebox_override("normal", _style(Color(0.16, 0.64, 0.28, 0.96), OUTLINE_DARK, 18, 4, 16, 8, 4))
	_toast_label.visible = false
	_root.add_child(_toast_label)

	# === GLOSSY OCEAN-BLUE BOTTOM NAVIGATION DOCK ===
	var dock_bg := Panel.new()
	dock_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock_bg.offset_left = 0
	dock_bg.offset_right = 0
	dock_bg.offset_top = -154
	dock_bg.offset_bottom = 0
	var dock_style := StyleBoxFlat.new()
	dock_style.bg_color = Color(0.10, 0.54, 0.90)
	dock_style.border_color = Color(0.45, 0.78, 1.0)
	dock_style.border_width_top = 6
	dock_style.border_width_bottom = 0
	dock_style.shadow_color = Color(0.06, 0.14, 0.26, 0.45)
	dock_style.shadow_size = 10
	dock_style.shadow_offset = Vector2(0, -4)
	dock_bg.add_theme_stylebox_override("panel", dock_style)
	_root.add_child(dock_bg)

	# 5 icon-driven tabs with Base-Demolish pop-up active icon!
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

		var tile := Panel.new()
		tile.set_anchors_preset(Control.PRESET_CENTER_TOP)
		tile.offset_left = -62
		tile.offset_right = 62
		tile.offset_top = 42
		tile.offset_bottom = 158
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_theme_stylebox_override("panel", ArcadeStyle.button_style(ArcadeStyle.SKY, ArcadeStyle.SKY_LIP, 28, 4, tid == _active_tab))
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

		var lbl := _outlined_label(str(TAB_LABELS[tid]), 23, Color(1, 1, 1), OUTLINE_DARK, 5)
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
		_nav_slots[tid] = {"icon": ic, "label": lbl}

func _build_resource_pill(parent: HBoxContainer, icon_alias: String, initial_txt: String, has_plus: bool, plus_cb: Callable) -> Label:
	var pill := PanelContainer.new()
	pill.custom_minimum_size = Vector2(165 if not has_plus else 230, 68)
	pill.add_theme_stylebox_override("panel", _style(Color(0.99, 0.99, 1.0, 0.96), OUTLINE_DARK, 32, 4, 10, 6, 3))
	parent.add_child(pill)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	pill.add_child(hb)

	hb.add_child(_icon(icon_alias, Vector2(44, 44)))

	var lbl := Label.new()
	lbl.text = initial_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", Color(0.14, 0.18, 0.26))
	hb.add_child(lbl)

	if has_plus:
		var pbtn := TextureButton.new()
		pbtn.custom_minimum_size = Vector2(48, 48)
		pbtn.ignore_texture_size = true
		pbtn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		var ptex := AssetLoader.load_texture(["btn_plus_gold"], "ui")
		if ptex != null:
			pbtn.texture_normal = ptex
		pbtn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
			if plus_cb.is_valid():
				plus_cb.call()
		)
		hb.add_child(pbtn)
	return lbl

func _refresh_top_bar() -> void:
	if _dinar_label == null:
		return
	var sec_left := SaveManager.update_life_regen()
	_dinar_label.text = str(int(SaveManager.data.get("dinar", 0)))
	_aqeeq_label.text = str(int(SaveManager.data.get("aqeeq", 0)))
	var lives := int(SaveManager.data.get("lives", 3))
	if lives < SaveManager.MAX_LIVES and sec_left > 0:
		var mins: int = int(sec_left / 60)
		var secs: int = int(sec_left % 60)
		_lives_label.text = "%d • %02d:%02d" % [lives, mins, secs]
	else:
		_lives_label.text = "%d/3" % lives

func switch_tab(tab_id: String) -> void:
	if not TAB_ORDER.has(tab_id):
		return
	_active_tab = tab_id
	for tid: String in TAB_ORDER:
		var entry: Dictionary = _nav_slots.get(tid, {})
		var ic: TextureRect = entry.get("icon")
		var lbl: Label = entry.get("label")
		if ic != null and lbl != null:
			if tid == tab_id:
				# Pop active icon boldly above the top edge of the blue dock!
				ic.offset_top = 4
				ic.offset_bottom = 108
				ic.scale = Vector2(1.28, 1.28)
				if tid == "home":
					_ribat_base_scale = 1.28
				lbl.visible = true
			else:
				ic.offset_top = 56
				ic.offset_bottom = 160
				ic.scale = Vector2(0.92, 0.92)
				if tid == "home":
					_ribat_base_scale = 0.92
				lbl.visible = false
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
	_active_pin_node = null
	for c in _page_container.get_children():
		c.queue_free()
	match _active_tab:
		"home":
			_build_campaign_map_home()
		"weapons":
			_build_weapons_page()
		"upgrades":
			_build_upgrades_page()
		"wanted":
			_build_wanted_page()
		"shop":
			_build_shop_page()
	call_deferred("_polish_arcade_buttons", self)

# ==============================================================================
# TAB 3 (CENTER): HOME — SCROLLABLE WINDING DESERT CAMPAIGN MAP!
# ==============================================================================
func _build_campaign_map_home() -> void:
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
	trail.z_index = -1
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
		canvas.add_child(node_btn)
		# v0.15.4: preceding (lower-numbered) levels always draw in front of the higher-numbered
		# levels above them, so a lower island/pin is never hidden behind the next castle up.
		node_btn.z_as_relative = false
		node_btn.z_index = clampi(max_shown - lv_i, 0, 400)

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
	logo.offset_top = 132
	logo.offset_bottom = 300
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
	var replaying := _selected_level < highest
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

func _launch_selected_level() -> void:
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
	vb.offset_top = 146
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
		card.custom_minimum_size = Vector2(0, 384)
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

		# Per-level strategic ammo limit pill
		var lim := int(w.get("per_level_limit", -1))
		var lim_pill := PanelContainer.new()
		var lpst := StyleBoxFlat.new()
		lpst.bg_color = Color(0.10, 0.24, 0.36) if lim < 0 else Color(0.56, 0.16, 0.10)
		lpst.border_color = Color(0.88, 0.72, 0.28)
		lpst.set_border_width_all(2)
		lpst.set_corner_radius_all(8)
		lpst.content_margin_left = 8
		lpst.content_margin_right = 8
		lpst.content_margin_top = 3
		lpst.content_margin_bottom = 3
		lim_pill.add_theme_stylebox_override("panel", lpst)
		cv.add_child(lim_pill)

		var lim_lbl := Label.new()
		lim_lbl.text = "CORE  •  ALL SHOTS" if lim < 0 else ("LIMIT: %d / LEVEL" % lim)
		lim_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lim_lbl.add_theme_font_size_override("font_size", 16)
		lim_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
		lim_pill.add_child(lim_lbl)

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

# ==============================================================================
# TAB 2: UPGRADES (WARM PARCHMENT + GLOSSY GREEN UPGRADE CARDS)
# ==============================================================================
func _build_upgrades_page() -> void:
	var tokens := int(SaveManager.data.get("upgrade_tokens", 0))
	var vb := _make_subtab_vbox("ORDNANCE UPGRADES • TOKENS: %d" % tokens)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)

	for w in GameData.weapons:
		var wid: String = str(w["id"])
		var unlocked := SaveManager.is_weapon_unlocked(wid)
		var lvl := SaveManager.get_weapon_level(wid)
		var cur_dmg := int(round(SaveManager.get_weapon_damage(wid)))
		var next_dmg := int(round(float(w.get("damage", 95)) * (1.0 + lvl * 0.15)))
		var cost := SaveManager.get_upgrade_cost(wid)
		var dinar := int(SaveManager.data.get("dinar", 0))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style(
			Color(1.0, 0.98, 0.92) if unlocked else Color(0.84, 0.80, 0.72),
			OUTLINE_DARK, 20, 4, 16, 12, 3
		))
		list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var ic := _icon("weapon_" + wid, Vector2(74, 74))
		if not unlocked:
			ic.modulate = Color(0.45, 0.45, 0.48, 0.85)
		row.add_child(ic)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)

		var nm := Label.new()
		nm.text = "%s  (LV %d / 10)" % [str(w.get("name", wid)), lvl]
		nm.add_theme_font_size_override("font_size", 24)
		nm.add_theme_color_override("font_color", Color(0.12, 0.18, 0.28))
		info.add_child(nm)

		var stats := Label.new()
		if not unlocked:
			stats.text = "Unlocks at Level %d" % int(w.get("unlock_level", 1))
		elif lvl >= 10:
			stats.text = "MAXED! Damage: %d • Blast: %.1fm" % [cur_dmg, float(w.get("radius", 1.5))]
		else:
			stats.text = "Damage: %d → %d (+15%%) • Blast: %.1fm" % [cur_dmg, next_dmg, float(w.get("radius", 1.5))]
		stats.add_theme_font_size_override("font_size", 19)
		stats.add_theme_color_override("font_color", Color(0.16, 0.48, 0.18) if unlocked else Color(0.45, 0.48, 0.52))
		info.add_child(stats)

		var btn_col := VBoxContainer.new()
		btn_col.alignment = BoxContainer.ALIGNMENT_CENTER
		btn_col.add_theme_constant_override("separation", 6)
		row.add_child(btn_col)

		var up_btn := Button.new()
		up_btn.custom_minimum_size = Vector2(215, 58)
		up_btn.add_theme_font_size_override("font_size", 21)
		up_btn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
		up_btn.add_theme_constant_override("outline_size", 4)
		if not unlocked:
			up_btn.text = "🔒 LOCKED"
			up_btn.disabled = true
			up_btn.add_theme_stylebox_override("disabled", _style(Color(0.68, 0.70, 0.74), OUTLINE_DARK, 14, 3, 8, 6))
		elif lvl >= 10:
			up_btn.text = "★ MAXED"
			up_btn.disabled = true
			up_btn.add_theme_stylebox_override("disabled", _glossy_btn_style(Color(0.96, 0.74, 0.14), Color(0.68, 0.46, 0.04), 14, 3))
		else:
			up_btn.text = "⬆ %d" % cost
			up_btn.disabled = (dinar < cost)
			up_btn.add_theme_color_override("font_color", Color(1, 1, 1))
			up_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.24, 0.80, 0.16), Color(0.12, 0.48, 0.08), 16, 3))
			up_btn.pressed.connect(func():
				if SaveManager.upgrade_weapon(wid, false):
					AudioManager.play_sfx("victory_fanfare", -5.0, 0.04, 80)
					_show_toast("%s upgraded to LV %d!" % [str(w.get("name", wid)), lvl + 1])
			)
		btn_col.add_child(up_btn)

		if unlocked and lvl < 10 and tokens > 0:
			var tok_btn := Button.new()
			tok_btn.custom_minimum_size = Vector2(215, 44)
			tok_btn.text = "USE TOKEN"
			tok_btn.add_theme_font_size_override("font_size", 18)
			tok_btn.add_theme_color_override("font_color", Color(1, 1, 1))
			tok_btn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.94, 0.68, 0.12), Color(0.64, 0.40, 0.04), 12, 3))
			tok_btn.pressed.connect(func():
				if SaveManager.upgrade_weapon(wid, true):
					AudioManager.play_sfx("victory_fanfare", -5.0, 0.04, 80)
					_show_toast("Token upgrade: %s LV %d!" % [str(w.get("name", wid)), lvl + 1])
			)
			btn_col.add_child(tok_btn)

# ==============================================================================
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
func _build_shop_page() -> void:
	var vb := _make_subtab_vbox("QUARTERMASTER SHOP & BOUNTIES")

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	scroll.add_child(list)

	var items: Array = GameData.economy.get("store_items", [])
	for it in items:
		var itype := str(it.get("type", ""))
		var iname := str(it.get("name", "Item"))
		var amt := int(it.get("amount", 1))
		var aq_cost := int(it.get("aqeeq_cost", 0))
		var price_usd := str(it.get("price_usd", ""))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style(Color(1.0, 0.98, 0.92), OUTLINE_DARK, 20, 4, 16, 12, 3))
		list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)

		var ic_alias := "gem_aqeeq" if itype == "aqeeq" else ("heart_life" if itype == "lives" else ("coin_dinar" if itype == "dinar" else "rank_shield"))
		row.add_child(_icon(ic_alias, Vector2(56, 56)))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var nm := Label.new()
		nm.text = iname
		nm.add_theme_font_size_override("font_size", 23)
		nm.add_theme_color_override("font_color", Color(0.12, 0.18, 0.28))
		info.add_child(nm)

		var sub := Label.new()
		sub.text = ("+%d Aqeeq Gems" % amt) if itype == "aqeeq" else ("Costs %d Aqeeq" % aq_cost)
		sub.add_theme_font_size_override("font_size", 18)
		sub.add_theme_color_override("font_color", Color(0.36, 0.40, 0.48))
		info.add_child(sub)

		var buy := Button.new()
		buy.custom_minimum_size = Vector2(185, 58)
		buy.add_theme_font_size_override("font_size", 21)
		buy.add_theme_color_override("font_color", Color(1, 1, 1))
		buy.add_theme_color_override("font_outline_color", OUTLINE_DARK)
		buy.add_theme_constant_override("outline_size", 4)
		buy.text = price_usd if price_usd != "" else ("%d AQEEQ" % aq_cost)
		buy.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.24, 0.80, 0.16), Color(0.12, 0.48, 0.08), 16, 3))
		buy.pressed.connect(func(): _handle_store_purchase(it))
		row.add_child(buy)

	var mhdr := _outlined_label("MISSIONS & DAILY BOUNTIES", 26, Color(1, 1, 1), OUTLINE_DARK, 5)
	mhdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(mhdr)

	var missions: Array = GameData.economy.get("missions", [])
	var stats: Dictionary = SaveManager.data.get("stats", {})
	var claimed: Array = SaveManager.data.get("claimed_missions", [])
	for m in missions:
		var mid := str(m.get("id", ""))
		var target := int(m.get("target", 1))
		var metric := str(m.get("metric", "levels_cleared"))
		var cur := int(stats.get(metric, 0))
		var is_claimed := claimed.has(mid)
		var can_claim := (cur >= target and not is_claimed)

		var mcard := PanelContainer.new()
		mcard.add_theme_stylebox_override("panel", _style(Color(1.0, 0.96, 0.84), OUTLINE_DARK, 20, 4, 16, 12, 3))
		list.add_child(mcard)

		var mrow := HBoxContainer.new()
		mrow.add_theme_constant_override("separation", 12)
		mcard.add_child(mrow)

		var mv := VBoxContainer.new()
		mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mrow.add_child(mv)
		var mt := Label.new()
		mt.text = "%s (%d/%d)" % [str(m.get("title", "Mission")), mini(cur, target), target]
		mt.add_theme_font_size_override("font_size", 22)
		mt.add_theme_color_override("font_color", Color(0.12, 0.18, 0.28))
		mv.add_child(mt)

		var md := Label.new()
		md.text = "%s • +%d Dinar, +%d Aqeeq" % [str(m.get("desc", "")), int(m.get("reward_dinar", 0)), int(m.get("reward_aqeeq", 0))]
		md.autowrap_mode = TextServer.AUTOWRAP_WORD
		md.add_theme_font_size_override("font_size", 18)
		md.add_theme_color_override("font_color", Color(0.36, 0.40, 0.48))
		mv.add_child(md)

		var cbtn := Button.new()
		cbtn.custom_minimum_size = Vector2(165, 54)
		cbtn.add_theme_font_size_override("font_size", 20)
		cbtn.text = "✓ DONE" if is_claimed else ("CLAIM" if can_claim else "ACTIVE")
		cbtn.disabled = not can_claim
		if can_claim:
			cbtn.add_theme_color_override("font_color", Color(1, 1, 1))
			cbtn.add_theme_color_override("font_outline_color", OUTLINE_DARK)
			cbtn.add_theme_constant_override("outline_size", 4)
			cbtn.add_theme_stylebox_override("normal", _glossy_btn_style(Color(0.96, 0.72, 0.14), Color(0.66, 0.42, 0.04), 14, 3))
			cbtn.pressed.connect(func():
				claimed.append(mid)
				SaveManager.data["claimed_missions"] = claimed
				SaveManager.add_currency(int(m.get("reward_dinar", 0)), int(m.get("reward_aqeeq", 0)))
				AudioManager.play_sfx("coin_pickup", -2.5, 0.06, 60)
				AudioManager.play_sfx("victory_fanfare", -4.0, 0.04, 80)
				_show_toast("Claimed " + str(m.get("title", "Mission")) + "!")
			)
		mrow.add_child(cbtn)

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
	var base_top := 4.0 if active else 56.0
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
