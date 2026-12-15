# 3D title scene

The title screen's backdrop is a small 3D scene: WARDEN-7 stands guard in the derelict lab (shared with the hub) while
his lidar sweeps the room in green points. It replaces the flat 2D backdrop (the derelict room
shader and the drifting point field). Brian asked for it (Dec 15, "start with the 3D title scene
first"). Code: `TitleStage` (`scripts/ui/title_stage.gd`) and `TitleLidar`
(`scripts/ui/title_lidar.gd`), built by `TitleScreen`. Tuning: `data/title.json` "stage".
Test: `scenes/tests/test_ui_title_stage.tscn`. `stage.enabled: false` brings the old backdrop back.

## What you see

- **Left:** the XENO logo, subtitle and START / SETTINGS / QUIT, over a dark band that fades out
  toward the middle, so the menu always reads. The logo flickers on like a failing sign when the
  screen opens; the focused button grows a little.
- **Right of centre:** WARDEN-7, full body, facing the camera, rifle held low. Today he plays his
  `Idle_02`; with a `Title_Idle` clip in his model he plays that instead (slow head scan).
- **Behind him:** the shared lab the hub stands in (Dec 15 art pass; `LabRoom`, `data/lab.json`,
  [art-direction.md](art-direction.md) "Hub and title lab"): CRTs with code rain, racks, desks,
  pipes, cable bundles and the empty hex glass pod, inked by the full-screen ink pass. The title's
  own extras sit on top: the broken turbine, the caged tube light, the red beacon, a crew body and
  the hidden Drifter (`data/title.json stage.pieces`). Before Dec 15 this was a pump hall of kit
  pieces.
- **The Drifter:** stands in the far corner, never drawn. It shows only as red lidar points when
  the sweep or a pulse crosses it.

## Light

The hall is near black. Three lights do all the work:

| Light | Where | What it does |
| --- | --- | --- |
| Tube light (`#dff6ff`) | Above and just behind WARDEN-7 | Hums, flickers at random, browns out for about a second every 9 to 15 s (the fixture goes dark with it); casts his shadow toward the camera |
| Green rim (`#9effc4`) | Low behind him | Keeps his outline readable against the dark |
| Red beacon (`#ff4a2a`) | Back wall, left | A spot that turns, sweeping red across the back of the hall |

Ambient is very low with thin green-black fog. No baked light anywhere (art-direction rule).

## Lidar

- **Sweep:** WARDEN-7's puck turns about 110 degrees a second; a fan of rays at that angle drops
  short-lived points (about 3 s) on whatever it hits, so a slow green wedge keeps circling the hall.
- **Pulse:** every 6.5 s (first at 1.2 s) a pulse rings out from his head and he plays his pulse
  animation. About 5,400 rays are cast over a few frames, but the points appear as the wavefront
  reaches them (13 m/s), so the room fills from him outward. They last about 5.5 s.
- Points use the game's own point shader and colours. Hits within 5.5 m of the camera are dropped
  (dots are sized in metres and would draw huge). Only new points are written each frame (ring
  buffer of 24,000).

## Camera

Fixed shot from in front and to the left, looking slightly past WARDEN-7 so he sits right of the
menu. It drifts on three slow sines (23, 11 and 17 s periods; about half a metre side to side), so
the scene is never quite still.

## Swapping in Meshy pieces

Every piece is a row in `data/title.json stage.pieces`: a placeholder (kit scene, box or cylinder)
and, for Meshy pieces, a `meshy` path. When the GLB exists at that path the scene uses it instead,
keeps its own colours (cel-shaded), and makes collision from its meshes so the lidar paints it.
Nothing else to wire. Adjust `scale`, `yaw_deg` or `pos` in the row if it sits wrong.

New Meshy pieces (prompts: [meshy-prompts/title-scene.md](meshy-prompts/title-scene.md)):

1. **WARDEN-7 `Title_Idle`** (clip): standing guard, head scanning slowly, loops about 6 s.
2. **Broken turbine** `prop_title_turbine.glb`: the big shape behind him.
3. **Caged tube light** `prop_tube_light.glb`: the fixture over him.
4. **Warning beacon** `prop_warning_beacon.glb`: the red light on the back wall.

**Status (2026-12-15):** all four are in. The Drifter also has a Meshy pose
(`prop_title_drifter.glb`, one baked frame of the Meshy Agent's Drifter). A Meshy model ignores the
row's `glow` and the brownout; the stage's real lights do the glowing. Decisions:
[decisions.md](decisions.md) "Title scene Meshy pieces".

The existing kit props (pumps, tank, generator, lockers, crates, barrels, crew body) get their Meshy
versions through [meshy-remake-plan.md](meshy-remake-plan.md); the title row can then point at them.

## Left open

- Button sounds (hover, select): the horror audio pack has not landed yet.
- A menu font with more character: not changed; see open-questions.md.
- Whether the Drifter should step into the light now and then (a scare on the title).
