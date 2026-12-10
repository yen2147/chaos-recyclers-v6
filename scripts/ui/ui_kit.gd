extends RefCounted
## Small UI construction helpers + shared theme.

const BG := Color(0.1, 0.08, 0.15, 0.94)
const PANEL := Color(0.17, 0.14, 0.24, 0.96)
const ACCENT := Color(1.0, 0.75, 0.2)
const PROTO_COLORS := {"A": Color(0.25, 0.85, 1.0), "B": Color(1.0, 0.6, 0.15), "C": Color(0.8, 0.4, 1.0)}


static func sb(c: Color, radius := 10, border := 0, bc := Color.BLACK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = bc
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.set_stylebox("normal", "Button", sb(Color(0.25, 0.21, 0.35), 10, 2, Color(0.4, 0.35, 0.55)))
	t.set_stylebox("hover", "Button", sb(Color(0.35, 0.29, 0.5), 10, 2, ACCENT))
	t.set_stylebox("pressed", "Button", sb(Color(0.5, 0.38, 0.15), 10, 2, ACCENT))
	t.set_stylebox("focus", "Button", sb(Color(0, 0, 0, 0), 10, 2, ACCENT))
	t.set_stylebox("disabled", "Button", sb(Color(0.2, 0.2, 0.22), 10))
	t.set_color("font_color", "Button", Color(0.97, 0.95, 1.0))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_stylebox("panel", "PanelContainer", sb(PANEL, 14, 2, Color(0.35, 0.3, 0.5)))
	t.set_color("font_color", "Label", Color(0.95, 0.93, 1.0))
	t.set_color("font_outline_color", "Label", Color(0.05, 0.03, 0.08))
	t.set_constant("outline_size", "Label", 4)
	t.set_stylebox("normal", "LineEdit", sb(Color(0.12, 0.1, 0.18), 8, 2, Color(0.4, 0.35, 0.55)))
	t.set_stylebox("normal", "OptionButton", sb(Color(0.25, 0.21, 0.35), 10, 2, Color(0.4, 0.35, 0.55)))
	t.set_stylebox("hover", "OptionButton", sb(Color(0.35, 0.29, 0.5), 10, 2, ACCENT))
	return t


static func label(text: String, size := 20, color := Color(0.95, 0.93, 1.0), align := HORIZONTAL_ALIGNMENT_LEFT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, cb: Callable, size := 20, min_w := 0) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	if min_w > 0:
		b.custom_minimum_size.x = min_w
	b.custom_minimum_size.y = 48
	b.pressed.connect(func(): Sfx.play("ui", -8.0))
	b.pressed.connect(cb)
	return b


static func full_rect(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func dim_bg(alpha := 0.75) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.05, 0.03, 0.08, alpha)
	full_rect(r)
	return r
