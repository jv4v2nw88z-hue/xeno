# Tasks: phase 1, pulse prototype

Gate: a tester says the pulse feels good with no art. Tick tasks as they land; add new ones as they
are found.

## Setup

- [x] Repo scaffold, `project.godot`, input actions, `.gitignore`, `.gitattributes`
- [x] `CLAUDE.md`, `docs/`, `data/pulse.json`
- [x] Project skills: `new-system`, `tune`, `playtest-notes`, `asset-import`

## First run on Godot

- [x] Install Godot (4.8 via winget) and record `godot --version` in `CLAUDE.md`
- [x] `.\tools\run_tests.ps1`: all five test scenes pass headless, no errors or warnings
- [x] `.\tools\run_stress_test.ps1` on the RTX 3070 Ti: PASS, about 0.6 ms GPU (see `decisions.md`)
- [x] Commit the generated `.uid` files (no `.import` files yet: there are no imported assets)
- [ ] Play `test_drifter.tscn` for 10 minutes and write the first `playtest-log.md` entry

## 1. Top-down camera and twin-stick movement for a capsule player

- [x] `Data` autoload that loads `data/*.json`, with typed getters
- [x] `Events` autoload (signal bus) and `GameState` autoload
- [x] Capsule `CharacterBody3D` with WASD / left-stick movement, acceleration from data
- [x] Mouse aim (ray onto the ground plane) and right-stick aim; body turns to face aim
- [x] Fixed steep top-down camera that follows the player
- [x] Test scene `scenes/tests/test_player.tscn`

## 2. Grey-box room with colliders, rendered black

- [x] Black unlit material
- [x] Level with two rooms and a corridor, crates and pillars, all with colliders on layer 1
- [x] Debug reveal (F1) that shows the grey box in dim grey
- [x] Test scene `scenes/tests/test_grey_box.tscn`

## 3. Pulse: expanding ring of raycasts storing hit points

- [x] `PulseEmitter`: cooldown, battery, noise event, wave speed and range from data
- [x] Angle-bin raycasts at several heights, segment per frame, per-frame ray budgets
- [x] Jittered follow-up rays around each hit for density
- [x] Hit types: wall, enemy, pickup (by group)
- [x] Test scene `scenes/tests/test_pulse.tscn`

## 4. Instanced point renderer with fade by age and colour by type

- [x] `PointCloud` ring buffer on one MultiMesh, writes only new points
- [x] Point shader: fade and shrink by age, colour walls by distance, enemies red, pickups amber
- [x] Debug HUD: FPS, frame time, live points, battery, cooldown
- [x] Stress test scene: 200,000 points at 1080p, vsync off, results to a file
- [x] **Run the stress test on the RTX 3070 Ti and log the result in `decisions.md`** (PASS)

## 5. One Drifter that walks to the last pulse it heard

- [x] Drifter `CharacterBody3D` on layer 3 with a navigation agent
- [x] Hears `Events.pulse_emitted` inside the noise radius and walks to the pulse origin
- [x] Red tag when a pulse hits it: red points that move with it, a distance label, fade over the tag lifetime
- [x] Test scene `scenes/tests/test_drifter.tscn`

## Found along the way

- [x] Add `data/*.json` to the export filter ("Filters to export non-resource files") when the first
      export preset is made, or the game will not find its tuning data
- [x] Passive sweep (6 m, free, walls only): `PassiveSweep` on the player, test scene
      `scenes/tests/test_passive_sweep.tscn`
- [x] **The floor grid showed the level layout.** Black walls (and the black Drifter) cut holes in
      the grid. Fixed: unseen geometry is on render layer 2, which the game camera doesn't draw
- [x] Pulse sound (sonar ping) and a placeholder Drifter sound, placed in 3D (`scenes/tests/test_audio.tscn`)
- [ ] Listen to the placeholder sounds on real speakers and headphones and tune `data/audio.json`
      (the automatic test can only check that they play, not how they sound)
- [x] Audio buses (SFX, enemies, music) and a volume setting (AUDIO tab, `test_ui_settings`)
- [ ] Footsteps for the player and the Drifter; music drone (docs/08-art-audio.md)
- [x] Drifter "last seen" ghost after the tag fades (`LastSeenGhosts`, `test_lidar_ghosts`)
- [x] Fire: a placeholder hitscan rifle so the Drifter can be killed (`scenes/tests/test_gun.tscn`)
- [x] Passive sweep shows enemies as red blips; Tab turns it off and on (team request)
- [x] Ammo and reloads (weapon-specific, scarce); a `reload` input; ammo boxes (`scenes/tests/test_ammo.tscn`)
- [x] The Drifter attacks: damage to the player when it reaches you, player health and death
      (`scenes/tests/test_drifter_attack.tscn`)
