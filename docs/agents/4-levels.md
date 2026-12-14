# Agent 4: Levels and asset pipeline

State summary (2026-12-14, start of task 1):
1. Branch `agent/levels` merged `main` at 9b3d4e1 (contracts); the suite passed 14 of 14 scenes before any change.
2. Only level so far: `scenes/levels/grey_box_01.tscn` (two rooms and a corridor) from `tools/gen_grey_box_01.py`, root script `GreyBoxLevel`.
3. No modular kit, rooms, floors, `data/levels.json` or Blender scripts exist yet; this log is new.
4. Blender is not installed on this PC and no Blender MCP is connected; no Kenney or Quaternius pack is on disk.
5. Plan: kit (task 1), rooms (2), Pump halls floor 1 (3), generator notes (4), Blender scripts (5), CC0 shortlist (6).

## Done
- 2026-12-14 Task 1: modular kit, 12 pieces in `scenes/levels/kit/` from `tools/gen_kit.py` (helpers in `tools/gen_common.py`); `LevelRules` layer checks; `test_level_kit`; `test_grey_box` now checks the layer rule on every scene under `scenes/levels/`. (5effac0)
- 2026-12-14 Task 2: six rooms (small, medium, large, corridor, junction, safe) in `scenes/levels/rooms/` from `tools/gen_rooms.py`; `RoomModule` (sockets, spawns, sealing, own bake); `test_level_rooms`. (49f1c66)
- 2026-12-14 Task 3: Pump halls floor 1, `scenes/levels/pump_halls_01.tscn` from `tools/gen_pump_halls_01.py`: 11 rooms, 10 doorways, generator objective (`InteractPoint`, hold E 2 s), `LockedExit` that sinks when `Events.objective_completed("restore_power")` fires, safe room with `ExitZone` behind it, 10 pickups on markers (5 ammo, 3 medkits, 1 battery, 1 Overcharge). Root script `FloorLevel` (extends `GreyBoxLevel`). `data/levels.json` (new). `test_level_pump_halls`.

