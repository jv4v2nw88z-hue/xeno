# Agent 10: Leftover polish

Branch `agent/polish`. The small open items in `docs/tasks.md` that no other agent owned (the user's request:
fly through the plan, placeholders everywhere, for a playtest). All numbers and colours are placeholders.

## Done (2026-12-15)

- Colour palette as a player setting: pause menu COLOURS row, saved in `user://settings.json`, applied at once
  to the point clouds, sweep, focus beam, sensor HUD and floor grid (`SensorPalette.set_active`, `follow`,
  `Events.palette_changed`). Floor grid colours moved from the shader into `view.json` per palette.
  Test: `test_ui_palette`.
- On-screen marker for live Survey beacons in the sensor HUD (diamond, seconds left, edge arrow off screen).
  Test: `test_hud_beacon_marker`.
- Inputs `focus_beam`, `ability`, `interact`, `pause`: already working on main; README and tasks updated.
- Room-entered hook: `RoomTracker` (`scripts/levels/room_tracker.gd`), `Events.room_entered`, rooms join
  group `room`. First visit to a room of a recharging kind calls `Abilities.reset_recharge()`;
  `ability_recharge_s` removed. Tests: `test_level_room_tracker` (new), `test_player_overclock` and
  `test_player_ines` updated.
- Point cloud `clear()` on a floor change: not needed, the stairs work fades the old floor out.

## Notes

- `test_run_floor` and `test_drifter` failed once each in a `-j 4` run on main before any of this work
  (both pass alone); the full suite is run serially before the merge.
