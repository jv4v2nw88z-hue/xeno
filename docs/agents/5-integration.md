# Agent 5: Integration and QA lead

State summary (2026-12-14, start of the multi-agent run):
1. `main` at 594bf59 (five-agent plan) passed all 13 headless test scenes before any change.
2. Phase 1 pulse prototype is built; stress test PASS (about 245 fps, 0.6 ms GPU, 200k points).
3. **No playtest is logged yet** (`docs/playtest-log.md` has only the template): the phase 1 gate is not done.
4. 17 regenerated `assets/audio/sfx/*.wav` files were uncommitted on `main`; moved to `git stash` ("pre-orchestrator: regenerated sfx wavs...") so `main` is clean. Not dropped.
5. Done in task 1: `docs/contracts.md`, six slice signals plus `camera_shake_requested`, `debug_overlay` (F3), bus layout, `GameState.selected_character`, `test_core_contracts`.
6. Worktrees: `..\xeno-lidar`, `..\xeno-enemies`, `..\xeno-player`, `..\xeno-levels` on `agent/<name>`.
7. Agents 1–4 run as background subagents, briefed with their prompt from `docs/agent-prompts.md`.
8. Vertical slice still missing: floor 1, director, Stalker/Mimic, sensor HUD, heat/Overclock, audio buses in use, pause menu.
9. Remaining Agent 5 work: wire the run scene to floor 1, character select, Windows export preset, perf runs, playtest plan.
10. Nobody pushes. Only Agent 5 merges into `main`.

