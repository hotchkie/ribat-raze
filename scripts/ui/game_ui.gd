class_name GameUI
extends CanvasLayer

signal weapon_selected(weapon_id: String)
signal restart_level_requested
signal next_level_requested
signal home_requested
signal modal_toggled(is_open: bool)
signal tutorial_dismissed
signal instant_recharge_requested(weapon_id: String)
signal recharge_prompt_opened

var _hp_bar: ProgressBar
var _level_label: Label
var _fighters_label: Label
var _shots_label: Label

var _left_slots: VBoxContainer
var _right_slots: VBoxContainer
var _quick_buttons: Dictionary = {}
var _quick_ammo_labels: Dictionary = {}
var _ammo_map: Dictionary = {}
var _selected_weapon_id: String = "standard"

var _pause_bg: ColorRect
var _sound_btn: Button

var _result_panel: PanelContainer
var _result_vbox: VBoxContainer
var _tutorial_bg: ColorRect
var _aim_hint: PanelContainer
var _aim_hint_t: float = 0.0

var _quick_timer_labels: Dictionary = {}
var _quick_icons: Dictionary = {}
var _recharge_tick: float = 0.0
var _recharge_bg: ColorRect
var _recharge_weapon_id: String = ""
var _recharge_icon: TextureRect
var _recharge_name: Label
var _recharge_countdown: Label
var _recharge_message: Label
var _recharge_balance: Label
var _recharge_feedback: Label
var _recharge_buy: Button
var _recharge_buy_prefix: Label
var _recharge_buy_suffix: Label

func _ready() -> void:
	layer = 15
	_build_portrait_hud()
	_build_pause_modal()
	_build_result_popup()
	_build_tutorial_overlay()
	_style_action_buttons(self)
	_build_recharge_prompt()

func _make_panel_style(bg: Color, border: Color, radius: int = 16, border_w: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

func _icon_rect(alias: String, sz: Vector2 = Vector2(36, 36)) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var tex := AssetLoader.load_texture([alias], "ui")
	if tex != null:
		tr.texture = tex
	return tr

func set_hud_visible(show_hud: bool) -> void:
	visible = show_hud
	if not show_hud:
		close_recharge_prompt()
		if _pause_bg != null:
			_pause_bg.visible = false
		if _result_panel != null:
			_result_panel.visible = false
		modal_toggled.emit(false)

func _build_portrait_hud() -> void:
	# Top-Left: Shots Remaining Pill
	var shots_pill := PanelContainer.new()
	shots_pill.position = Vector2(28, 72)
	shots_pill.custom_minimum_size = Vector2(190, 66)
	shots_pill.add_theme_stylebox_override("panel", ArcadeStyle.pill_style())
	add_child(shots_pill)

	var sh := HBoxContainer.new()
	sh.alignment = BoxContainer.ALIGNMENT_CENTER
	sh.add_theme_constant_override("separation", 10)
	shots_pill.add_child(sh)
	sh.add_child(_icon_rect("weapon_standard", Vector2(44, 44)))
	_shots_label = Label.new()
	_shots_label.text = "12"
	_shots_label.add_theme_font_size_override("font_size", 36)
	_shots_label.add_theme_color_override("font_color", Color(0.16, 0.24, 0.38))
	sh.add_child(_shots_label)

	# Top center stays clear: shots on the left, fighter count + settings on the right.

	# Top-Right: Pause/Settings Gear Button + Fighters Counter Pill (0/8)
	var gear_btn := Button.new()
	gear_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	gear_btn.offset_left = -114
	gear_btn.offset_right = -26
	gear_btn.offset_top = 42
	gear_btn.offset_bottom = 122
	gear_btn.text = "⚙"
	gear_btn.add_theme_font_size_override("font_size", 40)
	ArcadeStyle.apply_button(gear_btn, ArcadeStyle.SKY, ArcadeStyle.SKY_LIP, 22)
	gear_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		open_pause()
	)
	add_child(gear_btn)

	var fig_pill := PanelContainer.new()
	fig_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fig_pill.offset_left = -246
	fig_pill.offset_right = -26
	fig_pill.offset_top = 136
	fig_pill.offset_bottom = 200
	fig_pill.add_theme_stylebox_override("panel", ArcadeStyle.pill_style())
	add_child(fig_pill)

	var fh := HBoxContainer.new()
	fh.alignment = BoxContainer.ALIGNMENT_CENTER
	fh.add_theme_constant_override("separation", 10)
	fig_pill.add_child(fh)
	_fighters_label = Label.new()
	_fighters_label.text = "0/8"
	_fighters_label.add_theme_font_size_override("font_size", 32)
	_fighters_label.add_theme_color_override("font_color", Color(0.16, 0.24, 0.38))
	fh.add_child(_fighters_label)
	fh.add_child(_icon_rect("skull_icon", Vector2(38, 38)))

	# Bottom-Left & Bottom-Right weapon slot stacks flanking the foreground 3D cannon!
	_left_slots = VBoxContainer.new()
	_left_slots.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_left_slots.offset_left = 22
	_left_slots.offset_right = 214
	_left_slots.offset_top = -430
	_left_slots.offset_bottom = -36
	_left_slots.alignment = BoxContainer.ALIGNMENT_END
	_left_slots.add_theme_constant_override("separation", 18)
	add_child(_left_slots)

	_right_slots = VBoxContainer.new()
	_right_slots.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_right_slots.offset_left = -214
	_right_slots.offset_right = -22
	_right_slots.offset_top = -430
	_right_slots.offset_bottom = -36
	_right_slots.alignment = BoxContainer.ALIGNMENT_END
	_right_slots.add_theme_constant_override("separation", 18)
	add_child(_right_slots)

	rebuild_quick_bar()

