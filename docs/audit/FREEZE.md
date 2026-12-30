# Donma (zoom / pencere büyütme) — ölçümler

Araç: `tools/repro_freeze.gd` (baked dünya, gerçek oyun sahnesi).
Mod: `zoom` (fare tekerleği + iki parmak pinch), `resize` (pencere boyutu /
tam ekran), `soak` (üçü karışık döngü). Donma eşiği: kare > 500 ms.
`--warmup=` saniyesinden sonra bellek tabanı alınır, `--mem-limit-mb=` aşımı
`soak` modunu düşürür.

## Yeniden üretme (düzeltmeden önce)

Bu makinede GPU ve ekran yok. Yazılım Vulkan (lavapipe) ile alınan sonuçlar:

| Koşu | Süre | Ort. kare | En yavaş kare | Donma (>500 ms) | Not |
|---|---:|---:|---:|---:|---|
| headless, zoom | 15 s | 6.9 ms | 9.7 ms | 0 | 140 chunk |
| lavapipe 480x270 LOW, zoom | 20 s | 86 ms | 114 ms | 0 | 85 chunk, en çok 35 draw |
| lavapipe 1280x720 HIGH, zoom | 20 s | ~4500 ms | — | tümü | yazılım render; temsili değil |

Script tarafında 500 ms üstü tek bir kare bile görülmedi; zoom sırasında
donma **yeniden üretilemedi**. Gerçek GPU'da (telefon / masaüstü Forward+ HIGH)
donmanın nedeni bu makinede doğrulanamadı.

## Düzeltmeler

- `TopDownCamera`: tekerlek ve pinch artık `zoom_target` yazar, mesafe
  `ZOOM_SMOOTHING = 12/sn` ile `_process` içinde yumuşar; hedef `zoom_min ..
  zoom_max` dışına çıkamaz. `set_distance()` anında uygular (testler ve spawn).
  Hızlı bir pinch bir karede onlarca yeni chunk istemez.
- `BakedWorldLoader`: kuyruk artık kameraya yakınlığa göre sıralanır (uzak
  halka önce gelmez) ve yükleme ekranından sonra 4 ms üstü süren bir chunk
  instantiate'inden sonra en çok 8 sessiz kare beklenir; akış tek karede
  birikmez.
- Yükleme sırasında oyuncu ve araç dünyaya yerleşene kadar tutulur
  (bkz. `MESH.md` / `GameBoot`), böylece ilk karede düşme ışın testi olmaz.

## 5 dakika soak (check.sh kapısı)

```
godot --headless --path . tools/repro_freeze.tscn -- --mode=soak --seconds=300 --warmup=60 --mem-limit-mb=32
```

Son koşu (`tools/check.sh` içinde):

```
REPRO_FREEZE {"avg_ms":6.90,"frames":43476,"freezes":0,"max_chunks":85,
 "max_ms":22.906,"mem_growth_mb":0.008,"mem_limit_mb":32.0,
 "seconds":300.0,"warmup":60.0,"window":"(0, 0)"}
```

Headless olduğu için `window` ve `max_draw` ölçülmez (0). Pencere boyutu ve
tam ekran yolu ancak gerçek bir pencerede ölçülür; telefonda `repro_freeze`
`--mode=soak` çalıştırılıp `REPRO_FREEZE` satırına bakılmalı.
