# Agent 4: Levels and asset pipeline

State summary (2026-12-14, after tasks 1 to 6 and the merge of main at a26c1a0):
1. Kit (12 pieces), six rooms and Pump halls floor 1 are built, tested and merged into main (7e9284c); floor 1 now emits `Events.floor_completed`.
2. Suite: 28 of 28 scenes pass on `agent/levels` after merging main (Agents 1, 2 and 5's work included).
3. Generator notes (task 4), Blender scripts (task 5) and the CC0 shortlist (task 6) are in this log; Blender and the pack import need a person.
4. Agent 5 did the Events signal, groups, `.gitignore` and tasks.md requests; still open: run scene wiring (Agent 5 is on it) and folding the Blender steps into docs/11.
5. Next by the roadmap: Pump halls floors 2 and 3 from the same rooms.

## Done
- 2026-12-14 Task 1: modular kit, 12 pieces in `scenes/levels/kit/` from `tools/gen_kit.py` (helpers in `tools/gen_common.py`); `LevelRules` layer checks; `test_level_kit`; `test_grey_box` now checks the layer rule on every scene under `scenes/levels/`. (5effac0)
- 2026-12-14 Task 2: six rooms (small, medium, large, corridor, junction, safe) in `scenes/levels/rooms/` from `tools/gen_rooms.py`; `RoomModule` (sockets, spawns, sealing, own bake); `test_level_rooms`. (49f1c66)
- 2026-12-14 Task 3 (c39c1da): Pump halls floor 1, `scenes/levels/pump_halls_01.tscn` from `tools/gen_pump_halls_01.py`: 11 rooms, 10 doorways, generator objective (`InteractPoint`, hold E 2 s), `LockedExit` that sinks when `Events.objective_completed("restore_power")` fires, safe room with `ExitZone` behind it, 10 pickups on markers (5 ammo, 3 medkits, 1 battery, 1 Overcharge). Root script `FloorLevel` (extends `GreyBoxLevel`). `data/levels.json` (new). `test_level_pump_halls`.
- 2026-12-14 Task 4 (aaf9286): how a room-stitching generator would use the rooms (section below). Not built.
- 2026-12-14 Task 5: Blender pipeline in `tools/blender/` (`xeno_export.py`, `build_pump_hall_props.py`), Godot import script `scripts/levels/unseen_import.gd` with `LevelRules.apply_layer_rules` (checked in `test_level_kit`). Blender is not on this PC and no Blender MCP is connected, so the generator and water tank were not modelled; the scripts are ready for a person to run (steps below). Python parts checked without Blender (syntax, axis conversion, name rules).
- 2026-12-14 Task 5 and 6 commit: 585f413.
- 2026-12-14 Merged main (a26c1a0); `FloorLevel` now emits `Events.floor_completed(floor_id)` instead of its own signal; `test_level_pump_halls` listens on `Events`.
- 2026-12-14 Merged main (9b1f019). Fixed a flaky `test_level_kit` ("not: corner", seen once by Agent 2): pieces now stand on pulse bin centres, and a new check asserts each is wider than one bin. 20 of 20 runs pass; suite 38 of 38.
- 2026-12-14 Task 6: CC0 shortlist and import steps (section below). Nothing downloaded or imported, per the orchestrator.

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
- 2026-12-14: `test_level_kit` places each piece on a pulse angle-bin centre (`data/pulse.json angle_bins`, the emitter's (cos a, 0, sin a) convention) instead of at even 30 degree steps. Why: each bin casts one slot ray at a random angle inside the 2 degree bin, and jitter rays only follow a slot hit; the 0.6 m corner at 11 m (about 3.1 degrees) could straddle a bin edge and draw no hit (rare, about 2 %). On a bin centre, any piece wider than one bin (0.38 m at 11 m, now checked) always takes that bin's slot rays. Alternatives: seeding the RNG (hides the edge case instead of removing it), a lower point threshold (weaker test).
- 2026-12-14: `test_grey_box` instances every `.tscn` under `scenes/levels/` and checks both layer rules with `LevelRules`, so any new piece, room or floor is covered without editing the test. Pickups (group `pickup`, Agent 3) keep physics layer 4.

## How a generator would use the rooms (task 4, not built)

Levels are still an open question (hand-built rooms stitched by a generator, or fully procedural).
The rooms are built so the first option costs little. `tools/gen_pump_halls_01.py` `check_layout()`
already does the checking half offline; a run-time generator in GDScript would mirror it.

**What it reads from a room** (instance the scene; it need not be in the tree):
`RoomModule.size_cells` (x, z), `room_kind`, `is_safe_room`, `get_open_sockets()` (local position;
outward direction = the marker's -Z), `get_enemy_spawns()`, `get_pickup_spawns()`,
`get_objective_spots()`. Per-room weights and tags (act, "corridor", "leaf only") would go in
`data/levels.json`, not in the scenes.

**Grid and placement rules**
- One occupancy grid of 2 m cells per floor. A room fills `size_cells` (x and z swap at yaw 90/270).
  Rooms may share an edge line, never a cell.
- Yaw is 0, 90, 180 or 270. The origin is the room centre, a grid vertex (even cell counts), so any
  turn keeps the room and its sockets on the grid.
- Two rooms join where a socket of each sits at the same point with opposite outward directions.
  Every doorway is the same size (2 cells, 2 m clear), so any socket fits any socket. If a second
  door size arrives, sockets get a `width_cells` meta and only equal widths join.
- The 2 x 2 m square inside each socket is kept clear (tested), so a generator never checks props.

**Stitching, step by step**
1. Seeded RNG (seed in the run state, so a run can be replayed). Start room at (0, 0).
2. Keep a list of open sockets. Take one; pick a room kind by weight; pick one of its sockets and the
   yaw that turns that socket to face the open one; the room centre is then
   `open_socket_pos - rotate(yaw, room_socket_local)`. Reject on any cell overlap and try another
   socket, yaw or kind; after N tries give up on that socket (it gets sealed).
3. After placing, link any other socket of the new room that lands on an open socket (loops).
4. Stop at the room budget (8 to 12 on floor 1). Seal every unlinked socket by setting
   `sealed_sockets` on the room before `add_child` (the room swaps those doorways for wall in `_ready`).
5. Floor rules: exactly one safe room, a leaf (one used socket) at the greatest door distance from the
   start, with the `LockedExit` on its doorway and the `ExitZone` inside; the objective in a room with
   an `objective_spot`, at least half the floor's door distance from the start and not next to the
   safe room; at most two corridors in a row; only a few dead ends.
6. Content: the objective machine on the objective spot and the `InteractPoint` at its machine-local
   offset; pickups from a per-floor budget (ammo, medkits, one battery, maybe one power-up) on
   `pickup_spawn` markers, weighted away from the start; enemies stay with the director, which reads
   `enemy_spawn` markers.
7. Bake once: every room sits under the floor's `NavigationRegion3D`, which parses them all, so
   doorways join. Wait for the map (`LevelRules.wait_for_navigation`) before anything paths.
8. Validate with the same checks as `test_level_pump_halls` (sockets paired, every room reachable,
   pickups on markers, layer rules) and reroll the seed on failure.

**Missing before it can be built:** more room kinds per act (6 now), room weights and budgets in
`data/levels.json`, whether a second door size exists, and the open question itself.

## Blender pipeline (task 5): steps for docs/11-asset-pipeline.md

Not run yet: Blender isn't installed here. Needs Blender 4.x on PATH.

1. **Units.** Scene > Units: Metric, Unit Scale 1.0. Model Z-up; 1 unit = 1 m. Props have their origin
   at the bottom centre, on the floor (Z = 0). Forward (Godot -Z) is Blender +Y.
2. **One collection per exported file**, named like the file: `prop_generator` -> `prop_generator.glb`.
3. **Names:** `snake_case`. Drawn meshes have no suffix. Colliders carry a Godot import suffix:
   `-convcolonly` (convex, collider only; use one simple hull per part, like the kit pieces),
   `-colonly` (trimesh, collider only), `-col` on a drawn mesh adds a trimesh collider to it (level
   chunks only), `-navmesh`, `-noimp`. Level art must have at least one collider.
4. **Block-out from the kit (optional):** `blender --background --python tools/blender/build_pump_hall_props.py -- --out assets/models/pump_halls/pump_hall_props.blend`
   builds `prop_generator` and `prop_water_tank` from the same sizes as `tools/gen_kit.py` (one
   joined mesh plus one `-convcolonly` hull per kit part, plain grey/blue materials). Model over it.
5. **Export:** `blender --background <file>.blend --python tools/blender/xeno_export.py -- --collection prop_generator --out assets/models/pump_halls/prop_generator.glb`
   (`--max-tris 10000` for characters, `--no-collision` for non-level art). It checks units, names
   and suffixes, that a collider exists, the triangle budget (2,000 for props) and the origin; applies
   rotation and scale; exports GLB, +Y up, modifiers applied, no cameras or lights. Any failed check
   writes nothing and exits 1.
6. **Import in Godot:** select the `.glb` > Import dock > Import Script =
   `res://scripts/levels/unseen_import.gd` > Reimport. Every mesh goes to render layer 2 only and every
   collider to physics layer 1, mask 0 (`LevelRules.apply_layer_rules`). Commit the `.glb` (Git LFS)
   with its `.import` file; log the licence (none needed for our own models).
7. **Use it:** for the lit layer, the `.glb` mesh can replace the black meshes of a kit piece while the
   kit piece's box colliders stay (their silhouette is tuned for the pulse). For whole level chunks
   (`lvl_*.glb`), the imported colliders are the level; check the dots with a pulse, as
   `test_level_kit` does.

## Lit-moment art prep (task 6): CC0 shortlist

Nothing is on this PC and agents may not download, so no pieces were imported. Licences read from
the publishers' pages on 2026-12-14; check them again on download.

| Pack | Licence | Formats | Why | Link |
| --- | --- | --- | --- | --- |
| **Pick: Kenney Factory Kit** (2026, 140+ models) | CC0 | Kenney kits ship GLB/FBX/OBJ | Industrial factory theme, Kenney's clean low-poly look, one consistent grid; closest to screenshot 2's machines, crates and barrels. Contents seen only in the release posts: check pipes and tanks before relying on them. | https://kenney.nl/assets (search "Factory Kit") |
| Quaternius Modular Sci-Fi MegaKit (Standard, free part) | CC0 | FBX, OBJ, glTF | 270+ grid-based walls, floors, doors, columns, props; a lot of kit for free. More sci-fi than industrial; the free tier is only part of it. | https://quaternius.com/packs/modularscifimegakit.html |
| Quaternius Ultimate Modular Sci-Fi Pack | CC0 | FBX | Older modular interiors and props; FBX only (convert in Blender). | https://quaternius.com/packs/ultimatemodularscifi.html |
| ambientCG or Poly Haven metal / diamond-plate textures | CC0 | PNG PBR | The diamond-plate floor none of the packs promise. | https://ambientcg.com, https://polyhaven.com |

**Our kit vs what to look for (matches and gaps, to confirm on download):**
- crate, barrel: very likely in a factory kit (match).
- generator: factory machines should stand in (likely match); otherwise the Blender block-out above.
- pipe run, railing: look for pipe and fence pieces; if missing, model from the block-out (gap risk).
- water tank (blue, Pump halls): no pack promises one (gap: model it from `build_pump_hall_props.py`,
  blue material).
- floor tile with diamond plate: gap in every pack: a CC0 diamond-plate texture on our 2 m tile.
- wall, wall with doorway, corner, pillar: MegaKit has these, sci-fi styled; Factory Kit probably
  not (gap risk). Pick one wall style for all four.
- ramp: MegaKit has platforming pieces (likely match).

**Import test for a person (5 to 10 pieces):** download the Factory Kit zip from kenney.nl into a new
empty folder outside the repo; check `License.txt` says CC0; copy crate, barrel, one machine, one pipe,
one fence (and a tank if there is one) `.glb` files to `assets/models/kenney_factory/`; open Godot;
set Import Script `res://scripts/levels/unseen_import.gd` on each and reimport; check the size
against the 2 m grid (scale in the import settings only if Kenney's unit is not 1 m); add a row per
file to the licence table below; commit with the `.import` files. Note the matches and gaps here.

## Found tasks
- [ ] Agent 5's `RunScene` names two Drifter spawns (`DrifterSpawnCorridor`, `DrifterSpawnFar`) that floor 1 doesn't have; floor 1 should place enemies from `FloorLevel.get_markers(&"enemy_spawn")` (Requests to Agent 5).
- [ ] Floors 2 and 3 of the Pump halls (roadmap): same kit and rooms, new layouts; a second objective type (keycard, log) needs a new `objectives` entry and maybe a pickup-like key.
- [ ] The kit's ramp is in no room yet: the pulse measures ray heights from the emitter and assumes flat floors (docs/decisions.md), so raised floors need a lidar check first.
- [ ] Blender: run `build_pump_hall_props.py` and `xeno_export.py` once Blender is installed (or a Blender MCP is connected), model the generator and water tank over the block-out, and import them with `unseen_import.gd`. The scripts have not run in Blender yet.
- [ ] Lit layer: import the 5 to 10 test pieces from the pick above and record matches and gaps.
- [x] `tools/__pycache__/` in `.gitignore` (Agent 5, a26c1a0).

## Requests to Agent 5
- Run scene: load `res://scenes/levels/pump_halls_01.tscn` (root `FloorLevel`, which `extends GreyBoxLevel`, so the existing `as GreyBoxLevel` cast and `get_spawn("PlayerSpawn")` work). Place enemies on `level.get_markers(&"enemy_spawn")` (16 markers, none in the safe room) instead of the `ENEMY_SPAWNS` names, which floor 1 doesn't have (`get_spawn` would `push_error`). Floor list and scene path: `data/levels.json` `floors`.
- New signal `Events.floor_completed(floor_id: String)`: the player reached the floor's `ExitZone` after its objective. Why: the run scene needs to end the floor (safe room, mod pick, next floor). Done in a26c1a0; `FloorLevel` now emits it.
- `docs/contracts.md` groups to add: `safe_room` (the safe room's `SafeZone` Area3D, mask player; the director should leave it alone), `door` (`LockedExit`; for Agent 1's amber accent), `exit_zone` (`ExitZone`), `interact_point` (`InteractPoint`), `objective_spot` (Marker3D where a floor's objective machine stands). Done in a26c1a0. And: navigation maps update a few physics frames after a floor loads (Godot 4.8 async map sync), so paths asked for on the first frames come back empty.
- `.gitignore`: add `__pycache__/` (the Python generators make `tools/__pycache__/`). Done in a26c1a0.
- `docs/tasks.md`: tick kit, rooms, Pump halls floor 1; add the found tasks above.
- `docs/11-asset-pipeline.md`: fold in "Blender pipeline (task 5)" below (steps 1 to 7), and the scripts `tools/blender/xeno_export.py`, `tools/blender/build_pump_hall_props.py`, `scripts/levels/unseen_import.gd`.
- `docs/asset-licences.md`: no third-party asset was added (nothing downloaded). The CC0 shortlist is under "Lit-moment art prep (task 6)".

## Requests to other agents
- Agent 1: paint pulse points on bodies in group `door` (the `LockedExit`) in the pickup amber, as docs/08-art-audio.md says doors use the accent colour. It is an `AnimatableBody3D` on physics layer 1.
- Agent 2: the director can read spawns from group `enemy_spawn` (Marker3D on the floor, inside rooms) and should skip the `safe_room` zone. `Events.objective_completed("restore_power")` arrives with a 30 m `Events.noise_made` from the generator, a natural surge trigger. Room kinds are on `RoomModule.room_kind` if spawn rules differ per room.

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |

## Blocked
- Blender modelling (task 5) and the CC0 import test (task 6) need a person: Blender isn't installed, no Blender MCP is connected, and agents may not download. Steps are above.

## Status
- Done: tasks 1 to 6; floor 1 runs from the hub on main (9b1f019, merged here); `test_level_kit` flake fixed (bin-centred pieces, 20 of 20 runs); suite 38 of 38.
- In progress: nothing.
- Blocked: Blender modelling and the 5 to 10 piece CC0 import test need a person (no Blender, no downloads); steps in this log.
- Next: Pump halls floors 2 and 3 from the same rooms, when the orchestrator says so.
