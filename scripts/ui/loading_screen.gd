class_name LoadingScreen
extends CanvasLayer

signal loading_finished

const TIPS := [
	"Aim for lower pillars to topple the whole ribat!",
	"Earn Dinar coins to upgrade your cannon and unlock new shells!",
	"Boss commanders appear every 10th level. Capture their Wanted card!",
	"Wooden scaffolding snaps faster than stone. Hit the supports!",
]

var art_index: int = 0
var _elapsed: float = 0.0
var _duration: float = 1.6
var _ready_to_continue: bool = false
var _finished: bool = false
var _fill: ColorRect
var _pct: Label
var _tip: Label
var _hint: Label
var _bar_w: float = 860.0

func _ready() -> void:
	layer = 55
	art_index = randi() % 3
	_build()

func _build() -> void:
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture = AssetLoader.load_texture(["loading_screen_%d" % (art_index + 1)], "ui")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 48
	panel.offset_right = -48
	panel.offset_top = -340
	panel.offset_bottom = -70
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.16, 0.11, 0.07, 0.82)
	st.border_color = Color(0.86, 0.66, 0.24)
	st.set_border_width_all(4)
	st.set_corner_radius_all(28)
	st.content_margin_left = 28
	st.content_margin_right = 28
	st.content_margin_top = 18
	st.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", st)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "LOADING..."
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	title.add_theme_color_override("font_outline_color", Color(0.10, 0.07, 0.04))
	title.add_theme_constant_override("outline_size", 6)
	vb.add_child(title)

	var bar_bg := Panel.new()
	bar_bg.custom_minimum_size = Vector2(_bar_w, 42)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.08, 0.06, 0.04, 0.95)
	bs.border_color = Color(0.92, 0.74, 0.30)
	bs.set_border_width_all(3)
	bs.set_corner_radius_all(18)
	bar_bg.add_theme_stylebox_override("panel", bs)
	vb.add_child(bar_bg)

	_fill = ColorRect.new()
	_fill.color = Color(0.96, 0.72, 0.18, 1.0)
	_fill.position = Vector2(6, 6)
	_fill.size = Vector2(0, 30)
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_fill)

	_pct = Label.new()
	_pct.text = "0%"
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pct.add_theme_font_size_override("font_size", 26)
	_pct.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	vb.add_child(_pct)

	_tip = Label.new()
	_tip.text = TIPS[randi() % TIPS.size()]
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	_tip.add_theme_font_size_override("font_size", 24)
	_tip.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78))
	vb.add_child(_tip)

	_hint = Label.new()
	_hint.text = ""
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 22)
	_hint.add_theme_color_override("font_color", Color(1.0, 0.86, 0.40))
	vb.add_child(_hint)

func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	var p := clampf(_elapsed / _duration, 0.0, 1.0)
	_fill.size.x = (_bar_w - 12.0) * p
	_pct.text = "%d%%" % int(round(p * 100.0))
	if p >= 1.0 and not _ready_to_continue:
		_ready_to_continue = true
		_hint.text = "TAP TO CONTINUE"
	if _ready_to_continue and _elapsed >= _duration + 0.85:
		_finish()

func _input(event: InputEvent) -> void:
	if _finished or not _ready_to_continue:
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		_finish()
		get_viewport().set_input_as_handled()

func _finish() -> void:
	if _finished:
		return
	_finished = true
	loading_finished.emit()
	queue_free()
