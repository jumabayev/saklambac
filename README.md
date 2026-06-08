# Saklambaç 3D

Çok-oyunculu 3D saklambaç + kovalamaca oyunu. **Motor: Godot 4.6.3** (GDScript).
Vizyon: **Wobbly Life × Prop Hunt**.

📥 **Android APK indir:** [Releases sayfası](../../releases/latest)

---

## Özellikler

- 🏙️ 3D şehir haritası — Kenney City Builder, 4 boyut (6×6 / 8×8 / 12×12 / Özel)
- 🌐 Multiplayer (ENet UDP, host-otoriter), LAN'da otomatik sunucu bulma (UDP broadcast)
- 🫣 **Saklambaç modu**: F ile yakala → "kaldırma" → spectator olur
- 🥊 **Kovalamaca modu**: Q yumruk → knockdown → G kaldır/at → 3 can
- 🚗 8 farklı renkli AI araba sokakta dolaşıyor (Kenney Car Kit, yol grafı takip)
- ✈️ AI uçak şehir üstünde daire çiziyor
- 🎮 V tuşu / 🚗 ARAÇ butonu ile araca bin/in — gerçek sürüş fiziği
- 🎨 Harita Editörü — **712 Kenney CC0 asset** (Nature, Furniture, Survival, Pirate, Castle)
- 📱 Android desteği — sanal joystick + 7 dokunmatik aksiyon butonu
- 🎵 Kenney CC0 ses paketi (punch, fall, found, footstep, whistle, click)

---

## Proje Yapısı

```
saklambac3d/
├── lobby.tscn / Lobby.gd       — Ad/IP/harita/mod seçimi, host/katıl/solo
├── city.tscn  / City.gd        — Şehir kurulumu, oyun döngüsü, RPC'ler
├── Player.tscn / Player.gd     — CharacterBody3D, hareket, anim, disguise
├── Bot.tscn / Bot.gd           — AI ebe (solo modu)
├── Car.tscn / Plane.tscn       — Araçlar (CharacterBody3D)
├── Vehicle.gd                  — Base araç sınıfı (AI + player input)
├── TouchHUD.tscn / TouchHUD.gd — Android joystick + butonlar
├── MapTemplates.gd             — Hazır harita şablonları
├── GameConfig.gd               — Autoload, lobi→city ayar geçişi
├── DesignerHUD.gd              — Harita editörü UI (palette, kategori, save)
├── scenes/main.tscn            — Editör sahnesi (saklambac_editor.exe)
├── scripts/builder.gd          — GridMap builder + library scanner
├── models/                     — Kenney City Builder (yol, bina) — CC0
├── models/vehicles/            — Kenney Car Kit (sedan, taxi, polis) — CC0
├── models/library/             — 697 Kenney CC0 asset (5 kit)
│   ├── castle/     (76 .glb)
│   ├── furniture/  (140 .glb)
│   ├── nature/     (329 .glb)
│   ├── pirate/     (72 .glb)
│   └── survival/   (80 .glb)
├── assets/sounds/              — Kenney Impact + Interface sounds (CC0)
└── assets/characters/mini/     — Kenney Mini Characters (12 karakter, CC0)
```

---

## Çalıştırma

```powershell
$godot = "C:\Users\<user>\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*\Godot_v4.6.3-stable_win64.exe"
$proj  = "<path>\saklambac3d"

# Oyunu çalıştır
& $godot --path $proj

# Godot Editor aç
& $godot --editor --path $proj

# Script parse kontrol
& $godot --path $proj --headless --quit
```

## Build (Release)

```powershell
# Windows Desktop EXE
& $godot --path $proj --headless --export-release "Windows Desktop" "$proj\saklambac.exe"

# Windows Editor EXE (sadece harita tasarım)
& $godot --path $proj --headless --export-release "Windows Editor" "$proj\saklambac_editor.exe"

# Android APK (debug keystore ile release imzalı, ~81 MB)
& $godot --path $proj --headless --export-release "Android" "$proj\saklambac.apk"

# Emülatöre kur + başlat
$adb = "C:\Users\<user>\develop\android-sdk\platform-tools\adb.exe"
& $adb install -r "$proj\saklambac.apk"
& $adb shell monkey -p com.saklambac.game -c android.intent.category.LAUNCHER 1
```

