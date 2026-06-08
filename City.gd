extends Node3D
# Faz 3-6: Dünya + saklambaç + (solo bot VEYA multiplayer).

const UIStyles = preload("res://UIStyles.gd")
# Solo: 1 oyuncu + AI ebe bot. Multiplayer: ENet, host kuralları yönetir, harita herkese senkron.

const MODELS := [
	"res://models/road-straight.glb",
	"res://models/road-straight-lightposts.glb",
	"res://models/road-corner.glb",
	"res://models/road-split.glb",
	"res://models/road-intersection.glb",
	"res://models/pavement.glb",
	"res://models/pavement-fountain.glb",
	"res://models/building-small-a.glb",
	"res://models/building-small-b.glb",
	"res://models/building-small-c.glb",
	"res://models/building-small-d.glb",
	"res://models/building-garage.glb",
	"res://models/grass.glb",
	"res://models/grass-trees.glb",
	"res://models/grass-trees-tall.glb",
]
const BUILDINGS := [7, 8, 9, 10, 11]
const TREE_GRASS := [13, 14]
const FOUNTAIN := 6
const ROAD_INDICES := [0, 1, 2, 3, 4]
const PROP_INDICES := [6, 7, 8, 9, 10, 11, 13, 14]  # çeşme + tüm binalar + ağaçlar
const MOUNTAIN_COUNT_DESKTOP := 48
const MOUNTAIN_COUNT_MOBILE := 14   # daha agresif (kasmasın)
const SEA_SIZE := 1200.0
const HIDE_TIME := 15.0
const SEEK_TIME := 90.0

@onready var player_scene: PackedScene = preload("res://Player.tscn")
@onready var bot_scene: PackedScene = preload("res://Bot.tscn")
@onready var touch_hud_scene: PackedScene = preload("res://TouchHUD.tscn")
@onready var car_scene: PackedScene = preload("res://Car.tscn")
@onready var plane_scene: PackedScene = preload("res://Plane.tscn")
const CAR_MODELS := [
	"res://models/vehicles/sedan.glb",
	"res://models/vehicles/taxi.glb",
	"res://models/vehicles/police.glb",
	"res://models/vehicles/suv.glb",
	"res://models/vehicles/hatchback-sports.glb",
	"res://models/vehicles/van.glb",
	"res://models/vehicles/ambulance.glb",
	"res://models/vehicles/delivery.glb",
]
var touch_hud: Control = null

var scenes: Array = []
var first_road_pos: Vector3 = Vector3(0, 0.5, 0)
var has_road := false
var road_positions: Array[Vector3] = []   # araç AI waypoint havuzu
var city_bounds: Rect2

var players_root: Node3D
var player_spawner: MultiplayerSpawner
var building_rects: Array = []  # minimap için (Rect2 dünya koordinatlarında)
var minimap: Control
var peer_settings := {}  # peer_id → {"char": String, "name": String} (host'ta)

# oyun durumu
var phase := "lobby"
var phase_time := 0.0
var player_ref: Node = null
var bot_ref: Node = null
var round_index := -1  # round-robin ebe seçimi için

# UI
var phase_label: Label
var time_label: Label
var role_label: Label
var center_banner: Label
var start_btn: Button
var players_label: Label

func _ready() -> void:
	_build_env()
	for path in MODELS:
		scenes.append(load(path))
	# Harita config (lobi'den)
	var mc := GameConfig.map_config()
	city_bounds = _build_city(mc.get("replica", 3))
	_build_island_ground(city_bounds)
	_build_sea(city_bounds)
	_build_mountains(city_bounds)
	_build_hud()

	# Players + PlayerSpawner artık city.tscn'de statik var → path her peer'de aynı
	players_root = get_node_or_null("Players")
	if players_root == null:
		players_root = Node3D.new()
		players_root.name = "Players"
		add_child(players_root)

	# Mobilde dokunmatik HUD'u kur (HUD katmanından düşük → start_btn üstte kalsın)
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		var thcl := CanvasLayer.new()
		thcl.layer = 5
		add_child(thcl)
		touch_hud = touch_hud_scene.instantiate()
		thcl.add_child(touch_hud)
		touch_hud.visible = false   # lobi'de gizli, fazda göster

	if GameConfig.is_multiplayer:
		_setup_multiplayer()
	else:
		_setup_solo()
	# Araçlar — multiplayer'da SADECE host (replikasyon yok, client CPU yüklemesin)
	if not GameConfig.is_multiplayer or multiplayer.is_server():
		_spawn_vehicles()
	_set_phase("lobby", true)

