extends CharacterBody3D
# Faz 1-4 birleşik: 3. şahıs karakter + animasyonlar + wobbly + zoom + prop hunt disguise.

const SPEED := 5.5
const RUN_SPEED := 9.0
const JUMP_VEL := 6.0
const GRAVITY := 18.0
const MOUSE_SENS := 0.0025
const TURN_SPEED := 12.0
const DISGUISE_SPEED_MUL := 0.55  # objeyken hareket yavaşlar
const ZOOM_MIN := 2.5
const ZOOM_MAX := 12.0
const RAY_RANGE := 22.0  # kamera arkadan, bu yüzden uzun olmalı ki öne ulaşsın

@onready var cam_pivot: Node3D = $CamPivot
@onready var model: Node3D = $Model
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D

var look_yaw := 0.0
var look_pitch := -0.35

# Animasyon
var anim: AnimationPlayer = null
var anim_idle := ""
var anim_walk := ""
var anim_run := ""
var anim_jump := ""
var current_anim := ""

# Wobbly
var lean := 0.0
var waddle_phase := 0.0
var squash := 1.0
var was_on_floor := true

# Prop hunt disguise
var disguised := false
var disguise_holder: Node3D
var aimed_prop_scene: PackedScene = null
var aimed_prop_name := ""
var prompt_label: Label
var ray: RayCast3D
var spawn_position: Vector3 = Vector3.ZERO  # düşünce geri ışınlanma için

# Faz 7: rol + yakalama
var player_role: String = "hider"  # "seeker" | "hider"
var caught: bool = false
var name_label: Label3D = null
const CATCH_DIST := 2.5
# UI flash + warning vignette
var flash_overlay: ColorRect = null
var warning_label: Label = null
const SEEKER_WARN_DIST := 18.0   # bu mesafenin altında saklananın ekranı kızarır

# Dövüş modu (GameConfig.game_mode == "brawl")
var knockdown_time: float = 0.0   # > 0 ise yere yatık, hareket edemez
var carried_by: Node3D = null     # birisi tarafından taşınıyorsam
var carrying: Node3D = null       # birisini taşıyorsam
const PUNCH_RANGE := 1.8          # gerçekçi yumruk mesafesi
const PUNCH_KNOCKDOWN := 3.0      # saniye
const PICKUP_RANGE := 2.2
const THROW_VEL := Vector3(0, 5.5, -9.5)  # daha az güçlü fırlat (uzaklara kaybolmasın)
const MAX_LIVES := 3              # brawl: bu kadar yere düşünce elenirsin
var lives: int = MAX_LIVES
var ko_label: Label3D = null      # düşünce üstüne "💫 KO" yazısı

# Android dokunmatik kontroller
var touch_hud: Control = null
var touch_jump_request := false
var footstep_timer := 0.0
# Multiplayer karakter senkron (spawn'da set edilir)
var assigned_character_id: String = ""
# Araç binme
var current_vehicle: CharacterBody3D = null

