# Agent 2: Enemies and AI director

State summary (2026-12-14, end of the enemies task list):
1. All seven tasks are done on `agent/enemies` (merged `main` at fb16067); the full suite passes, 21 of 21 scenes.
2. `Enemy` base class plus `EnemyNavigator` and `EnemyVoice`; Drifter, Stalker, Mimic, Listener and Swarm extend it.
3. `Director` (`scripts/director/`) runs the threat meter, spawns at hidden `enemy_spawn` markers, surges and quiet stretches, and owns `HorrorTools` and the F3 `EnemyDebugOverlay`.
4. It emits `threat_changed`, `surge_started`, `surge_ended` and `fake_blip`; nothing in the game places a `Director` yet (request to Agent 5 below).
5. Every number is in `data/enemies.json` (one section per enemy plus `"director"`), new guesses listed under `_placeholder`.

## Done
- 2026-12-14 Task 1: `Enemy` base class (`scripts/enemies/enemy.gd`) with `EnemyNavigator` and `EnemyVoice` components; `drifter.gd` from 424 to 28 lines, behaviour unchanged, 14/14 scenes pass. (cf83a56)
- 2026-12-14 Task 2: Stalker (`scripts/enemies/stalker.gd`, `scenes/enemies/stalker.tscn`, tall thin capsule 0.25 x 2.4 m): fast, hunts, freezes on any scan, lunges if you stay close; `test_enemy_stalker`. (f8b2e7b)
- 2026-12-14 Task 3: Mimic (`scripts/enemies/mimic.gd`, `scenes/enemies/mimic.tscn`, a 0.9 x 1.6 m block) and `PulseTag` disguised mode; `test_enemy_mimic`. (e52f230)
- 2026-12-14 Task 4: Listener (`scripts/enemies/listener.gd`, `scenes/enemies/listener.tscn`, low and wide 0.55 x 1.2 m): blind, hears only `pulse_emitted` and decoy pings, charges the origin; `test_enemy_listener`. (054c46e)
- 2026-12-14 Task 5: AI director (`scripts/director/director.gd`) and the Swarm (`scripts/enemies/swarm.gd`, `scenes/enemies/swarm.tscn`, 0.2 x 0.6 m); `test_enemy_director`. (016cea8)
- 2026-12-14 Task 6: Horror tools (`scripts/director/horror_tools.gd`): fake blip (`Events.fake_blip`) on walkable floor near the player, distant sound behind the player; `test_enemy_horror`. (016cea8)
- 2026-12-14 Task 7: F3 debug overlay (`scripts/director/debug_overlay.gd`): threat meter, phase, next spawn, alive count; each enemy's name, state, health and target with a line to it; `test_enemy_debug_overlay`. (016cea8)

- 2026-12-14 Fix: `test_drifter` flake ("0 hits", about 1 run in 25, load had nothing to do with it). The corridor Drifter is now placed on a pulse bin centre (a ray must hit it), and the RNG is seeded before the pulse (20 hits every run). `PulseTag` now traces hits to their scan, so a late jitter hit no longer draws a second outline. 40/40 unseeded runs 8-way parallel, 12/12 seeded runs beside a full suite.
- 2026-12-14 Requests from Agents 1 and 3 (merged `main` at 9b1f019 first): the Drifter has a `Footsteps` node (preset `drifter`: 3D steps on the Enemies bus, no noise). Every enemy has a growl cooldown (`<type>.growl_cooldown_s`, 2.5 s): alerts inside it still redirect the enemy but stay silent (`alerts_silent`). The `PulseTag` label uses `SensorPalette.color("enemy_color")` and hides while the sensor HUD is in the scene. New checks in `test_drifter`.
- 2026-12-14 Agent 3's placeholder voices wired in (merged `main` at e09bf8a): the Stalker, Mimic, Listener and Swarm play their own `<type>_moan/attack/death.wav` at `voice.base_pitch` 1.0. The Mimic's reveal plays `mimic_reveal.wav` through the new `EnemyVoice.snarl_with(stream, pitch)` (`reveal_pitch` 1.0); `test_enemy_mimic` checks the stream.

