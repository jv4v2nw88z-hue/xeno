extends Node
## Autoload "Events". Signals that cross systems go through here, so emitters and listeners
## never need to know about each other.

## A pulse started at `origin`. Anything within `noise_radius` metres heard it (docs/03-lidar-system.md).
@warning_ignore("unused_signal")
signal pulse_emitted(origin: Vector3, noise_radius: float, source: Node)

## A pulse touched an enemy. `distance` is from the pulse origin, in metres.
@warning_ignore("unused_signal")
signal enemy_tagged(enemy: Node3D, distance: float)

## The F1 debug view that shows the grey box was turned on or off.
@warning_ignore("unused_signal")
signal debug_reveal_changed(enabled: bool)
