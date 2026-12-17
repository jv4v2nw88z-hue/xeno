# Contracts: what every agent can rely on

Owned by Agent 5 (Integration). If you need a change here, write it under "Requests to Agent 5" in
your log. Anything in this file is on `main`; merge `main` into your branch to get it.

## Autoloads

| Name | Script | What |
| --- | --- | --- |
| `Data` | `scripts/core/data_loader.gd` | Tuning from `data/*.json`. `Data.num(file, "a.b")`, `integer`, `flag`, `text`, `color`, `floats`, `list`, `section`, `has_value`, `reload()`. A missing key is a `push_error`, never a silent default. |
| `Events` | `scripts/core/event_bus.gd` | Signal bus for anything that crosses systems (below). |
| `Music` | `scripts/audio/music.gd` | The game's music, kept across scene changes (`data/music.json`). `play(cue, fade_s)`, `stop()`, `play_if_idle(cue)`, `set_layers(gains)` / `release_layers()` (MusicDirector sets a run cue's stem gains), `cue`, `duck`, `current_deck()`, `audible_stems()`. Picks its own cue from the scene, `floor_entered`, a boss's `enemy_killed`, `loadout_opened` and `run_ended`; ducks under `pulse_emitted` and `tracker_pinged`. |
| `GameState` | `scripts/core/game_state.gd` | Run state (`run_state`, `is_in_run()`, `start_run()`, `begin_run()`, `end_run()`, `return_to_hub()`), meta save (`meta`, `user://meta.json`; key `story_upgrades` holds the story upgrade ids kept between runs), `debug_reveal`, `selected_character` (a key of `data/characters.json`, default `"warden_7"`). |

## Events signals

Existing (in the code before the vertical slice):

| Signal | Arguments | Emitted by |
| --- | --- | --- |
| `pulse_emitted` | `origin: Vector3, noise_radius: float, source: Node` | `PulseEmitter` (loud pulses) |
| `noise_made` | `origin: Vector3, radius: float, source: Node` | Gun, pulse, decoy, footsteps (`Footsteps`), dodge, objectives; anything enemies can hear (see **Noise and hearing** below) |
| `scan_started` | `origin: Vector3, source: Node` | Any scan wave, loud or silent (Floodlight) |
| `enemy_tagged` | `enemy: Node3D, distance: float` | A pulse touched an enemy |
| `enemy_killed` | `enemy: Node3D, position: Vector3` | Enemy, just before it is freed |
| `player_damaged` | `amount: float, health: float, source_position: Vector3` | `Player` |
| `player_healed` | `amount: float, health: float` | `Player` |
| `player_regen_started` | `total: float, rate: float` | `Player` (medkit) |
| `player_died` | `position: Vector3` | `Player` |
| `pickup_collected` | `pickup_id: String, amount: float, position: Vector3` | `Pickup` |
| `power_up_started` | `kind: String, seconds: float` | `PowerUps` |
| `power_up_ended` | `kind: String` | `PowerUps` |
| `emp_fired` | `origin: Vector3, radius: float, killed: int` | `PowerUps` |
| `emote_wheel_toggled` | `open: bool` | `EmoteWheel` (on the player; `EmoteWheel.is_open()` also tells) |
| `emote_started` | `id: String` (a `data/emotes.json` slot id) | `EmotePlayer` |
| `emote_ended` | `id: String` | `EmotePlayer` (finished, cancelled or replaced) |
| `decoy_landed` | `position: Vector3` | `Decoy` |
| `flare_thrown` | `from: Vector3, to: Vector3` | `HandFlares` |
| `flare_landed` | `position: Vector3` | `HandFlare` |
| `run_started` | none | `GameState.begin_run()` |
| `run_ended` | `summary: Dictionary` (run, time_s, kills, data, data_kept, data_banked, data_sources, logs_found, pulses, pickups, damage_taken, cleared, floors) | `GameState.end_run()` |
| `data_salvaged` | `amount: int, source: String` (`"kills"`, `"objectives"`, `"floors"`, `"act"`) | `GameState.add_data()` (new, hub agent) |
| `story_log_found` | `log_id: String` (a `data/story.json` log id, first time only) | `GameState` (new, hub agent) |
| `debug_reveal_changed` | `enabled: bool` | `GameState` (F1) |

Added for the vertical slice (declared now; the named agent emits them):