func _notification(what: int) -> void:
	# Aynı PC'de iki EXE testinde mouse capture çakışmasını önle
	if OS.has_feature("mobile"): return
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if multiplayer.multiplayer_peer == null or is_multiplayer_authority():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _ready() -> void:
	# Multiplayer: pozisyon/rotation senkronizasyonu (her oyuncuya bir tane)
	if multiplayer.multiplayer_peer != null:
		var sync := MultiplayerSynchronizer.new()
		sync.name = "Sync"
		var cfg := SceneReplicationConfig.new()
		cfg.add_property(NodePath(".:position"))
		cfg.add_property(NodePath(".:rotation"))
		cfg.add_property(NodePath("Model:rotation"))
		sync.replication_config = cfg
		sync.replication_interval = 0.05      # 20 Hz sabit — titreşimsiz
		add_child(sync)
		# KRİTİK: sync'in authority'sini de player ile aynı yap
		# Aksi halde sync default authority=1 (server) olur → client kendi pozisyonunu yazamaz
		var my_auth: int = get_multiplayer_authority()
		sync.set_multiplayer_authority(my_auth)
		print("[Player %s] auth=%d local=%d" % [name, my_auth, multiplayer.get_unique_id()])
		# Sadece YEREL otoritenin oyuncusu kamera/HUD/input alır
		if my_auth != multiplayer.get_unique_id():
			camera.current = false
			set_physics_process(false)
			set_process(false)
			return
	# Yerel otorite (veya solo): mouse yakala + kamera
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.current = true
	# Dövüş modunda yumruklanabilir grup
	add_to_group("punchable")
	# Android'de mouse capture istemiyoruz
	if OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Multiplayer için isim etiketi (rol gösterimi)
	if multiplayer.multiplayer_peer != null:
		name_label = Label3D.new()
		name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_label.position = Vector3(0, 3.2, 0)
		name_label.font_size = 44
		name_label.outline_size = 10
		name_label.text = "🔵 P" + name
		name_label.modulate = Color(0.4, 0.7, 1.0)
		add_child(name_label)

	# Disguise için kapsayıcı node + kameraya raycast
	disguise_holder = Node3D.new()
	disguise_holder.name = "DisguiseHolder"
	disguise_holder.visible = false
	add_child(disguise_holder)
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -RAY_RANGE)
	ray.enabled = true
	ray.collide_with_areas = false
	ray.collide_with_bodies = true
	camera.add_child(ray)
	# oyuncunun kendi kapsülünü ray'den hariç tut (yoksa hep kendine çarpar)
	ray.add_exception(self)

	# Ekran üstü prompt
	var cl := CanvasLayer.new()
	add_child(cl)
	prompt_label = Label.new()
	prompt_label.add_theme_font_size_override("font_size", 22)
	prompt_label.add_theme_color_override("font_color", Color(1, 1, 1))
	prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	prompt_label.add_theme_constant_override("outline_size", 5)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.anchor_left = 0.0; prompt_label.anchor_right = 1.0
	prompt_label.anchor_top = 0.78; prompt_label.anchor_bottom = 0.78
	prompt_label.text = ""
	cl.add_child(prompt_label)

	# Kırmızı flash overlay (yakalanma anı)
	flash_overlay = ColorRect.new()
	flash_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_overlay.color = Color(1, 0, 0, 0)
	flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(flash_overlay)

	# Yakındaki ebe uyarısı (saklananın ekranında nabız)
	warning_label = Label.new()
	warning_label.add_theme_font_size_override("font_size", 28)
	warning_label.add_theme_color_override("font_color", Color(1, 0.6, 0.6))
	warning_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	warning_label.add_theme_constant_override("outline_size", 6)
	warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning_label.anchor_left = 0; warning_label.anchor_right = 1
	warning_label.anchor_top = 0.12; warning_label.anchor_bottom = 0.12
	warning_label.text = ""
	cl.add_child(warning_label)

	# Karakteri yükle: multiplayer'da spawn'dan gelen `assigned_character_id`, solo'da GameConfig
	var char_to_use: String = assigned_character_id if assigned_character_id != "" else GameConfig.character_id
	_load_character(char_to_use)
	# Animasyon bul (yeni mesh içinde olabilir)
	anim = _find_anim(model)
	if anim:
		var names := anim.get_animation_list()
		print("[Player] Anim listesi: ", names)
		anim_idle = _pick(names, ["idle", "Idle", "IDLE", "stand", "Stand", "T-Pose"])
		anim_walk = _pick(names, ["walk", "Walk", "walking", "WALK"])
		anim_run  = _pick(names, ["sprint", "Sprint", "run", "Run", "running"])
		anim_jump = _pick(names, ["jump", "Jump", "jumping", "JUMP"])
		if anim_run == "": anim_run = anim_walk
		if anim_walk == "": anim_walk = anim_run
		if anim_jump == "": anim_jump = anim_idle
		for n in [anim_idle, anim_walk, anim_run]:
			if n != "" and anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_play(anim_idle)

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer: return node
	for c in node.get_children():
		var f := _find_anim(c)
		if f: return f
	return null

func _pick(names: PackedStringArray, candidates: Array) -> String:
	for c in candidates:
		if c in names: return c
	return ""

