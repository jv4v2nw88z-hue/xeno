# Mimic (locker with legs) and the lockers prop

> **Dec 18, 2026: the Mimic is now a vending machine spider.** Brian made the spider form and the
> disguise prop in Meshy; the 15 clips are keyed by `tools/blender/mimic_vending_anims.py`. See
> [../mimic-animation.md](../mimic-animation.md). The locker prompts below are the old plan and the
> fallback model (`models.mimic.use_meshy` false).

Shows up as wall dots until it moves. While disguised it must match the lockers prop **exactly**
(same size, same door), so make both together from the same locker. Placeholder: box 0.9 x 1.6 x 0.9 m.

## Text to 3D, two models

Lockers prop first (`prop_lockers`, 1,500 triangles, no rig):

```
dented steel staff locker, single tall door with vent slots and a padlock hasp, chipped grey-green paint, rust at the bottom edge, 0.9 metres wide, 1.6 metres tall, grungy industrial horror game asset, chunky readable shapes, flat matte colours, no baked lighting, no shadows, single object
```

Then the Mimic from the same locker (Image to 3D from a render of the lockers model works best):

```
the same dented steel staff locker split open down the front, six long jointed spider legs folding out of its sides, a toothed fleshy maw behind the bent door, wet dark red inside, grungy industrial horror game asset, chunky readable shapes, flat matte colours, no baked lighting, no shadows
```

Settings: Symmetry Auto, Remesh **4,000**, 2K, PBR off. **No Meshy rig** (not a humanoid): cut the
legs, door and maw into rigid parts in Blender and key the clips there (`build_enemy_models.py`
style).

## Animation clips (keyed in Blender)

| Clip | Status | Motion prompt (placeholder length) |
| --- | --- | --- |
| `idle` | **Plays today** (also its disguise) | Legs folded flat against the body, door shut, sitting on the floor exactly like the lockers prop; nothing moves, loops (4.0 s) |
| `move` | **Plays today** | Legs unfold and skitter, body low and level, door flapping a little, loops (0.7 s) |
| `attack` | **Plays today** | Rears up on the back legs, door swings open, maw lunges forward, 1.0 s |
| `death` | **Plays today** | Legs buckle, slams down on its back, door falls open, 1.4 s |
| `flinch` | Plays when present | Door snaps shut, whole body jolts, 0.3 s |

**Stays in code:** when it is disguised (it plays `idle`), speed and turning.
