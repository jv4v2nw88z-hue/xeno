# Agent 10: bosses for Acts 2 to 4

Branch `agent/bosses-2-4`. Task: replace the boss stubs of Acts 2 to 4 with placeholder bosses in the
Foreman's pattern, give every boss floor stairs down after the boss dies, and add a short act-cleared
screen between acts (the user's request: placeholders everywhere, for a playtest).
State: built and tested. Every name, number, attack and line is a placeholder.

## Done (2026-12-15)

- `scripts/enemies/boss.gd`: one script for every boss. `boss_type` picks the `data/enemies.json`
  section. New attacks: lash, blink, summon, nova, beam, burrow (and erupt), pools. New data keys:
  `exposed_by`, `pulse_answer`, `pulse_answer_cooldown_s`, `phase2.pattern`, `phase2.<attack>_count_add`.
- `scripts/enemies/boss_hazard.gd` (`BossHazard`): The Deep's pools.
- `scenes/enemies/boss_act2/3/4.tscn`: THE HOST, THE ARRAY, THE DEEP (`data/enemies.json boss_act2/3/4`).
- Boss floors: `tools/gen_floor_common.py` has an objective kind `boss` (a `BossFloor` with the boss
  under Enemies); `tools/gen_acts_2_4.py` puts each act's boss in its BossArena with a locked exit,
  a safe room and stairs down; `tools/gen_pump_halls_boss.py` adds the same to Act 1's boss floor.
- `scripts/levels/boss_floor.gd`: the boss's death opens the exit; the floor ends at its ExitZone,
  except on the run's last floor (ends after `boss_floor.clear_delay_s`).
- `scripts/ui/act_cleared_screen.gd` (`ActClearedScreen`), added by `RunScene._ready`; text in
  `data/levels.json act_screen`.
- `data/levels.json`: acts 2 to 4 use `kill_boss`; the boss stub objectives are gone (and their lines in `data/hud.json`).
- Run scenes `run_crew_quarters_03`, `run_survey_labs_03`, `run_cavern_03` start on each boss floor.
- Tests: `test_boss_act2/3/4` (one script, `test_boss_acts.gd`) and `test_act_cleared_screen` (new);
  `test_boss_fight`, `test_level_acts`, `test_run_acts`, `test_run_floor`, `test_hud_minimap` updated.

## Requests to other agents

- Audio agent: new `Boss.sound_cue` cues (each also as `<attack>_windup`): lash, blink, summon, nova,
  beam, burrow, erupt, pools. `ActClearedScreen.sound_cue`: `act_cleared`, `act_next`.
- Levels: the boss arenas are the kit's `large` room; set dressing and a cavern look are still open.
