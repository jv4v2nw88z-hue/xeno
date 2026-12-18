# CLAUDE.md: Xeno

Xeno is a top-down roguelike horror shooter. You see the world only as a lidar point cloud, and every
scan pulse that reveals enemies also tells them where you are. Two developers build it with Claude Code.
The design source of truth is `docs/`. Start with `docs/00-overview.md`.

## Project facts

- **Engine:** Godot 4.6 or later, standard (non-.NET) build. Dev machine: `4.8.stable.official.6b1d9928d`
  (installed with winget 2026-12-14; `godot_console` is on PATH for headless runs).
- **Language:** GDScript for gameplay. Always typed: `var speed: float`, `func f(x: int) -> void`.
- **Renderer:** Forward+. **Physics:** Jolt (set in `project.godot`).
- **Camera:** fixed top-down 3D at a steep angle, like Dead Ops Arcade. Not 2D.
- **Scenes:** text only (`.tscn`, `.tres`). Never binary `.scn` or `.res`.
- **Units:** 1 unit = 1 metre. Y is up. Screen up is world -Z.
- **Physics layers:** 1 world, 2 player, 3 enemies, 4 pickups (named in `project.godot`).
- **Render layers:** 1 seen, 2 unseen. Every black stand-in mesh (walls, props, pickups, enemy
  bodies) goes on layer 2 **only**; the game camera never draws it, so it can't blot out the grid.
- **Autoloads:** `Data` (tuning loader), `Events` (signal bus), `GameState` (run state), `Music` (music across scenes),
  `Settings` (applies player settings; defaults in `data/settings.json`, saved to `user://settings.json`),
  `Admin` (F8 admin menu, debug builds only; `docs/admin-menu.md`, saved to `user://admin_defaults.json`).

## Hard rules

1. **Godot 4 APIs only.** Never Godot 3 names:
   - `CharacterBody3D` not `KinematicBody`; `StaticBody3D`, `Area3D`, `Node3D` not `Spatial`
   - `await` not `yield`; `@export` not `export`; `@onready` not `onready`
   - `signal.emit()` and `signal.connect(callable)`, not `emit_signal("x")` / `connect("x", self, "f")`
   - `PhysicsRayQueryParameters3D` + `intersect_ray(query)`, not `intersect_ray(from, to)`
   - `instantiate()` not `instance()`; `FileAccess` not `File`; `JSON.parse_string()` not `parse_json()`
   - If unsure of an API, check the official 4.x docs (docs.godotengine.org/en/stable) before writing it.
2. **No magic numbers.** Every tuning number lives in `data/*.json` and is read through `Data`
   (`Data.num("pulse", "range_m")`). Constants that are not tuning (enum values, layer bits, buffer
   strides) are named `const` at the top of the script.
3. **Never loop over points one by one in GDScript every frame.** The point cloud is a fixed-size ring
   buffer drawn by a MultiMesh; fading and colour happen in the shader. Each frame only the newly added
   points are written. If profiling shows GDScript is the bottleneck, propose moving that path to a
   compute shader or C#; don't just shrink the content.
4. **One system per task.** Every system gets a test scene in `scenes/tests/` that shows it working on
   its own, and that also runs as an automatic check headless (extend `XenoTestScene`).
5. **Run it before calling it done.** After each change run the project headless and fix every error
   and warning:
   - `tools/run_tests.ps1` (all test scenes, headless, exit code = failures)
   - Linux/macOS (cloud sessions): `tools/run_tests.sh [-j 4] [test_name ...]`, same rules; needs `git lfs pull` first
   - or `godot --headless --path . res://scenes/tests/<scene>.tscn --quit-after 600`
6. **Commit after each working step** with a conventional message: `feat(lidar): ...`,
   `fix(player): ...`, `docs: ...`, `chore: ...`. Never commit a broken build. **Never push without
   asking.**
7. **Licences:** only plugins and assets under permissive licences (MIT, CC0, CC-BY). Log every one in
   `docs/asset-licences.md` before committing it.
8. Commit `*.import` and `*.uid` files; never commit `.godot/`.

## Design pillars

1. **You only see what you scan.** Dark is the default. The lidar is your eyes, your weapon and your biggest risk.
2. **Arcade hands, survival pace.** Twin-stick controls and Dead Ops-style power-up pickups, but fewer, deadlier enemies, and ammo and battery that run short.
3. **Every run tells part of the story.** Logs, bodies and scanned rooms reveal what happened, a piece at a time.
4. **Four ways to see.** Each playable character scans differently, so each changes how a run plays, not just the numbers.

## Where things are

