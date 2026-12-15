# Meshy AI workflow

How to make Xeno's characters, weapons, props and animations with [Meshy AI](https://www.meshy.ai) and
bring them into the game. WARDEN-7 and his assault rifle were the first two (see the 2026-12-15 Meshy
entries in [decisions.md](decisions.md)). The general rules are in [11-asset-pipeline.md](11-asset-pipeline.md);
this page adds what is specific to Meshy. Facts about Meshy were checked against
[docs.meshy.ai](https://docs.meshy.ai) on 2026-12-15.

**The split:** Meshy makes the model and the **whole-body clips** (walk, run, strafe, rifle-ready
idle, hit, death) on **one shared rig**. Claude Code does everything the upper body does in play
(aim, arm IK, recoil, fire, reload, equip) in code (`CharacterRig`, `SkinnedPose`). Don't make
fire or reload clips in Meshy.

## Tools

| Tool | Where | What |
| --- | --- | --- |
| Meshy web app | [meshy.ai](https://www.meshy.ai) | Make, remesh, texture, rig and animate models; download GLB |
| `tools/meshy/meshy_api.py` | repo | Optional command line for the same through Meshy's REST API (needs `MESHY_API_KEY`) |
| `tools/godot/meshy_check.gd` | repo | Checks a GLB against the rules before it comes in (budget, rig, clips, size) |
| `tools/blender/meshy_prepare.py` | repo | Merges clips onto the shared rig, renames clips, decimates, shrinks textures, scales static models |
| `tools/meshy/apply_import_settings.py` | repo | Sets Xeno's import settings on a GLB Godot has imported once |
| `scripts/models/meshy_import.gd` | repo | Godot import hook: layer rules, looping clips, warnings (rules in `MeshyRules`) |
| `data/meshy.json` | repo | Every number above: budgets, texture sizes, the shared rig's bones, API defaults |
| `.claude/skills/meshy-import/` | repo | The steps an agent follows to bring a model in |

Optional installs (Meshy's Blender add-on, Godot plugin, MCP server, CLI, agent skills) are not in
the repo and need asking first; see "Optional Meshy tools" at the end.

## One-time setup

1. **Account.** Our output is owned by the team because it is made on a paid plan (Meshy Terms of
   Use, section 3.2). API keys and the DCC Bridge (sending a model straight to Blender or Godot) need
   **Pro or higher**. Free-plan output is CC BY 4.0 and must be credited in `asset-licences.md`.
2. **API key (only for the command line or the local MCP server).** Make one on Meshy's
   [API Keys page](https://www.meshy.ai/developers/keys) (Developer Platform; Meshy's examples show keys starting `msy_`).
   Store it **only** as a Windows user environment variable, never in a file:
   - Start menu > type "environment" > **Edit environment variables for your account**
   - User variables > **New...** > Name `MESHY_API_KEY`, Value: your key > OK > OK
   - Close and reopen every terminal and Claude Code so they see it.
   - Check (prints only whether it is set): `python -c "import os; print('set' if os.environ.get('MESHY_API_KEY') else 'missing')"`
   Never paste the key into chat, a script, `.env`, `project.godot` or a commit. `.gitignore`
   catches `.env`, `*.key` and `*api_key*` files in case one is made by mistake.
3. **Blender** is the Steam install (`F:\SteamLibrary\steamapps\common\Blender\blender.exe`, 5.3.1).
   Don't install it any other way.

## Budgets and names

From `data/meshy.json` `categories` (the same as [11-asset-pipeline.md](11-asset-pipeline.md)):

| Prefix | Kind | Folder | Triangles | Texture (imported) | Layers | Rig |
| --- | --- | --- | --- | --- | --- | --- |
| `char_` | playable character | `assets/models/characters/` | 10,000 | 2048 px | kept (CharacterRig) | shared rig (+ finger bones), clips |
| `enemy_` | enemy, boss | `assets/models/enemies/` | 10,000 | 1024 px | render layer 2 only | - |
| `wpn_` | weapon | `assets/models/weapons/` | 2,000 | 1024 px | kept (CharacterRig) | - |
| `prop_` | prop, set dressing | `assets/models/props/` | 2,000 | 1024 px | render layer 2 only | - |
| `dev_` | device (scanner) | `assets/models/devices/` | 2,000 | 512 px | kept | - |

- **Names:** prefix + `snake_case`: `char_ines_varga_meshy.glb`, `wpn_pump_shotgun_meshy.glb`,
  `prop_valve_wheel.glb`. Rename Meshy's download (`Meshy_AI_..._20261215_animate.glb`) before it
  goes into `assets/`. Godot's import hook warns about a file with no prefix.
- **Clip names:** Meshy's animation keys (`Walking`, `Running`, `Idle_02`), or your own in the same
  style. Clips that loop (idle, walk, run, strafe) go in `data/meshy.json` `rig.loop_clips`; the
  import hook sets them to loop.
- **Raw downloads** go in `assets/_incoming/` (git-ignored, and Godot skips it). Only finished,
  renamed files go into `assets/models/`.

## The shared rig

Every Meshy character and clip uses the rig of `assets/models/characters/char_warden_7_meshy.glb`:
24 bones from Meshy's **mixamo** skeleton template (`mixamorig:Hips` ... `mixamorig:RightToeBase`,
plus `headfront`). Characters (`char_`) may also carry Mixamo finger bones (`data/meshy.json
categories.char.fingers`, `rig.finger_bone_prefixes`); `meshy_check.gd` counts them. Godot shows them as `mixamorig_Hips` and so on; the list is in
`data/meshy.json` `rig.bone_names`, and `CharacterRig` finds the twist, head and arm bones by these
names (`data/models.json characters.<id>.skinned.bones`). A model on any other rig is refused by
`meshy_check.gd`, `meshy_prepare.py` and the import hook.

When rigging in Meshy: **humanoid (biped)**, skeleton **Mixamo**, **fingers on** for Ines, Okafor
and Subject 9 (`meshy_api.py rig` sends `include_fingers` from `api.rig_fingers`; `--no-fingers` turns
it off), the character's height. WARDEN-7 has no fingers and stays that way. Meshy
rigs best from a T-pose or A-pose model, facing forward (+Z for the API). Up to 380,000 triangles can
be rigged, so remesh first anyway (see below).

## Making a character

1. **Make the model.** In the Meshy web app: Image to 3D (concept art, front view) or Text to 3D.
   Ask for a **T-pose** or **A-pose**. Keep it flat-coloured: the cel shader does the shading, so
   avoid baked light, ambient occlusion and shiny metal (the world has no reflections; full metal
   reads black).
2. **Remesh** to **10,000 triangles** (Topology: triangle). Meshy's default is 30,000.
3. **Texture** at the default 2K. PBR maps are optional; Godot limits character textures to 2048 px (others to 1024).
4. **Rig** on the shared rig (above).
5. **Animate** on that rig (next section) and download each result as **GLB**.
6. Bring it in ("Bringing a model into the project" below).

## Making animations on the shared rig

1. In the Meshy web app, open the **rigged** character (for WARDEN-7: his rigged model, the one
   `char_warden_7_meshy.glb` came from) > Animate. Pick clips from Meshy's animation library.
   Wanted next (open questions): a rifle-ready idle, strafe left and right, walk backwards, a hit
   flinch, a death fall. Meshy exports at 30 fps.
2. Download each animation as GLB (it holds the mesh, the armature and the clip). Put them in
   `assets/_incoming/<character>/`.
3. Merge them onto the character in one file (Blender, headless; the `^` line breaks are for
   `cmd`; in PowerShell put the command on one line and start it with `&`):

   ```
   "F:\SteamLibrary\steamapps\common\Blender\blender.exe" --background --factory-startup ^
     --python tools/blender/meshy_prepare.py -- ^
     --base assets/models/characters/char_warden_7_meshy.glb ^
     --anim assets/_incoming/warden_7/strafe_left.glb=Strafe_Left ^
     --anim assets/_incoming/warden_7/strafe_right.glb=Strafe_Right ^
     --out assets/_incoming/warden_7/char_warden_7_meshy.glb
   ```

   It checks each clip file has the base's 24 bones (and notes if the rest pose differs), throws
   away the clip files' own meshes, keeps every clip as its own animation, and writes one GLB. Clips
   are named from the file (`=Strafe_Left`) or cleaned from Meshy's name; `--rename Old=New` and
   `--keep-clips a,b` adjust them. The last line is a `MESHY_PREPARE {...}` summary.
4. Check it: `godot --headless --path . -s res://tools/godot/meshy_check.gd -- assets/_incoming/warden_7/char_warden_7_meshy.glb`
5. Copy it over the character's `.glb` in `assets/models/characters/` (it is a new version of the
   same file; git keeps the old one), reimport, and map the new clips in `data/models.json`
   (`characters.<id>.skinned.anims`). Add looping clips to `data/meshy.json rig.loop_clips`.

**Through the API instead of the web app** (needs `MESHY_API_KEY`, spends credits): Meshy can join up
to 10 library clips into one GLB on a rig task:
`python -B tools/meshy/meshy_api.py library --search walk` (free) lists `action_id`s, then
`python -B tools/meshy/meshy_api.py animate <rig_task_id> <id> <id> ...`, then
`python -B tools/meshy/meshy_api.py wait <task_id>` downloads to `assets/_incoming/<task_id>/`. The rig
task must be one of your own API rig tasks, and clips can only be made before that task's files expire
(`expires_at`). Whether the web app's rig of WARDEN-7 shows up as a task the API can use is not known
yet: `python -B tools/meshy/meshy_api.py list --type rig` will tell. If not, keep using the web app for
WARDEN-7's clips, or rig a new character through the API on the mixamo template and check the bones
with `meshy_check.gd`.

## Making a weapon

1. Image to 3D from a side view (barrel pointing left or right). Remesh to **2,000 triangles**.
   Texture at 2K. Keep the magazine as a separate piece if you can (the reload slides it out).
2. Scale and check it:

   ```
   "F:\SteamLibrary\steamapps\common\Blender\blender.exe" --background --factory-startup ^
     --python tools/blender/meshy_prepare.py -- --base assets/_incoming/<file>.glb ^
     --length-m 1.0 --out assets/_incoming/wpn_<name>_meshy.glb
   ```

   `--length-m` sets the longest side (the rigid rifle is 1.03 m); `--max-tris` and `--texture-px`
   default to the category's budget.
3. Turning it to face -Z and the muzzle and grip markers are set in data, not in the file:
   `data/models.json weapons.<id>.meshy` (`yaw_deg`, `length_m`, `muzzle_m`, `grip_r_m`, `grip_l_m`,
   `mag_m`, `butt_m`, `skin_primary` as `<id>_Material_0`). The stock rides his shoulder from
   `butt_m`; [weapon-hold.md](weapon-hold.md) has the steps and the clipping check. Hand that part to
   a Claude Code agent (see below).

## Making a prop or enemy

- Props: Remesh to **2,000 triangles**, `--origin-bottom` (origin at the bottom centre, on the
  floor), `--height-m` for its height. Props are drawn on render layer 2 only (the import hook does
  it) so the lit copies show them; colliders come from the kit piece, not the Meshy mesh
  (`tools/model_swaps.json`, [11-asset-pipeline.md](11-asset-pipeline.md) "Swapping in a downloaded model").
- Enemies: up to 10,000 triangles, render layer 2 only. Enemy models today are code-built scenes
  (`assets/models/enemies/*.tscn`); a Meshy enemy is a design change to flag first.

## Export settings (what Meshy should give you)

| Setting | Value |
| --- | --- |
| Format | **GLB** (glTF binary). Not FBX, OBJ or USDZ |
| Up axis | Y-up (glTF is always Y-up; Godot reads it as is) |
| Scale | 1 unit = 1 m. Characters are scaled to `height_m` in `data/models.json`, so their file scale only has to be sane; weapons and props are scaled in Blender (`--length-m`, `--height-m`) |
| Facing | Characters face +Z in the file (Meshy's rig convention); `data/models.json yaw_deg` turns them to screen up (-Z). Check one export per character |
| Topology | Triangles, remeshed to the budget above |
| Textures | Embedded in the GLB, 2K from Meshy is fine; Godot imports them at the category's `texture_px` (`apply_import_settings.py`), and `meshy_prepare.py --texture-px` also shrinks the file |
| Animation | 30 fps, one GLB per clip from the web app, or several clips per GLB from the API |

## Bringing a model into the project

Run from the project root. For a skill version, see `.claude/skills/meshy-import/SKILL.md`.

1. **Drop** the download in `assets/_incoming/` and rename it (`char_`, `wpn_`, `enemy_`, `prop_`,
   `dev_` + `snake_case`).
2. **Check** it: `godot --headless --path . -s res://tools/godot/meshy_check.gd -- assets/_incoming/<file>.glb`
   (exit code 0 = ready). It prints size, triangles, bones and clips.
3. **Prepare** it if needed (merge clips, decimate, scale): `tools/blender/meshy_prepare.py` as above.
   Prefer Remesh in Meshy over a big decimate; the tool refuses to throw away more than 95%.
4. **Copy** the finished `.glb` into its folder (`assets/models/<kind>/`). Git LFS stores it.
5. **Import and set the settings:**
   ```
   godot --headless --path . --import
   python -B tools/meshy/apply_import_settings.py assets/models/<kind>/<file>.glb
   godot --headless --path . --import
   ```
   This sets scale 1.0, extracted textures with the category's size limit, 30 fps clips and the
   import hook `res://scripts/models/meshy_import.gd`. `--check` only reports.
6. **Log the licence** in [asset-licences.md](asset-licences.md) before committing (row template below).
7. **Wire it in** (data in `data/models.json`, a test in `scenes/tests/`), run `tools/run_tests.ps1`,
   and commit the `.glb`, its `.import`, the extracted PNGs and their `.import` files together:
   `chore(assets): add <asset> (Meshy, team-owned)` or `feat(models): ...` when it is wired in.

## Licence row

```
| <what it is> | `assets/models/<kind>/<file>.glb`, `assets/models/<kind>/<file>_*.png` | Generated by the team with Meshy AI (meshy.ai); downloaded <date> as `<Meshy's file name>` | Owned by the team: made on a paid Meshy plan (Meshy Terms of Use section 3.2). Treated like our own work (CC0-equivalent for this table) | https://www.meshy.ai/terms-of-use | None needed | <date> |
```

Free-plan output: licence "CC BY 4.0", credit "Made with Meshy AI (meshy.ai)" (check Meshy's
current terms for the exact credit).

## Handing a model to a Claude Code agent

Give the agent a self-contained brief:

- The file(s) and where they are (`assets/_incoming/...` or already in `assets/models/...`), and
  what they are for ("Ines Varga's skinned model; replaces `char_ines_varga.tscn` when `use_skinned`
  is true").
- Plan and licence: "made on our paid Meshy plan, team-owned" (or the free-plan credit).
- Which clips are in it and what each is for (`Strafe_Left`: strafing left at walk speed).
- What should happen in game, and that it follows `docs/meshy-workflow.md` and the `meshy-import`
  skill.
- For weapons: which way the barrel points in the file and roughly where the grip and magazine are.

The agent then runs the check, prepares and imports it, adds the data entries and a test scene,
logs the licence and decisions, and runs the suite.

## Known gotchas

- **Bone names:** Blender and Meshy write `mixamorig:Hips`; Godot imports it as `mixamorig_Hips`.
  `data/meshy.json` uses Godot's names; `meshy_prepare.py` compares Blender's names file to file.
- **Blender's bone shape:** Blender's glTF importer adds an `Icosphere` object to draw bones with;
  `meshy_prepare.py` drops it so it is never exported.
- **"More than 4 joint vertex influences"** from the Blender exporter is expected for Meshy rigs:
  glTF keeps the 4 strongest per vertex, as Godot does.
- **Don't use Meshy "Armed" models or clips for the player:** they bake a small gun into the body
  mesh. The game draws its own rifle (the code-built grey M16; the Meshy rifle is off,
  `weapons.assault_rifle.use_meshy` false, since 2026-12-15).
- **The Meshy rifle (`wpn_assault_rifle_meshy.glb`) is 30,000 triangles in the file**, over the
  2,000 gear budget; `meshy_check.gd` and `test_model_meshy_import` report it. Decimating it is an
  open question in [open-questions.md](open-questions.md).
- **The import hook is not set on the two existing Meshy files** (they keep their current import
  settings); run `apply_import_settings.py` on them when someone next reworks them.
- **Rate limits:** the API allows 20 requests a second and 10 running tasks on Pro;
  `meshy_api.py` waits out a 429. Task files expire (`expires_at`): download them soon.

## Optional Meshy tools (not installed; ask first)

All are Meshy's own, checked on docs.meshy.ai on 2026-12-15. None goes into the repo.

| Tool | What | Needs |
| --- | --- | --- |
| [Meshy for Blender](https://www.meshy.ai/integrations/blender) add-on (v0.6.4 zip) | Meshy Bridge: send a model from the web app straight into the open Blender scene; mesh analysis and clean-up panels (for 3D printing). Does not generate in Blender | Pro plan for the bridge; no API key |
| [Meshy for Godot](https://www.meshy.ai/integrations/godot) plugin (v0.1.7 zip) | Bridge on port 5325: send a model from the web app into the open Godot editor (saved under `res://imported_models`) | Pro plan; goes in `res://addons/meshy-godot-plugin`, so it would be committed unless kept local; licence not stated |
| [Meshy MCP server](https://docs.meshy.ai/en/api/remote-mcp) for Claude Code (remote, OAuth) or [local](https://docs.meshy.ai/en/api/local-mcp) (`@meshy-ai/meshy-mcp-server`, MIT) | Lets Claude Code create, rig, animate and download Meshy models as tool calls | Remote: Meshy sign-in in the browser; local: Node 18+ and `MESHY_API_KEY` |
| [Meshy CLI](https://docs.meshy.ai/en/api/cli) (`meshy-cli`, MIT) | Meshy's own command line (`meshy make`, `meshy tasks wait`, `meshy inspect model`) | Node 22+; sign-in or `MESHY_API_KEY` |
| [meshy-3d-agent](https://github.com/meshy-dev/meshy-3d-agent) skills (MIT) | Agent skills for Claude Code built on the CLI | The CLI |
