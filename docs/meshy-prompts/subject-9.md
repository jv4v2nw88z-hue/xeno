# Subject 9 (test subject, wild card)

Unlocked at the story's midpoint. An escaped test subject from the survey labs: echolocation, a bolt
pistol in her right hand, left hand free, a Scream ability ([../04-characters.md](../04-characters.md)).

**Read from above:** shaved pale head, thin bare arms, grey gown, nothing on her back. The only
character with no gear on top, so she reads as small and exposed.

## Text to 3D

Prompt:

```
thin young test subject woman, gaunt face, shaved head, pale skin, stained grey hospital test gown to the knees, broken metal restraint cuffs on both wrists with short chain stubs, small metal implant on the throat, thin bare hands open with fingers apart, bare feet, bruises and dried blood stains, grungy industrial horror game asset, chunky readable shapes, flat matte colours, no baked lighting, no shadows, full body, A-pose, arms held out from the body, legs apart, facing forward
```

Negative prompt:

```
baked lighting, shadows, ambient occlusion, glossy, photorealistic, gore, open wounds, text, logo, hair, shoes, floating parts, long chains, loose flowing cloth, weapon, holding objects, base, pedestal
```

The gown must stop at the knees and hug the body: long loose cloth won't follow the rig.

## Image to 3D: reference image prompt

```
full body character concept sheet, front view, orthographic, A-pose, thin young woman test subject, shaved head, pale skin, knee-length stained grey hospital gown, broken metal cuffs on both wrists, small metal implant on throat, bare feet, empty hands, flat colours, clean ink lines, comic style, plain light grey background, no shadows
```

## Settings

| Setting | Value |
| --- | --- |
| Pose | A-pose |
| Symmetry | On |
| Remesh | Triangles, **8,000** |
| Texture | 2K, PBR off |
| Rig | Humanoid, Mixamo, **fingers on** (`include_fingers`), height **1.65 m** |
| Colours to check | Gown about `#9aa6a6`, pale skin `#cfc4bc`, dried blood `#3a0f0c` (small patches only), steel cuffs `#6b7178` |

## Animation clips

| Clip | Status | Meshy library search words | Motion prompt |
| --- | --- | --- | --- |
| `Idle` | **Plays today** (`anims.idle`) | idle, nervous idle, scared | Hunched, shivering a little, shifting weight from foot to foot, glancing around, loops |
| `Walking` | **Plays today** (`anims.walk`) | walk, sneak, barefoot walk | Quiet barefoot steps, hunched, loops |
| `Running` | **Plays today** (`anims.run`) | run, panic run | Fast, light, a little unsteady run, loops |
| `Strafe_Left` | Plays when present (loops) | strafe left | Light side steps left, loops |
| `Strafe_Right` | Plays when present (loops) | strafe right | Light side steps right, loops |
| `Walk_Back` | Plays when present (loops) | walk backward | Backing away, hunched, loops |
| `Hit_Flinch` | Plays when present | hit reaction | Sharp flinch, shoulders up, 0.4 s |
| `Dodge_Roll` | Optional: the game has no dodge yet, nothing plays it | dodge, roll, evade | Fast low dive and roll, 0.5 s |
| `Death_Fall` | Plays when present (in place of the code topple) | death, collapse | Crumples to the floor on her side, stays still |
| `Stairs_Down` | Plays when present (loops) | walk down stairs | Quick light steps down steep stairs |
| `Scream` | Plays when present (her Scream; arms follow the clip) | scream, roar, shout | Leans forward, arms pulled back, head forward, screaming, holds 0.8 s, back to idle |

**Stays in code:** aiming and torso twist, the right arm to the bolt pistol (IK), recoil, reload,
equip. Her left hand is free and hangs in the clip's pose.

## Bring it in

1. Download the rigged model and clips as GLB into `assets/_incoming/subject_9/`.
2. Merge: `blender --background --factory-startup --python tools/blender/meshy_prepare.py -- --base assets/_incoming/subject_9/<rigged>.glb --anim ...=Idle --anim ...=Walking --anim ...=Running --out assets/_incoming/char_subject_9_meshy.glb`
3. Check: `godot --headless --path . -s res://tools/godot/meshy_check.gd -- assets/_incoming/char_subject_9_meshy.glb`
4. Copy to `assets/models/characters/char_subject_9_meshy.glb` (Git LFS), import,
   `python -B tools/meshy/apply_import_settings.py assets/models/characters/char_subject_9_meshy.glb`.
5. Licence row in [../asset-licences.md](../asset-licences.md).
6. Agent wires `data/models.json characters.subject_9.skinned` and adds `Idle` to `rig.loop_clips`
   (`meshy-import` skill).