func rebuild_quick_bar(ammo_map: Dictionary = {}) -> void:
	if _left_slots == null or _right_slots == null:
		return
	if not ammo_map.is_empty():
		_ammo_map = ammo_map.duplicate()
	for c in _left_slots.get_children():
		c.queue_free()
	for c in _right_slots.get_children():
		c.queue_free()
	_quick_buttons.clear()
	_quick_ammo_labels.clear()
	_quick_timer_labels.clear()
	_quick_icons.clear()
	SaveManager.sync_weapon_recharges(GameData.weapons_by_id)

	var unlocked := SaveManager.get_unlocked_weapons()
	if not SaveManager.is_weapon_unlocked(_selected_weapon_id):
		_selected_weapon_id = "standard"

	# Ensure standard + currently selected special weapon are always shown among the 4 quick slots
	var shown: Array = []
	for w in unlocked:
		if str(w["id"]) == "standard":
			shown.append(w)
			break
	if _selected_weapon_id != "standard":
		for w in unlocked:
			if str(w["id"]) == _selected_weapon_id:
				shown.append(w)
				break
	for w in unlocked:
		if shown.size() >= 4:
			break
		var wid := str(w["id"])
		var dup := false
		for s_w in shown:
			if str(s_w["id"]) == wid:
				dup = true
				break
		if not dup:
			shown.append(w)

	var left_cap: int = mini(2, shown.size())
	for i in range(left_cap):
		_add_weapon_slot(_left_slots, shown[i])
	if shown.size() > 2:
		for i in range(2, shown.size()):
			_add_weapon_slot(_right_slots, shown[i])

	var rst := Button.new()
	rst.custom_minimum_size = Vector2(150, 74)
	rst.text = "↺"
	rst.add_theme_font_size_override("font_size", 38)
	ArcadeStyle.apply_button(rst, ArcadeStyle.SKY, ArcadeStyle.SKY_LIP, 22)
	rst.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		restart_level_requested.emit()
	)
	_right_slots.add_child(rst)
	update_quick_ammo(_ammo_map)

func _add_weapon_slot(parent: VBoxContainer, w: Dictionary) -> void:
	var wid := str(w["id"])
	var special := SaveManager.is_recharging_weapon(wid)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(176, 156)
	var ic := _icon_rect("weapon_" + wid, Vector2(96, 96))
	ic.set_anchors_preset(Control.PRESET_CENTER)
	ic.offset_left = -58
	ic.offset_right = 58
	ic.offset_top = -38 if special else -64
	ic.offset_bottom = 34 if special else 52
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(ic)
	_quick_icons[wid] = ic

	var albl: Label
	if special:
		var timer_lbl := _make_recharge_badge(btn, true)
		_quick_timer_labels[wid] = timer_lbl
		albl = _make_recharge_badge(btn, false)
	else:
		var pill := PanelContainer.new()
		pill.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		pill.offset_left = -62
		pill.offset_right = -6
		pill.offset_top = -42
		pill.offset_bottom = -6
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("panel", ArcadeStyle.badge_style())
		btn.add_child(pill)

		albl = Label.new()
		albl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		albl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		albl.add_theme_font_size_override("font_size", 19)
		albl.add_theme_color_override("font_color", Color(1, 1, 1))
		albl.add_theme_color_override("font_outline_color", Color(0.25, 0.04, 0.05))
		albl.add_theme_constant_override("outline_size", 5)
		albl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(albl)

	btn.pressed.connect(func():
		if btn.disabled:
			return
		AudioManager.play_sfx("ui_click", -3.0, 0.06, 30)
		if SaveManager.is_recharging_weapon(wid) and SaveManager.get_weapon_charges(wid) <= 0:
			open_recharge_prompt(wid)
			return
		select_weapon(wid)
	)
	parent.add_child(btn)
	_quick_buttons[wid] = btn
	_quick_ammo_labels[wid] = albl

