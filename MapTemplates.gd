class_name MapTemplates
extends RefCounted
# Hazır harita şablonları — gridmap'e direkt yüklenir.
# Yapı ID'leri main.tscn Builder.structures sırasında:
# 0=road-straight, 1=road-lightpost, 2=road-corner, 3=road-split, 4=road-intersection
# 5=pavement, 6=fountain, 7-10=building-small-a/b/c/d, 11=garage,
# 12=grass, 13=grass-trees, 14=grass-trees-tall

const ROAD_S := 0
const ROAD_L := 1
const ROAD_C := 2
const ROAD_SP := 3
const ROAD_X := 4
const PAVE := 5
const FOUNT := 6
const BLD_A := 7
const BLD_B := 8
const BLD_C := 9
const BLD_D := 10
const GARAGE := 11
const GRASS := 12
const TREE := 13
const TREE_T := 14

const TEMPLATES := [
	{"id": "mahalle", "name": "🏘️ Kenney Mahalle (örnek)", "fn": "tpl_kenney_sample"},
	{"id": "yol_agi", "name": "🛣️ Yol Ağı (geniş)", "fn": "tpl_road_grid"},
	{"id": "park",    "name": "🌳 Park ve Meydan", "fn": "tpl_park"},
	{"id": "yogun",   "name": "🏙️ Yoğun Şehir", "fn": "tpl_dense_city"},
	{"id": "banliyo", "name": "🏡 Banliyö (geniş)", "fn": "tpl_suburb"},
	{"id": "ada",     "name": "🌴 Yeşil Ada", "fn": "tpl_island"},
	{"id": "mega",    "name": "🌆 MEGA Şehir (60×60 dev harita)", "fn": "tpl_mega"},
]

# Her şablon → Array of [x, z, structure_id, orientation]
static func generate(template_id: String) -> Array:
	match template_id:
		"mahalle":    return tpl_kenney_sample()
		"yol_agi":    return tpl_road_grid()
		"park":       return tpl_park()
		"yogun":      return tpl_dense_city()
		"banliyo":    return tpl_suburb()
		"ada":        return tpl_island()
		"mega":       return tpl_mega()
	return []

# 7) MEGA: 60x60 dev harita — yol grid + binalar + park + ağaçlar
static func tpl_mega() -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var half := 30  # 60x60
	# Her 6 cell'de bir yatay+dikey yol
	for x in range(-half, half + 1):
		for z in range(-half, half + 1):
			var on_h_road: bool = (z % 6 == 0)
			var on_v_road: bool = (x % 6 == 0)
			if on_h_road and on_v_road:
				out.append([x, z, ROAD_X, 0])  # kavşak
			elif on_h_road:
				out.append([x, z, ROAD_L if (x % 12 == 0) else ROAD_S, 0])
			elif on_v_road:
				out.append([x, z, ROAD_L if (z % 12 == 0) else ROAD_S, 22])
			else:
				# Yol değil — block içi (bina/çim/ağaç)
				var roll := rng.randf()
				if roll < 0.42:
					out.append([x, z, BLD_A + rng.randi() % 4, 0])
				elif roll < 0.50:
					out.append([x, z, GARAGE, 0])
				elif roll < 0.65:
					out.append([x, z, TREE if rng.randf() < 0.5 else TREE_T, 0])
				elif roll < 0.78:
					out.append([x, z, PAVE, 0])
				elif roll < 0.80:
					out.append([x, z, FOUNT, 0])
				else:
					out.append([x, z, GRASS, 0])
	return out

# 1) Kenney örnek harita — sample map'i yükle
static func tpl_kenney_sample() -> Array:
	var out: Array = []
	var m = ResourceLoader.load("res://sample map/map.res")
	if m and "structures" in m:
		for s in m.structures:
			out.append([s.position.x, s.position.y, s.structure, s.orientation])
	return out

# 2) Geniş yol ağı: + şeklinde yol, köşelerde binalar
static func tpl_road_grid() -> Array:
	var out: Array = []
	# Yatay ana yol (z=0)
	for x in range(-10, 11):
		out.append([x, 0, ROAD_S, 0])
	# Dikey ana yol (x=0)
	for z in range(-10, 11):
		if z == 0: continue
		out.append([0, z, ROAD_S, 22])
	# Kavşak
	out.append([0, 0, ROAD_X, 0])
	# Köşelerde 4 bina kümesi
	var corners = [[-6, -6], [6, -6], [-6, 6], [6, 6]]
	for c in corners:
		for dx in range(0, 4):
			for dz in range(0, 4):
				var bid = BLD_A + ((dx + dz) % 4)
				out.append([c[0] + dx, c[1] + dz, bid, 0])
	# Aralarda çim+ağaç
	for x in range(-3, 4):
		for z in range(-3, 4):
			if x == 0 or z == 0: continue
			if abs(x) < 2 and abs(z) < 2:
				out.append([x, z, PAVE, 0])
			else:
				out.append([x, z, GRASS, 0])
	return out

