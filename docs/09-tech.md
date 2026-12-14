# Tech: engine and lidar rendering

Recommendation: build it in Godot 4 as a 3D game with a fixed top-down camera. Its scenes and scripts
are plain text files, which suits a Claude Code workflow, and it handles hundreds of thousands of
instanced points well enough for this look.

## Engine options

| Option | Good for | Drawback |
| --- | --- | --- |
| **Godot 4** (chosen) | Free; text-based scenes and GDScript that an AI agent can read and edit; MultiMesh and GPU particles for points | Fewer ready-made horror and lidar assets than Unity |
| Unity | Most lidar tutorials (VFX Graph, Scanner Sombre-style effects); large asset store | Scene files are text but full of IDs, so agents edit scenes through a running editor; heavier editor and slower compile loop |
| Unreal 5 | Best lighting for the lit layer; Niagara particles | Heavy for a two-person team; C++ or Blueprints are slow to iterate with an agent |
| Three.js (web) | Matches an existing Vite and Cloudflare Pages setup; instant browser demos | You build your own physics, AI and tooling; harder to ship on Steam |

## Unity vs Godot 4 for this game

Godot 4 is still the pick, mainly because Claude can build and change almost everything as plain text
files without an editor open. Unity wins on lidar effect tooling and performance headroom. The week-one
point-cloud stress test decides: if Godot cannot hold 200,000 points at 60 fps, switch to Unity before
any content exists.

| Area | Unity 6 (6.3 LTS) | Godot 4.6+ | Edge |
| --- | --- | --- | --- |
| Lidar point effect | VFX Graph and compute buffers handle millions of GPU particles; most lidar tutorials target Unity | MultiMesh, GPU particles and hand-written shaders; compute shaders possible but lower level | Unity |
| Lit scene (flares, fire, safe rooms) | URP with GPU Resident Drawer, Adaptive Probe Volumes, rich post-processing | Forward+ renderer, volumetric fog, improved screen-space reflections; strong for stylized low-poly | Unity, slightly; both enough for this art style |
| Performance headroom | C# with Burst and Jobs for hot loops; GPU-driven instancing in URP | GDScript is slow for per-point loops; use C#, shaders or GDExtension for the point buffer; Jolt physics is the default for raycasts | Unity |
| Editor weight and iteration | Large install; script edits trigger a compile and domain reload | Small download; opens in seconds; script changes apply almost instantly | Godot |
| Claude editing project files | C# scripts are easy; scenes and prefabs are YAML full of file IDs, plus a `.meta` file for every asset | Scenes (`.tscn`), resources (`.tres`) and GDScript are short, readable text Claude can write from scratch | Godot, clearly |
| Claude controlling the live editor | Official MCP server (beta, needs Unity 6 and a Unity Cloud linked project) shows hierarchy, components and console; official Claude Code plugin | Community MCP servers: free godot-mcp runs the project and captures debug output; Godot MCP Pro ($15) adds about 200 editor tools | Unity |
| How well models know the API | C# and Unity are heavily represented in training data | Models sometimes write old Godot 3 code (`KinematicBody`, `yield`); pin the version in `CLAUDE.md` | Unity |
| Running and testing without the editor | Command-line builds; tests run through the editor in batch mode | `godot --headless` runs scenes, scripts and exports from a terminal | Godot |
| Cost | Personal is free under $200,000 revenue; runtime fee cancelled in 2024; Pro is $210 a month | Free, MIT licence, no thresholds | Godot |

**What this means for this game:**

- **The lidar look is a GPU problem, not an engine one.** Both engines can draw 200,000 instanced
  points. The risk in Godot is updating them from GDScript, so write the point buffer in a shader or C#
  from the start.
- **Claude can do more on its own in Godot.** It can create a scene, attach scripts and run it headless
  with no editor open. In Unity, most scene work needs the editor running with the MCP bridge connected.
- **Unity's AI tooling is more official but still beta.** The MCP server and Claude Code plugin are
  from Unity itself; Godot's MCP tools are community projects.
- **Fallback plan.** Write gameplay logic so it is engine-light (data files for tuning, plain classes
  for rules). A switch after week one then costs days, not weeks.

## How the lidar look works (any engine)