func _spawn_vehicles() -> void:
	if road_positions.is_empty():
		print("[Vehicle] yol bulunamadı, araç spawn atlandı")
		return
	# Yol grafiği: her tile'ın 1.2 birim içindeki komşularını hesapla → cars sadece yol takip eder
	var graph := _build_road_graph()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	# Görünür ölçek — Kenney araçları Kenney City Builder tile'ı ile uyumlu (1 tile = ~1m)
	# scale 0.9: yarım yolu kaplayan görünür araba
	var car_count := 8
	# 8 farklı pastel/canlı renk
	var car_tints := [
		Color(1.00, 0.40, 0.40),   # kırmızı
		Color(0.40, 0.65, 1.00),   # mavi
		Color(1.00, 0.85, 0.30),   # sarı
		Color(0.55, 0.95, 0.55),   # yeşil
		Color(1.00, 0.55, 0.20),   # turuncu
		Color(0.85, 0.55, 1.00),   # mor
		Color(0.40, 0.95, 0.95),   # turkuaz
		Color(1.00, 0.65, 0.85),   # pembe
	]
	# Yol noktalarını eşit aralıkta dağıt
	var step: int = max(1, road_positions.size() / car_count)
	for i in car_count:
		var car: CharacterBody3D = car_scene.instantiate()
		var start_idx: int = (i * step) % road_positions.size()
		var spawn := road_positions[start_idx]
		car.position = spawn + Vector3(0, 0.05, 0)
		car.waypoints = _make_road_route_graph(start_idx, graph, 30, rng)
		car.set_meta("graph_idx", start_idx)
		car.set_meta("graph", graph)        # Vehicle.gd waypoint bittiğinde devam üretsin
		car.set_meta("tint", car_tints[i % car_tints.size()])
		var body_node: Node3D = car.get_node_or_null("Body")
		if body_node and body_node.get_child_count() > 0:
			var model_path: String = CAR_MODELS[i % CAR_MODELS.size()]
			var new_scene: PackedScene = load(model_path)
			if new_scene:
				var old: Node = body_node.get_child(0)
				body_node.remove_child(old)
				old.queue_free()
				var new_inst: Node3D = new_scene.instantiate()
				new_inst.scale = Vector3(0.9, 0.9, 0.9)
				new_inst.name = "Model"
				body_node.add_child(new_inst)
				_tint_vehicle_mesh(new_inst, car_tints[i % car_tints.size()])
		add_child(car)
	# 1 uçak — şehrin merkez üstünde daire çiziyor
	var center := first_road_pos + Vector3(8, 0, 8)
	var plane: Node3D = plane_scene.instantiate()
	var alt := 22.0
	plane.position = Vector3(center.x, alt, center.z - 25)
	var r := 28.0
	plane.waypoints = [
		Vector3(center.x + r, alt, center.z),
		Vector3(center.x, alt + 3, center.z + r),
		Vector3(center.x - r, alt, center.z),
		Vector3(center.x, alt - 1, center.z - r),
	]
	add_child(plane)
	print("[Vehicle] 3 araba + 1 uçak spawn (yol noktası: %d)" % road_positions.size())

# Aracın tüm MeshInstance3D'lerine renk tint uygular (Kenney atlas albedo × tint)
func _tint_vehicle_mesh(root: Node, tint: Color) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var n = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			var mesh: Mesh = mi.mesh
			if mesh == null: continue
			for s in mesh.get_surface_count():
				var orig: Material = mesh.surface_get_material(s)
				if orig == null: continue
				var dup: Material = orig.duplicate()
				if dup is StandardMaterial3D:
					var sm: StandardMaterial3D = dup
					sm.albedo_color = sm.albedo_color * tint
				mi.set_surface_override_material(s, dup)

# Yol komşuluk grafi: { idx → [komşu_idx, ...] }
# Komşular = 1.5 birim içindeki yol tile'ları (diyagonalleri dahil etme)
func _build_road_graph() -> Dictionary:
	var graph := {}
	# Mekansal hash → O(N) build
	var cell_size := 1.5
	var buckets := {}
	for i in road_positions.size():
		var p := road_positions[i]
		var key := Vector2i(int(floor(p.x / cell_size)), int(floor(p.z / cell_size)))
		if not buckets.has(key): buckets[key] = []
		buckets[key].append(i)
	for i in road_positions.size():
		var p := road_positions[i]
		var key := Vector2i(int(floor(p.x / cell_size)), int(floor(p.z / cell_size)))
		var neigh: Array[int] = []
		# 3x3 bucket ara
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var nk := Vector2i(key.x + dx, key.y + dz)
				if not buckets.has(nk): continue
				for j in buckets[nk]:
					if j == i: continue
					var d: float = p.distance_to(road_positions[j])
					if d < 1.5 and d > 0.1:
						# Sadece 4-yön komşu (kuzey/güney/doğu/batı) — diyagonal değil
						var dxv: float = absf(road_positions[j].x - p.x)
						var dzv: float = absf(road_positions[j].z - p.z)
						if (dxv < 0.3) != (dzv < 0.3):  # XOR: birinin hizalı diğeri uzakta
							neigh.append(j)
		graph[i] = neigh
	return graph

