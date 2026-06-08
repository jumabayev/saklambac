extends Node
# Harita editörü HUD'u: mod butonları (Yap/Sil/Sadece Bak), kaydet, lobi.
# builder.gd `current_mode` değerini bizden okur ve ona göre davranır.

const UIStyles = preload("res://UIStyles.gd")

var info_label: Label
var current_mode := "place"  # "place" | "delete" | "select"
var place_btn: Button
var delete_btn: Button
var select_btn: Button
var mode_label: Label

func _ready() -> void:
	await get_tree().process_frame
	_build_hud()
	_update_mode_buttons()

func _build_hud() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 50
	add_child(cl)

	# Üst aksiyon bandı
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.position = Vector2(16, 16)
	cl.add_child(top)

	# Standalone editor'de "Çıkış", game içi editor'de "← Lobi"
	if OS.has_feature("editor_only"):
		_add_painted_btn(top, "🚪 Çıkış",       UIStyles.ORANGE, 130, 56, 18, _on_quit)
	else:
		_add_painted_btn(top, "← Lobi",         UIStyles.ORANGE, 130, 56, 18, _on_back)
	_add_painted_btn(top, "💾 Kaydet",       UIStyles.GREEN,  160, 56, 19, _on_save)
	_add_painted_btn(top, "🗺️ Hazır Harita",  UIStyles.BLUE,   180, 56, 17, _on_open_templates)
	_add_painted_btn(top, "📂 Örnek Yükle",  UIStyles.PURPLE, 170, 56, 17, _on_load_sample)
	_add_painted_btn(top, "🗑️ Hepsini Sil",  UIStyles.RED,    160, 56, 17, _on_clear)

	# Mod butonları (toolbar)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	mode_row.position = Vector2(16, 84)
	cl.add_child(mode_row)

	mode_label = Label.new()
	mode_label.text = "Mod:"
	mode_label.add_theme_font_size_override("font_size", 18)
	mode_label.add_theme_color_override("font_color", Color(1, 0.95, 0.5))
	mode_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	mode_label.add_theme_constant_override("outline_size", 3)
	mode_row.add_child(mode_label)

	place_btn = _mk_mode_btn("➕ YAP", "place", UIStyles.GREEN)
	mode_row.add_child(place_btn)
	delete_btn = _mk_mode_btn("❌ SİL", "delete", UIStyles.RED)
	mode_row.add_child(delete_btn)
	select_btn = _mk_mode_btn("👆 SADECE BAK (ESC)", "select", UIStyles.GRAY)
	mode_row.add_child(select_btn)

	# Talimat
	info_label = Label.new()
	info_label.position = Vector2(16, 148)
	info_label.text = "🎨 Mahalleni tasarla → 💾 Kaydet → Lobi'de '✏️ Özel Harita' seç"
	info_label.add_theme_font_size_override("font_size", 16)
	info_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	info_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	info_label.add_theme_constant_override("outline_size", 4)
	cl.add_child(info_label)

	_build_asset_palette(cl)

# ─── Asset Palette (alt bant: resimli grid, kaydırılabilir kategori sekmeleri) ───
const THUMB_SIZE := Vector2(86, 86)
const PALETTE_HEIGHT := 220
var palette_panel: PanelContainer
var palette_grid: GridContainer
var palette_grid_scroll: ScrollContainer
var palette_tabs_scroll: ScrollContainer
var palette_tabs: HBoxContainer
var palette_category := "Hepsi"