func update_quick_ammo(ammo_map: Dictionary) -> void:
	_ammo_map = ammo_map.duplicate()
	SaveManager.sync_weapon_recharges(GameData.weapons_by_id)
	for wid in _quick_buttons.keys():
		var b: Button = _quick_buttons[wid]
		var albl: Label = _quick_ammo_labels.get(wid)
		var w := GameData.get_weapon(wid)
		var lim := int(w.get("per_level_limit", -1))
		if not SaveManager.is_recharging_weapon(wid):
			b.disabled = false
			b.modulate = Color(1, 1, 1, 1)
			if albl != null:
				albl.text = "∞"
				albl.add_theme_color_override("font_color", Color(0.84, 0.96, 1.0))
		else:
			var charges := SaveManager.get_weapon_charges(wid)
			var max_c := int(w.get("max_charges", lim))
			var level_left := int(_ammo_map.get(wid, lim))
			var empty := charges <= 0
			var level_exhausted := not empty and level_left <= 0
			# Depleted weapons remain tappable so the player can buy an instant recharge.
			b.disabled = level_exhausted
			b.modulate = Color(0.55, 0.55, 0.58, 0.80) if level_exhausted else Color.WHITE
			var ic: TextureRect = _quick_icons.get(wid)
			if ic != null:
				ic.modulate = Color(0.55, 0.55, 0.60, 0.85) if empty else Color.WHITE
				ic.offset_top = -64 if charges >= max_c else -38
				ic.offset_bottom = 32 if charges >= max_c else 34
			if albl != null:
				albl.text = "%d/%d" % [charges, max_c]
				albl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.58) if empty else Color(1.0, 0.92, 0.46))
			var timer_lbl: Label = _quick_timer_labels.get(wid)
			if timer_lbl != null:
				var badge := timer_lbl.get_parent() as Control
				badge.visible = charges < max_c
				timer_lbl.text = SaveManager.format_recharge_time(SaveManager.get_weapon_recharge_remaining_sec(wid))
	_update_quick_selection()

func select_weapon(weapon_id: String, persist_save: bool = true) -> void:
	if not SaveManager.is_weapon_unlocked(weapon_id):
		return
	var w := GameData.get_weapon(weapon_id)
	var lim := int(w.get("per_level_limit", -1))
	if lim > 0 and _ammo_map.has(weapon_id) and int(_ammo_map[weapon_id]) <= 0:
		weapon_id = "standard"
	if SaveManager.is_recharging_weapon(weapon_id) and SaveManager.get_weapon_charges(weapon_id) <= 0:
		weapon_id = "standard"
	_selected_weapon_id = weapon_id
	if persist_save:
		SaveManager.data["selected_weapon"] = weapon_id
		SaveManager.save_game(false)
	_update_quick_selection()
	weapon_selected.emit(weapon_id)

func _update_quick_selection() -> void:
	for wid in _quick_buttons.keys():
		var b: Button = _quick_buttons[wid]
		if wid == _selected_weapon_id and not b.disabled:
			ArcadeStyle.apply_button(b, ArcadeStyle.SKY, ArcadeStyle.SKY_LIP, 28, true)
		else:
			ArcadeStyle.apply_button(b, ArcadeStyle.SKY, ArcadeStyle.SKY_LIP, 28, false)

func update_battle_hud(level_num: int, level_name: String, hp: float, max_hp: float, eliminated: int, total: int, shots: int) -> void:
	_fighters_label.text = "%d/%d" % [eliminated, total]
	_shots_label.text = str(shots)

# ==============================================================================
# IN-GAME PAUSE / SETTINGS POPUP (SOUND ON/OFF, RESTART, BACK TO HOME ONLY!)
# ==============================================================================
func _build_pause_modal() -> void:
	_pause_bg = ColorRect.new()
	_pause_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_bg.color = Color(0.03, 0.05, 0.09, 0.78)
	_pause_bg.visible = false
	add_child(_pause_bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -310
	panel.offset_right = 310
	panel.offset_top = -250
	panel.offset_bottom = 250
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.16, 0.26, 0.98), Color(0.86, 0.68, 0.26), 24, 4))
	_pause_bg.add_child(panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.44))
	vb.add_child(title)

	_sound_btn = Button.new()
	_sound_btn.custom_minimum_size = Vector2(0, 72)
	_sound_btn.add_theme_font_size_override("font_size", 26)
	_sound_btn.pressed.connect(func():
		AudioManager.set_muted(not AudioManager.is_muted())
		_refresh_sound_btn()
		if not AudioManager.is_muted():
			AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
	)
	vb.add_child(_sound_btn)

	var restart_btn := Button.new()
	restart_btn.custom_minimum_size = Vector2(0, 72)
	restart_btn.text = "↺  RESTART LEVEL"
	restart_btn.add_theme_font_size_override("font_size", 26)
	restart_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.48, 0.80), Color(0.82, 0.92, 1.0), 16, 3))
	restart_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		close_pause()
		restart_level_requested.emit()
	)
	vb.add_child(restart_btn)

	var home_btn := Button.new()
	home_btn.custom_minimum_size = Vector2(0, 72)
	home_btn.text = "⌂  BACK TO HOME"
	home_btn.add_theme_font_size_override("font_size", 26)
	home_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.76, 0.48, 0.14), Color(1.0, 0.92, 0.64), 16, 3))
	home_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		close_pause()
		home_requested.emit()
	)
	vb.add_child(home_btn)

	var resume_btn := Button.new()
	resume_btn.custom_minimum_size = Vector2(0, 72)
	resume_btn.text = "▶  RESUME"
	resume_btn.add_theme_font_size_override("font_size", 28)
	resume_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.60, 0.28), Color(0.96, 0.80, 0.26), 16, 3))
	resume_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		close_pause()
	)
	vb.add_child(resume_btn)