## Decisions
- 2026-12-14: `PulseTag`'s world label hides whenever a `SensorHud` (group `sensor_hud`) is in the scene, and shows only as a fallback without it. Why: the HUD already brackets every tagged contact and names it on focus, so the label only drew over the bracket (Agent 1's bench screenshot). Simplest fix, one line, no HUD change. Alternatives: drop the coordinates line only (still overlaps the bracket); the HUD skips enemies with a label (puts enemy logic in Agent 1's HUD).
- 2026-12-14: Growl cooldown in `Enemy._growl()`, for every enemy type (Listener too), not just the Drifter: an alert inside `growl_cooldown_s` still updates the target and state but plays no sound. Why: the player's footsteps alert a Drifter about 3 times a second; any hearing enemy would have the same problem. Alternatives: no growl when the new clue is near the current target (still repeats when the player walks away).
- 2026-12-14: Why `test_drifter` missed: the pulse casts one ray per 2-degree bin at a random angle inside it, and bin edges are fixed at multiples of 2 degrees. The Drifter sat due east of the player, exactly on the edge at 0 degrees, and at 14 m it is only 3.45 degrees wide. So it never contains a whole bin, and both neighbouring rays miss about 2% of the time. Fix in the test only: nudge it 0.24 m onto a bin centre, plus a setup check that it is wider than a bin there. The pulse itself is unchanged (Agent 1's).
- 2026-12-14: `PulseTag` hit grouping: a hit from the latest `Events.scan_started` origin, within that wave's travel time (`range_m / wave_speed_mps`, 1.2 s), belongs to that scan. Only its first hit is a new pulse (outline, `enemy_tagged`, Stalker freeze). Other hits (the focus beam, direct calls) keep the 0.25 s gap rule. Why: jitter rays queued by walls the wave reaches later (CrateStackB behind the corridor Drifter) hit the enemy again about 0.5 s later and counted as a second pulse: two outlines and two `enemy_tagged` for one pulse (about 1 run in 4 once the Drifter was on a bin centre). Alternatives: a longer time window (would merge Overcharge pulses 0.5 s apart).
- 2026-12-14: One `Enemy.State` enum shared by every enemy type (IDLE, INVESTIGATING, CHASING, WINDUP, RECOVERING, FROZEN, LUNGING, DISGUISED, CHARGING). Why: the director and the F3 overlay read any enemy the same way, and `Drifter.State.X` still resolves for the old tests. Alternatives: one enum per type (overlay would need per-type code).
- 2026-12-14: Melee (wind-up, strike, recover), hearing, senses and navigation live in `Enemy`; a type overrides `_think`, `_on_scanned`, `_is_busy`, `_arrived`, `_after_attack`, `_speed`, `_build_voice`. Why: every planned enemy hits and walks the same way; only the triggers differ. Alternatives: separate component nodes per concern (more scene wiring for each new enemy, no gain yet).
- 2026-12-14: New hearing flags per enemy in `data/enemies.json`: `hears_noise` (any `noise_made`) and `hears_decoys` (a Decoy's ping even when `hears_noise` is off). Why: the Listener ignores gunshots but a decoy should still be able to draw it. Alternatives: hard-code per type.
- 2026-12-14: Enemy voices now play on the `Enemies` bus (contracts). Newer enemies keep voice numbers in `data/enemies.json` under `<type>.voice`, since `data/audio.json` is Agent 3's.
- 2026-12-14: Stalker freeze has a `refreeze_cooldown_s` (2 s) after each freeze. Why: the focus beam calls `on_focus_hit` every tick, and chained pulses could otherwise pin it forever; the design wants "pulse again or run", not "hold the beam". Alternatives: each scan refreshes the freeze (beam becomes a lock).
- 2026-12-14: The Stalker's lunge has no wind-up (the freeze is the wind-up) and commits to the direction it saw you in. Why: a side-step dodges it, so freezing it is a real choice. If you got away it goes to the scan origin.
- 2026-12-14: An idle Stalker heads for roughly where the player is every `hunt_interval_s` (6 s, within `hunt_error_m` 4 m). Why: "hunts alone" means it finds a silent player eventually. Placeholder numbers.
- 2026-12-14: The Mimic reveals itself when the player comes within `reveal_radius_m` (2.5 m) with a clear line, or when something hurts it; disguised, it ignores noises (it waits). After `redisguise_s` (8 s) idle it disguises again. Why: "shows up as wall dots until it moves", and an ambusher that walks off to every noise would give itself away. Alternatives: reveal on noise too.
- 2026-12-14: The Mimic is a block (0.9 x 1.6 x 0.9 m) so its white points read as a crate. Its reveal sound is the Drifter snarl at `reveal_pitch` 1.8 until Agent 3 makes a real one.
- 2026-12-14: `PulseTag.disguised`: hits become white points in the tag, no outline, no label, `add_hit()` returns false (no `enemy_tagged`), world shells are wall points. Only reached by scanners that call hooks directly (the focus beam), since a disguised Mimic is not in group `enemy`.
- 2026-12-14: The Listener hears a Decoy's ping (`hears_decoys`), though not gunshots. Why: the decoy "pings like a pulse", and it gives the player a tool against it. Alternatives: pulses only.
- 2026-12-14: The Listener strikes only what it runs into (player within `attack_range_m` during the charge or at the origin) and after a swing waits for the next pulse instead of following. Why: it is blind. Its hearing is 1.5 x the pulse's noise radius (30 m), placeholder.
- 2026-12-14: Threat = pressure + heat, clamped 0..1. Pressure: time on the floor (0.004/s) plus low health (0.004/s x health missing). Heat: noise (0.003 x noise radius, so a pulse is +0.06; one source counts at most once per 0.5 s so a held trigger is not a flood), damage (0.004/hp), objectives (+0.2); heat cools at 0.02/s. Surge at 0.85, held at 1 for 20 s; then 30 s of quiet with pressure cut to a quarter and heat cleared. Why: separates the slow build (time) from the spikes the player causes (noise), so going loud brings the peak sooner. All placeholders; the open question "Threat meter maths" stays open. Alternatives: one accumulator with decay (time and decay cancel out).
- 2026-12-14: "Drifters to noise early" = while the threat is below `drifter_noise_max_threat` (0.7) in BUILD: Drifters within 30 m of a noise are sent to it, and a group (drifter `group_size_min..max`) spawns at the hidden marker nearest the noise (within 25 m), at most every 15 s and up to 8 alive. Why: early noise is answered by the slow enemy; later the Stalkers and the surge take over.
- 2026-12-14: Stalkers: the first after 60 s on the floor, then one try every 45 s; at most 1 alive at first, +1 per 120 s, up to 3. Placeholders.
- 2026-12-14: A spawn marker is usable only if it is at least 10 m from the player and a world collider blocks the line between chests. If none is hidden, the spawn is skipped (no fallback to a visible marker). Max 14 enemies alive.
- 2026-12-14: The Swarm is its own enemy type (small, 12 hp, re-targets the player every 1 s); the director spawns 8, one every 0.4 s, during a surge. Why: the surge needs "small, many, fragile" now; per-floor swarm variety can come later.
- 2026-12-14: Horror tools run only in BUILD (not in a surge, not in the quiet stretch). Fake blips from threat 0.5, every 8-20 s, 6-18 m from the player, snapped to the navigation mesh. Distant sounds from threat 0.3, every 12-30 s, 12-22 m behind the player's aim (within 60 degrees), using existing Drifter sounds by weight. Why: relief should feel safe; tricks belong to the build-up.
- 2026-12-14: The Director creates its `HorrorTools` and `EnemyDebugOverlay` as children in code, so a floor needs only one `Director` node. The overlay also lists disguised Mimics (state DISGUISED).

## Found tasks
- [ ] The passive sweep freezes a Stalker within 6 m, which then always lunges (you are within 6 m). Playtest whether the sweep should freeze it at all, or only pulses and the focus beam.
- [ ] The director never spawns Mimics or Listeners; levels place them. Decide whether the director should (e.g. Listeners at high threat on quiet floors).
- [ ] A disguised Mimic is immune to the EMP (PowerUps only looks at group `enemy`). Fits "trust the map", but confirm in a playtest.
- [x] Swarm, Stalker, Mimic and Listener reuse the Drifter's sounds at other pitches; they need their own (request to Agent 3). Done: Agent 3's placeholders wired in.
- [ ] Threat numbers need a playtest: how long a quiet player takes to reach a surge (about 3.5 min from time alone), and how fast a loud one does.

## Requests to Agent 5
- Add a `Director` node (script `res://scripts/director/director.gd`, a plain `Node3D`) to the run scene or floor 1, as a sibling of the level. It spawns into its parent. It needs `Marker3D`s in group `enemy_spawn` (Agent 4) and the player in group `player`. Set `spawning = false` on it in any scene that should only run the meter.
- Copy the decisions above to `docs/decisions.md`, and add the found tasks to `docs/tasks.md` / `docs/open-questions.md` as you see fit. The open question "Threat meter maths" stays open (current numbers are placeholders).
- No new signals or input actions needed: `threat_changed`, `surge_started`, `surge_ended`, `fake_blip` and `debug_overlay` from main are used as declared.

## Requests to other agents
- Agent 1 (found while fixing `test_drifter`): thin targets can fall between pulse bins entirely. With 180 bins (2 degrees each), a target narrower than 2 bins is missed whenever both neighbouring rays miss: the Drifter (0.4 m) at 14 m about 2% of pulses, a Stalker (0.25 m) at 20 m (1.4 degrees wide) much more often. Consider a minimum angular coverage, or not randomising the bin offset per bin. Not changed by me.
- Agent 4: `test_level_kit` failed once ("the pulse paints every standing piece (not: corner)") during a concurrent full run and passed 6 of 6 on rerun. Likely the same bin-edge miss on a thin piece; placing it on a bin centre, or seeding before the pulse, would make it deterministic.
- Agent 1: the `FocusBeam` should call `on_focus_hit(world_pos, origin)` on any collider that has it, including nodes in group `disguised` (a disguised Mimic answers with white points and no tag). For enemies in group `enemy` it tags them like a pulse and freezes a Stalker. The sensor HUD shows `Events.fake_blip(position)` like a real blip.
- (Done, wired in at e09bf8a) Agent 3: placeholder voices. Each new enemy reads `<type>.voice.*` in `data/enemies.json` and plays the Drifter's moan, snarl and death cry at `base_pitch` (Stalker 1.45, Mimic 0.75, Listener 0.55, Swarm 2.0). Real sounds wanted: Stalker voice, Mimic reveal shriek, Listener voice, Swarm chitter. Name them in a reply and I will switch the preloads. Music can read `threat_changed`, `surge_started`, `surge_ended`; a close Stalker is any node in group `enemy` with `enemy_type == &"stalker"`.
- Agent 4: put `Marker3D`s in group `enemy_spawn` in each room, including spots out of sight of doors and the player spawn (the director only uses markers at least 10 m away with a wall in between). Place Mimics (`scenes/enemies/mimic.tscn`) where a crate would look natural, and Listeners in quiet side rooms.

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |
| --- | --- | --- | --- | --- | --- |
| (none: no new assets; new enemies reuse `assets/audio/sfx/drifter_*.wav`, project-made CC0) | | | | | |

## Blocked
- Nothing. The director is not in a playable scene until Agent 5 adds it (request above).

## Status
- Done: all 7 tasks, the `test_drifter` flake fix, and Agents 1 and 3's requests (Drifter `Footsteps`, growl cooldown, `PulseTag` label palette colour and hidden under the sensor HUD), Agent 3's enemy voices wired in (0a2f713).
- In progress: nothing.
- Blocked: nothing.
- Next: stop here (orchestrator). Later: threat-number playtest. Sponge not started (not needed for the vertical slice).
