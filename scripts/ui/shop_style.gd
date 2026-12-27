extends RefCounted

static var _display_font: FontVariation
static var _body_font: FontVariation

const GOLD := Color("#F3D078")
const CREAM := Color("#F4E5C8")
const MUTED := Color("#CDBB9D")

static func font(display: bool = false) -> Font:
	if display:
		if _display_font == null:
			_display_font = FontVariation.new()
			_display_font.base_font = load("res://assets/ui/shop/Cinzel.ttf")
			_display_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
			_display_font.fallbacks = [ThemeDB.fallback_font]
		return _display_font
	if _body_font == null:
		_body_font = FontVariation.new()
		_body_font.base_font = load("res://assets/ui/shop/Lato-Bold.ttf")
		_body_font.fallbacks = [ThemeDB.fallback_font]
	return _body_font

static func label(txt: String, fs: int, col: Color = CREAM, centered: bool = false, display: bool = false) -> Label:
	var l := FitLabel.new()
	l.text = txt
	l.base_size = fs
	l.add_theme_font_override("font", font(display))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

class FitLabel extends Label:
	var base_size: int = 24

	func _init() -> void:
		text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		clip_text = true

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
			_fit()

	func _fit() -> void:
		if size.x <= 0 or not clip_text:
			return
		var f := get_theme_font("font")
		var fs := base_size
		while fs > 14 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 2:
			fs -= 1
		if get_theme_font_size("font_size") != fs:
			add_theme_font_size_override("font_size", fs)

static func vbox(sep: int = 0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v

static func hbox(sep: int = 0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h

static func art(tex: Texture2D, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = sz
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t

static func diamond(c: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.72, 0), p + Vector2(0, r), p + Vector2(-r * 0.72, 0)]), col)

static func number(n: int) -> String:
	var s := str(absi(n))
	var result := ""
	while s.length() > 3:
		result = "," + s.substr(s.length() - 3, 3) + result
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + result

