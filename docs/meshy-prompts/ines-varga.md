# Ines Varga (survey engineer, scout)

Unlocked after the Act 1 boss. Seen big in the hub capsule and always lit in runs. Holds the nail gun
in her right hand and the handheld lidar scanner in her left ([../04-characters.md](../04-characters.md)).

**Read from above:** white hard hat with a lamp, survey backpack with a short antenna mast, olive
overalls. Hi-vis orange only as vest panels and straps, so she doesn't read as WARDEN-7.

## Text to 3D

Prompt (paste as one line):

```
female survey engineer in her forties, tired determined face, scuffed white hard hat with a chunky headlamp, olive green work overalls, hi-vis orange vest with wide off-white reflective strips, thick work gloves with separate fingers, hands open with fingers apart, heavy boots, compact survey backpack with a short thick antenna mast, grungy industrial horror game asset, worn dirty paint, chunky readable shapes, flat matte colours, no baked lighting, no shadows, full body, A-pose, arms held out from the body, legs apart, facing forward
```

Negative prompt (if the field is there):

```
baked lighting, shadows, ambient occlusion, glossy, chrome, photorealistic, text, logo, floating parts, loose hair, long hair, thin cables, weapon, holding objects, base, pedestal
```

She is made **empty-handed**: the nail gun and scanner are separate models placed in code.

## Image to 3D (better face): reference image prompt

For Meshy Text to Image or any image tool; then feed the image to Image to 3D:

```
full body character concept sheet, front view, orthographic, A-pose, female survey engineer in her forties, white hard hat with headlamp, olive work overalls, hi-vis orange vest with off-white reflective strips, work gloves, boots, small survey backpack with a short antenna, empty hands, flat colours, clean ink lines, comic style, plain light grey background, no shadows
```

## Settings

| Setting | Value |
| --- | --- |
| Pose | A-pose |
| Symmetry | On |
| Remesh | Triangles, **9,000** |
| Texture | 2K, PBR off |
| Rig | Humanoid, Mixamo, **fingers on** (`include_fingers`; `meshy_api.py rig` sends it by default), height **1.70 m** |
| Colours to check | Hat white, overalls olive about `#3f4630`, vest orange about `#f0701e`, strips `#d8d8c8` |

## Animation clips

Name each clip as in the first column when merging (`--anim file.glb=Name`).

| Clip | Status | Meshy library search words | Motion prompt |
| --- | --- | --- | --- |
| `Idle` | **Plays today** (`anims.idle`) | idle, breathing, alert idle | Standing, weight on both feet, slow breathing, head turns a little, arms loose at waist height, loops |
| `Walking` | **Plays today** (`anims.walk`) | walk, cautious walk | Careful walk, slightly crouched, short steps, loops |
| `Running` | **Plays today** (`anims.run`) | run, jog | Steady jog, upright, loops |
| `Strafe_Left` | Plays when present (loops) | strafe left, side step | Side steps to her left, facing forward, loops |
| `Strafe_Right` | Plays when present (loops) | strafe right, side step | Side steps to her right, facing forward, loops |
| `Walk_Back` | Plays when present (loops) | walk backward | Walking backwards, looking forward, loops |
| `Hit_Flinch` | Plays when present | hit reaction, flinch | A short hit from the front, torso jerks back, recovers in 0.4 s |
| `Dodge_Roll` | Optional: the game has no dodge yet, nothing plays it | dodge, roll, dive roll | Quick forward roll back to standing in about 0.6 s |
| `Death_Fall` | Plays when present (in place of the code topple) | death, fall backward | Hit hard, knees buckle, falls on her back, stays still |
| `Stairs_Down` | Plays when present (loops) | walk down stairs | Walking down steep stairs, hand reaching for a rail |
| `Beacon_Drop` | Plays when present (her survey beacon; arms follow the clip) | kneel, place object, crouch | Quick crouch, sets something on the floor in front, stands up, about 0.8 s |

**Stays in code:** aiming and torso twist, both arms reaching to the nail gun and the scanner (IK),
recoil, reload, equip, raising the scanner on a pulse, the scanner's spin.

## Bring it in

1. Download the rigged model and each clip as GLB into `assets/_incoming/ines_varga/`.
2. Merge the clips onto the model:
   `blender --background --factory-startup --python tools/blender/meshy_prepare.py -- --base assets/_incoming/ines_varga/<rigged>.glb --anim assets/_incoming/ines_varga/<idle>.glb=Idle --anim ...=Walking --anim ...=Running --out assets/_incoming/char_ines_varga_meshy.glb`
   (Blender is the Steam install; see [../meshy-workflow.md](../meshy-workflow.md)).
3. Check: `godot --headless --path . -s res://tools/godot/meshy_check.gd -- assets/_incoming/char_ines_varga_meshy.glb`
4. Copy to `assets/models/characters/char_ines_varga_meshy.glb` (Git LFS takes `*.glb` and `*.png`
   automatically), then import and run `python -B tools/meshy/apply_import_settings.py assets/models/characters/char_ines_varga_meshy.glb`.
5. Add a row to [../asset-licences.md](../asset-licences.md) (template in meshy-workflow.md, "Licence row").
6. Hand it to an agent to wire up: `data/models.json characters.ines_varga.skinned` (anims, height,
   yaw 180, outfit material) and `Idle` in `data/meshy.json rig.loop_clips`. Use the `meshy-import`
   skill.
