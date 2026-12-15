# Stalker (tall hunter)

Fast, hunts alone, **freezes when a pulse touches it** (the pose holds still mid-motion, so every
clip frame must look scary frozen). Placeholder: rigid parts, r 0.25 m, h 2.4 m.

**Read from above:** the tallest, thinnest outline; a long blade-shaped skull pointing forward.

## Text to 3D

```
very tall gaunt hunter creature, 2.4 metres, thin long limbs, legs bending backwards like a dog, long blade-shaped eyeless skull pointing forward, wet grey skin stretched over bones, ragged scraps of a crew uniform, long fingers fused into claws, grungy industrial horror game asset, chunky readable shapes, flat matte colours, no baked lighting, no shadows, full body, A-pose, arms held out from the body, legs apart, facing forward
```

Negative: `baked lighting, shadows, glossy, photorealistic, text, logo, floating parts, wings, tail, hair, base, pedestal`

Settings: A-pose, Symmetry On, Remesh **5,000**, 2K, PBR off. Rig: try Humanoid, Mixamo, no
fingers, height 2.4 m. If the backward legs rig badly, use rigid parts and key the clips in Blender.
Same shell fix needed as the Drifter (P0.2).

## Animation clips

| Clip | Status | Meshy library search words | Motion prompt (placeholder length) |
| --- | --- | --- | --- |
| `idle` | **Plays today** | creepy idle, crouch idle | Crouched low, head tilting slowly side to side, listening, loops (3.0 s) |
| `move` | **Plays today** | sneak walk, crawl fast, creature run | Long fast loping strides, low to the ground, loops (0.62 s) |
| `attack` | **Plays today** | lunge, pounce | Coils down, then a long forward lunge with both claws, 0.8 s |
| `death` | **Plays today** | death, collapse | Folds up limb by limb and drops in a heap, 1.6 s |
| `flinch` | Plays when present | hit reaction | Recoils and hisses, 0.3 s |

**Stays in code:** the freeze in a pulse (animation speed 0), speed and turning.
