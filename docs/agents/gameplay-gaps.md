# Gameplay gaps agent

Branch `agent/gameplay-gaps`. Task: the open gameplay lines in `docs/tasks.md` (hit direction, last-seen
ghost, safe room, HUD list of upgrades, ricochet / heatmap / ghost trail, story grants, battery pickups),
the user's request: placeholders everywhere, for a playtest. State: built and tested. Every number and
line is a placeholder.

## Done

- 2026-12-15 Hit direction and last-seen ghosts were already built; ticked the task lines.
- 2026-12-15 Ricochet and heatmap in `PulseEmitter`, HEAT point type in `PointCloud` and the shader,
  `GhostTrail`; all three built in `mods.json` with 3 levels. Test: `test_upgrades_new_mods` (20 checks).
- 2026-12-15 Story grants after floor 1 (placeholder beats). Test: `test_upgrades_rules`.
- 2026-12-15 Battery regen toggle and cap (`pulse.json`). Test: `test_upgrades_new_mods`.
- 2026-12-15 `SafeRoomRest` (`data/safe_room.json`) and `UpgradeListHud` (`mods.json hud_list`). Test:
  `test_upgrades_safe_room` (18 checks).

## Next

- Playtest; answer "Found with the gameplay gaps" in `docs/open-questions.md`.
- Sounds for the safe room and heat dots (audio agent); a lit, dressed safe room (levels).
