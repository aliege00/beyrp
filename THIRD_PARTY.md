# THIRD_PARTY.md — licenses, versions, last commits

Rule: no LICENSE file → no code copy. All versions below are pinned. Last
commit dates were read from the GitHub API on 2026-12-25.

## Tools (not shipped with the game)

| Tool | Version | License | Notes |
|---|---|---|---|
| Godot Engine | **4.7.2-stable** (`ed1daf0bf`), standard build | MIT | Editor and export templates. 4.8 exists; not used. |
| Blender | **5.3.1** (build 2026-12-08) | GPL-3.0 (application) | 3D authoring, the Blender MCP add-on and the MPFB2 character builder. |
| Git | 2.43.0 | GPL-2.0 | Version control |
| Node.js | 24.22.1 (LTS ≥ 18 requirement met) | MIT | Runs `npx` MCP servers |
| npm / npx | 11.19.1 | Artistic-2.0 | |
| Python | 3.12.3 | PSF-2.0 | |
| uv / uvx | 0.14.0 | MIT / Apache-2.0 | Runs `mcp-for-blender` |
| pipx | 1.22.0 | MIT | Installs gdtoolkit |
| pre-commit | 4.7.0 | MIT | Git hook runner |

## Add-ons in the project (`addons/`)

| Add-on | Version / pin | License | Godot | Last commit | Status |
|---|---|---|---|---|---|
| bitwes/Gut | `v9.7.1` (`godot_4_7` branch, tag `v9.7.1`) | MIT (`addons/gut/LICENSE.md`) | 4.7.x (declared `godot_min 4.7`) | 2026-08-18 | **Installed, plugin enabled, 3 tests pass** |
| Scony/godot-gdscript-toolkit (gdtoolkit) | `4.8.0` (pipx) | MIT | GDScript 4.x | 2026-12-13 | **Installed**, `gdlint` + `gdformat` + pre-commit hook |
| TheDuckCow/godot-road-generator | `0.9.3` (tag) | MIT (`addons/road-generator/LICENSE`) | 4.4+ (runs on 4.7.2) | 2026-10-13 | **Trial branch only** (`trial/road-generator`), not merged |
| MarcoFazioRandom/Virtual-Joystick-Godot | commit `b90891e` (2025-01-19) | MIT | Godot 4.x (written for 4.1–4.3) | 2025-01-19 | **Not installed — conflicts with Godot 4.7** |
| TokisanGames/Terrain3D | `v1.1.0-stable` (release zip `Terrain3D_v1.1.0-stable.zip`) | MIT (`addons/terrain_3d/LICENSE.txt`) | `compatibility_minimum = 4.5`; loads on 4.7.2 | 2026-10-30 (release), 2026-12-14 (repo) | **Installed, not used by a scene yet.** Classes `Terrain3D` and `Terrain3DData` resolve in a headless run. Ships editor and template binaries for every platform, 59 MB. |
| limbonaut/limboai | `v1.8.1`, `limboai+v1.8.1.gdextension-4.6.zip` | MIT (`addons/limboai/LICENSE.md`) | `compatibility_minimum = 4.2`; the release has 4.7.2 editor and Android libraries; loads on 4.7.2 | 2026-12-12 (release), 2026-12-21 (repo) | **Installed, not used by a scene yet.** Classes `LimboHSM` and `BTPlayer` resolve in a headless run. 88 MB of platform binaries. |

### Repositories read but not installed

| Repo | License | Why it is not in the project |
|---|---|---|
| 2Retr0/GodotOceanWaves | MIT | **C# project.** It needs the .NET build of Godot, and `AGENTS.md` forbids the .NET build. It is also a demo scene, not an add-on. Its FFT ocean shader can be ported to GDScript and a compute shader later; nothing was copied. |
| RodZill4/material-maker | MIT | A **standalone tool** (its own Godot app) for painting textures, not a Godot add-on. It does not go into `addons/`. Install it on a desktop to paint textures; the game only needs the exported PNGs. |
| ACE-Music/ACE-Step-1.5 (and ace-step/ACE-Step) | MIT (v1.5), Apache-2.0 (v1) | A **Python music model**, not a Godot add-on. It needs Python, PyTorch and a GPU with about 4 GB of VRAM. This VM has no GPU, so it cannot run here. It makes music files for the game, which is a separate step. |

