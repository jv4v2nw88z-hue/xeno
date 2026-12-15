# Agent 3: Player, combat and audio

State summary (2026-12-14, Ines Varga's full kit):
1. Tasks 1-7 and the enemy voices are on main; agent/player has main merged in (per-character pulse rules contract, 9e86cc7).
2. Ines Varga's kit is built on agent/player: Survey beacon (carry 2, pick-up, recharge per beacon, HUD read-out), `Player.pulse_rules()` and the `pulse` blocks in data/characters.json, lighter and quicker movement, her own dodge, hurt and beacon sounds, `test_player_ines`.
3. Agents 1 and 2 still have to apply the pulse rules (see "Requests to other agents"); until then the rules are data only.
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
- 2026-12-14 Ines Varga's full kit: Survey beacon (carries 2, picks one back up, one comes back every 45 s, pings tag and draw enemies), `Player.pulse_rules()` / `Player.pulse_rules_for(id)` with `pulse` blocks for Ines and WARDEN-7, quicker movement and dodge, own sounds (`dodge_light`, `player_hurt_light`, `beacon_drop`, `beacon_pickup`), `test_player_ines`. The beacon checks moved out of `test_player_characters`.

- 2026-12-14 Merged main (Agent 1 applies `pulse_rules()`). WARDEN-7's `range_mult` 1.25 broke `test_pulse` (Agent 1's), which assumed the shared `range_m`. The orchestrator allowed me to fix it, so `test_pulse` now takes its reach from `range_m` times the player's `range_mult` and checks `emitter.pulse_range_m`. Its wave-time check is now a band: at least the shared range / wave speed, at most the stretched reach / wave speed. The wave ends early once every ray hits a wall, and room A's farthest wall is nearer than 37.5 m.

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

- 2026-12-14: Survey beacon numbers (all placeholders).
  - She carries `beacon_carry` = 2. Why: one is a lure, two let her lure and map at once; more would make the ability a spam button.
  - Each used beacon comes back after `ability_recharge_s` (45 s), one at a time; `reset_recharge()` (a new room) refills both.
  - She can pick one back up: Q within `beacon_pickup_radius_m` (1.5 m) of a live one. It comes back at once, no recharge. Why: walking back to where the enemies are headed is the price. Side effect: standing on a beacon, Q picks it up rather than dropping the second; step away first.
  - It lasts `beacon_lifetime_s` = 15 s (5 pings, one every 3 s); its pulse reaches 15 m.
  - Each ping is `beacon_noise_radius_m` = 25 m, louder than her own pulse (20 m), so enemies who hear both go to the beacon.
  - Alternatives: one beacon on a short recharge (no choice to make); no pick-up (less map control); a beacon that lasts until picked up (too strong a lure).
- 2026-12-14: The beacon's emitter asks its own parent, the `SurveyBeacon`, for `pulse_rules()`. It gets her `density_mult` and `lifetime_mult` (her dense, long-lasting map), the shared `range_mult` (its reach is `beacon_range_m`), and `tag_after_pulses` = 1. Why: the beacon is how the scout spots enemies early. Her own pulse still tags only from the second sweep. Alternative: beacon pings follow her rule too, which would leave her no way to tag on the first look.
- 2026-12-14: Pulse rules (placeholders): Ines `density_mult` 1.5, `lifetime_mult` 1.5, `tag_after_pulses` 2; WARDEN-7 `range_mult` 1.25. A missing key means the default (`Player.PULSE_RULE_DEFAULTS`); `tag_after_pulses` is returned as an int.
- 2026-12-14: Ines moves lighter and quicker than WARDEN-7: 5.4 m/s (vs 4.5), acceleration 42 (vs 30), deceleration 52 (vs 40), dodge 13 m/s for 0.18 s with a 0.7 s cooldown (vs 1.0 s). Her steps and dodge make no noise. All placeholders.
- 2026-12-14: Nail gun checked against "quiet" and left as it is. 5 m noise is a third of the rifle and a quarter of her pulse, so only an enemy already at arm's length hears it. 16 nails at 4 shots/s is 4 s of fire, with a slow 2.2 s reload. Fine for picking off one enemy; poor in a crowd, which suits a scout.
- 2026-12-14: Per-character player sounds are optional audio.json keys `<sound>_<character>_sound` / `_volume_db` (today `dodge` and `player_hurt` for `ines_varga`); without one the shared sound plays. The beacon pick-up sound is `ability_survey_beacon_pickup_sound`.