func open_pause() -> void:
	_refresh_sound_btn()
	_pause_bg.visible = true
	modal_toggled.emit(true)

func close_pause() -> void:
	_pause_bg.visible = false
	modal_toggled.emit(false)

func _refresh_sound_btn() -> void:
	if _sound_btn == null:
		return
	var muted := AudioManager.is_muted()
	_sound_btn.text = "🔇 SOUND: OFF" if muted else "🔊 SOUND: ON"
	_sound_btn.add_theme_stylebox_override("normal", _make_panel_style(
		Color(0.42, 0.22, 0.22) if muted else Color(0.16, 0.54, 0.30),
		Color(0.86, 0.68, 0.26), 16, 3
	))

# ==============================================================================
# VICTORY & DEFEAT POPUPS (BOTH INCLUDE NEXT/RETRY AND HOME!)
# ==============================================================================
func _build_result_popup() -> void:
	_result_panel = PanelContainer.new()
	_result_panel.set_anchors_preset(Control.PRESET_CENTER)
	_result_panel.offset_left = -360
	_result_panel.offset_right = 360
	_result_panel.offset_top = -280
	_result_panel.offset_bottom = 280
	_result_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.16, 0.26, 0.97), Color(0.92, 0.72, 0.22), 26, 4))
	_result_panel.visible = false
	add_child(_result_panel)

	_result_vbox = VBoxContainer.new()
	_result_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_vbox.add_theme_constant_override("separation", 18)
	_result_panel.add_child(_result_vbox)

func hide_result() -> void:
	if _result_panel != null:
		_result_panel.visible = false

func show_victory(level_num: int, dinar_earned: int, aqeeq_earned: int, shots_left: int, boss_data: Dictionary, newly_unlocked: Array = [], is_replay: bool = false, onboarding_to_home: bool = false) -> void:
	for c in _result_vbox.get_children():
		c.queue_free()

	var title := Label.new()
	if is_replay:
		title.text = "REPLAY VICTORY · 33% REWARD"
	else:
		title.text = "RIBAT RAIDED!" if boss_data.is_empty() else "BOSS CAPTURED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.26))
	_result_vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Level %d Cleared • %d Shots Remaining
+%d Dinar%s" % [
		level_num, shots_left, dinar_earned,
		(" • +%d Aqeeq" % aqeeq_earned if aqeeq_earned > 0 else "")
	]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	_result_vbox.add_child(sub)

	if not boss_data.is_empty() and not is_replay:
		var bl := Label.new()
		bl.text = "♠ Most Wanted Card Unlocked: %s" % str(boss_data.get("name", "Boss"))
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.add_theme_font_size_override("font_size", 23)
		bl.add_theme_color_override("font_color", Color(0.55, 0.95, 0.65))
		_result_vbox.add_child(bl)

	_add_ribat_upgrade_tracker(level_num)

	if not newly_unlocked.is_empty():
		var names: Array[String] = []
		for w in newly_unlocked:
			names.append(str(w.get("name", "")))
		var ul := Label.new()
		ul.text = "★ NEW WEAPON UNLOCKED: " + ", ".join(names)
		ul.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ul.add_theme_font_size_override("font_size", 24)
		ul.add_theme_color_override("font_color", Color(1.0, 0.90, 0.36))
		_result_vbox.add_child(ul)

	if is_replay:
		var replay_done := Button.new()
		replay_done.name = "ReplayedToday"
		replay_done.text = "Replayed Today — resets at midnight"
		replay_done.disabled = true
		replay_done.custom_minimum_size = Vector2(0, 64)
		replay_done.add_theme_font_size_override("font_size", 24)
		replay_done.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.16, 0.17, 0.20), Color(0.40, 0.36, 0.28), 16, 2))
		_result_vbox.add_child(replay_done)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	_result_vbox.add_child(row)

	var home_btn := Button.new()
	home_btn.custom_minimum_size = Vector2(230, 82)
	home_btn.text = "⌂ HOME"
	home_btn.add_theme_font_size_override("font_size", 30)
	home_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.42, 0.70), Color(0.84, 0.92, 1.0), 18, 3))
	home_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		hide_result()
		home_requested.emit()
	)
	row.add_child(home_btn)

	var next_btn := Button.new()
	next_btn.custom_minimum_size = Vector2(360, 82)
	next_btn.text = "TOUR HOME BASE ▶" if onboarding_to_home else "CONTINUE ▶"
	next_btn.add_theme_font_size_override("font_size", 28 if onboarding_to_home else 32)
	next_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.64, 0.28), Color(1.0, 0.88, 0.34), 18, 4))
	next_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		hide_result()
		home_requested.emit()
	)
	row.add_child(next_btn)

	_result_panel.visible = true

