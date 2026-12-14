# Agent 2: Enemies and AI director

State summary (2026-12-14, start of the enemies task list):
1. Branch `agent/enemies` merged `main` at 9b3d4e1 (contracts); the full suite passes, 14 of 14 scenes.
2. Only the Drifter exists: `scripts/enemies/drifter.gd` (424 lines, everything in one script) and `PulseTag`.
3. No Stalker, Mimic, Listener, Swarm, director or debug overlay yet; `data/enemies.json` has only `"drifter"`.
4. Signals `threat_changed`, `surge_started`, `surge_ended`, `fake_blip` and the `debug_overlay` (F3) action are on main.
5. Plan: Enemy base class refactor, then Stalker, Mimic, Listener, director, horror tools, F3 overlay.

## Done
- 2026-12-14 Task 1: `Enemy` base class (`scripts/enemies/enemy.gd`) with `EnemyNavigator` and `EnemyVoice` components; `drifter.gd` from 424 to 28 lines, behaviour unchanged, 14/14 scenes pass.
- 2026-12-14 Task 2: Stalker (`scripts/enemies/stalker.gd`, `scenes/enemies/stalker.tscn`, tall thin capsule 0.25 x 2.4 m): fast, hunts, freezes on any scan, lunges if you stay close; `test_enemy_stalker`.

## Decisions
- 2026-12-14: One `Enemy.State` enum shared by every enemy type (IDLE, INVESTIGATING, CHASING, WINDUP, RECOVERING, FROZEN, LUNGING, DISGUISED, CHARGING). Why: the director and the F3 overlay read any enemy the same way, and `Drifter.State.X` still resolves for the old tests. Alternatives: one enum per type (overlay would need per-type code).
- 2026-12-14: Melee (wind-up, strike, recover), hearing, senses and navigation live in `Enemy`; a type overrides `_think`, `_on_scanned`, `_is_busy`, `_arrived`, `_after_attack`, `_speed`, `_build_voice`. Why: every planned enemy hits and walks the same way; only the triggers differ. Alternatives: separate component nodes per concern (more scene wiring for each new enemy, no gain yet).
- 2026-12-14: New hearing flags per enemy in `data/enemies.json`: `hears_noise` (any `noise_made`) and `hears_decoys` (a Decoy's ping even when `hears_noise` is off). Why: the Listener ignores gunshots but a decoy should still be able to draw it. Alternatives: hard-code per type.
- 2026-12-14: Enemy voices now play on the `Enemies` bus (contracts). Newer enemies keep voice numbers in `data/enemies.json` under `<type>.voice`, since `data/audio.json` is Agent 3's.
- 2026-12-14: Stalker freeze has a `refreeze_cooldown_s` (2 s) after each freeze. Why: the focus beam calls `on_focus_hit` every tick, and chained pulses could otherwise pin it forever; the design wants "pulse again or run", not "hold the beam". Alternatives: each scan refreshes the freeze (beam becomes a lock).
- 2026-12-14: The Stalker's lunge has no wind-up (the freeze is the wind-up) and commits to the direction it saw you in. Why: a side-step dodges it, so freezing it is a real choice. If you got away it goes to the scan origin.
- 2026-12-14: An idle Stalker heads for roughly where the player is every `hunt_interval_s` (6 s, within `hunt_error_m` 4 m). Why: "hunts alone" means it finds a silent player eventually. Placeholder numbers.

## Found tasks
- [ ] The passive sweep freezes a Stalker within 6 m, which then always lunges (you are within 6 m). Playtest whether the sweep should freeze it at all, or only pulses and the focus beam.

## Requests to Agent 5

## Requests to other agents

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |

## Blocked

## Status
- Done: orientation, baseline suite (14/14).
- In progress: task 1, Enemy base class refactor.
- Blocked: nothing.
- Next: Stalker, Mimic, Listener, director, horror tools, debug overlay.