- [x] Any scan that touches an enemy shows its whole body (team request)
- [x] Drifters notice the sweep, but only when it reaches them (team request)
- [x] Health pickups: medkits (`scenes/tests/test_pickups.tscn`); two placed in the grey box
- [x] Make the grey box's battery pickup a `Pickup` (kind "battery": restores pulse battery)
- [x] Other arcade pickups from docs/06-progression.md (Overcharge, Floodlight, Decoy, EMP) (`scenes/tests/test_power_ups.tscn`); one of each in grey box room B
- [x] Pickup drops: where medkits come from in a generated floor (`scenes/tests/test_pickup_drops.tscn`, rates in `data/drops.json`, all placeholders) (2026-12-15)
- [ ] Playtest the drop rates: spawn fill 35 %, kill drops 5 % to 60 % by enemy, pity drop after 6 dry kills, medkit x3 below 35 % health
- [x] Death ends the run properly (back to the hub, keep data, lose the build): hub screen is the main scene, run scene, run summary, meta progress saved to `user://meta.json` (`scenes/tests/test_run.tscn`)
- [x] The real hub: base rooms bought with salvaged data, perks, story logs (docs/06-progression.md): BASE / PERKS / LOGS tabs, `HubRules`, `data/hub.json`, `data/story.json` (`scenes/tests/test_core_hub.tscn`)
- [x] Where salvaged data really comes from: kills by enemy type, objectives, floors, act bonus, death keep share (`data/run.json salvage`, `scenes/tests/test_core_salvage.tscn`)
- [ ] Hub: write the real story logs, hints and hub lines (every text in `data/story.json` is a placeholder)
- [ ] Hub: set real room and perk costs and effect sizes (`data/hub.json`), after a playtest of how much data a run earns
- [x] Hub: the upgrade picks (`UpgradeRules.offers`, `RunUpgrades.open_pick`) skip `HubRules.locked_mods(meta)`, so Echo and Long memory are offered only once the workshop is built (`test_core_hub`)
- [x] Hub: map memory (docs/06-progression.md): rooms you scan stay on the minimap as a faint wall line, in this run and every later one, and nothing is drawn on the ground (Brian, Dec 15); saved per floor and room in `user://meta.json` (`MapMemory`, `MapMemoryRules`, `data/map_memory.json`, `scenes/tests/test_level_map_memory.tscn`)
- [ ] Map memory: answer the open questions (scan rule, unlock, look) after a playtest (`open-questions.md` "Map memory")
- [ ] Hub: show "+N DATA" in the run HUD on `Events.data_salvaged` (Agent 3's `PlayerHud`)
- [x] Shop: outfits per character, skins per weapon and per-character percentage buffs (levels, rising cost) bought with salvaged data in the hub's OUTFITS, SKINS and BUFFS tabs; saved; worn in the hub preview and in runs; buffs applied when a run starts (`ShopRules`, `data/shop.json`, `test_shop_rules`, `test_shop_hub`, `test_shop_run`)
- [ ] Shop: real outfit and skin looks once the character and weapon models land (models join groups `cosmetic_outfit` / `cosmetic_weapon`, contracts "Cosmetics and buffs")
- [ ] Shop: real prices, percentages and names after a playtest (`data/shop.json`; questions in `open-questions.md`)
- [ ] Shop: the between-acts loadout screen can list buffs with `ShopRules.describe_buffs` (agent/act-loadout)
- [x] Show which side a hit came from (`PlayerHud` damage arrows, `test_player_hit_feedback`)
- [ ] Playtest the attack numbers: wind-up long enough to dodge on a reaction, not so long it's free
- [x] Inputs `focus_beam`, `ability`, `interact` and `pause`: all four work (focus beam on RMB, the character's ability on Q, objectives and the hub on E, the pause menu on Esc); checked 2026-12-15, nothing left to build
- [x] **Flaky engine warning** in `test_passive_sweep` (Jolt: "job system exceeded the maximum number of
      jobs"): Godot's own bug (godotengine/godot#110724, open and confirmed). The pool is a fixed 2,048 jobs
      in the engine with no project setting, so there is nothing to change in Xeno; 64 runs at 12 at once
      came back clean (agent/props-flakes, 2026-12-15). If it shows up again, rerun the scene
- [x] Camera smoothing above 60 Hz: physics interpolation (already on) smooths it; `test_lidar_camera_smoothing`
      runs physics at 30 Hz and checks the camera moves every rendered frame in even steps (agent/levels-camera)
- [x] Battery pickups (`battery.tscn`, spawn fill and kill drops; regen stays on for now behind `pulse.json` `battery_regen_enabled`, with `battery_regen_cap_pct`)

# Vertical slice (phase 2): five-agent run

Gate: a new player clears a floor in 15 minutes without help. Agent logs: `docs/agents/`.
Contracts: `docs/contracts.md`.

## Agent 1: Lidar and sensor view
- [x] Camera framing: aim look-ahead, zoom-out while a pulse travels, physics interpolation
- [x] Adaptive camera, like the "Defender" twin-stick template Brian linked (agent/camera, 2026-12-15): critically damped follow, lead towards where you walk on top of the aim lean, nudge towards tagged threats, zoom out for tagged threats, a boss and open rooms, zoom in in corridors, kick and tiny shake on every shot, shake on a kill nearby, 60 degree pitch; every number a placeholder in `data/view.json camera_*`; `camera_mode: "fixed"` (or `user://settings.json "camera_mode"`) brings back the first camera (`test_camera_adaptive`)
- [x] Adaptive camera retuned to the Fab "Defender" screenshots (agent/camera-fab, 2026-12-15): 12 m away with a 59 degree (90 horizontal) lens, about 24 x 14 m in view; the mouse leans the view by 0.6 of the cursor's ground offset so the player and cursor sit either side of the middle, never past 60% of the half-screen; leads, kick and shake scaled to the closer view; sensor rings every 5 m (`docs/agents/camera-fab.md`, `test_camera_adaptive`)
- [x] Headless screenshot tool for camera comparisons: `tools/godot/camera_shot.gd` (scene, output, mode, aim, reveal, pulse)
- [ ] Playtest the adaptive camera's feel: distance (12 m now; 16 to 18 if too close), smooth time, lead lengths, zoom range, pitch (60 vs 65), kick size (Agent 1)
- [x] A "Camera: adaptive / fixed" choice in the pause menu, saved as `user://settings.json "camera_mode"` (GAME tab, switches at once)
- [x] Sensor HUD: range rings, heading marker, off-screen arrows
- [x] Last-seen ghosts
- [x] Focus beam
- [x] Colour-blind palette and blink rhythms
- [x] Ray-cost profile (three Drifters, two Decoys, Floodlight); peaks cut from about 6 ms to 2 ms (interleaved slots, ray budget)
- [x] Amber door points (group `door`)
- [x] Thin targets: stratified ray heights (Stalker at 20 m: 73% -> 100%)
- [x] Palette as a player setting: COLOURS row in the pause menu, saved in `user://settings.json` (`test_ui_palette`, agent/polish)
- [x] Per-character pulse rules (Ines Varga): range, density, lifetime, tag from the 2nd pulse

## Agent 2: Enemies and director
- [x] Enemy base class refactor (Drifter behaviour unchanged)
- [x] Stalker
- [x] Mimic
- [x] Listener
- [x] AI director (threat meter, spawns, surge, quiet stretch)
- [x] Horror tools: fake blip, distant sound
- [x] F3 debug overlay
- [x] Swarm enemy for the surge
- [x] Make `test_drifter` deterministic (Drifter on a pulse bin centre); one outline per pulse fixed
- [x] Drifter footsteps, growl cooldown, PulseTag label in the palette colour (hidden under the sensor HUD)
- [x] Own sounds for Stalker, Mimic, Listener, Swarm, and the Mimic reveal
- [x] Fewer bullets to kill, health by body size (Swarm one hit) (2026-12-15, user request)
- [x] Hearing muffled by walls, director sends fewer Drifters, slower surge (2026-12-15, user request)
- [x] Search then give up when the player hides (`SEARCHING`) (2026-12-15, user request)
- [x] Pack tactics for Drifters and Swarm: flank, cut off, weave, spacing (2026-12-15, user request)
- [ ] Playtest the new hearing, search and pack numbers (all placeholders)
- [x] Sponge: soaks up pulses and the sweep, shown by light, the focus beam and gunfire; director sends one late (`scenes/tests/test_enemy_sponge.tscn`) (2026-12-15)
- [ ] Sponge sounds: it reuses the Drifter voice pitched down (`enemies.json sponge.voice`); swap in its own
- [x] Sponge and flares: hand flares for every character show it (`test_player_hand_flares`, 2026-12-16)
- [x] Final-look models for every enemy and boss (Drifter, Stalker, Mimic, Listener, Swarm, Sponge, THE FOREMAN, THE HOST, THE ARRAY, THE DEEP) with idle, move, attack and death, built in Blender (`tools/blender/build_enemy_models.py`, our own CC0 work), saved as text scenes in `assets/models/enemies/` (agent/enemy-models, 2026-12-15)
- [x] Scans draw each enemy's model in its current pose instead of the capsule (`ModelShell`, `PulseTag.model_path`); `EnemyAnimator` plays the animation for the enemy's state; a kill leaves an `EnemyCorpse` that paints the body falling (`scenes/tests/test_enemy_models.tscn`)
- [ ] Playtest how the shaped shells read at a distance and in a pack; tune `data/enemy_models.json` (all placeholders) and `outline_points`
- [ ] Swap in third-party CC0 creature models if the playtest wants more detail (Quaternius, Kenney: their sites were unreachable from the cloud computer; see `docs/agents/enemy-models.md`)
- [ ] Hit reactions and a burrow animation for THE DEEP (the models have no flinch; the Deep's model stays standing while burrowed, unseen and unscanned)
- [ ] The death imprint ghost (`CombatFx._imprint`) still uses the capsule shell; `tag.body_points()` would give it the model's shape (agent/visuals owns the file)

## Agent 3: Player, combat and audio
- [x] WARDEN-7 heat
- [x] Overclock
- [x] Loud footsteps
- [x] Hit feedback: damage direction, hit-stop, shake, dodge
- [x] Audio: footsteps, threat-driven music drone, enemy voices
- [x] Pause menu and settings
- [x] Ines Varga stub
- [x] Ines Varga's full kit (survey beacon x2, quiet nail gun, silent steps, pulse rules)
- [x] Ines Varga's Meshy model with the shared clip set (Walk_Back, strafes, Stairs_Down, Hit_Flinch, Beacon_Drop baked in Blender by `tools/blender/ines_anims.py`) and the Meshy nail gun (`test_model_ines_skinned`)
- [ ] Ines: tune her nail-gun hold and baked clips in play (strafe and stairs are procedural first passes); give Crouch a state or drop it
- [x] Sgt. Okafor (placeholder kit): pump shotgun (pellets), motion tracker in place of the lidar, Flare gun (`test_player_okafor`, 2026-12-15)
- [x] Subject 9 (placeholder kit): bolt pistol, echolocation (gunshots are pulses), Scream (stun), heartbeat at low health (`test_player_subject_9`, 2026-12-15)
- [x] Character unlocks as data rules, saved; the hub skips locked characters; dog tags on Pump halls 2 (`test_character_unlocks`, 2026-12-15)
- [ ] Turn `characters.json _unlock_all_for_playtest` off once the unlocks should hold (it keeps all four open for the playtest)
- [x] Okafor's body beside his dog tags (`OkaforBody`, dark to the camera, solid to the lidar; `test_weapon_models`, agent/weapon-models)
- [ ] A hub line for a locked character (the hub agent's screen; the close-up already shows a locked character as a silhouette)
- [ ] Sounds for the new hooks: `audio.json motion_tracker_ping_sound`, `heartbeat_sound`, `ability_flare_gun_sound`, `ability_scream_sound` (audio agent)
- [ ] Playtest Okafor and Subject 9: every number in their `characters.json` and `weapons.json` entries is a placeholder
- [x] Music kept across scene changes: the `Music` autoload (room tone on the Ambience bus: done in the horror sound pass) (`test_audio_music`, 2026-12-15)
- [x] Horror sound pass: bus reverb, deep echoing scan ping, wet footsteps with variations, room tone, 3D drips and groans, everything darker (`test_audio_horror`)
- [ ] Listen on headphones and speakers and tune `data/audio.json` (bus_effects, groan_*, drip_*, footstep volumes)
- [ ] Swap in CC0/CC-BY recordings where they beat the synthesized ones (footsteps, groans); sound libraries weren't reachable from the build machine

## Character, weapon and scanner models (agent/weapon-models)
- [x] Models for the four characters (WARDEN-7 with orange lights and a lidar puck, Ines Varga with a handheld scanner, Sgt. Okafor with a wrist motion tracker, Subject 9), built in Blender (`tools/build_models.sh`), as text scenes in `assets/models/`
- [x] Models for the four weapons (assault rifle, nail gun, pump shotgun, bolt pistol) with muzzle, grips, magazine, flash and the shotgun's pump
- [x] The player shows as the character's model holding its weapon, seen from the top-down camera: IK arms, idle, walk, aim, fire (kick, flash, pump), reload (magazine out and in), equip, pulse spin, death; the tracer leaves the muzzle (`PlayerAvatar`, `test_weapon_models`)
- [x] Character select close-up in the hub, turning, silhouette when locked (the model in `HubLookPreview`)
- [x] Outfits and weapon skins on the models (`CharacterRig.wear_look`, paint materials per model in `data/models.json`)
- [ ] Playtest the look from the game camera: every number in `data/models.json` is a placeholder (hold height, twist, kick, reload timing, lamp)
- [ ] Real art pass on the models (they are block-outs with bevels; under 1,500 triangles each)
- [ ] Hit and hurt reactions on the model (a flinch on `player_damaged`), a dodge roll pose, and the stairs descent pose
- [ ] Weapon swap animation once weapons can be swapped in a run (`Gun.weapon_changed` already plays the equip)

## Agent 4: Levels and assets
- [x] Modular kit on a 2 m grid
- [x] Room scenes with sockets, spawns, navigation
- [x] Pump halls floor 1 (objective, safe room, locked exit, pickups)
- [x] Generator notes (`docs/agents/4-levels.md`)
- [x] Floors 2 and 3 of the Pump halls (find a keycard; extract a log)
- [x] Floor to floor in a run: 01 -> 02 -> 03, then the act is cleared
- [x] Acts 2 to 4 placeholder floors: Crew quarters, Survey labs, The cavern, 3 floors each from the room kit (`tools/gen_acts_2_4.py`, `test_level_<floor>`)
- [x] A run goes act to act: Pump halls 03 -> the boss floor -> Crew quarters 01 ... -> Cavern 03, then RUN CLEARED (`test_run_floor`)
- [x] Per-act difficulty step: enemy health and speed, director pressure and cap from `data/levels.json acts` through `ActRules` (`test_run_acts`)
- [x] Boss stubs for Acts 2 to 4: the act's last floor has a BossArena and a "hold E to skip" stub objective
- [x] Run scenes that start at each act: `run_crew_quarters_01`, `run_survey_labs_01`, `run_cavern_01`
- [x] Real bosses for Acts 2 to 4 (placeholders): THE HOST (crew_quarters_03: lash, blink, summons Drifters; only the focus beam exposes it), THE ARRAY (survey_labs_03: sweeping beam, bullet nova, answers pulses, summons a swarm; only a pulse exposes it), THE DEEP (cavern_03: burrows, erupts, pools, nova, summons); `test_boss_act2/3/4` (agent/bosses-2-4)
- [x] Every boss floor has a locked exit and stairs down: the boss's death opens the exit and the descent into the next act plays like any floor (the run's last floor still ends on the boss's death)
- [x] Act-cleared screen between acts (`ActClearedScreen`): a banner on the boss's death and a card on the stairs into the next act; `test_act_cleared_screen`
- [x] Loadout screen between acts (`LoadoutScreen`, agent/act-loadout): character portrait and stats, unique kit, permanent upgrades (story, hub rooms, perks), the run's upgrades in 5 slots with levels and the empty ones; CONTINUE TO ACT N or SAVE AND RETURN TO HUB (`test_run_loadout`)
- [x] Paused runs: the save between acts (`RunSave`, `GameState.pause_run`), RESUME RUN in the hub, the run picks up on the next act's first floor with everything kept (`test_run_loadout_save`)
- [ ] Loadout screen art: real portraits per character (today a dotted silhouette), the shared UI theme (agent/ui-art), sounds for open and choose
- [ ] Pause and save in the middle of a floor too (today only between acts)
- [x] Run scenes that start on each boss floor: `run_crew_quarters_03`, `run_survey_labs_03`, `run_cavern_03`
- [ ] Tune and redesign the Acts 2 to 4 bosses after a playtest: names, looks, attacks, numbers and act-screen lines are placeholders
- [ ] Boss sounds for the new attacks: `sound_cue` fires lash, blink, summon, nova, beam, burrow, erupt and pools (and `_windup` for each); the act screen fires `act_cleared` and `act_next` (audio agent)
- [ ] The Deep's burrow hides it from the lidar too (no points while under, only its trail); check the trail reads well
- [ ] Act names, objectives, wording and difficulty numbers for Acts 2 to 4 are placeholders (marked `placeholder: true`)
- [x] The cavern uses the station room kit; it needs organic rooms: five rock-lined cave rooms (`cave_small`, `cave_medium`, `cave_large`, `cave_corridor`, `cave_junction`, `tools/gen_rooms.py`), sealed sockets use `kit_rock_wall`, `cave_large` has a ledge with a ramp; all three cavern floors use them (`test_level_rooms`, agent/levels-camera, placeholders)
- [x] Endings after Act 4: a choice at the core (two open, a locked third), placeholder lines, then the run ends as cleared with credit (`test_run_ending`, agent/endings-heat)
- [x] Heat levels 0 to 5, picked in the hub with up / down, placeholder modifiers in `data/heat.json` (`test_core_heat`, agent/endings-heat)
- [ ] Write the endings (lines, the third ending and its real unlock) and the real heat list; all placeholder
- [ ] Ending art or a scene at the core instead of a text screen
- [x] The hub rework places the heat selector (the heat row in the hub dock, Z / X, LT / RT or the arrows; hub redesign 2026-12-15)
- [x] Point cloud on a floor change: the old floor's points fade out in the shader (`PointCloud.fade_out_before`), no clear() needed
- [x] Stairs between floors: stairwell rooms, floors 01-03 end at a down staircase and 02-03 begin at arrival stairs (`test_level_rooms`, `test_level_floor`)
- [x] The descent: next floor stacked below, the player walks down (step bob, lean), stairwells painted, old floor fades and is freed, then `floor_entered` (`test_run_floor`)
- [x] HUD objective line: the floor's objective on screen, with a minimap and objective marker (Agent 7, `test_hud_minimap`)
- [x] On-screen marker for live survey beacons: diamond and seconds left, edge arrow when off screen (`test_hud_beacon_marker`, agent/polish)
- [x] Upgrade pick between floors: every 2 to 5 cleared floors, cap of 5 (Agent 8, `test_upgrades_run`)
- [x] Safe room between floors (`SafeRoomRest`, `data/safe_room.json`: lights the room, rests you, hosts the pick; placeholder, `test_upgrades_safe_room`)
- [x] Blender export pipeline scripts and import hook (checked end to end with Blender 5.3.1)
- [x] Model the generator and water tank over the block-outs (`tools/blender/build_pump_hall_props.py`, Blender 5.3.1 as the `bpy` module): more detailed colliders for the pulse (tank on legs with a ladder, stepped generator with radiator fan, alternator and fuel tank), placeholder Blender models drawn by the kit pieces as text meshes in `assets/models/props/` (agent/props-flakes)
- [x] Meshy generator pilot, shape only: `kit_generator` draws the Meshy model (`assets/models/props/meshy/prop_generator_meshy.glb` through `tools/model_swaps.json`); colliders unchanged (agent/world-art, 2026-12-16)
- [x] Look at the generator pilot and decide whether the other kit props get Meshy shapes too (Brian: yes, 13 models)
- [x] Meshy shapes for the other kit props: `boulder`, `stalagmite`, `bunk`, `lockers`, `table`, `lab_bench`, `server_racks`, `lidar_rig`, `water_tank`, `pump`, `crew_body`, each `assets/models/props/meshy/prop_<piece>_meshy.glb` through `tools/model_swaps.json`, at most 2,000 tris, inside its colliders; `specimen_tank` skipped (placed nowhere) (agent/world-art, 2026-12-16)
- [x] Kit pieces and dressing for the two body variants: `kit_crew_body_quarters`, `kit_crew_body_survey` (same collider as `crew_body`), each act's body from `data/levels.json dressing.bodies`; `test_level_dressing` checks every floor's bodies are its act's (agent/world-art, 2026-12-16)
- [x] Logs on a rare crew body: `"body:<piece>"` logs in `data/story.json` (6 placeholder drafts), `BodyLogTracker` puts one beside a body (chance 0.1, at most 1 a run, `body_logs`), taking it finds the log for the hub; `test_story_body_logs` (agent/world-art, 2026-12-16)
- [ ] Write the real body log text and crew names (all six body logs are `[PLACEHOLDER]` drafts)
- [x] Cavern floors place crew bodies: body slots against cave walls in the hand-dressed templates (small rooms, corridor alcoves, large rooms), each cavern floor gets its two, all three body pieces in turn; `test_level_dressing` checks the cave floors place a body (agent/world-art, 2026-12-17)
- [ ] Story snapshots for the bodies (`docs/07-story-world.md`: "last moments show as frozen scan snapshots") are still unbuilt
- [ ] Lit-view check of the new Meshy props in game (the pilot's shot script is not in the repo); some read small inside their colliders: lockers 1.29 m tall of 2.0, water tank 1.9 m wide of 3.6, lidar rig 0.97 m tall of 1.63
- [x] Remake the Mimic: now Brian's Meshy vending machine spider, 15 clips keyed by `tools/blender/mimic_vending_anims.py`, disguise prop swap in `EnemyAnimator`, `test_mimic_animation` (claude/project-thread-yozqg3, 2026-12-18)
- [ ] Playtest the vending machine Mimic in game (reveal timing, read from above, the disguise prop next to other props)
- [x] Placeholder props for Acts 2 to 4 in the kit, modelled the same way: `lockers`, `bunk` (crew quarters), `lab_bench`, `server_racks` (survey labs), `boulder` (two of the cave rooms' rock hulls), `stalagmite` (cavern); checked in `test_level_kit` (agent/props-flakes)
- [x] Five more kit props the docs call for, modelled in Blender: `pump` (pump halls), `table` (crew mess), `crew_body` (a placeholder body, no story snapshot yet), `lidar_rig` (survey team's rig, labs and caves), `specimen_tank` (survey labs) (agent/props-flakes)
- [x] Dress every act's rooms (`tools/gen_dressing.py`, called by every floor generator): each act's props on its floors, against walls or free-standing, at most two crew bodies a floor, a lane (1.8 m) clear round everything, never in front of a door or a spawn, never hiding another prop from the pulse; stairwells, safe rooms and the boss room left bare. `test_level_dressing` checks every floor: props per room, every prop hit by a pulse ray, every spawn reachable (agent/props-flakes)
- [ ] Crew bodies as story props: the bodies of `docs/07-story-world.md` (what a scan of them reveals) aren't built; the placed bodies are only shapes for the pulse
- [x] Hand-dress the cave rooms and corridors: authored placement variants per cave room kind (`data/levels.json dressing.cave.templates`), rock clusters on the boulders, stalagmites at walls and corners, survey rigs, a body slot; corridor alcoves (`dressing.cave.alcoves`) leave out lining rocks so a piece fits with the 1.8 m lane; every cave room meets `dressing.cave.min_props` (`test_level_dressing`, shots `docs/playtest/world-art/cave_dressing_ledge_*.png`; agent/world-art, 2026-12-17)
- [ ] Cave mediums and junctions take only rock clusters on their boulders (station crates, barrels, spawns and pickups fill every corner and the 1.8 m lane rules out the walls); tune the templates by eye in the playtest, or move a leftover crate or pickup if a medium wants a wall piece or a body
- [ ] Corridor alcoves are bare kit wall behind the placed piece (the lining rocks are left out over two cells); check in the playtest that they don't read as a flat station wall in the scan
- [ ] Replace the placeholder prop models with real art (all eight in `assets/models/props/` are block-outs with bevels and a few details)
- [ ] CC0 lit-moment art test (pick Kenney Factory Kit): the cloud can't reach kenney.nl, Poly Haven or Blender's site, so the download needs Brian's PC; the list is in `docs/agents/props-flakes.md`. Folders with steps are ready (`assets/models/kenney_factory/`, `assets/models/quaternius_scifi/`, `assets/textures/diamond_plate/`), and `tools/glb_to_mesh.gd --swaps tools/model_swaps.json` fits a downloaded `.glb` to a kit piece in place of its Blender model
  - [x] Downloaded and imported: Kenney Factory Kit (9 pieces) and ambientCG Diamond Plate 001 (2026-12-15). Quaternius MegaKit skipped (itch.io checkout only).
  - [ ] Place the pieces in a lit-moment test room and note matches and gaps in `docs/agents/4-levels.md`
- [x] `test_level_kit` deterministic (pieces on pulse bin centres)

## Agent 5: Integration
- [x] `docs/contracts.md`, slice signals, F3 action, audio buses
- [x] Windows export preset with `data/*.json`; hub character select
- [x] Build the `.exe` (`builds/windows/Xeno.exe`, git-ignored; templates 4.8.stable installed)
- [x] Run scene loads floor 1 with the director, new enemies, WARDEN-7 and the sensor HUD; 30 s headless run test
- [x] Stress test and floor-1 surge performance after big merges (`docs/bench-floor-surge-latest.md`)
- [x] `docs/playtest-plan.md`
- [ ] Run the playtest sessions (phase 1 gate first)

## Agent 8: Power-ups and upgrades
- [x] Pick a new upgrade or raise one every 2 to 5 cleared floors, at most 5 held (`data/mods.json`)
- [x] Story upgrades: free, kept between runs, don't count towards the 5; floor 1 grants the auto scanner
- [x] Built upgrades: auto scanner, longer range, faster wave, quick recharge, long memory, wide sweep, echo (3 levels each)
- [x] Build ricochet, heatmap and ghost trail (placeholder levels in `mods.json`; `test_upgrades_new_mods`)
- [x] HUD list of held upgrades and their levels (`UpgradeListHud`, `mods.json` `hud_list`; placeholder layout)
- [x] More story grants after floor 1 (placeholder beats: Pump halls boss gives ghost trail, Crew quarters 3 heatmap, Survey labs 3 ricochet)
- [x] Animated 3-card pick: cards deal in face down, flip, lift and glow on hover or focus, rare ones shine, prototype ones shed points, the chosen card flies to the HUD list (`UpgradeCard`, `mods.json cards`; `test_upgrades_cards`, agent/upgrade-cards, 2026-12-15)
- [x] Stat-boost upgrades: hollow points (+15% damage), quick hands (reload), hair trigger (fire rate), focused lens (+10% pulse and sweep range), light feet (move speed), plated suit (max health), dead eye (prototype damage); rarities common / rare / prototype weight the offers (`mods.json rarities`, placeholders)
- [ ] Playtest the card animation timings and rarity weights (`mods.json cards`, `rarities`; all placeholders)
- [ ] Card sounds reuse existing effects (`mods.json cards.sounds`); give them their own deal / flip / pick sounds when the audio lands
- [ ] Replace the placeholder story grant beats and choices with real ones (`mods.json` `story.grants`)
- [ ] Dress and light the safe room properly (it reuses the generator's plain safe room)
- [ ] Decide battery regen vs pickups only (see `open-questions.md`)
- [ ] Playtest every upgrade value; all placeholders

## Found during the slice (cross-agent)
- [x] Floor grid colours follow the palette: `view.json grid_line_color`, `grid_major_line_color` per palette (`test_ui_palette`, agent/polish)
- [x] Room-entered hook: `RoomTracker` emits `Events.room_entered`; a first visit to a room (not corridors, junctions or stairwells) calls `Abilities.reset_recharge()`; `ability_recharge_s` is gone (`test_level_room_tracker`, agent/polish)
- [ ] Playtest "once per room": which room kinds recharge (`data/levels.json rooms.recharge_on_entry`, placeholder)
- [x] Music survives scene changes and plays in the hub: the `Music` autoload plays it; `MusicDirector` on the player only sets the threat layers (`test_audio_music`, `test_player_audio`, 2026-12-15)
- [x] Music for every scene: title, hub, 4 acts, 4 bosses, loadout, ending, run over; 29 seamless Ogg stems from `tools/gen_music.py`, crossfades, ducking under the pulse (`data/music.json`, `test_audio_music`, 2026-12-15)
- [ ] Listen to the music in a real run and tune `data/music.json` levels (see `open-questions.md`, Music)
- [ ] Remove the old `assets/audio/music/music_*.wav` loops and their code in `tools/gen_sfx.py` / `tools/gen_horror_sfx.py` once the new music is kept (nothing loads them now)
- [ ] Load the next cue's stems ahead (a short stall is possible when a cue first loads; not seen in tests)
- [x] Raised floors: the pulse assumes flat floors, so the kit's ramp is unused (Agents 1 and 4). Rays now climb tilted floors and ray heights are measured from the ground under the player (`data/pulse.json ground_*`, `test_lidar_ramp`, agent/levels-camera)
- [x] Raised floors, left over: rays drop back down off a ledge or down a ramp (raised ground looks down, `ground_drop_*`), the ledge top and the ramp carry their own floor grid, and the passive sweep and focus beam follow the ground too (`GroundRay`, `test_lidar_ramp`, agent/levels-camera)
- [ ] Raised floors: a high ray still passes over a low ramp and keeps its height from the floor below (fine for a 0.5 m ledge; check taller ledges in a playtest)
- [x] Cave doorways: `kit_rock_doorway` (the station doorway's walls and lintel, rocks in place of the jambs) in every cave room's socket (`test_level_rooms`)
- [x] A boss joins group `boss` (and exposes `dead` or leaves the tree when killed) so the minimap and line switch to "KILL THE BOSS" (Agents 2 and 7; done by Agent 9, 2026-12-15)
- [x] Act 1 boss (placeholder): THE FOREMAN on its own floor after Pump halls 3 (`pump_halls_boss`), slam / charge / spit, armour that a scan exposes, phase 2, health bar, ACT CLEARED on its death; `test_boss_fight` (Agent 9)
- [ ] Boss sounds: hook `Boss.sound_cue(cue, position)` to real sounds and music (audio agent)
- [ ] A lit or set-dressed boss arena, if the playtest wants one (Agent 4)
- [ ] Tune and redesign the boss after a playtest: every number, name and attack is a placeholder (Agent 9)
- [ ] Last-seen ghosts on the minimap, if playtests want them (Agents 1 and 7)
- [ ] Playtest the minimap radius (24 m), size (220 px) and dot size; all placeholders (Agent 7)
- [ ] Playtest the descent: `data/run.json floor_transition` (5 s walk, 2 s fade, bob, lean) are all placeholders
- [ ] Old stairs paint and sweep dots of the old floor painted during the descent outlive it by a few seconds; check they read well
- [ ] `live_count()` still counts faded-out points until they expire (debug HUD only)
- [x] **Flaky on Linux:** `test_drifter` "the pulse draws its whole body once": a late jitter ray from the same pulse drew a second outline; fixed in `PulseTag` (2026-12-15)
- [x] **Flaky:** `test_run_floor` (a random upgrade pick paused the descent) and `test_level_rooms` (the navigation map joined a room late under load); fixed in the tests (2026-12-15)
- [x] **Rare exit leak** ("ObjectDB instances leaked at exit"): a Drifter could start a new moan while `XenoTestScene._stop_audio` drained; it now disables the tree first (agent/endings-heat). This was the last `test_drifter` flake
- [ ] **Rare engine crash at quit** (about 1 run in 500 under 8 runs at once, never seen in a normal suite run): "The caller thread can't call the function `propagate_notification()` on /root", then signal 11, exit 134. All checks have passed by then, and it also hits a run whose scene failed to load, so it is Godot 4.8's shutdown, not a test. Rerun the scene; report upstream if it shows up more (agent/endings-heat)
- [x] **`test_grey_box` under load:** "the navigation mesh links room A to room B (0 path points)" (12 of 48 runs at 12 at once): the region and the map synced on worker threads after the test's settle frames. The test now syncs its own region and map on the main thread; 156 of 156 runs pass (agent/props-flakes, 2026-12-15)

## UI art (agent/ui-art)
- [x] Shared UI theme from `data/ui.json`, own CC0 font, logo and icon; palettes recolour every screen (`test_ui_theme`, 2026-12-15)
- [x] In-run HUD: hull, heat or battery bars, ammo plate, power-ups, upgrade list, minimap frame, hit arrows, beacon markers, boss bar, death screen
- [x] Title screen with animated logo, START / SETTINGS / QUIT; main scene; hub Esc returns to it (`test_ui_title`)
- [x] Pause menu restyle on a shared `SettingsPanel`
- [x] Upgrade pick cards and story banner, act-cleared, ending and run summary screens (`EndScreenKit`, `data/screens.json`)
- [ ] Remove HUD colour keys nothing reads now: `view.json health_bar_color`, `health_bar_low_color`; `feedback.json heat_bar_color`, `heat_bar_hot_color`, `overheat_color`, `damage_indicator_color`; `mods.json hud_list.color`, `hud_list.font_size`; the boss bar colour keys in `enemies.json` (owners' call)
- [x] Hub screens through the theme (agent/menu-art, 2026-12-15)
- [ ] Title subtitle "LIDAR ROGUELIKE SHOOTER" is a placeholder (`data/title.json`)
- [ ] Playtest every HUD size and position (`data/hud.json layout`, `look`); all placeholders

## Final look (2026-12-15, agent/visuals)

- [x] Point-cloud look: fresh-dot flash, glow gain (enemies brighter), depth bias so dots sit on surfaces (`data/view.json`)
- [x] Post-processing: grade, vignette, grain, scanlines, hit split and glitch, EMP glitch, low-health pulse (`data/fx.json post`)
- [x] Glow and volumetric fog on each floor's environment (`fx.json environment`)
- [x] Lit moments: flares, Floodlight, safe room and gunfire show the real room in light (`fx.json lit`)
- [x] Scan wave-front rings; muzzle flash, hit sparks, death burst and ring, death imprint, boss-death shake (`fx.json wave_front`, `combat`)
- [x] `test_fx_visuals`
- [ ] Look at it on a real screen: every `fx.json` number is a placeholder (grain, scanlines, glow, fog, light colours)
- [ ] Profile lit moments in a busy room on a normal gaming PC (`lit.max_reveal_meshes` caps copies at 220)
- [ ] Real textures for lit surfaces once the prop and model agents land (the shader uses an albedo texture when a mesh has one)
- [x] A settings toggle or strength slider for post-processing: FILM GRAIN and SCREEN EFFECTS sliders (ACCESS tab)
- [ ] The new 3-card upgrade pick (`upgrade_pick.gd`, `upgrade_card.gd`) keeps its own colours from `mods.json cards.colors`; move them onto `UiTheme` so the colour-blind palettes recolour it (agent/upgrade-cards or ui-art)

## Defender research (2026-12-15, agent/fab-research)

- [x] Research the Fab "Defender" template (docs, forum, roadmap, videos): `docs/references/defender-fab.md`
- [x] Camera zones: boss room, safe room, corridor and hand-placed `CameraZone`, with blends (`view.json camera_zones`, `test_camera_zones`)
- [x] Slow-motion death cam (`view.json death_cam`, `test_camera_death`)
- [ ] Decide on gamepad aim assist (docs/open-questions.md)
- [ ] Look at the zone and death cam numbers on a real screen (all placeholders)
- [ ] Settings toggles for camera zones and the death cam (DEATH CAM done on the GAME tab; camera zones still `view.json` only)
- [ ] Playtest the 12 m camera against a 16 to 18 m middle ground

## Cel-shaded lit layer and close light (2026-12-15, agent/toon-light)

- [x] Art style written up: cel-shaded lit layer beside the lidar look (`docs/08-art-audio.md`)
- [x] Toon lit copies: three bands, rim, wet-flesh highlight, hatching, grunge, ink outlines (`shaders/lit_reveal_toon.gdshader`, `fx.json toon`)
- [x] Toon character rigs: built-in toon shading, rim, ink outline (`ToonStyle.toonify_meshes`)
- [x] Avatar lamp moved to render layer 3 so it no longer lights the lit copies
- [x] The player's close light with floor pool and flicker (`PlayerLight`, `fx.json lit.player`)
- [x] `test_fx_toon` (keys: U frees the drifters)
- [ ] Look at the bands, outlines and close light on a real screen; every `toon` and `lit.player` number is a placeholder
- [ ] Decide the close light's noise and battery rules (open-questions.md)
- [ ] A toon toggle in the settings menu (menu agent; reads `fx.json toon.enabled` today)
- [ ] Hand-painted textures and smooth-normal exports for the cel look (asset agents)

## Menu art: grungy horror + code rain (2026-12-15, agent/menu-art)

- [x] Rusted frames with slime drips, plates, hazard-striped action plates, code rain, derelict room (`data/ui.json grunge`, `shaders/ui_*.gdshader`)
- [x] Glitch logo (glow, ghost copies, scan rows, tears) on title and hub (`UiLogo`, `data/title.json logo`)
- [x] Hub in the reference layout, character in a glass capsule (`data/hub.json ui`, `data/shop.json preview.capsule`)
- [x] Loadout slots, upgrade cards and their Skip button, pause, act cleared, endings, death and summary in the grunge style
- [x] `test_ui_grunge`; screenshot tools `tools/godot/ui_shot.gd` and `ui_gallery.tscn`; reference and shots in `docs/references/`
- [x] Fixed: changing the palette with the hub open recursed forever (theme rebuild)
- [ ] Look at it on a real screen: every `grunge`, `logo` and `capsule` number is a placeholder
- [ ] Upgrade card faces still use `mods.json cards.colors`, not the theme palettes
- [ ] The capsule model has no ink outline (see decisions.md); find why the outline pass blanks it in a see-through viewport
- [ ] Painted textures if the procedural rust reads too clean next to the reference

## WARDEN-7 Meshy model in game (2026-12-15, agent/meshy-warden)

- [x] WARDEN-7 drawn with the skinned Meshy model in runs, the hub capsule and character select (`CharacterRig` skinned mode, `data/models.json characters.warden_7.skinned`)
- [x] Idle_02 / Walking / Running mapped to idle, walk and run; torso twist and arm IK onto the weapon (`SkinnedPose`); code-driven death
- [x] Same scale, facing, layers, lamp and cel look as the rigid model; outline width fixed for scaled models
- [x] Rigid model kept as the fallback (`use_skinned` false)
- [x] Textures limited to 1024 px on import
- [x] `test_model_skinned`; `test_weapon_models` covers both kinds of model
- [ ] Look at it on a real screen: every `skinned` number is a placeholder (clip speeds, twist, palm, metallic, tint mix)
- [x] The Meshy assault rifle held in his hands (and in the hub, character select, loadout), scaled to 1.0 m, muzzle at the barrel; `use_meshy` false brings back the rigid rifle
- [x] Combat flash and gunshot light start at the held model's muzzle
- [ ] Lidar puck, fire/reload/death clips, outfit paint mask, strafe clips (open-questions.md)
- [x] Rifle: a removable magazine and a lower-poly version (open-questions.md); marker positions are placeholders — replaced 2026-12-15 by the code-built grey M16 (1,060 triangles, own magazine)

## WARDEN-7 holds the rifle properly (2026-12-15, agent/warden-grip)

- [x] Hands turned onto the grips: the right hand round the pistol grip, the left under the handguard (`SkinnedPose`, `grip_<side>_knuckles` / `grip_<side>_palm` in `data/models.json`)
- [x] Rifle stance for the skinned model (`skinned.mount_raise_m`, `skinned.grip_forward_m`): level at the upper chest, stock by the right shoulder, barrel forward over the gun line
- [x] Hub capsule turns about the middle of body and rifle (the muzzle no longer pokes through the glass) and no longer plays the walk while it turns (`CharacterRig.on_stand`)
- [x] `test_model_skinned`: barrel along his facing, hands turned and on the markers, no torso vertex inside the rifle in idle, walk and run
- [ ] Hands are fixed fists (the model has no finger bones); a grip pose would need finger bones from Meshy/Mixamo
- [ ] Look at the stance in a real run: the stance and hand numbers are placeholders
- [x] `test_upgrades_new_mods` fails 3 ghost-trail checks (trail stops after follow_s, second tagged enemy, freed enemy dropped) on main at 32a2475 too, before this change — fixed 2026-12-15: test scenes now switch to their own save in `_enter_tree()`, so the real save's story upgrades (auto scanner) no longer leak in

## WARDEN-7's rifle: one grey cel-shaded M16 (2026-12-15, Brian's request)

- [x] Rigid assault rifle rebuilt as an M16A2-style rifle in `tools/blender/build_character_models.py` (1,060 triangles, about 1.1 m; flat `m16_grey`, `m16_grey_dark`, `m16_black`; no textures), so the cel shading draws it
- [x] `weapons.assault_rifle.use_meshy` false: the Meshy rifle is off everywhere (game, hub, title); the file stays for later
- [x] Default weapon skin `ar_standard` is M16 grey (`#7a8086`), not hazard orange; the skin tints `m16_grey`
- [x] Hold: elbows tucked in (`skinned.elbow_pole`) and the right hand turned so his forearm stays clear of the stock (about 80 vertices through it before, under 10 touching now)
- [x] `test_model_skinned`: rifle length, muzzle, grey cel materials, default skin stays grey, stock clear of his arms in idle, walk and run
- [x] `tools/godot/rifle_shots.gd`: renders him with the rifle from six sides (xvfb-run, opengl3); shots in the project files folder `xeno-rifle/`
- [ ] Meshy "Armed" models and clips bake in their own small gun: don't use them; the game draws its own rifle
- [x] Meshy M16 swapped in through data (`wpn_m16_meshy.glb`, markers incl. `butt_m`); the rifle's materials are renamed so his outfit tint no longer paints it gold
- [x] Shouldered hold: stock at his right shoulder (`skinned.stock_from_shoulder_m`), own left-elbow hint; zero touching points in idle, walk, run and `Title_Idle` (`HoldClearance` mesh test, `tools/godot/hold_check.gd`); rules and numbers in `docs/weapon-hold.md`
- [ ] Brian: look at the hold in a real run and in the title on his PC

## Meshy AI workflow (2026-12-15, agent/meshy-setup)

Guide: `docs/meshy-workflow.md`. Skill: `meshy-import`.

- [x] `data/meshy.json`: budgets per prefix, the shared 24-bone rig, loop clips, Blender and API defaults
- [x] Import hook `scripts/models/meshy_import.gd` on `MeshyRules` (layer rule, looping clips, warnings)
- [x] Drop checker `tools/godot/meshy_check.gd` (works on files outside `res://`)
- [x] Blender helper `tools/blender/meshy_prepare.py`: clip merge on the shared rig, renames, decimate, texture shrink, static scale/origin; tested headless on scratch copies of WARDEN-7 and the rifle
- [x] `tools/meshy/apply_import_settings.py` and `tools/meshy/meshy_api.py` (REST v2, key from `MESHY_API_KEY`, `--dry-run`), offline tests in `tools/meshy/test_meshy_tools.py`
- [x] `assets/_incoming/` drop folder (git-ignored, `.gdignore`); key-file patterns in `.gitignore`
- [x] `test_model_meshy_import`
- [ ] User: set `MESHY_API_KEY` as a Windows user environment variable (only for the API route)
- [ ] User: decide on the optional installs (Meshy for Blender, Meshy for Godot, Meshy MCP for Claude Code, Meshy CLI)
- [ ] Try the API on a real task: does `meshy_api.py list --type rig` show the web app's WARDEN-7 rig? (decides whether clips can be made through the API)
- [ ] First new clips for WARDEN-7 (rifle-ready idle, strafes, walk back, hit, death) through `meshy_prepare.py`
- [x] `test_upgrades_new_mods` fails 3 ghost-trail checks on this branch and without its changes (from main at 32a2475; not touched here) — fixed 2026-12-15: test scenes now switch to their own save in `_enter_tree()`, so the real save's story upgrades (auto scanner) no longer leak in
- [ ] Run `apply_import_settings.py` on `char_warden_7_meshy.glb` and `wpn_assault_rifle_meshy.glb` when they are next reworked

## End-to-end playtest (2026-12-15, agent/e2e-playtest)

Report: `docs/playtest/report-2026-12-15.md`. Bot: `tools/playtest/e2e_bot.tscn`.

- [x] End-to-end bot that plays title, hub, every floor, bosses, save and resume, ending, death and summary
- [x] Fixed: ghost trail cast a freed enemy every frame (203,215 script errors in one run)
- [x] Fixed: kill drops raised script errors once a drop was picked up
- [x] Fixed: debug HUD covered the boss bar and the safe room message (now hidden, F3 shows it)
- [x] Fixed: black band over the grid at doorways inside the close light
- [x] **Boss ammo:** bosses outlasted the ammo a player can carry. Done Dec 15: starting ammo and ammo boxes doubled, and an ammo restock on boss floors (`BossAmmoRestock`, `data/drops.json boss_restock`, test `test_boss_ammo_restock`)
- [x] Act 1 boss softened (later first attack, longer wind-ups, less damage); still worth a human playtest
- [x] Boss bar shows ARMOURED / EXPOSED, pulses and counts the exposure down, plays a cue, and hints how to break the armour (`data/hud.json boss_bar`)
- [x] Okafor's tracker pings count as scans (summary line SCANS); his ping also exposes bosses, since he has no pulse or focus beam
- [x] Low-ammo warning: LOW AMMO blinks red with one magazine or less left in all, and a low click plays once (`data/weapons.json low_ammo`)
- [x] Fixed: a freed boss add made every later summon raise script errors (Acts 2 to 4)
- [ ] Acts 2 to 4 bosses kill fresh bot characters with the boss mostly above half: needs a human playtest (see open-questions.md)
- [ ] Enemy bodies can pin the player in a corridor (THE DEEP plus adds); decide on dodge-through or a wider arena
- [ ] Hide the safe room message when an upgrade pick opens over it
- [ ] Move the "0° FRONT" compass label clear of the range ring labels
- [ ] Keep code rain off the title's subtitle
- [ ] Cavern 01 beacon: bot stood on the spot but outside the interact area; check by hand
- [ ] Bot gets stuck on some Survey Labs and Cavern ramps (bot steering, not the game)
- [ ] Run the bot before each merge to main (god, seed 1, `max_floors=4`)

## Meshy remake plan (2026-12-15, agent/meshy-audit)

Plan: [meshy-remake-plan.md](meshy-remake-plan.md). Every visual asset the player sees, with a verdict.

- [x] Audit every visual asset the player sees; verdict, prompt, rig, clips and budget per Meshy candidate
- [ ] P0: land the skinned-character path and grip fix from `agent/meshy-warden` / `agent/warden-grip` on main, with the Meshy rifle
- [ ] P0: `ModelShell` shells for skinned enemies (`bake_mesh_from_current_skeleton_pose()`), or cut Meshy enemies into rigid parts
- [ ] P0: WARDEN-7 Meshy textures down to 2048 px; Meshy rifle remeshed to about 3,000 tris
- [ ] P0: decide whether lit props keep a Meshy model's texture (open-questions.md)
- [ ] P1 in Meshy: Ines Varga, Sgt. Okafor, Subject 9, Drifter, THE FOREMAN
- [ ] P2 in Meshy: nail gun, pump shotgun, bolt pistol, scanner, Stalker, Mimic with lockers, THE HOST, THE ARRAY, crate, barrel, crew body
- [ ] P3 in Meshy: Listener, THE DEEP, the other props, the pickups, the capsule plinth

## Art direction and Meshy prompts (2026-12-15, user request)

Style guide: [art-direction.md](art-direction.md). Prompts per model: [meshy-prompts/](meshy-prompts/README.md).

- [x] Style guide for every Meshy and Blender model (palette, silhouettes, shape language, acts, budgets, base prompt)
- [x] Prompt files with every animation clip for WARDEN-7, Ines, Okafor, Subject 9, Drifter, Stalker, Mimic, Listener and the four bosses
- [ ] Brian: generate Ines, Okafor and Subject 9 in Meshy from their prompt files
- [x] Play the extra clips when a model has them (Brian, Dec 15): strafes, walk back, Hit_Flinch, Death_Fall, Stairs_Down, Beacon_Drop, Scream (characters, `data/models.json skinned_extras`); flinch, wake and per-attack clips (enemies and bosses); test `test_anim_extras`
- [x] Finger bones for `char_` models and 2048 px character textures (Brian, Dec 15)
- [ ] Dodge: no dodge in the game, so `Dodge_Roll` plays nowhere (design first)
- [ ] Okafor's `Dead_Lying`: pose his body prop from the clip once his model exists

## Hub and title art pass (2026-12-15, user request)

- [x] Shared 3D lab room (`LabRoom`, `data/lab.json`) behind the hub and the title; test `test_lab_room`
- [x] Ink pass (`InkPost`): depth and normal lines, grime, vignette (Forward+)
- [x] Hex glass pod with hazard bands, posts, holo rings, glow; character stands in it in the hub
- [x] Heavier panel frames, corner drips, faint code behind panel glass
- [x] Bold condensed font (Xeno Block) for titles, headers and buttons; chunky glitch XENO logo
- [x] Meshy prompts for the lab props (`docs/meshy-prompts/lab-room.md`)
- [ ] Brian: generate the lab props in Meshy, pod and CRT first
- [ ] Body text is still the thin Xeno Sensor face; a clean bold sans for body text would match the reference better (open question)
- [ ] The pod's green glow tints the character; tune with the real Meshy pod (`data/lab.json pod`)
- [ ] Tune the lab look on a real screen (ink width, fog, grade) and check the title camera drift keeps WARDEN-7 clear of the logo

## 3D title scene (2026-12-15, user request)

Design: [title-scene.md](title-scene.md). Prompts: [meshy-prompts/title-scene.md](meshy-prompts/title-scene.md).

- [x] `TitleStage`: WARDEN-7 in a kit-built pump hall, lights, camera drift, lidar sweep and pulse, hidden Drifter as red points; test `test_ui_title_stage`
- [x] Menu on the left over a shade; logo flicker-in; focused button grows
- [x] Meshy pieces in: `Title_Idle` on WARDEN-7 (text-to-motion on an API rig of his 10k mesh, keys rescaled to his centimetre rig), turbine, tube light, beacon, and the Meshy Drifter baked mid-shamble for its red points (`assets/models/props/meshy/`)
- [x] A Meshy piece ignores `glow` and the brownout hide (only placeholders glow)
- [ ] Check `Title_Idle` by eye in the running title (head scan reads? feet planted? rifle IK fights the clip's arms?)
- [x] Meshy Drifter imported: `assets/models/enemies/enemy_drifter_meshy.glb` (Meshy Agent `zombie-enemy-animator-v3`: idle, move, attack, death, flinch, plus death_blast, move_original, attack_original); checked in `test_model_meshy_import` (agent/meshy-drifter)
- [x] Swap `scenes/enemies/drifter.tscn` to the Meshy Drifter (`enemy_drifter_meshy.tscn`); clips `move_original` and `attack`; fallback flag `data/enemy_models.json models.drifter.use_meshy`
- [x] Enemy lidar points land on the real model (skinned too) instead of the capsule; test `test_enemy_scan_shape`
- [x] Meshy Drifter's `death_blast` clip plays instead of death on 30% of kills (`data/enemy_models.json corpse.death_variants`)
- [x] Meshy Drifter strikes with `attack` or `attack_original` 50/50 (`data/enemy_models.json animator.clip_mix`)
- [ ] Check by eye that the slower `attack_original` swipe still lines up with the Drifter's hit (wind-up 0.7 s, clip 1.5 s)
- [ ] Swap the title Drifter to the full Meshy Drifter once the Meshy Agent finishes its enemy clips (P0.2: the red shell on a skinned mesh)
- [ ] WARDEN-7's rifle: a grey cel-shaded M16, built in Blender and attached in code by a cloud agent (user's call, Dec 15). The Meshy Agent armed packs (v2 review: 0.79 m rifle, forearms still clip in 12 of 13 clips) are dropped; no more Meshy credits on the gun
- [ ] Button hover and select sounds (after the horror audio lands)
- [ ] Tune the look on a real screen (light levels, point size, camera framing)

## Less green around the player (2026-12-15, user request)

- [x] Hide the radar wedge, the range rings and the heading ring (`view.json` flags; sweep and markers kept)
- [ ] Brian: decide on the pulse wave-front ring and the floor grid (`docs/open-questions.md`)

## Hub menu redesign (2026-12-15, Brian's plan from his claude.ai chat)

- [x] Phase 1 quick wins: no slime on panels, 600 px column, stats on one line, two-column rows (`test_core_hub`)
- [x] Phase 2: one terminal panel (`UiTerminalPanel`), 4 tabs BASE / UPGRADES / LOCKER / LOGS, START RUN dock with heat (`test_core_hub`, `test_shop_hub`)
- [x] Phase 3: mouse (hover, click, wheel), pad glyphs in the hint strip, row colour roles, NEW dots on tabs, press twice to spend 50+ data, try-on in LOCKER (`test_core_hub`)
- [x] Phase 4: panels flicker on, LOCKER eases the camera toward the pod, slime puddles and wall drips in the 3D lab (`LabSlime`, `data/lab.json slime`; `test_core_hub`)
- [x] V2 look from Brian's reference mockup: clean sans, stat chips with icons, row cards with icons, tab brackets, heat meter, START RUN key badge, key-cap hints; XENO logo kept as phase 4 (`test_core_hub`, `test_ui_grunge`)
- [ ] Hover and select sounds for the hub (no UI sounds exist yet; see open questions)
- [ ] Selection bar that slides between rows (left out of phase 4)
- [ ] Swap the slime placeholder meshes for Meshy puddle and drip models if Brian wants them

## Settings and quality of life (2026-12-15, Brian's task 1)

- [x] `Settings` autoload applies every setting at start and on each change; defaults and ranges in `data/settings.json`; saved to `user://settings.json` (`test_ui_settings`)
- [x] Tabbed settings panel (AUDIO, DISPLAY, GAME, CONTROLS, ACCESS) with RESET TAB, on the title and in the pause menu
- [x] Display: window mode (windowed, fullscreen, exclusive), VSYNC, FPS CAP, RENDER SCALE, BRIGHTNESS, SHOW FPS
- [x] Game: CAMERA, SHAKE, DEATH CAM, PAUSE UNFOCUSED; audio: MUTE UNFOCUSED
- [x] Controls: keyboard/mouse and gamepad rebinding for 14 actions (throw_flare added with hand flares) (swap on conflict, Esc or Start cancels), STICK DEADZONE
- [x] Access: COLOURS, UI SCALE, FILM GRAIN, SCREEN EFFECTS
- [x] Restyle after Brian's settings mockup: rusted frame without drips, icon tabs, segmented sliders, hatched KEYBOARD and GAMEPAD headers, green and amber binding boxes, chevron RESET TAB, striped BACK, key hint bar; A / D and LB / RB switch tabs (`UiSettingsLook`, look in `data/settings.json look`)
- [x] Second pass after Brian's mockup: biohazard and filled warning signs with tiny print in the top corners, rustier weathered frame with rust in the glass corners and corner bolts (`data/ui.json grunge.settings`)
- [x] Every other metal border wears the settings frame's rust (2026-12-16, Brian: "Make the rest of the metal borders ... like the border for the settings"): menu panels (loadout, act cleared card, ending, death summary) and slim plates (upgrade cards, loadout slots); the XENO logo keeps its riveted frame (`grunge.logo`), buttons and HUD plates unchanged (`test_ui_grunge`, `test_ui_title`)
- [ ] Brian: try window modes, VSYNC and brightness on the Windows PC (cloud tests can't change the window)
- [ ] Subtitles once the game has spoken lines (none today)
- [ ] Controller vibration setting once the game has rumble (none today)
- [ ] Aim assist slider if Brian wants aim assist (open question)
- [ ] Rebind the aim stick and the pause button (not offered: pause is the menu key; aim uses both stick axes)

## Enemy bodies stay until the next floor (2026-12-16, user request)

- [x] Bodies stay where they fell after the death clip, cleared on floor change (`EnemyCorpse`, `data/enemy_models.json corpse`)
- [x] Later pulses repaint a body in line of sight when the wave arrives; cap of 40 bodies, oldest first
- [x] Test scene `test_enemy_corpses`; screenshot tool `tools/godot/corpse_shot.gd`
- [ ] Check by eye in a real run that red bodies don't read as live enemies (see open questions)

## Hand flares (2026-12-16)

- [x] Hand flares: carried (1 at start, cap 3), F / D-pad down throw, arc, sodium light, Sponge reveal, HUD count, sounds (`test_player_hand_flares`)
- [ ] Tune flare numbers in play (`data/pickups.json flare`)
- [ ] A real flare model in place of the thin black stick (`scenes/pickups/flare.tscn`)
- [ ] Crafting flares from scrap once workbenches exist (open question)
- [x] Tactical pace: closer camera, slower walk with weight, sprint (Ctrl / L3, loud steps), aim-slow, tighter vignette (`test_player_gait`)
- [ ] Playtest the new pace: walk and sprint speeds, aim-slow, Stalker vs walk (`data/characters.json`)
- [x] Crosshair cursor after Brian's reference; aim line and green floor grid removed (`test_ui_crosshair`)
- [ ] Playtest the crosshair size (64 px) and the gamepad reticle distance (`data/ui.json crosshair`)
- [x] Crosshair turns (grey ring one way, yellow plates the other, centre still) and is see-through (`test_ui_crosshair`)
- [x] CROSSHAIR opacity slider on the settings ACCESS tab, default 85% (`test_ui_settings`, `test_ui_crosshair`)
- [ ] Playtest whether the HUD-drawn mouse crosshair feels behind the mouse; if it does, try pre-turned hardware cursor frames
- [x] CAMERA ZOOM setting (80% to 120%, default 100%) and keyboard sprint Shift / dodge C (`test_camera_zoom`)
- [ ] Playtest the zoom ends and the new sprint / dodge keys

## Kill and gun sounds (2026-12-17)

- [x] Three horror death cries per enemy type, three shots per character's gun, never the same twice running (`test_audio_combat_sfx`)
- [ ] Listen in a real run: kill and gun volumes against the music and footsteps (`data/weapons.json sound_volume_db`, `data/enemies.json death_volume_db`)
- [ ] Swap in CC0 recordings where they sound better (same file names), if a free library is reachable

## Foreman arena lock (2026-12-17)

- [x] The foreman sleeps until you enter his room; the room locks until he dies (`BossArena`, `test_boss_arena`)
- [ ] Playtest the arena lock: seal margin (2 m), wake delay (0.9 s), slam and open sounds (`data/levels.json boss_arena`)

## WARDEN-7 Mixamo movement (2026-12-17, Brian's clips)

- [x] Bake Brian's Mixamo clips onto WARDEN-7's rig, motion only (`data/mixamo.json`, `tools/mixamo/bake.sh`, `assets/models/characters/warden_7_mixamo.tres`, 433 KB)
- [x] `LocomotionTree`: 8-way walk and run blends at the clips' measured speeds, starts, stops, turn in place, lean, head lift, dodge, upper-body hits, deaths (`docs/mixamo-motion.md`)
- [x] Rifle stance on the title and the hub look preview (`data/title.json stage.warden.stand_clip`)
- [x] `test_foot_slide` (walk and sprint, 8 directions); `test_model_skinned` checks the tree and no rifle clipping
- [x] Match WARDEN-7's walk (2.0 m/s) and sprint (5.5 m/s) to the clips' own speeds, calibrated in game; `test_foot_slide` checks they stay within 10%
- [ ] Look at it in game: walk and sprint in 8 directions, starts and stops, turning on the spot, dodge, hits, deaths, title and hub stance
- [ ] Answer the Mixamo questions in `open-questions.md` (sprint vs enemies, Ines's speeds, run_fl slide, aim slow, walking death, death length, left forearm)
- [ ] Bake Mixamo clips for Ines, Okafor and Subject 9 when their rigs match

## Emote wheel (2026-12-17)

- [x] Bake Brian's six Mixamo dances to motion-only clips and retarget them onto WARDEN-7 (`tools/godot/emote_bake.gd`, `EmoteRetarget`)
- [x] Emote wheel after the reference picture, V / right stick click to open and close, click to pick, slightly see-through (`EmoteWheel`, `data/emotes.json`)
- [x] Play, loop and cancel the dances on WARDEN-7 (`EmotePlayer`); test `scenes/tests/test_emote_wheel.tscn`
- [x] Make the wheel a flat picture from the reference's own art (`tools/gen_emote_wheel_art.py`, `assets/ui/emote_wheel/`)
- [ ] Playtest the wheel in a real run: opacity, size, the dances' speed and whether walking off should blend out slower
- [x] Play the dances through WARDEN-7's `LocomotionTree` (its full-body act slot: `play_clip` / `stop_clip`)
- [ ] Decide: emotes in the hub too? Emotes for the other characters (their rigs need Mixamo bone names)?

## Admin menu (2026-12-18, Brian's request)

- [x] F8 admin menu with cheats, spawning, time, lights, camera, stats and saved defaults (`Admin`, `AdminMenu`, `data/admin.json`, `docs/admin-menu.md`)
- [x] Test scene `scenes/tests/test_admin_menu.tscn` (61 checks)
- [x] Screenshots in the project files folder `xeno-admin-menu/`
- [ ] Playtest it on Brian's PC at his screen size (panel width, font sizes, colours)
- [ ] Gamepad navigation of the menu (it is mouse only for now)