func show_defeat(level_num: int) -> void:
	for c in _result_vbox.get_children():
		c.queue_free()

	var title := Label.new()
	title.text = "OUT OF AMMO!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.34))
	_result_vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Level %d survived the barrage.
Lives Remaining: %d / 3" % [level_num, int(SaveManager.data.get("lives", 0))]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	_result_vbox.add_child(sub)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	_result_vbox.add_child(row)

	var home_btn := Button.new()
	home_btn.custom_minimum_size = Vector2(230, 82)
	home_btn.text = "⌂ HOME"
	home_btn.add_theme_font_size_override("font_size", 30)
	home_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.42, 0.70), Color(0.84, 0.92, 1.0), 18, 3))
	home_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		hide_result()
		home_requested.emit()
	)
	row.add_child(home_btn)

	var retry_btn := Button.new()
	retry_btn.custom_minimum_size = Vector2(320, 82)
	retry_btn.text = "RETRY ▶"
	retry_btn.add_theme_font_size_override("font_size", 32)
	retry_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.86, 0.42, 0.16), Color(1.0, 0.88, 0.34), 18, 4))
	retry_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.05, 30)
		hide_result()
		restart_level_requested.emit()
	)
	row.add_child(retry_btn)

	_result_panel.visible = true


func _process(delta: float) -> void:
	if visible:
		_recharge_tick += delta
		if _recharge_tick >= 1.0:
			_recharge_tick = fmod(_recharge_tick, 1.0)
			update_quick_ammo(_ammo_map)
			_refresh_recharge_prompt()
	if _aim_hint != null and _aim_hint.visible:
		_aim_hint_t += delta * 4.0
		_aim_hint.modulate.a = 0.78 + 0.22 * sin(_aim_hint_t)

func _build_tutorial_overlay() -> void:
	_tutorial_bg = ColorRect.new()
	_tutorial_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tutorial_bg.color = Color(0.05, 0.07, 0.12, 0.76)
	_tutorial_bg.visible = false
	add_child(_tutorial_bg)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.offset_left = -450
	frame.offset_right = 450
	frame.offset_top = -420
	frame.offset_bottom = 420
	var fst := StyleBoxFlat.new()
	fst.bg_color = Color(0.92, 0.82, 0.65, 0.99)
	fst.border_color = Color(0.36, 0.23, 0.11)
	fst.set_border_width_all(6)
	fst.set_corner_radius_all(24)
	fst.content_margin_left = 30
	fst.content_margin_right = 30
	fst.content_margin_top = 26
	fst.content_margin_bottom = 26
	fst.shadow_color = Color(0, 0, 0, 0.45)
	fst.shadow_size = 10
	frame.add_theme_stylebox_override("panel", fst)
	_tutorial_bg.add_child(frame)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 20)
	frame.add_child(vb)

	var hdr := PanelContainer.new()
	var hst := StyleBoxFlat.new()
	hst.bg_color = Color(0.08, 0.17, 0.28)
	hst.border_color = Color(0.88, 0.68, 0.26)
	hst.set_border_width_all(4)
	hst.set_corner_radius_all(14)
	hst.content_margin_left = 20
	hst.content_margin_right = 20
	hst.content_margin_top = 12
	hst.content_margin_bottom = 12
	hdr.add_theme_stylebox_override("panel", hst)
	vb.add_child(hdr)

	var hlbl := Label.new()
	hlbl.text = "◆  HOW TO PLAY  ◆"
	hlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hlbl.add_theme_font_size_override("font_size", 38)
	hlbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.66))
	hdr.add_child(hlbl)

	var sub := Label.new()
	sub.text = "WELCOME TO RIBAT RAID — LEVEL 1 BRIEFING"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color(0.36, 0.22, 0.10))
	vb.add_child(sub)

	var steps := [
		["1. DRAG OR TAP TO AIM", "Drag anywhere on the battlefield to aim your siege cannon along the golden trajectory arc, then release to fire."],
		["2. TOPPLE THE RIBAT", "Aim for lower pillars and wooden supports to collapse the fortress and take out every fighter inside!"],
	]
	for stp in steps:
		var box := PanelContainer.new()
		var bst := StyleBoxFlat.new()
		bst.bg_color = Color(0.96, 0.89, 0.76)
		bst.border_color = Color(0.50, 0.36, 0.20)
		bst.set_border_width_all(3)
		bst.set_corner_radius_all(14)
		bst.content_margin_left = 20
		bst.content_margin_right = 20
		bst.content_margin_top = 14
		bst.content_margin_bottom = 14
		box.add_theme_stylebox_override("panel", bst)
		vb.add_child(box)

		var svb := VBoxContainer.new()
		svb.add_theme_constant_override("separation", 6)
		box.add_child(svb)

		var stitle := Label.new()
		stitle.text = str(stp[0])
		stitle.add_theme_font_size_override("font_size", 26)
		stitle.add_theme_color_override("font_color", Color(0.10, 0.20, 0.32))
		svb.add_child(stitle)

		var sbody := Label.new()
		sbody.text = str(stp[1])
		sbody.autowrap_mode = TextServer.AUTOWRAP_WORD
		sbody.add_theme_font_size_override("font_size", 22)
		sbody.add_theme_color_override("font_color", Color(0.24, 0.18, 0.12))
		svb.add_child(sbody)

	var go_btn := Button.new()
	go_btn.custom_minimum_size = Vector2(420, 86)
	go_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go_btn.text = "START FIRING!"
	go_btn.add_theme_font_size_override("font_size", 36)
	go_btn.add_theme_color_override("font_color", Color(1, 1, 1))
	go_btn.add_theme_color_override("font_outline_color", Color(0.08, 0.12, 0.18))
	go_btn.add_theme_constant_override("outline_size", 6)
	var gbst := StyleBoxFlat.new()
	gbst.bg_color = Color(0.18, 0.62, 0.20)
	gbst.border_color = Color(0.88, 0.72, 0.26)
	gbst.set_border_width_all(4)
	gbst.set_corner_radius_all(16)
	go_btn.add_theme_stylebox_override("normal", gbst)
	go_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -2.0, 0.04, 30)
		hide_level1_tutorial()
		show_aim_hint()
		tutorial_dismissed.emit()
	)
	vb.add_child(go_btn)

	_aim_hint = PanelContainer.new()
	_aim_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_aim_hint.offset_left = -330
	_aim_hint.offset_right = 330
	_aim_hint.offset_top = -340
	_aim_hint.offset_bottom = -268
	_aim_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_hint.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.16, 0.26, 0.92), Color(0.95, 0.76, 0.24), 20, 4))
	_aim_hint.visible = false
	add_child(_aim_hint)

	var ahl := Label.new()
	ahl.text = "🎯 DRAG & RELEASE TO AIM YOUR FIRST SHOT!"
	ahl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ahl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ahl.add_theme_font_size_override("font_size", 24)
	ahl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.56))
	ahl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_hint.add_child(ahl)

