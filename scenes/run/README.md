# scenes/run/

Run scenes: one floor each, rooted in `RunScene` (`scripts/core/run_scene.gd`), which puts the
player and enemies on the level's spawn markers and starts the run. `run_grey_box.tscn` is the only
one so far. The hub (`scenes/hub/hub.tscn`) loads it; death shows `RunSummary` and returns there.

`run_crew_quarters_01.tscn`, `run_survey_labs_01.tscn` and `run_cavern_01.tscn` start a run at the first
floor of Acts 2, 3 and 4 (placeholder floors), so each act can be played on its own with F6.
`run_crew_quarters_03.tscn`, `run_survey_labs_03.tscn` and `run_cavern_03.tscn` start on the boss floor of
Acts 2, 3 and 4 (THE HOST, THE ARRAY, THE DEEP: placeholder bosses), for playtesting each fight.
