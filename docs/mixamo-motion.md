# WARDEN-7's Mixamo motion

WARDEN-7 moves with free Mixamo clips that Brian downloaded (Dec 17, 2026), baked onto his own
24-bone Mixamo rig. No Meshy credits. His model and textures are unchanged: only motion is committed.

## Pipeline

- **Source clips** (not in the repo, 125 MB): Pro Rifle Pack, the 8-way pack, Basic Shooter and loose
  clips, "FBX Without Skin" on Y Bot. Cloud copy: `/mnt/project-files/xeno-mixamo/`.
- **Manifest:** `data/mixamo.json` names each clip, its source file and how its root moves
  (`loop` strips the travel, `still`, `keep` for a death that falls forward, `turn` for a turn in place).
- **Bake:** `tools/mixamo/bake.sh <clip folder>` runs `tools/mixamo/bake_mixamo.gd` headless. It
  retargets each clip onto WARDEN-7's skeleton (A-pose to T-pose swing alignment), rotates gait loops to
  start on the left foot's contact, measures each clip's ground speed from its planted feet, compresses
  the clips and writes `assets/models/characters/warden_7_mixamo.tres` (36 clips, 433 KB) and
  `tools/mixamo/report.json` (speeds, slide, lengths).
- **Runtime:** `LocomotionTree` (`scripts/models/locomotion_tree.gd`), an AnimationTree that
  `CharacterRig` builds under the model when `data/models.json characters.warden_7.skinned.locomotion`
  exists, then advances itself each frame:
  - idle, or the rifle stance on a stand (title screen, hub look preview);
  - walk and run: an 8-way BlendSpace2D each, synced, played at ground speed over the clip's
    measured speed (`walk_mps`, `run_mps`) so the planted foot stays put. Those speeds were
    calibrated in game (the speed where `test_foot_slide` sees the least slide), and WARDEN-7 walks at
    2.0 m/s and sprints at 5.5 m/s (`data/characters.json`), so the clips play at about full rate;
  - one-shots: start, stop, turn in place, dodge (C), and a hit on the upper body only;
  - an act layer for the death clip, which holds its last frame.
- `LowerBody` (`scripts/models/lower_body.gd`) runs before `SkinnedPose`: it holds the legs while the
  aim turns on the spot, leans the spine into acceleration and turns, and lifts the head while running
  so it clears the stock. `SkinnedPose` then twists the torso into the hold, keeps the head on the aim
  and reaches the arms to the rifle grips, as before.

## Tests

- `test_foot_slide`: walk and sprint in 8 directions; fails when the planted feet slide more than the
  Dec 17 baseline plus a margin, a foot leaves the floor, or the walk or sprint speed drifts more than
  10% from the clips' average speed.
- `test_model_skinned`: the tree, its clips and no rifle clipping in idle, walk, run and the stance.
- `test_anim_extras` checks the model's own AnimationPlayer path with the locomotion section set aside.

## Adding a clip

Download it "Without Skin" at 30 fps, add it to `data/mixamo.json`, rerun the bake, then use it from
the locomotion section. Ines, Okafor and Subject 9 can share this setup once they use the same rig.

## Ines (Dec 18, 2026)

Ines plays the same 36 clips through the same `LocomotionTree` (`characters.ines_varga.skinned.locomotion`).

- **Carry:** `godot --headless --path . --script res://tools/mixamo/retarget_library.gd -- data/mixamo_retarget.json ines_varga`
  turns `warden_7_mixamo.tres` into `ines_varga_mixamo.tres` (her bones, 1.70 m, fingers follow the hand;
  it needs no Mixamo files). Her run swing is shortened (`leg_swing_scale.run`) and her back-sprint is the
  walk-back clips (`alias`); `hips_lift_frac` keeps her toes on the floor.
- **Tests:** `test_foot_slide_ines` (median planted-foot slide, her walk 2.05 and sprint 2.77 m/s),
  `test_model_ines_skinned` (tree, fingers, no clipping, reload, emote, dodge, beacon drop),
  `test_weapon_weight`.
- **Her own clips** (the beacon drop) stay playable on the tree as `own/<clip>`.
- **Fingers and trigger:** `skinned.fingers` curls; the clips have none.
- **Gun weight:** `weapons.nail_gun.weight` (`scripts/models/weapon_weight.gd`).
- **Re-bake:** with the Pro Rifle, Basic Shooter and 8-way packs, make a manifest like `data/mixamo.json`
  with her model and 1.70 m and run `tools/mixamo/bake.sh`; her speeds then come from her own feet.
