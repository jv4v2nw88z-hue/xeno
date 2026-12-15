# Sgt. Okafor (security officer, hunter)

Unlocked by finding his body and dog tags in a run. Holds the pump shotgun in both hands; a motion
tracker on his left wrist; fires a flare gun ([../04-characters.md](../04-characters.md)). The same
model, posed, is his body on the floor.

**Read from above:** peaked cap, wide dented armour vest, navy all over, long shotgun. Off-white
reflective strips are the accent.

## Text to 3D

Prompt:

```
middle-aged station security sergeant, broad shoulders, stern tired face, navy peaked cap, dark navy uniform, thick dented armour vest with off-white reflective strips, chunky motion tracker strapped to the left wrist, utility belt with pouches, bare hands open with fingers apart, heavy boots, grungy industrial horror game asset, worn dirty fabric, scuffed armour, chunky readable shapes, flat matte colours, no baked lighting, no shadows, full body, A-pose, arms held out from the body, legs apart, facing forward
```

Negative prompt:

```
baked lighting, shadows, ambient occlusion, glossy, chrome, photorealistic, text, logo, badge text, floating parts, thin straps, weapon, holding objects, helmet visor, base, pedestal
```

Made **empty-handed**; the shotgun is a separate model.

## Image to 3D: reference image prompt

```
full body character concept sheet, front view, orthographic, A-pose, middle-aged station security sergeant, navy peaked cap, dark navy uniform, thick dented armour vest with off-white reflective strips, chunky motion tracker on left wrist, utility belt, boots, empty hands, flat colours, clean ink lines, comic style, plain light grey background, no shadows
```

## Settings

| Setting | Value |
| --- | --- |
| Pose | A-pose |
| Symmetry | On (the wrist tracker breaks it a little; fine) |
| Remesh | Triangles, **9,000** |
| Texture | 2K, PBR off |
| Rig | Humanoid, Mixamo, **fingers on** (`include_fingers`), height **1.85 m** |
| Colours to check | Navy about `#1f2a3d`, dark navy `#141b27`, strips `#d8d8c8`; the tracker's small screen may glow, but not sensor green |

## Animation clips

| Clip | Status | Meshy library search words | Motion prompt |
| --- | --- | --- | --- |
| `Idle` | **Plays today** (`anims.idle`) | idle, guard idle, alert | Standing guard, heavy and still, slow breathing, loops |
| `Walking` | **Plays today** (`anims.walk`) | walk, patrol walk | Steady heavy walk, upright, loops |
| `Running` | **Plays today** (`anims.run`) | run | Heavy run, leaning forward, loops |
| `Strafe_Left` | Plays when present (loops) | strafe left | Side steps left, facing forward, loops |
| `Strafe_Right` | Plays when present (loops) | strafe right | Side steps right, facing forward, loops |
| `Walk_Back` | Plays when present (loops) | walk backward | Backing off slowly, facing forward, loops |
| `Hit_Flinch` | Plays when present | hit reaction | Absorbs a hit in the chest, half a step back, 0.4 s |
| `Dodge_Roll` | Optional: the game has no dodge yet, nothing plays it | dodge, roll | Heavy shoulder roll forward back to standing, 0.6 s |
| `Death_Fall` | Plays when present (in place of the code topple) | death, fall forward | Drops to his knees, then falls forward, stays still |
| `Stairs_Down` | Plays when present (loops) | walk down stairs | Walking down steep stairs |
| `Dead_Lying` | Wanted, not wired yet (his body on the floor is a rigid prop today) | dead, lying, sleeping on floor | One still frame: lying on his side against a wall, one arm out, head down |

**Stays in code:** aiming and torso twist, both arms to the shotgun (IK), recoil, the pump action,
reload, equip, raising the wrist tracker on a ping, firing the flare gun.

## Bring it in

1. Download the rigged model and clips as GLB into `assets/_incoming/okafor/`.
2. Merge: `blender --background --factory-startup --python tools/blender/meshy_prepare.py -- --base assets/_incoming/okafor/<rigged>.glb --anim ...=Idle --anim ...=Walking --anim ...=Running --out assets/_incoming/char_okafor_meshy.glb`
3. Check: `godot --headless --path . -s res://tools/godot/meshy_check.gd -- assets/_incoming/char_okafor_meshy.glb`
4. Copy to `assets/models/characters/char_okafor_meshy.glb` (Git LFS), import,
   `python -B tools/meshy/apply_import_settings.py assets/models/characters/char_okafor_meshy.glb`.
5. Licence row in [../asset-licences.md](../asset-licences.md).
6. Agent wires `data/models.json characters.okafor.skinned` and adds `Idle` to `rig.loop_clips`
   (`meshy-import` skill). Using it for his body (`okafor_body`) is a separate change.