# Graf üzerinde rastgele yürüyüş — geri dönmemeye çalış, çıkmaz sokakta U-dönüşü
func _make_road_route_graph(start_idx: int, graph: Dictionary, count: int, rng: RandomNumberGenerator) -> Array:
	var route: Array = [road_positions[start_idx]]
	var cur := start_idx
	var prev := -1
	for _i in count:
		var neighbors: Array = graph.get(cur, [])
		if neighbors.is_empty():
			break
		# Geri dönmeyi tercih etme — yoksa kabul
		var forward: Array = []
		for n in neighbors:
			if n != prev:
				forward.append(n)
		var pool: Array = forward if not forward.is_empty() else neighbors
		var nxt: int = pool[rng.randi() % pool.size()]
		route.append(road_positions[nxt])
		prev = cur
		cur = nxt
	return route

# Eski (basit) — kullanılmıyor ama geriye dönük
func _make_road_route(start: Vector3, count: int, rng: RandomNumberGenerator) -> Array:
	var route: Array = [start]
	var cur := start
	for _i in count:
		# Mevcut noktanın 1-6 birim ötesindeki yolları topla, rastgele birini seç
		var nearby: Array = []
		for p in road_positions:
			var d: float = cur.distance_to(p)
			if d > 1.5 and d < 8.0:
				nearby.append(p)
		if nearby.is_empty():
			break
		var next: Vector3 = nearby[rng.randi() % nearby.size()]
		route.append(next)
		cur = next
	return route

# ── Çevre ────────────────────────────────────────────────────────
func _build_env() -> void:
	var is_mobile := OS.has_feature("mobile")
	var env_node := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.55, 0.85)
	sky_mat.sky_horizon_color = Color(0.65, 0.78, 0.90)
	sky_mat.ground_horizon_color = Color(0.60, 0.70, 0.50)
	sky_mat.ground_bottom_color = Color(0.20, 0.35, 0.25)
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.85 if is_mobile else 0.85
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Mobilde fog kapalı (büyük FPS kazancı)
	if not is_mobile:
		e.fog_enabled = true
		e.fog_density = 0.004
		e.fog_light_color = Color(0.72, 0.82, 0.95)
		e.fog_sky_affect = 0.3
	env_node.environment = e
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.2
	# Mobilde gölge kapalı (en büyük FPS kazancı)
	sun.shadow_enabled = not is_mobile
	add_child(sun)

# ── Şehir (replica×replica) ─────────────────────────────────────
func _build_city(replica: int) -> Rect2:
	# Önce özel harita seçildi mi kontrol et (user://map.res)
	var mc := GameConfig.map_config()
	var is_custom: bool = mc.get("custom", false)
	var map_path: String = "user://map.res" if is_custom else "res://sample map/map.res"
	if is_custom and not ResourceLoader.exists("user://map.res"):
		push_warning("[City] Özel harita yok, sample map kullanılıyor. Önce 'Harita Tasarla' → Kaydet yap.")
		map_path = "res://sample map/map.res"
	if not ResourceLoader.exists(map_path):
		return Rect2(-30, -30, 60, 60)
	var map = load(map_path)
	if map == null or not "structures" in map:
		return Rect2(-30, -30, 60, 60)
	var min_x := 999; var max_x := -999; var min_z := 999; var max_z := -999
	for s in map.structures:
		min_x = mini(min_x, s.position.x); max_x = maxi(max_x, s.position.x)
		min_z = mini(min_z, s.position.y); max_z = maxi(max_z, s.position.y)
	var tile_w := max_x - min_x + 1
	var tile_h := max_z - min_z + 1
	var grid_helper := GridMap.new()
	add_child(grid_helper); grid_helper.visible = false
	for gx in replica:
		for gz in replica:
			for s in map.structures:
				_place(s, gx * tile_w, gz * tile_h, grid_helper)
	grid_helper.queue_free()
	print("[City] %dx%d sehir, alan %dx%d" % [replica, replica, tile_w * replica, tile_h * replica])
	return Rect2(min_x, min_z, tile_w * replica, tile_h * replica)

func _place(s, ox: int, oz: int, helper: GridMap) -> void:
	var idx: int = s.structure
	if idx < 0 or idx >= scenes.size(): return
	var inst: Node3D = scenes[idx].instantiate()
	inst.position = Vector3(s.position.x + ox, 0, s.position.y + oz)
	inst.basis = helper.get_basis_with_orthogonal_index(s.orientation)
	add_child(inst)
	if idx in BUILDINGS:
		var sb := _add_box_col(inst, Vector3(0.92, 3.0, 0.92), Vector3(0, 1.5, 0))
		building_rects.append(Rect2(inst.position.x - 0.5, inst.position.z - 0.5, 1.0, 1.0))
		_tint_building(inst, idx)
		if idx in PROP_INDICES:
			sb.set_meta("prop_scene", scenes[idx])
			sb.set_meta("prop_name", _name_of(idx))
			sb.add_to_group("props")
	elif idx == FOUNTAIN:
		var sb := _add_box_col(inst, Vector3(0.7, 0.6, 0.7), Vector3(0, 0.3, 0))
		building_rects.append(Rect2(inst.position.x - 0.4, inst.position.z - 0.4, 0.8, 0.8))
		sb.set_meta("prop_scene", scenes[idx])
		sb.set_meta("prop_name", "Çeşme")
		sb.add_to_group("props")
	elif idx in TREE_GRASS:
		var sb := _add_box_col(inst, Vector3(0.5, 3.0, 0.5), Vector3(0, 1.5, 0))
		building_rects.append(Rect2(inst.position.x - 0.3, inst.position.z - 0.3, 0.6, 0.6))
		sb.set_meta("prop_scene", scenes[idx])
		sb.set_meta("prop_name", "Ağaç" if idx == 13 else "Uzun Ağaç")
		sb.add_to_group("props")
	elif idx in ROAD_INDICES:
		road_positions.append(inst.position + Vector3(0, 0.5, 0))
		if not has_road:
			first_road_pos = inst.position + Vector3(0, 0.5, 0)
			has_road = true

