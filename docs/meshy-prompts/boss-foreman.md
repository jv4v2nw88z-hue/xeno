# THE FOREMAN (Act 1 boss, pump halls)

The first big set piece; every player sees it. Attacks: slam, charge, spit (`data/enemies.json
boss_act1`). Armour plates that a pulse or the focus beam exposes. Placeholder: rigid parts, r 1.1 m,
h 3.0 m. Its look follows the placeholder; it is the one boss look the plan treats as settled enough
to make.

**Read from above:** a huge hunched back with tanks and hoses, a hammer arm far bigger than the
other. Lopsided on purpose.

## Text to 3D

```
hulking pump-hall foreman fused with his machine, 3 metres tall, hunched, a huge hydraulic piston hammer for a right arm, a clawed left hand, heavy armour plates bolted into his flesh, rusted gas tanks and thick hoses on his back, a cracked hard hat sunk into the skull, torn dull orange work suit, grungy industrial horror game asset, rust and wet flesh, chunky readable shapes, flat matte colours, no baked lighting, no shadows, full body, A-pose, arms held out, legs apart, facing forward
```

Negative: `baked lighting, shadows, glossy, chrome, photorealistic, text, logo, floating parts, thin cables, base, pedestal`

Settings: A-pose, Symmetry Auto, Remesh **9,000**, 2K, PBR off. Rig: Humanoid, Mixamo, no fingers,
height 3.0 m; the hammer and claw ride on the hand bones as rigid parts. Shell fix P0.2 first, or
cut into rigid parts.

## Animation clips

| Clip | Status | Meshy library search words | Motion prompt (placeholder length) |
| --- | --- | --- | --- |
| `idle` | **Plays today** | heavy idle, brute idle | Heavy breathing, hammer arm resting on the floor, tanks hissing, loops (3.0 s) |
| `move` | **Plays today** | heavy walk, giant walk | Slow stomping walk, dragging the hammer, loops (1.5 s) |
| `attack` | **Plays today** (every attack's wind-up) | heavy attack, overhead smash | Raises the hammer high over its head, then slams it into the floor, 1.4 s |
| `death` | **Plays today** | death, fall forward | Staggers, drops to its knees, falls forward onto the hammer, 2.4 s |
| `flinch` | Plays when present | hit reaction | Plates rattle, half a step back, 0.4 s |
| `slam` | Plays when present (else `attack`) | overhead smash | As `attack` |
| `charge` | Plays when present (else `attack`) | charge, run, shoulder charge | Lowers its head and shoulder, heavy sprint forward, loops |
| `spit` | Plays when present (else `attack`) | roar, throw | Rears back, then heaves its chest forward, spraying from its mouth, 0.8 s |
| `wake` | Plays when present (once, when it wakes) | stand up, roar | Lifts its head from a slump, rises, roars, 1.5 s |

**Stays in code:** phase 2 speed-up, the red rings and lines, the glob spray, armour exposure
(the health bar turns gold).