func show_level1_tutorial() -> void:
	if _tutorial_bg != null:
		_tutorial_bg.visible = true
		modal_toggled.emit(true)

func hide_level1_tutorial() -> void:
	if _tutorial_bg != null:
		_tutorial_bg.visible = false
		modal_toggled.emit(false)

func is_tutorial_visible() -> bool:
	return _tutorial_bg != null and _tutorial_bg.visible

func show_aim_hint() -> void:
	if _aim_hint != null:
		_aim_hint.visible = true

func hide_aim_hint() -> void:
	if _aim_hint != null:
		_aim_hint.visible = false


func _style_action_buttons(root: Node) -> void:
	for c in root.get_children():
		if c is Button:
			var b: Button = c
			if not b.flat:
				ArcadeStyle.apply_button(b, ArcadeStyle.SKY, ArcadeStyle.SKY_LIP, 22)
		_style_action_buttons(c)

# v0.15.4: Victory "Ribat Upgrade" goal tracker toward the next material/architecture tier.
func _add_ribat_upgrade_tracker(level_num: int) -> void:
	var tiers: Array = FortressBuilder.RIBAT_TIERS
	var final_start := int(tiers[tiers.size() - 1]["start"])
	var lbl := Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 27)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	lbl.add_theme_color_override("font_outline_color", Color(0.12, 0.08, 0.04))
	lbl.add_theme_constant_override("outline_size", 6)

	var progress := 1.0
	var next_name := ""
	if level_num >= final_start:
		lbl.text = "Max Ribat Tier Reached!"
	else:
		var idx := FortressBuilder.ribat_tier_index(level_num)
		var prev_start := int(tiers[idx]["start"])
		var next_start := int(tiers[idx + 1]["start"])
		next_name = str(tiers[idx + 1]["name"])
		if level_num + 1 >= next_start:
			lbl.text = "Ribat Upgrade Unlocked: %s!" % next_name
			progress = 1.0
		else:
			var more := next_start - (level_num + 1)
			lbl.text = "Ribat Upgrade: %d More Level%s" % [more, "" if more == 1 else "s"]
			progress = clampf(float(level_num - prev_start + 1) / float(next_start - prev_start), 0.0, 1.0)
	_result_vbox.add_child(lbl)

	var bar_w := 560.0
	var bar_h := 40.0
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(bar_w, bar_h)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color(0.05, 0.08, 0.14, 0.95)
	fs.border_color = Color(0.92, 0.72, 0.22)
	fs.set_border_width_all(3)
	fs.set_corner_radius_all(20)
	frame.add_theme_stylebox_override("panel", fs)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_vbox.add_child(frame)

	var fill := Panel.new()
	var inset := 5.0
	var fw := maxf(bar_h - inset * 2.0, (bar_w - inset * 2.0) * progress)
	fill.position = Vector2(inset, inset)
	fill.size = Vector2(fw, bar_h - inset * 2.0)
	var fl := StyleBoxFlat.new()
	fl.bg_color = Color(0.30, 0.82, 0.36) if progress < 0.999 else Color(1.0, 0.76, 0.20)
	fl.set_corner_radius_all(15)
	fl.border_color = Color(1, 1, 1, 0.35)
	fl.border_width_top = 3
	fill.add_theme_stylebox_override("panel", fl)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(fill)

	var gloss := Panel.new()
	gloss.position = Vector2(inset + 8.0, inset + 4.0)
	gloss.size = Vector2(maxf(4.0, fw - 16.0), 9.0)
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(1, 1, 1, 0.38)
	gs.set_corner_radius_all(5)
	gloss.add_theme_stylebox_override("panel", gs)
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(gloss)

	var cap := Label.new()
	var cur_name := FortressBuilder.ribat_tier_name(level_num)
	if level_num >= final_start:
		cap.text = cur_name
	elif level_num + 1 >= int(tiers[FortressBuilder.ribat_tier_index(level_num) + 1]["start"]):
		cap.text = next_name
	else:
		cap.text = "%s  →  %s" % [cur_name, next_name]
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 20)
	cap.add_theme_color_override("font_color", Color(0.86, 0.90, 0.98))
	_result_vbox.add_child(cap)

	# Make room for the tracker so the popup never clips its buttons.
	_result_panel.offset_top = minf(_result_panel.offset_top, -380.0)
	_result_panel.offset_bottom = maxf(_result_panel.offset_bottom, 380.0)

