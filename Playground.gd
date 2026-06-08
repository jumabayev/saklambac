extends Node3D
# Faz 1 playground — düz zemin + renkli engel kutuları + sevimli karakter.
# Amaç: hareket/kamera/zıplama/çarpışmayı test et. Şehir Faz 3'te bağlanacak.

@onready var player_scene: PackedScene = preload("res://Player.tscn")

func _ready() -> void:
	_build_env()
	_build_ground()
	_build_obstacles()
	_spawn_player()
	_build_hud()

# ── çevre: gökyüzü + güneş ─────────────────────────────────────────
func _build_env() -> void:
	var env_node := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.fog_enabled = false
	env_node.environment = e
	add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)

# ── zemin ──────────────────────────────────────────────────────────
func _build_ground() -> void:
	var sb := StaticBody3D.new()
	sb.name = "Ground"
	add_child(sb)

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(80, 0.4, 80)
	col.shape = bs
	col.position = Vector3(0, -0.2, 0)
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.66, 0.34)
	mi.material_override = mat
	sb.add_child(mi)

# ── engeller (renkli kutular) ──────────────────────────────────────
func _build_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in 18:
		var sb := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var sx := rng.randf_range(1.0, 2.8)
		var sy := rng.randf_range(0.8, 3.0)
		var sz := rng.randf_range(1.0, 2.8)
		bs.size = Vector3(sx, sy, sz)
		col.shape = bs
		sb.add_child(col)

		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = bs.size
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.from_hsv(rng.randf(), 0.55, 0.85)
		mi.material_override = mat
		sb.add_child(mi)

		# spawn alanını boşalt (merkezde 6 birim yarıçap)
		var px := rng.randf_range(-30, 30)
		var pz := rng.randf_range(-30, 30)
		if Vector2(px, pz).length() < 6.0:
			px = sign(px) * 8.0 if px != 0 else 8.0
			pz = sign(pz) * 8.0 if pz != 0 else 8.0
		sb.position = Vector3(px, sy * 0.5, pz)
		add_child(sb)

# ── oyuncu ─────────────────────────────────────────────────────────
func _spawn_player() -> void:
	var p := player_scene.instantiate()
	p.position = Vector3(0, 0.5, 0)
	add_child(p)

# ── ekran üstü ipuçları ────────────────────────────────────────────
func _build_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var lbl := Label.new()
	lbl.text = "WASD: hareket   ·   Mouse: bak   ·   Space: zıpla   ·   Shift: koş   ·   ESC: mouse serbest"
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.position = Vector2(16, 12)
	cl.add_child(lbl)
