# Agent 3: Player, combat and audio

State summary (2026-12-14, after tasks 1-7 and the enemy voices):
1. All seven tasks are on main (9b1f019); agent/player has main merged back in.
2. Last job (Agent 2's request): placeholder voices for the Stalker, Mimic, Listener and Swarm, made by `tools/gen_sfx.py`. Agent 2 wires them in (see "Requests to other agents").
3. My earlier requests to Agent 5, Agent 1 and Agent 2 are done or passed on. The camera reads `shake_strength` from the file and key the pause menu writes (checked in `test_player_hit_feedback`).
4. All tuning numbers are placeholders listed under `_placeholder` in data/characters.json, weapons.json, pickups.json and feedback.json.

## Done
- 2026-12-14 Task 1: WARDEN-7 scanner heat, overheat shutdown, HUD heat bar, `test_player_heat` (c16a965)
- 2026-12-14 Task 3: loud footsteps (`Footsteps`), WARDEN-7 and Drifter step sounds, `test_player_footsteps` (6b96327)
- 2026-12-14 Task 4: hit-stop, camera-shake requests, damage-direction wedges, dodge, `data/feedback.json`, `test_player_hit_feedback` (3c51351)
- 2026-12-14 Task 5: music layers on threat, Stalker silence, Drifter footsteps preset, every sound on its bus, `test_player_audio` (1e9d141)
- 2026-12-14 Task 7: Ines Varga stub (battery scanner, nail gun, quiet steps, 70 hp, Survey beacon), per-weapon shot sound, `test_player_characters`
- 2026-12-14 Task 6 (9315165): pause menu (Resume, a volume slider per bus, shake strength, Back to hub), `user://settings.json` via `PauseSettings`, `test_player_pause`
- 2026-12-14 Leak-proof ends for the audio and footsteps tests (b0853d0)
- 2026-12-14 Merged main (lidar, enemies, `dodge` input). Agent 1's request done: `FocusBeam` on `player.tscn`. The heat bridge is gone: `PulseEmitter` calls `ScannerHeat` itself now.
- 2026-12-14 Task 2: Overclock on the ability input, HUD read-out, overclock sound, `test_player_overclock` (85a98ed)

- 2026-12-14 Merged main (9b1f019). Enemy voices for Agent 2: 13 placeholder sounds (Stalker, Mimic incl. reveal, Listener, Swarm) in `tools/gen_sfx.py`; `test_player_audio` checks they all load; `test_player_hit_feedback` checks the camera reads the pause menu's shake setting.

## Decisions
- 2026-12-14: WARDEN-7 heat is a `ScannerHeat` node the player adds when its character has `"scanner": "heat"` (data/characters.json); battery characters get none. Heat 0..100, +30 a pulse, +12 per second of focus beam, cools 12/s after 1 s without heat; at 100 the scanner is off for 5 s (design) while the heat bleeds to 0, so it comes back cold. Why: the 5 s is the only design number; the rest are placeholders sized so four quick pulses overheat. Alternatives: heat stays at max and cools normally after the shutdown (could chain overheats).
- 2026-12-14 (superseded after merging main: the emitter now reads `scanner_power`, the bridge is removed): Bridge until Agent 1's `PulseEmitter` reads `scanner_power`: `Player.try_pulse()` refuses while overheated, and `ScannerHeat` also counts the emitter's `pulse_started`; a pulse reported both ways in one physics frame counts once. Side effect: until then WARDEN-7 still pays battery too (the emitter decides that, and Agent 1's `test_pulse` checks the battery cost through the player). Alternatives: set `emitter.uses_battery = false` now (breaks Agent 1's test).
- 2026-12-14: A battery case on a heat character vents 40 heat (`pickups.json battery.heat_vent`) instead of adding battery; with a cold scanner it stays on the floor. Why: WARDEN-7 has no battery to fill and the cases shouldn't be litter. Alternatives: battery cases do nothing for WARDEN-7. (Open question for Agent 5.)
- 2026-12-14: An overcharged emitter (Overcharge power-up) adds no heat, matching "pulses cost no battery". Alternatives: heat as usual.
- 2026-12-14: `Player.character_id` defaults to empty and then reads `GameState.selected_character`, so the hub's choice picks the character. Tests that need another set it before the player enters the tree.
- 2026-12-14: Overclock (`Abilities`, the "ability" input): 3 free pulses that cool down in 0.5 s, to be used within 6 s; recharges in 60 s (`warden_7.ability_recharge_s`, standing in for "once per room"; `Abilities.reset_recharge()` is the room hook). Refused while overheated, without spending the charge. It drives the emitter through the existing `set_overcharge()`; `Player.refresh_overcharge()` combines it with the Overcharge power-up so one ending never cancels the other. Alternatives: charges never lapse (window); a separate fast-cooldown path in the emitter (Agent 1's file).
- 2026-12-14: `tools/gen_sfx.py` takes sound names and writes only those; every new sound has its own seeded noise generator. Why: rerunning the whole script rewrote the 17 old wavs with different bytes (Agent 5 stashed them). The old sounds still write only all together.
- 2026-12-14: Footsteps are a `Footsteps` node (scripts/audio/) that steps every `stride_m` the parent walks on the ground (so the rhythm follows speed; standing still is silent) and, if `noise_radius_m > 0`, emits `Events.noise_made` per step with the body as source. WARDEN-7: 1.5 m stride, 5 m noise (placeholders), so a Drifter hears him walk from just outside its 3.5 m sense range. The same node gives the Drifter its steps (no noise). Alternatives: a fixed step interval while moving (steps don't slow when you creep).
- 2026-12-14: Hit feedback (`HitFeedback` on the player): every hit gives a 0.06 s hit-stop (`Engine.time_scale` 0.05, counted in real time) and `Events.camera_shake_requested` from 0.3 (no damage) to 0.8 (40+ damage) for 0.3 s; an EMP shakes 0.6, an overheat 0.15. The HUD draws a red wedge on a ring around the screen centre pointing at `source_position` (world x/z = screen x/y, since screen up is -Z), fading over 1 s. All in data/feedback.json, placeholders. Alternatives: hit-stop with a `SceneTreeTimer` that ignores time scale (same effect, harder to test).
- 2026-12-14: Dodge: 12 m/s for 0.2 s along the move input (or the aim when standing), untouchable during it, 1 s cooldown after; WARDEN-7's dodge is a 7 m noise. It leaves the dash at walking speed. Placeholders in `warden_7.dodge_*`. There is no `dodge` input yet: `try_dodge()` works, the input is read only if `InputMap.has_action("dodge")`. Alternatives: dodge on "ability" (taken by Overclock).
- 2026-12-14: Every sound the player side owns sets its bus: the player's kit, pickups, decoy, ping and echoes on `SFX`; music on `Music`; Drifter steps on `Enemies`.
- 2026-12-14: Music (`MusicDirector`, a child of the player so every scene with a player has it): three 8 s loops at 90 bpm (drone, heartbeat thump, ticks and toms) start together and never stop, so they stay in step; only their gains move. Drone always; layer 1 from threat 0.35, layer 2 from 0.7 (`Events.threat_changed`); a surge brings all in. A node in group `enemy` with `enemy_type == &"stalker"` within 10 m cuts everything to silence in 0.25 s; it fades back (3 s) when it's gone. `drop_out(seconds)` is a hook for the director's scares. Death fades it out. Why on the player: no autoloads or run-scene edits are mine; the hub has no music yet. Alternatives: a music node in the run scene (Agent 5's); an autoload (project.godot).
- 2026-12-14: Music loops are wav (no Ogg encoder), seamless by construction (whole cycles per loop, noise cross-faded), imported with loop mode Forward.
- 2026-12-14: `test_player_audio` leaked a playback once under load (Agent 5). Cause: after the checks a Drifter kept walking (or moaning) and started a sound after `XenoTestScene._stop_audio()` had stopped everything. Fix (b0853d0): tests with walkers end with `_quiet_down()`: free every enemy, stop the player's footsteps and music processing, wait 3 frames. Same in `test_player_footsteps`; `test_player_hit_feedback` stops the footsteps.
- 2026-12-14: Pause menu (`scenes/ui/pause_menu.tscn`, `PauseMenu`) lives in the player scene, so every playable scene has it; it runs while the tree is paused. Volumes are linear 0..1 per bus (0 mutes the bus) and apply as you drag; the file is written when the menu closes or goes to the hub. File: `{"volumes": {"Master": .., "Music": .., "SFX": .., "Enemies": .., "Ambience": ..}, "shake_strength": ..}`; `shake_strength` is top-level as the contract says. Defaults: `audio.json settings_default_volume` (1.0), `feedback.json default_shake_strength` (1.0). Alternatives: save on every slider move (many writes while dragging).
- 2026-12-14: Ines Varga is a data-only character plus one ability: `"scanner": "battery"`, `nail_gun` (14 damage, 4 shots/s, 5 m noise, 16-round magazine), 70 hp (lowest), 5.2 m/s, silent steps and dodge. Survey beacon (`SurveyBeacon`): dropped at her feet, a loud 15 m pulse of its own every 3 s for 12 s (20 m noise, so enemies go to it), no battery; recharges in 45 s. All placeholders. Not built: her "densest, longest-lasting map" and "never tags enemies until the second sweep" (pulse rules, Agent 1's emitter).
- 2026-12-14: A weapon may name its own shot sound (`weapons.json <id>.sound`); without one it uses the rifle's gunshot.

## Found tasks
- [ ] Per-character pulse rules (Agent 1): WARDEN-7's "longest pulse range", Ines' "densest, longest-lasting map" and "never tags enemies until the second sweep". Suggest per-character overrides read by `PulseEmitter` from `characters.json` (e.g. `pulse_range_m`, `pulse_dot_lifetime_s`, `pulse_tags_on_second_sweep`).
- [ ] Music in the hub and between scenes: if the music should survive scene changes, it needs to move out of the player scene (Agent 5: run scene or an autoload).
- [ ] Ambience bus is unused: no room tone yet.
- [ ] Rooms: call `Abilities.reset_recharge()` when the player enters a new room (Agent 4/5 room events), then drop `ability_recharge_s`.

## Requests to Agent 5
- Copy the two new rows under "Asset licences" below into `docs/asset-licences.md` (all synthesized by `tools/gen_sfx.py`, CC0).
- Audio buses: already on main (9b3d4e1), thanks; nothing more needed.
- Input action `dodge` (keyboard Shift, gamepad B / button 1) in project.godot. Why: task 4's dodge needs a key; the player already reads it when it exists (`Player.DODGE_ACTION`). Done on main (892cf8e).
- 2026-12-14 (from Agent 5): agent/player was merged to main (50ffe2e), the suite failed, and it was reverted (ae9598f). I won't merge main until Agent 5 says the revert is reverted. Agent 5 asked Agent 1 to scope the `scanner_power` lookup to the emitter's own player; `ScannerHeat` stays a direct child of `Player` (`Player._ready` adds it). Note: with that scoping `test_pulse` still runs WARDEN-7 by default, so its battery-cost check still needs a battery player (or `Player.remove_heat()`, which exists for that).
- Character select (hub, yours): list every top-level key of `data/characters.json` that doesn't start with `_` (today `warden_7`, `ines_varga`), show its `display_name`, and set `GameState.selected_character` to the key. The player reads it when it spawns (`Player.character_id` empty). Unlocks (Ines after the first act boss) are yours to gate.
- Copy the third licence row (nail gun, light footstep, beacon ping) into `docs/asset-licences.md`.
- At boot (e.g. `GameState._ready`), call `PauseSettings.apply_saved()` so saved volumes hold in the hub too; today they apply when a player (and its pause menu) loads. Signature: `static func apply_saved(path: String = "user://settings.json") -> void`.
- Open question to log: does a battery case vent heat for a heat character (prototype: yes, 40 heat), and the heat numbers (`warden_7.heat_*`, placeholders).

- Copy the fourth licence row (enemy voices: Stalker, Mimic, Listener, Swarm) into `docs/asset-licences.md`.

## Requests to other agents
- Agent 2 (your request, done): own placeholder voices for each enemy, all in `res://assets/audio/sfx/`. Swap the three preloads in each script:

  | Enemy | `MOAN` | `ATTACK_SNARL` | `DEATH_CRY` | Extra |
  | --- | --- | --- | --- | --- |
  | Stalker | `stalker_moan.wav` (slow breath and clicks, quiet) | `stalker_attack.wav` (clicks speeding into a hiss) | `stalker_death.wav` | - |
  | Mimic | `mimic_moan.wav` (wrong machine hum) | `mimic_attack.wav` (grinding wind-up) | `mimic_death.wav` (motor dying) | `mimic_reveal.wav`: crack and rising shriek for `reveal()` |
  | Listener | `listener_moan.wav` (very low drone) | `listener_attack.wav` (deep roar for the charge) | `listener_death.wav` | - |
  | Swarm | `swarm_moan.wav` (high chitter) | `swarm_attack.wav` (skitter into a squeal) | `swarm_death.wav` (pop) | - |

  They are made at their own pitch, so set each `<enemy>.voice.base_pitch` in data/enemies.json to 1.0 (and the Mimic's `reveal_pitch` to 1.0 if `mimic_reveal.wav` replaces the pitched snarl). `EnemyVoice` takes one snarl stream; for the reveal shriek either add a second stream (e.g. `snarl_with(stream, pitch)`) or play `mimic_reveal.wav` from the Mimic. The Drifter keeps its own sounds.
- Agent 1 (blocks a clean merge of agent/player; Agent 5 is now coordinating the fix): `test_pulse` and `test_lidar_focus_beam` expect a battery player, but the default player is now WARDEN-7, whose `ScannerHeat` is in `scanner_power` (no battery cost; and `get_first_node_in_group` finds it before your `FakeScannerPower`). Fix in each test's `setup()`: `if _player.has_method(&"remove_heat"): _player.call(&"remove_heat")` (on this branch `Player.remove_heat()` takes the heat node out of the group and frees it; the `has_method` guard keeps it working on main before the merge).
- Agent 2: put a `Footsteps` node (scripts/audio/footsteps.gd) on `drifter.tscn` with `preset = "drifter"` (it reads `footstep_drifter_*` from data/audio.json: 0.9 m stride, 3D, Enemies bus, no noise). `test_player_audio` adds one at run time while the scene has none. Also set `bus = &"Enemies"` on the Drifter's voices (`_make_voice`). The Stalker needs `enemy_type = &"stalker"` and group `enemy` for the music to fall silent near it. For scares, `MusicDirector.drop_out(seconds)` silences the music (find it as the player's `music`).
- Agent 2: the director's `threat_changed`, `surge_started` and `surge_ended` drive the music layers (0.35 and 0.7 thresholds in data/audio.json).
- Agent 1: the camera should answer `Events.camera_shake_requested(strength, duration_s)` scaled by `"shake_strength"` (0..1, default 1) from `user://settings.json`, which the pause menu writes. Hits send 0.3..0.8 for 0.3 s, EMP 0.6 for 0.5 s, overheat 0.15 for 0.25 s.
- Agent 2: WARDEN-7's steps now emit `noise_made` (5 m) about three times a second while walking. Each one an idle or investigating Drifter hears calls `_alert()`, which growls every time; you may want a growl cooldown, or no growl when the new noise is near the current target.
- Agent 1: when `PulseEmitter` reads group `scanner_power`, consult it only for the player's main emitter (`uses_battery == true`). The Floodlight (`PowerUps/Floodlight`), the EMP flash and Ines' survey beacon are `PulseEmitter`s with `uses_battery = false`; they must not add heat or be stopped by an overheat. `ScannerHeat.on_pulse_fired()` is safe to call along with `pulse_started` in the same frame (counted once). Your `test_pulse` checks the battery cost through the player, who is WARDEN-7 (heat) by default: once the emitter honours `uses_battery() == false`, that check needs a battery character (`player.character_id = "ines_varga"` before it enters the tree) or a heat check.

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |
| Placeholder SFX: Overclock, WARDEN-7 footstep, Drifter footstep, dodge | `assets/audio/sfx/overclock.wav`, `footstep_warden.wav`, `footstep_drifter.wav`, `dodge.wav` | Synthesized for this project by `tools/gen_sfx.py` (no samples or third-party material) | CC0 (our own work) | - | None needed |
| Placeholder SFX: nail gun, light footstep, survey beacon ping | `assets/audio/sfx/nail_gun.wav`, `footstep_light.wav`, `beacon_ping.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed |
| Placeholder SFX: enemy voices (Stalker, Mimic, Listener, Swarm: moan, attack, death; Mimic reveal) | `assets/audio/sfx/stalker_*.wav`, `mimic_*.wav`, `listener_*.wav`, `swarm_*.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed |
| Placeholder music loops: drone, percussion 1, percussion 2 | `assets/audio/music/music_drone.wav`, `music_perc_1.wav`, `music_perc_2.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed |

## Blocked
- Nothing. (`test_lidar_sensor_hud` failed once in a full run and passed on rerun: flaky under load.)

## Status
- Done: tasks 1-7 (heat, Overclock, loud footsteps, hit feedback and dodge, music and buses, pause menu, Ines Varga stub), all on main; main merged back (9b1f019); enemy voices for Agent 2 (13 sounds).
- In progress: nothing.
- Blocked: nothing.
- Next: Agent 2 wires the enemy voices (table above); Agent 5 copies the fourth licence row; found tasks above (per-character pulse rules, music across scenes, ambience, ability recharge per room).
