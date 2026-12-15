# Agent 8: Power-ups and upgrades

Branch `agent/powerups`. One task, the user's request (2026-12-15): every 2 to 5 cleared floors, pick
a new power-up or raise one, at most 5; now and then the story gives a free, permanent upgrade that
doesn't count; the first floor gives the auto scanner.

## Done

- 2026-12-15 Upgrade picks, story upgrades and the auto scanner:
  - `data/mods.json` (new shape): `picks` (interval 2 to 5 floors, max held 5, 3 choices, skip
    allowed), `story` (kept between runs, banner time, `grants` per floor id), `mods` (one entry per
    upgrade: name, description, `built`, `story_only`, `levels` with their effects and card text).
  - `scripts/progression/upgrade_rules.gd` (`UpgradeRules`): plain rules on data. Offers new upgrades
    only while fewer than 5 are held; raises held ones (story ones too) below their top level; at least
    one of each when both exist; seeded shuffle. Story upgrades never count towards the cap.
  - `scripts/progression/run_upgrades.gd` (`RunUpgrades`, node `Upgrades` in every run scene):
    counts `Events.floor_completed`, grants story upgrades (saved at once in the meta save,
    `story_upgrades`), opens the pick on the next `Events.floor_entered`, applies stat upgrades to the
    player's emitter and sweep as multipliers on their base values, closes any open pick on run end.
  - `scripts/progression/auto_scanner.gd` (`AutoScanner`): a quiet scan ring around the player every
    6/5/4 s, 9/12/15 m. Makes 6 m of noise, but isn't a pulse (no camera zoom, no pulse count).
  - `scripts/progression/pulse_echo.gd` (`PulseEcho`): repeats the player's pulse silently after a delay.
  - `scripts/ui/upgrade_pick.gd` (`UpgradePickScreen`): 3 cards (keys 1 to 3 or click), Skip, held
    count; pauses the game. Story banner doesn't pause.
  - `scripts/core/game_state.gd`: meta key `story_upgrades` (one const, default and load).
  - Tests: `test_upgrades_rules` (23 checks), `test_upgrades_run` (40 checks). Full suite 46 of 46.

## Values (all placeholders)

| Upgrade | Level 1 / 2 / 3 |
| --- | --- |
| Auto scanner (story) | every 6 / 5 / 4 s, 9 / 12 / 15 m, dots last 8 / 10 / 12 s |
| Longer range | x1.15 / 1.3 / 1.5 |
| Faster wave | x1.25 / 1.5 / 1.8 |
| Quick recharge | cooldown x0.85 / 0.7 / 0.55 |
| Long memory | dots last x1.25 / 1.5 / 2 |
| Wide sweep | sweep radius x1.33 / 1.67 / 2 |
| Echo | after 1.5 / 1.2 / 1 s at 50 / 75 / 100 % range |

## Next

- Ricochet, heatmap and ghost trail (in data, `built: false`, never offered).
- A HUD list of held upgrades (Agent 3's HUD).
- More story grants once the story beats are set.
