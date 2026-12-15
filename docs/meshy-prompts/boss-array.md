# THE ARRAY (Act 3 boss, survey labs)

Attacks: beam, nova, summon (Swarm); it answers every pulse with a nova (`data/enemies.json
boss_act3`). Placeholder: rigid parts, r 1.25 m, h 2.6 m. **The look is not confirmed**; confirm
before spending credits.

**Read from above:** a ring of dishes around a mast on three legs. Round, mechanical, nothing like
the fleshy bosses.

## Text to 3D

```
survey lidar rig grown into a walking machine creature, 2.6 metres tall, three long jointed metal legs, a central mast, a crown of six round emitter dishes around one large red lens on top, dirty white lab panels and black cables fused with pale growth, grungy industrial horror game asset, chunky readable shapes, thick parts, flat matte colours, no baked lighting, no shadows, single object, legs spread, facing forward
```

Negative: `baked lighting, shadows, glossy, chrome, photorealistic, text, logo, floating parts, thin cables, wires, base, pedestal`

Settings: Symmetry Auto, Remesh **9,000**, 2K, PBR off. **No Meshy rig:** cut the legs, mast,
crown and lens into rigid parts in Blender; the crown spins in code. The lens may glow red (it is an
enemy).

## Animation clips (keyed in Blender)

| Clip | Status | Motion prompt (placeholder length) |
| --- | --- | --- |
| `idle` | **Plays today** | Standing on three legs, mast swaying a little, dishes tilting one by one, loops (4.0 s) |
| `move` | **Plays today** | Tripod walk: one leg at a time steps, body level, loops (1.6 s) |
| `attack` | **Plays today** (every wind-up) | Crouches on its legs, dishes all turn forward, lens tilts down, holds, 1.6 s |
| `death` | **Plays today** | One leg folds, it tips over, crown crashes to the floor, 2.2 s |
| `flinch` | Wanted (open task) | Whole rig shudders, dishes jolt, 0.3 s |
| `beam` / `nova` / `summon` | Wanted (per-attack clips need code) | Beam: lens aims and sweeps. Nova: legs brace, dishes flare outward. Summon: mast lowers, crown opens |

**Stays in code:** the crown spin, the beam sweep and globs, answering a pulse, phase 2.