class Frame extends Container:
	var body: Control
	var crest: Control
	var overlay: Control
	var kind := "panel"
	var pad := Vector4(16, 12, 16, 12)

	func _init(k: String = "panel", p: Vector4 = Vector4(16, 12, 16, 12)) -> void:
		kind = k
		pad = p
		mouse_filter = Control.MOUSE_FILTER_PASS
		set_meta("arcade_card", true)

	func set_body(c: Control) -> Control:
		body = c
		add_child(c)
		update_minimum_size()
		queue_sort()
		return c

	func add_overlay(c: Control) -> void:
		overlay = c
		add_child(c)
		queue_sort()

	func add_crest(c: Control) -> void:
		crest = c
		add_child(c)
		queue_sort()

	func _get_minimum_size() -> Vector2:
		var padding := Vector2(pad.x + pad.z, pad.y + pad.w)
		if body == null:
			return padding
		return body.get_combined_minimum_size() + padding

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			if is_instance_valid(body):
				fit_child_in_rect(body, Rect2(Vector2(pad.x, pad.y), Vector2(maxf(0, size.x - pad.x - pad.z), maxf(0, size.y - pad.y - pad.w))))
			if is_instance_valid(overlay):
				fit_child_in_rect(overlay, Rect2(Vector2.ZERO, size))
			if is_instance_valid(crest):
				fit_child_in_rect(crest, Rect2(Vector2((size.x - 48.0) * 0.5, -22), Vector2(48, 48)))
		elif what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _shape(inset: float, cut: float) -> PackedVector2Array:
		var l := inset
		var t := inset
		var r := size.x - inset
		var b := size.y - inset
		var c := maxf(3.0, cut - inset * 0.35)
		return PackedVector2Array([Vector2(l+c,t), Vector2(r-c,t), Vector2(r,t+c), Vector2(r,b-c), Vector2(r-c,b), Vector2(l+c,b), Vector2(l,b-c), Vector2(l,t+c)])

	func _fill(points: PackedVector2Array, top: Color, bottom: Color) -> void:
		var colors := PackedColorArray()
		for p in points:
			colors.append(top.lerp(bottom, clampf(p.y / maxf(1.0, size.y), 0.0, 1.0)))
		draw_polygon(points, colors)

	func _line(points: PackedVector2Array, col: Color, width: float) -> void:
		var closed := points.duplicate()
		closed.append(points[0])
		draw_polyline(closed, col, width, true)

	func _diamond(p: Vector2, r: float, col: Color) -> void:
		draw_colored_polygon(PackedVector2Array([p + Vector2(0,-r), p + Vector2(r*0.72,0), p + Vector2(0,r), p + Vector2(-r*0.72,0)]), col)

	func _draw() -> void:
		if size.x < 20 or size.y < 20:
			return
		var top := Color("#302114")
		var bottom := Color("#1C140C")
		var outer := Color("#C89B3C")
		var inner := Color("#6B4E1E")
		var cut := 18.0
		match kind:
			"header":
				top = Color("#1A120B")
				bottom = Color("#1A120B")
				outer = Color("#D4A843")
				inner = Color("#F3D078")
				cut = 27.0
			"equipped":
				top = Color("#51391C")
				bottom = Color("#2A1C0E")
				outer = Color("#FFE08A")
				inner = Color("#C89B3C")
				cut = 20.0
			"modal":
				top = Color("#2B1D12")
				bottom = Color("#1A120B")
				outer = Color("#D4A843")
				inner = Color("#F3D078")
				cut = 27.0
			"locked":
				top = Color("#261C13")
				bottom = Color("#19120C")
				outer = Color("#80602E")
				inner = Color("#49351C")
				cut = 13.0
			"pack":
				top = Color("#382719")
				bottom = Color("#1C140C")
				cut = 20.0
			"essential":
				top = Color("#3A2918")
				bottom = Color("#21170E")
				outer = Color("#A98035")
				cut = 13.0
			"mission":
				top = Color("#2B1E13")
				bottom = Color("#1B130C")
				outer = Color("#70532A")
				inner = Color("#3D2C19")
				cut = 10.0
			"claimable":
				top = Color("#3B2C16")
				bottom = Color("#21180D")
				outer = Color("#C89B3C")
				inner = Color("#6B4E1E")
				cut = 10.0
			"bonus":
				top = Color("#472650")
				bottom = Color("#28152F")
				outer = Color("#D4A843")
				inner = Color("#805A87")
				cut = 13.0
			"panel":
				top = Color(0.145, 0.098, 0.059, 0.96)
				bottom = Color(0.090, 0.059, 0.035, 0.97)

		var shadow := _shape(0, cut)
		for i in range(shadow.size()):
			shadow[i] += Vector2(0, 5)
		draw_colored_polygon(shadow, Color(0.03, 0.015, 0.005, 0.55))
		draw_colored_polygon(_shape(0, cut), Color("#100B06"))
		_fill(_shape(1.5, cut), top, bottom)
		_line(_shape(2, cut), outer, 5.0 if kind == "equipped" else (3.0 if kind != "mission" else 1.5))
		if kind != "mission" and kind != "claimable":
			_line(_shape(8, cut), inner, 1.5)
			draw_line(Vector2(cut+8, 5), Vector2(size.x-cut-8, 5), Color(0.95, 0.78, 0.43, 0.30), 1.5, true)

		if kind in ["header", "panel", "pack", "essential", "bonus", "equipped", "modal", "locked"]:
			var accent := Color("#F3D078") if kind == "header" else Color("#D4A843")
			for sx in [0, 1]:
				for sy in [0, 1]:
					var origin := Vector2(size.x if sx == 1 else 0.0, size.y if sy == 1 else 0.0)
					var dir := Vector2(-1 if sx == 1 else 1, -1 if sy == 1 else 1)
					var p := origin + Vector2(10, 10) * dir
					_diamond(p, 6.0 if kind == "header" else 4.5, accent)
					if kind in ["header", "panel", "pack", "equipped", "modal"]:
						var length := 66.0 if kind == "header" else 30.0
						var curve := PackedVector2Array()
						for j in range(17):
							var u := float(j) / 16.0
							var xx := 17.0 + length * u
							var yy := 13.0 + sin(u * TAU) * 4.0 * (1.0-u)
							curve.append(origin + Vector2(xx, yy) * dir)
						draw_polyline(curve, Color(accent.r, accent.g, accent.b, 0.8), 1.6, true)
						draw_line(origin + Vector2(13, 18)*dir, origin + Vector2(13, 18+length*0.38)*dir, accent, 1.6, true)
						_diamond(origin + Vector2(21+length, 13)*dir, 2.6, accent)
		if kind == "header":
			for side in [0, 1]:
				var cx := 58.0 if side == 0 else size.x - 58.0
				var cy := size.y * 0.5
				var direction := 1.0 if side == 0 else -1.0
				_diamond(Vector2(cx, cy), 17, Color("#D4A843"))
				_diamond(Vector2(cx, cy), 10, Color("#1A120B"))
				_diamond(Vector2(cx, cy), 5, Color("#F3D078"))
				for sign_y in [-1, 1]:
					var pts := PackedVector2Array()
					for j in range(25):
						var u := float(j)/24.0
						var angle := u * PI * 1.65
						var radius := 17.0 * (1.0-u) + 3.0
						pts.append(Vector2(cx + direction*(30.0+cos(angle)*radius), cy + sign_y*(10.0+sin(angle)*radius)))
					draw_polyline(pts, Color("#C89B3C"), 2.0, true)
				draw_line(Vector2(cx+direction*49,cy), Vector2(cx+direction*83,cy), Color("#A77D30"), 1.5, true)

