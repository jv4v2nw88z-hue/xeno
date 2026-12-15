# Meshy remake plan

Which visual assets the player actually sees, and which are worth remaking in Meshy AI for a better
result. Audit of `main` at `aeee882`, 2026-12-15 (agent/meshy-audit). Nothing here changes the game;
it is a plan for Brian to pick from. Licence: Meshy output from Brian's paid plan is owned by the team
(see [asset-licences.md](asset-licences.md), WARDEN-7 row); log every new file there anyway.

## How the player sees things (why most of this matters less than it looks)

- **In a run, the world is lidar points.** Walls, props and pickups show as dots painted on their
  *colliders*, not their meshes. A nicer prop mesh changes nothing in the dark.
- **Enemies in the dark are a red point shell over the model's surface** (`ModelShell`, sampled from
  the model's parts in their current pose). So an enemy's *silhouette* shows even in the dark; its
  texture does not.
- **Models are only drawn inside real light:** the player's 2 m close light, gunfire (6 m for a
  frame), flares, the Floodlight power-up and safe rooms. There they are lit copies in the cel shader
  (`shaders/lit_reveal_toon.gdshader`).
- **Screen size, in-run:** the adaptive camera sits about 12 m away at 60 degrees, so a 1.8 m
  character is roughly 80 to 110 px tall at 720p (about an eighth of the screen). Enemies are the same
  scale; bosses (2.6 to 3.4 m) about twice that.
- **Screen size, hub:** the character in the glass capsule fills about 60% of the screen height and
  turns slowly. This is the one place a model is seen big, close and lit, every time the game starts.
- **Textures, in the lit layer:** characters and weapons keep their own materials (toon-shaded). Enemy
  lit copies use only 35% of their model's paint (`fx.json toon.enemy_model_color_mix`, surface 0's
  albedo texture). Props lose their materials entirely: `tools/glb_to_mesh.gd` saves the mesh only,
  and the lit shader paints its own rust and plate. So for props, Meshy only buys shape.

## Budgets (from the docs and build scripts)

| Kind | Triangles | Textures | Source |
| --- | --- | --- | --- |
| Playable character | under 10,000 | 2048 px (hub close-up) | `11-asset-pipeline.md` (tris); texture size is this plan's proposal |
| Enemy | under 6,000 | 1024 px | `tools/blender/build_enemy_models.py MAX_TRIS` (tris); texture is a proposal |
| Boss | under 10,000 | 2048 px | `build_enemy_models.py MAX_TRIS` |
| Prop, pickup | under 2,000 | 1024 px or less, power of two | `11-asset-pipeline.md` |
| Weapon, scanner | under 3,000 (proposal; no rule yet) | 1024 px | Proposal: seen small except in the hub |

