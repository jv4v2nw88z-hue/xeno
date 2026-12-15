# Agent 9: Act 1 boss

Branch `agent/boss`. One task: a placeholder Act 1 boss with a few attack patterns, a health bar and
an act-cleared result on its death (the user's request: placeholders everywhere, for a playtest).
State: built and tested (`test_boss_fight`, 46 checks). Everything is placeholder.

## Done

- 2026-12-15 Boss floor `pump_halls_boss` ("PUMP HALLS: THE SUMP"), made by `tools/gen_pump_halls_boss.py`:
  arrival stairs (`stairs_up`), Antechamber (medium), a corridor, Arena (large). No stairs down. `data/levels.json`: floor 3's `next` is now the boss
  floor; the boss floor's `next` is "" (the act's last). Objective `kill_boss`. No exit.
- `scripts/levels/boss_floor.gd` (`BossFloor`): completes the objective on the boss's death and the
  floor after `boss_floor.clear_delay_s`.
- `scripts/enemies/boss.gd` (`Boss`, extends `Enemy`) and `scenes/enemies/boss_act1.tscn`: THE FOREMAN.
  Asleep until near; pattern slam / charge / spit / charge / spit; armour unless exposed by a scan;
  EMP partial damage; phase 2 at half health. Tuning: `data/enemies.json` `boss_act1`.
- `scripts/enemies/boss_projectile.gd` (`BossProjectile`): the spit's globs, drawn as enemy points.
- `scripts/ui/boss_health_bar.gd` (`BossHealthBar`): name and bar at the top of the screen, gold while
  exposed, "ENRAGED" in phase 2.
- Objective tracker: NONE on a boss floor once the boss is dead. Run summary: "ACT 1 CLEARED: THE BOSS IS DOWN".
- `scenes/run/run_pump_halls_boss.tscn`: a run that starts on the boss floor, for playtests.
- Tests: `test_boss_fight` (new); `test_level_pump_halls_03`, `test_hud_minimap`, `test_run_floor`
  updated for the new last floor, and `test_upgrades_run` (Agent 8's) now ends its run on the boss floor.
- Known flake: `test_drifter` ("the pulse draws its whole body once") fails now and then in a full run and
  passes alone; it was flaky before the boss work too.

## Requests to other agents

- Audio agent: `Boss.sound_cue(cue, position)` fires for wake, slam_windup, slam, charge_windup,
  charge, spit_windup, spit, phase2 and defeat. Hook real sounds and boss music to it.
- Enemy AI: the boss is an `Enemy` with its own `_think`; changes to the base hunt don't affect it,
  but changes to `take_damage`/hook signatures do.