func _name_of(idx: int) -> String:
	match idx:
		7,8,9,10: return "Küçük Bina"
		11: return "Garaj"
		_: return "Yapı"

# Wobbly Life tarzı pastel renk paleti — her bina instance'ı farklı renkte
const _PASTEL := [
	Color(0.96, 0.55, 0.55),   # mercan kırmızı
	Color(0.55, 0.76, 0.96),   # gökyüzü mavi
	Color(0.96, 0.85, 0.45),   # canlı sarı
	Color(0.62, 0.90, 0.62),   # nane yeşili
	Color(0.93, 0.65, 0.88),   # pembe
	Color(0.72, 0.55, 0.90),   # lavanta
	Color(0.96, 0.70, 0.40),   # turuncu
	Color(0.50, 0.88, 0.85),   # turkuaz
	Color(0.88, 0.78, 0.62),   # bej
]

var _tint_material_cache := {}  # palette_index → StandardMaterial3D (paylaşılır → daha az draw call)

func _get_tint_material(palette_index: int) -> StandardMaterial3D:
	if _tint_material_cache.has(palette_index):
		return _tint_material_cache[palette_index]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = _PASTEL[palette_index]
	mat.roughness = 0.75
	_tint_material_cache[palette_index] = mat
	return mat

func _tint_building(inst: Node3D, idx: int) -> void:
	# Konuma göre pastel renk — vertex_color * albedo_color, materyal CACHE'lenir
	var hash_val: int = int(abs(inst.position.x * 7.0 + inst.position.z * 13.0 + idx * 31.0))
	var pal_idx: int = hash_val % _PASTEL.size()
	var mat := _get_tint_material(pal_idx)
	_apply_material_recursive(inst, mat)

func _apply_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		node.material_override = mat
	for c in node.get_children():
		_apply_material_recursive(c, mat)

func _build_island_ground(rect: Rect2) -> void:
	var w := rect.size.x + 8
	var h := rect.size.y + 8
	var center := rect.position + rect.size * 0.5
	var sb := StaticBody3D.new()
	add_child(sb)
	sb.position = Vector3(center.x, 0, center.y)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, 0.4, h)
	col.shape = bs
	col.position = Vector3(0, -0.21, 0)
	sb.add_child(col)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, h)
	mi.mesh = pm
	mi.position = Vector3(0, -0.01, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.58, 0.32)
	mi.material_override = mat
	sb.add_child(mi)

func _build_sea(rect: Rect2) -> void:
	var center := rect.position + rect.size * 0.5
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SEA_SIZE, SEA_SIZE)
	mi.mesh = pm
	mi.position = Vector3(center.x, -0.4, center.y)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.43, 0.65)
	mat.metallic = 0.4
	mat.roughness = 0.25
	mi.material_override = mat
	add_child(mi)

func _build_mountains(rect: Rect2) -> void:
	var center := rect.position + rect.size * 0.5
	var radius: float = maxf(rect.size.x, rect.size.y) * 0.55 + 15.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7777
	var count: int = MOUNTAIN_COUNT_MOBILE if OS.has_feature("mobile") else MOUNTAIN_COUNT_DESKTOP
	for i in count:
		var ang := (i + rng.randf_range(-0.35, 0.35)) * TAU / float(count)
		var r := radius + rng.randf_range(-4.0, 18.0)
		var h := rng.randf_range(10.0, 22.0)
		var br := rng.randf_range(4.0, 8.0)
		var px := center.x + cos(ang) * r
		var pz := center.y + sin(ang) * r
		var mi := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = br
		cone.height = h
		cone.radial_segments = 6
		mi.mesh = cone
		var mat := StandardMaterial3D.new()
		if rng.randf() > 0.65:
			mat.albedo_color = Color(0.92, 0.94, 0.97)
		else:
			mat.albedo_color = Color(0.48 + rng.randf() * 0.10, 0.42 + rng.randf() * 0.08, 0.36)
		mi.material_override = mat
		mi.position = Vector3(px, h * 0.5 - 0.5, pz)
		add_child(mi)
		var sb := StaticBody3D.new()
		add_child(sb)
		sb.position = mi.position
		var col := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = br * 0.75
		cs.height = h
		col.shape = cs
		sb.add_child(col)

