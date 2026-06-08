# 📱 Android Export Rehberi — Saklambaç 3D

## Önkoşullar (tek seferlik kurulum)

### 1. JDK 17 (Android için gerekli)
```powershell
winget install --id Microsoft.OpenJDK.17
```
Yeniden başlatma sonrası `java -version` çıktısı 17 olmalı.

### 2. Android SDK + Build Tools
**En kolay yol:** Android Studio kur (SDK Manager dahil):
```powershell
winget install --id Google.AndroidStudio
```
Açtıktan sonra: **More Actions → SDK Manager**
- Android SDK Platform-Tools ✓
- Android SDK Build-Tools 34 ✓
- Platform: Android 14 (API 34) ✓
- NDK (Side by side) — opsiyonel

**Veya komut satırı SDK** (Studio'suz):
```powershell
winget install --id Google.Android.SDK
```

### 3. Godot Editor Ayarları
Godot'u aç → **Editor → Editor Settings → Export → Android**:
- Java SDK Path: `C:\Program Files\Microsoft\jdk-17.x.x\` (JDK yolunu seç)
- Android SDK Path: `C:\Users\<username>\AppData\Local\Android\Sdk`
- Debug Keystore: otomatik üretilir (kalsın)

### 4. Android Export Şablonu (Godot içinden)
**Editor → Manage Export Templates → Download** (~250MB)
veya tek seferlik komut:
```powershell
$godot = "C:\Users\Super\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.3-stable_win64.exe"
& $godot --headless --install-android-build-template
```

## Export Preset Tanımla
Godot'ta aç → **Project → Export → Add → Android**:
- Architectures: ☑ `armeabi-v7a` ☑ `arm64-v8a`
- Permissions: ☑ Internet (multiplayer için)
- Package/Unique Name: `com.saklambac.game`
- Min SDK: 21, Target SDK: 34

## APK Build
İki yol:

### A) Godot içinden (kolay)
**Project → Export → Android → Export Project** (APK dosyası seç)
- Debug build (kendi keystore ile)
- USB'den telefona aktarıp kur

### B) CLI (otomasyon)
```powershell
$proj = "C:\Users\Super\Documents\projects\python\saklambac\saklambac3d"
$godot = "C:\Users\Super\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.3-stable_win64.exe"
& $godot --path $proj --headless --export-debug "Android" "$proj\saklambac.apk"
```

## Telefona Kur ve Çalıştır
1. Telefonun **Geliştirici Modu**'nu aç (Ayarlar → Telefon Hakkında → Build Number 7 kez)
2. **USB Debugging** aç
3. USB ile bağla
4. `adb install saklambac.apk` veya APK'yi telefona aktar dosya yöneticisinden kur

## LAN Multiplayer (3-4 kişi)
1. Tüm telefonlar **aynı WiFi'da** olsun
2. Biri **🏠 Oda Kur** seç → harita + mod seç
3. Host'un IP'sini öğren:
   - Windows: `ipconfig` → "IPv4 Address" (örn. `192.168.1.42`)
   - Android: Ayarlar → WiFi → bağlı ağa dokun → "IP address"
4. Diğer telefonlar lobide o IP'yi gir → **🚪 Odaya Katıl**
5. ENet 4-8 oyuncu sorunsuz çeker

## Dokunmatik Kontroller (otomatik aktif)
- 📍 Sol yarı: parmağı bastığın yerden sanal joystick belirir, sürükle = hareket
- 👁️ Sağ yarı: parmağı sürükle = kamerayı döndür
- Sağ alt butonlar:
  - 🦘 ZIP, 🥊 Q yumruk, 🎒 G kaldır/at, 🌳 E saklan, 🎯 F yakala, 🏃 KOŞ (toggle)

## Sık Sorunlar
- **APK kurulamadı:** "Unknown Sources" izni ver veya `adb install -r`
- **WiFi'de görüş yok:** Telefonların aynı subnet'te olduğundan emin ol, router AP isolation kapalı olmalı
- **Performans:** Ayarlar → "Reduce shadows" veya Forward Mobile renderer'a geç (proje ayarlarında)
- **Mouse capture hatası:** Mobilde kapalı (kodda `OS.has_feature("mobile")` ile geçildi)
