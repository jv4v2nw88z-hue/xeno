# Agent: enemy and boss models (agent/enemy-models)

Every enemy and boss has a final-look model with idle, move, attack and death. Scans draw the model's
posed surface instead of the capsule; the camera still never draws the meshes (render layer 2).
Built in Blender 5.3.1 by `tools/blender/build_enemy_models.py`, converted to text scenes by
`tools/godot/import_enemy_models.gd`. Collision, hitboxes and AI are unchanged.
Next: playtest how the shaped shells read; swap in third-party models if wanted.

## How to rebuild the models

```
python -m venv bpyenv && bpyenv/bin/pip install bpy==5.3.1      # or Blender 5.3.1 itself
bpyenv/bin/python tools/blender/build_enemy_models.py -- --out build/enemy_glb [--preview build/enemy_prev]
godot --headless --path . --script res://tools/godot/import_enemy_models.gd -- build/enemy_glb
```

With Blender itself: `blender --background --python tools/blender/build_enemy_models.py -- --out build/enemy_glb`.
`--preview` renders a side and a top view of each model (Cycles, CPU) for a quick look.

| Model | Scene | Parts | Triangles |
| --- | --- | --- | --- |
| Drifter | `enemy_drifter.tscn` | 7 | 500 |
| Stalker | `enemy_stalker.tscn` | 9 | 362 |
| Mimic (idle = folded into a locker) | `enemy_mimic.tscn` | 10 | 272 |
| Listener | `enemy_listener.tscn` | 8 | 432 |
| Swarm | `enemy_swarm.tscn` | 7 | 356 |
| Sponge | `enemy_sponge.tscn` | 8 | 764 |
| THE FOREMAN | `boss_foreman.tscn` | 7 | 676 |
| THE HOST | `boss_host.tscn` | 11 | 608 |
| THE ARRAY | `boss_array.tscn` | 9 | 898 |
| THE DEEP | `boss_deep.tscn` | 16 | 824 |

## Third-party CC0 sources that were blocked

The cloud computer got 403 from all of these, so nothing was downloaded. If the playtest wants more
detail, download on the dev PC, log in `docs/asset-licences.md`, import into `assets/models/enemies/`
with the same node names (`AnimationPlayer` with idle, move, attack, death; meshes on render layer 2):

- Quaternius (CC0): monster and sci-fi creature packs, https://quaternius.com
- Kenney (CC0): https://kenney.nl/assets
- Poly Haven (CC0) textures: https://polyhaven.com
- OpenGameArt (filter CC0): https://opengameart.org

## Log

- 2026-12-15: built all 10 models and animations; `ModelShell`, `EnemyAnimator`, `EnemyCorpse`,
  `data/enemy_models.json`; wired into every enemy scene; `test_enemy_models`.
