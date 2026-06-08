extends Control
# Lobi: solo / host / katıl + harita seçimi.

const UIStyles = preload("res://UIStyles.gd")

var name_edit: LineEdit
var ip_edit: LineEdit
var map_option: OptionButton
var mode_option: OptionButton
var char_picker_btn: Button       # 🆕 lobide tek buton — bas → popup açılır
var char_picker_popup: CanvasLayer = null
var selected_char_index := 0
var hide_spin: SpinBox
var seek_spin: SpinBox
var status_label: Label
var host_btn: Button
var join_btn: Button
var solo_btn: Button
var server_list_box: VBoxContainer  # 🆕 bulunan sunucular için

func _ready() -> void:
	# Standalone editor build → doğrudan editor sahnesine atla
	if OS.has_feature("editor_only"):
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Eğer bir önceki oyundan multiplayer peer kaldıysa temizle
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	# Önceki yayın/dinleme varsa kapat (Ana Menü'den dönmüş olabiliriz)
	ServerDiscovery.stop_broadcasting()
	ServerDiscovery.stop_listening()
	_build_ui()
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	# LAN sunucu otomatik bulma — listene başla
	ServerDiscovery.start_listening()
	ServerDiscovery.servers_changed.connect(_refresh_server_list)

func _build_ui() -> void:
	# Gradient arka plan (üst gece mavi → alt mor)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec4 top_color : source_color = vec4(0.10, 0.13, 0.22, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.20, 0.08, 0.18, 1.0);
