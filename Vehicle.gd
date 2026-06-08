extends CharacterBody3D
# Araç + uçak base class.
# AI modu: kendi rotasında dolaşır. Oyuncu binince (driver != null) player input'u alır.

@export var max_speed := 12.0
@export var turn_speed := 3.0
@export var vehicle_type := "car"   # "car" | "plane"
@export var ai_active := true

var driver: Node = null              # Player ref — bindiğinde set edilir
var waypoints: Array = []            # AI için hedef noktalar
var wp_index := 0
const GRAV := 10.0

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 4
	collision_mask = 1 | 4  # zemin + diğer araç

func _physics_process(delta: float) -> void:
	if driver != null and is_instance_valid(driver):
		_drive_player_input(delta)
	elif ai_active:
		_drive_ai(delta)
	else:
		# Atıl: yer çekimi, dur
		if vehicle_type == "car" and not is_on_floor():
			velocity.y -= GRAV * delta
		else:
			velocity.y = 0
		velocity.x = lerpf(velocity.x, 0, 5.0 * delta)
		velocity.z = lerpf(velocity.z, 0, 5.0 * delta)
	move_and_slide()

func _drive_player_input(delta: float) -> void:
	var forward := 0.0
	var sideways := 0.0
	var lift := 0.0
	if Input.is_key_pressed(KEY_W): forward += 1
	if Input.is_key_pressed(KEY_S): forward -= 1
	if Input.is_key_pressed(KEY_A): sideways -= 1
	if Input.is_key_pressed(KEY_D): sideways += 1
	# Dokunmatik girdi (player'ın TouchHUD'undan)
	if "touch_hud" in driver and driver.touch_hud:
		var t = driver.touch_hud.move_output
		if t.length() > 0.08:
			sideways = t.x
			forward = -t.y
	# Direksiyon — sağ = saat yönü (rotation.y azalır, Godot sağ-el kuralı)
	rotation.y -= sideways * turn_speed * delta
	# İleri hızı — Kenney +Z forward konvansiyonu
	var fwd_dir := global_transform.basis.z
	velocity.x = fwd_dir.x * forward * max_speed
	velocity.z = fwd_dir.z * forward * max_speed
	# Uçak: yukarı/aşağı
	if vehicle_type == "plane":
		if Input.is_key_pressed(KEY_SPACE): lift += 1
		if Input.is_key_pressed(KEY_SHIFT): lift -= 1
		if "touch_hud" in driver and driver.touch_hud and driver.touch_jump_request:
			lift = 1.0
		velocity.y = lift * max_speed * 0.6
	else:
		# Araba: yer çekimi
		if not is_on_floor():
			velocity.y -= GRAV * delta
		else:
			velocity.y = 0

func _drive_ai(delta: float) -> void:
	if waypoints.is_empty():
		velocity = Vector3.ZERO
		if vehicle_type == "car" and not is_on_floor():
			velocity.y -= GRAV * delta
		return
	var target: Vector3 = waypoints[wp_index]
	var to_target := target - global_position
	if vehicle_type == "car":
		to_target.y = 0
	if to_target.length() < 1.2:
		wp_index += 1
		if wp_index >= waypoints.size():
			# Liste bitti — graph'tan rastgele yürüyüşle uzat (City araç meta'sından graph al)
			if not _try_extend_waypoints():
				wp_index = 0   # graph yoksa baştan döngü
		return
	var dir := to_target.normalized()
	# Hedef yön → araç sağ-üst sistemine göre yaw
	var target_yaw := atan2(dir.x, dir.z)
	var yaw_diff: float = wrapf(target_yaw - rotation.y, -PI, PI)
	# Açı farkı 90°'den büyükse hızlı snap (yön düzeltmesi), değilse smooth lerp
	if absf(yaw_diff) > PI * 0.5:
		rotation.y = lerp_angle(rotation.y, target_yaw, turn_speed * delta * 2.5)
	else:
		rotation.y = lerp_angle(rotation.y, target_yaw, turn_speed * delta)
	# Velocity ARAÇ FORWARD (+Z, Kenney konvansiyonu) yönünde
	var facing := global_transform.basis.z
	var align: float = clampf(facing.dot(dir), 0.0, 1.0)
	var ai_speed: float = max_speed * 0.5 * align
	velocity.x = facing.x * ai_speed
	velocity.z = facing.z * ai_speed
	if vehicle_type == "plane":
		velocity.y = dir.y * max_speed * 0.4
	if vehicle_type == "car":
		if not is_on_floor():
			velocity.y -= GRAV * delta
		else:
			velocity.y = 0

# Yol grafiği üzerinde 20 adım daha üret (City spawn'da graph + son idx meta'sına atılır)
func _try_extend_waypoints() -> bool:
	if not has_meta("graph") or not has_meta("graph_idx"): return false
	var graph: Dictionary = get_meta("graph")
	var cur: int = get_meta("graph_idx")
	# Son waypoint'in city.road_positions'taki index'i = cur
	# 20 yeni adım üret, prev'i takip et
	var city: Node = get_parent()
	if city == null or not "road_positions" in city: return false
	var positions: Array = city.road_positions
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var prev := -1
	if waypoints.size() >= 2:
		# prev'i yaklaşık çıkar: önceki waypoint'in graph'taki en yakın idx'i
		var p_prev: Vector3 = waypoints[waypoints.size() - 2]
		var best := 999.0
		for j in graph.keys():
			var d: float = positions[j].distance_to(p_prev)
			if d < best: best = d; prev = j
	for _i in 20:
		var neigh: Array = graph.get(cur, [])
		if neigh.is_empty(): break
		var forward: Array = []
		for n in neigh:
			if n != prev: forward.append(n)
		var pool: Array = forward if not forward.is_empty() else neigh
		var nxt: int = pool[rng.randi() % pool.size()]
		waypoints.append(positions[nxt])
		prev = cur
		cur = nxt
	set_meta("graph_idx", cur)
	return true

func mount(player: Node) -> void:
	if driver != null: return
	driver = player
	ai_active = false

func dismount() -> Vector3:
	var pos = global_position + Vector3(2, 0, 0)
	driver = null
	ai_active = true
	return pos
