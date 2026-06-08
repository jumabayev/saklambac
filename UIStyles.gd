class_name UIStyles
extends RefCounted
# Animasyon tarzı yağlı boya buton stilleri — yuvarlatılmış köşeler + alt çerçeve + gölge.
# Kullanım: UIStyles.paint(btn, 0xE74C3C)

const RED    := 0xE74C3C   # host / iptal
const BLUE   := 0x3498DB   # katıl
const GREEN  := 0x2ECC71   # solo / başlat
const YELLOW := 0xF1C40F   # önemli / start
const PURPLE := 0x9B59B6   # özel
const ORANGE := 0xE67E22   # ana menü / geri
const GRAY   := 0x7F8C8D   # nötr

static func paint(btn: Button, color_hex: int = ORANGE) -> void:
	# RGB (0xRRGGBB) → RGBA + tam opak (0xRRGGBBFF)
	var c := Color.hex((color_hex << 8) | 0xFF)
	var bright := c.lightened(0.15)
	var darker := c.darkened(0.30)
	var darkest := c.darkened(0.55)

	# Normal: kalın alt çerçeve = yağlı boya / 3D hissi
	var n := StyleBoxFlat.new()
	n.bg_color = c
	for cr in ["corner_radius_top_left", "corner_radius_top_right",
			   "corner_radius_bottom_left", "corner_radius_bottom_right"]:
		n.set(cr, 14)
	n.border_width_bottom = 6
	n.border_color = darker
	n.shadow_color = Color(0, 0, 0, 0.35)
	n.shadow_size = 4
	n.shadow_offset = Vector2(0, 3)
	n.content_margin_left = 16
	n.content_margin_right = 16
	n.content_margin_top = 8
	n.content_margin_bottom = 12   # alt border'ı dengele

	# Hover: hafif aydınlık
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = bright

	# Pressed: gömük → üst border kalın, alt sıfır
	var p := StyleBoxFlat.new()
	p.bg_color = darker
	for cr in ["corner_radius_top_left", "corner_radius_top_right",
			   "corner_radius_bottom_left", "corner_radius_bottom_right"]:
		p.set(cr, 14)
	p.border_width_top = 6
	p.border_color = darkest
	p.content_margin_left = 16
	p.content_margin_right = 16
	p.content_margin_top = 14
	p.content_margin_bottom = 6

	# Disabled
	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = c.darkened(0.5)
	d.border_color = c.darkened(0.7)

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", n)
	btn.add_theme_stylebox_override("disabled", d)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 0.85))
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	btn.add_theme_constant_override("outline_size", 4)

# LineEdit, SpinBox gibi giriş alanlarına yağlı boya stili
static func paint_field(ctrl: Control, color_hex: int = GRAY) -> void:
	var c := Color.hex((color_hex << 8) | 0xFF)
	var dark := c.darkened(0.40)

	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.95, 0.95, 0.92, 1.0)  # krem zemin
	for cr in ["corner_radius_top_left", "corner_radius_top_right",
			   "corner_radius_bottom_left", "corner_radius_bottom_right"]:
		n.set(cr, 10)
	n.border_width_left = 2
	n.border_width_right = 2
	n.border_width_top = 2
	n.border_width_bottom = 4
	n.border_color = dark
	n.shadow_color = Color(0, 0, 0, 0.18)
	n.shadow_size = 3
	n.shadow_offset = Vector2(0, 2)
	n.content_margin_left = 12
	n.content_margin_right = 12
	n.content_margin_top = 6
	n.content_margin_bottom = 8

	var focused := n.duplicate() as StyleBoxFlat
	focused.border_color = c
	focused.border_width_bottom = 5

	ctrl.add_theme_stylebox_override("normal", n)
	ctrl.add_theme_stylebox_override("focus", focused)
	if ctrl is SpinBox:
		# SpinBox: iç LineEdit'i de boya
		(ctrl as SpinBox).get_line_edit().add_theme_stylebox_override("normal", n)
		(ctrl as SpinBox).get_line_edit().add_theme_stylebox_override("focus", focused)
		(ctrl as SpinBox).get_line_edit().add_theme_color_override("font_color", Color(0.15, 0.15, 0.18))
	ctrl.add_theme_color_override("font_color", Color(0.15, 0.15, 0.18))
	ctrl.add_theme_color_override("font_uneditable_color", Color(0.5, 0.5, 0.5))
	ctrl.add_theme_color_override("caret_color", c)

# PanelContainer / HUD chip için yağlı boya arka plan
static func paint_panel(panel: PanelContainer, color_hex: int = ORANGE, alpha: float = 0.85) -> void:
	var c := Color.hex((color_hex << 8) | 0xFF)
	c.a = alpha
	var s := StyleBoxFlat.new()
	s.bg_color = c
	for cr in ["corner_radius_top_left", "corner_radius_top_right",
			   "corner_radius_bottom_left", "corner_radius_bottom_right"]:
		s.set(cr, 12)
	s.border_width_bottom = 4
	s.border_color = c.darkened(0.3)
	s.shadow_color = Color(0, 0, 0, 0.3)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0, 2)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", s)

# Label stilini "chip" yapar — PanelContainer'a sarar
static func chip(text: String, color_hex: int = GRAY, font_size: int = 20) -> PanelContainer:
	var p := PanelContainer.new()
	paint_panel(p, color_hex)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 3)
	p.add_child(l)
	return p

# Butona pulse/bounce animasyon ekler (basıldığında scale)
static func add_press_bounce(btn: Button) -> void:
	btn.button_down.connect(func():
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.93, 0.93), 0.08)
		tw.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.12))