void fragment() { COLOR = mix(top_color, bottom_color, UV.y); }
"""
	sh.shader = shader
	bg.material = sh
	add_child(bg)

	# Kök: tam ekran, içerikleri ölçeklenir VBox
	var root := VBoxContainer.new()
	root.anchor_left = 0.0; root.anchor_right = 1.0
	root.anchor_top = 0.0; root.anchor_bottom = 1.0
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Başlık (üst)
	var top_pad := Control.new(); top_pad.custom_minimum_size = Vector2(0, 18); root.add_child(top_pad)
	var title := Label.new()
	title.text = "🫣 Saklambaç 3D"
	title.add_theme_font_size_override("font_size", 50)
	title.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
	title.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	title.add_theme_constant_override("outline_size", 6)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	# Pulse animasyonu — sürekli loop
	var pulse := create_tween().set_loops()
	pulse.tween_property(title, "modulate", Color(1.15, 1.05, 0.85, 1.0), 1.6)
	pulse.tween_property(title, "modulate", Color(0.85, 0.95, 1.10, 1.0), 1.6)
	var sub := Label.new()
	sub.text = "Wobbly Life × Prop Hunt"
	sub.modulate = Color(1, 1, 1, 0.5)
	sub.add_theme_font_size_override("font_size", 18)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sub)
	root.add_child(_spacer(10))

	# 2 sütun: sol = form, sağ = aksiyon
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(cols)

	var pad_l := Control.new(); pad_l.custom_minimum_size = Vector2(40, 0); cols.add_child(pad_l)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(460, 0)
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(460, 0)
	right.add_theme_constant_override("separation", 10)
	cols.add_child(right)

	var pad_r := Control.new(); pad_r.custom_minimum_size = Vector2(40, 0); cols.add_child(pad_r)

	# Sol sütun: form alanları
	name_edit = LineEdit.new()
	name_edit.text = GameConfig.player_name
	name_edit.custom_minimum_size = Vector2(0, 48)
	name_edit.add_theme_font_size_override("font_size", 20)
	UIStyles.paint_field(name_edit, UIStyles.BLUE)
	left.add_child(_labeled("İsim", name_edit))

	map_option = OptionButton.new()
	map_option.custom_minimum_size = Vector2(0, 48)
	map_option.add_theme_font_size_override("font_size", 20)
	for m in GameConfig.MAPS:
		map_option.add_item(str(m.name))
	UIStyles.paint(map_option, UIStyles.PURPLE)
	left.add_child(_labeled("Harita (host seçer)", map_option))

	mode_option = OptionButton.new()
	mode_option.custom_minimum_size = Vector2(0, 48)
	mode_option.add_theme_font_size_override("font_size", 20)
	for m in GameConfig.MODES:
		mode_option.add_item(str(m.name))
	UIStyles.paint(mode_option, UIStyles.YELLOW)
	left.add_child(_labeled("Oyun Modu", mode_option))

	# Karakter seçim butonu — basınca tam ekran popup açılır
	var current_idx := 0
	for i in GameConfig.CHARACTERS.size():
		if GameConfig.CHARACTERS[i].id == GameConfig.character_id:
			current_idx = i
			break
	selected_char_index = current_idx
	char_picker_btn = Button.new()
	char_picker_btn.custom_minimum_size = Vector2(0, 68)
	char_picker_btn.add_theme_font_size_override("font_size", 20)
	char_picker_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	char_picker_btn.expand_icon = true
	UIStyles.paint(char_picker_btn, UIStyles.BLUE)
	UIStyles.add_press_bounce(char_picker_btn)
	char_picker_btn.pressed.connect(func():
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("click")
		_open_char_picker())
	_update_char_picker_btn()
	left.add_child(_labeled("Karakterin (değiştirmek için bas)", char_picker_btn))

	# Süre ayarları (host seçer, multiplayer'da clients'a senkron)
	var dur_box := HBoxContainer.new()
	dur_box.add_theme_constant_override("separation", 12)
	hide_spin = SpinBox.new()
	hide_spin.min_value = 5; hide_spin.max_value = 60; hide_spin.value = GameConfig.hide_seconds
	hide_spin.custom_minimum_size = Vector2(0, 48)
	hide_spin.add_theme_font_size_override("font_size", 20)
	hide_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyles.paint_field(hide_spin, UIStyles.GREEN)
	seek_spin = SpinBox.new()
	seek_spin.min_value = 20; seek_spin.max_value = 300; seek_spin.value = GameConfig.seek_seconds
	seek_spin.custom_minimum_size = Vector2(0, 48)
	seek_spin.add_theme_font_size_override("font_size", 20)
	seek_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyles.paint_field(seek_spin, UIStyles.RED)
	var hb1 := VBoxContainer.new()
	hb1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l1 := Label.new(); l1.text = "SAKLAN (sn)"; l1.modulate = Color(1,1,1,0.7); hb1.add_child(l1); hb1.add_child(hide_spin)
	var hb2 := VBoxContainer.new()
	hb2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l2 := Label.new(); l2.text = "ARANIYOR (sn)"; l2.modulate = Color(1,1,1,0.7); hb2.add_child(l2); hb2.add_child(seek_spin)
	dur_box.add_child(hb1); dur_box.add_child(hb2)
	left.add_child(dur_box)

	ip_edit = LineEdit.new()
	ip_edit.text = "127.0.0.1"
	ip_edit.custom_minimum_size = Vector2(0, 48)
	ip_edit.add_theme_font_size_override("font_size", 22)
	ip_edit.placeholder_text = "192.168.1.42"
	# PHONE klavyesi: tüm Android cihazlarda rakam + . + * + # gösterir (decimal vs. PHONE)
	ip_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PHONE
	UIStyles.paint_field(ip_edit, UIStyles.ORANGE)
	left.add_child(_labeled("Sunucu IP", ip_edit))

	# Hızlı IP kısayolları (klavye nokta sorunu çıkarırsa)
	var ip_shortcuts := HBoxContainer.new()
	ip_shortcuts.add_theme_constant_override("separation", 6)
	_mk_ip_preset(ip_shortcuts, "🏠 127.0.0.1", "127.0.0.1")
	_mk_ip_preset(ip_shortcuts, "📱 10.0.2.2", "10.0.2.2")
	_mk_ip_preset(ip_shortcuts, "📋 ekle .", ".")
	left.add_child(ip_shortcuts)

	# Sağ sütun: bulunan sunucular + aksiyon butonları + status
	var found_title := Label.new()
	found_title.text = "📡 Yerel ağda bulunan sunucular"
	found_title.add_theme_font_size_override("font_size", 16)
	found_title.add_theme_color_override("font_color", Color(0.7, 1.0, 0.7))
	found_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	found_title.add_theme_constant_override("outline_size", 3)
	right.add_child(found_title)
	server_list_box = VBoxContainer.new()
	server_list_box.add_theme_constant_override("separation", 4)
	server_list_box.custom_minimum_size = Vector2(0, 100)
	right.add_child(server_list_box)
	_refresh_server_list()  # boş başlangıç

	right.add_child(_spacer(8))
	host_btn = _build_action_btn("🏠 Oda Kur (host)", 70, 26, UIStyles.RED, _on_host_pressed)
	right.add_child(host_btn)
	join_btn = _build_action_btn("🚪 Odaya Katıl", 70, 26, UIStyles.BLUE, _on_join_pressed)
	right.add_child(join_btn)
	solo_btn = _build_action_btn("🤖 Tek Oyuncu (AI ebe ile)", 62, 22, UIStyles.GREEN, _on_solo_pressed)
	right.add_child(solo_btn)
	# Harita Tasarlama butonu
	var design_btn := _build_action_btn("🎨 Harita Tasarla", 56, 20, UIStyles.PURPLE, _on_design_pressed)
	right.add_child(design_btn)

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.modulate = Color(1, 0.7, 0.6)
	status_label.add_theme_font_size_override("font_size", 16)
	right.add_child(status_label)

	var hint := Label.new()
	hint.text = "Aynı PC: 127.0.0.1\nYerel ağ: host'un IP'sini gir\nPort: %d" % GameConfig.port
	hint.modulate = Color(1, 1, 1, 0.4)
	hint.add_theme_font_size_override("font_size", 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(hint)
	# Alt boşluk (taşmasın diye)
	root.add_child(_spacer(18))

func _labeled(lbl: String, ctrl: Control) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = lbl
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))   # sıcak sarı
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 3)
	v.add_child(l)
	v.add_child(ctrl)
	return v

func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

func _mk_ip_preset(parent: Control, label: String, value: String) -> void:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 15)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyles.paint(b, UIStyles.GRAY)
	UIStyles.add_press_bounce(b)
	b.pressed.connect(func():
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("click", -6)
		if value == ".":
			# Sadece nokta ekle (klavye sorun çıkardığında)
			ip_edit.text += "."
			ip_edit.caret_column = ip_edit.text.length()
		else:
			ip_edit.text = value
			ip_edit.caret_column = ip_edit.text.length())
	parent.add_child(b)

func _build_action_btn(text: String, height: int, font_size: int, color: int, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", font_size)
	UIStyles.paint(b, color)
	UIStyles.add_press_bounce(b)
	b.pressed.connect(func():
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("click")
		callback.call())
	return b

func _save_name_and_map() -> void:
	GameConfig.player_name = name_edit.text.strip_edges()
	if GameConfig.player_name == "": GameConfig.player_name = "Oyuncu"
	GameConfig.map_id = GameConfig.MAPS[map_option.selected].id
	GameConfig.game_mode = GameConfig.MODES[mode_option.selected].id
	GameConfig.hide_seconds = int(hide_spin.value)
	GameConfig.seek_seconds = int(seek_spin.value)
	if selected_char_index >= 0 and selected_char_index < GameConfig.CHARACTERS.size():
		GameConfig.character_id = GameConfig.CHARACTERS[selected_char_index].id

# Lobi butonunun yazısı/iconu seçili karaktere göre güncellenir
func _update_char_picker_btn() -> void:
	if char_picker_btn == null: return
	var ch = GameConfig.CHARACTERS[selected_char_index]
	char_picker_btn.text = "  %s  ▼" % ch.name
	var img_path: String = "res://assets/characters/mini/Previews/character-%s.png" % ch.id
	if ResourceLoader.exists(img_path):
		char_picker_btn.icon = load(img_path)

# Tam ekran karakter seçim popup'ı (CanvasLayer + karartma + grid)
func _open_char_picker() -> void:
	if char_picker_popup != null: return
	char_picker_popup = CanvasLayer.new()
	char_picker_popup.layer = 100
	add_child(char_picker_popup)

	# Karartılmış arka plan (her yere tıklanırsa kapanır)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventScreenTouch and e.pressed: _close_char_picker()
		elif e is InputEventMouseButton and e.pressed: _close_char_picker())
	char_picker_popup.add_child(dim)

	# Merkez panel (painted)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5; panel.anchor_right = 0.5
	panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
	panel.custom_minimum_size = Vector2(620, 460)
	panel.position = Vector2(-310, -230)
	UIStyles.paint_panel(panel, UIStyles.BLUE, 1.0)
	char_picker_popup.add_child(panel)

	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 24)
	mc.add_theme_constant_override("margin_right", 24)
	mc.add_theme_constant_override("margin_top", 18)
	mc.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(mc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	mc.add_child(vb)

	# Başlık
	var title := Label.new()
	title.text = "🧑‍🎤 Karakterini Seç"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(1, 0.95, 0.5))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	title.add_theme_constant_override("outline_size", 4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	# 4×3 karakter ızgarası (ortalanmış)
	var center_h := HBoxContainer.new()
	center_h.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(center_h)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	center_h.add_child(grid)
	for i in GameConfig.CHARACTERS.size():
		var ch = GameConfig.CHARACTERS[i]
		var btn := TextureButton.new()
		var img_path: String = "res://assets/characters/mini/Previews/character-%s.png" % ch.id
		if ResourceLoader.exists(img_path):
			btn.texture_normal = load(img_path)
		btn.custom_minimum_size = Vector2(110, 110)
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if ch.id == GameConfig.character_id:
			btn.modulate = Color(1, 1, 1, 1)
		else:
			btn.modulate = Color(0.55, 0.55, 0.55, 0.85)
		var captured := i
		btn.pressed.connect(func():
			selected_char_index = captured
			GameConfig.character_id = GameConfig.CHARACTERS[captured].id
			_update_char_picker_btn()
			var sfx := get_node_or_null("/root/SoundFX")
			if sfx: sfx.play("confirm")
			_close_char_picker())
		grid.add_child(btn)

	# Kapat butonu (altta)
	vb.add_child(_spacer(6))
	var close_btn := Button.new()
	close_btn.text = "✕ Kapat"
	close_btn.custom_minimum_size = Vector2(0, 58)
	close_btn.add_theme_font_size_override("font_size", 22)
	UIStyles.paint(close_btn, UIStyles.ORANGE)
	UIStyles.add_press_bounce(close_btn)
	close_btn.pressed.connect(func():
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("click")
		_close_char_picker())
	vb.add_child(close_btn)

func _close_char_picker() -> void:
	if char_picker_popup != null:
		char_picker_popup.queue_free()
		char_picker_popup = null

# Bulunan sunucu listesini yeşil butonlarla yenile
func _refresh_server_list() -> void:
	if not server_list_box: return
	for c in server_list_box.get_children():
		c.queue_free()
	var servers := ServerDiscovery.found_servers
	if servers.is_empty():
		var empty := Label.new()
		empty.text = "(aranıyor... aynı WiFi'da host varsa burada görünür)"
		empty.add_theme_font_size_override("font_size", 13)
		empty.modulate = Color(1, 1, 1, 0.4)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		server_list_box.add_child(empty)
		return
	for ip in servers.keys():
		var s = servers[ip]
		var b := Button.new()
		b.text = "🟢 %s  ·  %s" % [s.get("name", ip), ip]
		b.custom_minimum_size = Vector2(0, 50)
		b.add_theme_font_size_override("font_size", 17)
		UIStyles.paint(b, UIStyles.GREEN)
		UIStyles.add_press_bounce(b)
		var captured_ip: String = ip
		b.pressed.connect(func():
			var sfx := get_node_or_null("/root/SoundFX")
			if sfx: sfx.play("click")
			ip_edit.text = captured_ip
			_on_join_pressed())
		server_list_box.add_child(b)

func _on_solo_pressed() -> void:
	_save_name_and_map()
	GameConfig.is_multiplayer = false
	ServerDiscovery.stop_listening()
	get_tree().change_scene_to_file("res://city.tscn")

func _on_design_pressed() -> void:
	# Harita tasarım moduna geç (Kenney City Builder)
	ServerDiscovery.stop_listening()
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_host_pressed() -> void:
	_save_name_and_map()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(GameConfig.port)
	if err != OK:
		status_label.text = "Sunucu hata: %d (port meşgul mü?)" % err
		return
	multiplayer.multiplayer_peer = peer
	GameConfig.is_multiplayer = true
	# LAN'da yayın başla — diğer telefonlar bu sunucuyu yeşil listede görür
	ServerDiscovery.stop_listening()
	var mode_lbl: String = GameConfig.MODES[mode_option.selected].name
	ServerDiscovery.start_broadcasting("%s · %s" % [GameConfig.player_name, mode_lbl])
	status_label.text = "Sunucu açık, oyuncular bekleniyor..."
	get_tree().change_scene_to_file("res://city.tscn")

func _on_join_pressed() -> void:
	_save_name_and_map()
	var ip := ip_edit.text.strip_edges()
	if ip == "":
		status_label.text = "IP boş"
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, GameConfig.port)
	if err != OK:
		status_label.text = "Bağlantı hata: %d" % err
		return
	multiplayer.multiplayer_peer = peer
	GameConfig.is_multiplayer = true
	ServerDiscovery.stop_listening()
	status_label.text = "Bağlanıyor → %s:%d ..." % [ip, GameConfig.port]
	host_btn.disabled = true; join_btn.disabled = true; solo_btn.disabled = true

func _on_connected_to_server() -> void:
	status_label.text = "Bağlandı, yükleniyor..."
	get_tree().change_scene_to_file("res://city.tscn")

func _on_connection_failed() -> void:
	status_label.text = "Bağlanılamadı"
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer = null
	host_btn.disabled = false; join_btn.disabled = false; solo_btn.disabled = false
