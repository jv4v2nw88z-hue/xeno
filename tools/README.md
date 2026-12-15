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
| `gen_acts_2_4.py` | Regenerates the placeholder floors of Acts 2 to 4 in `scenes/levels/` (`python -B tools/gen_acts_2_4.py [floor_id ...]`), built from the room kit with `gen_floor_common.py` |
