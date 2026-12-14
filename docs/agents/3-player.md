# Agent 3: Player, combat and audio

State summary (2026-12-14, start of the multi-agent run):
1. Branch `agent/player` merged `main` at 9b3d4e1 (contracts, `heat_changed`, `camera_shake_requested`, audio buses, `GameState.selected_character`); all 14 test scenes pass.
2. Built before this run: capsule WARDEN-7 (move, aim, health, death), hitscan assault rifle with ammo and reloads, pickups (medkit, battery, ammo), power-ups (Overcharge, Floodlight, Decoy, EMP), player HUD, pulse ping and echoes.
3. Not built: heat (WARDEN-7 still spends battery), Overclock, footstep noise, hit feedback, dodge, music, footstep sounds, pause menu, a second character.
4. `PulseEmitter` (Agent 1) does not read the `scanner_power` group yet; until it does, the player gates pulses on heat itself (see Decisions).
5. Plan: tasks 1 to 7 in order, one commit each, full suite before each commit.

## Done

## Decisions
- 2026-12-14: WARDEN-7 heat is a `ScannerHeat` node the player adds when its character has `"scanner": "heat"` (data/characters.json); battery characters get none. Heat 0..100, +30 a pulse, +12 per second of focus beam, cools 12/s after 1 s without heat; at 100 the scanner is off for 5 s (design) while the heat bleeds to 0, so it comes back cold. Why: the 5 s is the only design number; the rest are placeholders sized so four quick pulses overheat. Alternatives: heat stays at max and cools normally after the shutdown (could chain overheats).
- 2026-12-14: Bridge until Agent 1's `PulseEmitter` reads `scanner_power`: `Player.try_pulse()` refuses while overheated, and `ScannerHeat` also counts the emitter's `pulse_started`; a pulse reported both ways in one physics frame counts once. Side effect: until then WARDEN-7 still pays battery too (the emitter decides that, and Agent 1's `test_pulse` checks the battery cost through the player). Alternatives: set `emitter.uses_battery = false` now (breaks Agent 1's test).
- 2026-12-14: A battery case on a heat character vents 40 heat (`pickups.json battery.heat_vent`) instead of adding battery; with a cold scanner it stays on the floor. Why: WARDEN-7 has no battery to fill and the cases shouldn't be litter. Alternatives: battery cases do nothing for WARDEN-7. (Open question for Agent 5.)
- 2026-12-14: An overcharged emitter (Overcharge power-up) adds no heat, matching "pulses cost no battery". Alternatives: heat as usual.
- 2026-12-14: `Player.character_id` defaults to empty and then reads `GameState.selected_character`, so the hub's choice picks the character. Tests that need another set it before the player enters the tree.

## Found tasks

## Requests to Agent 5
- Open question to log: does a battery case vent heat for a heat character (prototype: yes, 40 heat), and the heat numbers (`warden_7.heat_*`, placeholders).

## Requests to other agents
- Agent 1: when `PulseEmitter` reads group `scanner_power`, consult it only for the player's main emitter (`uses_battery == true`). The Floodlight (`PowerUps/Floodlight`), the EMP flash and Ines' survey beacon are `PulseEmitter`s with `uses_battery = false`; they must not add heat or be stopped by an overheat. `ScannerHeat.on_pulse_fired()` is safe to call along with `pulse_started` in the same frame (counted once). Your `test_pulse` checks the battery cost through the player, who is WARDEN-7 (heat) by default: once the emitter honours `uses_battery() == false`, that check needs a battery character (`player.character_id = "ines_varga"` before it enters the tree) or a heat check.

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |

## Blocked

## Status
- Done: orientation
- In progress: task 1 (heat)
- Blocked: nothing
- Next: tasks 2 to 7