func _play(name: String, blend := 0.15) -> void:
	if anim == null or name == "" or name == current_anim: return
	anim.play(name, blend)
	current_anim = name

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_yaw -= event.relative.x * MOUSE_SENS
		look_pitch = clampf(look_pitch - event.relative.y * MOUSE_SENS, -1.3, 0.4)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			spring_arm.spring_length = clampf(spring_arm.spring_length - 0.6, ZOOM_MIN, ZOOM_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			spring_arm.spring_length = clampf(spring_arm.spring_length + 0.6, ZOOM_MIN, ZOOM_MAX)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = (Input.MOUSE_MODE_VISIBLE
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
				else Input.MOUSE_MODE_CAPTURED)
		elif event.keycode == KEY_E:
			_toggle_disguise()
		elif event.keycode == KEY_F:
			_try_catch()  # ebeysen yakındaki saklananı tag'le
		elif event.keycode == KEY_Q:
			_punch()
		elif event.keycode == KEY_G:
			_pickup_or_throw()
		elif event.keycode == KEY_V:
			_try_enter_exit_vehicle()

func _toggle_disguise() -> void:
	# Dövüş modunda saklan/disguise yok — sadece kovalamaca
	if GameConfig.game_mode == "brawl": return
	print("[E] disguised=", disguised, " aimed=", aimed_prop_name,
		" ray_hit=", ray.is_colliding(),
		" collider=", (ray.get_collider().name if ray.get_collider() else "<null>"))
	if disguised:
		# geri dön: disguise'i temizle, karakter modelini göster
		for c in disguise_holder.get_children():
			c.queue_free()
		disguise_holder.visible = false
		model.visible = true
		disguised = false
		prompt_label.text = ""
	else:
		if aimed_prop_scene == null:
			return
		var inst: Node3D = aimed_prop_scene.instantiate()
		# çarpışma vs. doğal olarak gelirse de Player çocuğunda görsel sadece
		disguise_holder.add_child(inst)
		disguise_holder.visible = true
		model.visible = false
		disguised = true

func _physics_process(delta: float) -> void:
	# Araç sürüyorsak → pozisyonu aracın üstünde tut, kontrolü araca bırak
	if current_vehicle and is_instance_valid(current_vehicle):
		global_position = current_vehicle.global_position + Vector3(0, 1.5, 0)
		if model: model.visible = false
		# Mouse bakışı çalışsın (kamera dönsün)
		if touch_hud and touch_hud.has_method("consume_look_delta"):
			var ld: Vector2 = touch_hud.consume_look_delta()
			if ld != Vector2.ZERO:
				look_yaw -= ld.x * MOUSE_SENS * 0.8
				look_pitch = clampf(look_pitch - ld.y * MOUSE_SENS * 0.8, -1.3, 0.4)
		cam_pivot.rotation = Vector3(look_pitch, look_yaw, 0)
		# Araç sürerken touch_jump_request'i araç okuyacak — sıfırlama
		return

	# Dokunmatik bakış → look_yaw / pitch'i güncelle
	if touch_hud and touch_hud.has_method("consume_look_delta"):
		var ld: Vector2 = touch_hud.consume_look_delta()
		if ld != Vector2.ZERO:
			look_yaw -= ld.x * MOUSE_SENS * 0.8
			look_pitch = clampf(look_pitch - ld.y * MOUSE_SENS * 0.8, -1.3, 0.4)
	cam_pivot.rotation = Vector3(look_pitch, look_yaw, 0)

	# Birisi tarafından taşınıyoruz → pozisyonumuz onun üstünde
	if carried_by != null and is_instance_valid(carried_by):
		var cb_basis: Basis = Basis(Vector3.UP, carried_by.look_yaw) if "look_yaw" in carried_by else carried_by.global_transform.basis
		var fwd: Vector3 = cb_basis * Vector3.FORWARD
		global_position = carried_by.global_position + Vector3(0, 1.8, 0) + fwd * 0.5
		velocity = Vector3.ZERO
		move_and_slide()
		return

	# Knockdown: yerde, hareket edemiyoruz (ama knockback velocity'si fiziksel ilerler)
	if knockdown_time > 0.0:
		knockdown_time -= delta
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
			# yerde sürtünme ile yavaşla
			velocity.x = lerpf(velocity.x, 0.0, 6.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 6.0 * delta)
		move_and_slide()
		if knockdown_time <= 0.0 and model:
			# yumuşak kalkma (0.4sn ease)
			var tw := create_tween()
			tw.set_ease(Tween.EASE_OUT)
			tw.set_trans(Tween.TRANS_BACK)
			tw.tween_property(model, "rotation:z", 0.0, 0.45)
			tw.parallel().tween_property(model, "position:y", 0.0, 0.4)
			_hide_ko_label()
		return

	# Yakalandıysak hareket yok
	if caught:
		velocity = Vector3.ZERO
		move_and_slide()
		return

	# Killzone: denize/uçuruma düştüysek geri ışınla
	if global_position.y < -8.0:
		var sp := spawn_position if spawn_position != Vector3.ZERO else Vector3(0, 2, 0)
		global_position = sp + Vector3(0, 2, 0)
		velocity = Vector3.ZERO
		return

	# yer çekimi + zıplama
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var jumped := false
	var want_jump := Input.is_key_pressed(KEY_SPACE) or touch_jump_request
	if want_jump and is_on_floor():
		velocity.y = JUMP_VEL
		jumped = true
		squash = 1.18
	touch_jump_request = false

	# WASD + Dokunmatik joystick
	var input_x := 0.0; var input_y := 0.0
	if Input.is_key_pressed(KEY_W): input_y += 1
	if Input.is_key_pressed(KEY_S): input_y -= 1
	if Input.is_key_pressed(KEY_D): input_x += 1
	if Input.is_key_pressed(KEY_A): input_x -= 1
	if touch_hud and "move_output" in touch_hud:
		var t: Vector2 = touch_hud.move_output
		if t.length() > 0.08:
			input_x = t.x
			input_y = -t.y     # ekran y aşağı → 3D ileri
	var input_vec := Vector2(input_x, input_y).limit_length(1.0)

	var cam_basis := Basis(Vector3.UP, look_yaw)
	var forward: Vector3 = cam_basis * Vector3.FORWARD
	var right: Vector3 = cam_basis * Vector3.RIGHT
	var move: Vector3 = forward * input_vec.y + right * input_vec.x
	var run_held: bool = Input.is_key_pressed(KEY_SHIFT) or (touch_hud != null and touch_hud.get("run_held") == true)
	var running := run_held and move.length() > 0.1
	var base_speed := RUN_SPEED if running else SPEED
	if disguised: base_speed *= DISGUISE_SPEED_MUL
	velocity.x = move.x * base_speed
	velocity.z = move.z * base_speed

	# Yüz çevirme (sadece disguise dışında — disguise'iken prop dönmesin)
	if move.length() > 0.1:
		var target_yaw := atan2(move.x, move.z)
		var target_node: Node3D = disguise_holder if disguised else model
		target_node.rotation.y = lerp_angle(target_node.rotation.y, target_yaw, TURN_SPEED * delta)

	# Wobbly (sadece insan halinde)
	if not disguised:
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		var speed_ratio := horiz_speed / RUN_SPEED
		var target_lean := -clampf(speed_ratio * 0.35, 0.0, 0.35) if is_on_floor() else 0.0
		lean = lerpf(lean, target_lean, 8.0 * delta)
		model.rotation.x = lean
		if is_on_floor() and horiz_speed > 0.5:
			waddle_phase += delta * (8.0 + speed_ratio * 4.0)
			model.rotation.z = sin(waddle_phase) * 0.08 * clampf(speed_ratio + 0.3, 0.0, 1.0)
		else:
			model.rotation.z = lerpf(model.rotation.z, 0.0, 10.0 * delta)
		if is_on_floor() and not was_on_floor:
			squash = 0.85
		squash = lerpf(squash, 1.0, 9.0 * delta)
		model.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))

		# Animasyon
		var new_anim := anim_idle
		if not is_on_floor():
			new_anim = anim_jump
		elif horiz_speed > 6.5:
			new_anim = anim_run
		elif horiz_speed > 0.4:
			new_anim = anim_walk
		_play(new_anim, 0.1 if jumped else 0.15)
	was_on_floor = is_on_floor()

	# Prop hedefleme (sadece insan halinde)
	if not disguised:
		_update_aim()
	else:
		prompt_label.text = "[E] İnsana geri dön"

	move_and_slide()

	# Yakındaki ebe uyarısı (sadece saklananım, yakalanmadıysam)
	_update_seeker_warning()
	# Ayak sesleri (yürürken)
	if is_on_floor() and not disguised:
		var spd := Vector2(velocity.x, velocity.z).length()
		if spd > 0.5:
			footstep_timer -= delta
			if footstep_timer <= 0.0:
				var sfx := get_node_or_null("/root/SoundFX")
				if sfx: sfx.play_random_step()
				footstep_timer = (0.32 if spd > 6.5 else 0.48)
		else:
			footstep_timer = 0.0

