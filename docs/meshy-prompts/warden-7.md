# WARDEN-7 (maintenance robot, starter)

> **Brian, Dec 15: WARDEN-7 is finished.** Nothing here is planned; the list stays for reference. If his clips are ever made, the code already plays the strafes, walk back, flinch, death and stairs ones.

The model is done: `assets/models/characters/char_warden_7_meshy.glb` (Meshy, rigged on the shared
24-bone rig, clips `Idle_02`, `Walking`, `Running`). This file lists the clips still to add. New clips
are made on **this same rigged model** in the Meshy web app (open the rigged WARDEN-7 > Animate), then
merged with `meshy_prepare.py` (`--base` is the current file).

Model fixes still open (not clips): textures 4096 -> 2048, the missing lidar puck on the head
([../open-questions.md](../open-questions.md)).

## Animation clips

| Clip | Status | Meshy library search words | Motion prompt |
| --- | --- | --- | --- |
| `Idle_02` | **Plays today** (`anims.idle`) | (have it) | Robot standing still, small servo sway, loops |
| `Walking` | **Plays today** (`anims.walk`) | (have it) | Heavy robot walk, loops |
| `Running` | **Plays today** (`anims.run`) | (have it) | Heavy robot run, loops |
| `Title_Idle` | **Plays when present** (title screen, `data/title.json stage.warden.stand_clip`) | look around idle, alert idle, rifle idle | Standing guard, rifle low, head turns slowly left and right, loops about 6 s ([title-scene.md](title-scene.md)) |
| `Rifle_Idle` | Wanted (loop clip; no code yet) | rifle idle, gun ready idle, aim idle | Standing with a rifle held ready at the hip, feet apart, still, loops |
| `Strafe_Left` | Wanted (loop clip; no code yet) | strafe left | Heavy side steps left, facing forward, loops |
| `Strafe_Right` | Wanted (loop clip; no code yet) | strafe right | Heavy side steps right, facing forward, loops |
| `Walk_Back` | Wanted (loop clip; no code yet) | walk backward | Backing off with heavy steps, facing forward, loops |
| `Hit_Flinch` | Wanted (open task) | hit reaction | Rocks back on its heels from a hit, 0.4 s |
| `Dodge_Roll` | Wanted (open task) | dodge, side step, roll | Short heavy lunge or roll forward, 0.6 s (a robot may suit a dash better than a roll) |
| `Death_Fall` | Wanted (code tips the body today) | death, fall, power down | Powers down: head drops, knees lock, topples forward, stays still |
| `Stairs_Down` | Wanted (open task) | walk down stairs | Heavy careful steps down steep stairs |

**Stays in code:** aiming and torso twist, both arms to the rifle's grips (IK), recoil, reload,
equip, Overclock, the pulse (the lidar spin-up on the head).

## Bring it in

1. Download each clip as GLB into `assets/_incoming/warden_7/`.
2. `blender --background --factory-startup --python tools/blender/meshy_prepare.py -- --base assets/models/characters/char_warden_7_meshy.glb --anim assets/_incoming/warden_7/<file>.glb=Rifle_Idle --anim ... --out assets/_incoming/warden_7/char_warden_7_meshy.glb`
   (add `--texture-px 2048` to shrink the textures at the same time).
3. Check with `meshy_check.gd`, copy over the file in `assets/models/characters/`, reimport.
4. An agent maps the new clips in `data/models.json characters.warden_7.skinned.anims` and writes the
   code that plays them (`meshy-import` skill). Licence row already exists; update its clip list.
