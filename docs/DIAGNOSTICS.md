# Diagnostics on a phone

This page lists the tools that work without a debugger: a screenshot with its
numbers, one session log, an in-game error report and a debug-only developer
panel. Read `scripts/diagnostics.gd`, `scripts/dev_menu.gd` and
`scripts/menu/settings_screen.gd`.

## Screenshot and F3 report

| Input | Action |
|---|---|
| F12 (desktop, or a keyboard on the phone) | save the frame and its report |
| Four fingers on the screen at once (phone) | the same |

Each capture writes two files under `user://screenshots/`:

- `<stamp>.png` — the frame,
- `<stamp>.txt` — the same data as the F3 panel: engine and renderer, FPS,
  draw calls, objects, triangles, world quality, ground quality, visible
  chunks, whether the world is baked and how many chunks are loaded, viewport,
  window and the safe area.

The PNG needs a GPU. In this VM the text is written, but the image can be empty;
the screenshot feature was not seen on a real frame.

`user://Screenshots` is inside the app's private folder. On Android it can be
copied to shared storage with `adb pull /data/data/<package>/files/screenshots`.
The exact path is printed in the settings report.

## Session log

The autoload `Diagnostics` adds a `Logger` first thing at boot. Every engine
message and error is appended to:

```
user://logs/session_<date>_<time>.log
```

Engine messages are captured as they print; a shader compile error, a missing
resource and a script error all land in that file. The logger writes with one
file handle append per message, and it refuses to recurse if an error happens
while it writes.

## Error report button

Settings → **HATA RAPORU** opens an overlay with:

- the full path of the session log,
- the screenshot folder,
- the last 50 lines of the log.

The button is 60 px tall and next to GERİ, so both fit on a 720p phone screen.
The log can be typed over from there, or pulled with `adb` (step 3's export
script prints the `adb pull` line).

## Developer menu (debug builds only)

`DevMenu` is a `CanvasLayer` in `scenes/main.tscn`. In a release build
`_ready()` frees it at once. In a debug build:

- **F10** opens and closes the panel, on desktop and on a USB keyboard,
- **region buttons** move the player to the city, the detached houses, the
  forest, the beach, the sea or the first apartment,
- **world quality** changes the settling and applies it to the sun and the
  reflection without a restart,
- **NPC görünür** shows or hides the whole crowd,
- **hour slider** turns the sun; 6 is sunrise, 12 noon, 18 sunset.

The buttons are 150 × 52 px, above the 44 px touch minimum. The panel sits on
the right edge so the left thumb can keep driving.

## What was tested

- 163 GUT tests pass, including: the log file is written and read back, the
  report has every F3 field, the settings overlay shows the path and the last
  lines, and the developer menu moves a player node to every named region.
- `tools/check.sh` passes with the new files.

## What was not seen

No GPU here: the PNG content, the four-finger gesture, the panel layout on a
real phone, the F10 key on an Android keyboard and the hour change in the sky
were not looked at. The tests cover the data and the node positions only.
Check on the phone:

1. Four fingers: one PNG and one TXT appear; the TXT numbers match the F3 panel.
2. Settings → HATA RAPORU: the last lines are recent and readable.
3. F10: the panel fits the screen, every region button lands on solid ground
   and the apartment button puts you inside a flat.
4. Quality and hour changes act at once; NPC off hides the crowd.
