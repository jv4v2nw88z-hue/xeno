# Agent 6: Stairs and floor descent

Branch `agent/transition`. Stairwell rooms and the descent between floors (docs/decisions.md
2026-12-14 and 2026-12-15). Started by the first descent agent (levels part, WIP commit 235352b);
finished by the cloud orchestrator on 2026-12-15.

## Done
- 2026-12-14 `kit_stairs`, `stairs_down` / `stairs_up` rooms, floors 01-03 end at a down staircase, 02-03 begin at arrival stairs; `test_level_rooms` checks the stair kinds (235352b).
- 2026-12-15 Merged main (minimap). The descent in `RunScene`; `Player.descending` with the walk (bob, lean, turn); `PointCloud.fade_out_before` and the shader cutoff; grid hole over the down flight; PlayerSpawn on floors 2-3 on the arrival landing; `test_run_floor` checks the whole descent; `test_level_floor` checks the spawn at the foot; `LevelRules.wait_for_navigation` waits for the first map sync (it queried too early once).

## Decisions
- See docs/decisions.md 2026-12-15.

## Found tasks
- See docs/tasks.md "Found during the slice".

## Status
- Done: stairs, descent, walk animation. Full suite 44 of 44 (Linux, Godot 4.8 headless).
- Next: playtest the descent numbers; the safe room's mod pick between floors.
