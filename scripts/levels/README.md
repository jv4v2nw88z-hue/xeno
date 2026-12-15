# scripts/levels/

Level scripts: grey-box setup (navigation bake, debug reveal) now, floor generation later.

`act_rules.gd` (`ActRules`): which act the run is in and that act's numbers from `data/levels.json acts`
(enemy health and speed, director pressure and cap, the act's boss objective). `RunScene` calls `ActRules.enter_floor()`
on every floor change.
