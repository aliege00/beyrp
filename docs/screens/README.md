# Screenshots

**No screenshots were taken in the build VM.** The VM has no display server,
no `Xvfb`, and no package index to install it. Godot's headless mode has a
dummy renderer, so it cannot render a frame either. Nothing in this folder was
seen by the agent, so nothing here claims the menus look right.

## How to take them

On a computer with a display (or with `Xvfb` and Mesa installed):

```bash
# Desktop
godot --path . tools/capture_ui.tscn

# Headless server with a virtual screen and software OpenGL
Xvfb :99 -screen 0 1280x720x24 &
DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 godot --path . tools/capture_ui.tscn
```

The tool writes one PNG per menu screen into this folder:
`splash.png`, `main_menu.png`, `save_slots.png`, `world_creation.png`,
`settings.png`, `customize.png`.
