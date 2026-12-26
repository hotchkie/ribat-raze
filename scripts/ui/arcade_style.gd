class_name ArcadeStyle
extends RefCounted

const INK := Color(0.07, 0.09, 0.14, 1.0)
const SKY := Color(0.22, 0.62, 0.98, 1.0)
const SKY_LIP := Color(0.08, 0.28, 0.62, 1.0)
const GOLD := Color(1.0, 0.82, 0.18, 1.0)
const GOLD_LIP := Color(0.72, 0.46, 0.06, 1.0)
const GREEN := Color(0.28, 0.84, 0.22, 1.0)
const GREEN_LIP := Color(0.10, 0.46, 0.10, 1.0)
const RED := Color(0.94, 0.26, 0.20, 1.0)
const RED_LIP := Color(0.55, 0.10, 0.08, 1.0)
const WHITE := Color(0.98, 0.99, 1.0, 0.98)

static func button_style(fill: Color, lip: Color, radius: int = 26, bw: int = 4, selected: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = GOLD if selected else INK
	s.border_width_left = bw + (2 if selected else 0)
	s.border_width_right = bw + (2 if selected else 0)
	s.border_width_top = bw + (2 if selected else 0)
	s.border_width_bottom = bw + 8
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 14
	s.shadow_color = Color(lip.r, lip.g, lip.b, 0.95)
	s.shadow_size = 7
	s.shadow_offset = Vector2(0, 6)
	if selected:
		s.shadow_color = Color(1.0, 0.78, 0.16, 0.85)
		s.shadow_size = 12
	return s

static func pill_style(fill: Color = WHITE, radius: int = 32) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = INK
	s.set_border_width_all(4)
	s.border_width_bottom = 8
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 6
	s.content_margin_bottom = 10
	s.shadow_color = Color(0.08, 0.12, 0.20, 0.38)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 5)
	return s

static func badge_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.90, 0.14, 0.16, 1.0)
	s.border_color = INK
	s.set_border_width_all(3)
	s.border_width_bottom = 5
	s.set_corner_radius_all(16)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 1
	s.content_margin_bottom = 3
	s.shadow_color = Color(0.35, 0.04, 0.05, 0.7)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0, 2)
	return s

static func apply_button(btn: Button, fill: Color = SKY, lip: Color = SKY_LIP, radius: int = 26, selected: bool = false) -> void:
	if btn == null:
		return
	btn.flat = false
	var normal := button_style(fill, lip, radius, 4, selected)
	var hover := button_style(fill.lightened(0.08), lip, radius, 4, selected)
	var pressed := button_style(fill.darkened(0.08), lip, radius, 4, selected)
	pressed.border_width_bottom = 4
	pressed.shadow_size = 2
	pressed.shadow_offset = Vector2(0, 2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)
	btn.add_theme_stylebox_override("disabled", button_style(Color(0.45, 0.48, 0.54), Color(0.25, 0.27, 0.32), radius, 4, false))
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_outline_color", INK)
	btn.add_theme_constant_override("outline_size", 6)
	_ensure_gloss(btn)
	_ensure_bounce(btn)

static func _ensure_gloss(btn: Button) -> void:
	if btn.has_meta("arcade_gloss"):
		return
	btn.set_meta("arcade_gloss", true)
	var gloss := Panel.new()
	gloss.name = "ArcadeGloss"
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	gloss.offset_left = 12
	gloss.offset_right = -12
	gloss.offset_top = 8
	gloss.offset_bottom = 28
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(1, 1, 1, 0.34)
	gs.set_corner_radius_all(16)
	gloss.add_theme_stylebox_override("panel", gs)
	btn.add_child(gloss)
	btn.move_child(gloss, 0)

static func _ensure_bounce(btn: Button) -> void:
	if btn.has_meta("arcade_bounce"):
		return
	btn.set_meta("arcade_bounce", true)
	btn.resized.connect(func():
		btn.pivot_offset = btn.size * 0.5
	)
	btn.pivot_offset = btn.size * 0.5
	btn.button_down.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.92, 0.92), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(1.06, 1.06), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