func _build_asset_palette(cl: CanvasLayer) -> void:
	# Ekranın altına sabit bant (sığar, geniştir)
	palette_panel = PanelContainer.new()
	palette_panel.anchor_left = 0.0; palette_panel.anchor_right = 1.0
	palette_panel.anchor_top = 1.0; palette_panel.anchor_bottom = 1.0
	palette_panel.offset_left = 16; palette_panel.offset_right = -16
	palette_panel.offset_top = -PALETTE_HEIGHT - 16
	palette_panel.offset_bottom = -16
	UIStyles.paint_panel(palette_panel, UIStyles.PURPLE, 0.94)
	cl.add_child(palette_panel)

	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 10)
	mc.add_theme_constant_override("margin_right", 10)
	mc.add_theme_constant_override("margin_top", 6)
	mc.add_theme_constant_override("margin_bottom", 6)
	palette_panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	mc.add_child(vb)

	# Üst satır: başlık + kategori sekmeleri (yatay kaydırılabilir)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)
	var title := Label.new()
	title.text = "📦 Asset Kütüphanesi"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1, 0.95, 0.5))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("outline_size", 3)
	top.add_child(title)
	palette_tabs_scroll = ScrollContainer.new()
	palette_tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	palette_tabs_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_tabs_scroll.custom_minimum_size = Vector2(0, 38)
	top.add_child(palette_tabs_scroll)
	palette_tabs = HBoxContainer.new()
	palette_tabs.add_theme_constant_override("separation", 4)
	palette_tabs_scroll.add_child(palette_tabs)

	# Alt: resimli grid (yatay scroll)
	palette_grid_scroll = ScrollContainer.new()
	palette_grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette_grid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(palette_grid_scroll)
	palette_grid = GridContainer.new()
	palette_grid.columns = 999  # tek satır, yatay scroll
	palette_grid.add_theme_constant_override("h_separation", 6)
	palette_grid.add_theme_constant_override("v_separation", 6)
	palette_grid_scroll.add_child(palette_grid)

	call_deferred("_populate_palette")

func _populate_palette() -> void:
	var builder := get_parent().get_node_or_null("Builder")
	if builder == null:
		push_warning("[Palette] Builder bulunamadı")
		return
	var categories: Array[String] = ["Hepsi", "Kenney City"]
	# Önce DirAccess ile kategori klasörlerini ara
	var lib := DirAccess.open("res://models/library")
	if lib:
		lib.list_dir_begin()
		while true:
			var entry := lib.get_next()
			if entry == "": break
			if lib.current_is_dir() and not entry.begins_with("."):
				categories.append(entry.capitalize())
		lib.list_dir_end()
	# Fallback: builder.structures'tan yolu çıkararak kategori adlarını topla
	if categories.size() <= 2:
		var seen: Dictionary = {}
		for st in builder.structures:
			if st == null or st.model == null: continue
			var p: String = st.model.resource_path
			if p.begins_with("res://models/library/"):
				var rest := p.substr("res://models/library/".length())
				var cat := rest.get_slice("/", 0)
				if cat != "" and not seen.has(cat):
					seen[cat] = true
					categories.append(cat.capitalize())
	print("[Palette] %d yapı, %d kategori" % [builder.structures.size(), categories.size()])
	for cat in categories:
		var btn := Button.new()
		btn.text = cat
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_size_override("font_size", 13)
		UIStyles.paint(btn, UIStyles.BLUE if cat == palette_category else UIStyles.GRAY)
		var captured_cat: String = cat
		btn.pressed.connect(func(): _set_palette_category(captured_cat))
		palette_tabs.add_child(btn)
	_refresh_palette_list()

func _set_palette_category(cat: String) -> void:
	palette_category = cat
	for child in palette_tabs.get_children():
		if child is Button:
			UIStyles.paint(child, UIStyles.BLUE if child.text == cat else UIStyles.GRAY)
	_refresh_palette_list()

func _refresh_palette_list() -> void:
	for c in palette_grid.get_children():
		palette_grid.remove_child(c); c.queue_free()
	var builder := get_parent().get_node_or_null("Builder")
	if builder == null: return
	for i in builder.structures.size():
		var st = builder.structures[i]
		if st == null or st.model == null: continue
		var path: String = st.model.resource_path
		var include := false
		match palette_category:
			"Hepsi":
				include = true
			"Kenney City":
				include = path.begins_with("res://models/") and not path.begins_with("res://models/library/") and not path.begins_with("res://models/vehicles/")
			_:
				include = path.to_lower().contains("library/" + palette_category.to_lower())
		if not include: continue
		palette_grid.add_child(_make_asset_tile(i, path))

