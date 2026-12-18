# Mimic: the vending machine spider

The Mimic is now a broken snack vending machine on four spider legs, with a toothed maw behind a
split front window. It sits disguised as an ordinary vending machine until you get close, then
unfolds. Brian made both models in Meshy (Dec 18, 2026); the clips are keyed by
`tools/blender/mimic_vending_anims.py`.

## Files

| File | What |
| --- | --- |
| `tools/blender/mimic_vending_anims.py` | Rigs the Meshy model, keys all 15 clips, exports the GLB; also prepares the disguise prop. Renders preview frames with `--preview DIR` |
| `assets/models/enemies/enemy_mimic_meshy.glb` / `.tscn` | The spider form: 9,500 triangles, 21 bones, 15 clips, scaled 0.85 to stand 1.6 m (the Mimic's collider) |
| `assets/models/props/meshy/prop_vending_machine_meshy.glb` | Brian's intact vending machine, 1,899 triangles |
| `assets/models/enemies/enemy_mimic_disguise.tscn` | The disguise prop sized to the collider (1.6 m tall) |
| `data/enemy_models.json` `models.mimic` | `use_meshy`, the fallback Blender model, `disguise_prop`; `clip_mix` and `corpse.death_variants` entries |
| `scenes/tests/test_mimic_animation.tscn` | Checks every clip plays from the right game state |

Rebuild (needs Blender 5.x or the `bpy` module):

```
python tools/blender/mimic_vending_anims.py -- --src <animated Meshy glb> --out assets/models/enemies/enemy_mimic_meshy.glb --prop-src <vending machine glb> --prop-out assets/models/props/meshy/prop_vending_machine_meshy.glb
```

Then `godot --headless --path . --import` and `python tools/meshy/apply_import_settings.py`.

## Research

I could not watch videos from the cloud computer, so this comes from written tutorials, articles
and notes on real spiders:

- Arachnid walk cycle: legs move in pairs, each set starting part way through the one before, so
  they never all move at once ([Helen Voelker](https://helenvoelker.blogspot.com/2016/12/how-to-create-insectarachnid-walk-cycle.html)).
- Procedural spider in Godot 4.5: diagonal leg pairs take turns, the body height follows the
  average of the feet, a small sine bob ([80.lv](https://80.lv/articles/ik-driven-procedural-spider-locomotion-in-godot-4-5)).
- Four-legged gaits: a set footfall order, body weight sold with up-and-down motion, overlap and
  follow-through for personality ([Game Developer](https://gamedeveloper.com/art/animating-four-legged-beasts)).
- Spyder (Sumo Digital): keyed clips over procedural ones to push character, a spring for wobble
  on starts and stops, random idle fidgets so standing still never repeats ([Unreal Engine blog](https://www.unrealengine.com/en-US/tech-blog/sumo-digital-shares-how-it-created-spyder-s-sophisticated-animation-systems)).
- Tarantula threat posture: front legs raised high, weight back on the rear legs, fangs shown
  ([Furry Critter](https://www.furrycritter.com/pages/articles/invertebrates/tarantula_threat_posture.htm)).
- Spider walk in Blender (video tutorial by Justin Lupica, only its summary read)
  ([BlenderNation](https://www.blendernation.com/2015/08/04/how-to-make-a-spider-walk-cycle-in-blender/)).

What we took: diagonal pairs (front right with back left), feet planted with IK so they never
slide, body bob twice per cycle with a little roll, the top of the machine lagging behind the
body, a rearing threat display before the strike, and fidgets in the idle. From a top-down camera
the leg spread, the rear and the lunge read best, so those are pushed hardest.

## The clips

| Clip | Length | Loop | Plays when |
| --- | --- | --- | --- |
| `disguise` | 2.0 s | yes | Disguised: legs folded under, body down, still (the prop shows instead once folded) |
| `reveal` | 1.2 s | no | It wakes: shudder, legs snap out, rears up, maw gapes |
| `fold` | 1.0 s | no | It goes back into disguise: staggered fold, maw snaps shut |
| `idle` | 3.0 s | yes | Awake, standing: breathing, weight shift, a leg taps, maw parts, top twitches |
| `move` | 0.625 s | yes | Walking: diagonal pairs, stride matched to its speed (1.4 m/s) |
| `search` | 2.4 s | yes | Searching or investigating: sways, front legs feel the floor |
| `turn_left`, `turn_right` | 0.8 s | yes | Turning on the spot faster than 60 degrees a second |
| `attack` | 0.75 s | no | Strike (half of attacks): rears for 0.5 s (its wind-up), lunges, maw slams |
| `attack_slam` | 0.75 s | no | Strike (other half): front legs up, then driven down |
| `recover` | 0.9 s | no | After a strike: pulls back and shakes |
| `flinch` | 0.35 s | no | Hit (70%): jolts back |
| `flinch_heavy` | 0.6 s | no | Hit (30%): a front leg buckles |
| `death` | 1.6 s | no | Dies (65%): legs curl, drops, maw sags, twitches |
| `death_flip` | 1.8 s | no | Dies (35%): topples onto its side, legs curl and twitch |

## How it plays in game

- While disguised, `EnemyAnimator` hides the spider and shows the vending machine prop. When it
  wakes it hides the prop and plays `reveal`; when it hides again it plays `fold`, then shows the
  prop.
- The prop is a sibling of the model, not under it, so the lidar shell (`ModelShell`) only
  samples the spider form. Both are on render layer 2, like every model.
- Attack and flinch variants come from `clip_mix.enemy_mimic_meshy`; the side-flip death from
  `corpse.death_variants.enemy_mimic_meshy`.
- `models.mimic.use_meshy` false brings back the old Blender locker Mimic.