### Why the virtual joystick add-on is not installed

Godot 4.7 added a **native `VirtualJoystick` node**. The add-on declares
`class_name VirtualJoystick`, so the editor reports:

```
SCRIPT ERROR: Parse Error: Class "VirtualJoystick" hides a native class.
  at: res://addons/virtual_joystick/virtual_joystick.gd:1
```

The add-on is MIT and would be usable on 4.6 or older. On 4.7 we use the
built-in node and do not fork third-party code.

## MCP bridges

| Server | Version | License | Installed as | Notes |
|---|---|---|---|---|
| Coding-Solo/godot-mcp | `@coding-solo/godot-mcp@0.1.1` | MIT | `npx` (no clone) | Needs `GODOT_PATH` when the editor is not on `PATH`. Last commit 2026-04-16. |
| ahujasid/blender-mcp → PyPI `mcp-for-blender` | `2.6.7` | **GPL-3.0** | `uvx mcp-for-blender` | Dev tool only. GPL-3.0 means it must never be linked into or shipped with the game. Add-on installed with `uvx mcp-for-blender install-addon`, then enabled in Blender → Preferences → Add-ons → "Interface: MCP for Blender". |
| github/github-mcp-server | container `ghcr.io/github/github-mcp-server` | MIT | Docker, optional | Needs a GitHub token; keep it in the client's settings, never in the repo. |

### MCP verification (2026-12-20, this VM)

- `godot-mcp` 0.1.1: server starts, honours `GODOT_PATH`, answers
  `get_godot_version` ("4.7.2.stable.official.ed1daf0bf") and `create_scene`
  (writes a real `.tscn`). **`add_node` fails** with
  `Scene file does not exist: .../scenes/mcp_test.tscn` even for an absolute
  path — a server-side path bug in 0.1.1, not a project problem.
  `run_project` starts the game but it exits at once: this VM has no display
  server, so the window cannot open.
- `mcp-for-blender` 2.6.7: server starts; `install-addon` wrote
  `~/.config/blender/5.3/scripts/addons/blender_mcp.py`. Enabling
  "Interface: MCP for Blender" in Blender's UI is a manual step.

## Skills packs (read, not installed)

| Pack | Version | License | Verdict |
|---|---|---|---|
| EL4CTEO/godot-skills | main, 2026 (skills v2.0.0) | MIT | Read, no injection found. **Targets Godot 4.8**, so use only the parts that match 4.7. Summarised into `AGENTS.md`/`DESIGN.md`. |
| Lynricsy/HyperSkills (`skills/godot`) | `2026.12.18` | MIT (upstream notices in `NOTICE.md`) | Read, no injection found. Baselines 4.7. Summarised into `AGENTS.md`. |

Scan method: grepped both packs for "ignore previous instructions",
`curl | sh`, `rm -rf /`, exfiltration wording, `base64 -d`, `eval(`. The only
hits were documentation of `JavaScriptBridge.eval()` (a Godot API) and
unrelated skills (Tauri/AWS security docs). No instruction to act on.

## Reference repositories (cloned read-only into `references/`, never imported)