### Android Build Önkoşulları

- **JDK:** Android Studio JBR — `C:\Program Files\Android\Android Studio\jbr` (OpenJDK 21)
- **Android SDK:** `C:\Users\<user>\develop\android-sdk` (build-tools 36.1.0+, platform-tools)
- **Export templates:** `%APPDATA%\Godot\export_templates\4.6.3.stable\`
- **Editor settings:** `%APPDATA%\Godot\editor_settings-4.6.tres` — `java_sdk_path` + `android_sdk_path` ayarlı
- **Debug keystore:** `%APPDATA%\Godot\keystores\debug.keystore` (otomatik üretildi)

## Multiplayer Testi

1. PC1 host olur:
   ```
   saklambac.exe → Ad gir → 🏠 Oda Kur
   ```
2. PC2 (veya Android telefon) aynı WiFi'da:
   ```
   ipconfig ile PC1'in IPv4'ünü öğren
   saklambac.exe / APK → IP gir → 🔗 Odaya Katıl
   ```
3. Sunucu adı yeşil listede otomatik çıkar (UDP broadcast 8091).
4. ENet UDP port: **8090**.

## Mimari

- **Motor:** Godot 4.6.3 + Forward+ (desktop) / Mobile (Android)
- **Multiplayer:** ENet (UDP), host-otoriter. Host: peer_id=1
- **Sync:** Statik MultiplayerSpawner (city.tscn'de), MultiplayerSynchronizer pozisyon+rotation @ 20 Hz
- **Authority:** Her Player'ın authority'si kendi peer_id; sync child'a manuel set edilir
- **Solo:** ENet peer YOK; tek oyuncu + bot
- **Vehicle AI:** Sadece host'ta çalışır (multiplayer'da client CPU rahatlasın)

## Tuzaklar (Lessons Learned)

- **MultiplayerSync authority:** Runtime'da `add_child(sync)` sonrası `sync.set_multiplayer_authority(parent_auth)` zorunlu — default 1 olur
- **Color.hex():** Godot 4.6'da `hex8()` YOK → `Color.hex((rgb << 8) | 0xFF)`
- **class_name** reimport gecikmesi → yeni helper script için `const X = preload("res://X.gd")`
- **maxf/minf:** Float için `maxf`, int için `maxi`. `max()` Variant döner
- **ETC2 ASTC:** Android için `rendering/textures/vram_compression/import_etc2_astc=true` zorunlu
- **PCK'da .glb yok:** Library scanner hem `.glb` hem `.glb.import` yakalamalı (PCK'da sadece `.import` görünür)
- **Mesh forward:** Kenney +Z forward → `target_yaw = atan2(move.x, move.z)`
- **Killzone:** `global_position.y < -8` → `spawn_position`'a ışınla

## Asset Lisansları

Tüm assetler **CC0** (Creative Commons Zero — atıfsız kullanılabilir):

| Paket | Kullanım |
|---|---|
| [Kenney City Builder](https://kenney.nl/assets/city-kit-suburban) | Yol, bina, çim |
| [Kenney Mini Characters](https://kenney.nl/assets/mini-characters) | Karakterler |
| [Kenney Car Kit](https://kenney.nl/assets/car-kit) | Araçlar |
| [Kenney Nature/Furniture/Survival/Pirate/Castle Kit](https://kenney.nl/assets) | Editör kütüphanesi |
| [Kenney Impact + Interface Sounds](https://kenney.nl/assets) | Ses efektleri |

## Yeni Asset Eklemek

`models/library/<paket_adı>/` klasörü aç, `.glb` dosyalarını içine at. Editör başlangıçta otomatik tarar ve palette'e ekler.

**Polygon pro:** Synty POLYGON City FBX'lerini `models/library/polygon_city/` altına at → Godot otomatik FBX→GLB dönüştürür, editörde "Polygon City" sekmesi çıkar.

## Versiyon

**v0.5.0** — Sunucu otomatik bulma + araçlar + harita editörü (712 asset)
