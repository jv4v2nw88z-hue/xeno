# Endings and heat agent

Branch `agent/endings-heat`. Tasks: the run's endings after Act 4, heat levels picked in the hub,
and the `test_drifter` flake (the user's request: placeholders everywhere, for a playtest).
State: built and tested. Every name, number and line is a placeholder.

## Done

- 2026-12-15 Endings (`scripts/ui/ending_screen.gd`, `data/endings.json`): the run's last floor opens a
  choice at the core; two open endings and a locked third; three placeholder lines each; the run ends
  as cleared with the ending's data bonus; meta `wins`, `endings_seen`, `cleared_characters`.
  Test: `test_run_ending` (28 checks); `test_run_floor` now picks an ending.
- Heat levels (`scripts/core/heat_rules.gd`, `data/heat.json`): 0 to 5, up / down in the hub, folded
  into `ActRules` and `PickupDrops`, data banked x (1 + bonus). Test: `test_core_heat` (23 checks).
- `test_drifter` flake: the exit leak of a moan that started while the test drained audio.
  `XenoTestScene._stop_audio` disables the tree first. 1,000 fuzzed runs before: 3 leaks; after: none.
  A rarer engine crash at quit (about 1 in 500 runs under heavy load) remains; it is Godot's, see `docs/tasks.md`.

## Next

- Real ending text, the third ending's unlock, and the real heat list (`docs/open-questions.md`).
- The hub rework (agent/hub) moves the heat selector; the hook is `HubScreen.select_heat`.
