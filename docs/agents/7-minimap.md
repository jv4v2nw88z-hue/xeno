# Agent 7: Minimap and objective line

Branch `agent/minimap`. One task: a minimap with an objective marker (no guide line) and one small
line of objective text above it (the user's request, docs/decisions.md 2026-12-14).

## Done

- 2026-12-14 Merged main (80d7a07, fast-forward).
- 2026-12-14 Minimap, objective tracker and objective line:
  - `scripts/ui/minimap.gd` (`Minimap`, a Control): top-right corner, 220 px square, north up
    (screen up = world -Z). A SubViewport with **its own World3D** holds one MultiMeshInstance3D
    that shares the PointCloud's MultiMesh (same GPU buffer, nothing copied, nothing looped over)
    and an orthographic camera with `cull_mask` = layer 1 (seen) only. No wall, prop or body of
    the level exists in that world, so the unscanned layout can't show. The camera, the dots'
    clock (`now`, copied from the cloud's material) and the marks update at `minimap_hz` (15),
    with one `UPDATE_ONCE` render each. Marks (filled shapes only): a white player arrow (aim
    direction) at the centre, and an amber objective marker: a diamond on the map, or an arrow
    clamped to the map's edge, pointing at a target the map doesn't reach. Hidden while the
    player is dead.
  - `scripts/ui/objective_tracker.gd` (`ObjectiveTracker`): the state and target per
    docs/contracts.md. OBJECTIVE (the floor's `InteractPoint` or `Keycard` for its objective id,
    else an `objective_spot`) until `Events.objective_completed` for that id; then STAIRS (the
    floor's `exit_zone`), or EXIT on the act's last floor (`floors.<id>.next` is ""); BOSS (the
    nearest live node in group `boss`, not one whose `dead` is true) overrides both. Re-reads on
    `Events.floor_entered`, scoped to the FloorLevel with that id (it ignores a floor still on its
    way out); scenes without a RunScene pick up whatever floor is loaded. Every target is checked
    with `is_instance_valid` + in tree + not queued for deletion before use; refs are dropped on
    every new floor.
  - Objective line: one 16 px label right above the minimap, right-aligned to its edge, near
    white (`#e8fff0`) with a 4 px black outline.
  - `data/hud.json` (new): every number, colour and string; guesses in `_placeholder`.
  - `scripts/ui/player_hud.gd`: adds the Minimap (if `hud.json minimap_enabled`) and
    `minimap()` for tests. Nothing else in the HUD changed; `player.tscn` unchanged.
  - `test_hud_minimap` (42 checks): layer 1 only / never layer 2, own world with one visual,
    shared buffer and own dot size, not rendered every frame, refresh rate (15 in 60 frames),
    top-right placement not covering other HUD labels, text above the map; text and marker
    through objective -> stairs -> boss override -> dead boss; near marker position and edge
    clamp (west, diagonal); old floor freed before the new one is entered (no stale marker, no
    error); real floor swaps to pump_halls_02 (keycard) and 03 (log, then REACH THE EXIT);
    hidden while dead; no Line2D/Path2D/Path3D anywhere and no line mesh in the HUD.
  - Checked by eye in a 1080p window (temporary capture scene, deleted): scanned rooms show as
    dots on the map, the player arrow sits at the centre, the marker clamps to the top edge
    toward the generator, "RESTORE POWER" reads clearly above it.

## Decisions

- 2026-12-14: **The map's dots are drawn in a separate World3D from the PointCloud's shared
  MultiMesh, with a bigger dot size** (`minimap_point_size_m` 0.35 m), not by a second camera on
  the game's world. Why: at map scale (about 4.6 px per metre) the game's 0.08 m dots are under a
  third of a pixel and vanish; their size is a material uniform shared by every camera. A separate
  world also makes "never the unscanned layout" structural (nothing else is in it) instead of
  relying on layer masks, and costs one cheap draw. The map camera still draws layer 1 only.
  Alternatives: a second camera in the game world on layer 1 (dots invisible at map scale); a
  minimap-only render layer 3 (the game camera's mask includes layer 3, so the big dots would
  show in the game view, and it needs a new contract layer); rendering the map at 3x and
  downsampling (faint, flickering dots, 9x the pixels).
- 2026-12-14: The map shows what the point cloud holds now: wall dots live 30 s
  (`pulse.json wall_dot_lifetime_s`) and the cloud is cleared on a new floor, so the map is a
  fading memory of recent scans, not a permanent map. Why: pillar 1, and no new system. Open
  question below.
- 2026-12-14: The marker always shows where the target is, scanned or not. Why: that is the
  user's request (a marker that shows the objective). The map around it stays dark until scanned.
- 2026-12-14: Placement: top right, below one line of text. Why: the only free corner (debug HUD
  top left, power-ups top centre, hull/heat/ability bottom left, ammo bottom right). The objective
  line is right-aligned to the map so a long line never runs off screen.
- 2026-12-14: Wording (docs/ has none beyond the decision's examples): "RESTORE POWER",
  "FIND THE KEYCARD", "EXTRACT THE LOG", then "REACH THE STAIRS" ("REACH THE EXIT" on the act's
  last floor), "KILL THE BOSS"; "COMPLETE THE OBJECTIVE" for an objective id not listed. All in
  `data/hud.json`. Alternatives: "CLEAR THE FLOOR" (the floor isn't cleared of enemies; the
  objective is what opens the exit).
- 2026-12-14: The map hides while the player is dead. Why: the sensor HUD turns off on death too;
  the death message and run summary own the screen. Alternatives: leave it up.
- 2026-12-14: A boss is any live Node3D in group `boss`; "live" = valid, in the tree, not queued
  for deletion, and no `dead == true` property (duck-typed like `Player.dead`). The nearest one
  to the player is the target.
- 2026-12-14: The test file is `test_hud_minimap` (prefix `test_hud_`, Agent 7) as the task asked.

## Found tasks

- [ ] When a boss exists, it should join group `boss` (and expose `dead` or leave the tree when
  killed) so the minimap and line switch to "KILL THE BOSS".
- [ ] The minimap draws only the main PointCloud; `LastSeenGhosts` (its own MultiMesh) is not on
  the map. Add it the same way if playtests want ghosts on the map.
- [ ] Playtest the map radius (24 m), size (220 px) and dot size; all placeholders.

## Requests to Agent 5

- Merge `agent/minimap`. It touches only `scripts/ui/` (new `minimap.gd`, `objective_tracker.gd`;
  a few lines in `player_hud.gd`), new `data/hud.json`, and the new test. Nothing in
  `scripts/core/`, `scenes/run/`, `scripts/levels/`, `scenes/levels/`, `scripts/lidar/`,
  `shaders/` or the levels/run data.
- Please add `data/hud.json` (owner Agent 7) to the Data files table and `test_hud_` to the test
  prefixes in docs/contracts.md, and tick "HUD objective line" in docs/tasks.md.
- The descent agent: the tracker re-reads on `Events.floor_entered(floor_id)` and looks for the
  FloorLevel whose `floor_id` matches, so the new floor must be in the tree (any depth under the
  root) when that signal fires. While the old floor is fading, the marker stays on its stairs;
  once it is freed the marker disappears until `floor_entered`.
- `docs/stress-test-latest.md` was rewritten by the stress run and restored; nothing in docs/
  changed apart from this log.

## Open questions

- Should the map keep what you have scanned on this floor (a persistent, slowly fading map
  memory) instead of only the cloud's live dots (30 s for walls)? A persistent map needs its own
  accumulation texture; the current one is the "fading memory" reading of pillar 1. This extends
  the existing open question "Minimap contents" in docs/open-questions.md.
- Should the marker be hidden until the objective has been scanned once (stricter pillar 1), or
  always shown (the user's request as written)? Built: always shown.
- The player's own aim line (`Player/Pivot/AimLine`) is a line on screen, but it is the aim, not
  a guide; left as is.

## Status

Done. Full suite: 44 of 44 test scenes pass. Stress test (tools/run_stress_test.ps1, no player,
so no minimap in it): PASS, 245 fps average in every phase. Minimap cost (RTX 3070 Ti, 1080p,
temporary bench = the stress scene plus a Minimap centred on all 200,000 live points, worst case,
forced to render every frame): the map's render is 0.39 ms GPU and 0.05 ms render CPU per
refresh, the refresh script 0.02 ms; stress fps unchanged (245 in every phase). At 15 Hz that is
about 6 ms of GPU a second, about 0.1 ms per frame at 60 fps.
