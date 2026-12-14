# Agent 4: Levels and asset pipeline

State summary (2026-12-14, start of task 1):
1. Branch `agent/levels` merged `main` at 9b3d4e1 (contracts); the suite passed 14 of 14 scenes before any change.
2. Only level so far: `scenes/levels/grey_box_01.tscn` (two rooms and a corridor) from `tools/gen_grey_box_01.py`, root script `GreyBoxLevel`.
3. No modular kit, rooms, floors, `data/levels.json` or Blender scripts exist yet; this log is new.
4. Blender is not installed on this PC and no Blender MCP is connected; no Kenney or Quaternius pack is on disk.
5. Plan: kit (task 1), rooms (2), Pump halls floor 1 (3), generator notes (4), Blender scripts (5), CC0 shortlist (6).

## Done
- 2026-12-14 Task 1: modular kit, 12 pieces in `scenes/levels/kit/` from `tools/gen_kit.py` (helpers in `tools/gen_common.py`); `LevelRules` layer checks; `test_level_kit`; `test_grey_box` now checks the layer rule on every scene under `scenes/levels/`. (5effac0)
- 2026-12-14 Task 2: six rooms (small, medium, large, corridor, junction, safe) in `scenes/levels/rooms/` from `tools/gen_rooms.py`; `RoomModule` (sockets, spawns, sealing, own bake); `test_level_rooms`.

## Decisions
- 2026-12-14: Kit grid is 2 m. Walls are 0.4 m thick and 3 m high, centred on grid lines; +Z of a long piece is the room side. Why: rooms of whole cells line up when placed edge to edge. Alternatives: walls inside the cell (rooms would need a 0.4 m gap between them).
- 2026-12-14: A doorway piece is two cells (4 m) long with a 2 m clear opening and a lintel at 2.4 m. Why: rooms have an even number of cells, so the middle of a side is a grid vertex; a 4 m piece centres the door there. Jambs stand 0.1 m proud of the wall so a doorway reads as a frame in the dots; the lintel sits above the highest pulse ray (1.75 m). Alternatives: a 2 m piece with a 1.6 m opening (off-centre doors, tight for the 0.5 m navigation radius).
- 2026-12-14: Thin parts (railing rails, pipes) sit on the pulse's slot heights (0.3, 0.9, 1.5 m, `data/pulse.json ray_heights_m`). Why: jitter rays only follow a slot ray that hits; a railing between the slot heights got 0 points. Alternatives: solid railing colliders (would paint as a wall).
- 2026-12-14: Each kit piece is a StaticBody3D whose shapes are a few boxes and cylinders, no trimesh. Why: cheap rays, clean navigation parse, and a silhouette chosen on purpose (square plinth under a round tank, stepped pillar base). Alternatives: one convex hull per piece (loses the steps).
- 2026-12-14: Rooms are `RoomModule` scenes (origin at the centre, a grid vertex; even cell counts). Every socket ships as an open doorway; a floor lists `sealed_sockets` on the room instance and the room swaps those doorways for wall on load. Why: one scene per room kind serves every layout, and a generator only sets one property. Alternatives: a scene per door combination (combinatorial), or sealed by default (the room test could not check doorways).
- 2026-12-14: A room never bakes its own navigation in a floor; the floor's NavigationRegion3D parses every room and bakes once. `RoomModule.bake_navigation()` is for tests and previews. Why: rooms baked apart leave a 1 m gap at each doorway (agent-radius erosion at the room edge), so separate regions never join. Alternatives: edge connection margins, navigation links per doorway.
- 2026-12-14: Navigation maps rebuild on a worker thread a few physics frames after a bake (Godot 4.8). Tests wait with `LevelRules.wait_for_navigation(node, point, snap)` before asking for paths.
- 2026-12-14: The safe room has no enemy spawns and an `Area3D` "SafeZone" in group `safe_room` (mask: player). Its pickup spawns stay empty in floor 1.
- 2026-12-14: `test_grey_box` instances every `.tscn` under `scenes/levels/` and checks both layer rules with `LevelRules`, so any new piece, room or floor is covered without editing the test. Pickups (group `pickup`, Agent 3) keep physics layer 4.

## Found tasks

## Requests to Agent 5

## Requests to other agents

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |

## Blocked

## Status
- Done: orientation, merge of main, baseline test run (14 of 14).
- In progress: task 1, modular kit.
- Blocked: nothing.
- Next: rooms, floor 1.
