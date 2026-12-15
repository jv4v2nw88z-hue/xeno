# scripts/pickups/

`pickup.gd` (`Pickup`): a pickup lying in a level. What it does comes from `data/pickups.json`.

`pickup_drops.gd` (`PickupDrops`): one per floor. When the run enters the floor it fills some empty pickup
spawns, and kills on that floor can drop a pickup where the enemy died. Rates in `data/drops.json`.