# ==============================================================================
# SPECIAL WEAPON RECHARGE PROMPT
# ==============================================================================
func _build_recharge_prompt() -> void:
	_recharge_bg = ColorRect.new()
	_recharge_bg.name = "RechargePrompt"
	_recharge_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_recharge_bg.color = Color(0.03, 0.05, 0.09, 0.68)
	_recharge_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_recharge_bg.visible = false
	add_child(_recharge_bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recharge_bg.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 0)
	var ps := ArcadeStyle.pill_style(Color(0.10, 0.17, 0.29, 0.99), 32)
	ps.border_color = ArcadeStyle.GOLD
	ps.set_border_width_all(5)
	ps.border_width_bottom = 12
	ps.content_margin_left = 36
	ps.content_margin_right = 36
	ps.content_margin_top = 32
	ps.content_margin_bottom = 36
	panel.add_theme_stylebox_override("panel", ps)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 24)
	panel.add_child(vb)

	var title := _recharge_label("INSTANT RECHARGE", 44, ArcadeStyle.GOLD)
	vb.add_child(title)

	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 24)
	vb.add_child(header)
	_recharge_icon = _icon_rect("weapon_he", Vector2(130, 130))
	_recharge_icon.custom_minimum_size = Vector2(130, 130)
	header.add_child(_recharge_icon)

	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 6)
	header.add_child(info)
	_recharge_name = _recharge_label("", 34, Color.WHITE)
	info.add_child(_recharge_name)
	_recharge_countdown = _recharge_label("", 54, Color(1.0, 0.88, 0.40))
	info.add_child(_recharge_countdown)

	_recharge_message = _recharge_label("", 30, Color(0.95, 0.97, 1.0))
	_recharge_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_recharge_message.custom_minimum_size = Vector2(820, 90)
	vb.add_child(_recharge_message)

	var balance_row := HBoxContainer.new()
	balance_row.alignment = BoxContainer.ALIGNMENT_CENTER
	balance_row.add_theme_constant_override("separation", 10)
	vb.add_child(balance_row)
	balance_row.add_child(_icon_rect("gem_aqeeq", Vector2(40, 40)))
	_recharge_balance = _recharge_label("", 27, Color(0.84, 0.92, 1.0))
	balance_row.add_child(_recharge_balance)

	_recharge_feedback = _recharge_label("", 27, Color(1.0, 0.48, 0.40))
	_recharge_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_recharge_feedback.visible = false
	vb.add_child(_recharge_feedback)

	_recharge_buy = Button.new()
	_recharge_buy.name = "InstantRechargeButton"
	_recharge_buy.custom_minimum_size = Vector2(0, 104)
	ArcadeStyle.apply_button(_recharge_buy, ArcadeStyle.GREEN, ArcadeStyle.GREEN_LIP, 24)
	_recharge_buy.pressed.connect(func():
		if _recharge_weapon_id != "":
			instant_recharge_requested.emit(_recharge_weapon_id)
	)
	vb.add_child(_recharge_buy)

	var buy_center := CenterContainer.new()
	buy_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	buy_center.offset_bottom = -8
	buy_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recharge_buy.add_child(buy_center)
	var buy_row := HBoxContainer.new()
	buy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_row.add_theme_constant_override("separation", 10)
	buy_center.add_child(buy_row)
	_recharge_buy_prefix = _recharge_label("Instant Recharge (", 34, Color.WHITE)
	buy_row.add_child(_recharge_buy_prefix)
	var gem := _icon_rect("gem_aqeeq", Vector2(42, 42))
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_row.add_child(gem)
	_recharge_buy_suffix = _recharge_label("", 34, Color.WHITE)
	buy_row.add_child(_recharge_buy_suffix)

	var cancel := Button.new()
	cancel.name = "CancelRechargeButton"
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(0, 84)
	cancel.add_theme_font_size_override("font_size", 30)
	ArcadeStyle.apply_button(cancel, ArcadeStyle.SKY, ArcadeStyle.SKY_LIP, 22)
	cancel.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -3.0, 0.06, 30)
		close_recharge_prompt()
	)
	vb.add_child(cancel)

