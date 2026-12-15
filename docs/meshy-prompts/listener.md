# Listener (blind crawler)

Blind and deaf to everything but pulses; charges the source. Placeholder: rigid parts, r 0.55 m,
h 1.2 m.

**Read from above:** low and wide, a huge split fan of ear membranes for a head. No other enemy has
a wide flat top.

## Text to 3D

```
blind crawling creature on four long limbs, low to the ground, its head a huge split fan of thin ear membranes like a satellite dish, no eyes, pale wet grey skin, ribs showing, grungy industrial horror game asset, chunky readable shapes, thick membrane edges, flat matte colours, no baked lighting, no shadows, full body, legs apart, facing forward
```

Negative: `baked lighting, shadows, glossy, photorealistic, eyes, text, logo, floating parts, tail, hair, base, pedestal`

Settings: Symmetry On, Remesh **5,000**, 2K, PBR off. Rig: Meshy **Quadruped** (its library is a
dog walk) or rigid parts keyed in Blender (recommended: the shell fix is not in yet, P0.2). Make the
ear membranes thick (5 cm or more) or they vanish.

## Animation clips

| Clip | Status | Meshy library search words (quadruped) | Motion prompt (placeholder length) |
| --- | --- | --- | --- |
| `idle` | **Plays today** | dog idle | Crouched still, ear fan slowly opening and closing, turning toward sounds, loops (3.2 s) |
| `move` | **Plays today** | dog walk | Slow deliberate creep, limbs lifting high, fan held up, loops (1.4 s) |
| `attack` | **Plays today** (its charge) | dog run, pounce | Fan folds back flat, body drops low and lunges forward, 0.9 s |
| `death` | **Plays today** | (none; key it) | Fan collapses, limbs splay out, falls flat, 1.3 s |
| `flinch` | Wanted (open task) | (key it) | Fan snaps shut, 0.3 s |

**Stays in code:** charging at a pulse (speed and path), turning.
