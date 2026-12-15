# Title scene pieces (3D title screen)

The new pieces for the 3D title scene ([../title-scene.md](../title-scene.md)). Three props and one
WARDEN-7 clip. The props need **no rig and no clips**: the tube light's flicker and the beacon's turn
are code. Each prop has a placeholder in the scene today (`data/title.json stage.pieces`), and the
scene swaps to the GLB by itself once the file is at the path below. Style:
[../art-direction.md](../art-direction.md). Agents spend no Meshy credits; Brian generates.

**Status (2026-12-15): done.** All four pieces are in (props from the Meshy API; `Title_Idle` from
text to motion on an API rig of WARDEN-7's 10k mesh). Note: the turbine came out as a pump drum 4.2 m
long lying on its side, not 3.2 x 3.6 m; its row turns it 90 degrees.

**Do first:** WARDEN-7's `Title_Idle` (he is the first thing anyone sees), then the turbine (the
biggest shape behind him), then the tube light and the beacon.

| Piece | File to save | Placeholder today | Size in the scene |
| --- | --- | --- | --- |
| WARDEN-7 `Title_Idle` clip | merged into `assets/models/characters/char_warden_7_meshy.glb` | his `Idle_02` | his own |
| Broken turbine | `assets/models/props/meshy/prop_title_turbine.glb` | dark steel cylinder | about 3.2 m wide, 3.6 m tall |
| Caged tube light | `assets/models/props/meshy/prop_tube_light.glb` | glowing bar | about 1.4 m long |
| Warning beacon | `assets/models/props/meshy/prop_warning_beacon.glb` | small red cylinder | about 0.3 m tall |

## WARDEN-7: `Title_Idle`

Library search words: `look around idle`, `alert idle`, `rifle idle`, `guard idle`.

Motion prompt (Meshy animate, if no library clip fits):

```
heavy maintenance robot standing guard, feet apart, rifle held low across the body, slowly turns its head left then right as if listening in the dark, small weight shift, servo twitch at the end, loops seamlessly, 6 seconds
```

Name it exactly `Title_Idle`. The title plays it when the model has it (`stage.warden.stand_clip`),
and his `Idle_02` until then. Bring it in like his other clips ([warden-7.md](warden-7.md), Bring it
in, `--anim <file>.glb=Title_Idle`). No data change is needed.

## Broken turbine (hero prop behind WARDEN-7)

### Text to 3D

```
huge broken industrial water pump turbine housing, round steel drum with a cracked inspection hatch hanging open, thick bolted flanges, two fat intake pipes bent and torn off, rusted steel and scuffed dark grey paint, faded yellow hazard stripe band round the base, grungy industrial horror game asset, derelict deep-sea pump station, worn and dirty, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no ambient occlusion, no shiny metal, no text or logos, single object, centred, game-ready low poly
```

Negative: `baked lighting, shadows, ambient occlusion, glossy, chrome, reflective metal, photorealistic, text, logo, watermark, floating parts, thin cables, base, pedestal`

Settings: Symmetry Auto, Remesh **3,000** triangles (a hero prop, seen big), 2K, PBR off.

## Caged tube light

### Text to 3D

```
industrial ceiling tube light fixture, long rectangular steel housing with a wire cage over one fluorescent tube, two short hanging chains at the ends, dented and dirty, rust at the corners, grungy industrial horror game asset, derelict deep-sea pump station, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no ambient occlusion, no shiny metal, no text or logos, single object, centred, game-ready low poly
```

Negative: same as the turbine.

Settings: Remesh **800** triangles, 2K, PBR off. Make the tube pale (`#dff6ff`, art-direction
Floodlight) in the albedo; the game adds the light.

## Warning beacon

### Text to 3D

```
small industrial rotating warning beacon light, red plastic dome on a square steel wall bracket, wire guard over the dome, chipped paint, grimy, grungy industrial horror game asset, chunky readable shapes, flat matte colours, hand-painted comic style albedo, no baked lighting, no shadows, no shiny metal, no text or logos, single object, centred, game-ready low poly
```

Negative: same as the turbine.

Settings: Remesh **500** triangles, 2K, PBR off. Dome red `#ff4a2a` (art-direction sodium flare).

## Bring the props in

1. Download each as GLB into `assets/_incoming/title/`.
2. Run the prepare script once per prop (scale, origin at the bottom, triangle and texture budget;
   [../meshy-workflow.md](../meshy-workflow.md)):
   - Turbine: `blender --background --factory-startup --python tools/blender/meshy_prepare.py -- --base assets/_incoming/title/<file>.glb --out assets/models/props/meshy/prop_title_turbine.glb --height-m 3.6 --origin-bottom --max-tris 3000`
   - Tube light: same, with `--out .../prop_tube_light.glb --length-m 1.4 --origin-bottom`
   - Beacon: same, with `--out .../prop_warning_beacon.glb --height-m 0.3 --origin-bottom`
3. Open Godot once so it imports, then run the title. The piece replaces its placeholder by itself.
4. If it sits at the wrong size or angle, change that row's `scale` or `yaw_deg` in
   `data/title.json stage.pieces`; it gets collision from its own mesh, so the lidar paints it.
5. Add a licence row in [../asset-licences.md](../asset-licences.md) (Meshy, Brian's paid plan).