class Crest extends Control:
	var number_text := "1"
	func _init(n: int = 1) -> void:
		number_text = str(n)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var pts := PackedVector2Array([c+Vector2(0,-23),c+Vector2(23,0),c+Vector2(0,23),c+Vector2(-23,0)])
		draw_colored_polygon(pts, Color("#E8C16B"))
		var inside := PackedVector2Array([c+Vector2(0,-18),c+Vector2(18,0),c+Vector2(0,18),c+Vector2(-18,0)])
		draw_colored_polygon(inside, Color("#3B2813"))
		var f: Font = ThemeDB.fallback_font
		var base: Font = load("res://assets/ui/shop/Lato-Bold.ttf")
		if base != null:
			f = base
		var w := f.get_string_size(number_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
		draw_string(f, c + Vector2(-w*0.5, 8), number_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("#FFE5A0"))

class Sun extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(38, 38)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		for i in range(12):
			var a := TAU * float(i) / 12.0
			var d := Vector2(cos(a), sin(a))
			var n := Vector2(-d.y, d.x)
			draw_colored_polygon(PackedVector2Array([c+d*11+n*3.5, c+d*(18.0 if i%2==0 else 15.0), c+d*11-n*3.5]), Color("#E6BB5C"))
		draw_circle(c, 9.5, Color("#F3D078"), true, -1, true)
		draw_circle(c, 5.5, Color("#A87525"), true, -1, true)

static func button_style(kind: String) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	match kind:
		"gold": s.texture = load("res://assets/ui/shop/button_gold.png")
		"gold_pressed": s.texture = load("res://assets/ui/shop/button_gold_pressed.png")
		"green": s.texture = load("res://assets/ui/shop/button_green.png")
		"green_pressed": s.texture = load("res://assets/ui/shop/button_green_pressed.png")
		"purple": s.texture = load("res://assets/ui/shop/button_purple.png")
		"purple_pressed": s.texture = load("res://assets/ui/shop/button_purple_pressed.png")
		"claimed": s.texture = load("res://assets/ui/shop/button_claimed.png")
		_: s.texture = load("res://assets/ui/shop/button_muted.png")
	s.texture_margin_left = 18
	s.texture_margin_right = 18
	s.texture_margin_top = 16
	s.texture_margin_bottom = 20
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 1
	s.content_margin_bottom = 10
	return s

static func button(node_name: String, txt: String, kind: String, height: int = 54, fs: int = 25) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = txt
	b.custom_minimum_size = Vector2(0, height)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.set_meta("arcade_polished", true)
	b.add_theme_font_override("font", font(false))
	b.add_theme_font_size_override("font_size", fs)
	var normal := button_style(kind)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", button_style(kind + "_pressed") if kind == "gold" or kind == "green" or kind == "purple" else normal)
	b.add_theme_stylebox_override("disabled", normal)
	var col := Color("#281806")
	if kind == "green":
		col = Color("#FFFFFF")
		b.add_theme_color_override("font_outline_color", Color("#14551A"))
		b.add_theme_constant_override("outline_size", 5)
	elif kind == "purple":
		col = Color("#FFFFFF")
		b.add_theme_color_override("font_outline_color", Color("#3D185C"))
		b.add_theme_constant_override("outline_size", 4)
	elif kind == "muted":
		col = Color("#B7A58B")
	elif kind == "claimed":
		col = Color("#A99B80")
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(key, col)
	return b

static func add_button_currency(b: Button, txt: String, tex: Texture2D, fs: int = 27) -> void:
	b.text = ""
	b.set_meta("price_text", txt)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -7
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(center)
	var row := hbox(9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(row)
	var l := label(txt, fs, Color("#281806"), true)
	l.add_theme_color_override("font_shadow_color", Color(1, 0.93, 0.65, 0.65))
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.clip_text = false
	row.add_child(l)
	row.add_child(art(tex, Vector2(34, 34)))

static func progress(cur: int, target: int, purple: bool = false) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 17)
	bar.min_value = 0
	bar.max_value = maxi(1, target)
	bar.value = mini(cur, target)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#100C08")
	bg.border_color = Color("#70532A")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#C58AE8") if purple else Color("#E8B94F")
	fill.border_color = Color("#F3D078")
	fill.border_width_top = 2
	fill.set_corner_radius_all(8)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

class HubBar extends Control:
	var is_top := true
	var texture: Texture2D
	func _init(top_mode: bool = true) -> void:
		is_top = top_mode
		mouse_filter = Control.MOUSE_FILTER_STOP if not top_mode else Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if is_top:
			texture = load("res://assets/ui/shop/top_bar_bg.png")
		else:
			texture = load("res://assets/ui/shop/bottom_bar_bg.png")
		resized.connect(queue_redraw)

	func _draw() -> void:
		if texture != null:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)

