# Camera retune to the Fab "Defender" screenshots (agent/camera-fab, 2026-12-15)

Brian: "Update the camera to better resemble screenshots from the Fab link I sent you" and "The camera
isn't perfect yet". Link: Fab listing "Defender: Top-Down Shooter v3.3" (an Unreal twin-stick template,
fab.com/listings/502b6728-3e1c-4307-9996-2b97be4fe2e3). The first camera agent (docs/agents/camera.md)
could not see the screenshots; this pass did.

## What the screenshots show

Looked at every gallery image full size in a browser (the page text has no camera numbers; the one video
in the gallery would not play). The images are Fab's, so they are described here and **not** committed
(licence rule 7).

- **Angle.** Steep but not straight down. On the "New Features Map" shot the floor grid's vanishing point
  sits about 1.6 screen heights above the centre, which puts the camera about **61 degrees below the
  horizon**. The city-street shots look a little steeper (65 to 75), the indoor rooms about 60 to 65.
  Walls show their faces: you read them as 3D boxes, not as lines.
- **Lens.** Wide. The same grid gives a focal length of about 616 px on a 1264 px image: a horizontal FOV
  of about **90 degrees** (Unreal's default), so about **59 degrees vertical** at 16:9. Perspective is
  strong at the edges (tall things lean outwards).
- **Distance.** Close. Reading the grid as 4 m tiles, the camera is about 9 m up and 10 m from the
  player along the view, so the ground in view is about **21 x 12 m** around the centre. The character is
  about an eighth of the screen height. The co-op shot pulls out to fit both players; no shot is far out.
- **Framing.** The cursor and the player sit either side of the screen centre: the camera aims at roughly
  the midpoint between them. Aim up and the player drops to the lower part of the screen; aim right and
  the player shifts left. The player never goes near the edge.
- **No yaw in play.** A few shots show the level turned at an angle, but the camera never rotates with
  the player. Xeno keeps its rule (screen up is world -Z).

## What Xeno had (before)

Adaptive mode: 60 degrees down, 34 m away, 45 degree vertical FOV. The view was about **50 x 28 m**: the
player was about 15 px tall in a 720p frame, about 2.3 times further out than Defender. The aim lean (up
to 6 m, from the cursor's distance to the screen centre) barely moved the player on screen at that range.

Headless shots (`tools/godot/camera_shot.gd`, run_pump_halls_01, 1280 x 720, Compatibility renderer):

- before, sensor view: the player is a dot, the 10/20/30 m sensor rings fill the screen.
- before, F1 reveal + pulse, cursor up and right: the whole first room and both corridors are in view, the
  player is a small mark in the middle of it.

## What changed (after)

All in `data/view.json`, adaptive mode only; fixed mode (`camera_mode` "fixed") is the first camera,
unchanged.

| Key | Before | After | Why |
| --- | --- | --- | --- |
| `camera_adaptive_pitch_deg` | 60 | 60 | already matches (about 61) |
| `camera_adaptive_distance_m` | 34 | **12** | Defender is about 10 m; 12 leaves a little more room for the lidar |
| `camera_adaptive_fov_deg` (new) | 45 (shared) | **59** | 90 degrees horizontal at 16:9, like Defender; fixed mode keeps `camera_fov_deg` 45 |
| `camera_aim_lean_frac` (new) | | **0.6** | mouse: lean by 0.6 of the cursor's ground offset from the screen centre, so the player and cursor sit either side of the middle |
| `camera_player_screen_max_frac` (new) | | **0.6** | the lean is cut back so the player never goes past 60% of the half-screen from the centre |
| `camera_adaptive_lookahead_max_m` (new) | 6 (shared) | **4** | stick lean, scaled to the closer view |
| `camera_lean_max_m` | 8 | 6 | |
| `camera_move_lead_s` / `_max_m` | 0.45 / 3.5 | 0.3 / 2 | the walk lead was a fifth of the old view; scaled down |
| `camera_threat_frame_max_m` | 4 | 2.5 | same |
| `camera_fire_kick_m` | 0.18 | 0.08 | same kick on screen at a third of the distance |
| `camera_adaptive_shake_max_offset_m` (new) | 0.5 (shared) | 0.2 | same; fixed mode keeps 0.5 |
| `sensor_ring_step_m` | 10 | **5** | so the sensor rings show in the closer view (5/10/15 m); a HUD change, both modes |

The mouse lean is new code (`TopDownCamera.aim_lean_at`): it casts the cursor's ray and the screen
centre's ray onto the ground at the player's height and leans by a fraction of the difference. Both rays
come from the same camera, so it does not change as the camera moves (no feedback). The stick and the
test override keep the old "input times metres" lean. The whole lean then goes through
`cap_to_screen`, which shortens it until the player is inside the screen limit (worked out from the
camera's basis and FOV, not the current frame).

Aim, the hit-direction ring, sensor rings, edge arrows and beacons all project through the camera
(`project_ray_*`, `unproject_position`), so they stay lined up; the minimap does not use the camera.

After shots (same commands):

- after, sensor view: the player reads clearly (about an eighth of the screen height, like Defender's), the
  5 and 10 m rings are on screen, 15 m runs off the corners.
- after, F1 reveal + pulse, cursor up and right: the player sits lower left, the cursor's side of the room
  opens up ahead, walls read as boxes with faces, much like the "New Features Map" shot.

To take them again:

```
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
  -s res://tools/godot/camera_shot.gd -- res://scenes/run/run_pump_halls_01.tscn /tmp/after.png \
  reveal=1 pulse=1 aim=0.6,-0.5
```

(`mode=fixed` shows the first camera.)

## What to watch in a playtest

- **Big framing change.** The adaptive view is now about 24 x 14 m (31 x 18 m while your pulse travels).
  A 30 m pulse runs well off screen and enemies can hear you from out of view; the edge arrows and the
  pulse pull-back cover it, but it is tenser than before. If it is too close, raise
  `camera_adaptive_distance_m` (16 to 18 is a middle ground). Logged in docs/open-questions.md.
- Wide-lens perspective makes tall walls lean out near the screen edges, as in Defender.
- The headless shots use the Compatibility renderer (no Vulkan here), so the post effects look flatter
  than in the game.