func show_caught_flash() -> void:
	if flash_overlay == null: return
	flash_overlay.color = Color(1, 0, 0, 0.65)
	var tw := create_tween()
	tw.tween_property(flash_overlay, "color", Color(1, 0, 0, 0.0), 0.9)

func _update_seeker_warning() -> void:
	if warning_label == null: return
	if caught or player_role == "seeker":
		warning_label.text = ""
		return
	var nearest := _find_nearest_seeker()
	if nearest == null:
		warning_label.text = ""
		return
	var d: float = global_position.distance_to(nearest.global_position)
	if d > SEEKER_WARN_DIST:
		warning_label.text = ""
	else:
		var pulse: float = 0.5 + sin(Time.get_ticks_msec() * 0.012) * 0.5
		warning_label.text = "👁️ EBE YAKIN! ~%dm" % int(d)
		warning_label.modulate = Color(1.0, 0.4 + pulse * 0.3, 0.4 + pulse * 0.3)

func _find_nearest_seeker() -> Node3D:
	var nearest: Node3D = null
	var nearest_dist: float = INF
	for n in get_tree().get_nodes_in_group("seekers"):
		if n is Node3D and n != self:
			var d: float = global_position.distance_to((n as Node3D).global_position)
			if d < nearest_dist:
				nearest_dist = d
				nearest = n
	return nearest

