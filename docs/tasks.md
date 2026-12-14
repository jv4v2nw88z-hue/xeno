# Tasks: phase 1, pulse prototype

Gate: a tester says the pulse feels good with no art. Tick tasks as they land; add new ones as they
are found.

## Setup

- [x] Repo scaffold, `project.godot`, input actions, `.gitignore`, `.gitattributes`
- [x] `CLAUDE.md`, `docs/`, `data/pulse.json`
- [x] Project skills: `new-system`, `tune`, `playtest-notes`, `asset-import`
- [ ] Install Godot 4.6+ and record the exact version in `CLAUDE.md`
- [ ] Open the project in the editor once so Godot writes `.uid` and `.import` files; commit them

## 1. Top-down camera and twin-stick movement for a capsule player

- [ ] `Data` autoload that loads `data/*.json`, with typed getters
- [ ] `Events` autoload (signal bus) and `GameState` autoload
- [ ] Capsule `CharacterBody3D` with WASD / left-stick movement, acceleration from data
- [ ] Mouse aim (ray onto the ground plane) and right-stick aim; body turns to face aim
- [ ] Fixed steep top-down camera that follows the player
- [ ] Test scene `scenes/tests/test_player.tscn`

## 2. Grey-box room with colliders, rendered black

- [ ] Black unlit material
- [ ] Level with two rooms and a corridor, crates and pillars, all with colliders on layer 1
- [ ] Debug reveal (F1) that shows the grey box in dim grey
- [ ] Test scene `scenes/tests/test_grey_box.tscn`

## 3. Pulse: expanding ring of raycasts storing hit points

- [ ] `PulseEmitter`: cooldown, battery, noise event, wave speed and range from data
- [ ] Angle-bin raycasts at several heights, segment per frame, per-frame ray budgets
- [ ] Jittered follow-up rays around each hit for density
- [ ] Hit types: wall, enemy, pickup (by group)
- [ ] Test scene `scenes/tests/test_pulse.tscn`

## 4. Instanced point renderer with fade by age and colour by type

- [ ] `PointCloud` ring buffer on one MultiMesh, writes only new points
- [ ] Point shader: fade and shrink by age, colour walls by distance, enemies red, pickups amber
- [ ] Debug HUD: FPS, frame time, live points, battery, cooldown
- [ ] Stress test scene: 200,000 points at 1080p, vsync off, results to a file
- [ ] **Run the stress test on the RTX 3070 Ti and log the result in `decisions.md`** (needs Godot)

## 5. One Drifter that walks to the last pulse it heard

- [ ] Drifter `CharacterBody3D` on layer 3 with a navigation agent
- [ ] Hears `Events.pulse_emitted` inside the noise radius and walks to the pulse origin
- [ ] Red tag when a pulse hits it: red points that move with it, a distance label, fade over the tag lifetime
- [ ] Test scene `scenes/tests/test_drifter.tscn`

## Found along the way

- [ ] Add `data/*.json` to the export filter ("Filters to export non-resource files") when the first
      export preset is made, or the game will not find its tuning data
- [ ] Passive sweep (6 m, free, walls only): needed for the prototype to be playable in the dark
- [ ] Pulse sound (sonar ping) and a placeholder Drifter sound, placed in 3D
- [ ] Drifter "last seen" ghost after the tag fades
- [ ] Fire: a placeholder hitscan rifle so the Drifter can be killed
