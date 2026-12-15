# THE DEEP (Act 4 boss, the cavern)

Attacks: burrow, pools, nova, summon (Stalkers and Drifters) (`data/enemies.json boss_act4`). It
can't be hurt or scanned while burrowed. Placeholder: rigid parts, r 1.3 m, h 3.4 m. **The look is
not confirmed**; make it last (P3).

**Read from above:** a ring of tentacles around a round maw, roots spreading on the floor. A star
shape from above.

## Text to 3D

```
massive trunk of wet dark flesh rising out of a cavern floor, 3.4 metres tall, thick roots spreading out across the ground, a ring of ten thick tentacles around a round toothed maw on top, pale bone-white growths and ribs along the trunk, grungy industrial horror game asset, wet dark reds and browns, chunky readable shapes, flat matte colours, no baked lighting, no shadows, single object, tentacles spread out
```

Negative: `baked lighting, shadows, glossy, photorealistic, eyes, text, logo, floating parts, thin tendrils, base, pedestal`

Settings: Symmetry On (radial), Remesh **10,000**, 2K, PBR off. Rig: Meshy **Smart Rig (beta)**
or rigid tentacle segments keyed in Blender (recommended). Tentacles at least 15 cm thick.

## Animation clips (keyed in Blender)

| Clip | Status | Motion prompt (placeholder length) |
| --- | --- | --- |
| `idle` | **Plays today** | Tentacles writhe slowly, trunk breathes, maw opens and closes, loops (4.0 s) |
| `move` | **Plays today** | Trunk leans and drags forward on its roots, tentacles reaching ahead, loops (2.0 s) |
| `attack` | **Plays today** (every wind-up) | Tentacles curl back, then strike down together, 1.5 s |
| `death` | **Plays today** | Tentacles go limp and droop, trunk sags and sinks, 2.8 s |
| `flinch` | Plays when present | Tentacles recoil inward, 0.3 s |
| `burrow` | Plays when present, at the burrow wind-up (the boss is hidden while under) | Sinks straight down into the floor, tentacles last, 1.0 s |
| `erupt` | Plays when present (else `attack`) | Bursts up out of the floor, tentacles flung wide, 0.8 s |
| `pools` / `nova` / `summon` | Plays when present (else `attack`) | Pools: roots pulse. Nova: tentacles snap outward. Summon: maw gapes wide |

**Stays in code:** hiding and moving while burrowed, the red rings, hazard pools, globs, adds,
phase 2.
