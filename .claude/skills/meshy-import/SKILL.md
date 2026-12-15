---
name: meshy-import
description: Bring a Meshy AI model or animation into Xeno - rename it, check it against the budgets and the shared 24-bone rig, merge clips onto the rig and decimate in headless Blender, import it with Xeno's settings, log the licence, wire it into data/models.json. Use when the user hands over a Meshy GLB (character, weapon, prop, enemy) or new Meshy clips.
---

# Meshy import

The full guide is `docs/meshy-workflow.md`; numbers are in `data/meshy.json`. Work from the project
root. Blender is `"F:\SteamLibrary\steamapps\common\Blender\blender.exe"` (Steam; not on PATH).
Never ask for, print or write the Meshy API key; tools read `MESHY_API_KEY` from the environment.

1. **Know what it is.** Character (`char_`), weapon (`wpn_`), enemy (`enemy_`), prop (`prop_`) or
   device (`dev_`), what it replaces or adds, which plan made it (paid = team-owned; free = CC BY 4.0,
   needs a credit). If the brief does not say, stop and ask. A new skinned character or a Meshy enemy
   is a design change: flag it in the report.
2. **Drop and rename.** Raw files go in `assets/_incoming/` (ignored by git and Godot). Rename to
   prefix + `snake_case`. Never edit a file that is already in `assets/models/` in place: write the
   new version to `assets/_incoming/` first.
3. **Check:** `godot --headless --path . -s res://tools/godot/meshy_check.gd -- assets/_incoming/<file>.glb`
   Exit 0 = ready. It lists size, triangles, bones, clips and problems (over budget, not the shared
   rig, no clips).
4. **Prepare** in Blender (headless) when the check fails or clips must be merged:
   `"<blender>" --background --factory-startup --python tools/blender/meshy_prepare.py -- --base <base.glb> [--anim <clip.glb>=Name ...] [--rename Old=New] [--length-m L | --height-m H --origin-bottom] --out assets/_incoming/<final>.glb`
   - New clips for an existing character: `--base` is the character's current `.glb` in
     `assets/models/characters/`, `--out` goes to `assets/_incoming/`.
   - It refuses clip files on another rig, decimates over 95%, and writing over an input. Read the
     `MESHY_PREPARE {...}` line. If a decimate is refused, ask for a Remesh in Meshy instead.
   - Run `meshy_check.gd` again on the output.
5. **Copy in and import:** copy to `assets/models/<kind>/`, then
   `godot --headless --path . --import`, `python -B tools/meshy/apply_import_settings.py assets/models/<kind>/<file>.glb`,
   `godot --headless --path . --import`. The import hook (`scripts/models/meshy_import.gd`) puts props
   and enemies on render layer 2 only, loops the clips in `rig.loop_clips`, and warns on problems.
6. **Wire it in through data**, not wrapper scenes: characters in `data/models.json characters.<id>.skinned`
   (model, height_m, yaw_deg, anims, bones, outfit materials), weapons in `weapons.<id>.meshy`
   (yaw_deg, length_m, muzzle/grip/mag markers). New looping clips go in `data/meshy.json rig.loop_clips`.
   Aim, IK, recoil, fire and reload stay in code (`CharacterRig`, `SkinnedPose`).
7. **Licence:** add the row from `docs/meshy-workflow.md` ("Licence row") to `docs/asset-licences.md`.
8. **Test:** extend or add a scene in `scenes/tests/` (see `test_model_skinned`, `test_model_meshy_import`),
   run `tools/run_tests.ps1` (or `tools/run_tests.sh` on Linux after `git lfs pull`), fix every error
   and warning. Also `python -B -m unittest tools/meshy/test_meshy_tools.py` if tools/meshy changed.
9. **Docs and commit:** decision in `docs/decisions.md`, tasks in `docs/tasks.md`, anything undecided
   in `docs/open-questions.md`. Commit the `.glb`, its `.import`, the extracted `*_*.png` and their
   `.import` files with the licence row: `feat(models): ...` or `chore(assets): ...`. Delete what you
   left in `assets/_incoming/`.

API route (optional, spends credits, only when the user asks): `python -B tools/meshy/meshy_api.py --help`.
`--dry-run` shows a request without sending it or needing the key.
