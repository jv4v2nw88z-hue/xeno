# Decision log

Newest last. Each entry: date, decision, why, alternatives considered.

## 2026-12-14: Engine is Godot 4.6+

- **Why:** scenes, resources and scripts are short text files Claude can write and edit without an
  editor open; runs headless from a terminal; free, MIT licence. See [09-tech.md](09-tech.md).
- **Alternatives:** Unity 6 (better lidar tooling and headroom, but YAML scenes full of IDs and an
  editor-bound workflow), Unreal 5, Three.js. The week-one stress test can still reverse this.

## 2026-12-14: Project name is Xeno

- **Why:** the working title from the design doc. The final title is an open question.
- **Alternatives:** none yet.

## 2026-12-14: GDScript first

- **Why:** fastest iteration, no .NET build, the standard Godot build is enough. Per-point work stays
  out of GDScript by design (MultiMesh ring buffer + shader).
- **Alternatives:** C# for the pulse/point hot path if profiling shows GDScript is the bottleneck;
  GDExtension or a compute shader after that.

## 2026-12-14: Godot was not installed at first, so the first build was written blind

- **Decision:** wrote every file (project, scenes, scripts, shaders, tests) without an engine, as the
  setup prompt asked, then installed Godot 4.8 with winget once the user said yes.
- **First headless run found three bugs**, all fixed: a `const` preloaded material was being edited
  (4.8 refuses that; it is now a `static var`); the navigation agent height (1.8 m) was not a
  multiple of the 0.25 m cell height (warning; now 2.0 m); and the Drifter never walked (below).
- **Alternatives:** stop and wait (the prompt said not to).

## 2026-12-14: Repository layout and git

- **Decision:** the project lives in `xeno/` (the folder that holds `project.godot`), on branch
  `main`. No global git identity was set, so a repo-local `user.name`/`user.email` was set for the
  commits. Commits are local only; nothing is pushed.
