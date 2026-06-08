extends Control
# Sağ alt mini harita: bina rect'leri + oyuncu (sarı) + ebe (kırmızı).

const MAP_SIZE := Vector2(220.0, 220.0)
const MARGIN := 14.0

var bounds: Rect2 = Rect2(0, 0, 100, 100)
var building_rects: Array = []   # Array[Rect2] dünya koordinatlarında (x, z, w, h)
var player_ref: Node3D = null
var bot_ref: Node3D = null
var other_players_root: Node3D = null  # multiplayer için

func _ready() -> void:
	custom_minimum_size = MAP_SIZE
	size = MAP_SIZE
	anchor_left = 1.0; anchor_right = 1.0
	anchor_top = 1.0; anchor_bottom = 1.0
	position = Vector2(-MAP_SIZE.x - MARGIN, -MAP_SIZE.y - MARGIN)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	# arka plan + çerçeve
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color(0.04, 0.12, 0.06, 0.88))
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color(0.35, 0.75, 0.45), false, 2.0)
	# başlık
	var f := ThemeDB.fallback_font
	if f:
		draw_string(f, Vector2(8, 16), "🗺️ Harita",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.85))

	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0: return
	var sx: float = MAP_SIZE.x / bounds.size.x
	var sy: float = MAP_SIZE.y / bounds.size.y

	# binalar (tan)
	var bcol := Color(0.62, 0.50, 0.40, 0.95)
	for r in building_rects:
		var px: float = (r.position.x - bounds.position.x) * sx
		var py: float = (r.position.y - bounds.position.y) * sy
		var bw: float = maxf(1.0, r.size.x * sx)
		var bh: float = maxf(1.0, r.size.y * sy)
		draw_rect(Rect2(Vector2(px, py), Vector2(bw, bh)), bcol)

	# diğer multiplayer oyuncuları (mavi)
	if other_players_root and is_instance_valid(other_players_root):
		for c in other_players_root.get_children():
			if not (c is Node3D): continue
			if c == player_ref: continue
			var pos := _w2m(c.global_position, sx, sy)
			draw_circle(pos, 5.0, Color(0.3, 0.7, 1.0))
			draw_circle(pos, 5.0, Color(0, 0, 0), false, 1.2)

	# ebe (kırmızı) — büyük ve net göster, ekran dışına çıkmasın diye clamp
	if bot_ref and is_instance_valid(bot_ref):
		var bp_raw := _w2m(bot_ref.global_position, sx, sy)
		var bp := Vector2(
			clampf(bp_raw.x, 8.0, MAP_SIZE.x - 8.0),
			clampf(bp_raw.y, 8.0, MAP_SIZE.y - 8.0))
		# nabız halkası — büyük dış gölge
		var pulse: float = 16.0 + sin(Time.get_ticks_msec() * 0.006) * 4.0
		draw_circle(bp, pulse, Color(1.0, 0.25, 0.25, 0.30))
		# ana kırmızı nokta
		draw_circle(bp, 10.0, Color(1.0, 0.25, 0.25))
		draw_circle(bp, 10.0, Color(0, 0, 0), false, 2.0)
		# EBE yazısı
		if f:
			draw_string(f, bp + Vector2(-14, 22), "EBE",
				HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color(1, 0.5, 0.5))
		# ekran dışındaysa ufak ok çiz (yön belli olsun)
		if bp_raw != bp:
			draw_circle(bp, 6.0, Color(1, 1, 0))  # küçük sarı = "burada değil, bu yönde"

	# sen (sarı)
	if player_ref and is_instance_valid(player_ref):
		var pp := _w2m(player_ref.global_position, sx, sy)
		draw_circle(pp, 6.0, Color(1.0, 0.9, 0.2))
		draw_circle(pp, 6.0, Color(0, 0, 0), false, 1.5)

func _w2m(v: Vector3, sx: float, sy: float) -> Vector2:
	return Vector2(
		(v.x - bounds.position.x) * sx,
		(v.z - bounds.position.y) * sy)
