# tools/

Helper scripts that are not part of the game: the headless test runner, the stress-test runner, Blender export scripts.

| Script | What |
| --- | --- |
| `run_tests.ps1` | Runs every `scenes/tests/test_*.tscn` headless; exit code = failed scenes |
| `run_stress_test.ps1` | Windowed 200,000-point stress test at 1080p; writes `docs/stress-test-latest.md` |
| `gen_sfx.py` | Regenerates the placeholder sounds in `assets/audio/sfx/` (`python tools/gen_sfx.py`, needs numpy). Synthesized, no samples |
| `gen_grey_box_01.py` | Regenerates `scenes/levels/grey_box_01.tscn` (`python tools/gen_grey_box_01.py scenes/levels/grey_box_01.tscn`) |
| `blender/build_pump_hall_props.py` | Builds the kit props in Blender (or the `bpy` module) from `gen_kit.py`'s parts and exports a checked `.glb` each (`--all --export-dir build/props`); see `docs/11-asset-pipeline.md` |
| `glb_to_mesh.gd` | Turns those `.glb` files into text meshes in `assets/models/props/` (`godot --headless --path . -s tools/glb_to_mesh.gd -- build/props assets/models/props`); `gen_kit.py` then draws them. `-- --swaps tools/model_swaps.json` fits downloaded models (CC0 packs) to kit pieces instead |
| `gen_dressing.py` | Set dressing: places each act's kit props in a floor's rooms, clear of lanes, doors and spawns (called by every floor generator; rerun those to redress). Checked by `test_level_dressing` |
| `gen_acts_2_4.py` | Regenerates the placeholder floors of Acts 2 to 4 in `scenes/levels/` (`python -B tools/gen_acts_2_4.py [floor_id ...]`), built from the room kit with `gen_floor_common.py` |
