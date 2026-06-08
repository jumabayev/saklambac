extends CharacterBody3D
# AI ebe — şehirde dolaşır, oyuncuyu görürse kovalar, yakalarsa caught sinyali.
# Oyuncu DISGUISE'liyse + duruyorsa botun görüşü kısalır → saklanmak işe yarar.

const SPEED := 5.2
const CATCH_DIST := 1.4         # daha yakın temas (gerçekçi)
const VISION := 22.0
const VISION_DISGUISED_STILL := 4.5
const GRAVITY := 18.0
const TURN := 9.0
const WANDER_RANGE := 22.0
var spawn_position: Vector3 = Vector3.ZERO  # killzone respawn için

signal caught_player

@onready var model: Node3D = $Model

var target: Node3D = null     # Player referansı
var active := false
var wander_target := Vector3.INF
var rng := RandomNumberGenerator.new()

# Dövüş modu durumları
var knockdown_time: float = 0.0
var carried_by: Node3D = null
var punch_cooldown: float = 0.0  # brawl modda yumruk arası bekleme
var anim: AnimationPlayer = null
var anim_walk := ""
var anim_idle := ""
var current_anim := ""

func _ready() -> void:
	rng.randomize()
	add_to_group("punchable")
	anim = _find_anim(model)
	if anim:
		var names := anim.get_animation_list()
		anim_idle = _pick(names, ["idle", "Idle", "IDLE", "stand"])
		anim_walk = _pick(names, ["walk", "Walk", "walking"])
		for n in [anim_idle, anim_walk]:
			if n != "" and anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_play(anim_idle)
	# isim etiketi (üstte "EBE")
	var lbl := Label3D.new()
	lbl.text = "🔴 EBE"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0, 2.2, 0)
	lbl.font_size = 48
	lbl.outline_size = 12
	lbl.modulate = Color(1, 0.4, 0.4)
	add_child(lbl)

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

func _play(n: String) -> void:
	if anim == null or n == "" or n == current_anim: return
	anim.play(n, 0.15)
	current_anim = n

func set_active(a: bool) -> void:
	active = a
	if a:
		if not is_in_group("seekers"): add_to_group("seekers")
	else:
		velocity = Vector3.ZERO
		if is_in_group("seekers"): remove_from_group("seekers")

