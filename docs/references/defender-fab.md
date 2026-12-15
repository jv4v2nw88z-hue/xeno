# Defender: Top-Down Shooter (Fab), research notes

Research done 2026-12-15 for Brian, who asked for inspiration from this template, mainly its camera.
The camera numbers were already measured from the gallery screenshots in
[docs/agents/camera-fab.md](../agents/camera-fab.md) and are live in `data/view.json` (adaptive mode).
This page adds what the seller's documentation, forum thread, roadmap and videos say, and what Xeno
could borrow.

Defender is an Unreal Engine Blueprint template (UE 4.27 and 5.0 to 5.8, v3.3) by Game Dev Voyager. It is
a bright, busy action shooter: local co-op for up to 3, 9+ weapons, abilities, XP, loot, vehicles and
dialogue. We take ideas only. No Fab images, models or code come into this repo (its licence is the Fab
standard licence, not a permissive one).

## Sources

- Fab listing, "Defender: Top-Down Shooter v3.3": https://www.fab.com/listings/502b6728-3e1c-4307-9996-2b97be4fe2e3
- Template documentation V3.3.5 (Google Doc, 68 pages), linked from the listing
- Unreal forum thread, "Defender: Top Down Shooter Template": https://forums.unrealengine.com/t/2515595
- Public Trello roadmap: https://trello.com/b/uhLsNH9b
- Gameplay video V2.8.7 (20:44), chapters for each level and "Camera Volumes": https://www.youtube.com/watch?v=lmHOlxTxaPs
- Trailer: https://youtu.be/UEy-6VP6PWE and co-op trailer: https://youtu.be/712BijLEo9Q
- Not used: the playable demo on Google Drive (we don't download and run outside programs).

## How Defender's camera works

1. **Adaptive follow camera.** One blueprint tracks and follows the player. From the screenshots: about
   61 degrees down, a 90 degree horizontal lens, about 10 m away, about 21 x 12 m of ground in view, no yaw,
   aim point roughly halfway between the player and the cursor (docs/agents/camera-fab.md).
2. **Camera volumes (`BP_CameraVolume`).** A box in the level that takes over the camera while the player is
   inside it and hands it back when they leave. Its settings: `IsTrackingCamera` (turn to watch the
   player), `IsFollowingCamera` (move with the player), `CameraBlendIn` (seconds to blend into the volume's
   camera), `CameraBlendOut` (seconds to blend back), `BlendDelay`, `BoxExtent`. The video has a
   "Camera Volumes" chapter at 19:49.
3. **Occluder fade (`CameraCheckerComp` + `FadeMeshComp`).** A trace from player to camera finds any static
   mesh in between and fades it out with a translucent material, then back in when it clears.
4. **Co-op framing.** With 2 or 3 players the camera pulls out to fit everyone ("smoother co-op camera",
   v3.3).
5. **Cinematic slow-motion deaths.** v3.3 adds slow-motion deaths "with improved camera behaviour".
6. **Small extras on the roadmap:** cinematic bars, screen fade in and out, gamepad aim and targeting
   logic, a fix for aiming at empty space, and a fix so the player can't shoot himself when the crosshair
   is very close.

## What fits Xeno's camera, and what doesn't

| Defender idea | For Xeno | Why |
| --- | --- | --- |
| Close, wide, steep follow camera | **Already in** (12 m, 59 degree vertical lens, 60 degrees down) | Matches the gallery; done by agent/camera-fab |
| Aim between player and cursor | **Already in** (`camera_aim_lean_frac` 0.6, player kept within 60% of the half-screen) | Same |
| Camera volumes | **Built** (camera zones, 2026-12-15) | Lets a level author frame a boss arena, a safe room or a long corridor on purpose, instead of relying only on the automatic space and boss zoom |
| Slow-motion death cam | **Built** (death cam, 2026-12-15) | A horror game wants the player to see what killed them, and the new close player light is the place to show it |
| Occluder fade | **Not needed today** | Walls are black stand-ins on render layer 2, which the game camera never draws; only points are seen. Worth keeping in mind if the cel-shaded look starts drawing wall meshes |
| Co-op framing | **Not needed** | Xeno is single-player |
| Cinematic bars | **Maybe, for boss intros** | Cheap and readable; small cost to the HUD space |
| Gamepad targeting logic | **Worth a look** | Xeno's stick aim has no assist; see the open question |
| Min aim distance (no self-hits) | **Already safe** | `player.gd` ignores aim inside 0.1 m, and Xeno's bullets don't hit the player |

## Camera recommendations with numbers

No change to `data/view.json` from this research. The docs and videos give no camera numbers beyond the
screenshots, and the current values already match them. The 16 to 18 m middle ground stays as the open
question from agent/camera-fab, to settle in a playtest.

Brian said yes to the two good fits, and both are built with these starting numbers (placeholders in
`data/view.json` `camera_zones` and `death_cam`, each with an on/off switch; test scenes
`test_camera_zones` and `test_camera_death`):

1. **Camera zone** (`CameraZones`; a hand-placed `CameraZone` box, a room holding a live boss, or a
   room kind):
   - blend in 0.6 s, blend out 0.8 s, blend delay 0 s (Defender exposes all three; short blends keep the
     twin-stick aim from feeling sluggish)
   - override only zoom, pitch and an offset target, never yaw (screen up must stay world -Z)
   - boss arena: zoom 1.3 (about 31 x 18 m in view) so the boss and the player both fit
   - safe room: zoom 0.85, aim lean off, pitch 64 degrees, so it feels still
   - corridor (and cave corridor): zoom 0.95, aim lean 0.6, lead 3 m along the corridor towards
     where you aim or walk (flips only once you turn 0.5 m the other way)
2. **Death cam** (`DeathCam`, both camera modes):
   - `Engine.time_scale` 0.25 for 1.2 s of real time (the hit-stop already counts real time the same way)
   - zoom in to 0.75 over that time, centred between the player and the killer
   - centred towards whatever last hurt the player, half way, if it is within 12 m
   - any key, button or click skips; the death screen's dim waits for it, and the run summary's
     2 s delay counts real time so it isn't stretched

## Other ideas worth borrowing

These fit Xeno's pillars (dark by default, fewer deadlier enemies, story found in the scan):

- **Damage flash (`DamageFlashComp`).** The enemy mesh flashes white on a hit. For Xeno: the hit enemy's
  points flash bright for one frame. The point shader already has a fresh-point flash.
- **Back-wall blood (`Blood Spill Comp`).** A trace behind the hit enemy puts a splatter on the wall
  behind it, and the enemy looks bloodier the more it's hurt. For Xeno: dark red points left on scanned
  walls. That reads as story too.
- **Circle reload and "Reload!" warning** above the character. Fits a twin-stick reading of the screen.
- **Room locks (`BP_CheckIsThereEnemyVolume`).** A volume that waits until no enemies are left inside.
  Useful for boss rooms and ambushes.
- **Enemy roles.** Trooper, Sniper (laser sight), Boomer (explodes), Heavy Gunner, melee gruntlings, a
  spiderling swarm and a spider boss. A sniper whose laser shows in the dark before it fires fits Xeno well.
- **Abilities on an energy bar.** Dash, energy barrier, turret, healing probe, slam, with an energy bar
  that refills after a delay. Xeno's battery could feed the same kind of ability.
- **Laser sight hidden while firing, weapon-fire lights, no weapon switch while firing.** Small feel
  rules.
- **Music ducks when a menu opens.** Cheap polish.

## What doesn't fit

- Floating damage numbers, XP, crits, HP bars over enemies and outlined loot. They fill the screen with
  information, and Xeno's point of view is that you know very little.
- Many enemies and many bullets. Xeno wants fewer, deadlier enemies.
- Vehicles, dialogue trees, co-op and bright city levels.