func _make_asset_tile(idx: int, model_path: String) -> Control:
	var name := model_path.get_file().get_basename()
	# Önizleme resmi yolu: aynı dizinde "<name>.png" veya "<name>_NE.png"
	var dir := model_path.get_base_dir()
	var preview_path := ""
	var candidates := [
		"%s/%s.png" % [dir, name],
		"%s/%s_NE.png" % [dir, name],
		"%s/Isometric/%s_NE.png" % [dir, name],
		"%s/Previews/%s.png" % [dir, name],
	]
	for p in candidates:
		if ResourceLoader.exists(p):
			preview_path = p
			break

	var builder := get_parent().get_node_or_null("Builder")
	var selected: bool = builder != null and idx == builder.index
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(THUMB_SIZE.x + 12, THUMB_SIZE.y + 32)
	UIStyles.paint_panel(box, UIStyles.GREEN if selected else UIStyles.GRAY, 0.85)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	box.add_child(vb)

	var thumb := TextureRect.new()
	thumb.custom_minimum_size = THUMB_SIZE
	thumb.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if preview_path != "":
		thumb.texture = load(preview_path)
	vb.add_child(thumb)

	var lbl := Label.new()
	lbl.text = name.substr(0, 14)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	vb.add_child(lbl)

	# Tıklanabilir buton overlay
	var btn := Button.new()
	btn.flat = true
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.pressed.connect(func(): _select_structure(idx))
	box.add_child(btn)
	return box

func _select_structure(idx: int) -> void:
	var builder := get_parent().get_node_or_null("Builder")
	if builder == null: return
	builder.index = idx
	builder.update_structure()
	current_mode = "place"
	_update_mode_buttons()
	_refresh_palette_list()
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("click", -10)

