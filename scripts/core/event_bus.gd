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

## The run ended (death). `summary`: run, time_s, kills, data, data_banked, pulses, pickups,
## damage_taken.
@warning_ignore("unused_signal")
signal run_ended(summary: Dictionary)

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