| Signal | Arguments | Emitter | Listeners |
| --- | --- | --- | --- |
| `threat_changed` | `level: float` (0..1) | Agent 2, director | Agent 3 music, Agent 2 overlay |
| `surge_started` | none | Agent 2, director | Agent 3 music |
| `surge_ended` | none | Agent 2, director | Agent 3 music |
| `fake_blip` | `position: Vector3` | Agent 2, director | Agent 1 sensor HUD |
| `heat_changed` | `value: float` (0..1 of the overheat threshold) | Agent 3, scanner heat | Agent 3 player HUD, Agent 1 sensor HUD (optional) |
| `objective_completed` | `id: String` (e.g. `"restore_power"`) | Agent 4, interact point | Agent 4 locked exit, Agent 2 director, Agent 5 run scene |
| `camera_shake_requested` | `strength: float` (0..1), `duration_s: float` | Agent 3 (hits, EMP) | Agent 1 camera, scaled by the player's shake setting |
| `floor_completed` | `floor_id: String` | Agent 4, `FloorLevel` (player reached the `ExitZone` after the objective) | Agent 5 run scene |
| `palette_changed` | `palette: String` (a `SensorPalette` name) | `SensorPalette.set_active()` (the pause menu's COLOURS row) | Anything that caches a palette colour (`SensorHud`). Materials registered with `SensorPalette.follow()` are recoloured without listening. |
| `room_entered` | `room: Node3D` (a `RoomModule`), `first_visit: bool` (first time on this floor) | `RoomTracker` (under the player's `Abilities`) | `Abilities` (once per room); anyone who wants room events (music, director) |
| `loadout_opened` | `cleared_act: int, next_floor_id: String` | `RunScene` (agent/act-loadout), the loadout screen between acts opened | Music (a quiet cue), anyone who pauses work between acts |
| `run_paused` | `next_floor_id: String` (where the saved run will pick up) | `GameState.pause_run()` (SAVE AND RETURN TO HUB) | Anything that must not treat it as a run end (`run_ended` is not sent) |
| `run_resumed` | `floor_id: String` | `RunScene._ready` after `RunSave.restore` (before `floor_entered`) | HUD, music |

Signals are past tense, declared with `@warning_ignore("unused_signal")`, emitted with `.emit()`.

## Physics and render layers

- Physics: **1 world, 2 player, 3 enemies, 4 pickups.** Every level collider is on layer 1.
- Render: **1 seen, 2 unseen.** Every black stand-in mesh (walls, props, pickups, enemy bodies) is on
  render layer 2 **only**. The game camera never draws layer 2, so nothing black can cover the point
  grid. The grey-box test checks this rule; extend it for every new piece.

## Groups

| Group | Who joins | Used by |
| --- | --- | --- |
| `player` | `Player` | Everyone who needs the player (`Player.GROUP`) |
| `enemy` | Every enemy | Pulse, sweep, gun, EMP, director |
| `disguised` | A Mimic while it is disguised (it **leaves** `enemy` at the same time) | Agent 2. Lidar and gun then treat it as world: white points, no blip, no tag, no damage. Nobody else needs to change. |
| `pulse_absorber` | A Sponge (it stays in `enemy` too) | `PulseEmitter` and `PassiveSweep`: a loud pulse's or the sweep's ray stops on it and writes no point; the pulse calls `on_pulse_absorbed` instead of `on_pulse_hit`. A silent scan (the Floodlight: light) and the focus beam treat it as a plain enemy. |
| `point_cloud` | `PointCloud` | Anything that writes points |
| `pulse_emitter` | `PulseEmitter` | HUDs, power-ups |
| `passive_sweep` | `PassiveSweep` | HUDs |
| `gun` | `Gun` | HUDs |
| `pickup` | `Pickup` | Pulse (amber points) |
| `scanner_power` | The player's scanner node, one at most: WARDEN-7's heat, Okafor's `MotionTracker` (`can_scan()` false: no pulse or beam), Subject 9's `Echolocation` (no battery) | Agent 1's `PulseEmitter` and `FocusBeam` (below) |
| `enemy_spawn` | `Marker3D` in rooms (Agent 4) | Agent 2's director |
| `pickup_spawn` | `Marker3D` in rooms (Agent 4) | Agent 4 floor layout, later the generator |
| `raised_ground` | Level bodies a scanner stands on above the floor: the kit ramp, a cave ledge (Agent 4) | `GroundRay` (pulse, passive sweep, focus beam): rays over them look down for lower ground |
| `door_socket` | `Marker3D` in rooms (Agent 4) | The future room-stitching generator |
| `safe_room` | The safe room's `SafeZone` `Area3D` (mask: player) (Agent 4) | Agent 2 director leaves it alone |
| `door` | `LockedExit` (Agent 4) | Agent 1 (amber accent) |
| `exit_zone` | `ExitZone` (Agent 4) | Floor completion |
| `interact_point` | `InteractPoint` (Agent 4) | Objectives |
| `objective_spot` | `Marker3D` where a floor's objective machine stands (Agent 4) | Floor layout |
| `room` | Every `RoomModule` | `RoomTracker` |
| `survey_beacon` | Each live `SurveyBeacon` | `SensorHud` (beacon markers) |

Find shared nodes by group, never by a hard-coded path.

## Hooks between systems (duck-typed; call only if `has_method`)

On enemies (Agent 2 implements, the caller owns the call site):

| Method | Called by | When |
| --- | --- | --- |
| `on_pulse_hit(world_pos: Vector3, origin: Vector3)` | `PulseEmitter` (Agent 1) | A pulse ray hit it |
| `on_pulse_hit_untagged(world_pos: Vector3, origin: Vector3)` | `PulseEmitter` (Agent 1) | A pulse hit it before that player's `tag_after_pulses`: react, don't tag |
| `on_pulse_absorbed(world_pos: Vector3, origin: Vector3)` | `PulseEmitter` (Agent 1) | A loud pulse ray stopped on a `pulse_absorber` (no point drawn) |
| `on_sweep_hit(origin: Vector3)` | `PassiveSweep` (Agent 1) | The sweep painted it |
| `on_focus_hit(world_pos: Vector3, origin: Vector3)` | `FocusBeam` (Agent 1, new) | The focus beam is on it (each tick) |
| `on_emp(origin: Vector3)` | `PowerUps` (Agent 3) | An EMP went off in range |
| `take_damage(amount: float, hit_pos: Vector3, from: Vector3)` | `Gun` (Agent 3) | A shot hit it |
| `on_stun(seconds: float) -> bool` | `Abilities` (Subject 9's Scream) | Stand still and think nothing for `seconds`, cancel a wind-up; false (no effect) for the dead and group `boss` |

**Character unlocks** (2026-12-15). `CharacterUnlocks` (static, `scripts/progression/`) answers
`is_unlocked(id)` from `characters.json <id>.unlock` and the save `user://character_unlocks.json`;
test scenes use a file of their own (`XenoTestScene`). The player's `CharacterUnlockTracker` child records,
while a run is running, `Events.enemy_killed` on a node in group `boss` and `Events.pickup_collected` of an
unlock item, and on `Events.floor_entered` puts an unfound unlock item on that floor's farthest empty
`pickup_spawn`. Pickups of kind `keepsake` do nothing but get collected.
Sound hooks (optional `data/audio.json` keys, for the audio side): `motion_tracker_ping_sound`,
`heartbeat_sound`, and the usual `ability_<kind>_sound` for `flare_gun` and `scream`.

**Noise and hearing** (2026-12-15, Agent 2, for the user's "enemies hear me from across the map").
`Events.noise_made` is the one hook for anything enemies can hear; no other signal or call is needed.
- **Emit:** `Events.noise_made.emit(origin, radius_m, source)` once per noisy event, at the spot it
  happened (the floor is fine; enemies lift the origin 0.5 m for the wall check). `radius_m` comes
  from data. `source` is the node that made it (the director rate-limits per source).
- **Footsteps:** the player's steps already go through `Footsteps` (`scripts/audio/footsteps.gd`):
  one `noise_made` per step at `characters.json <id>.footstep_noise_radius_m`, none for enemy
  presets. Whoever changes footstep **sounds** keeps that call and that data key; a sound playing
  is never a noise by itself, so new sounds (ambience, groans, echoes) must not emit `noise_made`.
- **Hearing (Agent 2):** an enemy hears a noise within `radius x <type>.hearing_radius_mult`, cut to
  `x <type>.hearing_occluded_mult` when a world collider (layer 1) is between the noise and its
  chest. `Enemy.can_hear(origin, radius) -> bool` answers that for any caller.
- **Losing the player:** an enemy that reaches a clue and finds nothing is in `Enemy.State.SEARCHING`
  for `<type>.search_s`, then `IDLE`. Music or audio may read `state` (no signal; poll at most per frame).

Every enemy also exposes `enemy_type: StringName` (`&"drifter"`, `&"stalker"`, `&"mimic"`,
`&"listener"`, `&"swarm"`, `&"sponge"`) and `display_name: String`. The focus beam shows them, and the music uses
`enemy_type` to find a close Stalker.

**Scanner power (WARDEN-7 heat).** Agent 3 owns heat; Agent 1 owns `PulseEmitter`. **Scanner power is per player:**
the emitter and beam use the `scanner_power` node that is a child of their own parent (the player), never a
tree-wide lookup (ruling 2026-12-14, after a merge where the player's heat node took over every test). If such a node
exists, `PulseEmitter` and `FocusBeam` use it as follows; with no such node they keep
the battery rules they have now (other characters, tests).

```gdscript
func uses_battery() -> bool          # false for WARDEN-7: pulses cost heat, not battery
func can_scan() -> bool              # false while overheated (scanner off)
func on_pulse_fired() -> void        # adds heat, unless an Overclock charge is used
func on_focus_tick(delta: float) -> void  # heat (or nothing) per second of focus beam
```

Overclock (three pulses in a row) uses the existing `PulseEmitter.set_overcharge(enabled, cooldown)`
for the short cooldown; `on_pulse_fired()` spends the Overclock charge instead of adding heat.
**Per-character pulse rules** (ruling 2026-12-14, for Ines Varga's full kit). `docs/04-characters.md` gives each character its own pulse: WARDEN-7 has the longest range; Ines paints the densest, longest-lasting map and tags no enemy until the second sweep.
- **Data (Agent 3):** `data/characters.json <id>.pulse` holds multipliers on `data/pulse.json` and one count. A missing key means the shared default:
  - `range_mult` (default 1.0)
  - `density_mult` (default 1.0): points per hit and jitter rays, inside Agent 1's ray budget
  - `lifetime_mult` (default 1.0): how long points stay
  - `tag_after_pulses` (default 1): an enemy is tagged (outline, `Events.enemy_tagged`) only from the Nth pulse of that player that hits it
- **Read hook (Agent 3):** `Player.pulse_rules() -> Dictionary` returns those four keys with the defaults filled in.
- **Apply:** `PulseEmitter` reads `pulse_rules()` from its own parent at each pulse start; with no method it keeps today's behaviour (built, Agent 1). `density_mult` scales jitter rays inside the ray budget; `lifetime_mult` applies to the emitter's own points.
- **`tag_after_pulses` (ruling 2026-12-14, Agent 1's proposal):** the emitter counts, per enemy and per floor, how many of its pulses hit that enemy, at most +1 a pulse. While the count is below N it calls a new optional `on_pulse_hit_untagged(world_pos: Vector3, origin: Vector3)`: the enemy hears and hunts as for `on_pulse_hit`, but gets no outline and no `Events.enemy_tagged`. From the Nth pulse on it calls `on_pulse_hit`. An enemy without the new method gets `on_pulse_hit`. The sweep and the focus beam aren't pulses and keep tagging. Agent 1: the count and the switch. Agent 2: `Enemy.on_pulse_hit_untagged`.

**Meta progression** (hub agent, 2026-12-15). `HubRules` (`scripts/core/hub_rules.gd`) holds the hub's rules as plain functions on `GameState.meta`; `GameState.buy_room(id)`, `buy_perk(character, id)`, `read_log(id)` call them and save.
- **Meta keys** (`user://meta.json`): `runs`, `data_banked` (spendable balance), `best_time_s`, `total_kills`, `rooms` (room ids), `perks` (character id -> perk ids), `logs_found`, `logs_read`. Another system that keeps permanent progress (e.g. story upgrades) adds its **own** key and loads it in `GameState._read_meta`; don't reuse these.
- **Run modifiers:** `GameState.begin_run(character)` sets `GameState.active_modifiers` from owned rooms and that character's perks: `max_health_add`, `move_speed_mult`, `dodge_cooldown_mult`, `ammo_reserve_add`, `salvage_mult` (`HubRules.MODIFIER_DEFAULTS`). RunScene calls `HubRules.apply_to_player(player, mods)` once, right after `begin_run`; it changes `Player.max_health`/`health`, `move_speed`, `dodge_cooldown_s` and the gun's `reserve`/`reserve_max`, duck-typed. A new modifier key goes in `MODIFIER_DEFAULTS` and `apply_to_player`. In-run power-ups and story upgrades should stack on top of these values, not reset them from data after the run starts.
- **Salvaged data:** only through `GameState.add_data(amount, source)` (applies `salvage_mult`, needs a run under way). GameState itself pays for `enemy_killed` (by `enemy_type`), `objective_completed`, `floor_completed` and a cleared act (`data/run.json salvage`).
- **Workshop locks:** `HubRules.locked_mods(meta) -> PackedStringArray` lists the `data/mods.json` upgrades that stay out of a run's picks until the room that unlocks them (the workshop) is built. `UpgradeRules.offers(levels, story, rng, locked)` never offers a locked id as a new pick; `RunUpgrades.open_pick` passes `HubRules.locked_mods(GameState.meta)`. Held or story-given levels still rise.
- **Story logs:** `data/story.json logs[].found` = `start`, `runs:N`, `objective:<id>`, `floor:<id>`, `act:<n>`, `body:<kit piece>`. `HubRules.find_logs(meta, triggers)` (never a `body:` log). Body logs (2026-12-16): the player's `BodyLogTracker` child, on `Events.floor_entered` in a run, rolls `HubRules.pick_body_log` for each crew body of the floor's dressing (kit pieces in `data/levels.json dressing.bodies`) and puts the `body_log` pickup beside the rare one; taking it calls `GameState.record_body_log(id)` (`HubRules.find_log`, `Events.story_log_found`). Cap per run: `GameState.run_body_logs`.
- **Tests:** `XenoTestScene` gives every headless test scene its own fresh meta file, so tests never touch the real save.

**Cosmetics and buffs** (agent/cosmetics-buffs, 2026-12-15, all placeholder). `ShopRules` (`scripts/core/shop_rules.gd`) holds the shop's rules as plain functions on `GameState.meta`; tuning in `data/shop.json`. Salvaged data buys outfits (per character), weapon skins (per weapon) and small permanent percentage buffs unique to each character (levels, rising cost). `GameState.buy_outfit`, `buy_skin`, `buy_buff`, `equip_outfit`, `equip_skin` call them and save.
- **Meta keys:** `outfits_owned` (character -> ids), `outfit_equipped` (character -> id), `skins_owned` (weapon -> ids), `skin_equipped` (weapon -> id), `buffs` (character -> {buff id: level}). The first outfit and skin of each list is free, always owned and worn until another is equipped.
- **Wearing the look (for agent/weapon-models and anyone building player or weapon models):** `ShopRules.apply_look(root, meta, character)` dresses every `MeshInstance3D` in or under a node in group `cosmetic_outfit` with the equipped outfit and every one under group `cosmetic_weapon` with the equipped skin (fallbacks while no node is in the group: the player's `Pivot/Body` and `Pivot/Gun`). A mesh with meta `cosmetic_slot = "accent"` takes the accent colour. Each surface gets a copy of its material: a `BaseMaterial3D` takes `albedo_color`, `metallic`, `roughness` and `emission`; a `ShaderMaterial` with a `uniform vec4 cosmetic_tint` (source colour) gets the colour there and nothing else. So a model only has to join the groups (and mark accent parts); outfits and skins stay data. Unshaded materials are brightened to `readability.min_value`, so a dark outfit can't hide the player. RunScene calls it once per run after the buffs; the hub's `HubLookPreview` uses it on its stand-in.
- **Buffs in a run:** `ShopRules.apply_to_player(player, meta, character)` once, in `RunScene._ready` right after `HubRules.apply_to_player`. Each buff's `stat` is a `ShopRules.BUFF_STATS` key naming a property on the player or one of its children (`gun`, `heat`, `abilities`, `tracker`, `echo`), multiplied once by `1 + %` ("more" stats) or `1 - %` ("less" stats). `salvage` goes through `GameState.active_modifiers.salvage_mult` (`ShopRules.merge_modifiers` in `begin_run`). Like the hub's modifiers, in-run upgrades must stack on top of these values and not reset them from data after the run starts. A new stat goes in `BUFF_STATS`.
- **Listing them:** `ShopRules.describe_buffs(meta, character) -> PackedStringArray` ("COOLANT LOOP  LV 2  +8% HEAT COOLING"), for the hub and the between-acts loadout screen.

**Levels.** A floor scene's root script provides `get_spawn(marker_name: String) -> Vector3` and has a
`Marker3D` named `PlayerSpawn` (like `GreyBoxLevel`). Agent 5's run scene loads the floor and places
the player there. The interact point reads the `interact` input itself and emits
`Events.objective_completed(id)`. Navigation maps sync a few physics frames after a floor loads (Godot 4.8), so path requests in the first frames come back empty; wait for `NavigationServer3D.map_changed` or a few frames.
**Floor transition and objective HUD** (ruling 2026-12-14, the user's direction):
- `Events.floor_transition_started(from_id, to_id)` and `Events.floor_entered(floor_id)`. RunScene emits both. `floor_entered` fires at run start and when a descent ends; the minimap and objective line re-read the floor then.
- **Stairs:** each floor's `ExitZone` (group `exit_zone`) sits at the head of a down staircase. A floor's `PlayerSpawn` is at the foot of its arrival stairs (on the landing, clear of the first step); an act's first floor has no arrival stairs.
- **Stairwells (built 2026-12-15):** room kinds `stairs_down` and `stairs_up` (`tools/gen_rooms.py`), each with a `kit_stairs` flight and `Marker3D` `StairsHead` / `StairsFoot` half of `data/run.json floor_transition.floor_height_m` apart, descending towards the room's -Z, always at yaw 0. `FloorLevel.get_stairwell(kind)` and `get_stairs_marker(kind, name)` find them. A floor's `Grid` gets a hole over its down flight (`sensor_grid.gdshader` instance uniform `hole_rect`), so the flight shows from above.
- **The descent (RunScene):** on `floor_completed` the next floor loads as `LevelNext`, placed so its `StairsHead` (up) meets the old floor's `StairsFoot` (down), one floor height lower. Director-spawned enemies are removed and the `Director` is disabled. `Player.descending = true` (no control, `take_damage` returns false, the body walks: turn, step bob, lean); RunScene moves the player down both flights to `PlayerSpawn` over `descent_s`. Both stairwells are painted with points. When the player leaves the old flight, `PointCloud.fade_out_before(cutoff, old_floor_fade_s)` fades every point scanned before the descent; then the old floor is freed and `LevelNext` is renamed `Level`. When both are done the player gets control, the director is reset and `floor_entered` fires (the new floor is `Level` by then). A floor without stairwells is swapped at once.
- **PointCloud fade:** `fade_out_before(cutoff: float, seconds: float)` (shader uniforms `fade_cutoff`, `fade_start`, `fade_s`); anything else that draws the cloud's buffer with its own material calls `apply_fade(material)` (the minimap does).
- **Objective target:**
  - Until `Events.objective_completed` fires for the floor's objective, the target is the floor's `interact_point` (or the keycard: group `pickup` under `Objectives`) / `objective_spot`.
  - After that, the target is the `exit_zone`.
  - A live node in group `boss` overrides both: any node whose `dead` is not true (the Act 1 `Boss` does this).
  - A boss floor (`BossFloor`) has a locked exit and an `exit_zone` like any floor: once its boss is dead the target is the stairs (or the exit on the run's last floor). A floor with no `exit_zone` shows NONE (no line, no marker).
**Bosses** (Agent 9, 2026-12-15):
- `Boss` (`scripts/enemies/boss.gd`) extends `Enemy`, joins `enemy` and `boss`, and has `dead`. It takes the usual hooks (`take_damage`, `on_pulse_hit`, `on_focus_hit`, `on_emp`), ignores `alert_to` (the director cannot steer it) and is never staggered.
- One `Boss` script for every act: `boss_type` (`boss_act1`..`boss_act4`) names its section of `data/enemies.json`, which sets its pattern, `phase2.pattern`, `exposed_by` (`pulse`, `focus`), `pulse_answer` and every attack's numbers. Attacks: slam, charge, spit (Act 1), lash, blink, summon (Act 2), beam, nova, summon (Act 3), burrow (then erupt), pools, nova, summon (Act 4). Summoned adds are real enemies under the floor; with `summon.die_with_boss` they die with it. `BossHazard` (`scripts/enemies/boss_hazard.gd`, group `boss_hazard`) is a pool on the floor that hurts the player in its radius.
- Signals: `woke`, `phase_changed(phase)`, `attack_started(attack)`, `defeated(boss)` and `sound_cue(cue: StringName, position: Vector3)`. `sound_cue` is the hook for the audio agent: `wake`, `phase2`, `defeat`, and for each attack `<attack>_windup` and `<attack>` (`slam`, `charge`, `spit`, `lash`, `blink`, `summon`, `nova`, `beam`, `burrow`, `erupt`, `pools`). Nothing plays on it yet except the placeholder Stalker voice.
- `BossFloor` (`scripts/levels/boss_floor.gd`) extends `FloorLevel`: when every `Boss` on it is defeated it emits `Events.objective_completed(objective id)` at once, which opens its `LockedExit`; the floor ends at its `ExitZone` and RunScene plays the descent into the next act. On the run's last floor (or a boss floor with no `ExitZone`) it emits `Events.floor_completed(floor_id)` itself after `boss_floor.clear_delay_s` (`data/levels.json`), and RunScene ends the run as cleared.
- `ActClearedScreen` (`scripts/ui/act_cleared_screen.gd`), added by `RunScene._ready`: listens to `Events.enemy_killed` (a `Boss`: banner), `Events.floor_transition_started` (two different acts: card) and `Events.floor_entered` (the card fades). Text and timings: `data/levels.json act_screen`.
- Tuning: `data/enemies.json` `boss_act1` (all placeholder). Health bar: `scripts/ui/boss_health_bar.gd`, a child of the boss scene.

**Character, weapon and scanner models** (agent/weapon-models, 2026-12-15, placeholders):
- Models are built by `tools/build_models.sh` (Blender `bpy` script `tools/blender/build_character_models.py`, then `tools/godot/glb_to_scene.gd`) into text scenes: `assets/models/characters/char_<id>.tscn` (plus `char_okafor_body.tscn`), `assets/models/weapons/wpn_<weapon>.tscn`, `assets/models/devices/dev_lidar_handheld.tscn`. No `.glb` is committed, so no Git LFS.
- Character scenes are rigid parts: `Hips > Torso > Head`, `Torso > ArmUpperL/R > ArmLowerL/R > GripL/R` (markers), `Hips > LegUpperL/R > LegLowerL/R`; limbs hang along -Y, the model faces -Z. Weapon scenes: `Body` with `Muzzle`, `GripR`, optional `GripL` (markers), `Mag`, `Flash`, and `Pump` (shotgun). The scanner: `Body > Spinner`, `Muzzle`, `GripR`.
- `CharacterRig` (`scripts/models/character_rig.gd`) poses and animates a model with its weapon: two-bone IK arms to the grips, idle, walk (from how fast the rig moves), fire, reload, equip, pulse spin, death. Calls: `build(id, weapon, mount)`, `set_weapon(id)`, `play_fire()`, `play_reload(s)`, `play_equip()`, `play_pulse()`, `play_death()`, `set_silhouette(on)`, `set_material_variant({material_name: Material})`, `meshes()`.
- **Outfits and weapon skins (agent/cosmetics-buffs):** `CharacterRig.wear_look(ShopRules.look(meta, character))` puts the outfit's `primary` and `accent` on the character's paint materials (`data/models.json` `characters.<id>.outfit_primary` / `outfit_accent`, material names such as `hazard_yellow`, `navy`, `gown`) and the skin's `primary` on the weapon's (`weapons.<id>.skin_primary`), with `metallic`, `roughness` and `emission` where the entry has them; faces, lights and steel keep their own. `PlayerAvatar` calls it when the run starts and when the weapon changes (the skin only on the character's own weapon); `HubLookPreview` calls it in `refresh()`. Under it, `set_material_variant({material_name: Material})` swaps any material by name (the names are `PALETTE` in `build_character_models.py`). `ShopRules.apply_look()` still dresses the hidden stand-ins (`Pivot/Body`, `Pivot/Gun`, the preview's body, visor and gun), so tests can read what is worn. Keep `emit_*` materials unshaded.
- `PlayerAvatar` (`scripts/models/player_avatar.gd`, node `Player/Pivot/Avatar`) builds the rig, hides the stand-in `Pivot/Body` and `Pivot/Gun`, and adds a lamp (`OmniLight3D`, `light_cull_mask` = render layer 1 only). It listens to `Gun.shot_fired`, `Gun.reload_started`, `Gun.weapon_changed`, `Events.pulse_emitted` (own emitter), `Events.floor_entered`, `Events.player_died`. Gameplay never reads it.
- `Gun.tracer_origin: Node3D` (visual only: the tracer starts there; the shot still starts at the Gun node) and `Gun.weapon_changed(id)` (emitted by `load_weapon()`).
- The hub's character close-up is `HubLookPreview` (agent/cosmetics-buffs): its `rig` is a `CharacterRig` of the chosen character holding its starting weapon, rebuilt when the character changes, shown as a silhouette while the character is locked.
- `OkaforBody` (`scripts/models/okafor_body.gd`, `StaticBody3D`, group `okafor_body`): physics layer 1, meshes on render layer 2 in `sensor_black`. `CharacterUnlockTracker.place_item()` calls `OkaforBody.place_beside(pickup)` for the item named in `data/models.json okafor_body.unlock_item`.
- Tuning: `data/models.json` (owner agent/weapon-models). Test: `test_weapon_models`.

**Gameplay gaps** (agent/gameplay-gaps, 2026-12-15, all placeholder):
- `PointCloud.PointType.HEAT` (5) and `PointCloud.add_heat_point(pos, heat 0..1, lifetime)`: a wall dot tinted towards `view.json heat_color` (custom z = 5 + heat * 0.45; `is_type` still matches 5).
- `PulseEmitter` fields set by `RunUpgrades.apply()`: `ricochet_bounces`, `ricochet_range_mult` (reflected rays off walls, travelling with the wave; budget `pulse.json ricochet_rays_per_frame`) and `heatmap_radius_m` (wall dots within it of an enemy at pulse start are HEAT points). `bounce_rays`, `heat_points`, `open_bounce_count()`, `heat_at(pos)` for tests.
- Battery regen: `pulse.json battery_regen_enabled` (false = pickups only) and `battery_regen_cap_pct` (regen stops there; pickups still fill to max).
- `GhostTrail` (`scripts/progression/ghost_trail.gd`, child of `RunUpgrades`): on `Events.enemy_tagged` drops GHOST dots at the enemy's feet.
- `UpgradePickScreen` (`scripts/ui/upgrade_pick.gd`, CanvasLayer 40, child of `RunUpgrades`) deals `UpgradeCard`s (`scripts/ui/upgrade_card.gd`, a `Button`): `show_pick(offers, held, max_held, allow_skip)`, `choose(index)` (-1 skips), `close_pick(chosen := -1)` (unpauses at once; the chosen card flies to the HUD list, the rest fall), `is_picking()`, `is_accepting()` (every card face up; real presses wait for it, `choose()` doesn't), `is_animating()`, `card(i)`, signals `picked(index)` and `dealt()`. `card_buttons` still lists the cards as `Button`s. Look and timing: `mods.json cards`.
- Upgrade stat keys (`mods.json mods.*.levels`): pulse `range_mult`, `wave_speed_mult`, `cooldown_mult`, `dot_lifetime_mult`; sweep `sweep_radius_mult`; gun `damage_mult`, `reload_mult`, `fire_interval_mult` (through `Gun.set_upgrade_mults()`, kept by `Gun.load_weapon()`); player `move_speed_mult`, `max_health_mult` (applied as a ratio over the last applied value, so hub and character modifiers stay; a raise heals what it adds). Each mod has `rarity` (a key of `mods.json rarities`: weight, label, colour, shine, sparks) and `category` (a key of `categories`: scanner, weapon, body). `UpgradeRules.offers()` draws by rarity weight (seeded, repeatable).
- `UpgradeListHud` (`scripts/ui/upgrade_list.gd`, CanvasLayer 6, child of `RunUpgrades`): `show_build(levels, story)` on every `apply()`; layout `mods.json hud_list`.
- `SafeRoomRest` (`scripts/progression/safe_room_rest.gd`, child `SafeRoom` of `RunUpgrades`, tuning `data/safe_room.json`): hooks `body_entered` on every `Area3D` in group `safe_room` under the run scene (again on each `floor_entered`). The first entry per zone and floor lights the room (a silent free pulse), heals, adds reserve, tops up battery, vents heat, shows a banner and calls `RunUpgrades.claim_pick_now()` (opens a pick that would fall due when this floor completes, and rolls the next one, so none opens after the stairs). It touches no floor or RunScene code.

## Input actions

`move_left/right/up/down`, `aim_left/right/up/down` (right stick), `fire` (LMB), `pulse` (Space),
`focus_beam` (RMB), `ability` (Q), `interact` (E), `reload` (R), `decoy` (G), `throw_flare` (F, D-pad down), `pause` (Esc),
`toggle_sweep` (Tab), `restart` (R in test scenes), `debug_reveal` (F1), **`debug_overlay` (F3, new,
Agent 2)**, **`dodge` (C / pad B, new, Agent 3; was Shift until Dec 17, 2026)**. Only Agent 5 edits the input map.

**Palette (2026-12-15, agent/polish).** `SensorPalette.active()` is the player's pick (`PauseSettings`
key `palette` in `user://settings.json`), else `view.json "palette"`. Anything that makes a material with palette
colours calls `SensorPalette.follow(material, {uniform: view_key})` once, or listens to `Events.palette_changed`;
`PointCloud.make_material()` with no palette does this itself. The floor grid uses the shared
`assets/materials/sensor_grid.tres`; its colours are `view.json grid_line_color` / `grid_major_line_color`
(set by `SensorPalette`, not the shader). Floors must keep using that material for the grid to follow.

**Rooms (2026-12-15, agent/polish).** `RoomTracker` treats each `RoomModule` as its `size_cells` x 2 m box in its
own space, one floor height tall. Abilities are once per room: no timer (`ability_recharge_s` is gone).

## Audio buses

`default_bus_layout.tres`: **Master**, and under it **Music**, **SFX**, **Enemies**, **Ambience**. Set
`bus` on every `AudioStreamPlayer`/`AudioStreamPlayer3D`: enemy voices and steps on `Enemies`, music on
`Music`, room tone on `Ambience`, everything else on `SFX`. The pause menu's sliders set these buses.
**Endings** (agent/endings-heat, 2026-12-15, all placeholder):
- When the run's last floor (Act 4's, `next` empty) completes, RunScene no longer ends the run at once. It removes director-spawned enemies, disables the `Director`, sets `Player.descending = true` (no control, untouchable) and opens its `EndingScreen` child (`scripts/ui/ending_screen.gd`, CanvasLayer 6), then emits its own signal `ending_started`. It hangs on `floor_completed` of the last floor, so a real Act 4 boss floor (`BossFloor`) that emits `floor_completed` gets the ending with no change to the fight.
- `EndingScreen`: `open()`, `is_open()`, `available()`, `choose(id) -> bool`, `advance()`, `finish()`; signals `ending_chosen(id)`, `finished(id)`. Up / down picks, interact (E / Enter) confirms and reads on. Static `is_unlocked(id)`: unlock `""` is always open; `all_characters_cleared` needs a cleared run with every other character in `data/characters.json`.
- `GameState.end_run(cleared := false, ending_id := "")`. A cleared run adds 1 to meta `wins`, records `best_heat`, adds the character to `cleared_characters` and the ending to `endings_seen`, and adds the ending's `data_bonus`. The summary gains `ending`, `ending_bonus`, `heat`, `heat_bonus`. `GameState.has_seen_ending(id)`.
- With the `ActClearedScreen` (agent/bosses-2-4): on the last floor its banner shows when the final boss dies, then the boss floor's `floor_completed` opens the ending; no ACT CLEARED card is shown after Act 4.

**Heat levels** (agent/endings-heat, 2026-12-15, all placeholder):
- `GameState.heat_level: int` (0 = no heat; not saved, kept for the session). `HeatRules` (`scripts/core/heat_rules.gd`, static): `levels()`, `max_level()`, `level()`, `set_level(v)`, `step(by)`, `mult(key, at_level := -1)` (1.0 when missing), `bonus(key, at_level := -1)` (0 when missing), `data_mult()`, `display_name()`, `describe()`.
- Where it applies: `ActRules.num` / `integer` fold in `enemy_health_mult`, `enemy_speed_mult`, `director_pressure_mult` and `director_max_alive_bonus` (`ActRules.HEAT_KEYS`); `PickupDrops` scales its fill and kill-drop chances by `drop_chance_mult`; `GameState.end_run` banks data x `data_mult()`.
- Hub hook (for the hub rework to move anywhere): `HubScreen.select_heat(step) -> int`, `heat_text()`, a Label named `Heat`; up / down (`move_up` / `move_down`, arrows) step the level.

**Final look (2026-12-15, agent/visuals).** `VisualFx` (`scripts/fx/`, group `visual_fx`) is added by
the first `PointCloud` in a scene when `data/fx.json enabled` is on. It changes no gameplay. Children:
- `PostFx`: a `CanvasLayer` at `fx.json post.canvas_layer` (0, under every HUD) with one full-screen
  shader (`shaders/post_fx.gdshader`): grade, vignette, grain, scanlines, hit split and glitch, low
  health pulse. Reads `Events.player_damaged`, `Events.emp_fired` and the player's health.
- `LitLayer` (group `lit_layer`): real light. A silent `PulseEmitter` whose **node name** is in
  `fx.json lit.emitter_kinds` (`FlareLight`, `HandFlareLight`, `Floodlight`, `SafeRoomLight`) starts a `LitMoment` on
  `Events.scan_started`: an `OmniLight3D` and lit copies (render layer 1 only, `shaders/lit_reveal.gdshader`,
  cut off at the light's reach) of the layer-2 stand-ins near it. Enemies get flesh copies as children
  of their own mesh (skin and skeleton copied), so they move and animate with it. A new light emitter:
  give it a silent `PulseEmitter` and add its node name to `emitter_kinds`. `muzzle(gun, pos)` lights
  each shot. New models (enemy, prop, boss): keep the black stand-in on layer 2 as today; anything
  using a non-black `StandardMaterial3D` shows its own albedo inside a light.
- `WaveFronts`: a ring at every scan's wave front (`fx.json wave_front`); `ring(pos, range_m, speed, color)` for others.
- `CombatFx`: on each `Gun.shot_fired`, a muzzle flash and light, sparks at the hit; on
  `Events.enemy_killed`, a red burst, a shock ring and a ghost imprint of the enemy's `PulseTag` shell;
  a boss also emits `camera_shake_requested`.
- Point shader (`shaders/point_common.gdshaderinc`) gained `fresh_flash_*`, `glow_gain`,
  `enemy_glow_gain`, `depth_bias_m`, set from `data/view.json`.

## UI theme

Every 2D screen uses the shared theme (`scripts/ui/ui_theme.gd`, class `UiTheme`; agent/ui-art). Call
`UiTheme.ensure()` in `_ready`, then pick a theme type variation (`HudLabel`, `HudSmall`, `HudValue`,
`BodyLabel`, `DimLabel`, `AccentLabel`, `DangerLabel`, `OkLabel`, `HeaderLabel`, `TitleLabel`, `DisplayLabel`;
panels `HudPanel`, `BannerPanel`, `DangerPanel`; buttons `CardButton`, `AccentButton`). Colours by code come
from `UiTheme.color(key)` and are re-read on `NOTIFICATION_THEME_CHANGED`. Helpers: `UiTheme.panel()`,
`add_brackets()`, `backdrop()`, `UiBar`. Never hard-code a colour, font or font size in a screen.
`SensorPalette.set_active()` calls `UiTheme.refresh()`. The main scene is the title screen;
`GameState.return_to_title()` goes back to it.

## Data files

The **shape** (file names, top-level sections) belongs to Agent 5. Inside its own sections an agent
sets values and adds keys freely. New numbers that are guesses go in a `_placeholder` list in that
file. To avoid merge conflicts, new top-level sections and files are split by owner:

| File | Owner | Notes |
| --- | --- | --- |
| `data/pulse.json` | Agent 1 | Focus beam numbers go in a new `"focus_beam"` object here |
| `data/view.json` | Agent 1 | Existing HUD keys used by `player_hud.gd` stay; Agent 3 adds no new keys here |
| `data/enemies.json` | Agent 2 | One section per enemy, plus `"director"` |
| `data/characters.json` | Agent 3 | One section per character (`warden_7`, `ines_varga`); heat, Overclock, footsteps, dodge |
| `data/weapons.json`, `data/pickups.json`, `data/audio.json` | Agent 3 | |
| `data/feedback.json` | Agent 3 (new file) | Hit-stop, shake strengths, damage-direction indicator |
| `data/levels.json` | Agent 4 (new file) | Objective and interact numbers, floor list (`act`, `floor`, `next`, `placeholder`), `acts` (name, difficulty multipliers, boss stub) read through `ActRules` |
| `data/run.json` | Agent 5 | `salvage`: where salvaged data comes from (agent/hub) |
| `data/mods.json` | Agent 8 | Upgrade picks (`picks`), story upgrades (`story`), one entry per upgrade (`mods`) with its levels, HUD list (`hud_list`) |
| `data/safe_room.json` | Agent 8 (new file) | The safe room rest (`SafeRoomRest`) |
| `data/heat.json` | agent/endings-heat (new file) | Heat levels: per level `display_name`, `data_bonus`, `modifiers`; `modifier_names` for the hub |
| `data/endings.json` | agent/endings-heat (new file) | Ending screen wording, `order`, per ending `title`, `lines`, `unlock`, `data_bonus` |
| `data/hub.json`, `data/story.json` | agent/hub (new files) | Rooms, perks, hub UI; story logs, hints, hub lines. All placeholders |
| `data/hud.json` | Agent 7 (new file) | Minimap and objective line: sizes, colours, refresh rate, wording; HUD `layout` and `look` (agent/ui-art) |
| `data/ui.json` | agent/ui-art (new file) | Shared theme: colours, palette overrides, font sizes, panel, slider, bar |
| `data/screens.json`, `data/title.json`, `data/menus.json` | agent/ui-art (new files) | End screens, title screen, settings panel and pause menu layout |
| `data/fx.json` | agent/visuals (new file) | Post-processing, environment glow and fog, lit moments, wave fronts, combat effects |
| `data/enemy_models.json` | agent/enemy-models (new file) | `EnemyAnimator` (move threshold, speed scale, blend) and `EnemyCorpse` (death snapshots) |
| `data/loadout.json` | agent/act-loadout (new file) | The loadout screen between acts (`ui`, `text`, `characters.<id>` role, kit lines, portrait shape), the hub's RESUME RUN text (`hub`), `enabled`. `ui.theme_path` names the shared UI theme (agent/ui-art); used when the file exists |
| `data/models.json` | agent/weapon-models (new file) | Character, weapon and scanner models: holding, IK, animation, lamp, character-select close-up, Okafor's body |

Every number lives in data and is read through `Data`. Constants that are not tuning are named
`const` at the top of the script.

## Tests

- Every system has a test scene in `scenes/tests/` whose root script `extends XenoTestScene`,
  overrides `setup()` and `run_checks()` (may `await`), and calls `check(condition, message)`.
- Run the whole suite before every commit: `.\tools\run_tests.ps1` (exit code = failed scenes; any
  `ERROR:`, `WARNING:` or `SCRIPT ERROR` fails a scene). One scene: `-Only test_name`.
- Name prefixes per owner, so new files never collide:

| Agent | Prefix |
| --- | --- |
| 1 Lidar | `test_lidar_` |
| 2 Enemies | `test_enemy_` |
| 3 Player | `test_player_` |
| 4 Levels | `test_level_` |
| 5 Integration | `test_core_`, `test_run` |
| agent/hub | `test_core_hub`, `test_core_salvage` |
| 7 Minimap and objective line | `test_hud_` |
| 8 Power-ups and upgrades | `test_upgrades_` |
| 9 Act 1 boss | `test_boss_` |
| agent/ui-art | `test_ui_` |
| agent/visuals | `test_fx_` |
| agent/act-loadout | `test_run_loadout`, `test_run_loadout_save` |
| agent/weapon-models | `test_weapon_models` |

Existing tests keep their names; their owners are the owners of the system they test.

## Loadout and paused runs (agent/act-loadout)

- **When:** `RunScene._on_floor_completed`, when the next floor (`FloorLevel.next_floor_id`) is in another act
  (`ActRules.act_of`) and `data/loadout.json enabled` is true. The run's last floor still goes to the ending.
  Signal order is unchanged: GameState (salvage, act bonus) and RunUpgrades (story grants) run first, so the
  screen shows both.
- **Screen:** `LoadoutScreen` (CanvasLayer `ui.canvas_layer` 45: above the act-cleared screen 30 and the upgrade
  pick 40, below the pause menu 50). Pauses the tree; `PROCESS_MODE_ALWAYS`. It is filled from a
  `RunSave.capture()` snapshot, so it shows exactly what a save keeps. Signals `continue_chosen`,
  `pause_chosen`. CONTINUE: `RunScene._start_descent` as before (the act card still shows on the stairs).
- **Save:** `RunSave.capture(run, next_floor)` -> a Dictionary (version, floor = the next act's first floor, act,
  cleared_act, character, heat_level, player {health, max_health, weapon, magazine, reserve, reserve_max,
  battery_pct, heat, decoys, ...}, upgrades {levels, story, floors_cleared, next_pick_at, pick_pending,
  picks_taken, rng seed and state}, stats {GameState run_* counters}, floors_cleared). `GameState.pause_run(save)`
  writes it to `GameState.run_save_path` (`user://run_save.json`), sets `run_state` NONE without `end_run`
  (nothing banked, no summary), sends `run_paused` and asks for the hub.
- **Resume:** the hub lists RESUME RUN first on BASE while `GameState.has_saved_run()`. `GameState.resume_run()`
  removes the file (a save is picked up once), sets `selected_character` and the heat level, keeps the save for
  `GameState.take_resume()` and loads `RUN_SCENE`. `RunScene._ready` takes it, starts on its floor, and after
  `begin_run` and the hub's modifiers calls `RunSave.restore` (weapon, ammo, health, battery, heat, decoys,
  upgrades and `apply()`, stats), then `run_resumed`, then `floor_entered` (so a waiting pick opens).
  START RUN over a saved run asks twice and drops it. A save whose version, floor or character is unknown is
  ignored. Tests: `XenoTestScene` gives each scene its own `run_save_path`.
- **For agent/ui-art:** the screen builds its own panels from `data/loadout.json ui` colours; drop a Theme at
  `ui.theme_path` and it is applied to the screen's root.

## Folder ownership

Anyone may read anything. Edit only what you own.

| Agent | Owns |
| --- | --- |
| 1 Lidar and sensor view | `scripts/lidar/`, `shaders/`, `scripts/ui/sensor_*.gd`, `scenes/ui/sensor_*.tscn`, `scripts/player/top_down_camera.gd`, `data/pulse.json`, `data/view.json`, `test_lidar_*`, `docs/agents/1-lidar.md` |
| 2 Enemies and director | `scripts/enemies/`, `scripts/director/`, `scenes/enemies/`, `data/enemies.json`, `test_enemy_*`, `docs/agents/2-enemies.md` |
| 3 Player, combat, audio | `scripts/player/` (not the camera), `scenes/player/`, `scripts/pickups/`, `scenes/pickups/`, `scripts/audio/`, `assets/audio/`, `scripts/ui/player_hud.gd`, `scripts/ui/pause_*.gd`, `scenes/ui/pause_*.tscn`, `tools/gen_sfx.py`, `data/characters.json`, `data/weapons.json`, `data/pickups.json`, `data/audio.json`, `data/feedback.json`, `test_player_*`, `docs/agents/3-player.md` |
| 4 Levels and assets | `scenes/levels/`, `scripts/levels/`, `assets/models/`, `assets/textures/`, `assets/materials/`, `tools/gen_*.py` (not `gen_sfx.py`), `tools/blender/`, `data/levels.json`, `test_level_*`, `docs/agents/4-levels.md` |
| 5 Integration | `project.godot`, `default_bus_layout.tres`, `scripts/core/`, `CLAUDE.md`, `docs/` (except the other agents' logs), `tools/run_tests.ps1`, `tools/run_stress_test.ps1`, `scenes/run/`, `scenes/hub/`, `scripts/ui/hub_screen.gd`, `scripts/ui/run_summary.gd`, `scripts/ui/debug_hud.gd`, `scripts/tests/xeno_test_scene.gd`, the shape of every `data/*.json` |
| 8 Power-ups and upgrades | `scripts/progression/`, `scripts/ui/upgrade_pick.gd`, `scripts/ui/upgrade_card.gd`, `scripts/ui/upgrade_list.gd`, `data/mods.json`, `data/safe_room.json`, `test_upgrades_*`, `docs/agents/8-powerups.md` |
| 9 Act 1 boss | `scripts/enemies/boss*.gd`, `scenes/enemies/boss_*.tscn`, `scripts/levels/boss_floor.gd`, `scripts/ui/boss_health_bar.gd`, `tools/gen_pump_halls_boss.py`, `scenes/levels/pump_halls_boss.tscn`, `data/enemies.json` `boss_act1`, `test_boss_*`, `docs/agents/9-boss.md` |
| agent/act-loadout | `scripts/ui/loadout_screen.gd`, `scripts/ui/loadout_portrait.gd`, `scripts/core/run_save.gd`, `data/loadout.json`, `test_run_loadout*`, `docs/agents/act-loadout.md` (and the hooks it added in `run_scene.gd`, `game_state.gd`, `hub_screen.gd`, `xeno_test_scene.gd`, Agent 5's files) |
| 10 Bosses for Acts 2 to 4 | `data/enemies.json` `boss_act2`..`boss_act4`, `scenes/enemies/boss_act2..4.tscn`, `scripts/enemies/boss_hazard.gd`, `scripts/ui/act_cleared_screen.gd`, `data/levels.json act_screen`, `test_boss_acts.gd`, `test_act_cleared_screen`, `docs/agents/10-bosses-2-4.md` (shares `boss.gd` and `boss_floor.gd` with Agent 9) |
| agent/enemy-models | `assets/models/enemies/`, `tools/blender/build_enemy_models.py`, `tools/godot/import_enemy_models.gd`, `scripts/enemies/model_shell.gd`, `scripts/enemies/enemy_animator.gd`, `scripts/enemies/enemy_corpse.gd`, `data/enemy_models.json`, `test_enemy_models`, `docs/agents/enemy-models.md`; the `Model` and `Animator` nodes and `PulseTag.model_path` in every enemy scene (with Agents 2, 9 and 10) |

Ownership rulings (when two agents need the same file):

- **Screen shake:** the camera is Agent 1's. Agent 3 emits `camera_shake_requested`; Agent 1 makes the
  camera shake. The strength setting is saved by Agent 3's pause menu in `user://settings.json` under
  `"shake_strength"`; the camera reads it from there.
- **Camera mode setting** (2026-12-15): `user://settings.json "camera_mode"` (`"adaptive"` or `"fixed"`)
  overrides `data/view.json camera_mode`; a pause-menu toggle may write it (not built yet). The camera
  connects itself to its target's `gun.shot_fired(from, to, hit_enemy)` for the firing kick and to
  `Events.enemy_killed` for the kill shake; nothing else has to call it.
- **Camera zoom setting** (2026-12-17): `user://settings.json "camera_zoom"` (the CAMERA ZOOM slider,
  1 = as built, above 1 = closer, ends in `data/settings.json ranges.camera_zoom`). `TopDownCamera`
  divides its mode's distance by it (`set_player_zoom`, `base_distance_m`) and follows
  `Events.settings_applied` live.
- **WARDEN-7 heat:** Agent 3's node, Agent 1's emitter, joined by the `scanner_power` interface above.
- **FocusBeam on `player.tscn`:** Agent 1 builds the node; Agent 3 adds it to `player.tscn`.
- **Mimic disguise:** done entirely in Agent 2's code through the `disguised` group.
- **Enemy models:** every enemy scene has a `Model` child (an `assets/models/enemies/` scene, render
  layer 2 only) and an `Animator` (`EnemyAnimator`). `PulseTag.model_path` points at the model, so
  `body_points()` (pulse outline, sweep, strike, Sponge reveal) samples its posed surface; without it
  the capsule shell is used as before. The old `Body` mesh stays, hidden, for the tests. Collision,
  hitboxes and the outline numbers are unchanged; a new enemy works without a model. `Enemy._burst`
  spawns an `EnemyCorpse` when the tag has a model, else the old capsule burst.

## Agent logs

Each agent keeps `docs/agents/<n>-<name>.md` (`1-lidar`, `2-enemies`, `3-player`, `4-levels`,
`5-integration`, `7-minimap`, `9-boss`) in this shape:

```markdown
# Agent <n>: <name>

<5-line state summary, rewritten at the start of each task>

## Done
- <date> <what> (<commit>)

## Decisions
- <date>: <decision>. Why: <why>. Alternatives: <what else>.

## Found tasks
- [ ] <task>

## Requests to Agent 5
- <what, exact signature, why>   (Agent 5 adds "done in <commit>")

## Requests to other agents
- Agent <n>: <what, why>

## Asset licences
| Asset | Path | Source | Licence | Link | Credit |

## Blocked
- <what, waiting on whom>

## Status
- Done: ...
- In progress: ...
- Blocked: ...
- Next: ...
```

Agent 5 reads the logs straight from the sibling worktrees (`..\xeno-*\docs\agents\*.md`) and copies
decisions, found tasks, open questions and licences into the shared docs.

## Branches

Agents commit to `agent/<name>` in their worktree and run `git merge main` at the start of each task.
Only Agent 5 merges agent branches into `main` (`--no-ff`, full suite after each). Nobody pushes.
