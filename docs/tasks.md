# Tasks: phase 1, pulse prototype

Gate: a tester says the pulse feels good with no art. Tick tasks as they land; add new ones as they
are found.

## Setup

- [x] Repo scaffold, `project.godot`, input actions, `.gitignore`, `.gitattributes`
- [x] `CLAUDE.md`, `docs/`, `data/pulse.json`
- [x] Project skills: `new-system`, `tune`, `playtest-notes`, `asset-import`

## Blocked on installing Godot (nothing has been run yet)

- [ ] Install Godot 4.6+ (standard build) and record `godot --version` in `CLAUDE.md`
- [ ] `.\tools\run_tests.ps1`: first headless run of all five test scenes; fix every error and warning
- [ ] `.\tools\run_stress_test.ps1` on the RTX 3070 Ti; log the result in `decisions.md`
- [ ] Open the project in the editor once; commit the generated `.uid` and `.import` files
- [ ] Play `test_drifter.tscn` for 10 minutes and write the first `playtest-log.md` entry

## 1. Top-down camera and twin-stick movement for a capsule player

- [x] `Data` autoload that loads `data/*.json`, with typed getters
- [x] `Events` autoload (signal bus) and `GameState` autoload
- [x] Capsule `CharacterBody3D` with WASD / left-stick movement, acceleration from data
- [x] Mouse aim (ray onto the ground plane) and right-stick aim; body turns to face aim
- [x] Fixed steep top-down camera that follows the player
- [x] Test scene `scenes/tests/test_player.tscn`

## 2. Grey-box room with colliders, rendered black

- [x] Black unlit material
- [x] Level with two rooms and a corridor, crates and pillars, all with colliders on layer 1
- [x] Debug reveal (F1) that shows the grey box in dim grey
- [x] Test scene `scenes/tests/test_grey_box.tscn`

## 3. Pulse: expanding ring of raycasts storing hit points

- [x] `PulseEmitter`: cooldown, battery, noise event, wave speed and range from data
- [x] Angle-bin raycasts at several heights, segment per frame, per-frame ray budgets
- [x] Jittered follow-up rays around each hit for density
- [x] Hit types: wall, enemy, pickup (by group)
- [x] Test scene `scenes/tests/test_pulse.tscn`

## 4. Instanced point renderer with fade by age and colour by type

- [x] `PointCloud` ring buffer on one MultiMesh, writes only new points
- [x] Point shader: fade and shrink by age, colour walls by distance, enemies red, pickups amber
- [x] Debug HUD: FPS, frame time, live points, battery, cooldown
- [x] Stress test scene: 200,000 points at 1080p, vsync off, results to a file
- [ ] **Run the stress test on the RTX 3070 Ti and log the result in `decisions.md`** (see above)

## 5. One Drifter that walks to the last pulse it heard

- [x] Drifter `CharacterBody3D` on layer 3 with a navigation agent
- [x] Hears `Events.pulse_emitted` inside the noise radius and walks to the pulse origin
- [x] Red tag when a pulse hits it: red points that move with it, a distance label, fade over the tag lifetime
- [x] Test scene `scenes/tests/test_drifter.tscn`

## Found along the way

- [ ] Add `data/*.json` to the export filter ("Filters to export non-resource files") when the first
      export preset is made, or the game will not find its tuning data
- [ ] Passive sweep (6 m, free, walls only): needed for the prototype to be playable in the dark
- [ ] Pulse sound (sonar ping) and a placeholder Drifter sound, placed in 3D
- [ ] Drifter "last seen" ghost after the tag fades
- [ ] Fire: a placeholder hitscan rifle so the Drifter can be killed
- [ ] Inputs `fire`, `focus_beam`, `ability`, `interact` and `pause` are mapped but do nothing yet
- [ ] Camera smoothing above 60 Hz: the camera follows in the physics step; try physics
      interpolation once the stress test shows it doesn't cost the point cloud anything
- [ ] Battery pickups (the prototype regenerates battery instead; see `decisions.md`)