func _update_aim() -> void:
	aimed_prop_scene = null
	aimed_prop_name = ""
	# Dövüş modunda objeye dönüş prompt'u yok
	if GameConfig.game_mode == "brawl":
		prompt_label.text = ""
		return
	if ray.is_colliding():
		var body = ray.get_collider()
		if body and body.has_meta("prop_scene"):
			aimed_prop_scene = body.get_meta("prop_scene")
			aimed_prop_name = str(body.get_meta("prop_name", "Obje"))
	if aimed_prop_scene:
		prompt_label.text = "[E] %s'ya dönüş" % aimed_prop_name
	else:
		prompt_label.text = ""

# ── Faz 7: rol + yakalama ──────────────────────────────────────────
func set_role(role: String) -> void:
	player_role = role
	if role == "seeker":
		add_to_group("seekers")
	else:
		if is_in_group("seekers"): remove_from_group("seekers")
	if name_label:
		if role == "seeker":
			name_label.text = "🔴 EBE P" + name
			name_label.modulate = Color(1.0, 0.4, 0.4)
		else:
			name_label.text = ("💀 P" if caught else "🔵 P") + name
			name_label.modulate = (Color(0.7, 0.7, 0.7) if caught
				else Color(0.4, 0.7, 1.0))

func mark_caught(c: bool) -> void:
	caught = c
	if name_label:
		if c:
			name_label.text = "💀 YAKALANDI"
			name_label.modulate = Color(1.0, 0.4, 0.4)
		else:
			name_label.text = ("🔴 EBE P" if player_role == "seeker" else "🔵 P") + name
			name_label.modulate = Color(1.0, 0.4, 0.4) if player_role == "seeker" else Color(0.4, 0.7, 1.0)
	if c:
		# Disguise otomatik açılsın (ebe yakalayınca kurban ortaya çıkar)
		_force_revert_disguise()
		# Görünür kal — ebe "kaldırma" animasyonu (kurban yukarı → geri)
		if model:
			model.visible = true
			var tw := create_tween()
			tw.tween_property(model, "position:y", 1.5, 0.45)   # yukarı kaldır
			tw.tween_interval(0.6)
			tw.tween_property(model, "position:y", 0.0, 0.35)   # geri bırak
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("found")
	else:
		if model: model.position.y = 0.0

