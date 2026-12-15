# Lab room props (hub and title backdrop)

The props of the shared 3D lab behind the hub and the title (`LabRoom`, `scripts/ui/lab_room.gd`,
`data/lab.json`; look: [../art-direction.md](../art-direction.md), "Hub and title lab"). Seven
props, **no rig and no clips**: screens, blinking lights, glass, holo rings and glow are code. Every
prop has a stand-in in the room today, and the room swaps every stand-in of that kind to the GLB by
itself once the file is at the path below (`data/lab.json models`). The GLB is scaled so its largest
side matches each row's size box and stood on the floor, so one model serves every row of its kind.
Agents spend no Meshy credits; Brian generates.

**Status (2026-12-15): not started.**

**Do first:** the hex pod (the hub's hero shape, WARDEN-7 stands in it), then the CRT monitor (13 of
them, the most-seen shape), then the server rack and the terminal desk. Crate, barrel and junction
box last.

| Prop | File to save | Stand-in today | Size box (W x H x D) | Rows using it |
| --- | --- | --- | --- | --- |
| Hex stasis pod frame | `assets/models/props/lab/lab_hex_pod.glb` | hex plinth, posts, hazard bands, lid | about 2.3 x 2.8 x 2.3 m | 1 |
| CRT monitor | `assets/models/props/lab/lab_crt_monitor.glb` | bezel box + tube box | about 0.6 x 0.5 x 0.55 m | 8 |
| Server rack | `assets/models/props/lab/lab_server_rack.glb` | dark cabinet with LED dots | 0.9 x 2.2 x 0.8 m | 3 |
| Terminal desk | `assets/models/props/lab/lab_terminal_desk.glb` | desk with keyboard slab | about 1.8 x 0.85 x 0.75 m | 3 |
| Supply crate | `assets/models/props/lab/lab_crate.glb` | brown box | 0.8 x 0.7 x 0.8 m | 2 |
| Chemical barrel | `assets/models/props/lab/lab_barrel.glb` | rusty cylinder | 0.64 x 0.95 m | 2 |
| Junction box | `assets/models/props/lab/lab_junction_box.glb` | flat wall box | 0.45 x 0.6 x 0.2 m | 2 |

**Facing:** model every prop with its front toward **+Z** in Godot (Meshy's front view, the side
facing you in the preview). The rows turn them in the room.

Shared style words (already in each prompt below): grungy industrial horror lab, rusted steel and
scuffed dark green-grey paint, chunky readable shapes, flat matte colours, hand-painted comic style
albedo, no baked lighting. The game draws the ink outlines and the painted shading itself.

Negative (every prop): `baked lighting, shadows, ambient occlusion, glossy, chrome, reflective metal, photorealistic, text, logo, watermark, floating parts, thin wires, base, pedestal, glowing screen, emissive`

## Hex stasis pod frame (hero)

The glass, the green glow inside, the holo rings and the code on the glass stay code: model the
**frame only**, with the glass panes left open (no glass faces), so WARDEN-7 shows through.

### Text to 3D

```
sci-fi stasis pod frame, hexagonal, a heavy six-sided steel plinth with a step, six thick vertical corner posts, a heavy six-sided lid on top, open sides with no glass, yellow and black hazard stripe bands round the plinth and the lid, big bolts and rivets round the edges, thick cables and hoses coming out of the plinth, rusted steel and scuffed dark green-grey paint, grungy industrial horror lab, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no ambient occlusion, no shiny metal, no text or logos, single object, centred, game-ready low poly
```

Settings: Symmetry On, Remesh **4,000** triangles (seen big, behind the hub panels), 2K, PBR off.

## CRT monitor

The glowing code on the screen stays code: the room lays it on the front face. Model the screen as a
**dark, flat, matte glass panel**, not lit.

### Text to 3D

```
old bulky CRT computer monitor, boxy beige-grey plastic case gone grimy and yellowed, deep tube housing at the back, thick bezel round a dark flat empty screen, a few chunky buttons under the screen, dented corners, a strip of tape on the case, grungy industrial horror lab, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no shiny plastic, screen dark and unlit, no text or logos, single object, centred, game-ready low poly
```