## Decisions
- 2026-12-14: Kit grid is 2 m. Walls are 0.4 m thick and 3 m high, centred on grid lines; +Z of a long piece is the room side. Why: rooms of whole cells line up when placed edge to edge. Alternatives: walls inside the cell (rooms would need a 0.4 m gap between them).
- 2026-12-14: A doorway piece is two cells (4 m) long with a 2 m clear opening and a lintel at 2.4 m. Why: rooms have an even number of cells, so the middle of a side is a grid vertex; a 4 m piece centres the door there. Jambs stand 0.1 m proud of the wall so a doorway reads as a frame in the dots; the lintel sits above the highest pulse ray (1.75 m). Alternatives: a 2 m piece with a 1.6 m opening (off-centre doors, tight for the 0.5 m navigation radius).
- 2026-12-14: Thin parts (railing rails, pipes) sit on the pulse's slot heights (0.3, 0.9, 1.5 m, `data/pulse.json ray_heights_m`). Why: jitter rays only follow a slot ray that hits; a railing between the slot heights got 0 points. Alternatives: solid railing colliders (would paint as a wall).
- 2026-12-14: Each kit piece is a StaticBody3D whose shapes are a few boxes and cylinders, no trimesh. Why: cheap rays, clean navigation parse, and a silhouette chosen on purpose (square plinth under a round tank, stepped pillar base). Alternatives: one convex hull per piece (loses the steps).
- 2026-12-14: Rooms are `RoomModule` scenes (origin at the centre, a grid vertex; even cell counts). Every socket ships as an open doorway; a floor lists `sealed_sockets` on the room instance and the room swaps those doorways for wall on load. Why: one scene per room kind serves every layout, and a generator only sets one property. Alternatives: a scene per door combination (combinatorial), or sealed by default (the room test could not check doorways).
- 2026-12-14: A room never bakes its own navigation in a floor; the floor's NavigationRegion3D parses every room and bakes once. `RoomModule.bake_navigation()` is for tests and previews. Why: rooms baked apart leave a 1 m gap at each doorway (agent-radius erosion at the room edge), so separate regions never join. Alternatives: edge connection margins, navigation links per doorway.
- 2026-12-14: Navigation maps rebuild on a worker thread a few physics frames after a bake (Godot 4.8). Tests wait with `LevelRules.wait_for_navigation(node, point, snap)` before asking for paths.
- 2026-12-14: The safe room has no enemy spawns and an `Area3D` "SafeZone" in group `safe_room` (mask: player). Its pickup spawns stay empty in floor 1.
- 2026-12-14: `FloorLevel` extends `GreyBoxLevel`. Why: the run scene casts its level to `GreyBoxLevel` and calls `get_spawn("PlayerSpawn")`; a floor drops in with no code change, and gets the load-time bake and F1 reveal for free. `get_spawn` also finds any marker by name; `get_markers(group)` lists room markers. Alternatives: a new base class (would mean editing `run_scene.gd`, Agent 5's).
- 2026-12-14: Floor 1 layout (screen up is -Z): Intake (start, medium) -> north corridor -> Junction; west Pump hall (large, tanks), east Storage (small, battery); north corridor -> Generator hall (large, objective) -> east Valve room (medium) -> south corridor -> locked exit -> Safe room. Locker (small) west of the Intake. The safe room sits behind the exit, so reaching it ends the floor, as in docs/02-core-loop.md (explore, then safe room). The generator script checks grid, overlaps, socket pairs and reachability before writing, and seals every socket that meets no other room.
- 2026-12-14: Restoring power takes a 2 s hold of E (letting go starts over) and makes a 30 m noise (`Events.noise_made`, source the `InteractPoint`). Why: a moment of risk at the objective; enemies come to the generator. Both numbers are placeholders in `data/levels.json`. Alternatives: instant press, silent.
- 2026-12-14: The interact prompt (amber `Label3D`) shows only while the player stands in the interact radius, so it can't reveal the generator from across the map.
- 2026-12-14: The locked exit and the interact point are outside the floor's navigation bake (under `Objectives`), the generator machine is inside it. Enemies path through the closed doorway and stop at the door; no rebake when it opens.
- 2026-12-14: Pickups are placed in the floor scene as children of room `PickupSpawns` markers (instanced under the room instance), not spawned by code. A generator would do the same at run time.
- 2026-12-14: `test_grey_box` instances every `.tscn` under `scenes/levels/` and checks both layer rules with `LevelRules`, so any new piece, room or floor is covered without editing the test. Pickups (group `pickup`, Agent 3) keep physics layer 4.

## Found tasks
- [ ] Agent 5's `RunScene` names two Drifter spawns (`DrifterSpawnCorridor`, `DrifterSpawnFar`) that floor 1 doesn't have; floor 1 should place enemies from `FloorLevel.get_markers(&"enemy_spawn")` (Requests to Agent 5).
- [ ] Floors 2 and 3 of the Pump halls (roadmap): same kit and rooms, new layouts; a second objective type (keycard, log) needs a new `objectives` entry and maybe a pickup-like key.
- [ ] A ramp and raised platform are in the kit but in no room: the pulse measures ray heights from the emitter and assumes flat floors (docs/decisions.md), so raised floors need a lidar check first.
- [ ] Generated levels: `tools/__pycache__/` appears after running the generators (`python -B` avoids it); `.gitignore` should list it.

## Requests to Agent 5
- Run scene: load `res://scenes/levels/pump_halls_01.tscn` (root `FloorLevel`, which `extends GreyBoxLevel`, so the existing `as GreyBoxLevel` cast and `get_spawn("PlayerSpawn")` work). Place enemies on `level.get_markers(&"enemy_spawn")` (19 markers, none in the safe room) instead of the `ENEMY_SPAWNS` names, which floor 1 doesn't have (`get_spawn` would `push_error`). Floor list and scene path: `data/levels.json` `floors`.
- New signal `Events.floor_completed(floor_id: String)`: the player reached the floor's `ExitZone` after its objective. Why: the run scene needs to end the floor (safe room, mod pick, next floor). Until then `FloorLevel` emits its own `floor_completed(floor_id: String)`; I'll switch it to `Events` when it lands.
- `docs/contracts.md` groups to add: `safe_room` (the safe room's `SafeZone` Area3D, mask player; the director should leave it alone), `door` (`LockedExit`; for Agent 1's amber accent), `exit_zone` (`ExitZone`), `interact_point` (`InteractPoint`), `objective_spot` (Marker3D where a floor's objective machine stands). And: navigation maps update a few physics frames after a floor loads (Godot 4.8 async map sync), so paths asked for on the first frames come back empty.
- `.gitignore`: add `__pycache__/` (the Python generators make `tools/__pycache__/`).
- `docs/tasks.md`: tick kit, rooms, Pump halls floor 1; add the found tasks above.

## Requests to other agents
- Agent 1: paint pulse points on bodies in group `door` (the `LockedExit`) in the pickup amber, as docs/08-art-audio.md says doors use the accent colour. It is an `AnimatableBody3D` on physics layer 1.
- Agent 2: the director can read spawns from group `enemy_spawn` (Marker3D on the floor, inside rooms) and should skip the `safe_room` zone. `Events.objective_completed("restore_power")` arrives with a 30 m `Events.noise_made` from the generator, a natural surge trigger. Room kinds are on `RoomModule.room_kind` if spawn rules differ per room.

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |

## Blocked

## Status
- Done: orientation, merge of main, baseline test run (14 of 14).
- In progress: task 1, modular kit.
- Blocked: nothing.
- Next: rooms, floor 1.