func _load_character(char_id: String) -> void:
	# Player.tscn'deki default "Char" Mini male-a. Seçim farklıysa swap.
	if char_id == "" or char_id == "male-a": return
	var path := "res://assets/characters/mini/Models/GLB format/character-%s.glb" % char_id
	if not ResourceLoader.exists(path):
		push_warning("[Player] Mini karakter bulunamadı: %s" % path)
		return
	# ÖNEMLİ: eski Char'ı SAHNEDEN HEMEN çıkar (queue_free deferred → _find_anim eskisini bulurdu)
	var old: Node = model.get_node_or_null("Char")
	if old:
		model.remove_child(old)
		old.queue_free()
	var scene: PackedScene = load(path)
	var inst: Node3D = scene.instantiate()
	inst.name = "Char"
	model.add_child(inst)
	print("[Player] Karakter yüklendi: %s" % char_id)

func _try_enter_exit_vehicle() -> void:
	# Zaten araçtaysam → in
	if current_vehicle and is_instance_valid(current_vehicle):
		var exit_pos = current_vehicle.dismount()
		current_vehicle = null
		if model: model.visible = true
		global_position = exit_pos
		velocity = Vector3.ZERO
		return
	# En yakın aracı bul (12m menzil — kovala / araçların yanına ışınla)
	var best_dist := 12.0
	var nearest: CharacterBody3D = null
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not (v is CharacterBody3D): continue
		var d: float = global_position.distance_to((v as CharacterBody3D).global_position)
		if d < best_dist:
			best_dist = d
			nearest = v
	if nearest and nearest.has_method("mount"):
		nearest.mount(self)
		current_vehicle = nearest
		if model: model.visible = false
		var sfx := get_node_or_null("/root/SoundFX")
		if sfx: sfx.play("confirm")
	else:
		# Hiç araç yakın değilse → en yakın araca ışınla (oyuncuyu zorla bin durumuna sok)
		var any_v: CharacterBody3D = null
		var any_d := 9999.0
		for v in get_tree().get_nodes_in_group("vehicles"):
			if not (v is CharacterBody3D): continue
			var d: float = global_position.distance_to((v as CharacterBody3D).global_position)
			if d < any_d:
				any_d = d
				any_v = v
		if any_v:
			global_position = any_v.global_position + Vector3(0, 2, 2)
			any_v.mount(self)
			current_vehicle = any_v
			if model: model.visible = false
			var sfx2 := get_node_or_null("/root/SoundFX")
			if sfx2: sfx2.play("confirm")

func _force_revert_disguise() -> void:
	if not disguised: return
	for c in disguise_holder.get_children():
		c.queue_free()
	disguise_holder.visible = false
	if model: model.visible = true
	disguised = false

