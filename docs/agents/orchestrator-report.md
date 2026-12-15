# Orchestrator report: vertical slice, five-agent run (2026-12-14)

**The phase 1 playtest gate has not been done.** `docs/playtest-log.md` holds only the template. The
slice is built, but no one outside the developers has played the grey box or the slice yet.
`docs/playtest-plan.md` covers both.

## 1. Is the slice complete? How to play

**Yes, every vertical-slice item is on `main` and passes the headless suite** (39 of 39 test scenes). The Windows build is `builds/windows/Xeno.exe` (added after the run, with your OK).

| Slice item | Where | Built by |
| --- | --- | --- |
| One full Pump halls floor (objective, locked exit, safe room) | `scenes/levels/pump_halls_01.tscn`, run `scenes/run/run_pump_halls_01.tscn` | Agent 4, wired by Agent 5 |
| WARDEN-7 with heat and Overclock | `scripts/player/` (`ScannerHeat`, Overclock ability) | Agent 3 |
| Drifter, Stalker, Mimic (plus Listener and Swarm) | `scripts/enemies/`, `scenes/enemies/` | Agent 2 |
| The AI director (build, surge, relief; F3 overlay) | `scripts/director/director.gd` | Agent 2 |
| Sensor HUD (rings, heading, off-screen arrows, ghosts, focus beam) | `scripts/lidar/`, `scripts/ui/` | Agent 1 |
| Audio and music (buses, footsteps, threat music, enemy voices) | `scripts/audio/`, `assets/audio/` | Agent 3 |
| Pause menu (per-bus volume, shake strength, back to hub) | `scripts/ui/pause_menu.gd` | Agent 3 |
| Playtest plan (Agent 5 task 6) | `docs/playtest-plan.md` | Agent 5 |

**How to play:** open the project in Godot 4.8 and press F5. The hub opens. Use `<` / `>` to pick the
character (WARDEN-7 is the slice character; Ines Varga is a stub), then start a run. Goal: hold E at
the generator to restore power, then reach the exit, which opens once the power is on.

Controls: WASD move, mouse aim, LMB fire, Space pulse, RMB focus beam (hold), Q Overclock, Shift dodge,
E interact (hold), R reload, G decoy, Esc pause, F3 director overlay, F1 debug reveal. The pad works too
(see `docs/playtest-plan.md`).

## 2. What each agent built

