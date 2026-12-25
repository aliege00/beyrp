# ANDROID_EXPORT.md — APK'yı kendi bilgisayarında üretmek

Bu doküman senin bilgisayarında yapacağın adımları anlatır. Bu geliştirme
ortamında Android SDK **kurulmadı**, export template'leri de **indirilmedi**.
Hiçbir şey burada doğrulanmadı: aşağıdaki her sayı Godot'un 4.7 dokümanından
alındı (20 Aralık 2026'da okundu):

- <https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html>
- <https://docs.godotengine.org/en/stable/tutorials/export/one-click_deploy.html>

## 1. Sürümler

| Araç | Sürüm | Not |
|---|---|---|
| Godot | **4.7.2-stable** (`ed1daf0bf`), .NET olmayan | Proje bu sürüme sabit. Export template'leri **tam aynı** sürüm olmalı. |
| OpenJDK | **17** | Daha yükseği de desteklenir, doküman 17 öneriyor. |
| Android SDK Platform-Tools | **35.0.0** veya üstü | `adb` buradadır. |
| Android SDK Build-Tools | **35.0.1** | |
| Android SDK Platform | **35** (`platforms;android-35`) | |
| Android SDK Command-line Tools | en son | |
| NDK | **r28b** (`28.1.13356709`) | Sadece Gradle ile AAB üretirken gerekir. |
| CMake | **3.10.2.4988404** | Aynı şekilde Gradle için. |
| Android Studio | Iguana (2023.2.1) veya üstü | SDK'yı grafik arayüzle kurmak için. |

Linux'ta dağıtımın paket deposundaki Android SDK'yı kullanma; doküman onu
eski olduğu için önermiyor.

## 2. Android SDK'yı kur

**Kolay yol:** Android Studio'yu kur, bir kez aç, SDK Manager'dan yukarıdaki
paketleri işaretle.

**Komut satırı yolu:** command-line tools paketini indir, sonra:

```bash
sdkmanager --sdk_root=<android_sdk_path> "platform-tools" "build-tools;35.0.1" \
  "platforms;android-35" "cmdline-tools;latest" "cmake;3.10.2.4988404" \
  "ndk;28.1.13356709"
```

## 3. Godot'ya yolları tanıt

Godot'da **Editör → Editor Settings → Android**:

- **Java SDK Path**: OpenJDK 17'nin kurulduğu klasör.
- **Android SDK Path**: SDK klasörü. İçinde `platform-tools/adb` olmalı.

Bu iki yol kullanıcı ayarıdır, projeye yazılmaz.

## 4. Export template'lerini indir

**Editor → Manage Export Templates → Download and Install.** Sürüm 4.7.2
olmalı. Yaklaşık 1 GB. (Bu depoda template yok; `.gitignore` kapsamı dışında
tutuluyor, indirmek senin adımın.)

## 5. Export preset'i

`export_presets.cfg` artık depoda ve hazır: presetin adı **Android**, paket adı
`com.beyrp.game`, çıktı `build/beyrp-debug.apk`, Gradle kapalı, yalnız
`arm64-v8a`. Keystore alanları **boş**; ne anahtar ne şifre depoya girer
(`.gitignore`: `*.keystore`, `*.jks`).

İstersen **Project → Export** ile değiştir. Bu proje için:

- **Options → Gradle → Use Gradle Build**: **kapalı** (APK için gerekmez).
- **Options → Keystore → Debug**: boş bırak. Godot, SDK'nın debug
  keystore'unu kullanır. Yoksa kendin üret:

  ```bash
  keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \
    -keystore ~/.android/debug.keystore -storepass android \
    -dname "CN=Android Debug,O=Android,C=US" -validity 9999 \
    -deststoretype pkcs12
  ```

  Sonra **Keystore → Debug** alanına yolunu yaz. Debug kullanıcı adı
  `androiddebugkey`, şifre `android`.
- **Options → Package → Unique Name**: `com.<senin_adin>.beyrp` gibi ters
  alan adı. Telefonda aynı paket adı farklı anahtarla kuruluysa Godot
  "Could not install to device" der; önce eski uygulamayı kaldır.
- **Options → Version → Version Code / Name**: `1` / `0.1.0`.
- **Options → Screen → Orientation**: oyunun yönü `project.godot` içindeki
  `display/window/handheld/orientation=4` ayarından gelir: sensör yatay, yani
  yatay ve iki yöne döner. Preset'te ayrı bir yön ayarı varsa yatay bırak.
- **Runnable** kutusunu işaretle (tek tıkla kurulum için).

Preset depoda olduğu için her makinede yeniden oluşturman gerekmez. Yalnız
keystore yolunu kendi makinende bir kez seç.

## 6. Telefonu hazırla

1. **Ayarlar → Telefon hakkında → Yapı numarası**'na 7 kez dokun: geliştirici
   seçenekleri açılır.
2. **Geliştirici seçenekleri → USB ile hata ayıklama**'yı aç.
3. USB kabloyla bağla, telefonda çıkan izin penceresini onayla.
4. Bilgisayarda:

   ```bash
   adb devices
   ```

   Listede `device` yazmalı. `unauthorized` yazarsa telefonu aç ve izni onayla.
   Linux'ta cihaz hiç görünmüyorsa udev kuralları eksiktir.

## 7. APK'yı üret ve telefona at

Betik her şeyi sırayla yapar: araçları kontrol eder, eksikleri listeler, debug
keystore'u üretir, dünyayı bake eder, `--export-debug` ile APK'yı yazar,
`adb install -r` ile kurar ve filtreli `adb logcat` açar.

```bash
# Linux / macOS
tools/export_android.sh --dry-run   # yalnız kontrol, hiçbir şey kurmaz
GODOT=$HOME/tools/Godot_v4.7.2-stable_linux.x86_64 tools/export_android.sh

# Windows PowerShell
.\tools\export_android.ps1 -DryRun
.\tools\export_android.ps1
```

`--dry-run` bu geliştirme ortamında çalıştırıldı: Godot, SDK, template ve JDK
yoktu, betik hepsini **MISS** olarak listeledi ve **exit 0** verdi. Gerçek
kurulum ve export burada denenmedi.

**Tek tık:** Editörün sağ üstünde Android simgesi çıkar (preset Runnable ve
cihaz bağlıysa). Bas: export eder, kurar, debug modda çalıştırır.

**Elle:**

```bash
# Project → Export → Export Project… → build/beyrp-debug.apk
adb install -r build/beyrp-debug.apk
```

Kabloyu kullanmak istemezsen APK'yı telefona kopyala, dosya yöneticisinden aç.
"Bilinmeyen kaynaklara izin ver" isteyebilir.

## 8. Telefonda kontrol et

- **Üç parmakla ekrana dokun**: debug paneli açılır/kapanır (FPS, fizik ms,
  draw call, nesne, hız). Telefonda klavye olmadığı için F3 yerine bu var.
- **Dört parmakla dokun**: ekran görüntüsü ve `.txt` raporu
  `user://screenshots/` altına yazılır. F12 de aynısını yapar.
- **F10** (USB klavye): geliştirici menüsü. Bölgeye ışınlan, kalite, NPC ve saat.
- **Ayarlar → HATA RAPORU**: günlük yolu ve son 50 satır.
- Log ve ekran görüntülerini çekmek için:

  ```bash
  adb pull /data/data/com.beyrp.game/files/screenshots
  adb pull /data/data/com.beyrp.game/files/logs
  ```
- Hedef: 60 FPS, fizik ≤ 4 ms, draw call ≤ 350. Bunlar `DESIGN.md` içindeki
  bütçe.
- Debug panelinde `Zemin` satırı görünmeli. Yeni bir telefonda **LOW** yazar
  (`ground/quality=-1`, Android'de LOW seçilir). `HIGH` yazıyorsa
  `user://settings.cfg` içinde eski bir `ground_quality` değeri vardır.
- Doku belleği: zemin array'leri ve karakter dokuları `compress/mode=2` ile
  VRAM sıkıştırmalı import edilir (ETC2/ASTC, `import_etc2_astc=true`). APK'da
  `.etc2.ctex` / `.etc2.ctexarray` dosyaları kullanılır. İlk açılışta zemin
  pembe veya siyahsa Godot'yu bir kez editörde açıp importu tamamla.
- Gaz/fren/bin butonları ve joystick güvenli alan içinde olmalı; çentik varsa
  yerleşimi kontrol et.

## 9. Bilinen eksikler

- Export template'leri ve Android SDK bu ortamda kurulu değil. Betik yalnız
  `--dry-run` ile denendi; gerçek export, kurulum ve telefon testi yapılmadı.
- Preset'in Godot 4.7.2 tarafından okunduğu doğrulandı; APK üretimi doğrulanmadı.
- Release için imza anahtarı (keystore) yok; Google Play'e yüklemek için
  ayrıca `keytool` ile release keystore üretip **Export With Debug**'i
  kapatman gerekir.