Meshy settings that fit: Remesh to the triangle target (Meshy allows 100 to 300,000 faces, triangle
or quad), GLB out, one material. Ask for **flat colours with no baked light or shadow**: the cel
bands do the shading, and baked AO fights them (`11-asset-pipeline.md`, "Materials for the cel-shaded
look").

Meshy rig types (meshy.ai rigging guide): **Humanoid** (two arms, two legs; its library has walk and
run), **Quadruped Dog** (walk), and **Smart Rig (beta)** for anything else (GLB only, no animation
library). Best results from an A-pose or T-pose with gaps between limbs and body. Finger bones: the
brief says Meshy rigs fingers when the model's fingers are clearly apart; the rigging guide doesn't
mention it, so check in the app on the first try.

## Before any more Meshy models: four things to fix first (P0, code, not Meshy)

1. **The skinned-character path is not on `main`.** WARDEN-7's Meshy body is on `main` but unused;
   the code that plays it (`use_skinned`, `use_meshy`, the rifle swap) and the grip fix live on Brian's
   PC branches (`agent/meshy-warden`, `agent/warden-grip`). Every other Meshy character depends on
   them. The Meshy assault rifle is not on `main` either.
2. **Enemy point shells can't follow a skinned mesh.** `ModelShell` reads rigid parts and does no
   skinning, so a skinned Meshy enemy would show its rest pose as red dots while it walks. Two ways:
   - (a) In `ModelShell`, sample `MeshInstance3D.bake_mesh_from_current_skeleton_pose()` once per scan
     (the method exists in Godot 4.8, checked). Keeps Meshy's rig and clips.
   - (b) Use Meshy for the mesh only, cut it into rigid parts in Blender and keep our procedural
     idle/move/attack/death. Keeps `EnemyAnimator` and the shell as they are.
   Recommended: (b) for non-humanoids (no Meshy library for them anyway), (a) for humanoid enemies.
3. **Prop swaps drop textures** (`glb_to_mesh.gd`). Decide whether lit props keep the model's own
   albedo (a change to the lit look) or stay shape-only. Added to [open-questions.md](open-questions.md).
4. **Trim the WARDEN-7 Meshy files.** The body is 10,000 tris (at the cap, fine) but has two 4096 px
   textures and one 2048 (44 MB glb); 2048 is plenty for the hub. The Meshy rifle is about 22,000 tris;
   remesh it to about 3,000.

## Every asset the player sees

Prominence: **High** = seen big or all the time; **Med** = seen often but small, or big but rarely;
**Low** = small and rare. Verdict: **Meshy** = remake in Meshy; **Keep** = fine as is for its screen
size; **Not Meshy** = shader, VFX, UI, points or modular geometry.

### Player characters

| Asset | Used where | Now | Prominence | Verdict | Why |
| --- | --- | --- | --- | --- | --- |
| WARDEN-7 | Starter; hub capsule, every run | Meshy body on `main` (unwired); rigid-part placeholder in use (1,344 tris) | High | Meshy (done) | Finish wiring (P0.1) and trim textures (P0.4); add the missing clips below |
| Ines Varga | Unlocked after Act 1 boss; hub, runs | Rigid-part placeholder, 1,300 tris | High | **Meshy** | Seen big in the hub and always lit in runs; boxes read as placeholder next to Meshy WARDEN |
| Sgt. Okafor | Unlocked by his dog tags; hub, runs | Rigid-part placeholder, 1,400 tris | High | **Meshy** | Same as Ines |
| Okafor's body (dog-tags spot) | One floor, lying on the floor, lit by close light | Same rig, posed | Med | Meshy (reuse) | Pose the Meshy Okafor; no separate model |
| Subject 9 | Story unlock; hub, runs | Rigid-part placeholder, 1,160 tris | High | **Meshy** | Same as Ines; a thin barefoot figure suits Meshy's organic detail |

### Weapons and the scanner

| Asset | Used where | Now | Prominence | Verdict | Why |
| --- | --- | --- | --- | --- | --- |
| Assault rifle (WARDEN-7) | Hub hands, runs | Meshy rifle on Brian's PC branch; placeholder 452 tris on `main` | Med | Meshy (done) | Remesh to about 3,000 tris; add `Muzzle`, `GripR`, `GripL` markers |
| Nail gun (Ines) | Hub hands, runs | Placeholder, 336 tris | Med | **Meshy** | Cheap, no rig, clearly visible in the hub |
| Pump shotgun (Okafor) | Hub hands, runs | Placeholder, 448 tris | Med | **Meshy** | As above; the pump stays a separate `Pump` part for the animation |
| Bolt pistol (Subject 9) | Hub hands, runs | Placeholder, 376 tris | Med | **Meshy** | As above; improvised junk detail is where Meshy shines |
| Handheld lidar scanner (Ines) | Ines's left hand | Placeholder, 160 tris | Med | **Meshy** | Small but it's Ines's signature prop; `Spinner` must stay a separate part |

### Enemies

| Asset | Used where | Now | Prominence | Verdict | Why |
| --- | --- | --- | --- | --- | --- |
| Drifter (crew worker) | Every act, most common | Rigid parts, 500 tris, 4 clips | High | **Meshy** | The enemy the close light shows most; its silhouette also shapes the red shell |
| Stalker (tall hunter) | Acts 1 to 4 | Rigid parts, 362 tris | Med | **Meshy** | Tall, gaunt shape reads well as a shell; humanoid-ish rig possible |
| Mimic (locker with legs) | Disguised as lockers | Rigid parts, 272 tris | Med | **Meshy** | Must match the lockers prop exactly while disguised; remake both together |
| Listener (blind crawler) | Several acts | Rigid parts, 432 tris | Med | **Meshy** (P3) | Four-limbed; Quadruped rig or rigid split |
| Swarm (dog-sized tick) | In groups, summoned | Rigid parts, 356 tris | Low | Keep | 0.6 m tall and fast; detail is lost at this size |
| Sponge (porous mound) | Drinks scans | Rigid parts, 764 tris | Low | Keep | A blob; the shader and points do the work |

### Bosses

Boss looks are still an open question ([open-questions.md](open-questions.md), "Bosses for Acts 2
to 4"). The prompts below follow the current placeholder descriptions; confirm the look before
spending Meshy credits on Acts 2 to 4.

| Asset | Used where | Now | Prominence | Verdict | Why |
| --- | --- | --- | --- | --- | --- |
| THE FOREMAN | Act 1 boss (pump halls) | Rigid parts, 676 tris | High | **Meshy** | First big set piece; 3 m, every player sees it |
| THE HOST | Act 2 boss (crew quarters) | Rigid parts, 608 tris | Med | **Meshy** | Tall humanoid with extra arms; after its look is confirmed |
| THE ARRAY | Act 3 boss (survey labs) | Rigid parts, 898 tris | Med | **Meshy** | Machine shape; good Meshy hard-surface job, rigid split |
| THE DEEP | Act 4 boss (cavern) | Rigid parts, 824 tris | Med | **Meshy** (P3) | Tentacles need many bones; Smart Rig or rigid split, last |

### Props and level pieces

| Asset | Used where | Now | Prominence | Verdict | Why |
| --- | --- | --- | --- | --- | --- |
| Crate (`kit_crate`) | 24 rooms and floors | Box primitive | Med | **Meshy** | Most-used prop; cheap, no rig |
| Barrel (`kit_barrel`) | 13 | Cylinder primitive | Med | **Meshy** | Same |
| Crew body (`prop_crew_body`) | 8; story beats (pillar 3) | Blender, 276 tris | Med | **Meshy** | Bodies tell the story; worth a proper slumped worker |
| Lockers (`prop_lockers`) | 6; the Mimic's disguise | Blender, 408 tris | Med | **Meshy** | Remake with the Mimic (same door, same size) |
| Pump (`prop_pump`) | 4, pump halls | Blender, 508 tris | Low | Meshy (P3) | Hard-surface, but only seen when lit |
| Generator (`prop_generator`) | 2, objective machine | Blender, 788 tris | Low | Meshy (P3) | Objective spot, often lit by gunfire nearby |
| Water tank, server racks, lab bench, bunk, table, lidar rig | 1 to 3 each | Blender, 250 to 1,100 tris | Low | Meshy (P3) | Shape-only gain until P0.3 is decided |
| Specimen tank (`prop_specimen_tank`) | Not placed in any room yet | Blender, 500 tris | None | Keep | Not on screen |
| Boulder, stalagmite | Cavern, 3 each | Blender, 40 and 92 tris | Low | Keep | Rocks read fine as points; low gain |
| Terminal (`kit_terminal`) | 3; log objectives | Primitives | Low | Meshy (P3) | Small; could use a CRT look |
| Walls, corners, doorways, floor tiles, pillars, railing, pipe runs, rock walls, stairs, ramp | Every room | Primitives + lit shader | High (as points) | Not Meshy | Modular pieces must snap and tile; their colliders are tuned for the pulse. Blender or a kit |
| Locked exit door, keycard, exit zone, interact points | Every floor | Boxes, areas | Low | Keep | Read as amber points; keycard could join the pickup batch |
| Kenney Factory Kit (9 pieces) | **Not used by any scene** | CC0 `.glb` | None | Keep | Was an art test only |

### Pickups and thrown gear

| Asset | Used where | Now | Prominence | Verdict | Why |
| --- | --- | --- | --- | --- | --- |
| Medkit, battery, ammo box | Every floor, kill drops | Black box, amber points | Med (as points) | Meshy (P3) | Mostly amber dots; lit only in safe rooms or close light. Batch of small props |
| Overcharge, Floodlight, Decoy, EMP | Power-up pickups | Black box | Low | Meshy (P3) | Same batch |
| Okafor's dog tags | One spot per run | Black box | Low | Meshy (P3) | Same batch; pairs with the Okafor body |
| Thrown decoy, survey beacon, flare | Thrown by the player | Primitives and lights | Low | Keep | Tiny and mostly light or points |

### Hub, menus, UI and effects

| Asset | Used where | Now | Prominence | Verdict | Why |
| --- | --- | --- | --- | --- | --- |
| Hub capsule (plinth, lid, glass) | Hub, always | Primitives + `ui_capsule_glass` shader | High | Keep (plinth Meshy P3) | The glass and code rain are shader work; only the steel base and lid could be a Meshy prop |
| Title and hub derelict room | Behind every menu | 2D shader (`ui_derelict_room`) | High | Not Meshy | A painted 2D backdrop; a 3D set would be a design change |
| Rusted frames, slime drips, hazard plates, code rain, logo, font | All menus | Shaders, SVG, own font | High | Not Meshy | UI art |
| HUD, minimap, upgrade cards, sensor HUD tags | In-run | UI | High | Not Meshy | UI |
| Point cloud, wave fronts, red tags, grid, range rings | In-run, always | Shaders, MultiMesh | High | Not Meshy | The lidar look itself |
| Muzzle flash, tracers, hit sparks, flare light, close light, post FX | In-run | VFX, lights | High | Not Meshy | Effects |

## Meshy candidates: prompts, rigs, clips, budgets

The full, copy-paste versions (with every clip) are in [meshy-prompts/](meshy-prompts/README.md); the style rules are in [art-direction.md](art-direction.md).

Base style to append to every prompt: *"grungy industrial horror, derelict deep-sea pump station,
rusted steel, worn hazard paint, chunky readable shapes, flat colours, no baked lighting or
shadows, game asset"*. Characters and humanoid enemies: add *"A-pose, arms apart from the body"*.

Clips: player characters need what `CharacterRig` plays. Aim, IK to the grips and recoil stay in
code (as on WARDEN-7). Enemies need `idle`, `move`, `attack`, `death` (the `EnemyAnimator`
contract), plus the hit flinch still open in [tasks.md](tasks.md).

| Pri | Asset | Prompt idea (plus the base style) | Rig, fingers | Clips | Tris / texture |
| --- | --- | --- | --- | --- | --- |
| P0 | WARDEN-7 (finish) | Done | Humanoid, no fingers (robot) | Have: Idle_02, Walking, Running. Add: death, dodge, hit react, fire/reload poses from code | 10,000 / 2048 (trim from 4096) |
| P0 | Assault rifle (finish) | Done | None | None (code kick) | Remesh to 3,000 / 1024 |
| P1 | Ines Varga | "female survey engineer, scuffed white hard hat with lamp, hi-vis orange vest over olive work overalls, survey backpack with a short antenna mast, work gloves, tired face" | Humanoid, **fingers** (left hand holds the scanner, seen in the hub) | Idle, walk, run, dodge, hit react, death | 9,000 / 2048 |
| P1 | Sgt. Okafor | "station security sergeant, navy uniform, dented armour vest, peaked cap, motion tracker strapped to the left wrist, heavy boots" | Humanoid, **fingers** (pump grip) | Idle, walk, run, dodge, hit react, death; one lying pose for his body | 9,000 / 2048 |
| P1 | Subject 9 | "thin test subject, shaved head, stained hospital test gown, broken restraint cuffs on wrists, bare feet, small metal implant in the throat" | Humanoid, **fingers** | Idle, walk, run, dodge, hit react, death, scream | 8,000 / 2048 |
| P1 | Drifter | "shambling infected crew worker, hunched, limping, torn orange work suit, arms too long and hanging, face lost under pale growth" | Humanoid, no fingers | idle, move (shamble), attack (lunge swipe), death, flinch | 5,000 / 1024 |
| P1 | THE FOREMAN | "hulking pump-hall foreman fused with his machine, hydraulic hammer for a right arm, clawed left hand, gas tanks and hoses on his back, 3 metres tall" | Humanoid (bipedal), no fingers; hammer and claw as rigid parts | idle, move, attack (hammer slam), death, flinch | 9,000 / 2048 |
| P2 | Nail gun | "chunky orange framing nailer, slanted nail strip, short nose, taped grip" | None | None (code) | 2,000 / 1024 |
| P2 | Pump shotgun | "worn security pump shotgun, long barrel over magazine tube, ribbed pump, scratched wooden stock" | None; `Pump` separate | None (code) | 2,500 / 1024 |
| P2 | Bolt pistol | "improvised bolt pistol, pipe barrel on a bent metal frame, copper coils, electrical tape, one glowing green cell" | None | None (code) | 2,000 / 1024 |
| P2 | Handheld lidar scanner | "rugged handheld lidar scanner, pistol grip, battery body, spinning sensor head, small green screen" | None; `Spinner` separate | None (code spin) | 1,500 / 1024 |
| P2 | Stalker | "very tall gaunt hunter on backward-bending legs, long blade-shaped skull, wet grey skin" | Humanoid if it rigs, else rigid split | idle, move (stalk), attack (lunge), death, flinch | 5,000 / 1024 |
| P2 | Mimic + lockers | "dented steel staff locker"; then "the same locker split open, spider legs, a toothed maw behind the door" | Smart Rig or rigid split; shares the lockers mesh | idle (disguised), move, attack, death | 4,000 / 1024 (lockers 1,500) |
| P2 | THE HOST | "tall figure in a long crew coat wearing a pale human face as a mask, extra thin arms folded on its back" | Humanoid + rigid extra arms | idle, move, attack (lash), death, flinch | 9,000 / 2048 |
| P2 | THE ARRAY | "survey lidar rig grown into a walking thing, three legs, a mast, spinning crown of emitter dishes around one red lens" | Rigid split (crown spins in code) | idle, move, attack, death | 9,000 / 2048 |
| P2 | Crate, barrel | "battered steel cargo crate with stencils" / "rusted oil drum, dented, hazard stripe" | None | None | 800 each / 512 |
| P2 | Crew body | "dead station worker slumped against a wall, orange work suit, face hidden" | None (static) | None | 1,500 / 1024 |
| P3 | Listener | "blind crawler on four limbs, head a huge split fan of ear membranes" | Quadruped or rigid split | idle, move, attack, death | 5,000 / 1024 |
| P3 | THE DEEP | "trunk of wet flesh rising from the cavern floor, roots spreading out, ring of tentacles around a round maw" | Smart Rig or rigid split | idle, move, attack, death, burrow (open task) | 10,000 / 2048 |
| P3 | Pump, generator, water tank, server racks, lab bench, bunk, table, lidar rig, terminal | One prompt each, hard-surface industrial | None | None | Under 2,000 / 1024 |
| P3 | Pickups (medkit, battery, ammo box, Overcharge, Floodlight, Decoy, EMP, dog tags, keycard) | One small prop each, 0.3 to 0.5 m, chunky | None | None | 500 each / 512 |
| P3 | Capsule plinth and lid | "industrial steel plinth with hazard-striped band, bolted" | None | None | 2,000 / 1024 |

## Counts

- **Assets the player sees, listed above:** about 90 items in 9 groups (some rows group several).
- **Meshy candidates:** 40 (2 already made, 38 new), of the 38 new: 5 are P1, 12 are P2 and 21 are P3 (mostly small-prop and pickup batches).
- **Top 5 to remake first** (after the P0 fixes): Ines Varga, Sgt. Okafor, Subject 9, Drifter,
  THE FOREMAN.

## How to bring one in

Same as WARDEN-7: export GLB from Meshy, remesh to the budget, put it in `assets/models/<kind>/` as
`<kind>_<name>_meshy.glb` (Git LFS), log it in [asset-licences.md](asset-licences.md), and keep the
placeholder until the swap passes the test suite. Props go through `tools/model_swaps.json`
([11-asset-pipeline.md](11-asset-pipeline.md), "Swapping in a downloaded model").
