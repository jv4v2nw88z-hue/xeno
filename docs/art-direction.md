# Art direction

The style guide for every model made in Meshy AI or Blender. It collects what the repo already
decided ([08-art-audio.md](08-art-audio.md), [meshy-remake-plan.md](meshy-remake-plan.md),
[11-asset-pipeline.md](11-asset-pipeline.md), [meshy-workflow.md](meshy-workflow.md),
`data/fx.json`, `data/view.json`, `data/ui.json`) into one page. Where something is undecided it is
in [open-questions.md](open-questions.md), "Art direction"; this page marks those as **proposed**.
Ready-to-paste prompts per model: [meshy-prompts/](meshy-prompts/README.md).

## The five rules

1. **Shape first, paint second.** In a run the player sees a model as a red point shell or a small
   ink-lined figure 80 to 110 px tall. The silhouette from above is the design; texture is a bonus.
2. **Flat colour, no baked light.** The cel shader makes the light (three bands, ink outline, green
   rim). Albedo only: no baked shadow, AO, highlights or shiny metal.
3. **Green, red and amber belong to the sensor.** Models stay out of bright green (sensor, rim, UI),
   bright red (enemy points) and bright amber (pickups). Muted versions are fine.
4. **Chunky and worn.** Big readable forms, thick parts, bold wear shapes. Nothing thinner than 5 cm
   that matters.
5. **One look, two layers.** Dark = lidar points (never changes). Light = an inked horror comic
   (cel bands, black ink, grime). Every model must work in both.

## Mood and references

- **Setting:** Kestrel Station, a flooded deep pumping and research site that went dark during a
  lidar survey of a cavern ([07-story-world.md](07-story-world.md)). Grungy industrial horror.
- **Lit look:** an inked horror comic. Heavy black lines, two or three flat tones, a hard
  green-white rim from the tube light behind (Brian's hub key art,
  [references/hub-reference.jpg](references/hub-reference.jpg)).
- **Dark look:** green-on-black sensor view, red enemy tags, amber pickups (screenshot 1 in
  [01-references.md](01-references.md)).
- **Feel:** cold, wet, rusted, abandoned in a hurry. Crew gear tells the story (pillar 3), so
  bodies, lockers and kit look used by real people.
- **Camera:** steep top-down, about 12 m away at 60 degrees (`view.json camera_adaptive_*`). Players
  see heads, shoulders, backs and held gear far more than faces. The face is seen only in the hub.

## Colour palette

Values the game already uses. Use them as albedo targets in Meshy (describe them in words) or Blender
(type the hex).

### Reserved for the sensor and UI (keep off models, or very muted)

| Use | Hex | Where |
| --- | --- | --- |
| Wall points, near / far | `#d8ffe6` / `#2f9c55` | `view.json` |
| Enemy points and tags | `#ff2a1a` | `view.json enemy_color` |
| Pickups (amber) | `#ffb020` | `view.json pickup_color` |
| Doors | `#d08a10` | `view.json door_color` |
| Beacons | `#40e0ff` | `view.json beacon_color` |
| Rim light on lit models | `#9effc4` | `fx.json toon.rim_color` |
| Ink outline | `#050807` | `fx.json toon.ink_color` |
| UI text, slime, code rain | `#9dffb4`, `#72ff3c`, `#3dff6e` | `ui.json` |

### Station (walls, props, machines)

| Swatch | Hex | Source |
| --- | --- | --- |
| Wall steel (lit) | `#3b3f3a` | `fx.json lit.wall_color` |
| Floor plate (lit) | `#2b2d29` | `fx.json lit.floor_color` |
| Rust | `#5a3a22`, UI rust `#8c4a1f`, dark rust `#3a1c0c` | `fx.json`, `ui.json` |
| Steel / dark steel | `#6b7178` / `#2b2f33` | character materials |
| UI steel / dark | `#55574d` / `#1c1e1a` | `ui.json` |
| Gunmetal | `#3a3d40` | character materials |
| Black polymer (grips, cases) | `#1e2023` | character materials |
| Hazard yellow / stripe black | `#f0b20a` / `#15130a` | `ui.json hazard` |

