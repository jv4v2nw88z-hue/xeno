# Drifter (shambling crew worker)

The most common enemy, every act, in groups of 3 to 6. Seen most often in the close light, and its
silhouette shapes the red shell. Placeholder: rigid parts, r 0.4 m, h 1.8 m.

**Read from above:** a hunched hump of a back, head hanging low and forward, arms too long. Its torn
orange suit is dirty and dull (crew remnant), never bright hazard orange.

## Text to 3D

```
shambling infected crew worker, badly hunched, limping, torn and filthy dull orange work suit, arms too long hanging past the knees, head hanging low and forward, face lost under pale bone-white growth, bare grey skin showing through rips, one boot missing, grungy industrial horror game asset, wet dark stains, chunky readable shapes, flat matte colours, no baked lighting, no shadows, full body, A-pose, arms held out from the body, legs apart, facing forward
```

Negative: `baked lighting, shadows, glossy, photorealistic, gore close-up, text, logo, floating parts, thin tendrils, hair, weapon, base, pedestal`

Settings: A-pose, Symmetry Auto, Remesh **5,000** triangles, 2K, PBR off. Rig: Humanoid, Mixamo,
no fingers, height 1.8 m.

**Before it can be used:** the red point shell can't follow a skinned mesh yet
([../meshy-remake-plan.md](../meshy-remake-plan.md) P0.2, option a). Until that fix lands, use the
Meshy mesh cut into rigid parts and key the clips in Blender.

## Animation clips

Names must be exactly these (`EnemyAnimator` contract).

| Clip | Status | Meshy library search words | Motion prompt (placeholder length) |
| --- | --- | --- | --- |
| `idle` | **Plays today** | zombie idle, sway | Swaying in place, head lolling, one shoulder twitching, loops (2.6 s) |
| `move` | **Plays today** (speed follows its walk) | zombie walk, limp walk | Dragging limp: good leg steps, bad leg drags, arms swinging loose, loops (1.3 s) |
| `attack` | **Plays today** (every wind-up) | zombie attack, lunge, swipe | Rears back, then lunges forward with a two-arm downward swipe, 0.9 s |
| `death` | **Plays today** (the corpse copy) | zombie death, fall | Knees give way, slumps forward onto its face, stays still, 1.5 s |
| `flinch` | Wanted (open task; no code) | hit reaction | Jerks back from a hit, 0.3 s |

**Stays in code:** the freeze when scanned (pose holds), its speed, turning to face its target.

Import: `enemy_drifter_meshy.glb` in `assets/models/enemies/` (Git LFS); licence row in
[../asset-licences.md](../asset-licences.md). A Meshy enemy is a design change: an agent wires it
with the `meshy-import` skill and flags it.
