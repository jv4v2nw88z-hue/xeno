# tools/

Helper scripts that are not part of the game: the headless test runner, the stress-test runner, Blender export scripts.

| Script | What |
| --- | --- |
| `run_tests.ps1` | Runs every `scenes/tests/test_*.tscn` headless; exit code = failed scenes |
| `run_stress_test.ps1` | Windowed 200,000-point stress test at 1080p; writes `docs/stress-test-latest.md` |
| `run_tests.sh` | Linux/macOS twin of `run_tests.ps1` (`tools/run_tests.sh [test_name]`, Godot on PATH or `$GODOT`) |
| `gen_sfx.py` | Regenerates the placeholder sounds in `assets/audio/sfx/` (`python tools/gen_sfx.py`, needs numpy). Synthesized, no samples. Run `gen_horror_sfx.py` after it |
| `gen_horror_sfx.py` | The horror sound pass (`python tools/gen_horror_sfx.py`, needs numpy and scipy): deep ping, wet footsteps, moans, groans, drips, room tone, deeper drone, and every other `gen_sfx.py` sound pitched down and darkened. Synthesized, no samples |
| `gen_grey_box_01.py` | Regenerates `scenes/levels/grey_box_01.tscn` (`python tools/gen_grey_box_01.py scenes/levels/grey_box_01.tscn`) |
| `blender/build_pump_hall_props.py` | Builds the kit props in Blender (or the `bpy` module) from `gen_kit.py`'s parts and exports a checked `.glb` each (`--all --export-dir build/props`); see `docs/11-asset-pipeline.md` |
| `glb_to_mesh.gd` | Turns those `.glb` files into text meshes in `assets/models/props/` (`godot --headless --path . -s tools/glb_to_mesh.gd -- build/props assets/models/props`); `gen_kit.py` then draws them. `-- --swaps tools/model_swaps.json` fits downloaded models (CC0 packs) to kit pieces instead |
| `gen_dressing.py` | Set dressing: places each act's kit props in a floor's rooms, clear of lanes, doors and spawns (called by every floor generator; rerun those to redress). Checked by `test_level_dressing` |
| `gen_acts_2_4.py` | Regenerates the placeholder floors of Acts 2 to 4 in `scenes/levels/` (`python -B tools/gen_acts_2_4.py [floor_id ...]`), built from the room kit with `gen_floor_common.py` |
| `blender/meshy_prepare.py` | Meshy AI downloads in headless Blender: merges clip GLBs onto the shared rig, renames clips, decimates to the budget, shrinks textures, scales and places static models (`--base`, `--anim file.glb=Name`, `--out`; see `docs/meshy-workflow.md`) |
| `godot/meshy_check.gd` | Checks Meshy GLBs before they come in (budget, shared rig, clips, size): `godot --headless --path . -s res://tools/godot/meshy_check.gd -- <file.glb>`; exit code = files with problems |
| `meshy/apply_import_settings.py` | Sets Xeno's import settings (scale, texture size limit, import hook) on a Meshy GLB Godot has imported once (`python -B tools/meshy/apply_import_settings.py <file.glb>`, `--check` to only report) |
| `meshy/meshy_api.py` | Command line for Meshy's REST API v2 (text/image to 3D, remesh, rig, animate, wait, download). Key from `MESHY_API_KEY` only; `--dry-run` needs none. Offline tests: `python -B -m unittest tools/meshy/test_meshy_tools.py` |

## End-to-end playtest bot (`tools/playtest/`)

`e2e_bot.tscn` plays the whole game through its real scenes: title, settings, hub (tabs, characters,
shop), a run floor by floor (objectives, keycards, safe rooms, upgrade picks, bosses, stairs), save
and resume at the first loadout screen, an ending, the summary and back to the hub. It writes a JSON
report (issues, engine errors and warnings with where they happened, per-floor stats) to
`user://e2e_report_<tag>.json`. It is not part of `run_tests.sh`.

```
godot --headless --path . --fixed-fps 60 res://tools/playtest/e2e_bot.tscn -- mode=god seed=1
godot --headless --path . --fixed-fps 60 res://tools/playtest/e2e_bot.tscn -- mode=real seed=2 character=okafor max_floors=5
godot --headless --path . --fixed-fps 60 res://tools/playtest/e2e_bot.tscn -- start_floor=crew_quarters_03 max_floors=1
xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 60 res://tools/playtest/e2e_bot.tscn -- mode=god shots=/tmp/shots fast=1
```

All options are listed at the top of `e2e_bot.gd`. First results: `docs/playtest/report-2026-12-15.md`.
