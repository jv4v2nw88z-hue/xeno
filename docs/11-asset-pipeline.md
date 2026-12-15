# Asset pipeline

Art arrives late (after the vertical slice gate), and the sensor view hides most of it. This doc sets
the rules so assets come in clean when they do. Every third-party asset is logged in
[asset-licences.md](asset-licences.md) before it is committed; use the `/asset-import` skill.

## Free sources

| Source | What | Licence | Notes |
| --- | --- | --- | --- |
| [Kenney](https://kenney.nl/assets) | Low-poly props, prototype textures, UI, sound effects | CC0 | Good grey-box and industrial kits |
| [Quaternius](https://quaternius.com) | Low-poly characters, robots, sci-fi and industrial packs, many rigged and animated | CC0 | Closest fit for the screenshot 2 look |
| [Poly Haven](https://polyhaven.com) | PBR textures (diamond plate, concrete, rust), HDRIs, some models | CC0 | For the lit layer |
| [Mixamo](https://www.mixamo.com) | Auto-rigging and humanoid animations | Adobe terms: free, royalty-free use inside a game, no redistribution of raw files | **Not** MIT/CC0/CC-BY, so it breaks the `CLAUDE.md` licence rule as written. Listed in [open-questions.md](open-questions.md); don't import until decided. |

## Meshy AI models

Characters, weapons and props made with Meshy AI (WARDEN-7 and his rifle so far) follow
[meshy-workflow.md](meshy-workflow.md): budgets and the shared 24-bone rig in `data/meshy.json`, the
drop checker `tools/godot/meshy_check.gd`, the Blender helper `tools/blender/meshy_prepare.py`
(merge clips, decimate, shrink textures), `tools/meshy/apply_import_settings.py` and the import hook
`scripts/models/meshy_import.gd`. Agents use the `meshy-import` skill.
## Meshy AI (paid plan)

Brian's Meshy output is owned by the team. Which assets are worth remaking in Meshy, with prompts,
rigs, clips and budgets, and the code fixes needed first: [meshy-remake-plan.md](meshy-remake-plan.md).

## Blender + Claude via MCP

- Blender is the one tool for modelling, clean-up and export.
- A community Blender MCP server lets Claude drive Blender (create and edit objects, run Python, export)
  from Claude Code. It is a third-party tool: check its licence and log it before use.
- Keep reusable export scripts in `tools/blender/` so exports are repeatable without the MCP.

## Export rules

- **Format:** glTF 2.0 binary (`.glb`). Not FBX for new assets.
- **Scale:** 1 unit = 1 m. Apply all transforms (scale 1, rotation 0) before export.
- **Axes:** Blender is Z-up; the glTF exporter converts to Y-up (`+Y Up` on). Characters face -Z in Godot
  (forward), which is Blender's +Y; check one export per character.
- **Origins:** props at the bottom centre; characters between the feet.
- **Polycount:** low-poly. Props under ~2,000 triangles, characters under ~10,000.
- **Textures:** PNG, power-of-two sizes, 1024 px or less for props.
- **Naming:** `snake_case`, prefixed by kind: `prop_barrel.glb`, `char_warden7.glb`, `lvl_pump_hall_a.glb`.

## Collision naming (Godot import hints)

Godot reads suffixes on node names inside the glTF and builds physics on import:

| Suffix | Result |
| --- | --- |
| `-col` | Mesh plus a static body with a matching trimesh collision |
| `-colonly` | Collision only (static body), mesh not drawn; use for simplified hulls |
| `-convcol` / `-convcolonly` | As above, but a convex collision shape |
| `-navmesh` | Mesh used as a navigation mesh |
| `-noimp` | Not imported |
| `-loop` (animation names) | Looping animation |

Level geometry must have collision on physics layer 1 (`world`) and must render with the black sensor
material (`assets/materials/sensor_black.tres`) unless it is inside a lit area.

## Materials for the cel-shaded look

Lit models are drawn cel-shaded ([08-art-audio.md](08-art-audio.md)), and most of that is automatic:

- **Characters and weapons** (`CharacterRig`): every opaque, shaded `StandardMaterial3D` is switched to
  toon diffuse and toon specular, gets a rim and an ink outline (`shaders/toon_outline.gdshader`) as its
  next pass. Unshaded and transparent materials (glows, visors, screens) are left alone. Give flat,
  saturated albedo colours; the bands do the shading, so don't bake light or ambient occlusion in.
- **Enemies, bosses, props, walls**: drawn in the light by the lit copies, which use
  `shaders/lit_reveal_toon.gdshader`; the model's own material only lends its colour to enemies
  (`toon.enemy_model_color_mix`). The black stand-in on render layer 2 is unchanged.
- **Outlines** are inverted hulls: they push the surface out along its normals. Export with smooth
  (averaged) normals on hard-edged props, or the outline splits at corners. Keep outline width small
  (`toon.outline_width_m`, `toon.model_outline_width_m`).
- **Render layer 3 (`avatar`)** is the player's own model. The avatar lamp lights only that layer, so
  the player never lights the lit copies around them; the close light does that.

## Folder rules

- `assets/models/` glTF files, one subfolder per kit (`assets/models/kenney_industrial/`).
- `assets/textures/` textures not embedded in a glTF.
- `assets/audio/` `.wav` for short effects, `.ogg` for music and loops.
- `assets/fonts/` open-licence fonts only.
- Binary assets go through Git LFS (see `.gitattributes`). Commit the `.import` file next to each asset.

## Blender to Godot: the scripted pipeline

From Agent 4's log (2026-12-14). Scripts in `tools/blender/`; the import hook is `scripts/levels/unseen_import.gd`.

**Install Blender through Steam** (app 365670, free; Steam keeps it updated). Don't use winget: its download from blender.org is refused (403). **Checked 2026-12-14 with Blender 5.3.1** (on the dev PC it is the Steam install at `F:\SteamLibrary\steamapps\common\Blender\blender.exe`, not on PATH; use the full path in the commands below). The block-out, the export checker and the Godot import hook all work: the generator (140 triangles, 5 colliders) and the water tank (196 triangles, 3 colliders) imported with meshes on render layer 2 only and colliders on physics layer 1. The block-outs are not committed: they are the starting point for modelling, not art.

1. **Units.** Scene > Units: Metric, Unit Scale 1.0. Model Z-up; 1 unit = 1 m. Props have their origin
   at the bottom centre, on the floor (Z = 0). Forward (Godot -Z) is Blender +Y.
2. **One collection per exported file**, named like the file: `prop_generator` -> `prop_generator.glb`.
3. **Names:** `snake_case`. Drawn meshes have no suffix. Colliders carry a Godot import suffix:
   `-convcolonly` (convex, collider only; use one simple hull per part, like the kit pieces),
   `-colonly` (trimesh, collider only), `-col` on a drawn mesh adds a trimesh collider to it (level
   chunks only), `-navmesh`, `-noimp`. Level art must have at least one collider.
4. **Block-out from the kit (optional):** `blender --background --python tools/blender/build_pump_hall_props.py -- --out assets/models/pump_halls/pump_hall_props.blend`
   builds `prop_generator` and `prop_water_tank` from the same sizes as `tools/gen_kit.py` (one
   joined mesh plus one `-convcolonly` hull per kit part, plain grey/blue materials). Model over it.
5. **Export:** `blender --background <file>.blend --python tools/blender/xeno_export.py -- --collection prop_generator --out assets/models/pump_halls/prop_generator.glb`
   (`--max-tris 10000` for characters, `--no-collision` for non-level art). It checks units, names
   and suffixes, that a collider exists, the triangle budget (2,000 for props) and the origin; applies
   rotation and scale; exports GLB, +Y up, modifiers applied, no cameras or lights. Any failed check
   writes nothing and exits 1.
6. **Import in Godot:** select the `.glb` > Import dock > Import Script =
   `res://scripts/levels/unseen_import.gd` > Reimport. Every mesh goes to render layer 2 only and every
   collider to physics layer 1, mask 0 (`LevelRules.apply_layer_rules`). Commit the `.glb` (Git LFS)
   with its `.import` file; log the licence (none needed for our own models).
7. **Use it:** for the lit layer, the `.glb` mesh can replace the black meshes of a kit piece while the
   kit piece's box colliders stay (their silhouette is tuned for the pulse). For whole level chunks
   (`lvl_*.glb`), the imported colliders are the level; check the dots with a pulse, as
   `test_level_kit` does.

**Without a Blender install (cloud sessions, 2026-12-15):** `python3.13 -m venv /opt/bpyenv && /opt/bpyenv/bin/pip install bpy`
gives the same Blender 5.3.1 as a Python module. Then, from the project root:

```
/opt/bpyenv/bin/python -B tools/blender/build_pump_hall_props.py -- --all --out build/props/props.blend --export-dir build/props
godot --headless --path . -s tools/glb_to_mesh.gd -- build/props assets/models/props
python -B tools/gen_kit.py
```

The first builds every prop (kit parts with bevels plus visual-only details, one `-convcolonly` hull
per part) and exports a checked `.glb` each; the second keeps each drawn mesh as a text
`prop_<piece>.tres` (no Git LFS); the third makes the kit pieces draw those meshes. `build/` is
git-ignored. Re-run all three after changing a piece's parts in `tools/gen_kit.py`.

CC0 lit-moment shortlist (pick: Kenney Factory Kit) and the import test steps: `docs/agents/4-levels.md`.

## Swapping in a downloaded model (CC0 packs)

A kit piece's drawn model can come from a pack instead of the Blender placeholder. The piece's
colliders, which the pulse paints, never change, so a swap changes how a prop looks under light, not
how it reads or plays.

1. Copy the pack's `.glb` into its folder (`assets/models/kenney_factory/`, `assets/models/quaternius_scifi/`),
   check the licence says CC0, and log it in `asset-licences.md`.
2. Add `{"piece": "<kit piece>", "glb": "res://...", "node": "<mesh node, optional>", "yaw_deg": 0}`
   to `tools/model_swaps.json` (turn it so its back faces -Z).
3. `godot --headless --path . -s tools/glb_to_mesh.gd -- --swaps tools/model_swaps.json` scales the model
   (same on every axis) into the piece's collider footprint, on the floor, and saves it as
   `assets/models/props/prop_<piece>.tres` without its materials.
4. `python3 -B tools/gen_kit.py`, then the test suite.