class DockTile extends Control:
	var active := false:
		set(value):
			active = value
			queue_redraw()
	var texture: Texture2D
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		texture = load("res://assets/ui/shop/active_tab_pedestal.png")
		resized.connect(queue_redraw)

	func _draw() -> void:
		if active and texture != null:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)

class RoundControlButton extends Button:
	var symbol := "plus"
	func _init(sym: String = "plus") -> void:
		symbol = sym
		focus_mode = Control.FOCUS_NONE
		set_meta("arcade_polished",true)
		for state in ["normal","hover","pressed","disabled","focus"]:
			add_theme_stylebox_override(state,StyleBoxEmpty.new())
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func _draw() -> void:
		var c := size*0.5
		var r := minf(size.x,size.y)*0.5-2.0
		draw_circle(c+Vector2(0,2),r,Color("#0D0905"),true,-1,true)
		draw_circle(c,r,Color("#F3D078"),true,-1,true)
		draw_circle(c,r-3,Color("#8E6424"),true,-1,true)
		if symbol == "plus":
			draw_circle(c,r-5,Color("#C99A38") if is_pressed() else Color("#E9BE5D"),true,-1,true)
			draw_line(c+Vector2(-r*0.43,0),c+Vector2(r*0.43,0),Color("#2B1B0B"),4,true)
			draw_line(c+Vector2(0,-r*0.43),c+Vector2(0,r*0.43),Color("#2B1B0B"),4,true)
		else:
			draw_circle(c,r-5,Color("#3D2A16") if is_pressed() else Color("#24180E"),true,-1,true)
			draw_arc(c,r-9,0,TAU,48,Color("#9E742E"),1.5,true)
			var pts := PackedVector2Array()
			for i in range(32):
				var a := TAU*float(i)/32.0
				var rr := r*0.57 if (i%4==0 or i%4==1) else r*0.43
				pts.append(c+Vector2(cos(a),sin(a))*rr)
			draw_colored_polygon(pts,Color("#F3D078"))
			draw_circle(c,r*0.20,Color("#24180E"),true,-1,true)

class ResourceColumn extends Container:
	var pill: Control
	var timer: Label
	func _get_minimum_size() -> Vector2:
		return pill.get_combined_minimum_size() if pill != null else Vector2.ZERO
	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN and pill != null:
			fit_child_in_rect(pill,Rect2(Vector2.ZERO,size))
			if timer != null:
				fit_child_in_rect(timer,Rect2(Vector2((size.x-150.0)*0.5,size.y-1),Vector2(150.0,25)))