## Done
- 2026-12-14 Task 1: contracts, signals, input action, audio buses, `docs/agents/` (9b3d4e1)
- 2026-12-14 Task 4 (partial): Windows export preset with `data/*.json` included; a test `--export-pack` holds all nine data files. The `.exe` is not built: Godot 4.8 export templates are not installed (needs the owner's OK to download) (54de2fe)
- 2026-12-14 Task 3 (start): hub character select from `data/characters.json`; `RunScene` takes any level root with `get_spawn()` (54de2fe)
- 2026-12-14 Task 3: the hub's run is Pump halls floor 1 with WARDEN-7, the AI director, camera, sensor HUD and run summary (`scenes/run/run_pump_halls_01.tscn`). `floor_completed` ends the run as cleared (FLOOR CLEARED summary). `test_run_floor` survives 30 s headless and clears the floor (69266d4)
- 2026-12-14 Physics interpolation on (Agent 1's bench: free); saved volumes apply at boot (9b1f019)
- 2026-12-14 Task 5: stress test re-run on the slice build; floor 1 surge bench `scenes/tests/bench_floor_surge.tscn` (results below)
- 2026-12-14 Task 6: `docs/playtest-plan.md` (563b3a8)
- 2026-12-14 Task 4: with the owner's OK, installed the Godot 4.8.stable export templates (official release, SHA-512 checked against SHA512-SUMS.txt) and built `builds/windows/Xeno.exe` (99.7 MB + 1.4 MB `.pck`). The release build starts headless and windowed (Vulkan, RTX 3070 Ti) with no errors; the pack holds `data/*.json`.
- 2026-12-14 Blender: already installed through Steam (5.3.1, latest; winget's download from blender.org got 403). Ran Agent 4's pipeline end to end; see `docs/11-asset-pipeline.md`.

## Found tasks
- [ ] `test_power_ups` printed one engine error/warning once while five suites ran at the same time; it passed 2 of 2 reruns alone. Likely the known Jolt job-limit flake under load. Capture the full line if it repeats.

## Decisions
- 2026-12-14: Screen shake goes through `Events.camera_shake_requested`, because the camera is Agent 1's and hit feedback is Agent 3's. Alternatives: give Agent 3 the camera (splits Agent 1's framing work).
- 2026-12-14: WARDEN-7 heat joins Agent 1's `PulseEmitter` through a `scanner_power` group interface (see contracts). Alternatives: Agent 3 edits `pulse_emitter.gd` (ownership clash).
- 2026-12-14: A disguised Mimic leaves group `enemy` and joins `disguised`, so the lidar and gun need no change. Side effect: a disguised Mimic can't be shot. Alternatives: a `disguised` flag every scanner checks.
- 2026-12-14: New data split by owner to avoid JSON merge conflicts: `data/feedback.json` (Agent 3), `data/levels.json` (Agent 4), `"focus_beam"` in `pulse.json` (Agent 1), `"director"` in `enemies.json` (Agent 2).

## Requests handled
- Agent 3 dodge action: done in 892cf8e
- Agent 2 signals (threat, surge, fake blip) and F3 overlay action: done in 9b3d4e1
- Agent 4 `floor_completed` signal, new groups in contracts, nav-sync note, `__pycache__/`: done in a26c1a0
- Agent 4 and Agent 2 run-scene wiring (floor 1, Director beside the level, enemy_spawn markers): done in 69266d4 (the Director owns spawning; no fixed enemies)
- Agent 4 Blender steps into `docs/11-asset-pipeline.md`: done in 3e32d97
- Agent 1 physics interpolation: done in 9b1f019
- Agent 3 character select from characters.json keys: done in 54de2fe; `PauseSettings` applied at boot and licence rows: done in 9b1f019

## Merges
- 2026-12-14 agent/enemies cf83a56 (Enemy base class) -> 708b80e, 15/15 pass
- agent/lidar -> 6178dff (camera, HUD, ghosts, focus beam), 19/19
- agent/enemies -> 24a15be (Stalker, Mimic, Listener), 22/22
- agent/player -> 50ffe2e: **failed** 4 scenes; reverted (ae9598f), see Sent back
- agent/levels -> 7e9284c (kit, rooms, floor 1), 25/25
- agent/enemies -> ad412af (Swarm, director, horror tools), 28/28
- agent/lidar -> 7d044e0, dff10e7 (palettes, ray-cost bench, per-player scanner power), 31/31
- agent/levels -> 62c122c (Blender scripts, import rule), 31/31
- revert of the revert f29a0e0, then agent/player -> 8b696cf, c87378f (heat, Overclock, footsteps, feedback, music, pause menu, Ines stub), 36/36, 37/37, 38/38
- agent/enemies -> f8cb949 (deterministic test_drifter), 38/38

## Sent back
- 2026-12-14 agent/player (50ffe2e): test_pulse and test_lidar_focus_beam failed deterministically because `PulseEmitter`/`FocusBeam` found `scanner_power` tree-wide and picked up WARDEN-7's heat. Ruled: scanner power is per player (contracts). Fix sent to Agent 1 (bfcf79a). test_drifter and test_player_audio failures were load flakes; Agent 2 and Agent 3 made both deterministic. Reverted with `git revert -m 1` (ae9598f), then re-applied (f29a0e0) once the fix landed.

## Performance
- 2026-12-14 Stress test on the slice build: PASS, 245 fps, 1% low 232, GPU 0.4-0.6 ms, 200k points (`docs/stress-test-latest.md`).
- 2026-12-14 Floor 1 surge bench (`scenes/tests/bench_floor_surge.tscn`, 120 s, 1080p, vsync off, RTX 3070 Ti): 241 fps average, 1% low 188 (surge only), worst frame 8.6 ms, physics 2.3 ms (Godot monitor), 63 draw calls, up to 35,100 live points and 14 enemies, 3 surges.
- 2026-12-14 After Agent 1's ray budget (d51eeac), same bench: 245 fps average, 1% low 226 (surge only), worst frame 5.5-5.9 ms, physics 1.65 ms, 59 draw calls, 35,274 live points, 14 enemies (`docs/bench-floor-surge-latest.md`). Stress test PASS, 245 fps, 1% low 241.

## Status
- Done: tasks 1, 3, 4, 5, 6
- In progress: final merges of Agents 1 and 2, the orchestrator report
- Blocked: nothing
- Next: run the playtest plan
