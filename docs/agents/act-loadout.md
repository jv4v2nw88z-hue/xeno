# agent/act-loadout: the loadout screen between acts and paused runs

Branch `agent/act-loadout`. Task (the user's words): "Between acts there should be a menu that appears that
looks similar to an inventory. It's should show your character, your characters unique abilities, the
permanent power ups you have and the ones you have so far and the empty slots you have. With the option to
pause the run to pick up later or continue to the next act."
State: built and tested. Every word and colour is a placeholder (`data/loadout.json`).

## Done (2026-12-15)

- `scripts/ui/loadout_screen.gd` (`LoadoutScreen`): three panels (OPERATOR with a portrait and stats; UNIQUE
  KIT and PERMANENT UPGRADES; SCANNER UPGRADES with 5 slots), CONTINUE TO ACT N and SAVE AND RETURN TO HUB.
  Keys: W / S or arrows, E / Enter, 1, 2.
- `scripts/ui/loadout_portrait.gd` (`LoadoutPortrait`): a dotted lidar-style silhouette per character with a
  scan line (stand-in until real portraits).
- `scripts/core/run_save.gd` (`RunSave`): capture, restore, validate, read and write the paused run.
- `GameState`: `pause_run`, `resume_run`, `take_resume`, `saved_run`, `has_saved_run`, `discard_saved_run`,
  `run_save_path`. `Events`: `loadout_opened`, `run_paused`, `run_resumed`.
- `RunScene`: opens the screen between acts, continues or saves, and restores a resumed run.
- `HubScreen`: RESUME RUN row; START RUN (and Space) over a saved run warns once.
- `XenoTestScene`: each test scene gets its own run save file.
- Tests: `test_run_loadout` (61 checks: all four characters, every heat level, keys), `test_run_loadout_save`
  (a real run: open, save, hub, resume, restore); `test_run_floor` now presses CONTINUE between acts.

## Requests to other agents

- agent/ui-art: a Theme at `res://assets/ui/xeno_theme.tres` (or set `data/loadout.json ui.theme_path`) is used
  by the screen; real character portraits could replace `LoadoutPortrait`.
- Audio: `Events.loadout_opened` for a quiet cue on the screen.
