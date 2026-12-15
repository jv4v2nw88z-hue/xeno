# How WARDEN-7 holds his rifle

The rules for a two-handed long gun on a skinned character, the numbers WARDEN-7 uses, and how to
fit a new rifle model (a Meshy GLB) with no code. Brian asked for this on 2026-12-15 after the first
fixes still clipped ("research similar games and compare so we can have the gun look more natural in
the characters hands").

## What similar games do

Top-down and third-person shooters (Dead Ops Arcade, Alienation, The Ascent, Helldivers 2, The Last of
Us, Gears of War) all hold a rifle the same way, and they all keep the gun out of the body the same way:

1. **The stock sits in the shoulder pocket.** The butt rests just inside the right shoulder joint and a
   little below it, never on the chest. The gun is placed from the shoulder, so it moves with the
   upper body, not with whatever the clip does to the wrist.
2. **The barrel is parallel to the aim.** The rifle points where the character aims; the body turns
   (about 45 degrees for a right-handed hold) so the rifle sits across the front, not through it.
3. **Right elbow out and down, left elbow under.** The trigger arm's elbow points out to the side and
   down, so the forearm runs beside the stock, not through it. The support hand cups the handguard
   from below with the elbow under the gun.
4. **Hands come from IK, not from the clip.** A two-bone IK chain per arm with an elbow hint (pole)
   puts each hand on a grip marker on the gun. The left hand follows a marker on the gun (Unreal's
   "virtual bone" / hand IK bone), so the same body clips work with any rifle.
5. **Size to the body.** A full rifle is about half the character's height (an M16 is 1.0 m against a
   1.8 to 2.0 m soldier, about 0.5 to 0.57 of the height).

What Xeno did before, and why it clipped: the gun was placed from the right hand (muzzle on the
gun line, hand reaching to it), so the stock lay along the line from the shoulder to the wrist, which
is exactly where the forearm is.

## WARDEN-7's numbers

All in `data/models.json`. The test scene `scenes/tests/test_model_skinned.tscn` checks them.

| What | Value | Where |
| --- | --- | --- |
| Rifle | Meshy M16, 1.0 m, grey cel-shaded | `weapons.assault_rifle.meshy` |
| Body height | 2.0 m (rifle is 0.5 of it) | `characters.warden_7` |
| Butt from his right shoulder joint (right, up, forward; rig space) | 0.18, 0.07, -0.12 m | `skinned.stock_from_shoulder_m` |
| Right elbow hint (out and down) | 0.6, -1.0, 0.3 | `skinned.elbow_pole` |
| Left elbow hint (under the gun) | -0.3, -1.0, 0.0 | `skinned.elbow_pole_l` |
| Torso turn toward the aim | 48 degrees | `skinned.torso_twist_deg` |

Each frame `SkinnedPose` turns the torso, then puts the rifle's `Butt` marker at the shoulder plus
`stock_from_shoulder_m` (`CharacterRig.shoulder_weapon`), then reaches both arms to the grips. Recoil,
reload and equip still move the gun on the `Kick` node above it.

Checked with `tools/godot/hold_check.gd` (a mesh inside test, rifle against every body part but the
hands): zero touching points in idle, aim, walk, run and `Title_Idle`. Nearby values that still
touched in the walk: 0.17, 0.06, -0.13 (6 points on the right shoulder) and 0.17, 0.08, -0.13 (3).

## Fitting a new rifle (a Meshy GLB)

No code. On the PC:

1. Make it in Meshy from a side view, about 2,000 triangles, 1K to 2K texture, then size it with
   `tools/blender/meshy_prepare.py --length-m 1.0` ([meshy-workflow.md](meshy-workflow.md) "Making a
   weapon").
2. Drop the file at `assets/models/weapons/wpn_<name>_meshy.glb` and open the project once so Godot
   imports it. Log it in `docs/asset-licences.md`.
3. In `data/models.json weapons.<id>.meshy` set:
   - `model`: the `res://` path; `length_m`: its length; `yaw_deg`: the turn that points its muzzle
     along -Z (90 when the muzzle points +X in the file).
   - Markers in the turned rifle's own space (metres, -Z is forward, +Y is up): `muzzle_m` (barrel
     tip), `grip_r_m` (pistol grip, where the trigger finger sits), `grip_l_m` (under the handguard),
     `mag_m` (magazine), `butt_m` (back of the stock, middle of the butt plate).
   - `metallic` 0 and `roughness` about 0.9 (the world has no reflections; metal reads black).
   - `skin_primary`: the material a weapon skin tints, named `<id>_<material>` (the game renames a
     weapon's materials so the character's outfit never tints the gun; for a Meshy file that is
     usually `assault_rifle_Material_0`).
   - `use_meshy` true on the weapon.
4. Run `tools/run_tests.sh test_model_skinned test_weapon_models`. If the clip check fails, run
   `hold_check.gd` with a few candidate offsets and set the winner in `stock_from_shoulder_m`:

   ```
   xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --path . \
     -s res://tools/godot/hold_check.gd -- 0.18,0.07,-0.12 0.19,0.06,-0.12
   ```

   (On Windows, run it without xvfb-run; it needs a window, not `--headless`.)
5. Look at it: `tools/godot/rifle_shots.gd` renders him from six sides (`clip=Title_Idle` for the
   title pose).

A longer or shorter gun (shotgun, SMG) keeps the same rules: put `butt_m` on the stock and the
shoulder offset holds; a gun with no stock and no `butt_m` falls back to the old hand-placed hold.
