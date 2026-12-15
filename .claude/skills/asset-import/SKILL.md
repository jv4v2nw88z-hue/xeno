---
name: asset-import
description: Bring a third-party or Blender-made asset (model, texture, sound, font) into Xeno - check and log its licence, place it, set import settings, add collision for level geometry. Use when adding any file under assets/.
---

# Asset import

Meshy AI models and clips: use the `meshy-import` skill instead (`docs/meshy-workflow.md`).

1. **Check the licence first.** Allowed: MIT, CC0, CC-BY (see `CLAUDE.md`). Find the licence on the
   source page or in the pack's licence file.
   - Anything else (including "free for commercial use" without a named licence, and Mixamo): stop and
     ask. It is an open question in `docs/open-questions.md`.
2. **Log it** in `docs/asset-licences.md`: asset, path in repo, source, licence, link, credit text
   (required for CC-BY), date added.
3. **Place it** per `docs/11-asset-pipeline.md`:
   - models → `assets/models/<kit>/`, `snake_case`, prefixed (`prop_`, `char_`, `lvl_`), glTF `.glb`
   - textures → `assets/textures/`, sounds → `assets/audio/`, fonts → `assets/fonts/`
   - Binary files go through Git LFS (`.gitattributes` already routes them); check `git lfs status`.
4. **Set import settings** in the `.import` file Godot creates (open the editor once, or run
   `godot --headless --path . --import`):
   - models: scale 1.0 (1 unit = 1 m); root type `Node3D`; generate LODs off for tiny props
   - pixel-art or UI textures: filter off; 3D textures: mipmaps on, VRAM compressed
   - short sound effects `.wav` (loop off); music `.ogg` (loop on)
5. **Collision for level geometry.** Either name meshes with Godot import suffixes before export
   (`-col`, `-colonly`, `-convcolonly`; see `docs/11-asset-pipeline.md`), or add a `StaticBody3D` +
   `CollisionShape3D` in the scene. Collision goes on physics layer 1 (`world`). Level surfaces use
   `assets/materials/sensor_black.tres` unless they are in a lit area.
6. **Check it** in a test scene (headless run must stay clean), then commit the asset, its `.import`
   file and the licence row together: `chore(assets): add <asset> (<licence>)`.