# 3) Park ve meydan: merkez çeşme + 4 yön kaldırım + çevre ağaç
static func tpl_park() -> Array:
	var out: Array = []
	# Merkez çeşme
	out.append([0, 0, FOUNT, 0])
	# 4 yön kaldırım (haç)
	for d in range(1, 6):
		out.append([d, 0, PAVE, 0])
		out.append([-d, 0, PAVE, 0])
		out.append([0, d, PAVE, 0])
		out.append([0, -d, PAVE, 0])
	# Çevre 12x12 yeşil + ağaçlı alan
	for x in range(-6, 7):
		for z in range(-6, 7):
			if x == 0 or z == 0: continue  # kaldırım
			var dist = sqrt(x * x + z * z)
			if dist > 5.5: continue
			# Dış yüzükte uzun ağaç, iç yüzükte normal ağaç, en içte çim
			if dist > 4.0:
				out.append([x, z, TREE_T, 0])
			elif dist > 2.0:
				out.append([x, z, TREE, 0])
			else:
				out.append([x, z, GRASS, 0])
	return out

# 4) Yoğun şehir: 6x6 grid, her cell 3x3 bina + 1 yol
static func tpl_dense_city() -> Array:
	var out: Array = []
	# Yatay yollar
	for x in range(-12, 13):
		out.append([x, -4, ROAD_S, 0])
		out.append([x, 4, ROAD_S, 0])
	# Dikey yollar
	for z in range(-12, 13):
		if abs(z) == 4: continue
		out.append([-4, z, ROAD_S, 22])
		out.append([4, z, ROAD_S, 22])
	# Kavşaklar
	out.append([-4, -4, ROAD_X, 0]); out.append([4, -4, ROAD_X, 0])
	out.append([-4, 4, ROAD_X, 0]);  out.append([4, 4, ROAD_X, 0])
	# 4 köşede yoğun bina kümesi
	var blocks = [[-10, -10], [6, -10], [-10, 6], [6, 6]]
	for b in blocks:
		for dx in range(0, 4):
			for dz in range(0, 4):
				out.append([b[0] + dx, b[1] + dz, BLD_A + (randi() % 4), 0])
	# Merkez 8x8 mix
	for x in range(-3, 4):
		for z in range(-3, 4):
			if abs(x) > 2 or abs(z) > 2: continue
			out.append([x, z, BLD_A + (abs(x + z) % 4), 0])
	return out

# 5) Banliyö: dağınık ev + bol çim + lambapostlu yol
static func tpl_suburb() -> Array:
	var out: Array = []
	# Yatay lambapostlu yol
	for x in range(-12, 13):
		out.append([x, 0, ROAD_L, 0])
	# Her iki tarafta kaldırım
	for x in range(-12, 13):
		out.append([x, -1, PAVE, 0])
		out.append([x, 1, PAVE, 0])
	# Yolun sağı/solunda binalar + araya çim
	var rng = RandomNumberGenerator.new()
	rng.seed = 1234
	for x in range(-10, 11):
		# Üst sıra (z=2-4)
		for z in range(2, 5):
			if rng.randf() < 0.55:
				out.append([x, z, BLD_A + rng.randi() % 4, 0])
			else:
				out.append([x, z, GRASS if rng.randf() < 0.5 else TREE, 0])
		# Alt sıra (z=-2 to -4)
		for z in range(-4, -1):
			if rng.randf() < 0.55:
				out.append([x, z, BLD_A + rng.randi() % 4, 0])
			else:
				out.append([x, z, GRASS if rng.randf() < 0.5 else TREE, 0])
	return out

# 6) Yeşil ada: orta köy + çevre orman/deniz hissi
static func tpl_island() -> Array:
	var out: Array = []
	# Merkez 5x5 köy
	for x in range(-2, 3):
		for z in range(-2, 3):
			if x == 0 and z == 0:
				out.append([0, 0, FOUNT, 0])
			elif abs(x) <= 1 and abs(z) <= 1:
				out.append([x, z, PAVE, 0])
			else:
				var pos = (x + z) % 4
				out.append([x, z, BLD_A + pos, 0])
	# 5-8 yarıçap orman
	for x in range(-9, 10):
		for z in range(-9, 10):
			var d = sqrt(x * x + z * z)
			if d < 3.0 or d > 8.5: continue
			if abs(x) <= 2 and abs(z) <= 2: continue
			if d < 5.0:
				out.append([x, z, GRASS, 0])
			elif d < 7.0:
				out.append([x, z, TREE, 0])
			else:
				out.append([x, z, TREE_T, 0])
	return out
