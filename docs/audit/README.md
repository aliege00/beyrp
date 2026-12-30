# Hata düzeltme turu — kanıt ve ölçümler

Bu klasördeki PNG'ler `tools/audit_shots.sh` (sahne) ve `tools/char_grid.sh`
(giysi ızgarası) ile, lavapipe (yazılım Vulkan, GPU yok) üzerinde 1280x720
alındı. `before/` düzeltmeden önce, `after/` sonra, `char_before/` karakter
düzeltmelerinden önceki hâl. Görüntüleri yorumlamadan önce dosyaya bakıldı.

## 1. Donma (zoom / pencere büyütme)

- Yeni araç: `tools/repro_freeze.gd` (zoom, resize, soak; donma = kare > 500 ms).
- Ölçümler ve sınırlar: [FREEZE.md](FREEZE.md).
- Düzeltme: zoom hedefi yumuşak geçiş (`TopDownCamera.ZOOM_SMOOTHING`), chunk
  kuyruğu kameraya yakınlığa göre sıralı, yükleme ekranından sonra ağır chunk
  instantiate'i sonrası sessiz kareler. `tools/check.sh` 5 dakikalık soak
  çalıştırır: 0 donma (43480 kare), en yavaş kare 10.9 ms, bellek artışı 0.006 MB.
- **Yeniden üretilemedi:** bu makinede GPU/ekran yok; gerçek GPU'daki donmanın
  nedeni doğrulanamadı. Telefonda `repro_freeze --mode=soak` çalıştırınca
  `REPRO_FREEZE` satırına bakılmalı.

## 2. Cisimlerin içi görünüyor / ters yüzler

- Kök neden: `WorldGeo` ve prosedürel kitler üçgenleri Godot'nun dıştan
  kestiği yönün tersine yazıyordu. Düzeltildi (`world_geo.gd`, `nature_kit.gd`,
  `suburb_builder.gd`).
- Kapı: `tools/mesh_audit.gd` → [MESH.md](MESH.md): 0 ters üçgen, 0 bozuk
  normal (önce 15 387 ters üçgen).
- Kamera near 0.1 (`top_down_camera.gd`, `dialogue_portrait.gd`).
- Kanıt: `before/world_1..6` boş ova / içi görünen ev; `after/world_1..6`
  kule, apartman, çatılı ev, ev içi, apartman salonu, sokak.

## 3. Bina / ev yok

- `GameBoot` oyuncu ve aracı dünya hazır olana kadar tutar; spawn düşmesi
  bitti (`after/char_*` artık oyuncuyu sahada gösteriyor).
- `city_builder.gd`: daire kayıtlarındaki `living` / `bedroom` z değeri kule
  merkezini içermiyordu (tüm daireler z≈±9.6'da kayıtlıydı). Düzeltildi;
  `after/world_5_apartment_living.png` artık gerçek salonu (duvar, tavan,
  koltuk, TV, mutfak) gösteriyor.
- Araç havada: (a) `game_boot.gd` aracı dünyaya koyunca uyuyan gövde olarak
  bırakıyordu, `sleeping = false` eklendi; (b) asıl neden `vehicle_visual.gd`:
  yay şasiyi 0.90 m yüksekte tutuyor, glTF model ise tekerlek tabanları
  kendi sıfırında çizilmiş; model artık tekerlek yarıçapına göre oturtuluyor
  (`_seat_model_on_wheels`). `after/world_6_car.png`: tekerlekler asfaltta.
  Yedek kutu tekerlek de yayın ucuna konuyor (`raycast_wheel.gd`).
- Yeni testler: `test/test_wardrobe.gd` (bölgeler, eller/ayaklar, tam takım).

## 4. Karakter

- **Eller yok:** gövde `Region` renginde kol "arms" bölgesi ele kadar uzanıyordu.
  `ModularCharacter` yükleme sırasında bölgeleri kemiğe göre ayırır (el, ayak,
  parmaklar, boyun, kalça, üst/alt kol, üst/alt bacak). El ve ayağın kapsama
  biti yok; hiçbir giysi gizleyemez (test var). Ayrıca örtülen bölgede ten
  yalnız giysinin kutusu içindeyse gizlenir (şort/kısa giysi altında delik
  kalmaz).
- **Gri üçgen doku:** `ProfileStore._valid_outfit` boş `outfit` kimliğini ilk
  takımla değiştiriyordu: herkes varsayılan olarak takım giyiyor, üstüne
  gömlek ve şort da giyiliyordu (koyu lekeler). Artık boş takım boş kalır;
  takım giyilince üst/alt/iç çamaşırı giyilmez. Kumaş dokusu 6×6 döşenir
  (`cloth_tint.gdshader`, `cloth_atlas.gdshader`).
- **Yüz:** yakın çekim `after/char_5_face.png` kabul edilebilir; kafa değişimi
  ve dikişler değişmedi.
- **Duruş / yön:** `tools/retarget_animations.gd` yeniden yazıldı: klip artık
  model uzayında kaynaktan hedefe taşınıyor (`local = global(parent)^-1 *
  global(bone)`), rotasyonu olmayan kök ve ilk omur kemikleri için de iz
  üretiliyor. Idle artık dik, kollar yanda. Yürüme animasyonu izole sahnede
  görülmedi (bkz. aşağı).
- Izgara: `after/char_grid_male.png`, `after/char_grid_female.png`
  (21 giysi × uyan 2 gövde; satır etiketi giysi kimliği).

## 5. Controller ile sürüş

- Gamepad bağlamaları (`project.godot`), ayarlanabilir yol dışı toleransı
  (`VehicleTuning`: `offroad_grip_scale`, `offroad_drive_scale`, `offroad_drag`)
  ve yüksek hızda direksiyon sınırı 0.15.
- Ölçümler, kare dizisi ve ayrıntı: [DRIVE.md](DRIVE.md),
  `drive/drive_sheet_1.png`, `drive/drive_sheet_2.png`.

## Görmediklerim / açık kalanlar

- Gerçek GPU'da zoom/tam ekran donması: yeniden üretilemedi.
- Yürürken karakterin gidiş yönüne bakması: yalnız idle PNG'leri alındı;
  yürüme karesi çekilmedi, telefonda bakılmalı.
- Kadın `athletic` gövdede `shorts`/etek meshleri vücuttan dar: ızgarada
  kumaşın arasından ten görünüyor (varlık uyumu, bu turda dokunulmadı).
- Yoldaki moiré (world_6 sağ alt): yazılım render'da anizotropik filtre
  olmadığı için şüpheli; gerçek GPU'da kontrol edilmeli.
- `world_4_house_inside` kamera evin koridor/merdiven boşluğuna bakıyor; ev
  içi `world_5` ile kanıtlandı.
- 5 dakikalık soak headless: pencere boyutu/tam ekran yolu orada ölçülmez.