**Agent 1, lidar and sensor view** (`agent/lidar`)
- Camera framing with aim lean, and a sensor HUD: range rings, heading, off-screen arrows with distance, director fake blips.
- Last-seen ghosts, and the focus beam (a hold cone that drains battery or heat).
- Colour-blind palettes, a point shape per type, blink rhythms.
- Ray-cost profile: about 3.5 µs a ray; queries average 0.94 ms a frame, with 3–6 ms peaks when the pulse and the Floodlight start on the same frame.
- Scanner power is looked up per player (the fix that unblocked Agent 3's merge).
- Late: amber door points, stratified ray heights (thin targets at 20 m: 73% to 100% of pulses), interleaved ray slots and a ray budget (query peaks about 6 ms down to 2 ms).

**Agent 2, enemies and director** (`agent/enemies`)
- `Enemy` base class, with the Drifter moved onto it.
- Stalker (freezes when scanned, lunges), Mimic (disguised as a prop or pickup), Listener, Swarm.
- AI director: a threat meter (pressure plus heat), then build, surge and relief; Stalker trickle; Swarm surge; spawns kept out of sight.
- Horror tools (fake blips and similar), and the F3 overlay.
- Made `test_drifter` deterministic and fixed a real bug: one pulse drew two outlines.
- Late: Drifter footsteps, a growl cooldown for every enemy, the palette colour for tag labels (hidden under the sensor HUD), and Agent 3's new enemy voices wired in.

**Agent 3, player, combat and audio** (`agent/player`)
- WARDEN-7 heat (`ScannerHeat`; 5 s overheat) and Overclock.
- Loud footsteps that Drifters hear, and the dodge.
- Hit-stop, shake requests and damage-direction wedges (`data/feedback.json`).
- Threat-driven music drone with percussion that cuts out near a Stalker; every sound is routed to its bus.
- Pause menu saving to `user://settings.json`, the Ines Varga stub (nail gun, Survey beacon), FocusBeam on the player, and placeholder voices for the four new enemies.

**Agent 4, levels and asset pipeline** (`agent/levels`)
- Modular kit on a 2 m grid (walls, doorways, pillars, props on pulse slot heights) and six `RoomModule` rooms with sockets.
- Pump halls floor 1 (`tools/gen_pump_halls_01.py`): the restore-power objective, a locked exit, a safe room, and 16 enemy spawn markers.
- `FloorLevel` emits `Events.floor_completed`. One navigation bake per floor.
- Blender export and block-out scripts, with a glTF import hook that puts meshes on render layer 2. Both were checked end to end with Blender 5.3.1 after the run.
- CC0 shortlist for lit moments (pick: Kenney Factory Kit), not downloaded. Made `test_level_kit` deterministic.

**Agent 5, integration (me)**
- Contracts (`docs/contracts.md`), slice signals, input actions, audio buses, character select, Windows export preset.
- Run scene wired to floor 1 with the director, plus a 30 s headless run test (`test_run_floor`).
- Physics interpolation on; saved settings applied at boot.
- Stress test and floor 1 surge bench; the playtest plan; merges, reverts and doc consolidation.

## 3. Merges, and what was sent back

**Merges into `main`:** 17 (one of them reverted and redone), each followed by a full suite run (log in `docs/agents/5-integration.md`).

**Sent back once:**
- **What:** `agent/player` (50ffe2e) failed 4 scenes.
  - Two failures were real. `PulseEmitter` and `FocusBeam` looked up `scanner_power` across the whole tree, so WARDEN-7's heat took over other players' scanners in tests.
  - Two were flakes under load: a ray randomly missing a target, and audio leaking at exit.
- **Undo:** I reverted the merge with `git revert -m 1` (ae9598f). The auto-mode classifier refused `reset --hard`.
- **Ruling:** scanner power is per player.
- **Fixes:**
  - Agent 1 fixed the lookup.
  - Agents 2, 3 and 4 made their flaky tests deterministic.
  - I reverted the revert (f29a0e0) and merged again: 36/36.

**No other merge failed.**

## 4. Test status and performance

- **Headless suite:** 39 of 39 test scenes on `main` at the end of this run.
- **Stress test** (`docs/stress-test-latest.md`, slice build): PASS, about 245 fps, 1% low 232 fps at 1080p, 200,000 live points, GPU 0.4–0.6 ms (RTX 3070 Ti).
- **Floor 1 during a surge** (`scenes/tests/bench_floor_surge.tscn`, 120 s windowed, vsync off, surge forced, a pulse every second, player kept alive):

| Window | Avg fps | 1% low fps | Worst frame ms | Physics ms | Draw calls | Live points max | Enemies max |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Whole run (120 s, 3 surges) | 245 | 226 | 5.9 | 1.65 | 59 | 35,274 | 14 |
| Surge only | 244 | 226 | 5.5 | 1.67 | 59 | 35,274 | 14 |

  Before Agent 1's ray budget, the same bench gave 241 fps average, 188 at the 1% low, an 8.6 ms worst frame and 2.3 ms physics. Both runs are far above the 60 fps target. The physics figure is Godot's monitor, which includes the director and the enemies.

- **Lidar ray cost** (Agent 1): average 0.6 ms a frame, p99 1.7–1.8 ms, peak about 2 ms (it was 0.8 ms average with 5–6 ms peaks). The trade-off: some points land up to 33 ms later, which wasn't visible. C# or compute-shader rays aren't needed.

## 5. Decisions you should check

1. **Permissions.** I wrote only *deny* rules into `.claude/settings.local.json` (git push, git remote, `rm -rf`, recursive `Remove-Item`). I did not add allow rules for myself. Your broad allow list is unchanged.
2. **Stashed sounds.** At the start, 17 regenerated `assets/audio/sfx/*.wav` files were uncommitted on `main`. They are in `git stash` as stash@{0} ("pre-orchestrator: regenerated sfx wavs…"), not dropped. Agent 3 found the cause: rerunning `tools/gen_sfx.py` rewrote every old wav with different bytes. The script now writes only the sounds you name. So the stash is probably the same sounds with new random noise, and safe to drop, but that's your call.
3. **Git identity.** No git identity is configured. I committed with `-c user.name=Claude -c user.email=noreply@anthropic.com`; the agents committed as "Claude (Agent N)". Your git config is unchanged.
4. **The `.exe` is built** (after the run, with your OK): Godot 4.8.stable export templates from the official release, SHA-512 checked, in `%APPDATA%\Godot\export_templates\4.8.stable`. `builds/windows/Xeno.exe` runs headless and windowed with no errors. Blender 5.3.1 (Steam) ran Agent 4's pipeline end to end.
5. **Physics interpolation is on.** Agent 1's bench measured no cost.
6. **A cleared floor ends the run** ("FLOOR CLEARED") because floors 2 and 3 don't exist yet. Is that the behaviour you want for the slice?
7. **A disguised Mimic can't be shot or EMP'd** until it moves, because it leaves group `enemy`. This was my ruling to avoid touching the lidar and the gun.
8. **Pass criteria in the playtest plan** (for example "4 of 5 pulse on purpose within 2 minutes") are my proposal, not settled design.
9. **Every new number is a placeholder:** heat, threat maths, surge timing, objective noise.
10. **Worktrees removed, branches kept.** `..\xeno-lidar`, `..\xeno-enemies`, `..\xeno-player` and `..\xeno-levels` were removed once fully merged and clean. The `agent/*` branches are kept. Nothing was pushed.
11. **PulseTag labels hide while the sensor HUD is on screen** (Agent 2), because the HUD already names each contact. They still show in test scenes without the HUD.

## 6. Blocking open questions

None of these block the slice, but they block tuning it. All are in `docs/open-questions.md`.
- **Threat meter maths and surge timing.** The director works, but its numbers are guesses. The playtest decides.
- **WARDEN-7 heat numbers**, and whether a battery case vents 40 heat.
- **Stalker vs the passive sweep.** The sweep freezes a Stalker within 6 m, which then always lunges.
- **Camera framing.** Agent 1 proposes leaning toward the aim plus a short pull-back while a pulse travels.
- **Raised floors.** The pulse assumes flat floors.

## 7. What's next, by agent

- **Agent 1:** palette as a player setting (pause menu); floor grid colours following the palette; per-character pulse rules (Ines); lit-layer light mask (roadmap).
- **Agent 2:** Sponge (not started); director spawning Mimics and Listeners, if wanted; tune after the playtest.
- **Agent 3:** Ines Varga's full kit (roadmap); music kept across scene changes; room tone on the Ambience bus.
- **Agent 4:** Pump halls floors 2 and 3 from the same rooms; a room-entered hook (resets Overclock per room); model the generator and water tank over the Blender block-outs; import 5–10 Kenney Factory Kit pieces (a download) (steps in `docs/agents/4-levels.md`).
- **Agent 5:** the playtest sessions in `docs/playtest-plan.md`.
