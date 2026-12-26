# Touch diagnosis

What the phone report said: the joystick does nothing, the buttons do nothing,
and the HUD looks bad. This page lists what was found, with the evidence, before
any fix.

The evidence was collected on 2026-12-26 with Godot 4.7.2 headless on this VM.
There is **no screen here**, so nothing below is a claim about the phone; it is
what the code and the headless input tests show.

## a) Does the game scene hold and connect the HUD and the player?

Yes. `scenes/main.tscn` instances `scenes/world.tscn`, `scenes/player.tscn` (name
`Player`), `scenes/vehicle.tscn` (name `Vehicle`), `scenes/touch_controls.tscn`
(name `TouchControls`, a `CanvasLayer`), `PauseMenu`, `TouchDebug`, `DebugPanel`,
`DevMenu`, `WantedSystem`, `PoliceDispatch` and `DeliveryMission`.

`GameBoot` finds `World`, `Player` and `Vehicle` by name in `_ready`; a missing
node sends the game back to the menu with a message instead of a black screen.

`TouchControls._ready` connects to the first node of group `player` for the
"too fast to exit" warning, and `TopDownCamera` reads group `player`.

So the game scene is not an old scene: the HUD and the controller are there.

## b) Do full-screen Controls eat the touches?

The HUD is not made of Controls:

| Node | Class | Touch handling |
|---|---|---|
| `TouchControls/MoveStick` | `VirtualJoystick` (**Control**) | own touch tracking, `joystick_size` 220 |
| `TouchControls/Buttons/Gas` | `TouchScreenButton` (Node2D) | shape, action `accelerate` |
| `TouchControls/Buttons/Brake` | `TouchScreenButton` | shape, action `brake` |
| `TouchControls/Buttons/Interact` | `TouchScreenButton` | shape, action `interact` |

The full-screen Controls that exist in the running game and their filter:

- `PauseMenu/Menu/...` — hidden (`visible = false`) while playing.
- `PauseMenu/PauseButton` — a 132 x 96 Button in the safe area, `STOP`.
- `DebugPanel` root and its `ColorRect` — `MOUSE_FILTER_IGNORE`.
- `TouchDebug` root and its children — `MOUSE_FILTER_IGNORE`.
- `MenuScreen` backgrounds belong to the menus, not to `main.tscn`.

So no full-screen Control covers the play area in `main.tscn`. This was not the
cause of a dead HUD. It stays a standing rule: a decorative control must be
`IGNORE`.

## c) Multi-touch: Control buttons become one mouse pointer

The three action buttons are `TouchScreenButton`, which track touches by index
and press an action, so they are not the single-pointer case.

But two real problems came out of the test run:

1. `TouchScreenButton` sets an action state with `Input.action_press()`. It sends
   **no input event**. `SandboxPlayer` only listened in `_unhandled_input` for
   an `interact` **event**, so the BİN button could never fire. The fix is to
   poll `Input.is_action_just_pressed(InputActions.INTERACT)` in
   `_physics_process`. Evidence: `test_the_interact_action_puts_the_player_in_the_car`
   failed before the fix, passes after it.
2. A headless `InputEventScreenTouch` sent to a `TouchScreenButton` did **not**
   press its action: `test_the_gas_button_drives_the_car` failed with "gas is
   held". Either the node does not take injected touches in a headless viewport
   or its hit shape and the drawn rect differ. The HUD rebuild replaces every
   `TouchScreenButton` with a Control that tracks its own touch index, so the
   behaviour is in project code and testable. Menus stay Controls.

## d) Action names

`tools/touch_probe.gd` prints the `VirtualJoystick` properties and the
`InputMap`. On 2026-12-26 it printed:

- `VirtualJoystick` is a `Control`; properties `joystick_mode`, `joystick_size`,
  `tip_size`, `deadzone_ratio`, `clampzone_ratio`, `initial_offset_ratio`,
  `action_left`, `action_right`, `action_up`, `action_down`, `visibility_mode`.
- `InputMap` actions: `accelerate, brake, handbrake, interact, move_back,
  move_forward, move_left, move_right, sprint, toggle_debug`.
- The scene sets `action_left = move_left`, `action_right = move_right`,
  `action_up = move_forward`, `action_down = move_back`, so the names match.
- `SandboxPlayer` read `move_*` and `sprint`; `RaycastVehicle` read
  `accelerate`, `brake`, `handbrake`, `move_left`, `move_right`. The names
  matched, but they were string literals in four files. They now live in
  `scripts/input_actions.gd` (`InputActions`), and a test fails if a name leaves
  the `InputMap`.

The joystick did work in the headless test: `test_a_joystick_drag_moves_the_player`
passed before any change.

## e) Touch/mouse emulation

`project.godot` does not set the pointing options, so the engine defaults are
used; the probe read `input_devices/pointing/emulate_mouse_from_touch = true`
and `emulate_touch_from_mouse = false`.

- Android: a touch produces the real `InputEventScreenTouch` and also a
  synthesized mouse event. The HUD uses touch events and action states, so the
  copy does no harm; a future Control-based HUD must ignore mouse events that
  are emulated from touch.
- Desktop: `emulate_touch_from_mouse = false`, so a mouse does not produce
  touches. The joystick and the buttons therefore cannot be exercised with a
  mouse on desktop, only with a touch screen or an injected touch event.

## f) CanvasLayer, stretch and SubViewport

The HUD is a `CanvasLayer` (default layer 1) with `Node2D` children; the project
stretch mode is `canvas_items`, so input positions arrive in canvas pixels and
`TouchControls.layout_in` works in the same space. `DisplayServer.get_display_safe_area()`
is in physical pixels, so `safe_area_for()` divides it by the stretch factor.
There is no `SubViewport` in the HUD path.

One real risk stays: `TouchControls` never sets a `size` on the `VirtualJoystick`
Control. It relies on the node's own `joystick_size` for its hit area, which the
headless test confirms works, but a Control with a zero rect is fragile. The
HUD rebuild sets the rect explicitly.

## g) Paused tree and `process_mode`

`PauseMenu` is `PROCESS_MODE_ALWAYS`, so its buttons work while the tree is
paused; `TouchControls`, the player and the car are pausable, so they stop with
the game. Two gaps were found and fixed:

- Nothing released a held action when the menu opened. A thumb that was holding
  gas when the menu appeared left `accelerate` pressed. `PauseMenu.pause()` and
  `resume()` now call `InputActions.release_all()`.
- The app going to the background did not release anything. `PauseMenu` now
  releases every action on `NOTIFICATION_APPLICATION_FOCUS_OUT` and
  `NOTIFICATION_WM_WINDOW_FOCUS_OUT`.

Evidence: `test_a_pause_releases_every_held_action`.

## What this does not prove

- No touch was tried on a real phone. The diagnosis uses headless injected
  touches at the project's own canvas size (1280 x 720).
- The visual layout was not seen. `test_every_control_is_inside_the_safe_area_on_common_screens`
  checks rectangles, not pixels on a screen.
- `TouchScreenButton` behaviour on Android was not tested; the rebuild removes
  the question instead of answering it.