func _recharge_label(txt: String, font_sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", ArcadeStyle.INK)
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func open_recharge_prompt(weapon_id: String) -> void:
	if _recharge_bg == null or not SaveManager.is_recharging_weapon(weapon_id):
		return
	if not SaveManager.is_weapon_unlocked(weapon_id):
		return
	if _result_panel.visible or _pause_bg.visible or is_tutorial_visible():
		return
	_recharge_weapon_id = weapon_id
	var tex := AssetLoader.load_texture(["weapon_" + weapon_id], "ui")
	_recharge_icon.texture = tex
	_recharge_feedback.visible = false
	_recharge_bg.visible = true
	move_child(_recharge_bg, get_child_count() - 1)
	modal_toggled.emit(true)
	recharge_prompt_opened.emit()
	_refresh_recharge_prompt()

func close_recharge_prompt() -> void:
	if _recharge_bg == null or not _recharge_bg.visible:
		return
	_recharge_bg.visible = false
	_recharge_weapon_id = ""
	var other_open := (_pause_bg != null and _pause_bg.visible) or (_result_panel != null and _result_panel.visible) or is_tutorial_visible()
	modal_toggled.emit(other_open)

func is_recharge_prompt_visible() -> bool:
	return _recharge_bg != null and _recharge_bg.visible

func _refresh_recharge_prompt() -> void:
	if not is_recharge_prompt_visible() or _recharge_weapon_id == "":
		return
	var wid := _recharge_weapon_id
	var w := GameData.get_weapon(wid)
	var charges := SaveManager.get_weapon_charges(wid)
	var remaining := SaveManager.get_weapon_recharge_remaining_sec(wid)
	var timer := SaveManager.format_recharge_time(remaining)
	var cost := int(w.get("instant_aqeeq_cost", 0))
	var balance := int(SaveManager.data.get("aqeeq", 0))
	var wname := str(w.get("name", wid))
	_recharge_name.text = wname
	_recharge_countdown.text = timer if remaining > 0 else "READY"
	_recharge_balance.text = "Your Aqeeq: %d" % balance
	_recharge_buy_suffix.text = "%d)" % cost

	if charges >= int(w.get("max_charges", 1)):
		_recharge_message.text = "%s is fully recharged." % wname
		_recharge_buy.disabled = true
		_recharge_feedback.visible = false
	else:
		_recharge_message.text = "%s Recharging (%s) — Instant Recharge for %d Aqeeq?" % [wname, timer, cost]
		_recharge_buy.disabled = false
		if balance < cost:
			_recharge_feedback.text = "Not enough Aqeeq. You need %d Aqeeq." % cost
			_recharge_feedback.visible = true
		else:
			_recharge_feedback.visible = false
	_recharge_buy.modulate = Color(0.65, 0.65, 0.68, 1.0) if balance < cost or _recharge_buy.disabled else Color.WHITE

func show_recharge_feedback(result: Dictionary) -> void:
	_refresh_recharge_prompt()
	update_quick_ammo(_ammo_map)
	var reason := str(result.get("reason", ""))
	if reason == "insufficient_aqeeq":
		_recharge_feedback.text = "Not enough Aqeeq. You need %d Aqeeq." % int(result.get("cost", 0))
		_recharge_feedback.visible = true
	elif reason == "full":
		# The weapon finished recharging naturally while the prompt was open.
		var wid := _recharge_weapon_id
		close_recharge_prompt()
		if wid != "" and int(_ammo_map.get(wid, 1)) > 0:
			select_weapon(wid)
	elif is_recharge_prompt_visible():
		_recharge_feedback.text = "This weapon cannot be recharged right now."
		_recharge_feedback.visible = true

func _make_recharge_badge(parent: Button, top: bool) -> Label:
	var badge := PanelContainer.new()
	badge.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
	badge.offset_left = 12
	badge.offset_right = -12
	badge.offset_top = 10 if top else -44
	badge.offset_bottom = 44 if top else -10
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := ArcadeStyle.badge_style()
	st.bg_color = Color(0.08, 0.15, 0.27, 0.96) if top else Color(0.90, 0.14, 0.16, 1.0)
	badge.add_theme_stylebox_override("panel", st)
	parent.add_child(badge)

	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 21)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", ArcadeStyle.INK)
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(l)
	return l