1. **Real geometry exists but is drawn black.** Levels are normal 3D rooms with colliders. Their
   surfaces render dark or not at all; they still block movement and sight.
2. **A pulse is a set of raycasts.** Each frame the expanding ring fires a few hundred rays outward at
   several heights. Each hit stores a point: position, time, and what it hit (wall, enemy, pickup).
3. **Points live in a ring buffer.** A fixed pool, about 200,000 points, is drawn with one instanced
   mesh. The oldest point is overwritten when full, so memory never grows.
4. **A shader colours each point** by age (fading), distance from the player, and type: white or green
   for walls, red for enemies, amber for pickups.
5. **Enemy points move with the enemy.** Hits on enemies are stored relative to that enemy, so a tagged
   Stalker's outline moves until the tag expires.
6. **The lit layer is a light mask.** Flares and fire turn normal lighting on inside a radius;
   everywhere else stays in sensor view.
7. **The HUD is drawn in screen space**: grid, range rings, heading, and blip labels with distance, as
   in screenshot 1.

## How the prototype implements it

| Step | Where | How |
| --- | --- | --- |
| 1. Unseen geometry | `scenes/levels/grey_box_01.tscn`, `scripts/player/top_down_camera.gd` | Walls, props, pickups and enemy bodies sit on render layer 2 ("unseen"), which the game camera does not draw: only the grid, the dots and the player are on screen. F1 draws the layer in dim grey for debugging. |
| 2. Pulse raycasts | `scripts/lidar/pulse_emitter.gd` | The ring is split into angle bins at several heights. Each frame every open bin casts only the segment between the last checked radius and the wave front; the first hit closes the bin, then a few jittered rays around it add density. Per-frame ray budgets come from `data/pulse.json`. |
| 2b. Passive sweep | `scripts/lidar/passive_sweep.gd` | A rotating line around the player casts about two rays a frame against walls only, writing short-lived wall points into the same buffer. A radar wedge mesh on the floor shows the line. |
| 3. Ring buffer | `scripts/lidar/point_cloud.gd` | One `MultiMesh` with `point_buffer_size` instances. A write cursor wraps around; only new points are written each frame. |
| 4. Shader | `shaders/point_cloud.gdshader` | Instance custom data holds spawn time, lifetime and type. The shader fades by age (dims to black, shrinks), colours walls by distance from the player and enemies/pickups by type. Expired points collapse to zero size. |
| 5. Enemy points | `scripts/enemies/pulse_tag.gd` | Each enemy owns a small MultiMesh child in its local space, so tag points move with it. |
| 6. Light mask | not built yet | Vertical slice. |
| 7. HUD | `scenes/ui/debug_hud.tscn` | Prototype shows only FPS, frame time, live points, battery and cooldown. The sensor HUD is a vertical-slice task. |

## Performance target

60 fps or better at 1080p with 200,000 live points on a mid-range GPU (an RTX 3070 Ti class card has
headroom). Test this in week one, before any content. Run it with `tools/run_stress_test.ps1`; results
go in [decisions.md](decisions.md).

Further reading: [Godot 3D particle docs](https://docs.godotengine.org/en/stable/tutorials/3d/particles/index.html),
[Unity forum thread on a lidar scanner without VFX Graph](https://discussions.unity.com/t/how-to-implement-lidar-scanner-without-vfx-graph/1512016).

Sources: [Godot 4.6 release](https://godotengine.org/releases/4.6/), [Godot 4.6 feature list](https://docs.godotengine.org/en/4.6/about/list_of_features.html),
[Unity MCP getting started](https://unity.com/blog/unity-ai-mcp-how-to-get-started), [Unity AI tools](https://unity.com/features/ai),
[Unity plans and pricing](https://unity.com/products), [Unity cancels the Runtime Fee](https://unity.com/blog/unity-is-canceling-the-runtime-fee),
[Unity 6 in 2026 overview](https://brewmonster.vn/en/blog/unity-6-whats-new/), [godot-mcp](https://github.com/Coding-Solo/godot-mcp),
[Godot MCP Pro](https://godotengine.org/asset-library/asset/4961), [SunStrike Studios: Godot vs Unity in 2026](https://sunstrikestudios.com/en/blog/godot_vs_unity_in_2025/).
