# assets/models/

3D models as glTF (`.glb`), 1 unit = 1 m. Every file is logged in `docs/asset-licences.md`. Tracked with Git LFS.

Generated models are kept as text instead, with no LFS:
- `props/prop_*.tres`: kit prop meshes (`tools/blender/build_pump_hall_props.py`, `tools/glb_to_mesh.gd`).
- `characters/`, `weapons/`, `devices/`: character, weapon and scanner scenes (`.tscn` with embedded meshes),
  built by `tools/build_models.sh` (`tools/blender/build_character_models.py`, then `tools/godot/glb_to_scene.gd`).
  Rebuild: `BPY_PYTHON=/path/to/python-with-bpy tools/build_models.sh` (or with `blender` on PATH); `--render`
  also writes preview PNGs. Part and marker names are a contract (`docs/contracts.md`).