| Repo | License | Godot | Last commit |
|---|---|---|---|
| DAShoe1/Godot-Easy-Vehicle-Physics | MIT | 4.3 | 2025-08-17 |
| Dechode/Godot-Advanced-Vehicle | MIT | 4.7 | 2026-12-17 |
| kirca/godot_vehicle_arcade | **none** | 3.x era | 2020-07-17 |
| godotrecipes/3d_car_sphere | MIT | 4.4 | 2025-07-12 |
| thokem74/Sandbox | **none** | 4.7 | 2026-09-19 |
| alexbieber/GTA-mini | MIT | 4.7 | 2026-10-28 |
| shejklgaia-png/Gt_a_like_game | **none** | 4.3 | 2026-11-18 |
| ubaidsewra-eng/Open-World-Crime-City | **none** | 4.3 | 2026-12-14 |
| xxdarkxeaglexx/malvern-gta-game | **none** | 4.3 | 2026-12-13 |
| mehulkapadia5/open-theft-auto | MIT | 4.7 | 2026-09-09 |
| godotengine/godot-demo-projects | MIT | varies | 2026-12-11 |

The five **none** repos have no license file: read for ideas only, copy nothing.
See `references/NOTES.md`.

## Fonts in the project (`assets/fonts/`)

| Font | Version / source | License | Where |
|---|---|---|---|
| Rubik Glitch Regular | `ofl/rubikglitch/RubikGlitch-Regular.ttf` from `github.com/google/fonts` (2026-12-20), by The Rubik Filtered Project Authors | **SIL Open Font License 1.1** (`assets/fonts/OFL.txt`) | Splash title and menu titles (`scripts/ui/menu_fonts.gd`) |

## Blender add-ons for character work (not shipped, not in the repo)

| Add-on | Version / pin | License | Blender | Where |
|---|---|---|---|---|
| MakeHuman / MPFB2 | **2.0.18** from `extensions.blender.org` (`sha256:c075b3e9…`) | **GPL-3.0-or-later** | 5.3.1 (tested) | Installed into the user extensions folder only. The add-on is GPL, so it is a build tool: no add-on code is copied into the game. |

MPFB is a tool, like Blender itself. The characters it produces are data, not
linked code, and the base mesh and targets it builds them from are CC0 (below).

## Assets

| Source | License | Verified |
|---|---|---|
| MakeHuman system assets (`makehuman_system_assets_cc0.zip`, 280 MB) via `files.makehumancommunity.org/asset_packs/makehuman_system_assets/` | **CC0** (the file name says it and the pack page lists CC0) | pack page, 2026-12-22. Installed into MPFB's user data folder, **not committed**. |
| MakeHuman asset packs `shirts01`, `pants01`, `skirts01`, `suits01`, `shoes01`, `underwear01` (`*_cc0.zip`) via `files2.makehumancommunity.org/asset_packs/` | **CC0** | pack pages and the `license` field of each pack's JSON, 2026-12-24. Installed into MPFB's user data folder, **not committed**. `shoes01` holds one CC-BY item (`culturalibre_heroine_boots_4`) which is **not used**. |
| ambientCG `Fabric030`, `Fabric066`, `Fabric062`, `Fabric026`, `Leather011` (1K JPG zips) | **CC0 1.0** | ambientCG licence page, 2026-12-24. The zips stay in `assets/textures/fabric/raw/` (gitignored); `tools/build_fabric_textures.py` writes the 512² grey albedo, normal and ORM maps and a 1024 × 1536 atlas. Each fabric folder has a `source.json` with the URL and licence. |
| `assets/characters/**` (hero, 8 NPCs, bone map) | Made here with MPFB from the CC0 base mesh and CC0 system assets | Renders and reports in `docs/renders/`, numbers in `docs/characters/README.md` |
|---|---|---|
| Kenney (City Kits, Car Kit, Blaster Kit) | CC0, no credit | kenney.nl support page: "all game assets on the asset pages are public domain licensed (CC0)" |
| `assets/vehicles/sedan_compact/` (built from Kenney Car Kit `sedan.glb`, 2026-12-22) | **CC0** for the kit; the GLBs here are decimated versions of it | `LICENSE` in the downloaded pack says CC0 1.0; the raw pack stays in `assets/vehicles/raw/` and is not committed |
| KayKit (Kay Lousberg) | CC0 on the free packs, no resale of unmodified copies | pack pages, 2026 |
| Quaternius Universal Animation Library **Standard** (`assets/characters/animations/ual1_standard.glb`, 6.6 MB, 46 clips, 53-bone Rigify `DEF-*` skeleton) | **CC0 1.0** (`assets/characters/animations/LICENSE_UAL.txt` from the pack) | pack page and stored license, 2026-12-24. Downloaded from the Godot Asset Store copy (`store.godotengine.org/asset/quaternius/universal-animation-library`), which is the same Standard zip as `quaternius.itch.io/universal-animation-library`. |
| Quaternius | CC0 on most pack pages; Quaternius Asset License v1.0 (2026-08-28) on some new packs — no redistribution as assets | quaternius.com/license + pack pages |
| Poly Haven | CC0 | polyhaven.com/license |
| ambientCG | CC0 1.0 | docs.ambientcg.com/license |

