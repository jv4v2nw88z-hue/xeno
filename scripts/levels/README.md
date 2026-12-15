# scripts/levels/

Level scripts: grey-box setup (navigation bake, debug reveal) now, floor generation later.

`act_rules.gd` (`ActRules`): which act the run is in and that act's numbers from `data/levels.json acts`
(enemy health and speed, director pressure and cap, the act's boss objective). `RunScene` calls `ActRules.enter_floor()`
on every floor change.

`map_memory.gd` (`MapMemory`): one per floor (added by `FloorLevel`). Remembers rooms you pulse in during a run
(`GameState.meta.map_memory`, rules in `scripts/core/map_memory_rules.gd`) and keeps an outline mesh of their walls,
which only the minimap draws (`shaders/map_memory.gdshader`), in this run and every later one. Tuning in
`data/map_memory.json`. Test: `scenes/tests/test_level_map_memory.tscn`. Screenshot helper:
`tools/godot/map_memory_shot.gd`.
