extends Node
# Lobi → City arası ayar geçişi (autoload singleton).

var player_name := "Oyuncu"
var map_id := "sehir_buyuk"
var is_multiplayer := false   # false=solo (bot), true=ENet multiplayer
var port := 8090
var game_mode := "classic"    # "classic" = saklambaç · "brawl" = kovalamaca
var hide_seconds := 15        # SAKLAN fazı süresi
var seek_seconds := 90        # ARANIYOR fazı süresi
var character_id := "male-a"  # seçilen Kenney Mini karakteri (haritaya uygun, animasyonlu)

# 12 Kenney Mini Character (CC0) — haritaya uygun boyut + idle/walk/sprint animasyonları dahili
const CHARACTERS := [
	{"id": "male-a",   "name": "👦 Erkek A"},
	{"id": "male-b",   "name": "👦 Erkek B (gözlüklü)"},
	{"id": "male-c",   "name": "👨 Erkek C"},
	{"id": "male-d",   "name": "👨 Erkek D"},
	{"id": "male-e",   "name": "👴 Erkek E"},
	{"id": "male-f",   "name": "🧒 Erkek F"},
	{"id": "female-a", "name": "👧 Kız A"},
	{"id": "female-b", "name": "👧 Kız B"},
	{"id": "female-c", "name": "👩 Kız C"},
	{"id": "female-d", "name": "👩 Kız D"},
	{"id": "female-e", "name": "👵 Kız E"},
	{"id": "female-f", "name": "🧒 Kız F"},
]

const MODES := [
	{"id": "classic", "name": "🫣 Saklambaç"},
	{"id": "brawl",   "name": "🥊 Kovalamaca"},
]

# Harita seçenekleri — sadece BÜYÜK haritalar (küçükler kaldırıldı: 2026-06-04)
const MAPS := [
	{"id": "sehir_buyuk", "name": "🌆 Büyük Şehir (6×6)",         "replica": 6, "mountains": true, "sea": true, "custom": false},
	{"id": "metropol",    "name": "🌃 Metropol (8×8)",            "replica": 8, "mountains": true, "sea": true, "custom": false},
	{"id": "open_world",  "name": "🌍 Açık Dünya (12×12, dev)",    "replica": 12, "mountains": true, "sea": true, "custom": false},
	{"id": "ozel",        "name": "✏️ Özel Harita (tasarladığın)", "replica": 1, "mountains": true, "sea": true, "custom": true},
]

func map_config() -> Dictionary:
	for m in MAPS:
		if m.id == map_id:
			return m
	return MAPS[0]