func _physics_process(delta: float) -> void:
	# Killzone: denize/uçuruma düştüysek spawn'a geri ışınla
	if global_position.y < -8.0:
		var sp := spawn_position if spawn_position != Vector3.ZERO else Vector3(0, 2, 0)
		global_position = sp + Vector3(0, 2, 0)
		velocity = Vector3.ZERO
		knockdown_time = 0.0
		_hide_ko_label()
		wander_target = Vector3.INF
		return

	# Taşınıyorsak taşıyıcının üstünde dur
	if carried_by != null and is_instance_valid(carried_by):
		var cb_basis: Basis = Basis(Vector3.UP, carried_by.look_yaw) if "look_yaw" in carried_by else carried_by.global_transform.basis
		var fwd: Vector3 = cb_basis * Vector3.FORWARD
		global_position = carried_by.global_position + Vector3(0, 1.8, 0) + fwd * 0.5
		velocity = Vector3.ZERO
		move_and_slide()
		return

	# Knockdown: yerde dur (knockback velocity fiziksel ilerler, sonra sürtünmeyle durur)
	if knockdown_time > 0.0:
		knockdown_time -= delta
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0
			velocity.x = lerpf(velocity.x, 0.0, 6.0 * delta)
			velocity.z = lerpf(velocity.z, 0.0, 6.0 * delta)
		move_and_slide()
		if knockdown_time <= 0.0 and model:
			var tw := create_tween()
			tw.set_ease(Tween.EASE_OUT)
			tw.set_trans(Tween.TRANS_BACK)
			tw.tween_property(model, "rotation:z", 0.0, 0.45)
			tw.parallel().tween_property(model, "position:y", 0.0, 0.4)
			_hide_ko_label()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if not active or target == null:
		velocity.x = 0; velocity.z = 0
		move_and_slide()
		_play(anim_idle)
		return

	var to_p: Vector3 = target.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()

	# Görüş menzili: disguise + duruyor → çok kısa, yoksa normal
	var p_speed := 0.0
	if "velocity" in target:
		p_speed = Vector2(target.velocity.x, target.velocity.z).length()
	var disguised := false
	if "disguised" in target:
		disguised = target.disguised
	var sight: float = VISION_DISGUISED_STILL if (disguised and p_speed < 1.0) else VISION

	# punch cooldown'u say
	if punch_cooldown > 0.0:
		punch_cooldown -= delta

	var chase := dist < sight
	if chase and dist < CATCH_DIST:
		if GameConfig.game_mode == "brawl":
			# Dövüş modu: yumruk at + KISA geri çekil (oyuncu görsün)
			if punch_cooldown <= 0.0 and target.has_method("knockdown"):
				target.knockdown(2.5, global_position)
				punch_cooldown = 5.0
				# Lunge + görünür ✊ el
				if model:
					var ptw := create_tween()
					ptw.tween_property(model, "scale", Vector3(0.85, 0.85, 1.45), 0.09)
					ptw.tween_property(model, "scale", Vector3.ONE, 0.18)
				_spawn_fist_toward(target.global_position)
				var sfx := get_node_or_null("/root/SoundFX")
				if sfx: sfx.play("punch")
				# Çok az geri çekil — yakında dur ki oyuncu seni görsün
				var back_dir: Vector3 = -to_p.normalized()
				wander_target = global_position + back_dir * 3.5
		else:
			# Klasik: ebe oyuncuyu kaldırır (yakalandın → ortaya çık + lift animasyonu)
			if target.has_method("mark_caught"):
				target.mark_caught(true)
			# Bot da animasyon hissi versin — kısa lunge
			if model:
				var ptw := create_tween()
				ptw.tween_property(model, "scale", Vector3(0.9, 1.2, 0.9), 0.15)
				ptw.tween_property(model, "scale", Vector3.ONE, 0.2)
			caught_player.emit()
			active = false
		velocity.x = 0; velocity.z = 0
		move_and_slide()
		return

	var dir: Vector3 = Vector3.ZERO
	if chase:
		dir = to_p.normalized()
	else:
		if wander_target == Vector3.INF or wander_target.distance_to(global_position) < 2.5:
			wander_target = global_position + Vector3(
				rng.randf_range(-WANDER_RANGE, WANDER_RANGE), 0,
				rng.randf_range(-WANDER_RANGE, WANDER_RANGE))
		dir = wander_target - global_position
		dir.y = 0
		if dir.length() > 0.001:
			dir = dir.normalized()

	# Mesh dön (Kenney mesh forward = +Z)
	if dir.length() > 0.1 and model:
		var tgt_yaw := atan2(dir.x, dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, tgt_yaw, TURN * delta)

	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	move_and_slide()

	# Stuck → yeni wander hedefi
	if Vector2(velocity.x, velocity.z).length() < 0.5 and not chase:
		wander_target = Vector3.INF

	_play(anim_walk if Vector2(velocity.x, velocity.z).length() > 0.5 else anim_idle)

var ko_label: Label3D = null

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

func _spawn_fist_toward(target_pos: Vector3) -> void:
	var dir: Vector3 = target_pos - global_position
	dir.y = 0
	if dir.length() < 0.01: return
	dir = dir.normalized()
	var start: Vector3 = global_position + Vector3(0, 1.2, 0) + dir * 0.25
	var end_pos: Vector3 = start + dir * 1.4
	var fist := Label3D.new()
	fist.text = "✊"
	fist.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fist.font_size = 72
	fist.outline_size = 6
	fist.modulate = Color(1, 0.5, 0.5)
	fist.position = start
	get_tree().current_scene.add_child(fist)
	var tw := create_tween()
	tw.tween_property(fist, "position", end_pos, 0.10)
	tw.tween_property(fist, "modulate:a", 0.0, 0.10)
	tw.tween_callback(fist.queue_free)

func knockdown(duration: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	if knockdown_time > 0.0: return
	knockdown_time = duration
	# Knockback
	if source_pos != Vector3.ZERO:
		var kb: Vector3 = global_position - source_pos
		kb.y = 0
		if kb.length() > 0.1:
			velocity = kb.normalized() * 7.0 + Vector3(0, 4.5, 0)
	if carried_by:
		if "carrying" in carried_by:
			carried_by.carrying = null
		carried_by = null
	if model:
		var tw := create_tween()
		tw.set_ease(Tween.EASE_OUT)
		tw.set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(model, "rotation:z", PI * 0.5, 0.5)
	_show_ko_label("💫 KO")
	var sfx := get_node_or_null("/root/SoundFX")
	if sfx: sfx.play("fall")
	if duration > 1.2:
		get_tree().create_timer(duration - 1.0).timeout.connect(func():
			if knockdown_time > 0.0:
				_show_ko_label("⏰ kalkıyor..."))