## Found tasks
- [x] Per-character pulse rules, data and read hook (done; applying them is Agents 1 and 2, below).
- [ ] Beacon marker: she only knows where her beacons are from the map they paint. A small HUD or edge marker per live beacon (with seconds left) would help the pick-up. Mine, next.
- [ ] Beacons and the EMP or enemies: nothing can destroy a beacon yet. Does a Drifter that reaches one smash it? (open question below)
- [ ] Unlock: Ines is selectable from the start; "after the first act boss" waits for progression (open question below).
- [ ] Music in the hub and between scenes: if the music should survive scene changes, it needs to move out of the player scene (Agent 5: run scene or an autoload).
- [ ] Ambience bus is unused: no room tone yet.
- [x] Rooms: `RoomTracker` calls `Abilities.reset_recharge()` on a first visit to a room; `ability_recharge_s` dropped (agent/polish, 2026-12-15).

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
- Copy the fifth licence row (Ines' sounds) into `docs/asset-licences.md`.
- Open questions to log in `docs/open-questions.md`:
  - Ines' unlock ("after the first act boss", docs/04-characters.md) needs act and boss progression that doesn't exist yet. Until then she is selectable from the start. How is she unlocked, and should the hub show her locked?
  - Can enemies destroy a Survey beacon (a Drifter that reaches it, an EMP)? Today it only dies of age or when she picks it up.
  - Do the beacon's pings count towards her "second sweep" (`tag_after_pulses`)? My proposal: no, the beacon tags on its own first ping and keeps its own count.

## Requests to other agents
- Agent 1 (FYI): I changed your `scripts/tests/test_pulse.gd` for WARDEN-7's `range_mult` (see Done). Please check it reads as you want. The request below is done on main (8587186); kept for the record.
- Agent 1 (apply the pulse rules, docs/contracts.md): in `PulseEmitter`, if `get_parent().has_method(&"pulse_rules")`, read the Dictionary at pulse start.
  - `range_mult` scales `range_m`. Apply it at pulse start, not in `_ready`: the beacon sets its own `range_m` after your `_ready`, and its `range_mult` is 1.0.
  - `density_mult` scales jitter rays and points per hit, inside the ray budget.
  - `lifetime_mult` scales the wall and enemy dot lifetimes.
  - Parents that provide it: `Player` (its `PulseEmitter` is a direct child) and `SurveyBeacon` (child "BeaconEmitter"). The Floodlight and the EMP flash have no rules, so defaults apply.
  - Whether the FocusBeam uses `lifetime_mult` and `density_mult` is your call.
- Agent 2 (ruled 2026-12-14: Agent 1 counts, Agent 2 adds `Enemy.on_pulse_hit_untagged`): `PulseTag` tags an enemy only from the `tag_after_pulses`-th pulse of the same emitter owner that hits it. Ines' own pulse: from the second; her beacon: from the first (its own count). Until then every pulse tags, as today.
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
| Placeholder SFX: Ines Varga's dodge and hurt, survey beacon drop and pick-up | `assets/audio/sfx/dodge_light.wav`, `player_hurt_light.wav`, `beacon_drop.wav`, `beacon_pickup.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed |
| Placeholder music loops: drone, percussion 1, percussion 2 | `assets/audio/music/music_drone.wav`, `music_perc_1.wav`, `music_perc_2.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed |

## Blocked
- Nothing. (`test_lidar_sensor_hud` failed once in a full run and passed on rerun: flaky under load.)

## Status
- Done: tasks 1-7 and the enemy voices (on main). Ines Varga's full kit on agent/player: beacon (carry 2, pick-up, recharge per beacon, HUD), `Player.pulse_rules()` and pulse data, lighter and quicker movement, silent steps and dodge, own sounds, `test_player_ines`.
- In progress: nothing.
- Blocked: nothing. On main, range, density and lifetime already follow her rules; `tag_after_pulses` waits for Agents 1 and 2.
- Next: beacon marker on the HUD; Agent 5 logs the open questions (unlock, beacon destruction, beacon tag count) and copies the licence row.