func _add_painted_btn(parent: Control, text: String, color: int, w: int, h: int, fs: int, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", fs)
	UIStyles.paint(b, color)
	UIStyles.add_press_bounce(b)
	b.pressed.connect(cb)
	parent.add_child(b)

func _mk_mode_btn(text: String, mode: String, color: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 17)
	UIStyles.paint(b, color)
	UIStyles.add_press_bounce(b)
	b.pressed.connect(func(): _set_mode(mode))
	return b

func _set_mode(mode: String) -> void:
	current_mode = mode
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("click", -6)
	_update_mode_buttons()
	match mode:
		"place":
			_flash("➕ YAP modunda — sol tık ile yapı koy, E/Q ile değiştir", Color(0.4, 1.0, 0.5))
		"delete":
			_flash("❌ SİL modunda — sol tık ile yapıyı kaldır", Color(1.0, 0.5, 0.5))
		"select":
			_flash("👆 SADECE BAK — sadece kamera, hiçbir şey değiştirme", Color(0.7, 0.7, 0.7))

func _update_mode_buttons() -> void:
	# Seçili olan parlak, diğerleri solgun
	for btn in [place_btn, delete_btn, select_btn]:
		if btn == null: continue
		var btn_mode := "place"
		if btn == delete_btn: btn_mode = "delete"
		elif btn == select_btn: btn_mode = "select"
		btn.modulate = Color(1, 1, 1) if btn_mode == current_mode else Color(0.55, 0.55, 0.55, 0.85)

func _input(event: InputEvent) -> void:
	# ESC → Sadece Bak modu
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_set_mode("select")

func _on_back() -> void:
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("click")
	get_tree().change_scene_to_file("res://lobby.tscn")

func _on_quit() -> void:
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("click")
	get_tree().quit()

func _on_save() -> void:
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("confirm")
	var builder := get_parent().get_node_or_null("Builder")
	var gridmap := get_parent().get_node_or_null("GridMap")
	if builder == null or gridmap == null:
		_flash("⚠️ Builder/GridMap bulunamadı", Color(1, 0.5, 0.5))
		return
	var DataStructureClass = load("res://scripts/data_structure.gd")
	builder.map.structures.clear()
	for cell in gridmap.get_used_cells():
		var ds = DataStructureClass.new()
		ds.position = Vector2i(cell.x, cell.z)
		ds.orientation = gridmap.get_cell_item_orientation(cell)
		ds.structure = gridmap.get_cell_item(cell)
		builder.map.structures.append(ds)
	var err := ResourceSaver.save(builder.map, "user://map.res")
	if err == OK:
		_flash("💾 KAYDEDİLDİ! %d yapı. Lobi → '✏️ Özel Harita' seç" % builder.map.structures.size(), Color(0.4, 1.0, 0.5))
	else:
		_flash("❌ Kaydetme hatası: %d" % err, Color(1, 0.5, 0.5))

var templates_popup: CanvasLayer = null

func _on_open_templates() -> void:
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("click")
	if templates_popup != null: return
	templates_popup = CanvasLayer.new()
	templates_popup.layer = 100
	add_child(templates_popup)
	# Karartılmış BG
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed: _close_templates())
	templates_popup.add_child(dim)
	# Merkez panel
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5; panel.anchor_right = 0.5
	panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
	panel.custom_minimum_size = Vector2(500, 520)
	panel.position = Vector2(-250, -260)
	UIStyles.paint_panel(panel, UIStyles.BLUE, 1.0)
	templates_popup.add_child(panel)
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 24)
	mc.add_theme_constant_override("margin_right", 24)
	mc.add_theme_constant_override("margin_top", 18)
	mc.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(mc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	mc.add_child(vb)
	var title := Label.new()
	title.text = "🗺️ Hazır Harita Şablonu"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1, 0.95, 0.5))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("outline_size", 4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := Label.new()
	sub.text = "Bir şablon seç (mevcut harita silinir)"
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	# 6 şablon butonu
	var TPLS = load("res://MapTemplates.gd").TEMPLATES
	var colors := [UIStyles.RED, UIStyles.BLUE, UIStyles.GREEN, UIStyles.YELLOW, UIStyles.PURPLE, UIStyles.ORANGE]
	for i in TPLS.size():
		var t = TPLS[i]
		var b := Button.new()
		b.text = "  " + t.name
		b.custom_minimum_size = Vector2(0, 56)
		b.add_theme_font_size_override("font_size", 20)
		UIStyles.paint(b, colors[i % colors.size()])
		UIStyles.add_press_bounce(b)
		var captured: String = t.id
		var captured_name: String = t.name
		b.pressed.connect(func():
			_load_template(captured, captured_name))
		vb.add_child(b)
	# Kapat
	var close := Button.new()
	close.text = "✕ Kapat"
	close.custom_minimum_size = Vector2(0, 50)
	close.add_theme_font_size_override("font_size", 20)
	UIStyles.paint(close, UIStyles.GRAY)
	UIStyles.add_press_bounce(close)
	close.pressed.connect(_close_templates)
	vb.add_child(close)

func _close_templates() -> void:
	if templates_popup:
		templates_popup.queue_free()
		templates_popup = null

func _load_template(tpl_id: String, tpl_name: String) -> void:
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("confirm")
	var gridmap := get_parent().get_node_or_null("GridMap")
	if gridmap == null:
		_close_templates(); return
	var cells = load("res://MapTemplates.gd").generate(tpl_id)
	gridmap.clear()
	for c in cells:
		gridmap.set_cell_item(Vector3i(c[0], 0, c[1]), c[2], c[3])
	_close_templates()
	_flash("✓ %s yüklendi (%d yapı). Düzenle → 💾 Kaydet" % [tpl_name, cells.size()], Color(0.4, 1.0, 0.5))

func _on_load_sample() -> void:
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("click")
	var builder := get_parent().get_node_or_null("Builder")
	var gridmap := get_parent().get_node_or_null("GridMap")
	if builder == null or gridmap == null: return
	gridmap.clear()
	var m = ResourceLoader.load("res://sample map/map.res")
	if m:
		for cell in m.structures:
			gridmap.set_cell_item(Vector3i(cell.position.x, 0, cell.position.y), cell.structure, cell.orientation)
		builder.map = m
		_flash("📂 Örnek harita yüklendi — düzenle ve kaydet!", Color(0.5, 0.85, 1))

func _on_clear() -> void:
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("click")
	var gridmap := get_parent().get_node_or_null("GridMap")
	if gridmap:
		gridmap.clear()
		_flash("🗑️ Harita boşaltıldı — sıfırdan başla", Color(1, 0.85, 0.4))

func _flash(text: String, color: Color) -> void:
	if info_label == null: return
	info_label.text = text
	info_label.modulate = color
	get_tree().create_timer(4.5).timeout.connect(func():
		if info_label:
			info_label.modulate = Color(1, 1, 1, 0.9)
			info_label.text = "Mod: %s · Mouse tekerlek: zoom · WASD: kamera · E/Q: yapı değiştir" % current_mode.to_upper())