### Ground textures (Poly Haven, downloaded 2026-12-22)

| Project folder | Poly Haven asset | Maps | License |
|---|---|---|---|
| `assets/textures/arrays/` | strip images built here from the seven sets below by `tools/build_ground_arrays.gd` | 4 or 2 slices per map type, Lossy WebP for albedo/ORM, lossless for normal/height, CC0 | CC0 |
| `assets/textures/world/` | 17 surfaces, 4 foliage alpha maps and their normal maps, generated here by `tools/gen_world_textures.py` | tileable, deterministic, made for this project | own work, no third-party licence |
| `assets/textures/world/facade_*` | three facade images made with the assistant's image tool for this project | concrete, glass curtain wall, red brick | generated for this project |

### Generated textures: where they come from

- `tools/gen_world_textures.py` writes the 17 tileable surfaces (wood, roof
tiles, stucco, painted wall, floor tiles, bark, awning canvas, concrete and the
rest), the four foliage alpha maps and a normal map for each surface. The
script is the source: every pixel is computed here with a fixed seed, nothing is
downloaded and nothing is copied from a pack.
- `facade_concrete.png`, `facade_glass.png` and `facade_brick.png` were made with
the assistant's image tool on 2026-12-23 for this project. They are not taken
from a third-party pack, so no third-party licence applies. The repository is
public and has **no LICENSE file**, which means the owner has not yet granted a
reuse licence to others. Add a LICENSE file before publishing a build if that
matters.
| `assets/textures/grass/` | `grass_ground` | albedo, normal, ORM (arm), height, 1K | CC0 |
| `assets/textures/sand/` | `coast_sand_04` | albedo, normal, ORM (arm), height, 1K | CC0 |
| `assets/textures/dirt/` | `brown_mud_03` | albedo, normal, ORM (arm), height, 1K | CC0 |
| `assets/textures/gravel/` | `rocky_gravel` | albedo, normal, ORM (arm), height, 1K | CC0 |
| `assets/textures/asphalt/` | `asphalt_02` | albedo, normal, ORM (arm), height, 1K | CC0 |
| `assets/textures/sidewalk/` | `concrete_pavers_02` | albedo, normal, ORM (arm), height, 1K | CC0 |
| `assets/textures/rock/` | `worn_rock_natural_01` | albedo, normal, ORM (arm), height, 1K | CC0 |

Downloaded with `tools/fetch_textures.sh`; the source URL and the license are
in each folder's `source.json`. Poly Haven's license page says all textures are
CC0 and do not need credit. Checked on 2026-12-22.

Add a row here for every pack the owner downloads.

## Android export

- `addons/terrain_3d/*` is in the `exclude_filter` of the Android preset, because
  no scene uses Terrain3D yet. The 59 MB of platform binaries stay out of the
  APK; remove the filter on the day a scene uses it.
- LimboAI's `addons/limboai/bin/limboai.gdextension` lists
  `android.release.arm64 = liblimboai.android.template_release.arm64.so`, and
  that file is in the repository. The Android preset builds `arm64-v8a` only, so
  the library the export packs is the one the file names.
- Neither line is proven by an export: this machine has no Android SDK, JDK or
  export templates, so `tools/export_android.sh --dry-run` is the only check
  that has run.
