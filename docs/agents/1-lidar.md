# Agent 1: Lidar and sensor view

State summary (2026-12-14, start of task list 1):
1. Branch `agent/lidar` merged `main` at 9b3d4e1 (contracts); the full suite passed 14 of 14 before any change.
2. Built and working: `PulseEmitter` (angle-bin ring, jitter, echoes), `PassiveSweep`, `PointCloud` ring buffer, point shaders, floor grid, sweep wedge, a fixed follow camera.
3. Not built: sensor HUD (screen space), last-seen ghosts, focus beam, colour-blind palette, aim look-ahead, pulse zoom, screen shake, physics interpolation.
4. Contracts that touch my code: `scanner_power` group in `PulseEmitter`/`FocusBeam`, `camera_shake_requested`, `fake_blip`, `on_focus_hit`, `enemy_type`/`display_name`, `disguised` group (no change needed).
5. Rules for this run: edit only my files; requests to Agent 5 and other agents go below.

## Done
- 2026-12-14 Task 1: camera look-ahead, pulse zoom-out, screen shake from `Events.camera_shake_requested`, physics interpolation; `test_lidar_camera` (33e8536)
- 2026-12-14 Task 2: sensor HUD (`scripts/ui/sensor_hud.gd`, `scenes/ui/sensor_hud.tscn`): projected range rings with metre labels, "0° FRONT" heading ticks and aim bearing, brackets on tagged contacts, edge arrows with distance for off-screen ones, fake blips; contact tracker `SensorContacts`; `test_lidar_sensor_hud` (2f2fda6)
- 2026-12-14 Task 3: last-seen ghosts (`scripts/lidar/last_seen_ghosts.gd`): a dim ring and outline where a contact's tag faded, a "NAME?" label on the sensor HUD, fading over `ghost_lifetime_s`; point type `GHOST`; `test_lidar_ghosts` (8852928)
- 2026-12-14 Task 4: `FocusBeam` (`scripts/lidar/focus_beam.gd`, `shaders/focus_beam.gdshader`): hold `focus_beam` for a 14° cone of 48 rays a frame out to 20 m, 10 %/s battery, `on_focus_hit` once per tick per enemy, name/type/distance readout on the sensor HUD; `scanner_power` interface in `PulseEmitter` and `FocusBeam`; `test_lidar_focus_beam` (8bc483c)
- 2026-12-14 Task 5: readability without colour: colour-blind palettes `red_green` and `blue_yellow` (`view.json palette`/`palettes`, `SensorPalette`), a shape per point type (walls round, enemies diamonds, pickups squares, ghosts hollow rings), enemy points blink in step, HUD markers blink in a rhythm per enemy type (`blink_rhythms`); `test_lidar_readability` (a70ae66)
- 2026-12-14 Fix (Agent 5's ruling): scanner power is per player. `PulseEmitter.scanner_power()` and `FocusBeam.scanner_power()` use the "scanner_power" child of their own parent (`PulseEmitter.find_scanner_power`), never a tree-wide lookup. `test_pulse` and `test_lidar_focus_beam` take any scanner_power child off the player's group before their battery checks; the focus-beam test's stand-in sits under the player, and a new check shows a stray scanner_power node elsewhere is ignored. Full suite 30/30. (bfcf79a)
- 2026-12-14 Checked the director's fake blips (`HorrorTools.fake_blip()`, Agent 2) reach the sensor HUD through `Events.fake_blip` as a contact marker; new check in `test_lidar_sensor_hud`.
- 2026-12-14 Task 6: ray-cost profile `test_lidar_profile` (282d909; results below). Average lidar query time is under 2 ms a frame, but wave starts peak at 3 to 6 ms. Next step proposed below, not built.
- 2026-12-14 (after merging main 9b1f019) Agent 4's request: bodies in group "door" (LockedExit) are painted as a new point type `DOOR` (4): deep amber (`view.json door_color`, one per palette), drawn as flat dashes (`door_dash_height_frac`). The pulse, the sweep and the focus beam all ask `PointCloud.surface_type()`. `test_lidar_targets`, readability pairs for doors (8a0e519)
- 2026-12-14 Agent 2's request (thin targets): every ray height now casts in its own third of its 2° bin, at a fresh random angle per pulse (`pulse.json stratify_heights`), so the ring samples 540 directions instead of 180, at the same ray count. Stalker-sized posts at 20 m: crossed on 73 % of pulses before, 100 % after; rays a pulse 37,814 vs 37,931. `test_lidar_targets` (8a0e519)
- 2026-12-14 Task 6 proposal step 1 (approved), built: slots are walked with interleaved bins, `max_bin_rays_per_frame` 540 -> 180 (each slot advances every 3rd frame, all round the ring), `max_jitter_rays_per_frame` 600 -> 150, and helper emitters (Floodlight, survey beacon) run after the player's pulse and share what is left of `shared_rays_per_frame` 400. Results in the task 6 table; new cap check in `test_lidar_profile` (8a0e519)
- 2026-12-14 Per-character pulse rules (docs/contracts.md): `PulseEmitter` applies `range_mult`, `density_mult` and `lifetime_mult` from its own parent's `pulse_rules()` at the start of each pulse (`pulse_range_m`, `pulse_jitter_per_hit`, `pulse_lifetime_s`). No method (tests, grey box, Floodlight, beacons): exactly as before. `test_lidar_pulse_rules` with a stand-in parent (13 checks).
- 2026-12-14 `tag_after_pulses` (Agent 5's ruling, 435b784), my half: `PulseEmitter` counts, per enemy, its pulses that hit it (+1 at most a pulse, by instance id, forgotten on `tree_exiting`, so per floor). Below N it calls `on_pulse_hit_untagged` if the enemy has it, otherwise and from the Nth pulse on `on_pulse_hit`. Sweep and focus beam unchanged. `test_lidar_pulse_rules` now 22 checks (stand-in enemies: N=1 as today, N=2 untagged then tagged, no hook = tagged, forgotten on exit).

## Task 6: ray-cost profile
Setup: Lab room, player pulsing every cooldown, three Drifters, two Decoys pinging, Floodlight running, focus beam held, sweep on. Time measured between a first-priority and a last-priority physics probe node (Godot's `TIME_PHYSICS_PROCESS` monitor updates too coarsely). Run headless with `-Only test_lidar_profile`; windowed bench with `godot --path . res://scenes/tests/test_lidar_profile.tscn -- --bench` (writes `user://lidar_profile_result.md` and a screenshot). Godot 4.8, Jolt, this PC.

| Run | Lidar queries avg / p99 / max ms | Physics scripts avg / p99 / max ms | Avg rays a frame (pulse, flood, sweep, beam) | Peak ms (pulse, flood, sweep, beam) | Peak rays a frame | fps | GPU ms |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Headless | 0.94 / 3.6-4.9 / 5.4-6.0 | 1.06 / 3.7-5.1 / 5.6-6.2 | 150, 177, 1, 48 | 3.80, 4.13, 0.11, 0.30 | 2,079 | - | - |
| Windowed, interpolation off | 0.93 / 3.47 / 5.00 | 1.15 / 3.66 / 5.21 | 153, 182, 1, 48 | 2.88, 2.97, 0.12, 0.32 | 2,089 | 243 | 0.55 |
| Windowed, interpolation on | 0.98 / 4.99 / 6.26 | 1.22 / 5.36 / 6.77 | 152, 176, 1, 48 | 3.21, 4.63, 0.26, 0.30 | 2,117 | 243 | 0.52 |
| Sweep only | 0.01 | - | 0, 0, 1, 0 | - | - | - | - |
| Headless, merged main 9b1f019, before step 1 (2 runs) | 0.78-0.88 / 3.95-4.74 / 5.34-6.32 | 0.92-1.05 / 4.28-4.96 / 5.56-6.64 | 60, 177, 1, 12 | 3.37-3.39, 4.28-4.79, 0.13, 0.46 | 1,416-1,440 | - | - |
| Headless, after step 1, budgets 180 / 200, no shared cap (2 runs) | 0.61-0.65 / 2.22-2.26 / 2.26-2.93 | 0.74-0.77 / 2.37-2.48 / 2.43-3.14 | 40, 133, 1, 12 | 1.59-1.82, 2.04-2.15, 0.15, 0.34 | 643-645 | - | - |
| Headless, after step 1, final: 180 / 150, shared 400 (3 runs) | 0.60-0.67 / 1.68-1.80 / 1.87-2.13 | 0.71-0.80 / 1.81-2.03 / 2.17-2.38 | 40, 133, 1, 12 | 1.17-1.46, 1.66-1.84, 0.16, 0.39 | 450 | - | - |

Step 1 result: the 2 ms budget now holds at p99 and almost at the worst frame (max about 2 ms, was 5.3 to 6.3). The real cause was not the wave start: every open slot cast every frame (540 rays, about 1.9 ms, for the whole 1.2 s wave), and the pulse and Floodlight stacked. Cost of the fix: a slot's hit shows up to 2 frames (33 ms, 0.8 m of wave) later, jitter fill-in trails the front by a few frames, and a Floodlight wave overlapping your pulse fills in more slowly. None of that was visible in the bench. Steps 2 and 3 are not needed for now.

Reading: about 3.5 µs a ray. The cost is the wave-start frames, when the pulse (about 1,100 slot rays) and the Floodlight (about 1,100) cast their first ring in the same frame; between wave starts a frame is well under 1 ms. The sweep (1 ray) and the beam (48 rays, 0.3 ms) are cheap. Physics interpolation has no measurable cost (fps capped at 243 both ways, GPU 0.5 ms; the p99 differences are noise, four agents were running suites at the same time). Camera before/after (task 1): interpolation off, the camera and points step at 60 Hz on a 240 Hz screen; on, the camera moves every rendered frame.

Proposal (not built), in order:
1. Cheap first: spread a wave's first ring over 2-3 frames (the ring is angle bins, so casting a third of the bins a frame is invisible at 60 Hz), and offset the Floodlight's period so its wave start never lands on the pulse's. Expected peak: about 1.5 ms. No new language, about a day.
2. If the room count or enemy count grows: batched queries in C#. Most of the 3.5 µs is GDScript call overhead and a `Dictionary` per `intersect_ray`; a C# helper taking a packed array of ray ends and returning packed hits should cut that by 3 to 5x. Cost: the project would need the .NET build of Godot (a team decision for Agent 5).
3. Only if both fall short: a compute shader against a signed-distance field of the level. Rays become nearly free but enemies (moving bodies) need a separate path, and the level needs an SDF bake. Weeks, not days.

## Decisions
- 2026-12-14: Camera framing answer to the open question: lean towards the aim (up to 6 m, `camera_lookahead_max_m`) and pull back to 1.3x distance while your own pulse wave travels (about 61 x 34 m), then hold 0.5 s and ease back. Accept that the outer ring of a 30 m pulse still runs off screen; the edge arrows (task 2) cover what is out of view. Why: a permanent 60 m view makes points and the player tiny; a short pull-back shows the wave doing its work. Alternatives: permanent zoom-out; shorter pulse range (design change, not mine).
- 2026-12-14: Mouse look-ahead leans by the cursor's offset from the screen centre, not from the player. Why: measured from the player it feeds back on itself as the camera moves. No lean until the first mouse move or stick push, so headless tests stay centred. Alternatives: lean along `Player.aim_direction` at a fixed length (no way to look a little).
- 2026-12-14: Only the followed character's own loud pulse zooms (the emitter must be under the camera target). Floodlight and EMP scans are silent and repeat, so they would pump the zoom. Alternatives: zoom on `Events.scan_started` (pumps under Floodlight).
- 2026-12-14: Screen shake goes through `h_offset`/`v_offset` in `_process`, scaled by `shake_strength` from `user://settings.json` (1.0 when missing). A weaker shake never cuts a stronger one short. Why: offsets do not touch the transform, so shake never fights the follow or physics interpolation.
- 2026-12-14: Physics interpolation is turned on at runtime by the camera when `view.json physics_interpolation` is true (`get_tree().physics_interpolation`), because `project.godot` is Agent 5's. `PointCloud` opts out (`PHYSICS_INTERPOLATION_MODE_OFF`): its points are static and written in the physics step, so interpolating it could only smear a new point from the one it overwrote. Before/after numbers: task 6 bench.

- 2026-12-14: The sensor HUD is added by `TopDownCamera` (flag `view.json sensor_hud_enabled`), and the contact tracker `SensorContacts` by `PointCloud`. Why: every gameplay scene already has both, so no other agent's scene needs editing, and the HUD draws from that camera's point of view. Alternatives: a node in `player.tscn` (Agent 3's) or in each run scene (Agent 5's).
- 2026-12-14: Range rings are world circles on the floor, projected each frame (3 rings x 96 segments), not screen circles. Why: they match the perspective of the points, so "10 m" on the ring is 10 m in the cloud. Cost is a few hundred `unproject_position` calls, not a loop over points.
- 2026-12-14: Contacts come from `Events.enemy_tagged` (+ tag lifetime), not by polling each enemy's `PulseTag`. Fake blips (`Events.fake_blip`) are drawn the same way and paint a red body shell in the cloud, so the player cannot tell them apart. Enemy names and types come from `display_name`/`enemy_type` (contracts) with the `PulseTag` name as a fallback.
- 2026-12-14: When the player is dead the sensor HUD draws nothing ("the suit's sensors die with you", as the sweep does).
- 2026-12-14: Ghosts live in their own small MultiMesh (16 slots x 64 points), not the shared cloud. Why: a new tag or a kill must clear the ghost at once, and points in the shared ring buffer cannot be removed. A ghost is written once when it appears; the shader fades it. Ghost lifetime 8 s is a placeholder (`pulse.json _placeholder`). Fake blips leave ghosts too, so the director's lies stay convincing.
- 2026-12-14: `fake_blip_radius_m`/`height_m` became `contact_shell_radius_m`/`height_m` (shared by fake blips and ghosts): the size of a body shell drawn without a real enemy to measure.
- 2026-12-14: Focus beam placeholders (`pulse.json focus_beam`, all in `_placeholder`): cone 14°, range 20 m, 48 rays a frame (2,880 a second), 10 % battery a second (a full battery lasts 10 s; a pulse costs 8 %), points last 20 s (enemy points 1.5 s), readout lingers 1.5 s, silent (`noise_radius_m` 0). Why: "narrow, dense, drains quickly" with the cost well under the pulse's 1,140 rays a frame. Alternatives: a beam as loud as a pulse (makes it pointless as the careful option).
- 2026-12-14: The beam paints enemy hits itself (red points, short life) and calls `on_focus_hit` once per tick per enemy, not per ray. Enemies without `on_focus_hit` (today's Drifter) get `on_pulse_hit` instead so they still show their tag. Names and types come from `display_name`/`enemy_type`, with the `PulseTag` name as fallback.
- 2026-12-14: Scanner power is per player (Agent 5's ruling): the "scanner_power" child of the emitter's or beam's own parent, never a tree-wide lookup, and only for an emitter with `uses_battery` on (the player's). The Floodlight, decoys and the stress-test emitter never use it, so WARDEN-7 heat never blocks a power-up. `on_pulse_fired()` is called on every player pulse, Overcharge included (the contract has it spend the Overclock charge).
- 2026-12-14: The beam reads its own input (`read_input`, on by default), so adding the node to `player.tscn` is the only wiring needed. It aims along the parent's `aim_direction` and spends the battery of the parent's battery-using `PulseEmitter`.
- 2026-12-14: Doors are their own point type, not pickup-coloured wall: deep amber `#d08a10` (pickups stay `#ffb020`), and flat dashes, so a door differs from a pickup by shape as well as shade. Palette door colours pass the colour-blind gap rule: red_green `#a08060`, blue_yellow `#c0c000` (at least 0.24 from every other type). Echoes still count door hits like wall hits.
- 2026-12-14: Thin targets: stratify the existing rays (each height its own slice of the bin) rather than add rays or an "enemy neighbour" jitter ray. Why: free, and every enemy is taller than the 0.3-1.5 m ray band, so any height that crosses it counts. Alternatives: alternating half-bin offset per pulse (helps across pulses, not within one); extra jitter rays around enemy hits (only helps once the enemy is already hit).
- 2026-12-14: Ray budget: the player's pulse (`uses_battery`) has first call; helper emitters get `process_physics_priority` 1 and take what is left of `shared_rays_per_frame`. A starved helper loses nothing because slots cast from where they last checked to the current front. Alternatives: a timer offset for the Floodlight (cannot know when the player will pulse).
- 2026-12-14: `density_mult` scales `jitter_rays_per_hit` only (6 -> 12 at 2.0), so each slot hit spreads more points around it; the slot rays (one point per hit) and the per-frame budgets (180 slot + 150 jitter) are unchanged, so a denser pulse costs no more per frame, its fill-in just finishes a few frames later. Measured: 2.0 gives 1.8x the points on a wall, peak 330 rays a frame (the budget). `lifetime_mult` scales the emitter's own points (walls, doors, pickup hit dots), not enemy tags or pickup shells (Agent 2's and Agent 3's). The Floodlight and survey beacon have no rules of their own: their parents have no `pulse_rules()`.
- 2026-12-14: A palette overrides only the colour keys it lists and falls back to the top-level keys, which stay the default palette (other agents' code reads `enemy_color` etc. directly). Palettes are checked in `test_lidar_readability` against the Machado (2009) colour-blindness simulation: every pair of point types differs by at least 0.2 (sRGB distance) for the eyes the palette is for. Under deuteranopia the default palette's enemies vs far walls differ by only 0.37; `red_green` gets 0.97.
- 2026-12-14: Shapes come from the point type in the shader (no new per-point data): walls round, enemies diamonds drawn 1.4x larger (same area), pickups squares, ghosts hollow rings. Hardware-point mode cuts the same shapes with `POINT_COORD`.
- 2026-12-14: Enemy points blink in step on one rhythm (the shader does not know enemy types); HUD markers blink per type (Drifter 1.0 s at 70 %, Stalker a fast 0.35 s flicker, Mimic almost steady, Listener a slow short beat). A fake blip borrows the name and type of a random live enemy, so its rhythm cannot give it away.

## Found tasks
- [ ] Palette as a player setting: today it is `view.json palette`. A pause-menu option (Agent 3) would save it in `user://settings.json` and `SensorPalette.active()` would read it there first.
- [ ] The floor grid colours live in `assets/materials/sensor_grid.tres` (Agent 4's), so they do not follow the palette. Green grid lines are fine for red-green eyes, but the `red_green` palette would look more coherent with a blue grid.
- [ ] `PulseTag`'s label colour reads `view.json enemy_color` directly, so it ignores the palette (request to Agent 2 below).
- [ ] In the bench screenshot, `PulseTag`'s world labels ("DRIFTER 3.8 m", "X -8.1 Y 3.8") draw over the sensor HUD's bracket and name for the same enemy. One of them should go: either the HUD skips its name when the enemy has a `PulseTag` label on screen, or `PulseTag` drops its label now that the HUD names contacts (Agent 2's call; I would drop the coordinates line at least).
- [x] Spread the wave's ray cost and give the pulse first call over the Floodlight (task 6 proposal step 1, 8a0e519).

## Requests to Agent 5
- (done 9b1f019) Physics interpolation is on in `project.godot`.
- Proposal, `tag_after_pulses` (approved 435b784; my half built, see Done):
  1. Count in `PulseEmitter` (per player, since the emitter is): a per-enemy count of this emitter's pulses that hit it, at most +1 per pulse, kept by instance id for the floor.
  2. While count < `tag_after_pulses`, the emitter calls a new optional `on_pulse_hit_untagged(world_pos, origin)` instead of `on_pulse_hit`; from the Nth pulse on, `on_pulse_hit` as today. An enemy without the new method gets `on_pulse_hit` (no change).
  3. Agent 2: add `on_pulse_hit_untagged` to `Enemy`: the same reaction to being hit (it hears and hunts you), but no `PulseTag` outline and no `Events.enemy_tagged`. Agent 1: the count and the switch, plus a test.
  4. Why: the enemy still learns where you are on the first pulse (pillar 1), and `PulseTag` needs no notion of pulses. The sweep and focus beam are not pulses: they keep tagging as today unless you rule otherwise.
- `docs/open-questions.md` "Camera framing": proposed answer in my Decisions (lean + pulse zoom-out + edge arrows); numbers are in `view.json _placeholder`.

## Requests to other agents
- Agent 3: (done on main) `FocusBeam` is on `player.tscn`.
- Agent 4: (done 8a0e519) the locked exit reads as a door: amber dashes. Anything else in group "door" will too.
- Agent 2: (done 8a0e519) thin targets: stratified ray heights; a Stalker at 20 m is now crossed on every pulse in `test_lidar_targets`.
- Agent 3: the `scanner_power` interface is live in `PulseEmitter` and `FocusBeam` (exactly as in `docs/contracts.md`). `test_lidar_focus_beam` has a stand-in (`FakeScannerPower`) that shows the calls.
- Agent 2: in `PulseTag._build_label()`, use `SensorPalette.color("enemy_color")` instead of `Data.color(VIEW_FILE, "enemy_color")`, so the tag label follows the colour-blind palette. The tag's points already do (they use `PointCloud.make_material`).
- Agent 2: (done on main) every enemy has `enemy_type`, `display_name` and `on_focus_hit`.
- Agent 2: see Found tasks: the `PulseTag` world label overlaps the sensor HUD's contact name.

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |

## Blocked

## Status
- Done: tasks 1-6; scanner_power fix; doors, thin targets, ray budget; per-character pulse rules (range, density, lifetime) and `tag_after_pulses` (emitter count and hook switch).
- In progress: nothing.
- Blocked: nothing. Ines's untagged first pulse needs Agent 2's `Enemy.on_pulse_hit_untagged` (until then her enemies are tagged on the first pulse) and Agent 3's `Player.pulse_rules()`.
- Waiting on Agent 2: palette colour for the `PulseTag` label; the HUD/PulseTag label overlap.
- Next: palette as a player setting.