- **Decision:** `.gitignore` ignores `.godot/` (Godot 4's import and shader cache) but **not**
  `*.import` or `*.uid` files. Godot 4 keeps import settings and stable resource IDs in those, and
  its docs say to commit them. The setup prompt listed "`*.import` cache"; read that as the cache.
- **Decision:** Git LFS for `.png .jpg .wav .ogg .glb .blend .fbx .ttf .otf`; `.ps1` files keep CRLF.

## 2026-12-14: Input map

- **Decision:** `aim` is four actions (`aim_left/right/up/down`) on the right stick, because an input
  action cannot hold a mouse position. Mouse aim is a ray from the camera onto the ground plane; the
  last device moved wins. Bindings: move WASD / left stick; fire LMB / RT; pulse Space / RB;
  focus beam RMB / LT; ability Q / LB; interact E / A; pause Esc / Start. Added `debug_reveal` (F1)
  and, later, `toggle_sweep` (Tab / D-pad up).
  Letter keys use physical keycodes, so WASD works on any keyboard layout.
- **Alternatives:** pulse on RMB (but focus beam is a hold, which suits a trigger/mouse button better).

## 2026-12-14: Physics layers and groups

- **Decision:** layers 1 world, 2 player, 3 enemies, 4 pickups. Pulse rays see 1, 3 and 4, never the
  player. Groups: `player`, `enemy`, `pickup`, `point_cloud`, `pulse_emitter`.

## 2026-12-14: Data files and the Data API

- **Decision:** added `data/view.json` for camera and sensor-view look (point size, colours, label
  size), beside the four files the prompt listed. `Data.num/integer/text/color/floats/flag/section`
  read values with dotted keys (`"warden_7.move_speed_mps"`) and `push_error` on a missing key.
- **Decision:** numbers the design does not set yet (move speeds, camera framing, enemy stats) are
  filled with prototype guesses and listed under a `_placeholder` key in their JSON object.
- **Decision:** colours and sizes for the floor grid live in its material (`sensor_grid.tres`), as
  cosmetic art values; anything that affects how readable the scan is lives in `data/view.json`.

## 2026-12-14: How the pulse casts rays

- **Decision:** the ring is 180 angle bins x 3 heights (0.3, 0.9, 1.5 m) = 540 slots. Each physics
  frame every open slot casts only the segment from where it last checked to the wave front; the
  first hit closes the slot (walls block the wave) and queues 6 jittered rays (random angle inside
  the bin, height +/- 0.25 m, from the origin, reaching 0.75 m past the hit). Budgets: 540 slot
  rays and 600 jitter rays per frame. Each bin gets a fresh random angle per pulse, so repeated
  pulses fill in different spots. About 3,000-4,000 points per pulse in the grey box.
- **Why:** firing rays from the origin to the front each frame and keeping only hits in the newest
  band paints each direction once per pulse (a few hundred points); casting everything at pulse
  start is a 15,000-ray hitch. Segments keep the work proportional to the wave and give a clean
  front edge.
- **Alternatives:** compute-shader ray marching against a signed distance field (later, if the ray
  cost shows up in profiles); Jolt batch queries from C#.
- **Note:** ray heights are measured from the emitter's own height, which assumes flat floors.

## 2026-12-14: How points are stored and drawn

- **Decision:** one `MultiMesh` of `point_buffer_size` instances is the ring buffer. Each write sets
  one instance's transform and custom data (spawn time, lifetime, type, random). Only new points
  are written. The buffer is zero-filled and copied to the CPU at load, so the first pulse does not
  trigger a GPU read-back. A fixed custom AABB stops Godot rebuilding bounds from 200,000
  instances after each write.
- **Decision:** the shader fades points by dimming them to black (the background) and shrinking
  them, so points stay opaque: no blending, no sorting. Points are round billboard quads by default;
  `data/view.json` `point_mesh: "point"` switches to hardware points (cheaper, square, fixed pixel
  size). The stress test measures both.
- **Decision:** enemy points do not go in the shared buffer. Each enemy has a small `PulseTag`
  MultiMesh (384 points) in its own local space, so the outline moves with it, plus a synthetic ring
  of 48 points on its capsule so a glancing hit still shows its shape, and a `Label3D` with name,
  distance and X/Y.
- **Decision:** headless tests cannot read MultiMesh instances back (the dummy renderer returns
  defaults), so `PointCloud.record_history` keeps a CPU copy of every point for tests only.

## 2026-12-14: Prototype battery regenerates

- **Decision:** `prototype_battery_regen_pct_per_s` = 1.5 %/s, so a playtest does not end after 12
  pulses. This is **not design**: the design says batteries are found, crafted or bought. Set it to
  0 to test the real rule. Listed in open questions.
- **Alternatives:** a debug refill key; battery pickups (a task).

## 2026-12-14: Passive sweep

- **Decision:** a `PassiveSweep` node on the player (`scripts/lidar/passive_sweep.gd`). The line
  turns once every `passive_sweep_period_s` (2.5 s), clockwise on screen. Every physics frame it
  casts one ray per angle step it passed (`passive_sweep_rays_per_rev` = 240 a turn, about 1.6 a
  frame, capped at `passive_sweep_max_rays_per_frame`), each at a random spot inside its step and a
  random height inside the pulse's height band, from wherever the player stands now. Hits become
  wall points that last `passive_sweep_dot_lifetime_s` (3 s).
- **Why these numbers:** the design only says "slow", "about 6 m" and "low density". 240 rays a
  turn puts dots about 16 cm apart at 6 m, sparse next to a pulse (thousands of points). A 3 s
  lifetime is a little over one turn, so the nearby walls stay faintly visible as a radar afterglow
  but never build into a map; only pulses do that. All four are open questions to tune in playtests.
- **Decision:** its rays see only physics layer 1 (world). They pass through enemies and pickups,
  so the sweep can never reveal them, not even as a gap in a wall. It is silent (no
  `Events.pulse_emitted`) and costs no battery.
- **Decision:** a dim radar wedge on the floor shows the line: a 1.5 px bright leading edge and a
  faint 40 degree afterglow (`sweep_*` in `data/view.json`). It is additive and ignores depth, so
  the invisible black walls can't cut its outline and give the room's shape away.
- **Alternatives:** a 360 degree "breathing" ring (no direction to read); casting from a fixed
  point (the design says "around the player"); a continuous beam with dense points (that is the
  focus beam's job).

## 2026-12-14: Unscanned geometry is never drawn

- **Decision:** every black stand-in mesh (walls, props, the battery pickup, the Drifter's body) is
  on render layer 2, named "unseen", and on no other layer. `TopDownCamera` leaves layer 2 out of its
  cull mask; F1 adds it back. The level generator (`tools/gen_grey_box_01.py`) writes `layers = 2` on every mesh but the grid.
- **Why:** black geometry was invisible against the black background but still opaque, so it cut
  holes in the floor grid. Every room, crate and the walking Drifter showed as a black shape, which
  broke pillar 1 ("You only see what you scan").
- **Side effect:** walls no longer hide dots behind them from the camera. From this steep angle the
  only dots that could be behind a wall are on faces the pulse can't reach anyway.
- **Alternatives:** draw the grid on top of everything (grid lines would cross the player and the
  dots); give the walls the grid shader (perspective would make the grid on wall tops misalign);
  drop the grid (the design calls for it, and it shows movement in the dark).
- **Rule for later:** any new stand-in mesh for something the player must scan goes on layer 2
  only. `test_grey_box` and `test_drifter` check it.

## 2026-12-14: Death ends the run

- **Decision:** the smallest real run loop (docs/02-core-loop.md). The main scene is now a hub
  screen (`scenes/hub/hub.tscn`): runs, best time, kills and salvaged data so far; E / A / Enter
  starts a run. A run is a scene rooted in `RunScene` (`scenes/run/run_grey_box.tscn`: the grey box,
  the player and two Drifters on the level's spawn markers). `GameState` tracks the run (clock,
  kills, data, pulses, pickups, damage).
- **Decision:** dying ends the run: the run clock stops, salvaged data is banked and saved
  (`user://meta.json`: runs, data_banked, best_time_s, total_kills), and after 2 s a summary shows
  (`RunSummary`) with "BUILD LOST"; R / Back returns to the hub. The next run starts from nothing
  (fresh weapon, ammo, no power-ups), which is the lost build.
- **Placeholder:** salvaged data is 5 per kill (`data/run.json`). The docs don't say where it comes
  from; open question. Nothing spends it yet (the hub's rooms aren't built).
- **Kept:** test scenes are not runs; there, R after death still restarts the scene. The choice is
  made at the moment of death, so the summary's R can't also reload the scene.
- **Also:** `Events.player_damaged` now reports the health actually lost (no overkill), so the
  summary's damage total is right.
- **Alternatives:** waiting for the real hub and floor generator (leaves death a dead end for now);
  saving with Godot's ConfigFile instead of JSON (JSON matches data/ and is easy to read).

## 2026-12-14: Arcade power-ups (Overcharge, Floodlight, Decoy, EMP)

- **Decision:** a `PowerUps` node on the player runs them; each is a pickup kind
  (`scenes/pickups/<kind>.tscn`, numbers in `data/pickups.json`, all placeholders except the
  design's 10 s and 8 s durations).
- **Overcharge (10 s):** "unlimited pulses" read as: no battery cost and a 0.5 s cooldown instead of
  3 s (not zero, or holding Space would fire 60 pulses a second). Every pulse is still loud.
- **Floodlight (8 s):** "the whole room lit" done the lidar way, not by turning on lights: a silent
  scan (14 m, fast wave, dots that fade in 1.4 s) repeats every 0.6 s around the player. Nothing
  hears it. A second, silent `PulseEmitter`; new `Events.scan_started` covers silent scans too.
- **Decoy (carried, max 2):** the docs only name it. Made it a throwable: the new "decoy" action
  (G / Y) throws one 8 m along your aim (short of walls); for 10 s it pings like a pulse every 1.5 s
  (18 m noise), and Drifters that hear it go there. Unlike the others, it isn't used on the spot.
- **EMP (instant):** "clears the screen": every enemy within 20 m dies at once (`on_emp`), with a
  pale-blue flash, a loud bang (30 m noise) and one silent scan so you see what's left.
- **Taking a running timed power-up** refreshes it to its full duration; it doesn't stack.
- **Fix found on the way:** a pulse wave could stay open forever when its front rounded up in a
  32-bit slot distance (seen with the Floodlight's 14 m at 60 m/s). Slots now always get their last
  cast once the wave reaches full range.
- **Alternatives:** Floodlight as a real light showing the grey box meshes (breaks "you only see
  what you scan"); Decoy that deploys on the spot (simpler, much less useful).

## 2026-12-14: Ammo and reloads

- **Decision:** each weapon has a magazine and a carried reserve (`data/weapons.json`; rifle:
  30-round magazine, 60 carried at the start, 180 max, 1.8 s reload, all placeholders). Every
  shot spends a round. "reload" (R / X) moves only the missing rounds out of the reserve when the
  reload ends; a reload can't be cancelled and you can't fire during it.
- **Decision:** pulling the trigger on an empty magazine reloads by itself; with no reserve either
  it clicks dry (`dry_fire.wav`). The HUD shows "30 / 60" bottom-right, "RELOADING", "EMPTY".
- **Decision:** ammo boxes (`scenes/pickups/ammo.tscn`, kind "ammo", +30 rounds) refill the held
  weapon's reserve, never past the cap, and stay put if it's full. One in room B of the grey box.
- **Decision:** R is both reload (alive) and restart (dead); they never overlap.
- **Alternatives:** a single ammo pool with no magazines (less tension); dropping the rest of the
  magazine on reload, as in some survival games (harsher; open question).

## 2026-12-14: Battery pickup and pickup labels

- **Decision:** the grey box's battery case is now a `Pickup` (`scenes/pickups/battery.tscn`, kind
  "battery"): walking over it adds 35 % pulse battery (placeholder), never past max, and only if
  the battery isn't full. `PulseEmitter.add_battery()`. Placed by the generator as before.
- **Decision:** a pulse that touches a pickup shows its name above it for 6 s (amber, like enemy
  tags), since every case looks alike in the dark.
- **Kept for now:** the prototype's battery regeneration (1.5 %/s). With battery pickups it works
  against scarcity: open question.

## 2026-12-14: Medkits heal over time (team request)

- **Decision (from the team):** a medkit heals 30 hp at 2.25 hp/s (about 13 s), not all at once.
  `Player.start_regen(total, rate)`; `Events.player_regen_started`. The HUD shows the healing still
  to come ("HULL 50 / 100  +30").
- **Rules chosen:** healing stops at max health and the rest is lost; a hit doesn't cancel it; a
  second medkit adds its 30 to what's still to come (same rate); a medkit is only used if hurt.
- **Alternatives:** a second medkit resetting rather than stacking; keeping the leftover for later
  hits (a hidden health store, harder to read).

## 2026-12-14: Health pickups (medkits)

- **Decision:** a general `Pickup` (`scripts/pickups/pickup.gd`): a `StaticBody3D` on physics
  layer 4 in the "pickup" group, with a black case on the unseen render layer, plus an `Area3D`
  collector (radius from data) that sees only the player. `data/pickups.json` gives each pickup a
  kind; the first is `medkit` (kind "health", heals 35, placeholder). Scene: `scenes/pickups/medkit.tscn`.
- **Decision:** `Player.heal(amount)` never goes past max health and returns what it actually
  restored; a pickup that would restore nothing (full health) stays where it is. Standing on one
  when you get hurt takes it at once. Dead players can't collect. Events: `player_healed`,
  `pickup_collected`. The HUD flashes soft green; a chime plays (`pickup_medkit.wav`).
- **Decision:** like enemies, a pulse that touches a pickup draws its whole case (70 points over
  every face, once per pulse), not just the side its rays hit. Without it a medkit read as a thin
  amber line, easy to miss. The sweep still never shows pickups.
- **Decision:** two medkits in the grey box (one per room), placed by `tools/gen_grey_box_01.py`.
- **Alternatives:** a collect button (`interact`) instead of walking over (slower, more deliberate;
  Dead Ops pickups are walk-over); always consuming at full health (wasteful in a scarcity game).

## 2026-12-14: Drifters notice the sweep only when it reaches them (team request)

- **Decision (from the team):** a Drifter the passive sweep paints (inside its 6 m reach, with
  nothing in between) notices it, once per pass: it growls and walks to where the player stood.
  Drifters the sweep doesn't reach never react. Not a noise event, so it can't spread to others.
  `reacts_to_sweep` in `data/enemies.json` lets other enemy types opt out.
- **Why:** the free sweep now has a cost up close, which gives the Tab toggle a real use (sneaking).
- **Also decided by the team:** keep close-range sensing (3.5 m) and the strike flash. Both open
  questions are closed.
- **Alternatives:** the sweep as a short-radius noise (simpler, but it would alert Drifters behind
  walls it never touched).

## 2026-12-14: Any scan shows the whole enemy (team request)

- **Decision (from the team):** when a scan touches an enemy, draw its whole body, not just the few
  points the rays hit. `PulseTag.shell_points()` spreads points evenly over the enemy's capsule
  (a spiral by area, bottom cap to top cap, back included).
  - **Pulse:** the tag's outline is now that full shell (160 points, was a 48-point ring), stored
    in the enemy's space so it moves with it.
  - **Sweep:** an enemy hit paints a 120-point shell into the shared cloud, at most once a second,
    so one pass draws one body however many rays hit. It stays where it was painted, so a walking
    Drifter leaves a trail of fading snapshots.
- **Why a capsule:** it matches the collision shape; real enemy silhouettes come with real models.

## 2026-12-14: Drifter attack and player health

- **Decision:** the player has health (100, `characters.json`), `take_damage()`, 0.5 s of
  invulnerability after a hit, a hurt sound and `Events.player_damaged(amount, health, source)`.
  At zero: `Events.player_died`, controls stop, the sweep switches off (the lidar dies with you)
  and R / Back (`restart`, a new input) reloads the scene. No regeneration (design: health comes
  from searching).
- **Decision:** a `PlayerHud` CanvasLayer inside the player scene: hull bar bottom-left (red below
  30 %), a red screen flash on each hit, "SIGNAL LOST" on death. It lives in the player scene so
  every scene with a player gets it.
- **Decision:** the Drifter senses the player within 3.5 m if nothing solid is between their chests,
  and shuffles straight at them. Within 1.3 m it winds up for 0.7 s (a rising snarl), then strikes:
  20 damage if the player is still within 1.8 m. Its whole body flashes red on the swing. Then it
  recovers for 1 s and heads for wherever the player is now. Ways out: step back during the
  wind-up (dodge), or shoot it (the stagger cancels the swing and it can't start another until it
  recovers its balance). A noise doesn't pull a Drifter off a player it is already after.
- **Why sensing:** without it a Drifter only ever walks to a noise, and a quiet player could stand
  next to one with no danger. This goes beyond the design doc, so it is an open question.
- **Alternatives:** contact damage (simpler, but no tell and no way to dodge); attacks only after a
  noise (truer to the doc, but no threat up close).

## 2026-12-14: Placeholder audio

- **Decision:** five placeholder sounds synthesized by `tools/gen_sfx.py` (numpy, fixed seed): pulse
  ping, pulse echo, gunshot, Drifter moan, Drifter death. Our own work, so CC0 and no download.
  Real sound design replaces them later under the same file names.
- **Decision:** 3D sound is heard from the player: an `AudioListener3D` ("Ears") 1.5 m above the
  player, not the camera 30 m up, so distance falloff and left/right match what the player stands
  next to. It doesn't turn with the aim, so screen left is always ear left.
- **Decision:** the ping and the gunshot are the player's own kit, so they are not positional.
  Echoes are: the pulse ring is split into 8 sectors, and the first time a sector collects 6 wall
  hits, `PulseEmitter.pulse_echo(position, delay)` fires with the mean of those hits and the time
  the wave took to reach them; `PulseAudio` plays the echo there after that delay. Near walls answer
  first, open directions not at all. The delay uses the (slow, visual) wave speed, not real sound.
- **Decision:** the Drifter moans every 4-9 s (random, so a group isn't in unison), growls a little
  higher when it hears a noise, and its death cry gets its own player so it outlives the body.
- **Gotcha (tests):** with `--fixed-fps` the game runs faster than real time but the audio thread
  mixes in real time, so quitting right after the checks left sounds "playing" and Godot reported
  leaked playbacks at exit. `XenoTestScene` now stops every player and waits a few real
  milliseconds before quitting.
- **Alternatives:** `AudioStreamGenerator` at run time (no files, but more CPU and harder to swap
  for real sounds); downloading CC0 packs (needs the team's OK to fetch and vet).

## 2026-12-14: The passive sweep shows enemies, and can be turned off (team request)

- **Decision (from the team, not Claude):** the sweep's rays now see enemies. A hit leaves a red
  point in the shared cloud with the sweep's 3 s lifetime. The points stay where they were painted,
  so a walking Drifter leaves a fading trail of blips that shows its heading. No tag: no outline
  that follows it and no distance label, which still take a pulse. Pickups stay hidden.
- **Decision:** `toggle_sweep` (Tab, D-pad up) turns the sweep off and on; the HUD shows its state.
- **Design doc updated** (`03-lidar-system.md`). This changes the trade at the heart of the game:
  the sweep is now a free, silent, short-range enemy detector, so the pulse matters less up close.
  Worth watching in playtests (open question).

## 2026-12-14: Gun, enemy damage and noise

- **Decision:** a hitscan `Gun` (`scripts/player/gun.gd`) on the aim pivot, 1.1 m up, firing level
  along the aim. Hold `fire` for automatic fire. Stats per weapon in `data/weapons.json`; the
  character's `starting_weapon` picks one (WARDEN-7: `assault_rifle`, per 04-characters.md). All
  numbers are placeholders: 10 damage, 10 shots/s, 40 m range, 15 m noise.
- **Decision:** bullets hit the world and enemies only. A wall hit splashes 5 wall dots that last
  2 s, so shooting in the dark shows a little of what you hit; an enemy hit flashes a red dot. A
  40 ms tracer shows the line. No muzzle-flash light yet (that is the light-mask system).
- **Decision:** a new `Events.noise_made(origin, radius, source)` for anything enemies can hear.
  The pulse emits it (as well as `pulse_emitted`) and so does every shot; the Drifter listens to it
  instead of `pulse_emitted`. Shooting a Drifter therefore also calls it, and any Drifter within
  15 m, to where you fired from.
- **Decision:** the Drifter has health (60, so 6 hits). A hit staggers it for 0.4 s at 20 % speed.
  At zero it bursts into 60 red dots, emits `Events.enemy_killed` and is freed.
- **Not built:** ammo and reloads (the design says ammo is scarce and weapon-specific); the Drifter
  does not attack yet, so there is nothing to fear. Both are tasks.
- **Gotcha:** the player scene already had a mesh named `Gun` under `Pivot`. Two siblings with the
  same name in a `.tscn` leaked a node at exit; the gun node is `Pivot/Weapon`.

## 2026-12-14: Camera framing and the floor grid

- **Decision:** pitch 65 degrees, 34 m back, 45 degree FOV: about 47 x 26 m on screen at 16:9. That
  shows most of a 30 m pulse sideways but not up and down. The camera follows in the physics step;
  physics interpolation is off for now (untested interaction with the per-instance MultiMesh writes).
- **Decision:** a faint world-space green grid on the floor gives a sense of motion in the dark.
  It stands in for the sensor HUD grid (vertical slice). It reveals no walls (see "Unscanned
  geometry is never drawn" for how a first version did).

## 2026-12-14: Drifter navigation

- **Decision:** the grey box bakes its navigation mesh synchronously at load from static colliders
  on layer 1. The Drifter uses `NavigationAgent3D` (no avoidance), walks straight at the target until
  the map has synced, and goes idle when it arrives or the path ends.
- **Decision:** the Drifter targets where the pulse *started*, and a newer pulse replaces the target.
- **Decision:** the Drifter keeps its own forward-only waypoint index, measured on the ground plane.
  **Why:** the baked navigation mesh sits about 0.5 m above the floor, so `NavigationAgent3D`'s 3D
  "waypoint reached" check never fires and its index stays at 0; steering at that first waypoint
  left the Drifter standing still or rocking back and forth. **Alternatives:** a hard-coded
  `path_height_offset` (breaks if cell sizes change); a larger `path_desired_distance` (cuts corners).

## 2026-12-14: Tests

- **Decision:** every test scene extends `XenoTestScene`. Played with F6 it is a sandbox; started
  headless it runs `run_checks()` and exits with the number of failed checks. `tools/run_tests.ps1`
  runs them all with `--fixed-fps 60` (deterministic time) and also fails a scene on any `ERROR:`
  or `WARNING:` line. The stress test is a separate, windowed run.

## 2026-12-14: Stress test (week one, 200,000 points at 1080p)

- **Result: PASS** (2026-12-14, Godot 4.8, RTX 3070 Ti, Vulkan Forward+, 1920x1080, vsync off).
  Full table in `docs/stress-test-latest.md`.

  | Phase | Avg fps | 1% low | GPU ms | Render CPU ms | Script ms | Rays/frame |
  | --- | --- | --- | --- | --- | --- | --- |
  | static_quad | 245 | 243 | 0.58 | 0.09 | 0.00 | 0 |
  | static_points | 245 | 243 | 0.38 | 0.09 | 0.00 | 0 |
  | writes_quad (2,000 new points a frame) | 245 | 243 | 0.58 | 0.11 | 0.78 | 0 |
  | pulses_quad | 245 | 242 | 0.50 | 0.09 | 0.26 | 153 |

  The fps is the same in every phase, so it is a frame cap (display or driver), not the game. GPU
  time is the real headroom: about 0.6 ms of a 16.7 ms (60 fps) frame. **Decision:** stay on Godot
  and GDScript; keep round billboard quads (`point_mesh: "quad"`) as the default, since they cost
  only about 0.2 ms more than hardware points. A screenshot of `test_drifter` after one pulse
  confirmed the points actually draw (pale green walls, amber pickup).
- The pass bar was: average 60 fps or more at 1920x1080, vsync off, with 200,000 live points, in
  both the static and the live-pulse phases.
- **What it measures**, per phase (`static_quad`, `static_points`, `writes_quad`, `pulses_quad`):
  average and 1% low fps, worst frame, GPU ms, render CPU ms, script ms, rays per frame.
- **If it fails, try in this order** (each is a data change or already built): `point_mesh: "point"`;
  smaller `point_size_m`; lower `max_bin_rays_per_frame` / `max_jitter_rays_per_frame`; fewer
  `angle_bins`; then move the pulse ray loop to C# and, last, the point writes to a compute shader.
  Record each attempt here with its numbers.

## 2026-12-14: Five-agent run, contracts and ownership (Agent 5)

- **Decision:** the vertical slice is built by five agents in parallel worktrees. docs/contracts.md
  fixes the shared interfaces up front: new Events signals (	hreat_changed, surge_started,
  surge_ended, ake_blip, heat_changed, objective_completed, camera_shake_requested),
  input action debug_overlay (F3), audio buses Master/Music/SFX/Enemies/Ambience, and rulings where
  two agents touch one thing: screen shake is a signal the camera answers; WARDEN-7 heat joins the
  PulseEmitter through a scanner_power group interface; a disguised Mimic leaves group enemy
  and joins disguised; new tuning goes in per-owner sections or files (data/feedback.json,
  data/levels.json).
- **Why:** each agent may only edit its own folders, so every cross-folder touch needs an agreed
  interface before work starts, or agents block on each other.
- **Alternatives:** let agents edit shared files and resolve conflicts at merge time (slower, riskier).
- **Side effect to check:** a disguised Mimic can't be shot until it moves.

## 2026-12-14: Windows export preset and hub character select (Agent 5)

- **Decision:** export_presets.cfg has a "Windows Desktop" preset exporting to uilds/windows/Xeno.exe
  (git-ignored), with data/*.json in the non-resource include filter and the test scenes and scripts
  excluded. A test --export-pack contains all nine data files. The hub's left/right picks
  GameState.selected_character from every entry in data/characters.json (Data.entries).
- **Why:** the game reads its tuning from JSON at runtime; without the filter an export would start
  with no data. The character list comes from data so a new character needs no hub change.
- **Not done:** the .exe itself. Godot's export templates for 4.8 are not installed on this PC, and
  downloading them needs the owner's go-ahead.

## 2026-12-14: Enemy base class (Agent 2)

- **Decision:** every enemy extends Enemy (scripts/enemies/enemy.gd), with EnemyNavigator and
  EnemyVoice components. Melee (wind-up, strike, recover), hearing, senses and navigation live in
  the base; a type overrides _think, _on_scanned, _is_busy, _arrived, _after_attack,
  _speed, _build_voice. One shared Enemy.State enum (IDLE, INVESTIGATING, CHASING, WINDUP,
  RECOVERING, FROZEN, LUNGING, DISGUISED, CHARGING). drifter.gd went from 424 to 28 lines with
  behaviour unchanged.
- **Why:** every planned enemy walks and hits the same way; only the triggers differ. One enum lets
  the director and the F3 overlay read any enemy alike.
- **Alternatives:** one enum per type; separate component nodes per concern (more wiring, no gain yet).
- Hearing flags per enemy in data/enemies.json: hears_noise and hears_decoys (a Decoy can still
  draw the Listener, which ignores gunshots). Enemy voices play on the Enemies bus; newer enemies keep
  voice numbers under <type>.voice in data/enemies.json.

## 2026-12-14: Camera framing, sensor HUD, ghosts, focus beam (Agent 1)

Full reasoning in `docs/agents/1-lidar.md`.
- **Camera framing:** lean toward the aim (up to 6 m, measured from the cursor's offset from screen centre)
  and pull back to 1.3x while your own pulse travels (about 61 x 34 m), hold 0.5 s, ease back. The outer
  ring of a 30 m pulse still runs off screen; edge arrows cover it. Only the followed player's own loud
  pulse zooms (Floodlight/EMP would pump it). Proposed answer to the open question; numbers are placeholders.
- **Shake** uses `h_offset`/`v_offset`, scaled by `shake_strength` in `user://settings.json` (1.0 if
  missing); a weaker shake never cuts a stronger one short.
- **Physics interpolation** is switched on at runtime by the camera (`view.json physics_interpolation`);
  `PointCloud` opts out. Turning it on in `project.godot` waits on the ray-cost bench.
- **Sensor HUD** is added by `TopDownCamera` and contacts by `PointCloud`, so no other scene needs
  editing. Range rings are projected world circles. Contacts come from `Events.enemy_tagged`; fake blips
  draw identically (and leave ghosts). Nothing draws while the player is dead.
- **Ghosts** use their own small MultiMesh (16 x 64 points) so a new tag or kill clears them at once;
  lifetime 8 s, placeholder.
- **Focus beam** placeholders (`pulse.json focus_beam`): 14° cone, 20 m, 48 rays a frame, 10 % battery a
  second, silent. It paints enemy hits itself and calls `on_focus_hit` once per tick per enemy; it reads
  its own input, so adding it to `player.tscn` is the only wiring.

## 2026-12-14: Stalker, Mimic, Listener, Swarm and the AI director (Agent 2)

Full reasoning and every number in `docs/agents/2-enemies.md` and `data/enemies.json` (placeholders
listed under `_placeholder`).
- **Stalker:** freezes when scanned, with a 2 s re-freeze cooldown so the beam can't pin it; the lunge has
  no wind-up and commits to a direction (a side-step dodges it). It hunts toward the player every 6 s.
- **Mimic:** a 0.9 x 1.6 x 0.9 m block that reads as a crate; reveals when the player is within 2.5 m with a
  clear line or when hurt, re-disguises after 8 s idle; ignores noises while disguised. `PulseTag` has a
  `disguised` mode (white points, no outline or label, no `enemy_tagged`).
- **Listener:** blind; hears pulses and Decoy pings (not gunshots) at 1.5x the pulse's noise radius;
  strikes only what it runs into, then waits for the next pulse.
- **Threat** = pressure (time on floor, missing health) + heat (noise, damage, objectives; cools), clamped
  0..1. Surge at 0.85, held 20 s, then 30 s of quiet. Early noise is answered by Drifters; Stalkers from
  60 s, up to 3; the Swarm (8 small enemies) arrives in the surge. Spawns only at markers at least 10 m away
  and out of sight; if none is hidden the spawn is skipped. Max 14 alive.
- **Horror tools** only in the build-up: fake blips from threat 0.5, distant sounds from 0.3 behind the aim.
- The `Director` creates its `HorrorTools` and the F3 `EnemyDebugOverlay` itself; a floor needs one node.

## 2026-12-14: Modular kit, rooms and Pump halls floor 1 (Agent 4)

Full reasoning in `docs/agents/4-levels.md`.
- **Kit:** 2 m grid; walls 0.4 m thick, 3 m high, on grid lines; a doorway is 4 m with a 2 m opening and a
  lintel above the highest pulse ray. Thin parts sit on the pulse's ray heights (0.3, 0.9, 1.5 m) or they
  get no points. Box and cylinder colliders only (no trimesh).
- **Rooms** are `RoomModule` scenes; every socket ships open and a floor lists `sealed_sockets`. A floor
  bakes one navigation region over all rooms (separate bakes leave gaps at doorways). Navigation maps sync
  a few physics frames after a bake.
- **Floor 1:** Intake -> corridor -> Junction (Pump hall west, Storage east) -> Generator hall (objective)
  -> Valve room -> locked exit -> Safe room; Locker west of the Intake. Restoring power is a 2 s hold of E and
  makes a 30 m noise. The interact prompt shows only within its radius. Pickups are placed at room markers in
  the scene. `FloorLevel` extends `GreyBoxLevel`.
- `test_grey_box` checks the layer rules on every `.tscn` under `scenes/levels/`.

## 2026-12-14: Vertical slice performance baseline (Agent 5)

- **Decision:** the slice ships with Agent 1's ray budget (interleaved slots, capped jitter, shared helper budget) and no other performance work; the numbers below are the reference for later changes.
- **Why:** on the dev PC (RTX 3070 Ti, 1080p, vsync off) the stress test runs 245 fps with 200,000 live points, and floor 1 during a forced surge runs 245 fps average, 1% low 226, worst frame 5.9 ms, physics 1.65 ms, 59 draw calls, 35,274 live points and 14 enemies (before the ray budget: 241 / 188 / 8.6 ms / 2.3 ms). That is far above the 60 fps target (`docs/09-tech.md`). Lidar query peaks are now about 2 ms (were 3-6 ms); they are the first thing to watch on slower PCs.
- **Alternatives:** batched ray queries in C# or a compute shader (Agent 1 proposal steps 2 and 3); not needed at these numbers.

## 2026-12-14: WARDEN-7 kit, hit feedback, audio, pause menu, Ines stub (Agent 3)

Full entries with numbers in `docs/agents/3-player.md`. All numbers are placeholders.
- **Heat:** a `ScannerHeat` node joins group `scanner_power` for `"scanner": "heat"` characters. Heat 0-100; a pulse adds 30 and the focus beam 12 a second; at 100 the scanner shuts down for 5 s. Overcharge adds no heat. *Alternative:* battery for everyone.
- **Battery case on a heat character:** vents 40 heat; with a cold scanner it stays on the floor. *Alternative:* an empty pickup (open question).
- **Overclock:** 3 free pulses within 6 s, recharging in 60 s (`Abilities.reset_recharge()` is the hook for "once per room").
- **Footsteps:** a `Footsteps` node that steps per `stride_m` walked and may make noise. WARDEN-7's are loud.
- **Dodge:** 12 m/s for 0.2 s, untouchable, 1 s cooldown; a 7 m noise for WARDEN-7.
- **Hit feedback:** a 0.06 s hit-stop and `Events.camera_shake_requested` scaled by damage. Shake strength comes from `user://settings.json`.
- **Music:** `MusicDirector` on the player runs three loops (90 bpm, 8 s each) in step; only their gains follow the threat. They cut out near a Stalker. The loops are wav, because there is no Ogg encoder.
- **Buses:** every player-side sound sets its bus (`SFX`, `Music`, `Enemies`).
- **Pause menu:** lives in the player scene and runs while paused. It holds per-bus linear volume and shake strength, saved to `user://settings.json` and applied at boot.
- **Ines Varga:** data plus one ability (Survey beacon), a nail gun, battery scanner, 70 hp.
- **Sound generation:** `tools/gen_sfx.py` writes only the sounds named, each with its own seed, so rerunning it doesn't rewrite old wavs.

## 2026-12-14: Late lidar and enemy decisions (Agents 1 and 2)

Agent 1 (`docs/agents/1-lidar.md`):
- **Doors:** a door is its own point type, deep amber flat dashes, with a colour in every palette.
- **Thin targets:** the three ray heights in a 2° bin each sample their own third of it, so a pulse covers 540 directions at the same ray count. *Alternative:* more rays.
- **Ray budget:** each slot casts every third frame, interleaved, and jitter is capped at 150 rays a frame. Helper emitters (Floodlight, beacon) run after the player's pulse and share 400 rays. This cut the peaks from about 6 ms to 2 ms, at the cost of up to 33 ms later points. *Alternatives:* C# batched queries, or a compute shader (not needed).

Agent 2 (`docs/agents/2-enemies.md`):
- **Growl cooldown:** 2.5 s for every enemy type. An alert inside it redirects the enemy silently. *Why:* footsteps alerted a Drifter about 3 times a second.
- **`PulseTag` labels:** use the palette's enemy colour, and hide while a sensor HUD is in the scene, because the HUD already names every contact.

## 2026-12-14: Blender comes from Steam

- **Decision:** the team installs Blender through Steam (app 365670), the owner's choice. On the dev PC it is at `F:\SteamLibrary\steamapps\common\Blender\blender.exe` (not on PATH).
- **Why:** Steam keeps every machine on the current release without manual updates; winget's download from blender.org was refused (403).
- **Alternatives:** winget or the Microsoft Store (not used).

## 2026-12-14: Stairs between floors, minimap, objective text (the user's direction)

- **Decision:** each floor ends at a staircase. Going down plays a short descent: the player walks down the stairs into the next floor while the camera follows, and the old floor's points fade out. The old floor is then freed, so it isn't rendered or simulated once you've left it. The HUD gets a minimap with an objective marker (no guide line on screen) and a small, readable line of objective text above it ("RESTORE POWER", "REACH THE STAIRS", later "KILL THE BOSS").
- **Why:** the user asked for it. Floors that load instantly felt like a cut; the stairs make the run read as one descent. The objective marker and text replace the found task "the HUD doesn't show the floor's objective".
- **Alternatives:** instant load (what existed), a fade to black, an on-screen guide line (the user rejected the line).
- **Open:** what the minimap shows in a game where you only see what you scan (see open questions).

## 2026-12-15: How the descent between floors works

- **Decision:** the next floor loads beside the old one, stacked one floor height (4 m) below so the two flights of stairs meet. The player is walked down by RunScene (input off, untouchable, the director asleep), with a step bob and a forward lean on the flights (the user asked for a walking-down animation). The old floor's points fade in the shader (points scanned before the descent started fade over 2 s once the player is off the old flight), then the old floor is freed. `floor_entered` fires when the walk and the fade are both done. PlayerSpawn on floors 2 and 3 moved from the start room to the landing at the foot of the arrival stairs (the contract), 1 m clear of the first step so the capsule doesn't ride up on it.
- **Why:** the 2026-12-14 decision (stairs, the camera follows, old points fade, old floor freed). A shader cutoff fades the old dots without touching the buffer (CLAUDE.md rule 3) and keeps the stairs painted for the descent. The grid is one opaque plane, so each floor cuts a hole over its own down flight (instance uniform), or the flight would be hidden under it.
- **Alternatives:** clear the cloud at once (a cut, not a fade); a fade to black; moving the new floor to the old floor's place (the stairs wouldn't meet); a skeletal walk animation (there is no rigged model yet; the player is a capsule).

## 2026-12-15: Enemies hear less, lose you, come as a pack, and die faster (the user's direction, Agent 2)

The user found the enemies swarming almost at once and too tanky. Every number below is a placeholder in `data/enemies.json`.
- **Fewer bullets, health by size:** Swarm 8 hp (1 hit of either gun), Stalker 30 (3 rifle hits), Drifter 40 (4), Listener 50 (5), Mimic 60 (6); before 12, 90, 60, 120 and 70. Ordered by body volume, as the user asked ("the bigger the enemy the more health"). *Alternatives:* raise gun damage instead (changes every weapon and the player's kit).
- **Walls muffle hearing:** a noise reaches `radius x hearing_radius_mult` in the open but only `x hearing_occluded_mult` (0.5; Listener 0.6) through a wall, checked with one ray from the noise to the enemy's chest. A pulse (20 m) now reaches a Drifter 10 m away through walls instead of 20. The Stalker's hearing multiplier went from 1.5 to 1.0 and the Listener's from 1.5 to 1.25. *Why:* hearing went straight through walls, so a pulse woke everything in a 20 to 30 m circle. *Alternatives:* smaller noise radii (Agent 1's and Agent 3's data, and the player can't see why); a path-length check on the navigation mesh (much more expensive).
- **Searching, then giving up:** an enemy that reaches a clue (a noise, or where it last saw you) and finds nothing searches spots within `search_radius_m` for `search_s` (Drifter 8 s in 4 m, Stalker 10 s in 6 m, Mimic 6 s, Swarm 4 s), then goes idle. New `Enemy.State.SEARCHING` (added last, so the older values keep their numbers). *Why:* the user asked to be able to hide after evading. *Alternatives:* a slow "suspicion" meter (more numbers to tune, same play).
- **The director sends less:** Drifters within 12 m of a noise are sent to it (was 30 m); a new Drifter group comes at most every 40 s (was 15 s), 2 to 4 strong (was 3 to 6, a change from the design doc's "groups of 3-6"), up to 6 alive (was 8). Noise heats the meter less (0.002 per metre of radius, was 0.003; one source counts once a second, was every 0.5 s) and heat cools faster (0.03/s, was 0.02), so holding the trigger no longer calls a surge in about ten seconds. The Stalker hunts every 12 s within 8 m (was 6 s within 4 m).
- **Packs (`PackTactics`):** a Drifter or Swarm with another enemy within `pack.pack_radius_m` rolls a role by weight: straight at you, swing round one side (`flank_offset_m`, fading out as it gets close) or run for where you are heading (`intercept_lead_max_s`). It also weaves, walks at its own pace (±`speed_variation`) and steps away from mates closer than `separation_m`. Alone it comes straight, as before. *Why:* the user saw a swarm line up single file and wanted them to cut him off. *Alternatives:* a central squad planner that hands out sides (needs a new node in every floor); Godot's navigation avoidance (smooths crowds but doesn't flank).
- **Swarm aim:** a Swarm heads for its pack goal around the player, off by 0.1 m per metre of distance (at most 3 m), instead of exactly at the player every second.

## 2026-12-15: Upgrade picks every 2 to 5 floors, story upgrades, auto scanner (the user's direction)

- **Decision:** every 2 to 5 cleared floors (rolled again after each pick) the run offers 3 cards: new
  upgrades and raises of held ones (at least one of each when both exist), or Skip. You hold at most 5
  picked upgrades, each up to level 3. At set story beats you get a free story upgrade that is kept
  between runs and doesn't count towards the 5. Finishing Pump halls floor 1 grants the first one, the
  auto scanner: a short, quiet scan ring around you every few seconds. The pick opens after the stairs,
  at the start of the next floor, and pauses the game; a story upgrade shows a banner and doesn't pause.
- **Why:** the user asked for it. It replaces "pick 1 of 3 after each floor" in `docs/06-progression.md`.
  "Power-ups" here means the scanner upgrades (the design's scanner mods), not the timed arcade pickups,
  which are unchanged. The auto scanner is a story upgrade rather than the first pick because the user
  named it as a gift from the first floor, and the design ties floor 1 to restoring power.
- **Details:** the auto scanner makes noise (6 m) but isn't a pulse: it doesn't zoom the camera, count as
  a pulse or wake Listeners. Echo repeats your pulse silently. Story upgrades are saved in the meta save
  (`story_upgrades`). Every number is in `data/mods.json`.
- **Alternatives:** a pick after every floor (the old design); the auto scanner as the first pick; story
  upgrades that last one run only (one flag, `story.kept_between_runs`).

## 2026-12-15: Act 1 boss, placeholder (Agent 9, the user's "placeholders everywhere" request)

Agent 9 (`docs/agents/9-boss.md`). Every number, name and line below is a placeholder for the team to replace.
- **Where:** its own floor, `pump_halls_boss` (THE SUMP), after Pump halls 3: arrival stairs, an antechamber, a corridor and the large room as the arena; no stairs down. *Why:* the act ends on a floor whose objective is the boss, so RunScene needed no change and the existing ACT CLEARED flow ends the run. *Alternative:* an arena at the end of floor 3 (would have meant editing floor 3 while the stairs agent works on it).
- **The boss:** THE FOREMAN, a big `Enemy` subclass. Asleep until the player is within 14 m (or hurts or scans it). A fixed pattern: slam (close ring), charge (a rush along a telegraphed line), spit (a fan of globs), charge, spit. A slam is swapped for a charge when the player is out of reach. Phase 2 at half health: faster, shorter wind-ups and recoveries, more globs.
- **Armour that a scan exposes:** hits do 35 % unless a pulse or the focus beam touched it in the last 3 s (the bar turns gold). *Why:* ties the fight to pillar 1, the lidar is both your eyes and your weapon, and every pulse also tells it where you are. *Alternative:* plain health sponge.
- **EMP:** does 150 damage to the boss instead of killing it outright.
- **Ignores the director's alerts** and is never staggered.
- **After the kill:** `kill_boss` completes at once, the floor completes 2.5 s later so the death burst reads, then ACT CLEARED.
- **Objective line:** the boss floor has no exit, so after the kill the line and marker go blank (new tracker rule).
- **Sound:** no new sounds. The boss reuses the Stalker voice pitched down and emits `sound_cue` for the audio agent.

## 2026-12-15: Placeholder bosses for Acts 2 to 4, stairs after every boss, act-cleared screen (agent/bosses-2-4)

Every name, number, attack and line below is a placeholder (the user's "placeholders everywhere" request).
- **One Boss script, a type per act:** `Boss` gets `boss_type` and reads its section of `data/enemies.json`
  (`boss_act1`..`boss_act4`). New attacks live beside the Foreman's (slam, charge, spit). *Why:* the
  four fights share waking, armour, phase 2, the health bar, the death and the sound hooks, so a copy
  per act would drift. *Alternative:* a subclass per boss (cleaner per fight, four times the upkeep).
- **Each boss plays with the lidar differently** (pillar 1): THE HOST (Act 2) is only exposed by the
  focus beam, so pulsing it does nothing but give you away; THE ARRAY (Act 3) is only exposed by a
  pulse and answers pulses between attacks with a nova, so each scan is a trade; THE DEEP (Act 4)
  burrows out of reach of shots, scans and EMPs, then erupts under you. Attacks: lash, blink, summon
  Drifters (Host); sweeping beam, bullet nova, summon a swarm (Array); burrow, erupt, acid pools, nova,
  summon a Stalker and a Drifter (Deep). Adds die with their boss. *Alternative:* the Foreman with
  bigger numbers in each act (no new reason to play differently).
- **Stairs after every boss:** every boss floor (pump_halls_boss too) now has a locked exit, a safe room
  and stairs down; the boss's death opens the exit and the player walks down into the next act, like
  any floor. The run's last floor (Cavern 3) still ends the run 2.5 s after the boss dies. *Why:* the
  brief asked for the descent to play between acts. *Alternative:* keep the instant swap.
- **Act-cleared screen:** a banner when a boss dies (ACT N CLEARED / <BOSS> IS DOWN / THE WAY DOWN IS
  OPEN) and a card on the stairs into the next act (NEXT: ACT N+1 <NAME>), added by RunScene so every
  run scene has it. Text and timings in `data/levels.json act_screen`. *Alternative:* a pause screen
  with stats between acts (stops the run's pace; the run summary already has stats).
- **Objective tracker:** with stairs on the boss floor, the line reads REACH THE STAIRS after the kill
  (it was blank).
- **The boss stub objectives are gone** (`boss_stub_act_2/3/4` in levels.json and hud.json); every
  act's last floor uses `kill_boss`.

## 2026-12-15: Acts 2 to 4 as placeholder floors in one run (agent/acts-2-4)

- **Decision:** a run now goes through all four acts, three floors each: Pump halls, Crew quarters,
  Survey labs, The cavern. Act 1 keeps its boss floor (pump_halls_boss), which now leads on to
  Crew quarters 1 at once (it has no stairs down). Acts 2 to 4 are grey-box floors made by `tools/gen_acts_2_4.py` from the
  existing room kit. Each act's last floor has a BossArena with a stub objective ("hold E to skip") in
  place of a boss. Every new floor carries `placeholder: true` in `data/levels.json`.
- **Difficulty step:** `data/levels.json acts.<n>` holds enemy health and speed multipliers, a director
  pressure multiplier and extra spawn cap; `ActRules` (scripts/levels/act_rules.gd) knows the current
  act and the enemy and director scripts read through it. Act 1 is neutral (1.0, 0), so nothing changed
  for the Pump halls.
- **Why:** the user asked for every part of the plan filled with placeholders so a full run can be
  playtested; they will fill in names, content and numbers later.
- **Other choices:** each act's first floor starts at arrival stairs, like Pump halls 02 and 03. The run
  summary title is RUN CLEARED (was ACT CLEARED) and a loss names the act.
- **Alternatives:** one scene per act with a hub stop between acts; scaling enemy counts in each floor
  file instead of multipliers; leaving Acts 2 to 4 out until real content exists.

## 2026-12-15: Sponge enemy, placeholder (drops and Sponge agent, the user's "placeholders everywhere" request)

- **Decision:** the Sponge soaks up pulse rays and the passive sweep: no dots, no tag, but it hears the pulse and walks to where it started. What shows it: light (the Floodlight, any `silent` emitter), the focus beam, and gunfire, which draws its whole body for half a second. 80 health (the biggest so far; 8 rifle hits), slow (1.3 m/s), hits hard (30). The director sends one at 90 s, then every 120 s, one alive at most. *Why:* the roster line says "absorbs pulses and stays hidden; only light or the focus beam shows it", and health follows body size (the 2026-12-15 decision). Gunfire stands in for "flares and fire" until flares exist. *Alternative:* a shell of pulse points that shows it faintly (breaks "stays hidden").
- **How absorbing works:** a new group `pulse_absorber`. `PulseEmitter` and `PassiveSweep` stop a ray on it without a dot, and the emitter calls `on_pulse_absorbed(pos, origin)`. A `silent` emitter (light) paints it as usual. *Why:* no change in the power-up code. *Alternative:* a flag per emitter type.
- **Sound:** a placeholder hook, the Drifter voice pitched down to 0.6 (`enemies.json sponge.voice`).

## 2026-12-15: Where pickups come from on a floor (drops and Sponge agent, placeholder rates)

- **Decision:** two sources, both in `data/drops.json`. (1) When the run enters a floor, each empty pickup spawn gets a pickup with chance 0.35 (ammo 4 : battery 3 : medkit 2); hand-placed pickups stay. (2) A kill can drop a pickup where the enemy died: Swarm 5 %, Drifter 25 %, Stalker 35 %, Listener 35 %, Mimic 40 %, Sponge 60 %, others 20 % (ammo 5 : battery 3 : medkit 2). The medkit is 3 times likelier when the player is below 35 % health, a kill always drops after 6 dry kills, and at most 6 drops lie on a floor. A dropped case is drawn once so it reads in the dark. *Why:* the floors already have more pickup spawns than placed pickups, and a run needs a steady trickle of ammo and battery without a loot shower (pillar 2: ammo and battery run short). *Alternatives:* drops only from kills (punishes stealth), or only fixed placements (no reward for fighting).
- **Fill on `floor_entered`, not at load.** *Why:* the next floor loads during the descent, and a level test that counts placed pickups stays exact.

## 2026-12-15: A pulse's late jitter rays belong to that pulse

- **Decision:** `PulseTag` traces a hit to the latest scan while the scan's emitter is still active, not only for range / wave speed seconds. *Why:* with a short ray budget the jitter queue outlasts the wave, and a late jitter hit drew a second full-body outline (the flaky `test_drifter`). *Alternative:* a longer fixed window (would merge two quick pulses).

## 2026-12-15: Leftover polish (agent/polish, the user's "fly through the plan" request)

- **Palette as a player setting.** The pause menu has a COLOURS row (default, red-green, blue-yellow), saved as `palette` in `user://settings.json`. It overrides `view.json "palette"` for the session and recolours everything already on screen: point clouds, the sweep wedge, the focus beam, the sensor HUD and the floor grid. `SensorPalette.follow(material, uniforms)` registers a material (weakly) for recolouring; `Events.palette_changed` tells anything that caches a colour. *Why:* a colour-blind player can't be asked to edit JSON. *Alternatives:* restart the scene to apply (simpler, but a pause-menu setting that needs a restart reads as broken); a per-node `palette_changed` listener everywhere (more code in more files).
- **Floor grid colours in data.** `sensor_grid.gdshader` kept its colours as shader defaults. They are now `view.json grid_line_color` and `grid_major_line_color` (same values for the default palette), with a darker blue and a darker teal for the two colour-blind palettes. The shared material `assets/materials/sensor_grid.tres` is coloured at startup and on each change. All placeholder.
- **Survey beacon marker.** The sensor HUD draws each live beacon (group `survey_beacon`) as a diamond with "BEACON 12 s"; off screen, an edge arrow with its distance like a contact. Colour `view.json beacon_color` (cyan; reddish purple in red-green, sky blue in blue-yellow). A diamond, so it reads apart from the square contact brackets without colour. *Alternative:* a 3D marker above the beacon (would draw over the point cloud).
- **"Once per room" is real; the timer is gone.** `RoomTracker` (under the player's `Abilities`) finds the `RoomModule` the player stands in (its box in its own space, one floor high) and emits `Events.room_entered(room, first_visit)`. The first visit on a floor to a room whose kind recharges calls `Abilities.reset_recharge()`: Overclock is ready again and Ines's beacons refill to her carry. Corridors, junctions and stairwells don't recharge (`data/levels.json rooms.recharge_on_entry`, placeholder), so walking a corridor can't refill it; rooms already visited don't either. `ability_recharge_s` is removed from `characters.json`. A scene with no rooms (the grey box, most tests) never recharges. *Why:* the design says once per room, and the task was to replace the stand-in timer. *Alternatives:* keep the timer as well (two rules to learn); count every room, corridors included (too generous); recharge on any room change (farmable by stepping back and forth).
- **Inputs.** `focus_beam`, `ability`, `interact` and `pause` all work already; the README line saying otherwise was out of date.
- **Point cloud on a floor change.** Already covered by the stairs work (`PointCloud.fade_out_before`); no `clear()` added.

## 2026-12-15: Sgt. Okafor and Subject 9, placeholder kits (characters agent, the user's "placeholders everywhere" request)

- **Okafor's motion tracker replaces the lidar.** It is his `scanner_power` node with `can_scan()` false, so
  the pulse and the focus beam never fire; the pulse key pings the tracker instead (25 m, every 1.5 s).
  Enemies moving at 0.6 m/s or more get `on_pulse_hit` (tag and sensor contact) through walls; nothing
  hears the ping. *Why:* the roster says "in place of lidar: silent, shows only things that move" and
  "blind to still enemies and to walls beyond passive sweep range"; the sweep still runs. *Alternatives:*
  a constant tracker sweep; keeping a weak lidar pulse.
- **Flare = light = silent scan.** The flare lands at the first wall along his aim (14 m at most) and every
  0.5 s a silent 12 m scan paints and tags around it, for 8 s; the shot is a 10 m noise. *Why:* the world is
  only seen through scans, and the Floodlight already made "light" a silent scan (it shows a Sponge too).
  *Alternative:* a real `OmniLight3D` (the black stand-ins would show nothing).
- **Shotgun pellets in `Gun`.** Optional `pellets`, `spread_deg`, `spread_jitter_deg` in `weapons.json`; one
  noise and one `shot_fired` per shot. *Why:* one gun script for every weapon.
- **Subject 9's echolocation.** Her `scanner_power` node costs no battery (free pulses); with
  `echo_on_gunshot` every shot also fires a pulse past the cooldown, at most one per 0.5 s. Her pulse is
  shorter, sparser and fades sooner (x0.8, x0.8, x0.6). *Why:* "every gunshot and shout is a free pulse";
  the shout is her pulse key. *Alternative:* a separate shout input.
- **Scream and stun.** One pulse at twice her range past the cooldown, a 45 m noise, and every enemy within
  10 m is stunned for 3 s through the new `Enemy.on_stun(seconds)` (stands still, wind-up cancelled; bosses
  and the dead ignore it). *Why:* "a huge pulse that stuns nearby enemies"; a big noise is the cost.
- **Flare gun and Scream are once per room,** like Overclock (the polish pass's `RoomTracker`): no timer. *Why:* "once per room" is the rule for abilities now; a timer would be a second rule.
- **Heartbeat.** At or below 35 % health her heart is a 6 m noise every 1.2 s, faster as health drops.
- **Unlocks as data rules, saved apart.** `characters.json <id>.unlock`: `start`, `bosses_defeated` (count),
  `item_found` (pickup id and floor). A `CharacterUnlockTracker` on the player records boss kills and
  unlock items only while a run is running; progress goes to `user://character_unlocks.json`, not
  `meta.json`, so the hub's save stays the hub agent's. The hub skips locked characters. *Why:* the docs
  give the rules; Subject 9's "story midpoint" has no story yet, so two act bosses stand in; Okafor's dog
  tags are a new `keepsake` pickup put on Pump halls 2's farthest empty pickup spawn until found.
  `_unlock_all_for_playtest: true` keeps all four open so the playtest can try them. *Alternatives:*
  keep unlocks in `meta.json`; show locked characters greyed out in the hub.

## 2026-12-15: Endings after Act 4 (agent/endings-heat, the user's "placeholders everywhere" request)

- **Decision:** clearing the run's last floor opens a choice at the core instead of ending the run: the two endings from `docs/07-story-world.md` (SEAL IT, SEND THE PULSE) and a third, shown locked until a run has been cleared with every other character. Picking one shows three placeholder lines, then the run ends as cleared with that ending, back to the run summary and the hub. Each ending adds salvaged data (50, the third 100) and is saved in `endings_seen`; the meta save also counts `wins` and the characters a run was cleared with. *Why:* the story doc names two endings and an unlock for the third; a choice is the simplest thing that plays both. *Alternatives:* the ending follows from what you did in the run (no choice); one fixed ending until the story is written.
- **Hooked on the last floor's `floor_completed`, not on a boss signal.** *Why:* agent/bosses-2-4 owns the Act 4 boss, and a `BossFloor` already emits `floor_completed` when its boss dies, so the ending needs no change to the fight. *Alternative:* listen for the final boss's `defeated` (ties the ending to one boss scene).
- **Placeholder unlock for the third ending:** a cleared run with each of the other characters. The doc says "once all four characters' arcs are done", which needs story beats that don't exist yet.

## 2026-12-15: Heat levels, fixed placeholder levels (agent/endings-heat)

- **Decision:** heat 0 to 5, picked in the hub with up / down before a run, in `data/heat.json`. Each level lists its full set of modifiers: enemy health (x1.15, then x1.3), director pressure (x1.2, x1.35), fewer drops (x0.7, x0.5), enemy speed (x1.1) and two more enemies alive at heat 5. The reward is more salvaged data: +10 % up to +75 %. The modifiers ride on the existing act difficulty step (`ActRules`) and `PickupDrops`, so no enemy or director code changed. *Why:* the progression doc says "optional modifiers for harder runs and better rewards" and leaves the list open; fixed levels are one key to pick and easy to test. *Alternatives:* Hades-style modifiers picked one by one (see `docs/open-questions.md`); heat as a multiplier on everything.
- **Heat is kept for the session, not saved.** The meta save only records `best_heat` on a cleared run. *Why:* a new session starting at no heat is the safe default for a playtest. *Alternative:* save the last heat in `settings.json`.

## 2026-12-15: The flaky Drifter test was a sound at exit

- **Decision:** `XenoTestScene._stop_audio` now disables the whole tree before it stops the sounds, and stops every player again in each drain round. *Why:* in 1,000 runs with random timing and seeds, `test_drifter`'s checks never failed; the failures were "2 ObjectDB instances were leaked at exit" (the Drifter's moan playback). A Drifter's voice could start a new moan during the three drain frames, after its player was stopped, and the quit leaked it. The same leak hit other scenes with sound (`test_hud_minimap`, `test_passive_sweep`). *Alternatives:* a longer drain (slower, still racy); freeing the scene before quitting.

## 2026-12-15: Gameplay gaps, placeholders (agent/gameplay-gaps, the user's "placeholders everywhere" request)
- **The safe room is the end-of-floor safe room the generator already builds,** made a rest stop: the
  first visit per floor lights it (a silent free pulse, long-lived dots), heals to 60 %, adds a magazine,
  tops the battery to 60 %, vents heat, and hosts the pick if one falls due on this floor. *Why:*
  `docs/02-core-loop.md` puts the pick in the safe room; reusing the existing room keeps floor and
  RunScene code (other agents) untouched. A pick still opens after the stairs if the player skips the
  room. *Alternatives:* a separate safe-room scene between floors (a new floor transition); a pause screen.
- **Ricochet:** wall hits send a reflected ray on (flattened to the floor plane), with the wave, for
  the rest of the range times `bounce_range_mult`; bounce dots are plain wall dots and echo nothing.
  *Why:* "pulse bounces once off walls, revealing around corners". *Alternative:* bounce off everything.
- **Heatmap:** wall dots within `heat_radius_m` of an enemy (positions at pulse start) are tinted
  orange, warmer when closer; no point is moved or added. *Why:* "nearby walls are tinted by enemy
  proximity". *Alternative:* a separate heat overlay layer.
- **Ghost trail:** a tag starts a trail of dim ghost dots at the enemy's feet for `follow_s`.
- **Story grants after floor 1:** Pump halls boss gives ghost trail, Crew quarters 3 heatmap, Survey
  labs 3 ricochet, each with a "PLACEHOLDER BEAT." line. *Why:* `docs/07-story-world.md` has no beats
  that name upgrades; one per act end or late floor spreads them out. *Alternative:* no more grants.
- **Battery:** regen stays on by default (playtest), now behind `battery_regen_enabled` with a cap;
  battery pickups were already in. *Why:* the 2026-12-14 regen decision stands until the playtest.
- **Hit direction and last-seen ghosts** were already built (damage arrows, `LastSeenGhosts`); only the
  task lines were open.

## 2026-12-15: The real hub, salvaged data sources and story logs (agent/hub)

- **Decision:** the hub has three tabs. BASE starts a run and builds the three rooms of docs/06-progression.md with salvaged data (comms decodes story logs and shows hints, med bay adds health, workshop unlocks Echo and Long memory for the run's upgrade picks (`HubRules.locked_mods`, which the upgrade picks skip)). PERKS is an 8-node tree per character in two branches of four, bought in order. LOGS lists the story logs found so far, encrypted until comms is built. Rooms and perks become run modifiers (`max_health_add`, `move_speed_mult`, `dodge_cooldown_mult`, `ammo_reserve_add`, `salvage_mult`) that `RunScene` applies to the player once per run. The rules are plain functions on the meta dictionary (`HubRules`); names, costs, effects and every line of story text are placeholders in `data/hub.json` and `data/story.json`.
- **Decision:** salvaged data now comes from kills by enemy type, each floor objective, each floor finished and an act bonus (`data/run.json salvage`, placeholders). Dying keeps `death_keep_fraction` of it (1.0 for now: all of it, as before). Story logs found in a run are kept even on death (they are knowledge, not build). Logs are found at first boot, after N runs (so the hub changes after deaths, as in Hades), by objective, by floor and by act.
- **Decision:** headless test scenes now use their own meta file per scene (`XenoTestScene`), so running the suite never writes to the player's real `user://meta.json` (before, `test_run_floor` banked its data into the real save).
- **Why:** the user asked to fly through the plan with placeholders everywhere for an Act 1 playtest. Perks and rooms change only numbers the player already has, so nothing in another agent's system had to change.
- **Alternatives:** a walkable 3D hub (more work, no gameplay yet); perks that change pulse rules (needs Agent 3's `pulse_rules()`; left for when the numbers are designed); a separate data cache pickup as the only data source (needs level and pickup work).

## 2026-12-15: Raised floors, cave rooms and camera smoothing (agent/levels-camera, the user's "placeholders everywhere" request)
- **The pulse follows the ground.** Before the pulse starts, a short down ray finds the floor under the player, and
  every ray height is measured from it. When a ray hits a tilted surface (normal y between `ground_normal_min_y`
  and nearly flat), it leaves a dot, lifts to the same height above that point and carries on, up to
  `ground_max_climbs` times. Flat tops (a crate, a ledge top seen edge-on) count as plain hits, and enemies,
  pickups and absorbers never climb. All numbers in `data/pulse.json` are placeholders; `ground_follow: false`
  restores the old flat pulse. *Why:* the kit's ramp was unused because flat rays stopped on its slope.
  *Alternatives:* rays that follow a height map of the floor (needs a baked map per floor); a second ring of
  rays aimed downwards (doubles ray cost). *Limits:* rays don't come back down off a ledge, a high ray doesn't
  climb a low ramp, and the passive sweep and focus beam stay flat.
- **Cave rooms reuse the station layouts.** `cave_small`, `cave_medium`, `cave_large`, `cave_corridor` and
  `cave_junction` copy the size, sockets and spawns of a station room and line the walls with seeded rock
  shapes (`kit_rock_wall` for sealed sockets, boulders, mounds and corner rocks), keeping doorways and spawns
  clear. `cave_large` swaps the water tank for a 0.5 m ledge with the kit ramp up. `RoomModule.seal_wall_scene`
  picks the sealing wall. *Why:* the cavern floors keep working with the floor generator and its tests while
  looking organic. *Alternatives:* fully procedural cave rooms (new layouts, new sockets, new tests per floor);
  a different grid colour only. Doorways stay the station `kit_wall_doorway`.
- **Camera smoothing above 60 Hz: keep physics interpolation.** It was already on (`project.godot` and
  `data/view.json`); a new test runs physics at 30 Hz under a 60 fps render and shows the camera moves every
  rendered frame in even steps, and that turning interpolation off leaves half the frames still. *Why:* it
  already does the job, so no camera code changed. *Alternative:* follow the target in `_process` (would
  duplicate interpolation and jitter against the interpolated player).
- **Rays drop back down; sweep and beam follow the ground (2026-12-15, agent/levels-camera, follow-up).** A ray
  over raised ground (group `raised_ground`: the kit ramp and the cave ledge) looks down every
  `ground_drop_step_m` and drops to ground at least `ground_drop_min_m` lower. Only raised ground looks down, so
  a pulse on a flat floor casts no extra rays. The rules live in `GroundRay`, shared by the pulse, the passive
  sweep and the focus beam. *Why:* from a ledge the low rays missed low things on the floor below; the sweep and
  beam stopped on ramps. *Alternatives:* look down from every ray everywhere (about a third more rays on every
  floor); slant the low rays downwards (misses the walls on the ledge itself).
- **Floor grid on raised ground.** The cave ledge has its own grid plane on its top, and the kit ramp carries one
  on its slope. *Why:* the floor's single grid plane stays at y 0, so the ledge read as a hole in the floor.
- **Cave doorways.** `kit_rock_doorway`: the station doorway's walls (run up to the opening) and lintel with rocks
  in place of the jambs, on the room side only, kept 1.1 m from the doorway's middle so the 2 m opening stays
  clear. Every cave socket uses it. *Why:* the station door frames were the last steel in the caves.
  *Alternative:* irregular openings (would need new socket and clearance rules on every floor).

## 2026-12-15: The grey-box navigation flake, and prop models as text meshes (agent/props-flakes)

- **Decision:** `test_grey_box` turns off async iterations for its own navigation region and map (`region_set_use_async_iterations`, `map_set_use_async_iterations`) and hands the region its baked mesh again, so the map has the bake one physics frame later however busy the machine is. *Why:* Godot 4.8 syncs regions and maps on worker threads; under load (12 runs at once on 4 cores) the sync came after the test's 10 settle frames and the path check saw an empty map (12 of 48 runs). After: 156 of 156. The check itself is unchanged, plus one check that the map has synced. *Alternatives:* wait up to N frames for a path (still a race against wall time under load); turn async off project-wide (would move map syncs onto the main thread in the game).
- **Decision:** the Blender prop models live in git as text `ArrayMesh` resources (`assets/models/props/prop_<piece>.tres`), made from the checked `.glb` by `tools/glb_to_mesh.gd`; the `.glb` and `.blend` are build output (rebuild with `tools/blender/build_pump_hall_props.py --all`). `tools/gen_kit.py` draws a piece with its model (one black `Model` mesh on render layer 2) when the file exists, and keeps the parts as colliders. *Why:* Git LFS pushes fail from the cloud sessions, the hard rule asks for text resources, and the model needs no import settings. *Alternatives:* commit the `.glb` through LFS with `unseen_import.gd` (the pipeline doc's original step 6; still works on a PC with LFS).
- **Decision:** Blender in the cloud is the official `bpy` module from PyPI (5.3.1, Python 3.13), since blender.org is not reachable from there. Same scripts as a Blender install.
- **Decision:** the water tank now stands on four legs, so the 0.3 m rays pass under it and paint the legs, a drain pipe and the ladder; the generator's block is stepped and has a radiator fan, alternator and fuel tank. Same footprints, same interact spot. *Why:* the lidar only draws colliders, so "modelling over the block-out" has to change what the pulse paints, not only the hidden mesh. *Alternative:* keep the old colliders and change only the (unseen) mesh.

## 2026-12-15: The final look of the 2D UI (agent/ui-art)

- **Decision:** our own CC0 font, Xeno Sensor (regular and bold), drawn as strokes on a 4x6 grid by `tools/gen_font.py`; lowercase is small caps. *Why:* the sensor-style fonts we could reach (Victor Mono, Share Tech Mono, Monoid's TTFs) are OFL, and the repo allows only MIT, CC0 or CC-BY. *Alternatives:* an OFL font (needs a licence rule change); Godot's default font (looks unfinished).
- **Decision:** one shared theme, built at runtime by `UiTheme` from `data/ui.json` into the project theme (`project.godot gui/theme/custom = assets/ui/xeno_theme.tres`, which holds only the font so the editor shows it). Screens pick theme type variations (HudLabel, HeaderLabel, CardButton, BannerPanel...) and read colours with `UiTheme.color()`. `SensorPalette.set_active()` rebuilds it, so the colour-blind palettes recolour every screen; `test_ui_theme` checks contrast (WCAG 4.5 for text, 3.0 for accents) in all three palettes. *Why:* no magic numbers, one place to tune, and palettes for free. *Alternatives:* a hand-made `.tres` theme (numbers outside `data/`, no palette swap); colours per screen (what we had).
- **Decision:** a title screen (`scenes/ui/title_screen.tscn`, `data/title.json`) is now the main scene: animated logo scan, START (hub), SETTINGS, QUIT. The hub's Esc goes back to the title (`GameState.return_to_title()`) instead of quitting. Settings moved into a reusable `SettingsPanel` shared by the pause menu and the title; layout in `data/menus.json`. *Why:* a playtest that looks like the finished game starts on a title. *Alternative:* keep the hub as the main scene.
- **Decision:** the end screens share `EndScreenKit` (backdrop, bracketed panel, fade-in; `data/screens.json`). The run summary styles each line of `summary_text()` by its position, so the line-to-style list in `run_summary.gd` must change if that text's order changes. The ending screen shows an "n / total" counter on its lines.
- **Decision (to confirm):** battery characters get a BATTERY bar in the HUD where WARDEN-7 has HEAT (new `PlayerHud.battery_text()`); before, battery showed only in the debug HUD.
- **Decision (to confirm):** the boss bar's red follows the palette, so the per-boss `name_color`, `fill_color`, `back_color` and `font_size` in `enemies.json` are no longer read. *Alternative:* a palette-safe tint per boss.
- **Decision:** set dressing is generated per floor by `tools/gen_dressing.py`, called from each floor's
  generator, not baked into the shared room modules. *Why:* the rooms are shared by all four acts, so
  lockers or stalagmites in a room would show in every act; per floor, each act gets its own props, and
  the props sit under the floor's navigation region so the bake routes round them. *Alternatives:* one
  room module per act (four times the room files), or props in the room modules picked by act at load
  (a runtime system for what is static).
- **Decision:** a prop keeps a 1.8 m lane to everything it doesn't touch, may touch its own wall and what
  stands beside it along that wall (never in front of it), and a rock piece may grow out of one rock.
  *Why:* the navigation bake with a 0.5 m agent closed lanes under about 1.8 m (1.3 and 1.4 m left rooms
  unreachable), and a piece in front of another hid it from every pulse ray. `test_level_dressing`
  checks both on every floor. *Alternative:* narrower lanes with hand-checked rooms (fragile on every
  regenerate).
- **Decision:** downloaded CC0 models replace a kit piece's placeholder model through
  `tools/model_swaps.json` and `tools/glb_to_mesh.gd --swaps`, fitted to the piece's collider footprint;
  the colliders never change. *Why:* the pulse paints the colliders, which are tuned for the ray
  heights, so new art can't change how a room reads or plays. *Alternative:* swap the whole kit piece
  for the pack's model with its own collision (would retune every piece).

## 2026-12-15: The final look (agent/visuals, the user's "looks as close as it can to the finished game" request)

- **Real light shows the real room, through copies.** A flare, the Floodlight, the safe room and each
  gunshot light an `OmniLight3D` and draw lit copies of the black stand-ins (render layer 2) on layer 1,
  with a shader that cuts them off at the light's reach (dithered edge). *Why:* `docs/09-tech.md` step 6
  ("light mask"); the stand-ins stay on layer 2 so nothing black ever covers the grid, and the lit
  surface ends where the light ends, so the dark default holds. *Alternatives:* switch the camera's
  cull mask to show layer 2 inside lights (would show black everywhere else); a screen-space mask
  pass (more GPU, harder to keep the edge crisp).
- **Lights found by emitter node name** (`fx.json lit.emitter_kinds`), not by a flag on
  `PulseEmitter`. *Why:* no other agent's code had to change. *Alternative:* a `light_source` export on
  `PulseEmitter` (cleaner, but touches every light's owner).
- **Procedural surfaces until real textures land:** diamond-plate floors, painted panels with rust
  streaks on walls, wet flesh on enemies, all in `shaders/lit_reveal.gdshader`. *Why:* no texture art
  yet and the Kenney kit download needs a person; numbers are placeholders in `fx.json lit`.
- **Post-processing is one canvas shader under the HUD** (layer 0): grade, vignette, grain, rolling
  scanlines, chromatic split on hits, band glitch on hits and EMP, red edge at low health. *Why:* one
  pass is cheap and keeps HUD text crisp. *Alternative:* `CompositorEffect` (more setup, same look).
- **Glow and volumetric fog on the environment** at runtime, again on each floor. *Why:* the dots
  bloom softly and lights get a haze; the background stays black. Fog density is low so far dots stay
  readable.
- **Death imprint:** a dead enemy leaves its `PulseTag` shell as ghost points for 9 s. *Why:*
  "every run tells part of the story" and it shows where the kill was. *Alternative:* none, just the burst.
- **Hooked up from `PointCloud`, not the camera.** *Why:* the camera is being reworked by agent/camera;
  every lidar scene has a point cloud.

## 2026-12-15: Outfits, weapon skins and character buffs in the hub shop (agent/cosmetics-buffs, the user's request)
- **The run's money buys looks and small buffs.** The user asked that the money from each run buy player outfits, weapon skins and permanent smaller percentage buffs unique to each character. Salvaged data (the hub's one currency) pays for all three, in three new hub tabs, OUTFITS, SKINS and BUFFS, next to BASE, PERKS and LOGS. Rules in `ShopRules`, data in `data/shop.json`, saved in `user://meta.json`. Four outfits per character, four skins per starting weapon, three buffs per character, each buff five levels at +2 to +5 % a level with a cost that grows 1.6x a level. Every name, price, colour and percentage is a placeholder. *Why:* one currency keeps the hub simple and makes every run pay toward something. *Alternatives:* a second currency for cosmetics (more to balance and explain); buffs as more perk tree nodes (perks are one-off buys; the user asked for small percentage steps).
- **Outfits and skins are colour and material variants.** Primary and accent colour, metallic, roughness and emission, put on copies of the existing meshes' materials (groups `cosmetic_outfit` and `cosmetic_weapon`, see `contracts.md`), so the character and weapon models coming from agent/weapon-models wear them without new code. *Why:* no models yet; data-only looks. *Alternatives:* separate meshes per outfit (needs the models first); decals (need UVs).
- **Dark outfits stay visible.** The run draws the player flat on black, so a flat colour darker than `readability.min_value` is raised to it. *Why:* Blackout and Void would hide the player. *Alternative:* a rim light or outline around the player (visuals agent's area).
- **Buffs are multipliers on the stats each character already has**, applied once when a run starts after the rooms and perks: Warden-7 cooling, overclock window and health; Ines speed, reload and salvage; Okafor shotgun damage, tracker range and shell reserve; Subject 9 echo interval, dodge recharge and fire rate. *Why:* every stat already exists, so no other system changed. *Alternatives:* buffs that add new rules (needs design).
- **Character select shows the look.** A turning stand-in (capsule, visor, gun) in the equipped outfit and skin beside the hub menu, and a line naming the outfit, skin and bought buffs. *Why:* the user wants the playtest to look close to finished. *Alternative:* the real player scene in a viewport (too heavy: it brings the HUD, audio and pause menu).

## 2026-12-15: An adaptive top-down camera (agent/camera, Brian: "look and move like" the Fab "Defender" template)

- **Decision:** `TopDownCamera` gets an `adaptive` mode, now the default, and keeps the first camera as `fixed`
  (`data/view.json camera_mode`, overridden by `user://settings.json "camera_mode"`). Adaptive adds a critically
  damped follow (`camera_smooth_time_s`), a lead towards where you walk (`camera_move_lead_*`) on top of the aim
  lean, a nudge towards tagged threats (`camera_threat_frame_*`), a zoom that pulls out for tagged threats, a boss
  and open space and pushes in in corridors (`camera_threat_zoom_*`, `camera_boss_*`, `camera_space_*`, 8 level
  rays from the player 5 times a second), a cap on the whole lean (`camera_lean_max_m`), a recoil kick and tiny
  shake on every shot (`camera_fire_*`) and a shake on a kill nearby (`camera_kill_*`), at a 60 degree pitch.
  Every number is a placeholder. *Why:* the Fab listing says only "adaptive camera" that "can track and follow
  the player", with no settings, so this follows how twin-stick action templates of that kind usually frame the
  player. *Alternatives:* tune the old camera only (no framing or room zoom); a spring arm with collision (no use
  top-down); framing every enemy (would show enemies you have not scanned).
- **Decision:** only tagged enemies (their `PulseTag.is_tagged()`, `camera_threat_tagged_only`) move or zoom the
  camera. *Why:* pillar 1; the camera must not give away an unseen enemy. Bosses count untagged and the room
  zoom reads real walls: both are in `open-questions.md`.
- **Decision:** the hit-direction ring (`PlayerHud.DamageArrows`) is drawn around the player's spot on screen,
  not the screen centre. *Why:* the adaptive camera leans up to 8 m away from the player. One small change in
  `player_hud.gd`; the arrows' directions are unchanged.

## 2026-12-15: Enemy and boss models (agent/enemy-models, the user's "looks as close as it can to the finished game" request)

- **Our own Blender models, not downloaded packs.** Every enemy and boss is built by
  `tools/blender/build_enemy_models.py` (Blender 5.3.1 run as the `bpy` Python module) from simple
  shapes, after `docs/05-enemies-director.md` and `docs/07-story-world.md`. *Why:* the CC0 sites
  (quaternius.com, kenney.nl, polyhaven.com, opengameart.org, ambientcg.com) and blender.org were
  refused (403) from the cloud computer. *Alternative:* wait for downloads on the dev PC; the models
  can be swapped later without code changes.
- **Rigid parts, not skinned meshes.** One mesh per body part, animated by node transforms. *Why:*
  a pose is then just the parts' transforms, so the scan can sample the posed body cheaply in
  GDScript with no CPU skinning. *Alternative:* an armature with skinning, sampled from a baked mesh.
- **Text scenes, not .glb.** The importer (`tools/godot/import_enemy_models.gd`) turns the .glb into
  `assets/models/enemies/*.tscn` with meshes and animations built in. *Why:* `*.glb` is in Git LFS and
  pushes to the LFS server were refused for the audio agent; the scenes total about 1.6 MB.
  *Alternative:* .glb in LFS once LFS pushes work.
- **The scan draws the model, the camera never does.** The models stay on render layer 2; the
  pulse, sweep, strike and Sponge shells sample the model's surface as posed (`ModelShell`). *Why:*
  pillar 1, you only see what you scan; this makes each enemy's shape and motion readable in the
  points. *Alternative:* draw the models lit for a moment on a hit.
- **The model is centred over the hitbox.** The importer shifts each model so its rest footprint sits
  on the collision capsule. *Why:* where the points show is where shots land.
- **Deaths as a falling corpse.** The enemy is still freed at once; a copy of its model plays
  "death" and paints red snapshots of the fall (`EnemyCorpse`, `data/enemy_models.json corpse`).
  *Why:* keeps kill timing, events and tests as they were. *Alternative:* keep the enemy alive
  until its death animation ends.

## Loadout screen and paused runs (agent/act-loadout, 2026-12-15)

- **The loadout screen opens before the stairs, not after.** It pauses on the boss floor once its exit is
  reached; CONTINUE then plays the descent and the ACT N CLEARED card as before. *Why:* a save then picks up
  cleanly at the next act's first PlayerSpawn, and the existing descent and card are kept. *Alternatives:*
  open it at the foot of the stairs (the save would have to resume mid-floor); replace the act card (loses
  agent/bosses-2-4's work).
- **What a paused run keeps:** the character, heat level, health, weapon and ammo, battery or scanner heat,
  decoys, every picked and story upgrade with levels, the pick counters and the RNG state, and the run's
  stats (data held, kills, time). Not kept: pickups on the floor, Ines's beacons (they refill per room), a
  story banner that was showing. *Why:* everything the loadout screen shows, so what you see is what comes
  back. *Alternative:* a full scene save (much bigger, breaks as scenes change).
- **One saved run, used up on resume.** Resuming deletes the file, so quitting again needs a new save
  between acts. *Why:* no save-scumming a bad act. *Alternative:* keep the save until the run ends.
- **A new run over a saved one asks first, then drops it (its data is lost).** *Why:* simplest; listed in
  docs/open-questions.md. *Alternative:* bank the saved run's data as if it had ended.
- **Permanent upgrades on the screen are the story upgrades (kept between runs), the hub's built rooms and
  the character's owned perks.** *Why:* those are the upgrades that outlast a run today.
## 2026-12-15: The upgrade cards (agent/upgrade-cards, the user's "3 cards with full animations" request)

- **The pick is three drawn cards, not a scene.** `UpgradeCard` is a `Button` that draws its own face
  (grid, dotted point-line border, rarity brackets and glow, a drawn icon per category) and the screen
  tweens its state: deal from below face down, flip one by one, lift on hover or focus, punch and fly to
  the HUD list. *Why:* no textures or fonts to import (LFS pushes fail from the cloud), it matches the
  lidar HUD, and a Button keeps mouse, keyboard and controller working for free. *Alternatives:* a
  `.tscn` card with `AnimationPlayer` (nicer to edit in the editor, but every look number would live
  outside `data/`); a 3D card in the world (doesn't read on a top-down camera).
- **Input waits for the deal.** Presses before every card is face up do nothing, so a held fire button
  or a mashed key can't pick blind (Hades and Balatro both do this). `choose()` from code doesn't wait.
- **The game resumes the moment you pick**; the cards finish leaving over it. *Why:* the old screen
  unpaused at once and the run tests rely on it; it also keeps the pace. Logged as an open question.
- **Rarity is per upgrade** (common, rare, prototype), weighting how often it is offered, with the
  weighted draw (Efraimidis-Spirakis keys) so a seeded run repeats. *Why:* simplest that gives the
  Vampire Survivors / Balatro feel without changing the level system. *Alternative:* Hades-style rarity
  rolled per offer that scales the effect (open question).
- **Stat boosts multiply as ratios.** Gun damage, reload and fire interval go through
  `Gun.set_upgrade_mults()` (kept when the weapon changes); move speed and max health change by the
  ratio to what was applied last, so hub and character modifiers (and the cosmetics buffs being built
  beside this) stack instead of being reset. A max health raise heals what it adds.
- **Scanner range +10% is a new upgrade (focused lens, pulse and sweep), not a change to longer range**
  (+15% pulse only), so existing tests and tuning stay. *Alternative:* retune longer range to +10%.
- **No reroll**; the docs only have Skip (open question).
- **Card sounds reuse existing effects** (`cards.sounds`: echo, beacon ping, decoy ping, battery
  pickup) until the audio work lands, since new `.wav` files need LFS.

## 2026-12-15: Character and weapon models (agent/weapon-models)
- **Weapons are held by the character, seen from above.** No first-person view models: Xeno is top-down. The weapon hangs on a mount at the gun line (the player's `Gun` node, raised per character by `mount_raise_m`), its muzzle over that line, and the arms reach its grips with two-bone IK each frame, so they follow the kick and the reload. *Why:* the muzzle must be where the shot visibly starts, and the weapon must read as a silhouette at about 65 px of character height. *Alternatives:* weapons parented to a hand bone (the muzzle drifts off the gun line as the hand animates).
- **Rigid parts, animated in code.** Models are rigid parts in a joint hierarchy, not skinned meshes; idle, walk, fire, reload, equip, pulse and death are short procedural poses in `CharacterRig`, tuned in `data/models.json`. *Why:* readable at the camera's distance, no animation files to author or import, and the gameplay never waits on an animation. *Alternatives:* skinned characters with Blender actions and an AnimationTree (better close-ups, a lot more pipeline).
- **Models are built from a script and kept as text scenes.** `tools/build_models.sh` runs the Blender `bpy` script and converts its GLB output to `.tscn` with embedded meshes, so nothing goes through Git LFS. *Why:* LFS pushes from the cloud were blocked, and text scenes diff and merge. *Alternatives:* committing `.glb` through LFS; CC0 packs (blocked downloads from the cloud, and none match the four characters).
- **The model is lit by its own lamp.** The world has no ambient light, so `PlayerAvatar` adds an `OmniLight3D` that lights render layer 1 only (docs/08-art-audio.md: the characters always show as lit models); the point cloud is unshaded and stays as it was.
- **Okafor's body is a prop.** It lies beside the dog tags, dark to the camera and solid to the lidar like every prop, so a scan draws it as a figure on the floor.
- **Outfits and skins tint named paint materials only.** `CharacterRig.wear_look()` recolours the materials each model lists as its paint (`data/models.json`), not every surface. *Why:* `ShopRules.dress()` tints all of a mesh's surfaces, which would paint faces, lights and steel one colour on a multi-material model. *Alternative:* split every model into a paint mesh and a fixed mesh. The hub close-up stays `HubLookPreview` (agent/cosmetics-buffs) with the model added, instead of a second preview.

## 2026-12-15: Adaptive camera retuned to the Defender screenshots (agent/camera-fab)
- **The adaptive camera comes in close with a wide lens: 12 m away, 59 degrees vertical FOV (90 horizontal), 60 degrees down, about 24 x 14 m of ground in view.** *Why:* measured from the Fab "Defender" gallery (about 61 degrees down, a 90 degree lens, about 10 m away, 21 x 12 m in view; docs/agents/camera-fab.md), which Brian asked the camera to look like. *Alternatives:* keep 34 m with a narrow lens (what Brian said wasn't right yet); a middle distance of 16 to 18 m (more of each pulse on screen). Fixed mode keeps the first camera (34 m, 45 degrees).
- **With the mouse, the adaptive camera leans by 0.6 of the cursor's ground offset from the screen centre, capped so the player stays within 60% of the half-screen.** *Why:* in Defender the camera aims between the player and the cursor, so the player and the cursor sit either side of the middle. Measuring from the screen centre's ground point (not from the player) keeps it free of feedback as the camera moves. *Alternatives:* a fixed metre lean from the cursor's screen offset (the old way; too small up close and the same at every zoom); a full midpoint (frac 1, puts the player at the far edge when you aim at an edge).
- **Leads, threat nudge, firing kick and shake scaled to the closer view, and sensor rings every 5 m (was 10).** *Why:* the old numbers were sized for a view more than twice as wide; at 10 m only one ring showed. *Alternative:* per-mode ring steps.

## 2026-12-15: Defender research, no camera number change (agent/fab-research)
- **The Defender research leaves `data/view.json` as it is.** *Why:* its documentation, forum thread, roadmap and videos give no camera numbers beyond what the gallery screenshots already gave, and agent/camera-fab matched those. *Alternatives:* move to the 16 to 18 m middle ground now (left to a playtest). Notes in docs/references/defender-fab.md.

## 2026-12-15: Camera zones and a slow-motion death cam (agent/fab-research)
- **Camera zones take over the adaptive camera's zoom, aim lean, pitch and a corridor lead while the player is in them, blending in over 0.6 s and out over 0.8 s (smoothstep).** A zone is a hand-placed `CameraZone` box (wins), a room holding a live boss, or a room kind (safe, corridor, cave corridor). *Why:* Brian said yes to Defender's camera volumes; reading rooms that already exist means every floor gets them with no level edits, and a hand-placed box covers the rest. The zone's zoom replaces the automatic zoom (space, threats, boss) instead of stacking on it, so a zone looks the same every time. *Alternatives:* Area3D volumes in every level (more authoring, physics overlaps to keep in step with RoomTracker); multiplying the automatic zoom (zones would look different each visit). Fixed mode ignores zones.
- **On death the game runs at 0.25 speed for 1.2 s of real time while the camera pushes in to 0.75 and slides half way to whatever last hurt the player; any input skips.** *Why:* Brian said yes to Defender's slow-motion deaths; it shows what killed you up close, in the player's light. It only ever slows the game further, so the killing blow's hit-stop still plays. The death screen's dim waits for it (`Events.death_cam_ended`), and the run summary's delay now counts real time so slow motion doesn't stretch it. *Alternatives:* a cut to a fixed close-up (loses the sense of place); slowing without the push-in.

## 2026-12-15: Cel-shaded lit layer and the player's close light (agent/toon-light)
- **Lit copies are drawn with a three-band toon `light()` (rim, wet-flesh highlight, mid-tone hatching, grunge speckles) in `shaders/lit_reveal_toon.gdshader`; the old smooth shader stays as `lit_reveal.gdshader` and both share `lit_reveal_common.gdshaderinc`.** *Why:* Brian asked for a cel-shaded art style that keeps the lidar look; the lit copies are the only place real light touches models, so the cel look stays inside lights and the point cloud is untouched. `toon.enabled` false brings back the old look. *Alternatives:* a full-screen cel post pass (would band and outline the points and the grid too); toon only on characters.
- **Character rigs use the engine's built-in toon diffuse/specular with a rim and an inverted-hull outline, changed in place on their own `StandardMaterial3D`s.** *Why:* outfits, weapon skins and the shop tests read and swap those materials; replacing them with a custom shader would break that. *Alternative:* one custom toon ShaderMaterial for every rig.
- **Ink outlines are inverted hulls (next pass) on characters, enemies, bosses and props; walls and floors get none.** *Why:* a screen-space edge pass would also outline the points; wall outlines made rooms busy. *Alternatives:* screen-space depth/normal edges; outlines on everything. Hulls can gap at hard corners (smooth normals needed, see 11-asset-pipeline.md).
- **Enemy lit copies keep 35% of the model's own paint (`toon.enemy_model_color_mix`).** *Why:* all-flesh copies hid the model work; full paint lost the wet-flesh horror. *Alternatives:* 0 (old look) or 1.
- **The avatar lamp now lights only a new render layer 3 (`avatar`), the player's own model.** *Why:* it used to light layer 1, so it washed out every lit copy near the player and broke the cel bands. *Alternative:* a dimmer lamp on layer 1.
- **The player's close light is a lit moment of kind `player` (`lit.player`: 2.4 m, warm, flickering with rare dips) that follows the player, plus a small floor pool, and goes out on death. It makes no noise and enemies don't react to it.** *Why:* Brian asked for a very small light so a monster up close is seen as it is; floors are the sensor grid (no stand-ins), so a floor pool is needed for the light to read. The noise part is left open (open-questions.md). *Alternatives:* a plain OmniLight on layer 1 (lights the grid and every stand-in copy at once); a cone torch.
- **Before/after screenshots are not committed.** *Why:* PNGs go through Git LFS, which the cloud agents can't push to yet. They are taken with `tools/godot/camera_shot.gd` (commands in docs/agents/toon-light.md).

## 2026-12-15: Grungy horror + code rain menu style (agent/menu-art)
- **All menu art is procedural: shaders for the rusted frames, slime drips, hazard stripes, code rain, the derelict room and the capsule glass, tuned in `data/ui.json grunge`.** *Why:* the reference is a painted image; textures would need LFS (cloud agents can't push to lfs.github.com) and an art source; shaders recolour with the colour-blind palettes and scale to any panel size. *Alternatives:* painted 9-slice textures (closer to the reference, needs art and LFS); CC0 texture packs (none match the look).
- **The rusted frame is the panel's internal `Brackets` child (`UiGrungeFrame` extends `UiBrackets`).** *Why:* every screen already builds panels through `UiTheme.panel()`, so every menu got the frame with no per-screen code, and the existing tests still find the brackets. *Alternative:* a frame StyleBox (can't draw drips past the panel's edge).
- **The hub follows the reference layout: one centred column (logo, stats, character, tabs, hazard action rows, detail, locked-upgrades plate, hints) and the capsule on the right.** *Why:* Brian gave the image as the target. The tabs and rows are the same as before, so controls are unchanged.
- **The capsule preview keeps the cel shading but drops the ink outline pass on its own copies of the model's materials.** *Why:* in the see-through viewport the outline pass blanked the whole model (the room showed where it stood). In game the outline stays. *Alternative:* an opaque viewport behind the capsule (loses the room showing through the glass).
- **The menu reference and screenshots are small JPEGs in `docs/references/`, stored as plain git files (`.gitattributes` exception), with a `.gdignore` so Godot doesn't import them.** *Why:* PNGs go through LFS. *Alternative:* keep them out of the repo.

## 2026-12-15: CC0 art for the lit-moment test (user request: download the packs in docs/agents/props-flakes.md)

- **Decision:** nine Kenney Factory Kit pieces (box large and small, machine, pipe and pipe bend, round hopper as the tank, conveyor fence, structure wall, door) go in `assets/models/kenney_factory/` as `.glb` through Git LFS, with the kit's shared `colormap.png` and `License.txt`, and Import Script `res://scripts/levels/unseen_import.gd` so every mesh is on render layer 2 only. No import scale: Kenney's unit is 1 m. **Why:** the brief asks for 5 to 10 pieces for the art test, not the whole 140-piece kit. **Alternatives:** the whole kit (more files to keep on layer 2 for no current use); FBX or OBJ (GLB is what the import script and pipeline expect).
- **Decision:** the diamond plate is ambientCG DiamondPlate001 at 1K JPG (colour, GL normal, roughness, metalness, displacement) with a project-written `diamond_plate_001.tres`. **Why:** 1K is enough for a floor tile seen from the top-down camera and JPG is half the size of PNG; ambientCG gives a direct download. ambientCG's own `.tres` was not used because its uids are not valid Godot uids. **Alternatives:** Poly Haven (its API search did not filter to diamond plate); 2K maps (~3x the size).
- **Decision:** the Quaternius Modular Sci-Fi MegaKit was not downloaded. **Why:** quaternius.com hands the free version to an itch.io "name your own price" checkout rather than a direct download, and the user said to skip any pack that needs more than a plain free download. The Factory Kit has a wall and a door, which was the condition in the brief for needing it at all. **Alternatives:** the user downloads it from itch.io by hand if the lit layer needs columns or sci-fi walls.

## 2026-12-15: WARDEN-7 Meshy model added to the repo (user request)

- **Decision:** the user's Meshy AI model of WARDEN-7 (rigged, Idle_02, Walking and Running) is stored as `assets/models/characters/char_warden_7_meshy.glb` through Git LFS, with default import settings (scale 1.0) and its three textures extracted by Godot. It is **not wired into the game yet**: the player still uses the code-animated rigid-part `char_warden_7.tscn`. **Why:** the request was to add the file; swapping the player model changes how the character is built and animated (skinned mesh and baked clips instead of rigid parts in code), which is a design change to flag, not make silently. **Alternatives:** replace `char_warden_7.tscn` now; convert it to a text scene like the other models.
- **Licence:** Meshy gives CC BY 4.0 for free-plan output and ownership for paid-plan output; both fit the licence rule. The user made it on a paid plan, so the team owns it and no credit is needed. This is the first AI-generated model, which bears on the open question "Art source" in `docs/open-questions.md`.

## 2026-12-15: WARDEN-7 plays as the Meshy model (agent/meshy-warden, user request)

- **Decision:** WARDEN-7 is drawn with the user's skinned Meshy model (`char_warden_7_meshy.glb`) everywhere the body shows (player, hub capsule and character select, which all go through `CharacterRig`), switched by `data/models.json characters.warden_7.use_skinned`; false brings back the rigid `char_warden_7.tscn`, which stays in the repo. **Why:** the user asked to replace the robot with that character. This reverses part of the "rigid parts, animated in code" decision for WARDEN-7 only (a design change, flagged). **Alternatives:** convert the GLB to rigid parts (loses the sculpt and the clips); replace all four characters (no models for them).
- **Decision:** the baked clips drive the legs and body; the upper body stays code-driven. `CharacterRig` plays Idle_02, Walking and Running from the smoothed ground speed (sped up to it, the walk reversed when backing off); a `SkinnedPose` `SkeletonModifier3D` then turns the torso into the rifle stance and solves two-bone IK for both arms onto the weapon's grips (the palm, 8 cm past the wrist), so fire, reload and equip (the weapon's own moves on the `Kick` node) carry the hands exactly as before, and the muzzle stays on the gun line. Death freezes the clip and tips the body over backwards about its feet. **Why:** the model has no fire, reload, equip, pulse or death clips, and the old IK already makes those read; a hand-bone weapon would drift off the gun line. **Alternatives:** the engine's `TwoBoneIK3D` (works, but needs target node paths set up after the rig is in the tree, and gives no palm offset); a hand `BoneAttachment3D` for the weapon (muzzle drifts); an `AnimationTree` with blend spaces (more setup than three clips need).
- **Decision:** the model matches the rigid one: scaled to `height_m` 2.0 (it is 2.1 m), turned 180 degrees so it faces -Z, feet at 0, the same mount (`mount_raise_m`), layers (seen and avatar, lit by the avatar lamp; the player was never on the pulse's ray mask, so neither model shows as lidar points) and cel look (`ToonStyle.toonify`). Its torso turns 48 degrees and the shoulder reaches up to 0.2 m (the rigid model's 36 and 0.12 left its shorter arms 5 cm short of the fore-grip). **Why:** so it drops into every screen without other changes. **Alternative:** re-tune the mount for the new arms (would move the muzzle for the shots).
- **Decision:** the ink outline shader divides its width by the model matrix's scale. **Why:** the skinned mesh is drawn through its skeleton in centimetres (the Armature is scaled 0.01), so a 2 cm outline was 0.2 mm. Every other model is at scale 1, so they are unchanged. **Alternative:** a scaled copy of the outline material for skinned models (the capsule and tests look for the shared one).
- **Decision:** the textured material is set to metallic 0.35, roughness 0.6 (`skinned.metallic`, `skinned.roughness`), and outfits tint it by mixing 45% of the outfit colour over the texture (`skinned.outfit_tint_mix`); the accent colour is unused. **Why:** the world has no reflections, so the texture's full metal drew the armour near black under the lamp; one material means an outfit can't paint only the paint. Logged in open-questions.md. **Alternatives:** a paint mask texture; per-outfit textures.
- **Decision:** the three 4096/2048 px textures are limited to 1024 px and VRAM-compressed on import (`process/size_limit=1024`, `compress/mode=2`, the normal map as a normal map); the source `.glb` and PNGs are untouched. Light baking is off for the mesh. **Why:** about 140 MB of uncompressed textures in memory for a character about 65 px tall in play; 1024 px still reads in the hub close-up. **Alternative:** 2048 px (four times the memory, no visible gain at that size).

## 2026-12-15: WARDEN-7's Meshy assault rifle added to the repo (user request)

- **Decision:** the user's Meshy AI assault rifle is stored as `assets/models/weapons/wpn_assault_rifle_meshy.glb` through Git LFS, with default import settings, for agents to use as WARDEN-7's weapon. It is **not wired into the game yet**; `wpn_assault_rifle.tscn` is still the held weapon. **Notes for whoever wires it in:** one static mesh (22k triangles, no skin or animation), centred on its origin with the barrel along X, and about 1.90 x 0.62 x 0.16 m, roughly twice a real rifle, so it needs an import or node scale (about 0.5) and a turn to face -Z, plus a muzzle and grip point. **Why:** the request was to add the file for agents to pull from. **Alternatives:** scale it in the import settings now (left for the agent wiring it in, so it can match the hand mount).

## 2026-12-15: WARDEN-7 holds the Meshy assault rifle (agent/meshy-warden, user request)

- **Decision:** the assault rifle is drawn with the user's Meshy model (`wpn_assault_rifle_meshy.glb`) wherever it shows (held in runs, hub capsule, character select and loadout, which all go through `CharacterRig.set_weapon`), switched by `data/models.json weapons.assault_rifle.use_meshy`; false brings back `wpn_assault_rifle.tscn`. **Why:** the user asked for it to be WARDEN-7's weapon. Any character holding an assault rifle gets it. **Alternative:** only WARDEN-7's own rifle (a per-character switch; nobody else starts with it).
- **Decision:** it is built in code from data (`weapons.assault_rifle.meshy`): turned -90 degrees so the barrel (-X in the file) points -Z like the rigid rifle, scaled from 1.90 m to 1.0 m (`length_m`, the rigid rifle is 1.03 m), with Muzzle at the barrel's tip and GripR, GripL and Mag markers on the pistol grip, handguard and magazine well (weapon-space metres from the mesh's own outline). The muzzle stays on the gun line, so shots and tracers are unchanged; the arms' IK reaches the new grips. **Why:** the same as the body: data instead of magic numbers in a wrapper scene, and the existing mount and IK need only the markers. **Alternative:** a wrapper `.tscn` (its transforms would hold the tuning).
- **Decision:** the muzzle flash and the reload's magazine are borrowed from the rigid rifle; the Meshy mesh's own magazine can't come out, so the spare is hidden at rest and only shows sliding in (`mag_hidden_at_rest`). **Why:** the mesh is one static piece. **Alternative:** cut the magazine out in Blender (asset work; logged in open-questions.md).
- **Decision:** the combat flash and the gunshot light now start at the held model's muzzle (the tracer's start) instead of the Gun node. **Why:** the user asked for the flash, tracers and gunshot light to come from the barrel; the Gun node is 0.85 m behind and 0.22 m below it. Shots still start at the Gun node.
- **Decision:** cel look, layers and skins as for the body: toonified in place, on the seen and avatar layers, metallic 0.35 and roughness 0.6, weapon skins mixed 45% over the texture (`skin_tint_mix`; emission glows the whole rifle). Textures limited on import to 1024 px (colour) and 512 px (normal, metal/roughness), VRAM-compressed; the 22k triangles are kept, with the importer's LODs. **Why:** one instance, about 30 px long in play. **Alternative:** decimate in Blender to the 2,000-triangle gear budget (open question).

## 2026-12-15: WARDEN-7 holds the Meshy rifle properly (agent/warden-grip, user request)

- **Decision:** the hands are turned onto the rifle, not only moved to it. The held weapon's data says how each hand holds it (`weapons.assault_rifle.meshy.grip_<side>_knuckles` / `grip_<side>_palm`, weapon space: the right hand round the pistol grip with its palm to the left, the left under the handguard with its palm up); `SkinnedPose` turns the hand bone to match (the palm axis comes from the rest pose, where the palms face the thighs; `palm_roll_deg` corrects a model that differs) and solves the arm so that the palm, `grip_radius_m` off the grip's centre, closes on the marker. A weapon without those keys keeps the old behaviour (the clip's hand, the palm along the forearm). **Why:** the user's screenshot showed the hands off the grips: the IK reached the wrist towards the grip, but the hand kept the clip's turn, so it hung open beside the rifle. **Alternatives:** finger bones and a grip pose (the Meshy rig has no finger bones); the engine's `TwoBoneIK3D` (same problem with the hand).
- **Decision:** the rifle stays on the mount at the gun line (the muzzle over the player's Gun node, so the aim line, shots and tracers line up), with the skinned model's own stance: `skinned.mount_raise_m` 0.28 (the barrel at upper-chest height, 1.38 m) and `skinned.grip_forward_m` 0.15 replace the rigid character's and the weapon's numbers, and the fore-grip marker moved back to the rear of the handguard (`grip_l_m`) so the left arm reaches it without straining. **Why:** a level rifle at the chest with the stock by the right shoulder reads as a soldier at the ready from the steep camera, and the muzzle stays where the shots start. **Alternatives:** a `BoneAttachment3D` on the right hand (the barrel would sway off the aim line with every clip, and the left hand would chase it); shouldering the rifle at the centre of the chest (moves the barrel 0.13 m off the aim line).
- **Decision:** the hub capsule turns the character about the middle of body and rifle (halfway between the back and the muzzle) instead of about the feet, and a rig on the stand (`CharacterRig.on_stand`) never walks from being carried round. **Why:** the 0.88 m reach of the barrel poked through the 0.72 m glass as he turned. **Alternatives:** a wider capsule (changes the hub look); a shorter hold.
- **Decision:** `test_model_skinned` now checks the barrel points along his facing (within 3 degrees), both hands are turned onto the grips and on the markers, and in idle, walk and run no torso vertex (the skinned mesh posed on the CPU from the bones, `SkinnedPose.keep_bones`) is inside the rifle's box. **Why:** so a later model or stance change can't put the rifle back through his chest unnoticed.

## 2026-12-15: Debug HUD hidden by default (end-to-end playtest)

- **Decision:** the debug HUD (FPS, point counts, pulse state, key hints) starts hidden in every
  scene (`data/view.json debug_hud_visible: false`); F3 (action `debug_overlay`) shows and hides it
  together with the director overlay. **Why:** it covered the boss health bar and the safe room
  message in every run, and the user wants the playtest to look like the finished game.
  **Alternatives:** a separate key; hide it only in run scenes; move it to a corner.

## 2026-12-15: Lit copies drop faces turned away from the light (end-to-end playtest)

- **Decision:** `shaders/lit_reveal_common.gdshaderinc` discards wall, floor and prop faces whose
  normal points away from the light; enemy flesh keeps its dark side. **Why:** the top of a doorway
  lintel inside the close light got no light and drew solid black over the point cloud, against the
  rule that nothing black ever covers the grid. **Alternatives:** a minimum light level before a lit
  copy draws; keep lintels out of the reveal index; a lower close light.

## 2026-12-15: Meshy AI workflow tools (agent/meshy-setup, user request)

- **Decision:** Meshy models come in through repo-side tools only: `docs/meshy-workflow.md` (the
  guide), `data/meshy.json` (budgets per file prefix, the shared 24-bone rig, API defaults),
  `MeshyRules` + the import hook `scripts/models/meshy_import.gd`, the drop checker
  `tools/godot/meshy_check.gd`, the Blender helper `tools/blender/meshy_prepare.py`,
  `tools/meshy/apply_import_settings.py`, a standard-library REST client `tools/meshy/meshy_api.py`,
  and the `meshy-import` skill. **Why:** the user asked for an easy Meshy workflow; repeatable scripts
  work in every worktree and cloud session without extra installs. **Alternatives:** Meshy's own
  Blender add-on, Godot plugin, MCP server and CLI (all official; listed as optional installs in the
  guide, not installed without asking).
- **Decision:** every Meshy character and clip uses WARDEN-7's rig (Meshy's mixamo template, 24
  bones, no fingers); the checker, the Blender helper and the import hook refuse anything else.
  Meshy makes whole-body clips only; aim, IK, recoil, fire and reload stay in code. **Why:** one rig
  means `SkinnedPose`'s bone map and every clip work on every character. **Alternatives:** a rig per
  character (bone maps per character in data); Meshy's finger rig (more bones, no use top-down).
- **Decision:** raw downloads go in `assets/_incoming/`, git-ignored and skipped by Godot through a
  committed `.gdignore`; only renamed, checked files go into `assets/models/`. **Why:** a known place
  for agents to find drops, with no import noise or accidental commits of 40 MB files.
  **Alternative:** a folder outside the repo (agents in worktrees can't see it).
- **Decision:** the API key lives only in the `MESHY_API_KEY` user environment variable; tools read
  it from there, never from a file, and `.gitignore` now catches `.env`, `*.key` and `*api_key*`
  files. **Why:** keys must never reach the repo or the chat. **Alternative:** a git-ignored key file
  (one mistake from a commit).
- **Decision:** `MeshyRules` reads `data/meshy.json` itself and writes the unseen-layer rule out
  instead of calling `Data` and `LevelRules`. **Why:** the import hook runs in the editor and the
  checker as a `-s` script, where the game's autoloads are missing; `LevelRules`' dependencies use
  `Data`. `test_model_meshy_import` checks the values agree. **Alternative:** make `Data` a tool
  autoload (changes every editor session).
- **Decision:** the import hook is not set on the two Meshy files already in the repo. **Why:** it
  would change their import (and the rifle is over the gear budget, so every import would warn);
  that is for whoever reworks them. **Alternative:** apply it now.

## 2026-12-15: Test scenes switch to their own save before any child is ready

- **Decision:** `XenoTestScene` switches `GameState` and `CharacterUnlocks` to the scene's own test save files in `_enter_tree()` instead of `_ready()`. **Why:** children are ready before their parent, so `RunUpgrades` read the player's real `user://meta.json` first; on a PC whose save holds the story upgrades `auto_scanner` and `ghost_trail` (the end-to-end bot unlocks them), the auto scanner pulsed during `test_upgrades_new_mods` and kept re-tagging the Drifter, failing three ghost-trail checks. Tests must not depend on the real save. **Alternatives:** clear the story upgrades in that one test's `setup()` (fixes one test, leaves the leak for the rest); have `RunUpgrades` read the meta later (changes game code for a test problem).

## 2026-12-15: Meshy tools installed on Brian's PC (not in the repo)

- **Decision:** installed from Meshy's own sources: the remote Meshy MCP server for Claude Code (`claude mcp add -s user --transport http meshy https://mcp.meshy.ai/mcp`, OAuth sign-in, no API key), the Meshy for Blender add-on 0.6.4 (GPL-3.0-or-later, maintainer Meshy) in the Steam Blender 5.3.1, and the Meshy for Godot plugin 0.1.7 in `addons/meshy-godot-plugin/`, excluded from git through `.git/info/exclude` along with its `imported_models/` output folder. **Why:** the Godot plugin states no licence, so rule 7 keeps it out of the repo; the Blender add-on is a tool on one PC, not shipped with the game. Each developer installs them on their own machine (`docs/meshy-workflow.md`). Models the bridge drops in `imported_models/` still go through the `meshy-import` skill before use. **Alternatives:** commit the Godot plugin (no licence); the local npm MCP server (puts the API key in Claude's config and is being retired).
## 2026-12-15: Boss follow-ups from the end-to-end playtest (Brian's yes to all five)

- **Decision:** starting ammo doubled for every weapon (magazine plus `reserve_start`; rifle 90 to
  180, nail gun 64 to 128, shotgun 24 to 48, pistol 32 to 64), `reserve_max` doubled too so the
  bigger boxes aren't wasted (360, 256, 96, 128), ammo boxes 30 to 60. **Why:** Brian asked for
  double the starting ammo and double the pickups. Doubling the cap is my call: with the old cap a
  60-round box would often be cut short. **Alternatives:** keep the old caps; double only the reserve.
- **Decision:** boss floors drop an ammo box near a low player while the boss is awake
  (`BossAmmoRestock`, one at a time, 8 s after it wakes then every 14 s, at a quarter of
  `reserve_max` or less; a half was the new starting ammo, so it fired at once). The box must land
  on the player's own floor (within 0.5 m), and a box nobody takes for 12 s drops again near the
  player, because the bot found boxes it could not reach. **Why:** bosses outlasted the ammo; Brian said yes to boss ammo. The box
  lands away from the boss so grabbing it is a choice under pressure, not a free refill.
  **Alternatives:** crates on a timer at fixed arena spots; summons that always drop ammo; a full
  refill on entering the arena.
- **Decision:** THE FOREMAN softened (first attack 3.0 s, longer wind-ups and recovers, less
  damage, slower charge and globs, gentler phase 2). **Why:** three of four fresh characters died to
  it in 18 to 42 s. **Alternatives:** a safe room right before the boss; fewer attacks in phase 1.
- **Decision:** the boss bar shows ARMOURED or EXPOSED, pulses and counts the exposure down, plays a
  cue as the armour opens, and a hint under it says how to break the armour until the player has
  done it three times. **Why:** the pulse and focus tricks weren't learnable. **Alternatives:** an
  outline flash on the boss itself; a one-time tutorial card.
- **Decision:** Okafor's motion tracker ping exposes bosses (`exposed_by` gains "tracker" for THE
  HOST and THE ARRAY; THE DEEP and THE FOREMAN take all scans). **Why:** he has no lidar pulse or
  focus beam, so THE HOST could never be exposed by him and stayed at 30% damage. Flagged as a
  design change. **Alternatives:** give him a weaker focus beam; let his flare gun expose bosses.
- **Decision:** his pings count as scans; the summary line is SCANS (was PULSES). **Why:** Brian said
  yes to counting them. **Alternatives:** a separate PINGS line for him.
- **Decision:** the low-ammo warning starts at one magazine or less in all (`low_ammo.magazines`),
  with a slowed copy of the dry-fire click as its cue. **Why:** Brian said yes to a scary low-ammo
  warning; no new sound files can be pushed from the cloud right now (Git LFS is blocked), so it
  reuses one. **Alternatives:** a new sound; warn at two magazines.
- **Decision:** boss adds are tracked through an untyped loop (`Boss.alive_summons()`). **Why:** a
  freed add made every later summon raise script errors on Acts 2 to 4 (found by the bot).
  **Alternatives:** remove adds from the list on their death signal.

## 2026-12-15: Meshy remake plan (user request)

- **Decision:** a ranked plan of which visual assets to remake in Meshy, in `docs/meshy-remake-plan.md`. Top five: the three other playable characters, the Drifter and THE FOREMAN. Walls, floors, UI, the lidar look and VFX stay out of Meshy. No assets were changed. **Why:** the player sees models big only in the hub capsule and small inside light in runs, so characters (always lit, seen big in the hub) and the most common enemy and first boss give the most for the credits; props show only as points in the dark and their textures are dropped by the swap tool today. **Alternatives:** remake everything at once (credits spent on things seen as dots); keep the procedural models (they read as placeholders next to the Meshy WARDEN-7).

## 2026-12-15: Art direction and Meshy prompt files (user request)

- **Decision:** one style guide for every Meshy and Blender model, `docs/art-direction.md` (palette taken from the hex values already in `data/fx.json`, `data/view.json`, `data/ui.json` and the character materials), and one prompt file per animated model in `docs/meshy-prompts/` (prompt, negative prompt, reference-image prompt, settings, rig, every clip with its status and a prompt, import steps). Key rules: silhouette from above first; flat albedo with no baked light; sensor green, enemy red and pickup amber stay off models; nothing under 5 cm that must read. Characters use the shared 24-bone rig with no fingers, because the pipeline refuses any other rig. **Why:** Brian wants to focus on modelling and art direction, and generates in Meshy himself, so he needs copy-paste prompts grounded in what the game already does. **Alternatives:** one prompt per model with no shared rules (inconsistent looks); fingers on the rig (needs the checks widened first, now an open question).

## 2026-12-15: Brian's art-direction answers (user request)

- **Decision:** finger bones are allowed for playable characters only (`data/meshy.json categories.char.fingers`, Mixamo finger prefixes in `rig.finger_bone_prefixes`); `meshy_api.py rig` sends `include_fingers` by default (`api.rig_fingers`, `--no-fingers` to turn it off). WARDEN-7 stays as he is. **Why:** Brian asked for finger bones on the main characters and said WARDEN-7 is finished. **Alternatives:** a separate rig for fingered characters; fists for everyone.
- **Decision:** character textures import at 2048 px; the import step never raises a lower limit, so WARDEN-7 keeps 1024. **Why:** Brian picked 2048 for the hub close-up. **Alternatives:** 2048 for every category.
- **Decision:** heights kept at Ines 1.70 m, Okafor 1.85 m, Subject 9 1.65 m. **Why:** Brian said to pick them. **Alternatives:** all at 2.0 m like WARDEN-7.
- **Decision:** the infection does not build up act by act; each act's look comes from its biome. **Why:** Brian said it doesn't. **Alternatives:** none.
- **Decision:** extra clips play when a model has them, and fall back otherwise: characters strafe, walk back, take the stairs, flinch, play their ability clip (arms left to the clip) and their death clip (`data/models.json skinned_extras`); enemies flinch (with a cooldown), and bosses play a clip per attack named as the attack (from `Boss.attack_started`) and `wake`. A boss wind-up with no signal still plays `attack`. **Why:** Brian asked to add them now, so his Meshy clips work as soon as they come in. **Alternatives:** wait for the clips before writing the code. Dodge has no gameplay, so `Dodge_Roll` plays nowhere; Okafor's `Dead_Lying` is not wired.

## 2026-12-15: 3D title scene (user request)

- **Decision:** the title backdrop is a 3D scene in its own SubViewport (`TitleStage`): WARDEN-7 in a dark pump hall built from kit pieces in the art-direction palette, one flickering tube light, a green rim, a turning red beacon, a slow camera drift, and his lidar sweeping and pulsing the room with the game's own point shader in a separate small ring buffer (`TitleLidar`, not a `PointCloud`, so no run systems start). A Drifter stands in the dark as red points only. The menu moves to the left over a dark fade. Scene pieces are data rows with a placeholder and an optional Meshy GLB path that is used when the file exists. `stage.enabled: false` keeps the old flat backdrop. **Why:** Brian asked for the 3D title scene first; data rows let his Meshy pieces drop in with no code. **Alternatives:** AI key art as a flat image (Brian picked the 3D scene); reuse `PointCloud` (it adds VisualFx, sensor contacts and ghosts meant for runs); a hand-built `.tscn` room (harder to swap pieces and tune).
- **Decision:** `CharacterRig.stand_clip`: a clip the idle state plays instead of the idle clip when the model has it; the title sets it to `Title_Idle`. **Why:** a title pose without touching in-game idles. **Alternatives:** a separate AnimationPlayer for the title.

## 2026-12-15: WARDEN-7's rifle is one code-built grey M16 (Brian's request)

- **Decision:** the assault rifle is a low-poly M16A2-style model built by `tools/blender/build_character_models.py` (1,060 triangles, three flat greys, no textures), held through the existing mount and two-hand IK; the Meshy rifle is switched off (`use_meshy` false) and the default skin is M16 grey. **Why:** Brian: "I always want the guns texture to be a cel shaded art style but a grey m16 style colouring", and fix it fast. A textured 22k-triangle Meshy rifle fought the cel look and was tinted orange by the default skin (`#ff8a1f`), which is what read as an orange gun. Flat colours from code are exactly what the toon shader wants and cost no Meshy credits. **Alternatives:** recolour the Meshy rifle's texture (still textured, 22k triangles); BoneAttachment3D to the right hand (the gun would follow the clip's wrist, not the aim line; the clips are unarmed); Meshy "Armed" clips with their baked-in gun (small, orange, clips the hands).
- **Decision:** the skinned model gets its own `elbow_pole` (elbows tucked in) and the rifle's right-hand turn points slightly outward. **Why:** with the old pole his nearly straight right forearm ran through the full-length stock (about 80 vertices); tucked in, under 10 touch it at the wrist. **Alternatives:** a short M4 stock (still crossed the forearm), raising the hold (worse), shrinking the stock (not an M16).

## 2026-12-15: Shared 3D lab for the hub and the title, ink look (user request)

- **Decision:** the hub and the title share one 3D room, `LabRoom` (`scripts/ui/lab_room.gd`, `data/lab.json`): a derelict lab with CRTs, racks, desks, pipes, cable bundles and a hexagonal glass pod. The hub puts the character in the pod (`HubLookPreview` room mode, `data/hub.json ui.lab_room`); the title's own extras (turbine, tube light, beacon, hidden Drifter) sit on top of it. **Why:** Brian said the hub and title need a lot of work next to the reference image, which is one deep 3D lab with the hero in a hex glass pod; one room keeps both screens in the same place. **Alternatives:** keep the flat `UiDerelictRoom` shader room (no depth, the main gap); two separate rooms (twice the work, two looks).
- **Decision:** a full-screen ink pass (`InkPost`) on Forward+: depth and normal edges in black, grime noise and a vignette, as an overlay that only darkens. **Why:** the reference is an inked comic; a pass that read the screen texture would wipe out the transparent pod glass. **Alternatives:** per-model ink outlines only (no lines on the room's boxes; still the fallback off Forward+); a CompositorEffect (more code, same result).
- **Decision:** every lab prop has a stand-in and swaps to a Meshy GLB at a fixed path, fitted to each row's size box; CRTs keep the code screen on top. **Why:** Brian generates in Meshy; one model serves every row of its kind. **Alternatives:** one GLB per row (more credits).
- **Decision:** a bold condensed font (Xeno Block, `tools/gen_font.py`) for titles, headers and buttons, and a chunky glitch XENO logo (`tools/gen_logo.py`); both our own, CC0, stored as plain files. **Why:** the reference uses bold condensed type and a heavy glitchy logo; third-party fonts would be LFS files the cloud can't push, and OFL is not on the licence list. **Alternatives:** a CC0 font download (none fits, and kenney.nl is blocked here).
- **Decision:** heavier panel frames (thicker steel, less rust, corner bolts), thick corner drips and faint code behind the glass (`data/ui.json grunge.frame`). **Why:** the reference's panels. **Alternatives:** a texture-based nine-patch frame.

## 2026-12-15: Title scene Meshy pieces (user request)

- **Decision:** the turbine, tube light and beacon were made through the Meshy API (Meshy-T3 smart-topology triangles + Meshy-7 texture, PBR off, 2K, then `meshy_prepare.py` to size and budget: turbine 4.2 m long at 2,000 tris, light 1.26 m wide, beacon 0.3 m). **Why:** the user asked to model the title with the Meshy MCP; smart topology hits the prop budget without a remesh. **Alternatives:** Meshy-7.1 geometry (more detail, needs a remesh down to 2,000).
- **Decision:** `Title_Idle` was made by rigging WARDEN-7's 10k "Optimized" mesh through the API (Mixamo template, no fingers) and applying a text-to-motion clip, then stripping its four leaf bones (`*HandMiddle4`, `*Toe_End`) and scaling its location keys by 110.5 (metres to the base rig's centimetres, times the base's taller hips) before `meshy_prepare.py` merged it. **Why:** the web-app rig behind his GLB is not reachable through the API, and the library has no look-around idle. **Alternatives:** have Brian make it on the web-app rig (exact rig, a manual step); re-rig at his height (still metres, so the key scale is needed anyway).
- **Decision:** the title Drifter uses the Meshy Agent's game Drifter (`zombie-game-draft`, shared 24-bone rig) with one frame of its shamble baked into a static mesh (`prop_title_drifter.glb`). **Why:** the stage makes trimesh collision from a mesh's rest pose, so a skinned Drifter would show as a T-pose in red points; it is never drawn, so a frozen pose costs nothing. **Alternatives:** animated collision (bones driving shapes) for a Drifter that moves; keep the rigid placeholder.
- **Decision:** on a Meshy piece, `glow` and the brownout hide are ignored; it keeps its own cel colours and stays visible while the light dims. **Why:** the glow override painted the whole fixture white, and the housing vanishing in a brownout looked like a pop. **Alternatives:** an emissive tube mesh split out of the fixture.
- **Decision:** the Meshy Agent's new WARDEN-7 (54-bone custom rig, 11 clips, 13 `_Armed` clips) is not brought in. **Why:** the game's `CharacterRig` drives the shared Mixamo rig (arm IK, upper-body modifier, rifle grips), and the agent was still reworking the rifle. **Alternatives:** retarget its clips onto the shared rig; move the game to its rig (a bigger change, see open-questions.md).

## 2026-12-15: Prompt skills from pstack (user request)

- **Decision:** copy pstack's `sharpen`, `reframe` and `in-your-own-words` into `.claude/skills/` with their text unchanged and a short "Local additions" section under it (don't do the task, keep it short, Xeno's raw material and checks, `CLAUDE.md` rules). The full pstack plugin is left for Brian to install on his PC. Guide: `docs/prompt-skills.md`. **Why:** Brian asked for Pstack and the `/reframe` and `/sharpen` skills for better prompt results; the three are standalone and MIT, and repo copies reach every session in the repo with no install. **Alternatives:** install the whole plugin (an install on his PC, about 60 skills, heavy token use in `poteto-mode`); write our own versions from the names (the real ones exist and are short).

## 2026-12-15: WARDEN-7 shoulders the Meshy M16 (Brian's request)

- **Decision:** the Meshy M16 (`wpn_m16_meshy.glb`, agent/meshy-m16) replaces the code-built rifle (`use_meshy` true; the code-built one stays as the fallback and lends the muzzle flash and spare magazine). **Why:** Brian asked to model the weapon in Meshy; it is 2,000 triangles and 1.0 m, and its own texture is grey. **Alternatives:** keep the code-built rifle (Brian asked for Meshy).
- **Decision:** a shouldered hold: each frame the rifle's `Butt` marker is put at his right shoulder joint plus `skinned.stock_from_shoulder_m` (0.18, 0.07, -0.12 m), after the torso turn and before the arm IK; the elbows get their own hints (`elbow_pole`, new `elbow_pole_l`). Research and numbers: `docs/weapon-hold.md`. **Why:** Brian still saw clipping and asked to compare with similar games; they all place the stock in the shoulder pocket and reach the hands to the gun. Placing the gun from the hand laid the stock along his forearm. Measured with a mesh inside test (`HoldClearance`, `tools/godot/hold_check.gd`): zero touching points in idle, walk, run and `Title_Idle`. **Alternatives:** BoneAttachment3D to the right hand (follows the clip's wrist, not the aim); keep tuning the hand-placed hold (the stock and forearm share a line, so it can only get close).
- **Decision:** a weapon's materials are copied and renamed `<weapon id>_<name>`, and `skin_primary` uses the new name. **Why:** the Meshy rifle and WARDEN-7 both call their material `Material_0`, so his hazard-yellow outfit tint was painting the rifle gold. **Alternatives:** rename the material in Blender per file (easy to forget on the next GLB).
- **Decision:** the clip check in `test_model_skinned` is a ray-parity mesh inside test (rifle points inside the body and body points inside the rifle, hands excluded), not bounding boxes. **Why:** boxes counted the open stock frame and the gap behind the grip as solid, so a clean hold failed and a real touch could hide. **Alternatives:** physics shape overlap (needs convex pieces of a skinned mesh every frame).

## 2026-12-15: Horror sound pass (the user's direction)

- **Decision:** the whole soundscape goes deep, dark and wet: reverb on every bus from `data/audio.json bus_effects` (`RoomAcoustics`, applied when the player is built), a deep echoing scan ping, wet footsteps with four variations, a room tone, 3D drips and occasional 3D groans (`AmbientDread`, a child of the player's `MusicDirector`), and every other sound pitched down and darkened (`tools/gen_horror_sfx.py`).
- **Why:** the user asked for "deep dark tones in a wet and empty dark room with slight echoes", a lower, echoing scan sound, footsteps, and monster groans in 3D you can't quite place. Bus reverb gives one room to every sound and is tuned in data, not baked into each file.
- **Groans vs the director's distant sounds:** the director (Agent 2) already plays a sound behind the player at threat 0.3 and up. Groans are separate and play at any threat; 60 % come from near a real enemy (offset up to 7 m), the rest from 14-30 m out in the dark.
- **Own random generators:** footstep variations and the ambience use their own `RandomNumberGenerator`, so they never shift the global random sequence that seeded tests (`test_drifter`) rely on. Footsteps keep one player per variation so a step's wet tail isn't cut off by the next.
- **Sources:** all synthesized. OpenGameArt (where a CC-BY 3.0 footsteps pack with water steps would fit) and other sound libraries were blocked from the build machine. Any file can be swapped for a CC0/CC-BY sound with the same name, logged in `asset-licences.md`.
- **Alternatives:** convolution reverb baked into each file (can't be tuned in play); an `AudioStreamRandomizer` for footstep variations (uses the global random generator, broke `test_drifter`); an autoload for the bus effects (`project.godot` is Agent 5's).

## 2026-12-15: Less green around the player (user request)

- **Decision:** hide the passive sweep's radar wedge (`view.json sweep_wedge_visible`), the sensor HUD's 5/10/15 m range rings with their labels (`sensor_range_rings_visible`) and its heading ring (0° FRONT, ticks, aim caret and bearing; `sensor_heading_visible`). All three are data flags, off by default. **Why:** Brian asked to remove the green radar-looking scanner and the green circles around the main character, to cut clutter and add to the horror. **Kept:** the passive sweep itself (it still scans and paints its short-lived dots, alerts nearby enemies), contact brackets and edge arrows, last-seen ghost labels, beacon markers, the focus readout, the orange aim line, the pulse wave-front ring and the floor grid. The rings carried distance (the 5 m steps) and the heading ring the aim bearing; the aim line already shows aim, and contact edge arrows keep their distance labels. **Alternatives:** delete the code (harder to bring back); keep one faint ring at the sweep radius.

## 2026-12-15: Meshy Drifter imported (user request)

- **Decision:** bring in the Meshy Agent's latest Drifter (`zombie-enemy-animator-v3.glb`, 2,110 triangles, 24 bones, clips named for `EnemyAnimator`) as `assets/models/enemies/enemy_drifter_meshy.glb`, but do not swap it into `scenes/enemies/drifter.tscn` yet; that scene still uses the Blender-built `enemy_drifter.tscn`. **Why:** the red point shell can't follow a skinned mesh yet (meshy-remake-plan P0.2), and a Meshy enemy is a design change to flag first. **Alternatives:** swap it in now and accept a shell in the rest pose; cut the mesh into rigid parts.
- **Decision:** copy the file from the Meshy desktop app's local project folder instead of downloading it through the Meshy API or MCP. **Why:** the Agent's merged GLB lives only there (the API lists rig and animation tasks, not the Agent's output), and copying spends no credits or downloads. **Alternatives:** a download from the web app.
- **Decision:** rename its embedded texture to `Image_0` (it was "Cel color — shared UV atlas") so the extracted PNG is `enemy_drifter_meshy_Image_0.png`, like WARDEN-7's; add `idle`, `move` and `move_original` to `data/meshy.json rig.loop_clips`. **Why:** spaces and a dash character in a committed file name; EnemyAnimator expects idle and move to loop. **Alternatives:** keep the name; loop them in `EnemyAnimator`.

## 2026-12-15: Enemy scans show the body, not a pill (user request)

- **Decision:** every lidar point on a tagged enemy now lands on its real model. Hits snap to the nearest point of the posed model surface (with the tag jitter), and the red outline samples the model's triangles by area: `data/pulse.json tag_outline_points_per_m2` (120), clamped to `tag_outline_points_min` / `_max` (160 to 700). Skinned meshes are skinned on the CPU per sample, so the points follow the animation. The death imprint, fake sensor blips and last-seen ghosts use the same body points. `tag_max_points` goes from 384 to 1536 to hold the bigger shells. **Why:** the user asked for "a proper scan of the enemies instead of pills"; raycast hits landed on the capsule collider. **Alternatives:** per-enemy collision meshes (costly physics); more outline points on the old capsule.
- **Decision:** keep the pulse wave-front ring and the floor grid. **Why:** the user said "push as is" when the question was open. **Alternatives:** hide them too.

## 2026-12-15: Meshy Drifter replaces the placeholder (user request)

- **Decision:** `scenes/enemies/drifter.tscn` uses `assets/models/enemies/enemy_drifter_meshy.tscn` (the Meshy glb turned 180° to face -Z). `data/enemy_models.json models.drifter.use_meshy` set to false brings back the Blender Drifter without touching the scene. **Why:** the user asked to replace the placeholder; the flag keeps a way back. **Alternatives:** a separate scene per model.
- **Decision:** clips `move_original` (hunched lurch) for move and `attack` (overhead swing, 0.875 s, fits the 0.7 s windup) for attack, set in `data/enemy_models.json animator.clip_choice.enemy_drifter_meshy`. **Why:** from the top-down camera the lurch reads as a zombie and `move` reads as a small shuffle; `attack_original` is a slower, weaker swipe. **Alternatives:** the other pair, one flag flip away. `death_blast` is not used yet.

## 2026-12-15: Drifter blast death on 30% of kills (user request)

- **Decision:** a killed Meshy Drifter's corpse plays `death_blast` (thrown back) instead of `death` at a 30% chance, set per model in `data/enemy_models.json corpse.death_variants` (clip and chance). The roll is random per kill, not tied to the weapon. **Why:** the user asked for "the drifter_blast clip ... instead of the default death animation 30% of the time". **Alternatives:** play it only on explosive kills.

## 2026-12-15: Drifter strikes 50/50 with its two attack clips (user request)

- **Decision:** each Meshy Drifter attack picks `attack` (overhead swing, 0.9 s) or `attack_original` (slower swipe, 1.5 s) by weight, 50/50, from `data/enemy_models.json animator.clip_mix` (per model, per state). **Why:** the user asked for the Drifter to "swap between the 2 different hit animations 50/50"; the model has two attack clips and one flinch, so "hit animations" read as its strikes. **Alternatives:** two flinch clips (only one exists).

## 2026-12-15: Music across every scene (Brian: "Start the music")

- **Decision:** a `Music` autoload (`scripts/audio/music.gd`) plays one looping cue at a time and crossfades between cues; it lives on the root, so it survives `change_scene` and plays in the title, hub and loadout. `MusicDirector` stays on the player but no longer owns players: it keeps its threat, surge, Stalker, scare and death rules and pushes the stem gains to `Music.set_layers()`. **Why:** the old music lived in the player scene, so it stopped at every scene change and never played in menus (open tasks since the slice). Keeping the layering rules in `MusicDirector` kept `test_player_audio`'s behaviour. **Alternatives:** move all of `MusicDirector` into the autoload (it needs the player's position for the Stalker check); a music node in each scene (no crossfade across scenes).
- **Decision:** 13 cues: title, hub, `act_1`..`act_4`, `boss_1`..`boss_4`, loadout, ending, run over. Run cues have three stems (bed, tension, danger) for the threat layers; the rest have a bed only. The cue follows `scene_changed` (title, hub), `floor_entered` (act or boss by `levels.json` act and objective), a boss's death (loadout, or the ending on the last floor), `loadout_opened` and `run_ended`. Volumes, fades and the cue map are in `data/music.json`; the old `audio.json music_*_volume_db` keys are gone (volumes are per cue now). **Why:** the brief asked for title, hub, each act, boss fights, and endings. **Alternatives:** one cue for all acts (less variety); a separate scene per cue.
- **Decision:** the music is synthesized by `tools/gen_music.py` (CC0, our own work), not downloaded. **Why:** the brief allowed CC0 or procedural; synthesis gives loops that are seamless by construction (every tone a whole number of cycles per loop, every echo and reverb wrapped), keeps the scan ping's band clear (a notch around 185 Hz) and matches the horror sound pass. Seams are measured on the decoded Ogg (`--check`); each file uses the lowest Vorbis quality that keeps its seam click under 3× the local step. **Alternatives:** CC0 tracks from a library (needs cutting into stems and loop points; libraries were unreachable for the sound pass); a composer later (open question).
- **Decision:** each pulse and tracker ping ducks the music by `duck_db` (-6 dB, 0.6 s hold). **Why:** the ping is the game's main sound; the music must not cover it. **Alternatives:** a sidechain compressor on the Music bus (Godot's compressor sidechains a bus, and the ping shares SFX with everything else).
- **Decision:** the music `.ogg` files are plain git files, not Git LFS (`.gitattributes` exception, like the generated fonts). **Why:** cloud sessions can't reach lfs.github.com (403 from the agent proxy, tested at the start of this task), and the 29 files are 5.4 MB. **Alternatives:** LFS (Brian would have to push from his PC); a bundle only.
- **Decision:** the old `music_*.wav` loops stay in the repo, unused, until Brian keeps the new music (task in `tasks.md`). **Why:** an easy way back while it's unheard.

## 2026-12-15: Hub menu redesign (Brian's plan, "cleaner easier to use")

- **Decision:** rebuild the hub menu from the plan in Brian's claude.ai chat ("Xeno hub menu redesign plan") in 4 phases, one commit each, without touching the 3D lab, the pod, WARDEN-7, the title screen or the in-run HUD. **Why:** Brian asked for a cleaner, easier hub "without breaking our 3d background"; before and after shots of every phase show the lab unchanged. **Alternatives:** one big rewrite (harder to check against the lab).
- **Decision:** the three choices the plan left open, confirmed by Brian ("Go ahead with those as long as it doesnt break the 3d background"): slime moves off the panels into the 3D lab; the hub has 4 tabs (BASE for rooms and perks, UPGRADES, LOCKER for outfits and skins, LOGS); the panel is a flat overlay, not a 3D monitor in the room. **Why:** the plan's defaults; fewer tabs and no drips make the list easier to read. **Alternatives:** keep drips on the frames; 6 tabs; a terminal model in the lab (a later step if wanted).
- **Decision:** one hint strip that names the key for the last device used (keyboard or pad), and mouse support (hover moves the cursor, click activates, wheel scrolls). **Why:** the plan asked for every input to work and for one place to read the controls. **Alternatives:** separate hints per panel.
- **Decision:** a spend of 50 data or more needs a second press (`data/hub.json ui.confirm_spend_data`). **Why:** the plan asked for a guard on big spends; one tap still buys cheap items. **Alternatives:** a confirm dialog (slower); no guard.
- **Decision:** colour roles on rows: amber for costs and NEW, red for what you can't afford, dim for owned or locked. A locked perk's detail names what to buy first. **Why:** read the state of a row without reading its words. **Alternatives:** badges only.
- **Decision:** LOCKER tries the outfit or skin under the cursor on the pod before you buy it, and eases the camera 8% toward the pod (`data/lab.json views.hub_locker`); other tabs ease back to `views.hub`. **Why:** you see what you buy; 8% keeps the pod's lid in frame. **Alternatives:** a bigger move (the lid crowded the top at 12%); no move.
- **Decision:** the slime in the lab is placeholder geometry (flat discs for puddles, thin boxes with a drop for drips) placed from `data/lab.json slime`, only in the hub (`LabSlime`, added by `HubLookPreview`), not in the title. **Why:** keeps the title exactly as it was; data placement lets Brian move it without code. **Alternatives:** Meshy slime models (open question); slime in the title too.
- **Decision:** the panels flicker on when the hub opens and the list flickers on a tab change (`data/ui.json terminal.flicker_*`). No sounds yet. **Why:** the plan's polish step; there are no UI sounds to play. **Alternatives:** a fade.
- **Decision (v2, Brian's reference mockup, `docs/references/hub-reference-v2.jpg`):** a cleaner look on top of the same layout: a clean sans for every hub word except the XENO logo, which keeps its phase 4 block style (Brian: "Keep the text style of the xeno logo from the one before the reference photo"); the subtitle STATION OVERVIEW // V1.04 under the logo; RUNS, BEST TIME and KILLS as three bordered chips with line icons and DATA in an amber chip; corner brackets round the chosen tab; every row its own bordered card with an icon (antenna, cross, gear for the rooms) and amber costs that only lean red when you can't afford them; a detail box with a bold title and a plain body (the [PLACEHOLDER] tag is hidden on screen, still in the data); the heat as its own card with < >, a dot and a segmented meter; START RUN a dark green card with hazard-striped ends and a key badge; the plate reads OUTFIT: and WEAPON:; the hint strip uses key caps. The heat and START RUN now sit inside the one terminal panel (one frame on screen, as in the mockup). Sizes in `data/hub.json ui.look`, boxes in `data/ui.json terminal.cards`, icons drawn in code (`UiHubIcon`). **Why:** Brian asked to match his reference. **Alternatives:** keep the block font on rows (harder to read, not the mockup).
- **Decision:** the clean sans is DejaVu Sans (Bitstream Vera licence, MIT-style, not OFL), copied from the Linux font set, stored as plain git files like the other fonts. **Why:** permissive (CLAUDE.md rule 7), on hand with no download (kenney.nl was blocked from the cloud session), and close to the mockup's face. **Alternatives:** an OFL face like the mockup's (the project takes no OFL assets); Kenney Future (could not be fetched). It is wider than the mockup's font; a narrower permissive face can replace it in `UiTheme.FONT_CLEAN_PATH`.
- **Decision:** where the mockup differs from the game: the START RUN badge shows the real start key (SPACE, or START on a pad), not ENTER; the A / D hint says CHARACTER, not ROTATE, since A / D changes the character; the detail title is the row's own name (no new names invented). **Why:** the hints must match the controls; new names are design (open questions). **Alternatives:** copy the mockup words.

## 2026-12-15: Settings autoload and the new settings menu (Brian: "update the settings to add standard and quality of life features")

- **Decision:** a `Settings` autoload owns applying settings (volumes, palette, display, bindings, deadzone, brightness pass, FPS readout, focus loss) and emits `Events.settings_applied`; systems that read a setting (camera mode, post effects) listen to it. `PauseSettings` stays the file format (load, sanitize, save). **Why:** one place applies everything at start and on every change, so the title, pause menu and game always agree. **Alternatives:** each system reads `user://settings.json` itself (the old way for camera mode and shake; reads stale values until restart).
- **Decision:** headless runs (tests) apply the defaults, never the player's `user://settings.json`. **Why:** a saved rebind or FPS cap on a dev machine must not change test results. **Alternatives:** a per-test settings file (more setup in every test).
- **Decision:** the default window mode stays windowed. **Why:** that is how the game opens today; fullscreen is one row away. **Alternatives:** fullscreen by default (open question).
- **Decision:** the death cam plays only when both `view.json death_cam_enabled` and the DEATH CAM setting are on. **Why:** the data switch stays a dev switch; the setting is the player's. **Alternatives:** the setting alone.
- **Decision:** bindings are stored as overrides per action and slot (`"kb"`, `"pad"`) with short codes (`key:<physical keycode>`, `mouse:<button>`, `button:<pad button>`, `axis:<axis>:+/-`); anything not overridden comes from `project.godot`. Rebinding to an input another action had swaps the two. **Why:** a new default in `project.godot` still reaches players who never rebound that action, and no two actions share an input. **Alternatives:** save the whole input map (stale after changes to defaults); allow duplicates (easy to break the controls).
- **Decision:** not added: subtitles (no spoken lines), vibration (no rumble), aim assist (open question), hold vs toggle (no action that is held for long), a toon toggle (Brian wants the gun always cel-shaded). **Why:** each needs a feature or a decision first. **Alternatives:** placeholder rows that do nothing (confusing).


## 2026-12-16: Settings restyle after Brian's mockup ("Use this reference image for the settings it doesn't need to be exact")

- **Decision:** one helper, `UiSettingsLook`, builds the settings look for both the title and the pause menu: frame, header, icon tabs, leader lines, hatched headers, segmented slider bar, chevron RESET TAB, striped BACK and the hint and flavour footer. Sizes and boxes live in `data/settings.json look`; colours are palette keys, so every palette still works. **Why:** one look in two places; no magic numbers. **Alternatives:** style each screen on its own (the two would drift).
- **Decision:** a new grunge frame style `settings` in `data/ui.json` with no drips, to match the mockup's clean rusted frame. **Why:** the mockup has bolts and rust but no slime. **Alternatives:** the hub frame with drips.
- **Decision:** the tab, reset and corner icons are drawn in code (speaker, monitor, gear, gamepad, sliders, refresh, warning, biohazard). **Why:** no icon assets to license; they tint with the palette. **Alternatives:** an icon font or pack (licence check, new files).
- **Decision:** A / D and LB / RB switch tabs, as the mockup's hint bar says. Ignored while a rebind waits for input. **Why:** the mockup names the keys; the default ui_* actions don't cover them. **Alternatives:** Q / E.
- **Decision:** where the game differs from the mockup: the hint bar sits inside the panel (the title already has its own hints at the bottom of the screen); the slider value sits left of the bar; the controls tab scrolls, since it has 13 actions, not 5; the flavour lines are the mockup's own words. **Why:** fits the existing screens without new design. **Alternatives:** a separate hint plate at the screen bottom.
- **Decision (second pass, Brian: "more closely resemble the refrence photo. Specifically the icons in the top left and right and the rusty look to the border"):** the corners now hold the mockup's signs: a big amber biohazard with a tiny caption and four tiny lines beside it on the left, and two filled amber warning triangles (a biohazard glyph and a !, cut out of the sign) with two tiny lines under them on the right (`look.corner_left`, `look.corner_right`). The tiny lines are placeholder flavour like the mockup's, not story text. The frame is rustier: more rust on smoother, grainier metal, rust eating into the glass from each corner and flaking along its edge, a worn rim on the outside, a bolt in each corner of the glass, no rivets along the frame, and a dim steel inner line in place of the green one. The new weathering keys in `data/ui.json grunge.settings` default to 0 in `shaders/ui_grunge_frame.gdshader`, so the hub, title and other frames look as before. **Why:** Brian's words. **Alternatives:** a painted frame texture (an asset to make and license; would not recolour with the palettes).

## 2026-12-16: Enemy bodies stay until the next floor (Brian's ask)

- **Decision:** a killed enemy's body (`EnemyCorpse`) no longer frees itself after its death clip. It plays the clip as before (snapshots while it falls, the Drifter's death_blast at 30%), then lies still in its last pose until the floor changes (`Events.floor_transition_started`, which both the stairs and the instant floor change send). **Why:** Brian: "When a enemy dies, have there body stay there till you move onto the next floor." Director-spawned enemies live outside the Level, so their bodies would outlive a freed floor; the signal clears both kinds. **Alternatives:** let the floor's free take placed bodies only (spawned ones would leak onto the next floor).
- **Decision:** a body stays visible to the lidar as before: each later pulse that reaches it in line of sight (world layer only) repaints it as red ENEMY points when the wave arrives, `corpse.rescan_points_mult` x the enemy's `death_burst_points`, for that pulse's dot lifetime. The surface is sampled once when the body settles and reused, so a repaint is one write of about 60 points per scan, never per frame. Bodies have no collision, so they never block rays, bullets or movement. **Why:** "you only see what you scan"; red matches how the body already reads while falling. **Alternatives:** a collision body the pulse rays hit (would block shots and walls behind it); a new point colour for the dead (open question).
- **Decision:** at most `corpse.max_bodies` = 40 bodies stay in a run scene; past that the oldest goes first. **Why:** each body keeps a copy of its model; a floor has far fewer kills than 40, so the cap only bites in surges and swarms. **Alternatives:** no cap.

## 2026-12-15: Map memory (Brian's task list: "3rd map memory")

- **Decision:** a room is identified by its floor id and its room node name (`RoomModule` under `Rooms`), saved in
  `meta.json` as `map_memory: {floor_id: [room, ...]}` and capped at `max_rooms`. **Why:** floors are hand-built
  scenes, so node names are stable across runs and need no extra ids. **Alternatives:** a hash of the room's position
  (breaks when a room moves); a grid of scanned cells (bigger save, more detail than "a room you've been in").
- **Decision:** a room counts as scanned when a pulse starts inside it during a run (`Events.scan_started`). The save
  is written to meta at once and saved with the run's end (and on pause). **Why:** cheap and clear; the passive sweep
  and decoys don't count. **Alternatives:** every room the wave reaches (open question).
- **Decision:** remembered rooms show only on later runs: the floor takes a snapshot of the save when it loads.
  **Why:** the design says "on later visits"; drawing rooms the moment you scan them would duplicate the live dots.
  **Alternatives:** show this run's rooms too.
- **Decision:** the look is flat dotted strips along the room's wall footprints (wall kit pieces' collision shapes,
  lintels skipped so doorways stay open), on the seen render layer, faint (`strength` 0.55), and the dots shrink to
  nothing between 6 m and 16 m from the player. The minimap mirrors the same mesh as a solid faint line. Colour
  `memory_color` follows the sensor palettes. **Why:** Brian removed green clutter around the player; a fade by
  distance keeps the screen dark and still gives a hint of the layout near you. One mesh per floor, no per-frame
  GDScript loops. **Alternatives:** full-height wall outlines (clutter); minimap only (less "the world remembers");
  ghost points written into the point cloud (would eat its ring buffer).

## 2026-12-15: Map memory on the minimap only (Brian: "only be able to see areas you've scanned permanently on the mini map. And not a dotted outline the ground")

- **Decision:** map memory draws nothing in the game view. Every room scanned on a floor, in this run or an earlier one,
  stays on the minimap as a faint solid wall line in `memory_color`; the mesh is rebuilt when a new room is kept, so it
  shows at once. `show_in_world`, the dots and the distance fade are gone from `data/map_memory.json` and the shader.
  **Why:** Brian's change. **Alternatives:** keep the dotted floor lines as an option (he asked for none); keep the
  real scanned dots on the map (needs an accumulation texture; open question).

## 2026-12-16: Hand flares for every character (Brian's task list: "4th flares")

- **Decision:** flares are a carried item like decoys: every character starts a run with 1, carries up to 3, finds more as a rare spawn-fill and kill drop (`data/drops.json` weight 1) and keeps them between floors (`RunSave`). Thrown with `throw_flare` (F, D-pad down) along the aim. **Why:** docs/03 says light is rare and docs/05 says flares show the Sponge; a small cap keeps each throw a choice. **Alternatives:** crafting from scrap at workbenches (workbenches don't exist yet, open question); flares as a timed power-up.
- **Decision:** a flare flies a low arc (`throw_speed_mps`, `arc_height_m`) to `throw_m` or `wall_margin_m` short of the first wall, and lights nothing until it lands (`lit_in_flight` false). Then it burns `lifetime_s` 6: a silent light ring of `radius_m` 8 every 0.5 s (paints, tags enemies, shows the Sponge, nobody hears it) and a sputtering sodium lit moment (`fx.json lit.hand_flare`, #ff4a2a, dropouts like a failing bulb). The landing is a small noise (4 m). **Why:** smaller and shorter than Okafor's Flare gun (12 m, 8 s) so his kit stays special; the landing noise gives a cost without making the light itself loud. **Alternatives:** a light that also burns in flight (switch kept; not tested in play); a silent landing.
- **Decision:** `Flare` (Okafor's) gained `setup_from(file, key, emitter_name)`; `HandFlare` extends it with the throw, a speck in flight and sounds, and uses its own emitter name `HandFlareLight` so it gets its own lit kind. **Why:** reuse the burn and the silent scan instead of a copy. **Alternatives:** a new class from scratch.
- **Decision:** four placeholder sounds (`pickup_flare`, `flare_throw`, `flare_land`, `flare_burn` loop) synthesized by `tools/gen_sfx.py`. **Why:** the brief asked for sounds hooked into `data/audio.json`; same pipeline as the other placeholders; stored as plain git files, not LFS (`.gitattributes` exception), because cloud sessions can't reach lfs.github.com.

## 2026-12-16: The settings rust on every metal border (Brian: "Make the rest of the metal borders in different areas of the game like the border for the settings.")

- **Decision:** the weathering keys of `grunge.settings` (rust 0.62, corner rust in the glass, edge flaking, worn rim,
  glass bolts, grain, no rivets) move into `grunge.frame`, so every `UiTheme.panel()` frame (loadout, act cleared card,
  ending, death summary) wears them; `grunge.plate` (upgrade cards, filled loadout slots) gets the same look scaled to
  its thin rim (corner rust reach 42 px, bolts 2.6 px). `grunge.settings` now lists only its own differences (no drips,
  fainter code). **Why:** Brian's ask; one look in one place, and the settings frame stays exactly as he approved it.
- **Decision:** the XENO logo on the title gets its own `grunge.logo` style that restores the older riveted frame, and
  the button plates and in-run HUD plates read their own `rust_amount` (`grunge.buttons`, `grunge.hud`) so they stay
  as they were. Slime drips stay on the panels that had them. **Why:** the brief kept the logo unchanged; buttons are
  not borders and the settings buttons were approved as they are; the HUD plates are thin green glass over the point
  cloud, not metal, and heavier rust there would cost readability. The hub panels (`UiTerminalPanel`) are clean green
  glass, not metal, and stay as approved. **Alternatives:** drop the drips everywhere to match the settings frame
  exactly; rust the HUD plates and hub panels too (both offered to Brian).


## 2026-12-17: A closer camera and a slower, tactical gait (Brian: "make the game scarier and more tactical ... zoom in the camera a little ... make the character movement slower")

- **Decision:** camera in a little: adaptive `camera_adaptive_distance_m` 12 to 10.5, fixed `camera_distance_m` 34
  to 30 (`data/view.json`). **Why:** rooms fill more of the screen, so maps feel bigger and less is seen at once.
  **Alternatives:** narrower FOV (flattens the steep view); a bigger cut (less warning before contact).
- **Decision:** `move_speed_mps` is now a careful walk, about 24% slower (WARDEN-7 4.5 to 3.4, Ines 5.4 to 4.1,
  Okafor 4.9 to 3.7, Subject 9 5.2 to 3.9), acceleration and deceleration about halved (weight), turn 900 to 720
  deg/s. A new **sprint** action (Ctrl / L3, rebindable) runs at x1.35 (about the old speeds), but steps are heard
  within `sprint_noise_radius_m` and play 4 dB louder. Holding fire or the focus beam slows you to x0.7 and stops a
  sprint. **Why:** slowness becomes a choice (quiet walk or loud run), which fits pillar 1 (every advantage is a risk);
  aim-slow makes stopping to shoot a decision. **Alternatives:** slower speed only, no sprint (enemies would need
  slowing too, and escapes would rest on the dodge alone); sprint stamina.
- **Decision:** enemy speeds unchanged. `test_player_gait` checks the ratios: a Drifter is slower than every walk, and
  every regular enemy is slower than every sprint (Act 1, no heat). A Stalker (4.2) now outpaces a walk but not a run.
- **Decision:** the rig plays the walk clip below 4.3 m/s (`run_above_mps` 2.8 to 4.3), so walking looks like a
  walk; the run clip is for sprinting. Vignette tighter (strength 0.55 to 0.65, radius 0.78 to 0.72).

## 2026-12-17: Camera in again, to 7.5 m

- **Decision:** `camera_adaptive_distance_m` 10.5 to 7.5 and the fixed `camera_distance_m` 30 to 21.5 (same ratio).
- **Why:** Brian: "Zoom it in slighty more maybe to 7.5". Rooms fill the screen and feel bigger.
- **Cost:** the screen now shows about 7 m to each side while the pulse reaches 30 m, so most tagged enemies show only as edge arrows. Ghost labels show only on screen, so `test_lidar_ghosts` starts its Drifter 5 m away; `test_player` reads the camera height from data.
- **Alternatives:** 9 m (middle ground); raise `camera_zoom_max` so threats pull the camera out more.

## 2026-12-17: Walk and sprint halved

- **Decision:** `move_speed_mps` halved for every character: WARDEN-7 3.4 to 1.7, Ines 4.1 to 2.05, Okafor 3.7 to 1.85, Subject 9 3.9 to 1.95. Sprint (x1.35 of walk) halves with it: 2.3 to 2.8 m/s. Acceleration, dodge and enemy speeds unchanged.
- **Why:** Brian: "Cut the walking speed and running speed in half".
- **Cost:** Stalker (4.2), Swarm (3.6) and Mimic (2.8) now outrun every sprint; act 1, 2 and 4 bosses (2.6, 3.2, 2.2) outrun most. `test_player_gait` now checks only the slow enemies (Drifter, Listener, Sponge) against sprint. The sprint plays the walk clip at its top rate.
- **Alternatives:** slow those enemies by the same half; slow them part way; keep them faster as a threat you must fight, not flee.

## 2026-12-17: Fast enemies slowed to the new pace

- **Decision:** Stalker 4.2 to 2.1, Mimic 2.8 to 1.4, act 1 boss 2.6 to 1.3, act 2 boss 3.2 to 1.6, act 4 boss 2.2 to 1.1 (halved); Swarm 3.6 to 2.4 (a third slower). Drifter, Listener, Sponge, the act 3 boss, lunges and charges unchanged.
- **Why:** Brian: "Merge and slow just the enimes listed but only slow the swarm by 33%".
- **Result:** every sprint outruns the Stalker and Mimic; the Swarm (2.4) still outruns WARDEN-7's sprint (2.3) but not the others'; the act 3 boss (1.8) outpaces WARDEN-7's walk (1.7).
- **Alternatives:** halve the Swarm too; leave enemies as they were.


## 2026-12-17: Crosshair cursor in place of the aim line and the floor grid

- **Decision:** the green floor grid draws no lines (`view.json floor_grid_visible` false; the plane stays as the black floor so the stairwell hole and what sits below the floor behave as before). The orange aim line (`Player/Pivot/AimLine`) is deleted. In a run the mouse cursor is a rusty hazard-yellow crosshair after Brian's reference (`docs/references/cursor-reference.jpg`), 64 px with its hotspot in the centre (`Crosshair`, `data/ui.json crosshair`, art from `tools/gen_cursor.py`). With the right stick the mouse hides and the same art sits on the HUD 5 m along the aim. The normal arrow returns whenever the game is paused (pause menu, upgrade pick, loadout) or the player is dead.
- **Why:** Brian: "Remove the green grid, and remove the weopons laser showing you where your aiming. Instead replace the cursor with a custom one. Use the reference photo for the design of the cursor."
- **How:** a hardware cursor (`Input.set_custom_mouse_cursor`) so it never lags the mouse; the art is the reference simplified for 64 px (bold rust and steel chips, a black ink edge so it reads on black and on bright points, see-through middle; the fine dashed ring only from 96 px up).
- **Cost:** the floor no longer shows motion when nothing is scanned; the gamepad reticle sits at a fixed 5 m, not on the target.
- **Alternatives:** a software cursor drawn by the HUD for both mouse and pad (one frame of lag); the crosshair in the menus too; keep a faint grid; put the pad reticle on the nearest enemy in line (aim assist).


## 2026-12-17: Three horror kill sounds per enemy, three shots per gun

- **Decision:** every enemy type (the 6 enemies and 4 bosses) gets three death cries of its own and each character's gun three shots of its own, synthesized by `tools/gen_combat_sfx.py`. A `SoundSet` (an `AudioStreamRandomizer` in no-repeat mode, one per type or weapon, shared) picks one per kill or shot. The death cries play at pitch 1.0 (a boss's `base_pitch` only re-pitched borrowed placeholders). Each gun has its own `sound_volume_db`; the Swarm's death cry drops from -4 to -8 dB, since its new sound is louder and Swarms die in groups. The pump shotgun's rack is part of each shot sound. The old single cries and `gunshot.wav` stay as fallbacks for anything without a set.
- **Why:** Brian: "update the sounds for the killing of enimies. Have them sound more like a horror game and each enimy type should have a set of 3 unique sounds. Update the gun sounds to better match the weopens each charcter uses." He prefers free public assets; opengameart.org and freesound.org were blocked from the build machine, so the sounds are our own synthesis (CC0) and any of them can be swapped for a CC0 or CC-BY file of the same name.
- **Alternatives:** public CC0 packs (blocked here); one sound per type with random pitch only; a separate pump sound timed to the fire rate.

## 2026-12-17: Camera zoom setting, and sprint on Shift, dodge on C

- **Decision:** a CAMERA ZOOM slider on the settings GAME tab (`camera_zoom`, saved in `user://settings.json`). It divides the camera's distance: 100% (default) = as built (adaptive 7.5 m, fixed 21.5 m), 80% = farthest (adaptive 9.4 m), 120% = closest (adaptive 6.25 m). Room, threat, boss, pulse, zone and death-cam zooms still multiply on top. Keyboard defaults: sprint Ctrl to Shift, dodge Shift to C; gamepad unchanged (sprint L3, dodge B).
- **Why:** Brian: "add a options in the settings to zoom in the camera in or out. Keep the default as what its currently set to. Dont allow the camera to be moved to game breaking distances." and "make the default sprint button shift and dodge c".
- **The ends:** closest keeps the whole 6 m passive sweep ring (`pulse.json passive_sweep_radius_m`) on screen above the player (6.06 m at 120%; 125% gave 5.8 m and was cut). Farthest keeps the screen inside the 10 m `enemies.json director.spawn_min_distance_m` (9.1 m up, 9.5 m to the side at 80%), so enemies never spawn in view and the view stays far inside the 30 m pulse. `test_camera_zoom` checks both against the data, so a tuning change that breaks them fails the suite.
- **Cost:** in corridors the adaptive zoom (0.95) and tight spaces (0.85) push in further, so at 120% a corridor shows about 5.3 m above the player. Shift + Tab while sprinting also toggles the sweep (as Ctrl + Tab did).
- **Alternatives:** wider ends (70% to 140%); a few fixed steps instead of a slider; mouse-wheel zoom in runs.

## 2026-12-17: Crosshair turns and is see-through

- **Decision:** the crosshair is three layers (`tools/gen_cursor.py`: `crosshair_<size>_ring|plates|centre.png`). The yellow centre stays still, the grey bolted steel ring turns clockwise (40°/s) and the yellow plates and arcs turn the other way (25°/s). The centre is drawn at 85% opacity and the turning parts at 60%, so the aim point stays easiest to read (`data/ui.json crosshair`). It is now drawn on the HUD for the mouse too, with the OS pointer hidden in runs; the arrow still comes back when paused or dead.
- **Why:** Brian: "Make the crosshair semi transparents and a rotating animation. Keep the yellow center part of the crosshair locked. Then the outer grey parts rotating in one direction, and the outer yellow parts rotating in another."
- **Cost:** an OS (hardware) cursor can't turn or fade smoothly, so the mouse crosshair is now a HUD sprite that follows the mouse each frame; it can trail the real mouse by about a frame. It also scales with the window (64 px at the 1920x1080 base size).
- **Alternatives:** keep the hardware cursor and swap in pre-turned frames (choppy turning, and Windows rebuilds the cursor each swap); one opacity for every layer; faster or slower turning.

## 2026-12-17: Crosshair opacity setting

- **Decision:** a CROSSHAIR slider on the settings ACCESS tab (`crosshair_opacity`, 20% to 100%, step 5%) multiplies both crosshair opacities from `data/ui.json` (centre 0.85, outer 0.6). Default 85%, so the centre now shows at about 72% and the turning parts at about 51%. It applies at once.
- **Why:** Brian: "Add an option in the settings for the crosshair transparency. And make the default vaule slightly lower than it currently is".
- **Alternatives:** two sliders (centre and outer); put it on the GAME tab (the camera zoom slider landed there at the same time); a lower floor than 20%, which can lose the crosshair in the dark.


## 2026-12-17: The foreman sleeps until you enter his room, then the room locks until he dies

- **Decision:** on Act 1's boss floor a `BossArena` (`scripts/levels/boss_arena.gd`, `data/levels.json boss_arena`) holds THE FOREMAN asleep and unhurtable (no wake by distance, gunfire, pulse, focus beam or EMP) until the player is 2 m inside his room (`Arena`). Then a shutter (`ArenaDoor`) slams up in each of the room's two open doorways with a slam sound and a camera shake, and he wakes 0.9 s later. When he dies the shutters sink back into the floor with an opening sound. The shutters are in group `door`, so the lidar paints them amber like the locked exit.
- **Why:** Brian: "I want the foreman to not activate until your in the room he spawns in. When you enter that room you should be locked inside until you defeat him."
- **How:** the shutters are built at runtime from the room's open sockets, outside the navigation bake; the seal waits until the player is well inside so no shutter rises into them. Sounds are generated (`tools/gen_door_sfx.py`, CC0) and stored as plain git files.
- **Alternatives:** wake him on entry but leave the doors open; let shots from the corridor wake or hurt him; seal on the doorway line itself; lock the arena on the Act 2 to 4 boss floors too (Brian, Dec 17: "Just the foreman").


## 2026-12-17: WARDEN-7 moves with baked Mixamo clips through an AnimationTree

- **Decision:** Brian's free Mixamo clips are retargeted onto WARDEN-7's own rig and baked into one compressed AnimationLibrary (`assets/models/characters/warden_7_mixamo.tres`, 433 KB, plain git file). A `LocomotionTree` plays them: 8-way walk and run blend spaces (synced), starts, stops, turns in place, dodge, upper-body hits, deaths. The rifle stance (`clips2/Rifle_Idle.fbx`) is his pose on the title and hub. See `docs/mixamo-motion.md`.
- **Why:** Brian asked for Last of Us-style movement with no Meshy credits, from the clips he downloaded, keeping his model and textures, the rifle hold and the arm IK.
- **How:** clip speed is matched with the playback rate, not by warping the stride (warping made the feet slide more). The sprint (2.3 to 2.8 m/s) plays the run clips at about half speed; the sprint clips were further from that speed. SkinnedPose's torso twist is 32 degrees for the rifle pack clips and 46 for the stance (the pack's clips already turn the torso), and the head lifts 20 degrees while running, so nothing of him enters the rifle. Each transition is asked for its first input at setup (an AnimationNodeTransition plays nothing until it is).
- **Alternatives:** the sprint clips at 1.5x speed; stride warping; root motion driving the player (the game's movement stays code-driven); keeping the Meshy clips.
- **Licence:** Mixamo is royalty-free for use in a game but is not MIT, CC0 or CC-BY, so this is an exception to CLAUDE.md rule 7, logged in `docs/asset-licences.md` and `docs/open-questions.md`. Only baked motion is committed, never the FBX files.

## 2026-12-17: WARDEN-7's speeds come from his Mixamo clips

- **Decision:** WARDEN-7 walks at 2.0 m/s (was 1.7) and sprints at 5.5 m/s (`sprint_speed_mult` 2.75, was 2.3 m/s at 1.35), so the walk clips play at about 0.91 rate and the run clips at 1.0. Each direction's clip speed (`walk_mps`, `run_mps` in `data/models.json`) was calibrated in game to where `test_foot_slide`'s planted feet slide least: the bake's own numbers were low for walk fr and bl (1.8 to 2.3) and run fl (4.8 to 5.4). `run_above_mps` moved from 2.2 to 3.2 so a +25% walk upgrade still plays the walk clips. `test_foot_slide` now also fails when the walk or sprint drifts more than 10% from the clips.
- **Why:** Brian: "Find a way to fix the code so it can line up with the animations. Don't worry about overwritten previous prompts work. We can scale the map as needed later on if the speed is too much." This overrides the Dec 17 halving for WARDEN-7 only.
- **Alternatives:** per-direction speeds from the clips (the backward run would be faster than the forward one); slower jog clips; walk at the clips' 2.2 (Ines, at 2.05, would then be slower than him, against her tuning).
- **Open:** enemy and map scale against the 5.5 m/s sprint, Ines's speeds, the `run_fl` slide, aim slow (`docs/open-questions.md`).


## 2026-12-17: Emote wheel with six Mixamo dances on WARDEN-7

- **Decision:** an emote wheel after Brian's reference picture (`docs/references/emote-wheel-reference.jpg`): a round rusty plate with hazard stripes, six slots (BACKFLIP, FLAIR, THRILLER, THE ROBOT, THE SALSA, TWERK, clockwise from top left), a gear hub with the radiation sign, the lit slot amber with brackets and "LEFT CLICK TO ACTIVATE". `emote_wheel` (V, right stick click; rebindable in CONTROLS) opens it over the running game and closes it again; a left click (or the right stick and fire) plays the slot's dance. The whole wheel is 88% opaque and dims the game 35% (`data/emotes.json wheel`). (First version: a canvas shader plus our own stick figures; replaced the same day, see below.)
- **Motion:** Brian's six Mixamo FBX clips (on the Y Bot) are baked to plain-text `EmoteClip` resources (`tools/godot/emote_bake.gd`, 30 fps, 22 body bones, ~1.4 MB in all, not LFS) and retargeted at load onto WARDEN-7's own skeleton (`EmoteRetarget`). Only motion comes in; WARDEN-7's model and textures don't change.
- **Defaults chosen (Brian can change):** the game keeps running while the wheel is open (no pause); the mouse pointer shows and the crosshair hides; aiming and firing stop while it is open, and the click that picks doesn't fire. Dances loop until cancelled except the backflip, which plays once. Moving, firing, the beam, pulse, ability, dodge, reload, decoy, flare or a hit stops a dance. The weapon hides while a dance plays. Run only (the hub has no walking WARDEN-7).
- **Hook:** `CharacterRig.play_clip()` / `stop_action()` play a clip as a one-shot action. Since the Mixamo movement landed (same day), WARDEN-7's dances play in `LocomotionTree`'s full-body act slot (`play_clip` / `stop_clip`, the slot the deaths use), blending over `act_blend_s`, with the leg twist and lean settling while one plays; models without a tree still use their AnimationPlayer. `CharacterRig.clip_mixer()` is where `EmotePlayer` adds its clips.
- **Why:** Brian's ask and picture; baking to text keeps the motion small and pushable while LFS pushes are blocked; retargeting at load keeps one clip working on any Mixamo-rigged model.
- **Alternatives:** import the FBX files themselves (about 85 MB with the Y Bot mesh, LFS); a 2D wheel texture painted outside the engine; pause the game while open (Brian asked for the game to keep showing behind it).

## 2026-12-17: Emote wheel drawn from Brian's reference picture itself

- **Decision:** after Brian's "Not yet get it to look more closely to the reference image. It also doesn't need to be made a 3d object", the wheel is a flat picture made from his reference image's own art. `tools/gen_emote_wheel_art.py` cuts it into `assets/ui/emote_wheel/plate.webp` (the metal with the names and figures removed, the lit slot replaced by an unlit one) and `figures.webp` (the six white figures with their glow), plus `layout.json` (each figure's box). The game draws the plate with `shaders/emote_wheel.gdshader`, which turns the hovered slot amber (the plate's brightness times `lit_tint`, fitted on the reference's lit slot, with an edge glow), then the figures, then the names, title, brackets, LEFT CLICK TO ACTIVATE and the key hints as live text in DejaVu Sans Bold, squeezed and placed where the reference has them (`data/emotes.json`). Any slot can light up; the keys shown follow the player's bindings.
- **Why:** Brian asked for it to look like the reference, and his picture is the closest match there is. Keeping names and hints as live text lets the slot that lights up, the pick button and the close key change.
- **Changes from the reference:** the bottom hint reads "[V] CLOSE [LEFT CLICK] PLAY" (his ask: the same key opens and closes, no hold) instead of "[Q] CLOSE HOLD [V] TO OPEN". The art is 1024 px from a 724 px crop of a 1344 x 756 picture, so it is a little soft at 4K.
- **Alternatives:** redraw the art by hand or in Blender (slower, and further from the picture); keep the shader-drawn wheel (Brian said it wasn't close enough); bake the names into the picture (then only FLAIR could light up).

## 2026-12-17: No map memory lines on the minimap (Brian: "update the mini map to not show the faint green lines only the lidar scans")

- **Decision:** `data/map_memory.json show_on_minimap` is now false. The minimap draws only the live lidar dots, the player arrow and the objective marker; the faint green wall lines of remembered rooms are gone. Rooms you scan are still recorded in the save, so the lines can come back by setting the flag true. The game view is unchanged.
- **Why:** Brian's change.
- **Alternatives:** keep the lines but fainter; keep the real scanned dots on the map permanently instead (needs an accumulation texture per floor; open question).

## 2026-12-16: Ines Varga's skinned Meshy model and the Meshy nail gun (agent/ines-model)

- **Decision:** Ines wears her Meshy model (`char_ines_varga_meshy.glb`, `characters.ines_varga.use_skinned` true) in place of the code-built placeholder, which stays as the fallback (use_skinned false), as WARDEN-7's does. She plays the file's own Idle, Walking, Running and Death (`skinned.anims`), stands 1.8 m, and keeps her handheld scanner in the left hand (`left_hand: scanner`); the right hand holds the nail gun's pistol grip through SkinnedPose. **Why:** the brief asked for her model in place of the placeholder; the skinned path already supports a scanner hand, so it is data only. **Alternatives:** a two-handed hold like WARDEN-7's (it would drop the scanner, a design change).
- **Decision:** the clips the other characters use and her file lacked (Walk_Back, Strafe_Left, Strafe_Right, Stairs_Down, Hit_Flinch, Beacon_Drop) are baked by `tools/blender/ines_anims.py` from her own Idle and Walking plus bone offsets, headless, posed with the nail gun parented to her right hand (`assets/source/ines/ines_nailgun_anims.blend`). The script also fixes the rig to the shared one: adds the `headfront` leaf and drops the two `Toe_End` leaves. **Why:** no Meshy credits (the brief), and the Blender MCP did not connect, so a script keeps it repeatable. **Alternatives:** Meshy animate_model / text-to-motion clips (credits); hand-keyed clips in the Blender UI.
- **Decision:** the nail gun is the Meshy `Industrial_Nailgun_Prop.glb`, prepared to 0.55 m, 2,000 tris and 1024 px (`weapons.nail_gun.use_meshy`, markers in `weapons.nail_gun.meshy`); held one-handed, not shouldered (no `butt_m`). Her stance: `mount_raise_m` 0.12, `grip_forward_m` 0.2, checked by eye with `rifle_shots.gd` pointed at `test_model_ines_skinned`. **Why:** a framing nailer is about half a metre; the lower, forward hold keeps the gun off her chest. **Alternatives:** the rifle's 0.28 m raise (the gun sat against her chest).
- **Decision:** `data/meshy.json rig.loop_clips` gains `Idle` (her idle clip's name). **Why:** the import hook loops only the listed clips.
- **Decision:** raw sources live in `assets/source/ines/` (LFS, with a `.gdignore` so Godot skips them). **Why:** the brief asked for the files in the repo; the 37 MB raw nail gun must not be imported as a game asset.

## 2026-12-16: Kit props from Meshy, shape only (Brian; generator pilot first, agent/world-art)

- **Decision:** block-out props are replaced by Meshy models for their **shape only**: no Meshy textures, no refine call. `tools/glb_to_mesh.gd` copies the mesh without materials into `assets/models/props/prop_<piece>.tres`, drawn black on render layer 2 like before, so it only shows in the lit view; the kit piece's colliders (what the pulse paints) stay as they are. *Why:* Brian's call; the lit copies paint every stand-in with the same toon shader, so a texture would never be seen, and an untextured preview costs 10 credits instead of 20. *Alternatives:* refine with a Meshy texture (unused in game, costs more); keep the Blender placeholders.
- **Decision:** one pilot first, the generator (`kit_generator`): Meshy text to 3D preview, meshy-t3-preview, triangles, 2,000 target (task `01a28008-afa2-7540-8707-c04b01c19f9d`, 10 credits), prepared with `meshy_prepare.py --category prop --origin-bottom --height-m 2.6`, swapped in through `tools/model_swaps.json` with `yaw_deg` -90 (radiator at +X, alternator and exhaust stack at -X, as the colliders). It scales to 3.6 x 2.34 x 1.53 m, inside the 3.6 x 2.6 x 1.8 m collider box. Lit-view before and after: `docs/playtest/world-art/generator_before.png`, `generator_after.png`. Other props wait for a look at the pilot. *Why:* check the look and the pipeline on one prop before spending credits on the rest. *Alternative:* do every prop at once.

## 2026-12-16: Meshy shapes for the rest of the kit props (Brian, after the generator pilot; agent/world-art)

- **Decision:** 13 more Meshy text-to-3D previews (meshy-t3-preview, triangles, 2,000 target, untextured, 10 credits each), made with the pilot's pipeline: the art-direction base prompt after each subject line, `meshy_prepare.py --category prop --origin-bottom --height-m <collider height>`, swapped in through `tools/model_swaps.json`. Eleven replace kit pieces (`boulder`, `stalagmite`, `bunk`, `lockers`, `table`, `lab_bench`, `server_racks`, `lidar_rig`, `water_tank`, `pump`, `crew_body`); two body variants (`crew_body_quarters`, `crew_body_survey`) are GLBs only until a later task builds their kit pieces, since swap mode needs a kit scene. `specimen_tank` skipped (placed nowhere). Colliders unchanged. *Why:* Brian approved the batch after the pilot. *Alternatives:* keep the Blender placeholders; texture them (never seen in game).
- **Decision:** `glb_to_mesh.gd` fits the collider height as well as the footprint (smallest of the three ratios). *Why:* tall-slim models (water tank, stalagmite) fitted only by footprint came out taller than their colliders; the pulse paints colliders, so the drawn model must stay inside them. *Alternative:* per-entry scale in `model_swaps.json`. Cost: models whose proportions differ from the colliders read small inside them (lockers 1.29 of 2.0 m tall, water tank 1.9 of 3.6 m wide, lidar rig 0.97 of 1.63 m tall); see `docs/tasks.md`.
- **Decision:** Meshy makes people upright (standing, squatting, crouched) even when asked for a body on the floor, so `tools/blender/meshy_pose_fix.py` tips them over (back, face-down, side) and scales their height alone so they lie inside the 0.34 m crew_body collider at full length (1.59 m). The same script pairs Meshy's single server rack into the two racks the colliders hold. *Why:* the camera looks down, so a flattened body still reads; no extra credits. *Alternatives:* more Meshy tries (one redo for crew_body came out upright too); image to 3D from a lying-pose picture.
- **Decision:** one redo, `crew_body` (first try squatted, too tall for a body on the floor); 140 credits in all. *Why:* the brief allows one redo per model when the shape is clearly wrong.

## 2026-12-16: Crew body variants and logs on a rare body (Brian: "Just the bodies but very few should have logs on them that add to the story, similar to something like Dark Souls"; agent/world-art)

- **Decision:** the two body variants become kit pieces, `crew_body_quarters` (face-down, coverall; `yaw_deg` 90) and `crew_body_survey` (curled on its side, lab coat; `yaw_deg` 0), with `crew_body`'s collider (same `crew_body_parts()` in `tools/gen_kit.py`). The yaws are the ones that let the model fill the collider (scale 1.00 and 0.95; the other quarter gave 0.63). *Why:* same pulse silhouette and lane rules as the existing body; only the lit look differs. *Alternatives:* colliders shaped to each pose (the pulse would read three bodies differently, and every floor's lanes would need checking again).
- **Decision:** each act's body is data: `data/levels.json dressing.bodies` (pump halls `crew_body`, crew quarters `crew_body_quarters`, survey labs `crew_body_survey`, cavern all three in turn from a floor-seeded start) and `dressing.max_bodies_per_floor` (2, moved out of `gen_dressing.py`). The body slot in each act's free list is filled from that list without drawing a random number, so only the body pieces changed on the regenerated floors. *Why:* the brief asked for the mapping in data; keeping the random stream leaves every other prop where it was. *Alternatives:* a separate free list per act with the body piece named in Python.
- **Decision:** a log on a body is a new `found` kind, `"body:<kit piece>"` (`data/story.json`), so pump bodies carry pump workers' logs, quarters bodies residents' logs, survey bodies technicians' logs. When a run enters a floor, `BodyLogTracker` (a Player child, like `CharacterUnlockTracker`) rolls each crew body: under `body_logs.chance` (0.1) and while fewer than `body_logs.per_run_cap` (1) bodies have carried one this run, the body carries the first unfound log of its piece, as the `body_log` pickup (kind `keepsake`, `data/pickups.json`) lying 0.8 m off its side. Taking it calls `GameState.record_body_log`: the log joins `meta.logs_found` and the run's logs (`Events.story_log_found`), and the hub's comms room decodes it like the rest. *Why:* reuses the pickup flow (painted in the pickup colour with a name label, collected by walking over it) and the logs' found/read rules; nothing new in the HUD or the hub. *Alternatives:* an interact point on the body (hold to read; more code, and it would make every body look interactive); a scan of the body finds the log (the player could find it without going near, and the pulse rule is the game's main risk).
- **Decision:** the cap counts bodies that carried a log, not logs taken: a log left on a floor is gone for the run (it can come back on a later run, since it is still unfound). The count is kept in `GameState.run_body_logs` and in a paused run's save. `HubRules.find_logs` never finds a `body:` log by trigger. *Why:* keeps logs rare (Dark Souls: you can miss them); one counter. *Alternatives:* cap on logs taken (a missed log would reappear on the next floor).

## 2026-12-17: Hand-dressed cave rooms and corridors, cavern bodies (agent/world-art)

- **Decision:** cave rooms are dressed from authored placements in data, not random fill: `data/levels.json dressing.cave.templates` holds, per cave room kind, 2 to 4 variants (small 3, medium 4, large 2, corridor 3, junction 2), each a list of kit pieces against a wall (`wall`, `along`) or free-standing (`at`, `yaw`). A floor takes a kind's variants in turn from a floor-seeded start, so the five or six cave mediums on a floor don't repeat side by side. Only existing kit pieces: stalagmite, boulder, crate, lidar rig, the crew bodies. *Why:* the brief asked for deliberate placements; with the 1.8 m lane, random tries almost never fit among the cave rocks (corridors had none, mediums 1 or 2). *Alternatives:* higher random density (still nothing fits); placement rules in Python (the data stays tunable without code).
- **Decision:** every authored placement goes through the generator's own checks (lane, spawns, doorways, not hiding another prop); one that fails stops `tools/gen_dressing.py` with the entry and the reason. *Why:* hand placements must not quietly break the rules `test_level_dressing` relies on. *Alternative:* skip a failing entry (a room could go bare unseen).
- **Decision:** two rule refinements for caves only. (1) Cave walls are measured cell by cell (lining rocks 0.96 m, a doorway's rocks 0.6 m, an alcove's bare wall 0.2 m) instead of the lining depth along the whole side. (2) A hand-placed rock piece joins what it touches into one cluster, so a later rock may touch the cluster at more than one point; it still never bridges two separate obstacles. *Why:* (1) is the true depth and lets pieces stand next to doorways; (2) lets stalagmites group on a boulder without closing a lane. Station rooms and their random dressing are unchanged (only the cavern scenes and `room_cave_corridor` regenerated differently).
- **Decision:** corridor alcoves, `dressing.cave.alcoves`: `tools/gen_rooms.py` leaves the lining rocks off the corridor's two west wall cells opposite its east socket (rocks still drawn from the random stream, so every other rock stays put), and the corridor templates stand their pieces there. *Why:* the corridor is 4 m wide; with lining rocks on both sides no piece leaves 1.8 m. *Alternatives:* a narrower lane in corridors (the rule exists so enemies pass); no corridor dressing.
- **Decision:** the body slot (`piece: "body"`, with an `else` placement once the floor has its 2 bodies) sits against walls in small rooms, corridors and large rooms; every cavern floor now places its 2 bodies (all three pieces in turn). Mediums and junctions take only stalagmite and boulder clusters on their boulders: their corners hold the station's crates, barrels, spawns and pickups. *Why:* the brief's cave body gap; a body needs a wall and a lane. *Alternative:* move the medium's leftover props to free a wall (changes spawns the floors use; open in `docs/tasks.md`).
- **Decision:** `BodyLogTracker` skips placing logs when the tree has no current scene, and `tools/godot/camera_shot.gd` takes `player=X,Z`. *Why:* the first cavern shot crashed in the tracker (a tool adds the run scene to the root itself, so `current_scene` is null; in game it is set); the option frames a room for the render check.

## 2026-12-18: The Mimic becomes a vending machine spider (Brian's Meshy models; claude/project-thread-yozqg3)

- **Decision:** the Mimic draws Brian's Meshy vending machine with four spider legs (`enemy_mimic_meshy`), and the old Blender locker Mimic stays as the fallback (`models.mimic.use_meshy`). *Why:* Brian asked for it to be animated with spider-like motion. *Alternatives:* remake the locker Mimic from the Meshy lockers (the open question this replaces).
- **Decision:** the clips are keyed in Blender by a script (`tools/blender/mimic_vending_anims.py`): leg IK with diagonal-pair gait, baked to keys, plus two new maw hinge bones weighted to the split front window. *Why:* Meshy's rig has no maw and its own walk slid the feet; a script can be re-run on a new export. *Alternatives:* Meshy text-to-motion (humanoid only), hand keys in the Blender editor (not possible headless).
- **Decision:** 15 clips (list in `docs/mimic-animation.md`); new animator states play `disguise`, `reveal`, `fold`, `search`, `turn_left`/`turn_right` and `recover` when a model has them; attack and flinch variants through `clip_mix`, a side-flip death through `corpse.death_variants`. *Why:* Brian asked for every movement, attack and hit reaction. *Alternatives:* only the four clips the game already played.
- **Decision:** while disguised the animator shows Brian's second model (an intact vending machine) as a prop and hides the spider; the prop is a sibling of the model so the lidar shell ignores it. *Why:* it was sent right after the first model with the name `vending-machine-before`, and the disguise should look like a plain machine. *Alternatives:* fold the spider body itself and leave it showing.
- **Decision:** the spider is scaled 0.85 (1.6 m, the collider's height) and its texture cut to 1024 px; the prop is cut to 1,899 triangles. Both GLBs and their textures are plain git files, not LFS. *Why:* the collider is 0.9 x 1.6 x 0.9 m; enemy and prop budgets in `data/meshy.json`; LFS uploads are blocked from cloud sessions. *Alternatives:* resize the collider to the model (1.9 m).

## 2026-12-18: Ines gets WARDEN-7's Mixamo clip set, a nail-gun hold and a heavy gun (feat/ines-animations)

- **Decision:** Ines plays WARDEN-7's baked clip library (36 clips) through the same `LocomotionTree`, carried onto her own bones by `tools/mixamo/retarget_library.gd` (`data/mixamo_retarget.json` -> `assets/models/characters/ines_varga_mixamo.tres`): each source bone's world-space turn from its rest pose lands on her rest pose, the hips' travel scales by hip height, her fingers follow the hand. *Why:* the Pro Rifle, Basic Shooter and 8-way packs are not on this PC (only 25 loose FBXs are in `E:\Downloads`), so a re-bake from the FBXs was not possible; both models share Meshy's Mixamo rig, so a library-to-library carry gives the same clips. *Alternatives:* re-run `tools/mixamo/bake.sh` with a manifest for her model once the packs are at hand (better: speeds measured from her own feet); keep her Blender-baked clips.
- **Decision:** her sprint is a jog: the run clips' leg swing is shortened to 0.6 (hips lifted 5%) so they fit her 2.77 m/s sprint (WARDEN-7: 5.5 m/s), and her sprint backwards plays the walk-back clips faster (a shortened reversed run slid 2+ m/s). Her speeds in `data/characters.json` are unchanged. *Why:* full-stride clips at her speed would play at 0.59 times normal (slow motion). *Alternatives:* raise her sprint multiplier (a design change, see `docs/open-questions.md`).
- **Decision:** her height is 1.70 m in `models.json` (was 1.8 while the open question's answer said 1.70). *Why:* Brian's answer of Dec 15. *Alternatives:* 1.8.
- **Decision:** the Mixamo rifle clips carry no fingers (WARDEN-7 has fists), so `SkinnedPose.setup_fingers` curls her fingers in code from `skinned.fingers` (right hand round the pistol grip with the index on the trigger, left loosely round the scanner), and a shot squeezes the trigger finger. *Why:* flat hands on a pistol grip.
- **Decision:** the nail gun fits her: `grip_forward_m` 0.2 -> 0.40, `mount_raise_m` 0.12 -> 0.0 and a wider elbow hint (1.0, -1.0, 0.0), found by `HoldClearance` (idle, walk, run and a shot: at most 8 points of wrist at the grip); its reload is one-handed (`weapons.nail_gun.reload_*`: tips muzzle up, short magazine drops 0.2 m, the shared numbers are a rifle's). *Alternatives:* WARDEN's shouldered rifle numbers (the gun has no butt).
- **Decision:** heavy gun: `WeaponWeight` (`weapons.nail_gun.weight`) rides the weapon on damped springs: droop, lag on speeding up and surge on stopping, nose trailing the aim with swing-through, a recoil impulse that settles over about 0.4-0.5 s. A weapon without the section is unchanged. *Why:* Brian asked for weight, droop and follow-through. *Alternatives:* a fixed kick curve only.
