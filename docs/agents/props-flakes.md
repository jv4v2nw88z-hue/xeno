# Props and flakes agent

Branch `agent/props-flakes`. Tasks: the `test_grey_box` navigation flake, the Jolt warning in
`test_passive_sweep`, the Pump halls generator and water tank over the block-outs, then (the user's
"use public assets and render the rest in Blender") props for the other acts and the CC0 art test.
State: built and tested. Every model is a placeholder.

## Done

- 2026-12-15 `test_grey_box` flake: the navigation region and map synced on worker threads after the
  test's settle frames under load (12 of 48 runs at 12 at once). The test syncs its own region and map
  on the main thread; 156 of 156 runs pass. See `docs/decisions.md`.
- Jolt "job system exceeded the maximum number of jobs" in `test_passive_sweep`: Godot's bug
  (godotengine/godot#110724, open, confirmed; a fixed pool of 2,048 jobs and no setting). Nothing to
  change here; 64 of 64 runs at 12 at once were clean.
- Generator and water tank: more detailed colliders (what the pulse paints) in `tools/gen_kit.py`, and
  Blender models drawn by the kit pieces (`assets/models/props/prop_generator.tres`, `prop_water_tank.tres`).
- Six new kit pieces for Acts 2 to 4, colliders and Blender models: `lockers`, `bunk`, `lab_bench`,
  `server_racks`, `boulder`, `stalagmite`. Not placed in rooms yet (the rooms' generator is being changed by
  agent/levels-camera).
- Pipeline: Blender 5.3.1 as the PyPI `bpy` module (blender.org is blocked from the cloud),
  `build_pump_hall_props.py --all --export-dir`, `tools/glb_to_mesh.gd` (glb to text mesh, no LFS).
  Steps in `docs/11-asset-pipeline.md`.
- `test_level_kit` checks every Blender mesh is drawn by its piece; it pulses all 20 pieces.

## Assets the cloud couldn't download (for a session on Brian's PC)

kenney.nl, polyhaven.com (and its API) and download.blender.org refuse connections from the cloud
sessions. Placeholder Blender models stand in meanwhile. On a PC, download each into a new empty
folder outside the repo, check the licence file says CC0, then copy the pieces in:

| Asset | Official page | Licence | Goes in | Use |
| --- | --- | --- | --- | --- |
| Kenney Factory Kit (crate, barrel, one machine, one pipe, one fence, a tank if there is one) | https://kenney.nl/assets (search "Factory Kit") | CC0 | `assets/models/kenney_factory/` | The lit-moment art test (5 to 10 pieces, steps in `docs/agents/4-levels.md`) |
| A diamond-plate metal texture (PBR, 1K or 2K) | https://polyhaven.com (Textures) or https://ambientcg.com | CC0 | `assets/textures/diamond_plate/` | The lit layer's floor tile |
| Quaternius Modular Sci-Fi MegaKit (free part), only if the Factory Kit has no walls | https://quaternius.com/packs/modularscifimegakit.html | CC0 | `assets/models/quaternius_scifi/` | Walls, doors, columns for the lit layer |

Add a row per file to `docs/asset-licences.md` before committing, and commit `.glb` files through Git LFS
(`.gitattributes` already routes them).

## Next

- Place the Acts 2 to 4 props in rooms (per-act dressing).
- Real art over the eight placeholder models; the lit layer that would draw them (roadmap).
