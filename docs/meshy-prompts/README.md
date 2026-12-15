# Meshy prompts

One file per model that moves: the Meshy prompt, settings, rig, every animation clip it needs, and the
import steps. Style rules: [../art-direction.md](../art-direction.md). Pipeline:
[../meshy-workflow.md](../meshy-workflow.md). Brian generates on his PC with his own Meshy account;
agents never call the Meshy API or spend credits.

| Model | File | Status |
| --- | --- | --- |
| WARDEN-7 | [warden-7.md](warden-7.md) | Model done; clips to add |
| Ines Varga | [ines-varga.md](ines-varga.md) | P1, full prompt |
| Sgt. Okafor | [okafor.md](okafor.md) | P1, full prompt |
| Subject 9 | [subject-9.md](subject-9.md) | P1, full prompt |
| Drifter | [drifter.md](drifter.md) | P1 |
| Stalker | [stalker.md](stalker.md) | P2 |
| Mimic (+ lockers) | [mimic.md](mimic.md) | P2 |
| Listener | [listener.md](listener.md) | P3 |
| THE FOREMAN (Act 1) | [boss-foreman.md](boss-foreman.md) | P1 |
| THE HOST (Act 2) | [boss-host.md](boss-host.md) | P2, look not confirmed |
| THE ARRAY (Act 3) | [boss-array.md](boss-array.md) | P2, look not confirmed |
| THE DEEP (Act 4) | [boss-deep.md](boss-deep.md) | P3, look not confirmed |

**Weapons, the scanner, props and pickups need no animation clips:** recoil, the shotgun pump, the
reload, the scanner spinner and every spin are moved in code. Their prompts are in
[../meshy-remake-plan.md](../meshy-remake-plan.md). Swarm and Sponge stay as they are (Keep).

## How clips work in Xeno

**Characters** (`CharacterRig`, `scripts/models/character_rig.gd`):

- **Played from Meshy clips today:** `idle`, `walk`, `run`, picked by ground speed
  (`data/models.json characters.<id>.skinned.anims`).
- **Always code, never a clip:** aiming and torso twist, both arms reaching to the weapon's grips
  (IK), recoil, fire, reload, equip, the pulse (scanner raise, lidar spin), and today the death
  fall (the body tips over).
- **Wanted, but no code plays them yet** (open tasks in [../tasks.md](../tasks.md)): strafe, walk
  back, hit flinch, dodge roll, death fall, stairs descent. Make them now and an agent wires them
  in; until then they sit unused in the file.
- Clips are **whole-body, lower-body led**: keep the arms in a relaxed "holding something at the
  waist" place, because code moves them to the weapon anyway.

**Enemies and bosses** (`EnemyAnimator`, `scripts/enemies/enemy_animator.gd`; `EnemyCorpse`):

- **Played today:** exactly four clips by these names: `idle` (loops), `move` (loops; speed follows
  ground speed), `attack` (one-shot, restarted at every wind-up; bosses use the same one for every
  attack), `death` (one-shot, played by the corpse copy).
- **Code, not clips:** frozen (a Stalker in a pulse holds its pose; speed 0), disguised (the Mimic
  plays `idle` as the folded locker), the boss crown spin, burrowing (the boss is hidden, not
  animated).
- **Wanted, no code yet:** `flinch` on a hit (open task), per-attack boss clips (`slam`, `charge`,
  `lash`...), THE DEEP's burrow and erupt.
- **Skinned enemies need a code fix first** (`ModelShell` reads rigid parts, so a skinned enemy's red
  shell would freeze in its rest pose; [../meshy-remake-plan.md](../meshy-remake-plan.md) P0.2).
  Non-humanoid enemies are planned as **mesh only, cut into rigid parts in Blender**, with clips
  keyed in Blender (`tools/blender/build_enemy_models.py`), not in Meshy.

## Two kinds of clip prompt

- **Meshy library search:** Meshy's animation library is picked by name, not by free text. Each
  clip lists **search words** for the web app's Animate screen (or
  `python -B tools/meshy/meshy_api.py library --search <words>`, free). Pick the closest match by
  eye. Clip names we know exist: `Idle_02`, `Walking`, `Running` (WARDEN-7's file).
- **Motion prompt:** a one-line description of the motion. Use it for a text-to-motion tool, to
  pick between library clips, or as the brief for Claude to key the clip in Blender (rigid-part
  enemies). Clip lengths given are the current placeholder's, from `build_enemy_models.py`.

## Shared settings for every Meshy character

| Setting | Value |
| --- | --- |
| Mode | Text to 3D, or Image to 3D from a front view (better faces) |
| Pose | **A-pose** |
| Symmetry | On (Auto for asymmetric enemies) |
| Remesh | Triangle topology, the model's target (see its file) |
| Texture | 2K, **PBR off** (albedo only), no baked light |
| Rig | **Humanoid, Mixamo skeleton, no fingers** (the shared 24-bone rig; `meshy_check.gd` refuses any other), height from the file |
| Export | GLB, 30 fps |

Meshy text prompts are capped at about 600 characters; every prompt here is under that.