func _try_catch() -> void:
	# Sadece ebenin yakalama hakkı var, multiplayer'da otorite kendisi
	if player_role != "seeker" or caught: return
	if multiplayer.multiplayer_peer == null: return  # solo'da bot yakalar
	# En yakın saklananı bul
	var nearest_id := -1
	var nearest_dist := CATCH_DIST + 0.01
	for p in get_parent().get_children():
		if p == self: continue
		if not (p is CharacterBody3D): continue
		if not ("player_role" in p): continue
		if p.player_role != "hider" or p.caught: continue
		var d: float = global_position.distance_to(p.global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest_id = int(p.name)
	if nearest_id <= 0:
		return
	# Host'a bildir (City.gd doğrular ve yayınlar)
	var city := get_tree().current_scene
	if city and city.has_method("report_catch_attempt"):
		city.report_catch_attempt.rpc_id(1, nearest_id)

# ── Faz 8: Dövüş modu (yumruk + kaldır/at) ──────────────────────
func reset_lives() -> void:
	lives = MAX_LIVES
	if warning_label: warning_label.text = ""

func knockdown(duration: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	if knockdown_time > 0.0: return   # zaten yerdeyim
	knockdown_time = duration
	# Saldırgan yönünden geri tepme (knockback)
	if source_pos != Vector3.ZERO:
		var kb: Vector3 = global_position - source_pos
		kb.y = 0
		if kb.length() > 0.1:
			velocity = kb.normalized() * 7.0 + Vector3(0, 4.5, 0)
	if carried_by:
		if "carrying" in carried_by:
			carried_by.carrying = null
		carried_by = null
	# Yumuşak yana yatma (0.5sn, ease-out)
	if model:
		var tw := create_tween()
		tw.set_ease(Tween.EASE_OUT)
		tw.set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(model, "rotation:z", PI * 0.5, 0.5)
	_show_ko_label("💫 KO")
	# Ses: düşme
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("fall")
	# Kalkmaya 1sn kala "kalkıyor" uyarısı
	if duration > 1.2:
		get_tree().create_timer(duration - 1.0).timeout.connect(func():
			if knockdown_time > 0.0:
				_show_ko_label("⏰ kalkıyor..."))
	# Brawl modunda can düşür (sadece otorite kendi canını yönetir)
	if GameConfig.game_mode == "brawl":
		var am_authority := not GameConfig.is_multiplayer or is_multiplayer_authority()
		if am_authority:
			lives -= 1
			if warning_label:
				if lives > 0:
					warning_label.text = "💔 %d can kaldı" % lives
					warning_label.modulate = Color(1, 0.5, 0.4)
				else:
					warning_label.text = ""
			if lives <= 0:
				# Tüm canlar bitti → caught (oyun bitiyor)
				var city := get_tree().current_scene
				if city and city.has_method("_on_caught"):
					city._on_caught()

func _punch() -> void:
	if GameConfig.game_mode != "brawl": return
	if knockdown_time > 0.0 or caught or carrying != null: return
	# Önümüzde bir karakter ara
	var cam_basis: Basis = Basis(Vector3.UP, look_yaw)
	var fwd: Vector3 = cam_basis * Vector3.FORWARD
	var origin: Vector3 = global_position + Vector3(0, 1.0, 0)
	var nearest: Node = null
	var best_d := PUNCH_RANGE + 0.01
	for n in get_tree().get_nodes_in_group("punchable"):
		if n == self or not (n is Node3D): continue
		var to_n: Vector3 = (n as Node3D).global_position + Vector3(0, 1.0, 0) - origin
		var d: float = to_n.length()
		if d > best_d: continue
		if d > 0.01 and to_n.normalized().dot(fwd) < 0.35: continue
		best_d = d; nearest = n
	# Yumruk animasyonunu HER zaman oynat (hedef olmasa da swing görünsün)
	_do_punch_animation()
	if nearest == null: return
	# Hit efekti (💥 hedefin yanında)
	_spawn_hit_effect((nearest as Node3D).global_position)
	# Solo: doğrudan uygula (knockback için kendi pozisyonumuzu geç). Multiplayer: host'a RPC.
	if GameConfig.is_multiplayer:
		var city := get_tree().current_scene
		var t_name := (nearest as Node).name
		if city and city.has_method("report_punch") and t_name.is_valid_int():
			city.report_punch.rpc_id(1, int(t_name))
	else:
		if nearest.has_method("knockdown"):
			nearest.knockdown(PUNCH_KNOCKDOWN, global_position)
	# Kendine küçük geri tepme
	velocity += -fwd * 1.5

func _pickup_or_throw() -> void:
	if GameConfig.game_mode != "brawl": return
	if knockdown_time > 0.0 or caught: return
	if carrying != null:
		_throw_carried()
	else:
		_try_pickup()

func attach_touch_hud(hud: Control) -> void:
	touch_hud = hud
	if hud.has_signal("jump_pressed"):
		hud.jump_pressed.connect(func(): touch_jump_request = true)
		hud.punch_pressed.connect(_punch)
		hud.pickup_pressed.connect(_pickup_or_throw)
		hud.disguise_pressed.connect(_toggle_disguise)
		hud.catch_pressed.connect(_try_catch)
		if hud.has_signal("vehicle_pressed"):
			hud.vehicle_pressed.connect(_try_enter_exit_vehicle)

func _show_ko_label(text: String) -> void:
	if ko_label == null:
		ko_label = Label3D.new()
		ko_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ko_label.position = Vector3(0, 2.6, 0)
		ko_label.font_size = 56
		ko_label.outline_size = 14
		ko_label.modulate = Color(1, 0.9, 0.3)
		add_child(ko_label)
	ko_label.text = text

func _hide_ko_label() -> void:
	if ko_label:
		ko_label.queue_free()
		ko_label = null

func _do_punch_animation() -> void:
	if model == null: return
	var tw := create_tween()
	tw.tween_property(model, "scale", Vector3(0.85, 0.85, 1.45), 0.09)
	tw.tween_property(model, "scale", Vector3.ONE, 0.18)
	_spawn_fist_visual()
	if Engine.has_singleton("SoundFX") or get_node_or_null("/root/SoundFX"):
		get_node("/root/SoundFX").play("punch")

func _spawn_fist_visual() -> void:
	var cam_basis: Basis = Basis(Vector3.UP, look_yaw)
	var fwd: Vector3 = cam_basis * Vector3.FORWARD
	var start: Vector3 = global_position + Vector3(0, 1.2, 0) + fwd * 0.25
	var end_pos: Vector3 = start + fwd * (PUNCH_RANGE * 0.8)
	var fist := Label3D.new()
	fist.text = "✊"
	fist.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fist.font_size = 72
	fist.outline_size = 6
	fist.modulate = Color(1, 0.85, 0.5)
	fist.position = start
	get_tree().current_scene.add_child(fist)
	var tw := create_tween()
	tw.tween_property(fist, "position", end_pos, 0.10)
	tw.tween_property(fist, "modulate:a", 0.0, 0.10)
	tw.tween_callback(fist.queue_free)

var _carry_indicator: Label3D = null

func _set_carry_indicator(on: bool) -> void:
	if on:
		if _carry_indicator == null:
			_carry_indicator = Label3D.new()
			_carry_indicator.text = "🎒 TAŞIYOR"
			_carry_indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_carry_indicator.position = Vector3(0, 3.4, 0)
			_carry_indicator.font_size = 36
			_carry_indicator.outline_size = 8
			_carry_indicator.modulate = Color(1, 0.85, 0.3)
			add_child(_carry_indicator)
	else:
		if _carry_indicator:
			_carry_indicator.queue_free()
			_carry_indicator = null

func _spawn_hit_effect(at_pos: Vector3) -> void:
	var lbl := Label3D.new()
	lbl.text = "💥"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = at_pos + Vector3(0, 1.2, 0)
	lbl.font_size = 96
	lbl.outline_size = 8
	lbl.modulate = Color(1, 0.85, 0.2)
	get_tree().current_scene.add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position", lbl.position + Vector3(0, 2.5, 0), 0.7)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.7)
	tw.chain().tween_callback(lbl.queue_free)

func _try_pickup() -> void:
	var nearest: Node3D = null
	var best_d := PICKUP_RANGE + 0.01
	for n in get_tree().get_nodes_in_group("punchable"):
		if n == self or not (n is Node3D): continue
		if not ("knockdown_time" in n): continue
		if n.knockdown_time <= 0.0: continue   # sadece yerdekiler
		if n.carried_by != null: continue
		var d: float = global_position.distance_to((n as Node3D).global_position)
		if d < best_d:
			best_d = d; nearest = n
	if nearest == null: return
	carrying = nearest
	nearest.carried_by = self
	_set_carry_indicator(true)

func _throw_carried() -> void:
	var tgt := carrying
	if tgt == null: return
	carrying = null
	tgt.carried_by = null
	_set_carry_indicator(false)
	# Daha makul güç (uzaklara kaybolmasın)
	var cam_basis: Basis = Basis(Vector3.UP, look_yaw)
	var fwd: Vector3 = cam_basis * Vector3.FORWARD
	if "velocity" in tgt:
		tgt.velocity = fwd * 9.0 + Vector3(0, 5.5, 0)
	if "knockdown_time" in tgt:
		tgt.knockdown_time = maxf(tgt.knockdown_time, 1.8)
