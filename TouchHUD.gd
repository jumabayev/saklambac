extends Control
# Android dokunmatik HUD — ekrana hizalı, taşmayan layout.
# Sol yarı: dinamik sanal joystick.  Sağ yarı: kamera bakış.  Sağ alt: aksiyon grid (2×3).

const UIStyles = preload("res://UIStyles.gd")

signal jump_pressed
signal punch_pressed
signal pickup_pressed
signal disguise_pressed
signal catch_pressed
signal vehicle_pressed
signal run_toggled(active: bool)

var move_output := Vector2.ZERO
var look_delta := Vector2.ZERO
var run_held := false

var joy_touch := -1
var joy_center := Vector2.ZERO  # joystick_area local
var joy_knob := Vector2.ZERO
var look_touch := -1
var look_last := Vector2.ZERO

const JOY_R := 150.0
const KNOB_R := 60.0
const BTN_W := 130.0
const BTN_H := 100.0
const BTN_GAP := 10.0

var joystick_area: Control
var look_area: Control
var btn_grid: GridContainer

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # çocuklar yönetir

	# 1) Sol yarı: joystick alanı (Control.draw için override)
	joystick_area = Control.new()
	joystick_area.mouse_filter = Control.MOUSE_FILTER_STOP
	joystick_area.anchor_left = 0.0; joystick_area.anchor_right = 0.5
	joystick_area.anchor_top = 0.0; joystick_area.anchor_bottom = 1.0
	joystick_area.gui_input.connect(_on_joystick_input)
	joystick_area.draw.connect(_draw_joystick)
	add_child(joystick_area)

	# 2) Sağ yarı: bakış (drag) alanı
	look_area = Control.new()
	look_area.mouse_filter = Control.MOUSE_FILTER_STOP
	look_area.anchor_left = 0.5; look_area.anchor_right = 1.0
	look_area.anchor_top = 0.0; look_area.anchor_bottom = 1.0
	look_area.gui_input.connect(_on_look_input)
	add_child(look_area)

	# 3) Sağ alt: 4 sütun × 2 satır — 7 aksiyon butonu için (ARAÇ dahil)
	btn_grid = GridContainer.new()
	btn_grid.columns = 4
	btn_grid.add_theme_constant_override("h_separation", int(BTN_GAP))
	btn_grid.add_theme_constant_override("v_separation", int(BTN_GAP))
	btn_grid.anchor_left = 1.0; btn_grid.anchor_right = 1.0
	btn_grid.anchor_top = 1.0; btn_grid.anchor_bottom = 1.0
	var grid_w: float = 4.0 * BTN_W + 3.0 * BTN_GAP
	var grid_h: float = 2.0 * BTN_H + 1.0 * BTN_GAP
	btn_grid.offset_left = -grid_w - 12.0
	btn_grid.offset_top = -grid_h - 12.0
	btn_grid.offset_right = -12.0
	btn_grid.offset_bottom = -12.0
	add_child(btn_grid)

	_mk_icon_btn("🦘", "ZIPLA",   UIStyles.YELLOW, func(): jump_pressed.emit())
	_mk_icon_btn("🌳", "SAKLAN",  UIStyles.GREEN,  func(): disguise_pressed.emit())
	_mk_icon_btn("🥊", "YUMRUK",  UIStyles.RED,    func(): punch_pressed.emit())
	_mk_icon_btn("🎯", "YAKALA",  UIStyles.BLUE,   func(): catch_pressed.emit())
	_mk_icon_btn("🎒", "TAŞI/AT", UIStyles.PURPLE, func(): pickup_pressed.emit())
	_mk_run_toggle(UIStyles.ORANGE)
	_mk_icon_btn("🚗", "ARAÇ",   UIStyles.BLUE,   func(): vehicle_pressed.emit())

func _mk_icon_btn(icon: String, action: String, color: int, fn: Callable) -> void:
	var b := Button.new()
	b.text = ""
	b.custom_minimum_size = Vector2(BTN_W, BTN_H)
	UIStyles.paint(b, color)
	UIStyles.add_press_bounce(b)
	_add_icon_label(b, icon, action)
	b.pressed.connect(func():
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("click", -6)
		fn.call())
	btn_grid.add_child(b)

func _mk_run_toggle(color: int) -> void:
	var b := Button.new()
	b.text = ""
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(BTN_W, BTN_H)
	UIStyles.paint(b, color)
	UIStyles.add_press_bounce(b)
	_add_icon_label(b, "🏃", "KOŞ")
	b.toggled.connect(func(on: bool):
		run_held = on
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("click", -6)
		run_toggled.emit(on))
	btn_grid.add_child(b)

# Buton içine büyük emoji ikon + altta aksiyon adı ekler
func _add_icon_label(b: Button, icon: String, action: String) -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	b.add_child(vb)
	var icon_lbl := Label.new()
	icon_lbl.text = icon
	icon_lbl.add_theme_font_size_override("font_size", 40)
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(icon_lbl)
	var act_lbl := Label.new()
	act_lbl.text = action
	act_lbl.add_theme_font_size_override("font_size", 15)
	act_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	act_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	act_lbl.add_theme_constant_override("outline_size", 3)
	act_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	act_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(act_lbl)

# ── Sol yarı: joystick ────────────────────────────────────────
func _on_joystick_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if joy_touch < 0:
				joy_touch = event.index
				joy_center = event.position
				joy_knob = event.position
				joystick_area.queue_redraw()
		elif event.index == joy_touch:
			joy_touch = -1
			move_output = Vector2.ZERO
			joystick_area.queue_redraw()
	elif event is InputEventScreenDrag and event.index == joy_touch:
		var d: Vector2 = event.position - joy_center
		if d.length() > JOY_R:
			d = d.normalized() * JOY_R
		joy_knob = joy_center + d
		move_output = d / JOY_R
		joystick_area.queue_redraw()

func _draw_joystick() -> void:
	if joy_touch < 0: return
	joystick_area.draw_circle(joy_center, JOY_R, Color(1, 1, 1, 0.18))
	joystick_area.draw_circle(joy_center, JOY_R, Color(1, 1, 1, 0.35), false, 2.0)
	joystick_area.draw_circle(joy_knob, KNOB_R, Color(1, 1, 1, 0.55))
	joystick_area.draw_circle(joy_knob, KNOB_R, Color(0, 0, 0, 0.4), false, 1.5)

# ── Sağ yarı: kamera bakış ────────────────────────────────────
func _on_look_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if look_touch < 0:
				look_touch = event.index
				look_last = event.position
		elif event.index == look_touch:
			look_touch = -1
	elif event is InputEventScreenDrag and event.index == look_touch:
		look_delta += event.position - look_last
		look_last = event.position

func consume_look_delta() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d
