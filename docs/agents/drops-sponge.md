# Drops and Sponge agent

Branch `agent/drops-sponge`. Tasks: pickup drops, the Sponge enemy, and the flaky tests
(`test_drifter`, `test_run_floor`) (the user's request: placeholders everywhere, for a playtest).
State: built and tested. Every number is a placeholder.

## Done

- 2026-12-15 Sponge (`scripts/enemies/sponge.gd`, `scenes/enemies/sponge.tscn`, tuning `data/enemies.json sponge`):
  group `pulse_absorber`; pulses and the sweep leave no dots on it and never tag it, but it hears the
  pulse. Light (`silent` emitters such as the Floodlight), the focus beam and gunfire show it.
  80 health, slow, hits hard. The director sends one at 90 s, then every 120 s, one at a time.
  Sound: Drifter voice pitched down (placeholder hook). Test: `test_enemy_sponge` (19 checks).
- Pickup drops (`scripts/pickups/pickup_drops.gd`, `data/drops.json`): each `FloorLevel` has a
  `PickupDrops` child. On `floor_entered` it fills empty pickup spawns; kills on that floor can drop
  a pickup. Test: `test_pickup_drops` (15 checks), and the floor tests check the fill.
- Flaky tests: `PulseTag` counted a late jitter ray as a second pulse (`test_drifter`);
  `test_run_floor` hides upgrade picks (one paused the descent); `test_level_rooms` waits for the
  navigation map to take each room.

## Next

- Playtest the drop rates and the Sponge numbers; give the Sponge its own sounds.
- Rare exit-leak warning under `-j 4` (see `docs/tasks.md`).
