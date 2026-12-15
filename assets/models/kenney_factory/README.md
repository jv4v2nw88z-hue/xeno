# assets/models/kenney_factory/

Kenney Factory Kit (CC0), downloaded on a PC (kenney.nl refuses the cloud sessions). Copy 5 to 10
`.glb` files here: a crate, a barrel, one machine, one pipe, one fence, a tank if there is one.
Keep the pack's licence file next to them and add a row per file to `docs/asset-licences.md`.

To draw one in place of a kit piece's placeholder model, add an entry to `tools/model_swaps.json`:

    {"piece": "crate", "glb": "res://assets/models/kenney_factory/<file>.glb", "yaw_deg": 0}

then run

    godot --headless --path . -s tools/glb_to_mesh.gd -- --swaps tools/model_swaps.json
    python3 -B tools/gen_kit.py

The model is fitted to the piece's collider footprint; the colliders (what the pulse paints) stay.
Good matches: `crate`, `barrel`, `pump`, `generator`, `water_tank`, `pipe_run`, `railing`.
`.glb` files go through Git LFS (`.gitattributes`).
