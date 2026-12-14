# scenes/pickups/

One scene per pickup: a `StaticBody3D` with the `Pickup` script (`scripts/pickups/pickup.gd`) on
physics layer 4, a box collision shape for the case, and a black mesh on render layer 2 only.
`pickup_id` picks its entry in `data/pickups.json`.

- `medkit.tscn`: heals 30 hp over time.
- `battery.tscn`: adds pulse battery.
- `ammo.tscn`: adds rounds to the held weapon's reserve.
- `overcharge.tscn`, `floodlight.tscn`, `decoy.tscn`, `emp.tscn`: arcade power-ups (`scripts/player/power_ups.gd`).