func _add_box_col(parent: Node3D, size: Vector3, offset: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	parent.add_child(sb)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	col.position = offset
	sb.add_child(col)
	return sb

# ── Solo mod (mevcut: 1 oyuncu + bot) ────────────────────────────
func _setup_solo() -> void:
	var p = player_scene.instantiate()
	p.position = first_road_pos
	p.spawn_position = first_road_pos
	players_root.add_child(p)
	player_ref = p
	if touch_hud and p.has_method("attach_touch_hud"):
		p.attach_touch_hud(touch_hud)
	bot_ref = bot_scene.instantiate()
	# Oyuncudan ~22 birim uzak görünür bir noktaya koy (köşe çok uzaktı, görünmüyordu)
	var bot_pos: Vector3 = first_road_pos + Vector3(22.0, 0.5, 22.0)
	# Şehir sınırının içinde tut
	bot_pos.x = clampf(bot_pos.x,
		city_bounds.position.x + 2.0,
		city_bounds.position.x + city_bounds.size.x - 2.0)
	bot_pos.z = clampf(bot_pos.z,
		city_bounds.position.y + 2.0,
		city_bounds.position.y + city_bounds.size.y - 2.0)
	bot_ref.position = bot_pos
	bot_ref.spawn_position = bot_pos
	bot_ref.target = player_ref
	bot_ref.set_active(false)
	bot_ref.caught_player.connect(_on_caught)
	add_child(bot_ref)
	print("[Bot] spawn = ", bot_pos, "  player = ", first_road_pos,
		"  mesafe = ", first_road_pos.distance_to(bot_pos))
	# Minimap'e referansları bağla
	if minimap:
		minimap.player_ref = player_ref
		minimap.bot_ref = bot_ref

# ── Multiplayer ─────────────────────────────────────────────────
func _setup_multiplayer() -> void:
	# city.tscn'de statik PlayerSpawner var → onu al, spawn_function ata
	player_spawner = get_node_or_null("PlayerSpawner")
	if player_spawner == null:
		player_spawner = MultiplayerSpawner.new()
		player_spawner.name = "PlayerSpawner"
		player_spawner.spawn_path = players_root.get_path()
		add_child(player_spawner)
	player_spawner.spawn_function = Callable(self, "_spawn_remote_player")

	if multiplayer.is_server():
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		# Host'un kendi karakter ayarı
		peer_settings[1] = {"char": GameConfig.character_id, "name": GameConfig.player_name}
		_server_spawn(1, GameConfig.character_id)
		# Önceden bağlı peer'ler (varsa)
		for pid in multiplayer.get_peers():
			_server_spawn(pid, "male-a")
	else:
		# Client → host'a karakterimi/adımı bildir
		await get_tree().create_timer(0.3).timeout
		client_register.rpc_id(1, GameConfig.character_id, GameConfig.player_name)

func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		# Henüz spawn ETME — client önce karakterini bildirsin (client_register)
		# Host ayarlarını (süre + mod) yeni katılana gönder
		_rpc_settings.rpc_id(peer_id, GameConfig.hide_seconds, GameConfig.seek_seconds, GameConfig.game_mode)
		print("[MP] Peer %d katildi, karakter bekleniyor..." % peer_id)
		# Güvenlik: 2sn içinde gelmezse default ile spawn et
		await get_tree().create_timer(2.0).timeout
		if not peer_settings.has(peer_id) and is_instance_valid(self) and players_root and players_root.get_node_or_null(str(peer_id)) == null:
			_server_spawn(peer_id, "male-a")

@rpc("authority", "reliable")
func _rpc_settings(hide_sec: int, seek_sec: int, mode: String) -> void:
	GameConfig.hide_seconds = hide_sec
	GameConfig.seek_seconds = seek_sec
	GameConfig.game_mode = mode
	print("[MP] Ayarlar host'tan geldi: hide=%d seek=%d mod=%s" % [hide_sec, seek_sec, mode])

func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server(): return
	# Spawner aracılığıyla node'u kaldır
	var n := players_root.get_node_or_null(str(peer_id))
	if n: n.queue_free()
	print("[MP] Peer %d ayrildi" % peer_id)

func _server_spawn(peer_id: int, char_id: String = "male-a") -> void:
	var data := {
		"id": peer_id,
		"px": first_road_pos.x + randf_range(-3.0, 3.0),
		"py": first_road_pos.y,
		"pz": first_road_pos.z + randf_range(-3.0, 3.0),
		"char": char_id,
	}
	player_spawner.spawn(data)

# Client → host: kendi karakter/ad bildirimi (peer_connected sonrası çağrılır)
@rpc("any_peer", "reliable")
func client_register(char_id: String, player_name: String) -> void:
	if not multiplayer.is_server(): return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0: return
	peer_settings[sender] = {"char": char_id, "name": player_name}
	# Eğer henüz spawn olmadıysa şimdi spawn et (peer_connected'in 2sn timer'ı bunu önler)
	if players_root and players_root.get_node_or_null(str(sender)) == null:
		_server_spawn(sender, char_id)
	print("[MP] Peer %d karakter: %s (%s)" % [sender, char_id, player_name])

func _spawn_remote_player(data) -> Node:
	var p = player_scene.instantiate()
	p.name = str(data.id)
	p.position = Vector3(data.px, data.py, data.pz)
	p.spawn_position = first_road_pos
	# Karakter ID'sini set et (Player.gd _ready'de _load_character çağırır)
	p.assigned_character_id = str(data.get("char", "male-a"))
	p.set_multiplayer_authority(int(data.id))
	if int(data.id) == multiplayer.get_unique_id():
		player_ref = p
		if minimap:
			minimap.player_ref = p
			minimap.other_players_root = players_root
		if touch_hud and p.has_method("attach_touch_hud"):
			p.attach_touch_hud(touch_hud)
	return p

# ── HUD + oyun döngüsü ──────────────────────────────────────────
func _build_hud() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 10   # TouchHUD'un üstünde — start_btn dokunabilir kalsın
	add_child(cl)
	var hints := Label.new()
	var brawl_hint := "  ·  Q yumruk  ·  G kaldır/at" if GameConfig.game_mode == "brawl" else ""
	hints.text = "WASD · Mouse · Space · Shift · Wheel · E objeye dönüş · F yakala · ESC" + brawl_hint
	hints.add_theme_color_override("font_color", Color(1, 1, 1))
	hints.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	hints.add_theme_constant_override("outline_size", 4)
	hints.position = Vector2(16, 12)
	cl.add_child(hints)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.anchor_left = 0.5; top.anchor_right = 0.5
	top.position = Vector2(-320, 44)
	top.custom_minimum_size = Vector2(640, 38)
	cl.add_child(top)
	phase_label = _big_label("Lobi"); top.add_child(phase_label)
	time_label  = _big_label("");      top.add_child(time_label)
	role_label  = _big_label("🔵 SAKLANAN"); role_label.modulate = Color(0.4, 0.7, 1); top.add_child(role_label)
	players_label = _big_label(""); top.add_child(players_label)

	center_banner = Label.new()
	center_banner.add_theme_font_size_override("font_size", 56)
	center_banner.add_theme_color_override("font_color", Color(1, 1, 0.8))
	center_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	center_banner.add_theme_constant_override("outline_size", 8)
	center_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_banner.anchor_left = 0; center_banner.anchor_right = 1
	center_banner.anchor_top = 0.42; center_banner.anchor_bottom = 0.42
	cl.add_child(center_banner)

	start_btn = Button.new()
	start_btn.text = "▶ Oyunu Başlat"
	start_btn.custom_minimum_size = Vector2(360, 88)
	start_btn.anchor_left = 0.5; start_btn.anchor_right = 0.5
	start_btn.anchor_top = 0.6; start_btn.anchor_bottom = 0.6
	start_btn.position = Vector2(-180, 0)
	start_btn.add_theme_font_size_override("font_size", 30)
	start_btn.pressed.connect(func():
		var s := get_node_or_null("/root/SoundFX")
		if s: s.play("click")
		_on_start_pressed())
	UIStyles.paint(start_btn, UIStyles.GREEN)
	UIStyles.add_press_bounce(start_btn)
	cl.add_child(start_btn)

	# Ana Menü butonu (sol üst köşe — her zaman erişilebilir)
	var back_btn := Button.new()
	back_btn.text = "← Ana Menü"
	back_btn.custom_minimum_size = Vector2(170, 56)
	back_btn.position = Vector2(16, 16)
	back_btn.add_theme_font_size_override("font_size", 18)
	back_btn.pressed.connect(func():
		var s := get_node_or_null("/root/SoundFX")
		if s: s.play("click")
		_on_back_to_lobby())
	UIStyles.paint(back_btn, UIStyles.ORANGE)
	UIStyles.add_press_bounce(back_btn)
	cl.add_child(back_btn)

	# Minimap (sağ alt)
	minimap = preload("res://Minimap.gd").new()
	minimap.bounds = Rect2(city_bounds.position - Vector2(2, 2),
		city_bounds.size + Vector2(4, 4))
	minimap.building_rects = building_rects
	cl.add_child(minimap)

func _big_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	return l

func _on_start_pressed() -> void:
	if phase != "lobby" and phase != "ended": return
	if GameConfig.is_multiplayer and not multiplayer.is_server(): return
	_set_phase("hiding", true)

func _on_back_to_lobby() -> void:
	# Multiplayer bağlantısını temiz kapat
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	GameConfig.is_multiplayer = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://lobby.tscn")

# Faz değişimi (server otoritedir; clients RPC ile alır)
func _set_phase(p: String, broadcast: bool = true) -> void:
	phase = p
	var brawl := GameConfig.game_mode == "brawl"
	match p:
		"lobby": phase_time = 0.0
		"hiding": phase_time = (5.0 if brawl else float(GameConfig.hide_seconds))
		"seeking": phase_time = float(GameConfig.seek_seconds)
		"ended": phase_time = 0.0
	_apply_phase_visuals(p)
	if broadcast and GameConfig.is_multiplayer and multiplayer.is_server():
		_rpc_phase.rpc(p, phase_time)

@rpc("authority", "reliable", "call_remote")
func _rpc_phase(p: String, t: float) -> void:
	phase = p
	phase_time = t
	_apply_phase_visuals(p)

func _apply_phase_visuals(p: String) -> void:
	# Ses (faz değişimi)
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx and p in ["hiding", "seeking", "ended"]:
		sfx.play("whistle")
	# Dokunmatik HUD sadece oyun sırasında görünsün (start_btn bloklanmasın)
	if touch_hud:
		touch_hud.visible = (p == "hiding" or p == "seeking")
	var is_host := not GameConfig.is_multiplayer or multiplayer.is_server()
	match p:
		"lobby":
			phase_label.text = "Lobi"
			time_label.text = ""
			if GameConfig.is_multiplayer:
				center_banner.text = "Multiplayer Lobi — " + ("Host: Başlat'a bas" if is_host else "Host'un başlatmasını bekle")
			else:
				center_banner.text = "Solo — Başlat'a bas (AI ebe sana saldıracak)"
			start_btn.visible = is_host
			if bot_ref: bot_ref.set_active(false)
		"hiding":
			if GameConfig.game_mode == "brawl":
				phase_label.text = "HAZIRLAN"
				center_banner.text = "⚡ HAZIRLAN!\n5sn sonra KOVALAMACA başlar (Q yumruk, G kaldır/at)"
			else:
				phase_label.text = "SAKLAN!"
				center_banner.text = "🫣 SAKLAN!\nBir objeye dönüş (E)"
			start_btn.visible = false
			if bot_ref:
				bot_ref.set_active(false)
				bot_ref.knockdown_time = 0.0
				bot_ref.punch_cooldown = 0.0
			# Tüm oyuncuların canlarını sıfırla
			if players_root:
				for c in players_root.get_children():
					if c.has_method("reset_lives"): c.reset_lives()
					if "knockdown_time" in c: c.knockdown_time = 0.0
			# Multiplayer'da rol dağıtımı (sadece host)
			if GameConfig.is_multiplayer and multiplayer.is_server():
				_assign_roles_for_round()
			_refresh_my_role_ui()
			get_tree().create_timer(2.0).timeout.connect(func(): if phase == "hiding": center_banner.text = "")
		"seeking":
			if GameConfig.game_mode == "brawl":
				phase_label.text = "KOVALAMACA!"
				center_banner.text = "🥊 KOVALAMACA BAŞLADI!\n90sn kaç ve savaş — 3 kez yere düşersen kaybedersin"
			else:
				phase_label.text = "ARANIYOR"
				center_banner.text = "🔴 EBE GELİYOR!"
			start_btn.visible = false
			if bot_ref: bot_ref.set_active(true)
			get_tree().create_timer(2.0).timeout.connect(func(): if phase == "seeking": center_banner.text = "")
		"ended":
			phase_label.text = "Bitti"
			time_label.text = ""
			start_btn.visible = is_host
			start_btn.text = "↻ Yeniden Oyna"
			if bot_ref: bot_ref.set_active(false)

func _process(delta: float) -> void:
	if phase == "hiding" or phase == "seeking":
		phase_time -= delta
		time_label.text = "⏱ %d" % maxi(0, ceili(phase_time))
		# Faz geçişi sadece otorite (server veya solo) tarafından yapılır
		var is_authority := not GameConfig.is_multiplayer or multiplayer.is_server()
		if is_authority and phase_time <= 0.0:
			if phase == "hiding":
				_set_phase("seeking", true)
			else:
				_end("hiders")
	if GameConfig.is_multiplayer:
		var n := players_root.get_child_count() if players_root else 0
		players_label.text = "👥 %d" % n

func _on_caught() -> void:
	if phase == "seeking": _end("seekers")

func _end(winner: String) -> void:
	_set_phase("ended", true)
	var i_won := _did_i_win(winner)
	phase_label.text = "Bitti"
	center_banner.text = ("🎉 KAZANDIN!" if i_won else "💀 KAYBETTİN!")
	center_banner.modulate = Color(0.4, 1.0, 0.5) if i_won else Color(1.0, 0.5, 0.5)

func _did_i_win(winner: String) -> bool:
	# Solo: oyuncu hider; multiplayer: rolüne göre
	if not GameConfig.is_multiplayer:
		return winner == "hiders"
	if player_ref == null or not ("player_role" in player_ref):
		return false
	if winner == "seekers":
		return player_ref.player_role == "seeker"
	else:
		return player_ref.player_role == "hider" and not player_ref.caught

# ── Faz 7: Rol dağıtımı (host) ─────────────────────────────────
func _assign_roles_for_round() -> void:
	var all_peers: Array = [1]
	for pid in multiplayer.get_peers():
		all_peers.append(pid)
	all_peers.sort()
	if all_peers.is_empty(): return
	round_index += 1
	var seeker_id: int = all_peers[round_index % all_peers.size()]
	for pid in all_peers:
		var role := "seeker" if pid == seeker_id else "hider"
		_rpc_set_role.rpc(pid, role)

@rpc("authority", "reliable", "call_local")
func _rpc_set_role(peer_id: int, role: String) -> void:
	var p = players_root.get_node_or_null(str(peer_id)) if players_root else null
	if p and p.has_method("set_role"):
		p.mark_caught(false)
		p.set_role(role)
	# Sadece yerel oyuncuya büyük rol bildirimi göster
	if peer_id == multiplayer.get_unique_id():
		_show_role_announcement(role)
		_refresh_my_role_ui()

func _show_role_announcement(role: String) -> void:
	if role == "seeker":
		center_banner.text = "🔴 SEN EBESİN!\n15 sn sonra ARANIYOR — F ile yakala"
		center_banner.modulate = Color(1.0, 0.5, 0.5)
	else:
		center_banner.text = "🔵 SEN SAKLANANSIN!\nE ile objeye dönüş — dur, kıpırdama"
		center_banner.modulate = Color(0.5, 0.75, 1.0)
	get_tree().create_timer(3.5).timeout.connect(func():
		if phase == "hiding" and center_banner.text.contains("SEN"):
			center_banner.text = "")

func _refresh_my_role_ui() -> void:
	if not GameConfig.is_multiplayer:
		role_label.text = "🔵 SAKLANAN"
		role_label.modulate = Color(0.4, 0.7, 1.0)
		return
	if player_ref == null or not ("player_role" in player_ref): return
	if player_ref.player_role == "seeker":
		role_label.text = "🔴 EBE (F=yakala)"
		role_label.modulate = Color(1, 0.5, 0.5)
	elif player_ref.caught:
		role_label.text = "💀 ELENDIN"
		role_label.modulate = Color(0.7, 0.7, 0.7)
	else:
		role_label.text = "🔵 SAKLANAN"
		role_label.modulate = Color(0.4, 0.7, 1.0)

# ── Faz 8: Dövüş modu RPC'leri ──────────────────────────────
@rpc("any_peer", "reliable")
func report_punch(target_id: int) -> void:
	if not multiplayer.is_server(): return
	if GameConfig.game_mode != "brawl": return
	var caller_id := multiplayer.get_remote_sender_id()
	if caller_id == 0: caller_id = 1
	var caller = players_root.get_node_or_null(str(caller_id)) if players_root else null
	var target = players_root.get_node_or_null(str(target_id)) if players_root else null
	if caller == null or target == null: return
	if caller.global_position.distance_to(target.global_position) > 3.2: return
	_rpc_punch.rpc(target_id)

@rpc("authority", "reliable", "call_local")
func _rpc_punch(target_id: int) -> void:
	var t = players_root.get_node_or_null(str(target_id)) if players_root else null
	if t and t.has_method("knockdown"):
		t.knockdown(3.0)

# ── Faz 7: Yakalama doğrulaması (host) + yayını ──────────────
@rpc("any_peer", "reliable")
func report_catch_attempt(victim_id: int) -> void:
	if not multiplayer.is_server(): return
	if phase != "seeking": return
	var caller_id := multiplayer.get_remote_sender_id()
	if caller_id == 0: caller_id = 1  # host kendisi çağırdı
	var caller = players_root.get_node_or_null(str(caller_id)) if players_root else null
	var victim = players_root.get_node_or_null(str(victim_id)) if players_root else null
	if caller == null or victim == null: return
	if caller.player_role != "seeker": return
	if victim.player_role != "hider" or victim.caught: return
	# Yakın temas mesafesi — ebe oyuncuyu "kaldırarak" yakalar (2m içinde olmalı)
	if caller.global_position.distance_to(victim.global_position) > 2.0: return
	_rpc_mark_caught.rpc(victim_id, caller_id)

@rpc("authority", "reliable", "call_local")
func _rpc_mark_caught(victim_id: int, catcher_id: int) -> void:
	var p = players_root.get_node_or_null(str(victim_id)) if players_root else null
	if p and p.has_method("mark_caught"):
		p.mark_caught(true)
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("found")
	# Yerel oyuncu için feedback
	var my_id := multiplayer.get_unique_id() if GameConfig.is_multiplayer else 0
	if catcher_id == my_id:
		center_banner.text = "✓ YAKALADIN!\nP%d elendi" % victim_id
		center_banner.modulate = Color(0.5, 1.0, 0.5)
		get_tree().create_timer(2.0).timeout.connect(func():
			if phase == "seeking" and center_banner.text.contains("YAKALADIN"):
				center_banner.text = "")
	elif victim_id == my_id:
		center_banner.text = "💀 YAKALANDIN!\nP%d seni buldu — İZLEYİCİ olarak bekle" % catcher_id
		center_banner.modulate = Color(1.0, 0.4, 0.4)
		_refresh_my_role_ui()
		if player_ref and player_ref.has_method("show_caught_flash"):
			player_ref.show_caught_flash()
	# Host kazanma kontrolü
	if multiplayer.is_server() and phase == "seeking":
		var alive_hiders := 0
		for c in players_root.get_children():
			if "player_role" in c and c.player_role == "hider" and not c.caught:
				alive_hiders += 1
		if alive_hiders == 0:
			_end("seekers")
