# Camera agent

Branch `agent/camera`. Task (Brian, 2026-12-15): make the camera "look and move like" the one in the Fab
"Defender" twin-stick template. The listing says only that it has an adaptive camera that tracks and follows
the player; it has no settings or written camera details, and its videos could not be watched from here.
State: built and tested. Every number is a placeholder.

## Done

- 2026-12-15 Adaptive mode in `scripts/player/top_down_camera.gd` (default), `fixed` keeps the first camera.
  Tuning: `data/view.json camera_*` (new keys listed in `_placeholder`). Test: `test_camera_adaptive`
  (32 checks); `test_lidar_camera` now runs the fixed mode; `test_lidar_camera_smoothing` runs adaptive.
- 2026-12-15 `PlayerHud.DamageArrows` centres on the player's spot on screen.

## Decisions

- See `docs/decisions.md`, "An adaptive top-down camera".

## Found tasks

- [ ] Pause-menu toggle for `user://settings.json "camera_mode"`.
- [ ] Playtest the feel (smooth time, leads, zoom range, pitch, kick).

## Status

- Done: adaptive camera, fixed fallback, test.
- Next: playtest tuning.
