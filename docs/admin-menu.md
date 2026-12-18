# Admin menu (F8)

A developer and playtest tool, asked for by Brian on 2026-12-18. Press **F8** in a run (or any test
scene with a player) to open a glass panel on the right. Press F8 again, or the × button, to close it.
While it is open the gun, pulse and beam don't fire, so clicks only hit the menu.

- Code: `scripts/admin/admin.gd` (the `Admin` autoload: cheats, spawning, saved defaults),
  `scripts/admin/admin_menu.gd` (`AdminMenu`, the panel), `scripts/admin/admin_toggle.gd`
  (`AdminToggle`, the animated switch), `scripts/admin/admin_rules.gd` (`AdminRules`, plain functions
  for ranges, clamping and the save file), `scripts/admin/free_cam.gd` (`AdminFreeCam`).
- Tuning: `data/admin.json` (every range, colour, size and animation time).
- Test: `scenes/tests/test_admin_menu.tscn` (F6 in the editor: walk about with WARDEN-7 and press F8;
  headless it runs 61 checks).

## Release builds

- The menu only runs when `data/admin.json enabled` is true **and** the build is a debug build
  (the editor, or a debug export). `release_builds: false` keeps it out of exported release builds.
- Saved defaults are never loaded in headless runs, so tests always start from the game's own values.

## What's in it

| Tab | Controls |
| --- | --- |
| PLAYER | God mode, infinite ammo, infinite battery, no pulse cooldown, one-hit kills, noclip. Sliders: health, magazine, reserve ammo, battery %, move speed ×, pulse range ×. Buttons: heal, refill, overcharge, floodlight, decoys, fire an EMP |
| ENEMIES | Pick an enemy (Drifter, Stalker, Mimic, Listener, Swarm, Sponge) or a boss (Foreman, Host, Array, Deep), a count (1 to 10), then SPAWN (in front of you), PLACE WITH CLICK (on the floor where you click) or KILL ALL. Freeze enemies, director spawns on or off |
| WORLD | Time scale, freeze time, step one frame, normal speed, reveal all (same as F1), next floor, restart run, back to hub, give data |
| LIGHT | Player light on/off and energy, glow on/off, intensity and bloom, fog and volumetric fog on/off and density, vignette, film grain ×, gamma, saturation, contrast |
| CAMERA | Camera override: pitch (up to 89° = straight down), distance ×, field of view. Fly camera with its speed and field of view |
| DEBUG | Stats overlay (FPS, frame and physics ms, draw calls, objects, nodes, memory, enemies, player position and health, time scale, floor), the debug HUD (F3) button, the Godot version and build type |
| DEFAULTS | SAVE AS DEFAULT, REVERT TO SAVED, RESET TO GAME, a list of every value that differs, and the full path of the save file |

- Every row has a ↺ button that puts that one value back to the game's default.
- Animations: the panel slides and fades in, tabs slide an indicator and the page slides with rows
  fading in one after another, switches spring, buttons grow on hover and dip on press, slider values
  flash, and short notices pop up at the bottom. All tweens ignore time scale, so they still play
  while time is frozen.

## Fly camera

- Turn on FLY CAMERA (CAMERA tab). It starts just above the game camera.
- Hold the **right mouse button** to look. **WASD** move, **Q / E** down and up, **Shift** fast,
  **Alt** slow, the **mouse wheel** changes speed.
- The player stands still while you fly. Turn it off to go back to the game camera.

## Saved defaults

- SAVE AS DEFAULT writes every changed savable value to `user://admin_defaults.json`. On Windows
  that is `%APPDATA%\Godot\app_userdata\Xeno\admin_defaults.json`; the DEFAULTS tab shows the full path.
- Saved: starting health, magazine, reserve, battery, move speed, pulse range, the cheats, time
  scale, all the lights and the camera override. Not saved: the fly camera and the stats overlay.
- Saved values are put on each new player, so they hold across runs, floors and restarts.
- RESET TO GAME deletes the file and puts every value back to the game's own numbers from `data/`.
- Values are clamped to the ranges in `data/admin.json`, and a broken or old file is ignored.

## Research: what good admin menus have

What testers use most in other games' debug tools, and how it maps onto Xeno:

- **Shovel Knight** (Yacht Club's debug features): invincibility, level select, spawning, slow motion
  and frame stepping, free camera. Here: god mode, next floor, spawning, time scale, step frame, fly cam.
  https://www.yachtclubgames.com/blog/shovel-knight-debug-features
- **Bugnet, "How to build internal QA tools for your game"**: one key to open, cheats that skip
  grind, live stats overlay, keep it out of release builds, save tester setups.
  Here: F8, refill and give buttons, stats overlay, debug-build gate, SAVE AS DEFAULT.
  https://bugnet.io/blog/how-to-build-internal-qa-tools-for-your-game
- **Risk of Rain 2 DebugToolkit**: spawn any enemy or boss by name with a count, kill all, give items,
  noclip, change the run's stage, timescale.
  Here: the ENEMIES tab, power-up buttons, noclip, next floor, time scale.
  https://thunderstore.io/c/riskofrain2/p/IHarbHD/DebugToolkit/
- **The Binding of Isaac debug console**: spawn, give items, show damage numbers, change floor.

Fits for Xeno in particular (the game is about seeing only what you scan):

- **Reveal all** and the **lights and fog** sliders, to check rooms and art that the lidar hides.
- **Infinite battery** and **no pulse cooldown**, since battery and pulse timing are what a run is
  built around.
- **Freeze enemies** and **director spawns off**, to test the pulse-gives-you-away rule on one enemy.
- **Camera pitch and fly camera**, to look at the top-down framing and props from any side.

## How the brief was read (Pstack skills)

Brian's rule is to use the Pstack prompt skills on major game changes (`docs/prompt-skills.md`).

- `/in-your-own-words`: a test-only menu on F8 that makes playtesting faster, never in the player's
  game; the saved defaults change the tester's starting state, not `data/` itself.
- `/sharpen` added what a pro would want beyond the list: a release gate, a stats overlay, per-value
  reset, a list of what differs from the game, frame stepping, clicking to place enemies, and
  input blocking so a click on the menu never fires the gun.
