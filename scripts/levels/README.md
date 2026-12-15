# scripts/levels/

Level scripts: grey-box setup (navigation bake, debug reveal) now, floor generation later.

`act_rules.gd` (`ActRules`): which act the run is in and that act's numbers from `data/levels.json acts`
(enemy health and speed, director pressure and cap, the act's boss objective). `RunScene` calls `ActRules.enter_floor()`
on every floor change.

`map_memory.gd` (`MapMemory`): one per floor (added by `FloorLevel`). Remembers rooms you pulse in during a run
(`GameState.meta.map_memory`, rules in `scripts/core/map_memory_rules.gd`) and draws rooms from earlier runs as faint
dotted wall lines near the player (`shaders/map_memory.gdshader`); the minimap mirrors the same mesh. Tuning in
`data/map_memory.json`. Test: `scenes/tests/test_level_map_memory.tscn`. Screenshot helper:
`tools/godot/map_memory_shot.gd`.
