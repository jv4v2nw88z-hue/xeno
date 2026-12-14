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

## Folder rules

- `assets/models/` glTF files, one subfolder per kit (`assets/models/kenney_industrial/`).
- `assets/textures/` textures not embedded in a glTF.
- `assets/audio/` `.wav` for short effects, `.ogg` for music and loops.
- `assets/fonts/` open-licence fonts only.
- Binary assets go through Git LFS (see `.gitattributes`). Commit the `.import` file next to each asset.