| Path | What |
| --- | --- |
| `docs/00-overview.md` | Pitch, pillars, links to every design doc |
| `docs/03-lidar-system.md` | The pulse rules and the tuning table (the heart of the game) |
| `docs/09-tech.md` | Engine choice and how the lidar rendering works |
| `docs/tasks.md` | Checklist for the current phase |
| `docs/decisions.md` | Every decision, with why and alternatives |
| `docs/open-questions.md` | Undecided design questions |
| `docs/playtest-log.md` | Playtest notes |
| `docs/references/` | Reference images, menu screenshots, Defender notes (small JPEGs, not LFS) |
| `docs/asset-licences.md` | Every third-party asset and its licence |
| `docs/mixamo-motion.md` | WARDEN-7's Mixamo clips: the bake (`data/mixamo.json`, `tools/mixamo/bake.sh`) and the `LocomotionTree` that plays them |
| `docs/mimic-animation.md` | The vending machine Mimic: research, its 15 clips (`tools/blender/mimic_vending_anims.py`) and the disguise prop swap |
| `docs/meshy-workflow.md` | Making models and clips with Meshy AI and bringing them in (`data/meshy.json`, `tools/meshy/`, `tools/blender/meshy_prepare.py`, skill `meshy-import`) |
| `data/*.json` | Tuning: `pulse`, `enemies`, `characters`, `weapons`, `pickups`, `drops`, `run`, `audio`, `mods`, `safe_room`, `view`, `hub` (rooms, perks), `story` (logs), `music` (cues, crossfades, ducking), `ui` (theme), `settings` (player settings defaults and ranges), `screens`, `title`, `menus`, `lab` (the 3D lab behind the hub and title), `meshy` (Meshy import rules), `emotes` (emote wheel and dances), `admin` (F8 admin menu) |
| `scripts/core/` | Autoloads: `data_loader.gd`, `event_bus.gd`, `game_state.gd` (run state, meta save, salvaged data); `RunScene`; `HubRules` (rooms, perks, story logs) |
| `scenes/ui/title_screen.tscn` | Title screen (main scene) with its 3D backdrop `TitleStage` (`docs/title-scene.md`); `scripts/ui/ui_theme.gd` is the shared UI theme; `scripts/ui/lab_room.gd` (`LabRoom`) is the 3D lab the hub and title stand in, inked by `scripts/fx/ink_post.gd` (`InkPost`) |
| `scenes/hub/`, `scenes/run/` | Hub screen and run scenes; tuning in `data/run.json` |
| `scripts/lidar/` | Pulse emitter, passive sweep, point cloud ring buffer |
| `scripts/enemies/` | `Drifter`, `Sponge`, `PulseTag` (red tag and full-body shells) |
| `scripts/ui/emote_wheel.gd`, `scripts/models/emote_*.gd` | Emote wheel (V, `EmoteWheel`; flat art in `assets/ui/emote_wheel/` cut from the reference by `tools/gen_emote_wheel_art.py`), dances on the character (`EmotePlayer`), Mixamo clips baked by `tools/godot/emote_bake.gd` to `assets/models/characters/emotes/` and retargeted at load (`EmoteRetarget`) |
| `scripts/admin/`, `docs/admin-menu.md` | F8 admin menu: `Admin` autoload (cheats, spawning, saved defaults), `AdminMenu` panel, `AdminRules`, `AdminToggle`, `AdminFreeCam` (fly camera); tuning `data/admin.json` |
| `scripts/ui/` | `DebugHud`, `PlayerHud` (health, ammo, power-ups, flashes, death), `Crosshair` (in-run cursor and gamepad reticle, art by `tools/gen_cursor.py`), `RunSummary`, `HubScreen` |
| `scripts/pickups/`, `scenes/pickups/` | `Pickup`, `Decoy`, `PickupDrops` (spawn fill and kill drops, `data/drops.json`) and one scene per pickup; tuning in `data/pickups.json`. Power-ups run in `scripts/player/power_ups.gd` |
| `shaders/` | Point-cloud shaders |
| `scenes/tests/` | One test scene per system |
| `tools/` | `run_tests.ps1`, `run_stress_test.ps1`, generators (`gen_grey_box_01.py`, `gen_sfx.py`, `gen_combat_sfx.py` for kill and gun sounds) |
| `assets/audio/sfx/` | Placeholder sounds (generated by `tools/gen_sfx.py`); `death/` and `weapons/` hold 3 kill sounds per enemy and 3 shots per gun (`tools/gen_combat_sfx.py`, played through `SoundSet`) |
| `scripts/audio/` | `PulseAudio` (ping and echoes), `Music` autoload (`music.gd`), `MusicDirector` (threat layers on the player) |
| `assets/audio/music/` | Music stems `<cue>_<stem>.ogg`, made by `tools/gen_music.py` (plain git files, not LFS) |
| `.claude/skills/` | Project skills: `new-system`, `tune`, `playtest-notes`, `asset-import`, `meshy-import`; prompt skills from pstack `sharpen`, `reframe`, `in-your-own-words` (`docs/prompt-skills.md`) |

## Code conventions

- Files and folders `snake_case`; classes `PascalCase` via `class_name` (not on autoloads).
- Signals in the past tense (`pulse_emitted`, `enemy_tagged`). Cross-system signals go through `Events`.
- Prefer composition: a child node per concern (`PulseEmitter`, `PulseTag`) over deep inheritance.
- Find shared nodes by group (`point_cloud`, `enemy`, `pickup`, `player`), not by hard-coded paths.
- Keep gameplay rules engine-light (plain functions on data) so an engine switch costs days, not weeks.

## How to work with us

- Work through tasks without stopping to ask. Make reasonable choices and keep going.
- Flag big design changes in your end-of-task report instead of making them silently.
- Log every decision in `docs/decisions.md` (date, decision, why, alternatives).
- Keep `docs/tasks.md` current: tick off finished tasks, add newly found ones.
- Don't invent new design in `docs/`; where something is undecided, add it to `docs/open-questions.md`.
- Report at the end of a task: what was built, how to test it (scene and keys), what didn't work, what's next.