Settings: Remesh **900** triangles, 2K, PBR off. Keep the proportions near 0.6 W x 0.5 H x 0.55 D
(the code screen is placed for that box).

## Server rack

The blinking status lights stay code (they sit on the door).

### Text to 3D

```
tall server rack cabinet, dark steel cabinet with a perforated front door, rows of thin drive bays and vents, a handle on the door, cable bundles spilling from the top and the bottom, rust streaks and grime, grungy industrial horror lab, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no lights, no shiny metal, no text or logos, single object, centred, game-ready low poly
```

Settings: Remesh **1,200** triangles, 2K, PBR off.

## Terminal desk

The CRTs that sit on it are their own rows: model the desk empty.

### Text to 3D

```
heavy industrial control desk, scuffed steel desk with a slanted control panel strip of chunky switches and dials along the front edge, a built-in keyboard, a side drawer unit, a modesty panel, dents, rust at the legs and corners, grungy industrial horror lab, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no lights, no shiny metal, no text or logos, nothing on top, single object, centred, game-ready low poly
```

Settings: Remesh **1,200** triangles, 2K, PBR off.

## Supply crate

### Text to 3D

```
sturdy industrial supply crate, worn wooden planks with steel corner brackets and straps, stencilled hazard band on one side, scuffed and dirty, grungy industrial horror lab, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no text or logos, single object, centred, game-ready low poly
```

Settings: Remesh **500** triangles, 2K, PBR off.

## Chemical barrel

### Text to 3D

```
steel chemical drum barrel, rusted and dented, two raised rings round the middle, a faded yellow hazard band, green slime crusted round the lid and running down one side, grungy industrial horror lab, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no shiny metal, no text or logos, single object, centred, game-ready low poly
```

Settings: Symmetry On, Remesh **600** triangles, 2K, PBR off.

## Junction box

### Text to 3D

```
wall-mounted electrical junction box, flat steel box with a hinged door held by four big bolts, thick conduit pipes leaving the top and the bottom, a small hazard sticker shape with no writing, rust round the bolts, grungy industrial horror lab, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no shiny metal, no text or logos, single object, centred, game-ready low poly
```

Settings: Remesh **400** triangles, 2K, PBR off.

## Bring them in

1. Download each as GLB into `assets/_incoming/lab/`.
2. Run the prepare script once per prop (origin at the bottom, triangle and texture budget;
   [../meshy-workflow.md](../meshy-workflow.md)). The room fits the size itself, so `--height-m` only
   keeps the file sane:
   - Pod: `blender --background --factory-startup --python tools/blender/meshy_prepare.py -- --base assets/_incoming/lab/<file>.glb --out assets/models/props/lab/lab_hex_pod.glb --height-m 2.8 --origin-bottom --max-tris 4000`
   - CRT: same, with `--out .../lab_crt_monitor.glb --height-m 0.5 --max-tris 900`
   - Rack: `--out .../lab_server_rack.glb --height-m 2.2 --max-tris 1200`
   - Desk: `--out .../lab_terminal_desk.glb --height-m 0.85 --max-tris 1200`
   - Crate: `--out .../lab_crate.glb --height-m 0.7 --max-tris 500`
   - Barrel: `--out .../lab_barrel.glb --height-m 0.95 --max-tris 600`
   - Junction box: `--out .../lab_junction_box.glb --height-m 0.6 --max-tris 400`
3. Open Godot once so it imports, then open the hub or the title. Every stand-in of that kind swaps
   to the model by itself (the test `test_lab_room` checks the swap).
4. If one faces the wall, its front was not +Z: turn it in Blender, or change the rows' `yaw_deg` in
   `data/lab.json pieces`. In the title it gets collision from its own mesh, so the lidar paints it.
5. Add a licence row in [../asset-licences.md](../asset-licences.md) (Meshy, Brian's paid plan).