### Crew and characters

| Swatch | Hex | Source |
| --- | --- | --- |
| Hazard orange (WARDEN-7, crew suits) | `#e0611a` | character materials |
| Hazard yellow (WARDEN-7 trim) | `#d9a21b` | character materials |
| Hi-vis orange (Ines's vest) | `#f0701e` | `char_ines_varga.tscn` |
| Reflective strip (off-white) | `#d8d8c8` | character materials |
| Olive overalls | `#3f4630` | Ines |
| Security navy / dark navy | `#1f2a3d` / `#141b27` | Okafor |
| Leather brown | `#3a2a1e` | Ines |
| Test gown / gown shadow | `#9aa6a6` / `#6d7878` | Subject 9 |
| Skin tones in use | `#c49a7c`, `#8a5a3c`, `#cfc4bc` (pale) | the three humans |

### Flesh and the infection

| Swatch | Hex | Source |
| --- | --- | --- |
| Lit enemy base | `#2a0d0b` | `fx.json lit.enemy_color` |
| Dried blood | `#3a0f0c` | Subject 9 |
| Death ghost points | `#8a2a20` | `view.json ghost_color` |
| Pale growth (proposed) | about `#b8ad9a` | new: dull bone-white, never bright |

Enemies keep only 35% of their own paint in the lit copy (`fx.json toon.enemy_model_color_mix`); the
rest is the lit enemy colour. So an enemy's paint is a tint: give it **dark, wet, low-saturation**
colours and let the shape do the work.

### Light colours (for reference, not for albedo)

Sodium flares `#ff4a2a`, the player's close light `#ffd7a8`, muzzle flash `#ffcf80`, safe room
`#ffd9a0`, Floodlight `#dff6ff` (`fx.json lit`). Models should look right under warm light: avoid
colours that turn muddy in orange light (dark purple, dark blue-green).

## Materials and wear

- **Albedo only.** Meshy: PBR off, or ignore the metal and roughness maps. Code sets metallic 0.35
  and roughness 0.6 on characters (`models.json ... skinned`), because full metal reads black (the
  world has no reflections).
- **One material per model** where possible (outfits tint the primary material, `outfit_tint_mix`).
- **Wear as bold shapes, not noise:** chipped paint on edges, rust running down from bolts and
  seams, grime rising from the feet, oil and water stains. The shader adds its own hatching and
  grunge (`toon.hatch_amount`, `toon.grunge_amount`), so fine noise in the texture doubles up and
  turns to mud.
- **Wet flesh** gets one hard highlight from the shader (`toon.spec_*`); paint it matte and dark.
- **Glows** (visors, screens, cells) stay small. They are unshaded materials, skipped by the toon
  pass. Keep them out of sensor green and enemy red unless the design says so (Subject 9's cell,
  THE ARRAY's lens).
- **Outlines** are inverted hulls: export with smooth (averaged) normals on hard-edged props
  ([11-asset-pipeline.md](11-asset-pipeline.md)).

## Silhouette and readability (top-down, 80 to 110 px)

At play size a 1.8 m figure is about 95 px tall: **1 px is about 2 cm**. The red point shell uses
0.08 m points, so it is coarser still.

- **Read from above.** Put each character's signature on the head, shoulders and back: a hat, a
  backpack, a big shoulder shape, the held weapon. A face detail never reads in a run.
- **Minimum size:** anything that must read is at least 15 cm across (7 px or more). Under 5 cm
  (2 px) is lost: straps, cables, fingers, buckles, thin antennas.
- **Clear negative space** between arms and body, and between legs (A-pose), so the shell and the
  ink outline show limbs and not a block.
- **One big colour block per character** that tells them apart at a glance from above; a second,
  smaller accent. See the table below.
- **Unique top shapes per enemy:** each enemy type has a different outline from above (hunched
  hump, tall blade, box, low wide fan, tiny tick, blob). If two enemies share an outline, change one.
- **Bosses** are 2.6 to 3.4 m (about twice a character on screen). They can carry more detail, but
  their main forms (hammer arm, extra arms, dish crown, tentacle ring) must still read as dots.

### Who reads how from above

| Character | Big block (from above) | Accent | Top-down signature |
| --- | --- | --- | --- |
| WARDEN-7 | Hazard orange `#e0611a` | Steel, hazard yellow | Broad robot shoulders, boxy head |
| Ines Varga | Olive `#3f4630` + white hard hat | Hi-vis orange vest panels | White hard hat with lamp, backpack with antenna mast |
| Sgt. Okafor | Security navy `#1f2a3d` | Off-white reflective strips | Peaked cap, wide armoured vest, long shotgun |
| Subject 9 | Gown grey `#9aa6a6` | Pale skin, dried blood | Shaved pale head, thin bare arms, nothing carried on the back |

Ines's hi-vis orange is close to WARDEN-7's. **Proposed:** keep the vest to panels and straps so
the white hat and olive read first (open question).

## Shape language

- **Crew (players, bodies, gear):** human, practical, square. Boxy work gear, rounded helmets,
  straight seams. Symmetric. Hazard colours.
- **Machines and the station:** heavy, bolted, chunky. Big bevels, few small parts. Rust and
  hazard stripes.
- **The infection (enemies, bosses):** a person or a machine pulled out of shape. Asymmetric, too
  long, too many, hunched or stretched. Pale growth breaking through crew clothes and steel. Remnants
  of crew gear (a torn orange suit, a hard hat) stay **dirty and desaturated**, so they never read
  as a player.
- **Enemy outlines** in the dark carry the threat: Drifter hunched with hanging arms, Stalker very
  tall and thin, Mimic a perfect locker, Listener low and wide with a fan head, Swarm tiny, Sponge
  round.

## Looks by faction and act

Act biomes are from [07-story-world.md](07-story-world.md). Each act's look comes from its own
biome; the infection does **not** build up or spread act by act (Brian, Dec 15).

| Act / group | Surfaces | Colours | Enemies there look like |
| --- | --- | --- | --- |
| 1 Pump halls | Diamond plate, pipes, water tanks, valves | Rust, steel, hazard yellow, wet black | Workers in orange suits, machine parts (THE FOREMAN) |
| 2 Crew quarters | Bunks, lockers, tables, fabric, personal things | Faded navy and beige, worn wood, rust | Lockers that move (Mimic), a figure in a crew coat with a face mask (THE HOST) |
| 3 Survey labs | Lab panels, server racks, tanks, lidar rigs | Dirty white and grey, black polymer, small lab-blue lights | Lab gear grown into creatures (THE ARRAY), Sponges |
| 4 The cavern | Wet rock, roots, flesh, no straight lines | Dark wet reds and browns, pale growth | Flesh rising from the floor (THE DEEP) |
| Station security (Okafor) | Armour, uniform | Navy, black, off-white strips | — |
| The lab (Subject 9) | Restraints, implants, gowns | Grey gown, pale skin, steel | — |

## What to avoid

- Baked lighting, ambient occlusion, painted highlights, gradients from top to bottom.
- Shiny or chrome metal (reads black), glossy plastic, glass you must see through.
- Thin details that must read: straps, cables, chains, antennas under 5 cm, fingers spread wide,
  hair strands, long loose cloth (capes, coats that flap; the rig has no cloth bones).
- Text, logos, small decals and stencils that become noise (big stencil numbers are fine).
- Large glowing areas, and any bright green, enemy red or pickup amber on a model by accident.
- Parts floating or not joined to the body (Meshy sometimes makes them; they break rigging).
- Characters in an action pose: always A-pose for rigging.
- Over-budget files: remesh in Meshy rather than decimating hard later.

## Hub and title lab (Dec 15, reference `docs/references/hub-reference.jpg`)

The hub and the title stand in one 3D room, the derelict lab (`LabRoom`, `data/lab.json`): metal
walls with a rust panel grid, beams, ribs, CRTs with green code rain, server racks, desks, pipes,
sagging cable bundles, crates and barrels, and the hexagonal glass pod. The hub puts the chosen
character in the pod; the title puts WARDEN-7 in front of it.

- **Inked comic look.** On Forward+ a full-screen ink pass (`InkPost`, `shaders/ink_post.gdshader`,
  `data/lab.json ink`) draws black lines where depth or normals jump, darkens with grime noise and a
  vignette; it only darkens, so the pod glass stays see-through. Other renderers fall back to the
  per-model ink outline. Painted bands come from the toon shading; grade (saturation, contrast) and
  fog from `data/lab.json environment`.
- **Palette:** the room paints in `data/lab.json paint` are the Station colours above, pushed toward
  green-grey; rust panels every third panel; hazard yellow only on the pod bands.
- **Pod:** six-sided bolted plinth and lid with hazard bands, six corner posts, clear glass with
  fresnel edges and faint falling code, two holo rings, green glow from the floor and the lid.
- **Panels (2D):** heavy steel frames with bolts at the corners and rivets along the edges, thick
  slime drips at the corners and a few elsewhere, faint code falling behind the tinted glass
  (`data/ui.json grunge.frame`).
- **Fonts:** Xeno Block (bold condensed, `assets/fonts/xeno_sensor_block.ttf`) for titles, headers and
  buttons; Xeno Sensor for body text. The XENO logo is heavy block letters with glitch bands and scan
  gaps (`tools/gen_logo.py`).
- **Meshy props:** prompts in [meshy-prompts/lab-room.md](meshy-prompts/lab-room.md); each drops in by
  path and replaces every stand-in of its kind.

## Budgets

From `data/meshy.json categories` and [meshy-remake-plan.md](meshy-remake-plan.md).

| Kind | Prefix and folder | Triangles | Make at | Imported at | Rig |
| --- | --- | --- | --- | --- | --- |
| Playable character | `char_`, `assets/models/characters/` | 10,000 max (Ines, Okafor 9,000; Subject 9 8,000) | 2K | 2048 px (`texture_px`; WARDEN-7 keeps 1024) | Shared 24-bone rig, finger bones allowed |
| Enemy | `enemy_`, `assets/models/enemies/` | 6,000 (plan); file cap 10,000 | 2K | 1024 px | See each enemy's file |
| Boss | `enemy_`, `assets/models/enemies/` | 10,000 | 2K | 1024 px | See each boss's file |
| Weapon | `wpn_`, `assets/models/weapons/` | 2,000 | 2K | 1024 px | None |
| Device (scanner) | `dev_`, `assets/models/devices/` | 2,000 | 2K | 512 px | None |
| Prop, pickup | `prop_`, `assets/models/props/` | 2,000 (pickups about 500) | 2K | 1024 px | None |

Characters are seen big in the hub capsule (about 60% of the screen height), so they import at
2048 px (Brian, Dec 15). WARDEN-7 stays at 1024: he is finished, and the import step never raises a
limit already set lower.

## Base Meshy prompt (paste after the model's own description)

> grungy industrial horror game asset, derelict deep-sea pump station, worn and dirty, rusted steel
> and scuffed paint, chunky readable shapes with thick parts and clear gaps between limbs, flat matte
> colours, hand-painted comic style albedo, no baked lighting, no shadows, no ambient occlusion, no
> shiny metal, no text or logos, single object, centred, game-ready low poly

For characters and humanoid enemies add: *"full body, A-pose, arms held out from the body, legs
apart, facing forward, neutral expression"*.

Negative prompt, where the Meshy screen has the field: *"baked lighting, shadows, ambient occlusion,
glossy, chrome, reflective metal, photorealistic, text, logo, watermark, floating parts, cape, loose
cloth, long hair, thin cables, base, pedestal, multiple characters"*.
