# Controller ile araç sürüşü — ölçüm ve kare dizisi

Bu turda eklenenler: gamepad bağlamaları, ayarlanabilir yol dışı toleransı ve
sürüşü ölçen/çeken iki araç. Tüm sayılar `tools/drive_test.tscn` ile ölçüldü;
kareler `tools/drive_shots.tscn` ile gerçek oyun dünyasında alındı (yazılım
Vulkan, 960x540, kalite LOW). Kare dizisi: [drive_sheet_1.png](drive/drive_sheet_1.png)
(00–05), [drive_sheet_2.png](drive/drive_sheet_2.png) (06–11); tek tek kareler
`drive/00_parked.png` … `drive/11_offroad_coast_drag.png`, her karenin
zaman/hız/yol bilgisi `drive/shots.json`.

## Gamepad bağlamaları (`project.godot` → InputMap)

| Gamepad | Eylem | Sürüşte |
|---|---|---|
| Sağ tetik (RT, eksen 5) | `accelerate` | gaz |
| Sol tetik (LT, eksen 4) | `brake` | fren (dururken geri vites) |
| Sol çubuk X (eksen 0) ± ve D-pad sol/sağ | `move_left` / `move_right` | analoğik direksiyon |
| D-pad yukarı/aşağı, sol çubuk Y | `move_forward` / `move_back` | yaya yürüme |
| B / sağ omuz | `handbrake` | el freni (arka grip 0.15) |
| A | `interact` | araca bin / in |
| Sol omuz | `sprint` | koşma |

`tools/drive_test` bu eylemleri gerçek `InputEventJoypadMotion` /
`InputEventJoypadButton` olayları ile besler; ölçülen değerler:
`A_interact=true`, `B_handbrake=true`, `RT=1.0`, `LT=1.0`, çubuk sol=-1.0,
sağ=+1.0. Test: `test_gamepad_covers_the_driving_actions`.

## Yol dışı toleransı — `resources/vehicle_tuning.tres` (Surface grubu)

| Ayar | Varsayılan | Ne yapar |
|---|---|---|
| `offroad_grip_scale` | 0.55 | yolda olmayan tekerin yanal tutuşu (1.0 = yol tutuşu) |
| `offroad_drive_scale` | 0.6 | yolda olmayan tekerin çekişi |
| `offroad_drag` | 1600 N | yol dışında tam hızda ek sürtünme (yavaşça durdurur) |

Yol/çim ayrımı `WorldLayout.is_road(x, z)` ile haritanın kendi yol
tanımından gelir (ana cadde, şehir ızgarası, banliyö caddesi, sahil yolu).
`high_speed_steer_limit` 0.4 → **0.15** yapıldı: 100 km/h'de tam direksiyon
aracı deviriyordu, artık devirmiyor.

## Ölçümler (`godot --headless --fixed-fps 60 --path . tools/drive_test.tscn`)

| Ölçüm | Asfaltta | Çimende (varsayılan ayar) | Çimende, ayar açık (grip 1, çekiş 1, sürükleme 0) |
|---|---|---|---|
| 0–100 km/h | 5.85 s | ulaşmıyor | 5.85 s |
| 15 s sonu hız | 108.0 km/h (30.0 m/s) | 76.2 km/h (21.16 m/s) | 108.0 km/h |
| Fren (tam LT) | 108 km/h → 2.03 s, 28.61 m | 76 km/h → 1.50 s, 14.57 m | 2.03 s, 28.61 m |
| Direksiyon: çubuk 0.30, 10 m/s, 1.5 s | 36.1° dönüş, 3.08 m yana | 20.3° dönüş, 1.57 m yana | 36.1°, 3.08 m |
| Sabit daire: çubuk 0.35, 8 m/s | — | yarıçap 13.68 m | yarıçap 8.98 m |
| Tam kilit (çubuk ±1 / D-pad) | -0.55 | -0.55 | -0.55 |
| El freni B, 12 m/s, 0.75 s sol | 32.0° | 44.5° (B ile) | — |

Okuma: yol dışı ayarlar tam olarak tuning dosyasından gelir — ayarlar
açıldığında çimendeki tüm sonuçlar asfalttakiyle aynı çıkar. Varsayılanla çim
biraz yavaşlatır ama aracı durdurmaz (15 s sonra 76 km/h, direksiyon hâlâ
tutan bir yay çizer; daire yarıçapı 8.98 → 13.68 m).

## Kare dizisi (tek sürüş, yalnız gamepad olayları, ana cadde → çim)

| Kare | t (s) | Hız | Yol | Ne oldu |
|---|---|---|---|---|
| 00_parked | 0.00 | 0 | asfalt | başlangıç |
| 01_accel_60kmh | 2.87 | 60 km/h | asfalt | RT tam gaz |
| 02_accel_100kmh | 5.87 | 100 km/h | asfalt | tam gaz devam |
| 03_brake_lt_to_45kmh | 6.87 | 44 km/h | asfalt | LT ile fren |
| 04_steer_left_stick_0_4 | 8.87 | 38 km/h | asfalt | sol çubuk 0.4, 0.8 s |
| 05_steer_right_stick_0_5 | 9.67 | 38 km/h | asfalt | sağ çubuk 0.5, 0.8 s |
| 06_stopped | 10.85 | 2 km/h | asfalt | frenle durdu |
| 07_turn_right_full_stick | 12.45 | 22 km/h | asfalt | duruştan tam sağ + gaz |
| 08_offroad_fast | 14.45 | 52 km/h | çim | kaldırımı aşıp çimene geçti |
| 09_offroad_turn | 16.25 | 6 km/h | çim | çimende sert dönüş, hız düştü |
| 10_offroad_grass | 17.85 | 29 km/h | çim | gazla çimende |
| 11_offroad_coast_drag | 19.05 | 21 km/h | çim | gaz kesik: sürtünme yavaşlattı |

## Bu turda bulunan ve düzeltilen yan hatalar

- `vehicle_visual.gd` `_update_tilt`: uzun bir kare (hıçkırık) Euler adımını
  patlatıp gövdeyi NaN yapıyordu (araba görünmez oluyor, tekerlekler kalıyordu;
  log'da `!v.is_finite()`). `delta` 0.05 s ile sınırlandı; kare dizisi artık
  temiz (0 hata).
- `high_speed_steer_limit` 0.4 → 0.15: 100 km/h'de tam direksiyon deviriyordu.

## Görmediklerim

- Gerçek gamepad ile oynanmadı: bağlamalar `InputEventJoypad*` olayları ile
  sürüldü; fiziksel kol testi telefonda/bilgisayarda yapılmalı.
- Kareler yazılım Vulkan'da (lavapipe) ve LOW kalitede alındı; gerçek GPU
  görüntüsü ve dokunmatik HUD ile birlikte görünüm doğrulanmadı.
- El freni testi yalnız dönüş açısıyla ölçüldü (32.0° → 44.5°); sürüklenme
  hissi ekranda izlenmedi.
