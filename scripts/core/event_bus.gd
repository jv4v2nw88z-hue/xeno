extends Node
## Autoload "Events". Signals that cross systems go through here, so emitters and listeners
## never need to know about each other.

## A pulse started at `origin`. Anything within `noise_radius` metres heard it (docs/03-lidar-system.md).
@warning_ignore("unused_signal")
signal pulse_emitted(origin: Vector3, noise_radius: float, source: Node)

## Something made a sound at `origin` that carries `radius` metres: a pulse, a gunshot. Enemies
## that hear it go to `origin` (docs/05-enemies-director.md).
@warning_ignore("unused_signal")
signal noise_made(origin: Vector3, radius: float, source: Node)

## Okafor's motion tracker pinged at `origin` and showed `found` moving contacts (MotionTracker
## emits). Silent: not a pulse, nothing hears it. The run's scan count (GameState.run_pulses) counts it.
@warning_ignore("unused_signal")
signal tracker_pinged(origin: Vector3, found: int, source: Node)

## An enemy's health reached zero. It is freed right after this.
@warning_ignore("unused_signal")
signal enemy_killed(enemy: Node3D, position: Vector3)

## The player lost `amount` health (now `health`) to a blow from `source_position`.
@warning_ignore("unused_signal")
signal player_damaged(amount: float, health: float, source_position: Vector3)

## Healing over time started (a medkit): `total` more health at `rate` per second.
@warning_ignore("unused_signal")
signal player_regen_started(total: float, rate: float)

## A run began (GameState.begin_run).
@warning_ignore("unused_signal")
signal run_started()

## The run ended (death, or the act cleared). `summary`: run, time_s, kills, data (earned), data_kept,
## data_banked, data_sources (kills, objectives, floors, act), logs_found, pulses, pickups,
## damage_taken, cleared (true when the act was finished), floors.
@warning_ignore("unused_signal")
signal run_ended(summary: Dictionary)

## The run under way salvaged `amount` data from `source` ("kills", "objectives", "floors", "act").
@warning_ignore("unused_signal")
signal data_salvaged(amount: int, source: String)

## A story log (an id of data/story.json logs) was found for the first time; it is kept for good.
@warning_ignore("unused_signal")
signal story_log_found(log_id: String)

## Any scan wave started at `origin` (loud pulses and silent ones such as the Floodlight).
@warning_ignore("unused_signal")
signal scan_started(origin: Vector3, source: Node)

## An arcade power-up (Overcharge, Floodlight) started or was refreshed, for `seconds`.
@warning_ignore("unused_signal")
signal power_up_started(kind: String, seconds: float)

## A timed power-up ran out.
@warning_ignore("unused_signal")
signal power_up_ended(kind: String)

## An EMP went off at `origin`, killing `killed` enemies within `radius`.
@warning_ignore("unused_signal")
signal emp_fired(origin: Vector3, radius: float, killed: int)

## A thrown decoy landed at `position`.
@warning_ignore("unused_signal")
signal decoy_landed(position: Vector3)

## A hand flare was thrown from `from` toward `to` (HandFlares).
@warning_ignore("unused_signal")
signal flare_thrown(from: Vector3, to: Vector3)

## A thrown hand flare came down at `position` and started to burn (HandFlare).
@warning_ignore("unused_signal")
signal flare_landed(position: Vector3)

## The player got `amount` health back (now `health`).
@warning_ignore("unused_signal")
signal player_healed(amount: float, health: float)

## The player collected a pickup (`pickup_id` from data/pickups.json) that did `amount` of good.
@warning_ignore("unused_signal")
signal pickup_collected(pickup_id: String, amount: float, position: Vector3)

## The player's health reached zero. The run is over until they restart.
@warning_ignore("unused_signal")
signal player_died(position: Vector3)

## A pulse touched an enemy. `distance` is from the pulse origin, in metres.
@warning_ignore("unused_signal")
signal enemy_tagged(enemy: Node3D, distance: float)

## The F1 debug view that shows the grey box was turned on or off.
@warning_ignore("unused_signal")
signal debug_reveal_changed(enabled: bool)

# --- Vertical slice contracts (docs/contracts.md). Declared ahead of their emitters so agents
# --- can connect to them now.

## The AI director's threat meter changed. `level` is 0..1 (Agent 2 emits; music, HUD listen).
@warning_ignore("unused_signal")
signal threat_changed(level: float)

## The director started a surge (the peak: a Swarm and the loudest music).
@warning_ignore("unused_signal")
signal surge_started()

## The surge ended and the forced quiet stretch began.
@warning_ignore("unused_signal")
signal surge_ended()

## The director wants the HUD to show a blip that isn't there, at `position` (a horror tool).
@warning_ignore("unused_signal")
signal fake_blip(position: Vector3)

## The scanner's heat changed (WARDEN-7). `value` is 0..1 of the overheat threshold.
@warning_ignore("unused_signal")
signal heat_changed(value: float)

## A floor objective was done (`id` names it, e.g. "restore_power"). Locked exits listen.
@warning_ignore("unused_signal")
signal objective_completed(id: String)

## Something wants the camera to shake: `strength` 0..1 (scaled by the player's shake setting in
## the camera), for `duration_s`. Agent 3 emits (hits, explosions); Agent 1's camera listens.
@warning_ignore("unused_signal")
signal camera_shake_requested(strength: float, duration_s: float)

## The player reached a floor's exit after its objective: the floor is done (Agent 4's FloorLevel
## emits; the run scene ends the floor).
@warning_ignore("unused_signal")
signal floor_completed(floor_id: String)
## The player starts going down the stairs from one floor to the next (RunScene emits).
@warning_ignore("unused_signal")
signal floor_transition_started(from_id: String, to_id: String)
## The player is on a floor and in control: at run start and at the bottom of each descent (RunScene emits).
@warning_ignore("unused_signal")
signal floor_entered(floor_id: String)
## The player picked another sensor palette (pause menu; SensorPalette.set_active emits). Anything
## that caches a palette colour reads it again.
@warning_ignore("unused_signal")
signal palette_changed(palette: String)
## The player walked into a room of the floor (RoomTracker emits). `first_visit` is true the first
## time this floor; "once per room" abilities recharge then.
@warning_ignore("unused_signal")
signal room_entered(room: Node3D, first_visit: bool)
## Between acts: the loadout screen opened after `cleared_act`'s boss floor (RunScene emits).
@warning_ignore("unused_signal")
signal loadout_opened(cleared_act: int, next_floor_id: String)
## The run was saved at the loadout screen and the game went back to the hub (GameState emits).
## Nothing was banked: the run waits in the save for RESUME RUN.
@warning_ignore("unused_signal")
signal run_paused(next_floor_id: String)
## A saved run was picked up again (RunScene emits, after its state is restored).
@warning_ignore("unused_signal")
signal run_resumed(floor_id: String)
## The slow-motion death camera finished or was skipped (DeathCam emits); the death screen's dim
## shows then.
@warning_ignore("unused_signal")
signal death_cam_ended()
## The player's settings were applied (Settings.apply: the settings menu, a reset, the saved file at
## startup). Anything that scales by a setting (PostFx, the camera, the death cam) reads
## Settings.current again.
@warning_ignore("unused_signal")
signal settings_applied()

## The emote wheel opened or closed (EmoteWheel). HUD bits that sit under it may hide.
@warning_ignore("unused_signal")
signal emote_wheel_toggled(open: bool)

## An emote (data/emotes.json slot id) started or ended on the player's character (EmotePlayer).
@warning_ignore("unused_signal")
signal emote_started(id: String)
@warning_ignore("unused_signal")
signal emote_ended(id: String)
