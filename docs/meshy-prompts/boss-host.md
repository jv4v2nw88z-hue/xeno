# THE HOST (Act 2 boss, crew quarters)

Attacks: lash, blink, summon (Drifters) (`data/enemies.json boss_act2`). Only the focus beam exposes
it. Placeholder: rigid parts, r 0.7 m, h 2.8 m. **The look is not confirmed**
([../open-questions.md](../open-questions.md), "Boss looks before Meshy"); confirm before spending
credits.

**Read from above:** tall and narrow, a long coat, extra arms folded on its back like a spine of
fingers.

## Text to 3D

```
tall thin figure in a long stained crew coat to the knees, 2.8 metres tall, wearing a pale stretched human face as a mask, too-long neck, four extra thin arms folded flat against its back, long clawed hands, bare grey feet, grungy industrial horror game asset, chunky readable shapes, flat matte colours, no baked lighting, no shadows, full body, A-pose, arms held out from the body, legs apart, facing forward
```

Negative: `baked lighting, shadows, glossy, photorealistic, gore, text, logo, floating parts, cape, flowing cloth, hair, base, pedestal`

Settings: A-pose, Symmetry On, Remesh **9,000**, 2K, PBR off. Rig: Humanoid, Mixamo, no fingers,
height 2.8 m, with the extra arms as rigid parts on the upper spine. Keep the coat tight to the legs.

## Animation clips

| Clip | Status | Meshy library search words | Motion prompt (placeholder length) |
| --- | --- | --- | --- |
| `idle` | **Plays today** | creepy idle | Stands very still, head tilting slowly, extra arms twitching, loops (3.4 s) |
| `move` | **Plays today** | slow walk, creepy walk | Slow even gliding steps, upper body still, loops (1.2 s) |
| `attack` | **Plays today** (every wind-up) | swipe, slash | Extra arms unfold, then all lash forward in a wide swipe, 1.1 s |
| `death` | **Plays today** | death, fall backward | Mask slips, arms go limp, falls straight back, 2.2 s |
| `flinch` | Plays when present | hit reaction | Mask jerks to one side, 0.3 s |
| `lash` | Plays when present (else `attack`) | swipe | As `attack` |
| `blink` | Plays when present (else `attack`) | (key it) | Folds in on itself to nothing, 0.3 s (the teleport is code) |
| `summon` | Plays when present (else `attack`) | cast, arms raise | Arms spread wide, head back, 1.0 s |

**Stays in code:** the blink move itself, red fans and rings, spawning adds, phase 2.
