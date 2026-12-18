# Open questions

Decisions the design leaves open. When one is settled, move it to [decisions.md](decisions.md) with the
date and reason.

## From the design doc

- [ ] **Working title.** Xeno is a working title.
- [x] **Engine.** Godot 4.6+ (see decisions.md). Revisit only if the stress test fails.
- [ ] **Co-op.** Solo only, or 2–4 player co-op like Dead Ops? This affects netcode from day one, so it
      should be settled before the vertical slice.
- [ ] **Platform.** PC on Steam first, or a browser demo first?
- [ ] **Levels.** Hand-built rooms stitched by a generator, or fully procedural?
- [ ] **Art source.** Custom models, asset packs, or AI-generated models cleaned up by hand?

## Found while setting up

- [ ] **Mixamo.** Its licence (free, royalty-free in a game, no redistribution) is not MIT/CC0/CC-BY,
      so the licence rule in `CLAUDE.md` currently excludes it. Allow it as an exception, or rig and
      animate by other means? **Dec 17:** Brian sent Mixamo clips for WARDEN-7's movement and they
      are in (baked motion only, `docs/mixamo-motion.md`). Should rule 7 name Mixamo as allowed?
- [ ] **Focus beam numbers.** Cone angle, range, battery drain per second.
- [ ] **WARDEN-7 heat model.** Heat per pulse, cooling rate, overheat threshold (the 5 s shutdown is set).
- [ ] **Battery pickups.** How much a battery restores.
- [ ] **Enemy and character stats.** Health, speed, damage for everything. The prototype uses
      placeholder numbers marked as such in `data/`.
- [ ] **Threat meter maths.** What raises it, how fast, and the surge threshold.
- [ ] **Battery regeneration.** The prototype regenerates 1.5 %/s so playtests last. Does the real
      game have any regeneration, or only found batteries?
- [ ] **Passive sweep feel.** Prototype values: one turn every 2.5 s, 240 rays a turn, dots last
      3 s, radar wedge visible. Faster or slower? Denser? Should the line itself be visible, or only
      its dots?
- [ ] **Sweep shows enemies.** Now that the free sweep blips enemies within 6 m, is the pulse still
      worth its noise up close? Options if not: blips only for moving enemies, a shorter enemy
      range, or blips that need two passes.
- [ ] **Player health and Drifter damage.** 100 health, 20 per hit, 0.7 s wind-up, 0.5 s of
      invulnerability after a hit: all placeholders.
- [ ] **Battery regeneration.** The prototype refills 1.5 % battery a second on its own. Now that
      battery cases exist, should that go (design: batteries are found, crafted or bought)?
- [ ] **Medkits.** Whether walking over one at full health should use it up (prototype: no, it
      stays for later), and whether healing left over at max health should be kept (prototype: lost).
- [ ] **Weapon numbers.** Damage, fire rate, range and noise radius for the rifle (all placeholders),
      magazine size, starting and maximum reserve, reload time, and how much ammo a floor gives.
- [ ] **Salvaged data.** Built with placeholders (2026-12-15): kills by enemy type, objectives,
      floors and an act bonus (`data/run.json salvage`). Still open: the amounts, whether data caches or
      scanned rooms should pay too, and whether a run's data is kept in full on death
      (`death_keep_fraction`, today 1.0) or only partly.
- [ ] **Hub rooms and perks.** Costs, effect sizes, the perk trees' contents (today two branches of four
      per character, only stats), and whether perks should change how a character scans (pillar 4).
- [ ] **Story logs.** The script, who speaks, and how logs are found (today: first boot, after N runs,
      objectives, floors, acts). Should a log found in a run you died in be kept (today: yes)?
- [ ] **Arcade power-ups.** How rare (drop rates), and their numbers: Overcharge cooldown, Floodlight
      range, Decoy throw distance, ping noise and how many you can carry, EMP radius. Should the EMP
      also knock out your own scanner for a moment? Should a Decoy be thrown, or dropped?
- [ ] **Reloads.** Should a reload make noise Drifters can hear, and should the rounds left in the
      magazine be kept (prototype) or thrown away?
- [ ] **Camera framing.** The prototype camera shows about 47 x 26 m; a 30 m pulse is 60 m across.
      Zoom out, let the camera look ahead of aim, or accept that the pulse runs off screen?

## Found during the vertical slice (five-agent run)

- [ ] **Camera framing** (above): Agent 1 proposes lean toward aim + short pull-back while a pulse travels +
      edge arrows, accepting that a 30 m pulse's outer ring runs off screen. Confirm in a playtest.
- [ ] **Adaptive camera and "you only see what you scan"** (agent/camera, 2026-12-15). Only tagged enemies
      move or zoom the camera, but two of its inputs are not scanned: the room-size zoom measures real walls
      with rays (so the zoom hints at the shape of unscanned space), and a boss within 40 m pulls the view out
      untagged. Keep both, base the room zoom on scanned points only, or turn them off
      (`camera_space_zoom_enabled`, a tag check for the boss)?
- [ ] **Adaptive camera distance** (agent/camera-fab, 2026-12-15). Retuned to the Defender screenshots: 12 m with a
      wide lens, about 24 x 14 m in view (31 x 18 m while a pulse travels), so a 30 m pulse runs well off screen and
      enemies can hear you from out of view. Keep it this close, or move out to 16 to 18 m
      (`camera_adaptive_distance_m`)?
- [ ] **Adaptive camera pitch.** The adaptive camera looks down at 60 degrees (the first camera 65) to read more
      like an angled action camera. Keep 60, go back to 65, or let the player pick?
- [ ] **WARDEN-7 heat numbers** (`warden_7.heat_*`, placeholders), and whether a battery case vents heat for a
      heat character (prototype: yes, 40 heat).
- [ ] **Stalker and the passive sweep.** The sweep freezes a Stalker within 6 m, which then always lunges.
      Should the sweep freeze it at all, or only pulses and the focus beam?
- [ ] **Director spawns.** The director never spawns Mimics or Listeners; levels place them. Should it?
- [ ] **Disguised Mimic.** It can't be shot and is immune to the EMP until it moves (it is not in group
      `enemy`). Fits "trust the map", or unfair?
- [x] **Raised floors.** The kit has a ramp, but the pulse assumes flat floors; raised floors need a lidar check.
      Done 2026-12-15 (agent/levels-camera): rays climb tilted floors; see `decisions.md`. Rays now drop back down off a ledge too.
- [ ] **Objective risk.** Restoring power is a 2 s hold that makes a 30 m noise (placeholders).

## Found with Ines Varga's kit and Pump halls floors 2 and 3

- [x] **Ines unlock.** Built 2026-12-15 as a data rule: one act boss defeated (any act), saved between runs.
      `characters.json _unlock_all_for_playtest` keeps everyone open for now.
- [ ] **Survey beacons.** Can enemies destroy a beacon? Do beacon pings count towards her second-pulse tagging?
      (Today: no, and beacons tag on the first ping.)
- [ ] **Floor 3's log.** Does it carry story text (pillar 3), and where is that shown? (2026-12-15: extracting it finds the placeholder log `survey_extract`, readable in the hub's comms.)
- [ ] **Floor 2's keycard.** Should picking it up make noise, or should it be guarded?
- [ ] **Placed enemies and the director.** Should the director count the Mimics and Listeners a floor places
      against its cap and threat?
- [ ] **Between floors.** The design puts a safe room and a mod pick between floors. Today the next floor
      loads at once.
- [ ] **Minimap contents.** Pillar 1 says you only see what you scan. The minimap shows only the points you have scanned plus the objective marker (proposed), never the unscanned layout. Confirm in a playtest.
  Built (agent/minimap, merged 2026-12-15): the map shows the point cloud's live dots, so walls fade after 30 s and the
  map clears on a new floor. Two questions for the team:
  - Should the map keep what you have scanned on this floor (a persistent, slowly fading map memory) instead of only
    the live dots? That needs its own accumulation texture. (Built as map memory, see "Map memory" below: every room
    you scan stays on the map as a wall line, in this run and later ones. The live dots still fade.)
  - Should the objective marker stay hidden until the objective has been scanned once (stricter pillar 1), or always
    show (the request as written; built)?

## Found with the upgrade picks (Agent 8)

- [ ] **Story upgrades between runs.** Built as kept for good once earned (the user said "permanent"). Should they
      be per run instead, or reset by a heat level? One flag: `mods.json story.kept_between_runs`.
- [ ] **Which story beats grant upgrades** after floor 1, and which upgrades they are.
- [ ] **Skip.** Allowed today (`picks.allow_skip`). Should skipping give something, like salvaged data?
- [ ] **Where the pick shows.** Today: paused, at the start of the floor after the stairs. A safe room may suit it better.
- [ ] **Act 1 boss (placeholder, 2026-12-15).** Everything about THE FOREMAN is a stand-in: its name, story, look,
      attacks, numbers and the armour-exposed-by-scans rule. Questions for the team:
  - Should the director keep spawning adds on the boss floor, or should the arena be quiet (it runs today)?
  - Should the boss arena be lit or set-dressed differently from a normal floor?
  - Does killing the boss unlock Ines (see "Ines unlock" above)? Yes since 2026-12-15 (any act boss counts).
  - Should the boss drop anything, or show a story log, when it dies?


## Found with Acts 2 to 4 (agent/acts-2-4)

- [ ] **Difficulty per act.** Placeholder steps today (health 1.0 / 1.2 / 1.45 / 1.75, speed up to 1.15,
      pressure up to 1.5, up to 3 more enemies alive). What should each act really ask of the player?
- [ ] **Bosses for Acts 2 to 4.** Placeholders since agent/bosses-2-4: THE HOST (Act 2, only the focus beam exposes it), THE ARRAY (Act 3, only a pulse exposes it, and it answers pulses with a nova), THE DEEP (Act 4, burrows out of reach). Who are they really, what do they look like, and should each one's exposure rule stay?
- [ ] **The act-cleared screen.** A banner and a card on the stairs today, with placeholder lines. Should it show story, stats or a choice instead?
- [ ] **The run's last floor.** Cavern 3 has stairs down that lead nowhere; the run ends 2.5 s after THE DEEP dies. Keep the stairs (for an ending scene) or drop them?
- [ ] **Between acts.** Since agent/act-loadout: a loadout screen (inventory-style) with CONTINUE or SAVE AND RETURN TO HUB, then the stairs. Should a safe room or a story beat sit there too?
- [ ] **A saved run and a new one.** Starting a new run over a saved one drops it and its salvaged data (after a warning). Should that data be banked instead, or should several saved runs be allowed?
- [ ] **Resume once.** Resuming deletes the save, so a run can only be paused once per act break. Keep it that way?
- [ ] **Pause mid-floor.** Should a run also be saveable from the pause menu in the middle of a floor?
- [ ] **The cavern's look.** Organic rooms, a different grid colour, or the same kit? (Placeholder since agent/levels-camera:
      rock-lined rooms on the station layouts, same grid colour, station doorways.)
- [ ] **The end of Act 4.** Which ending plays, and is a cleared run saved as a win in the meta save?

## Found with the Sponge and pickup drops (drops and Sponge agent)

- [ ] **Drop rates.** Every number in `data/drops.json` is a first guess. Should drops be rarer on later floors or at higher heat?
- [ ] **Should kills drop power-ups** (Overcharge, Floodlight, Decoy, EMP) as well as ammo, battery and medkits? Today they don't.
- [ ] **Sponge reveal.** Light, the focus beam and gunfire show it today. Is gunfire right as a stand-in for "flares and fire", and should the Sponge be immune to the EMP?
- [ ] **Sponge at the director.** One at 90 s, then every 120 s, one at a time. Should it only come on later floors?

## Found with the polish pass (agent/polish)

- [ ] **Which rooms count for "once per room".** Placeholder: small, medium, large and safe rooms recharge the
      ability on the first visit each floor; corridors, junctions and stairwells don't (`data/levels.json
      rooms.recharge_on_entry`). Should the safe room count? Should a big floor's corridors?
- [ ] **Ines's beacons on a new room.** A new room refills her to `beacon_carry` even while her old beacons are
      still out pinging, so she can have up to four live at once. Should a new room only return the ones she has
      lost?
- [ ] **Scenes without rooms.** In the grey box and the test scenes an ability is used once and never comes back.
      Fine for tests; the grey box is no longer in the run.

## Found with Sgt. Okafor and Subject 9 (2026-12-15, characters agent)

- [ ] **Okafor without lidar.** Built: the tracker replaces the pulse and the focus beam entirely; only the passive
      sweep shows walls. Too blind? Should he keep a weak pulse, or the focus beam?
- [ ] **Tracker range and walls.** 25 m through walls, a ping every 1.5 s, on the pulse key (placeholders). A
      constant sweep instead of a ping? Should still enemies near him show at all?
- [ ] **Flare "real light".** Built as silent scans every 0.5 s in a 12 m radius for 8 s, like the Floodlight.
      Should it be a real light that shows the grey box, and should enemies hate or seek light?
- [ ] **Subject 9's shout.** Her shout is her ordinary pulse (free, no battery) with the usual ping sound. Should
      shouting be loud (a noise), and does she need her own shout sound? Is the focus beam part of her kit
      (it is free for her today)?
- [ ] **Scream on bosses.** Bosses ignore the stun today. Should the Scream stagger them a little?
- [ ] **Unlock rules.** Subject 9 "through the story's midpoint" stands in as two act bosses defeated. What is the
      midpoint? Should Okafor's dog tags be on a fixed floor (Pump halls 2 today), on a random floor, or only with
      his body as a story beat? Should the hub show locked characters (with what unlocks them) or hide them
      (hidden today)?

## Found with endings and heat (agent/endings-heat)

- [ ] **Heat as fixed levels or a menu of modifiers.** Placeholder: six fixed levels (`data/heat.json`). Hades lets you pick each modifier and its rank. Which fits Xeno?
- [ ] **Which modifiers.** Today only enemy health and speed, director pressure and cap, and drop rates. Should heat also cut ammo, battery or pulse range, or add enemy types early?
- [ ] **Heat reward.** Placeholder: more salvaged data (+10 % to +75 %). Should it also unlock things, like Hades' bounties?
- [ ] **Should the heat level be saved** between sessions? Today it starts at 0 every session.
- [ ] **The endings.** A choice at the core today (SEAL IT, SEND THE PULSE, a locked third). Should the ending follow from what you did instead? What is the third ending, and what really unlocks it?
- [ ] **What a win gives.** Placeholder: each ending adds salvaged data once per run. Should a first-time ending give more?

## Found with the gameplay gaps (2026-12-15, agent/gameplay-gaps)

- [ ] **What the safe room gives.** Built: heal to 60 %, one magazine, battery to 60 %, heat vented, and the
      pick, once per floor. Too generous? Should it offer crafting or buying batteries (`03-lidar-system.md`)?
- [ ] **Battery regen or pickups only.** Regen is still on (1.5 %/s); `battery_regen_enabled: false` makes it
      pickups only, `battery_regen_cap_pct` caps it. Which does the playtest want?
- [ ] **Story grant choices.** Placeholder: Pump halls boss gives ghost trail, Crew quarters 3 heatmap, Survey
      labs 3 ricochet. Which upgrades should the story give, and on which floors?
- [ ] **Heatmap colour and reach.** Orange (`view.json heat_color`), 3 / 5 / 8 m. Does it give too much away?
- [ ] **Ricochet noise.** Bounce rays make no extra noise and tag enemies like normal hits. Should they?

## Found with the final look (2026-12-15, agent/visuals)

- [ ] **How much screen grain and scanlines?** Placeholder: light grain, slow rolling scanlines, a small
      flicker. Some players find these tiring; should they be off by default, or a slider?
- [ ] **How far a gunshot lights the room.** Placeholder: 6 m for 0.12 s. Enough to glimpse a room, or does
      it make shooting a free flashlight?
- [ ] **Death imprint length.** A dead enemy's outline stays 9 s as ghost points. Useful or clutter?

## Found with outfits, skins and buffs (2026-12-15, agent/cosmetics-buffs)

- [ ] **Prices.** Outfits 30 / 45 / 70, skins 25 / 40 / 60, buffs 10 to 15 for level 1 rising 1.6x a level. Against what a run earns, are cosmetics too cheap next to rooms and perks?
- [ ] **Which buffs each character gets.** Placeholder picks (see `data/shop.json buffs`). Should buffs ever change how a character plays, not only numbers?
- [ ] **Skins per weapon or per character.** Today a skin belongs to the weapon, so two characters with the same weapon would share it. Fine once weapons are found in runs?
- [ ] **Unlocks.** Every outfit and skin is for sale from the start. Should some come from story logs, bosses, endings or heat levels instead?
## Found with the upgrade cards (2026-12-15, agent/upgrade-cards)

- [ ] **Reroll?** Hades and Brotato let you reroll a pick, usually for a cost. The docs don't have one, so
      there is only Skip. Add a reroll (paid with scrap or salvaged data, or once per floor)?
- [ ] **Rarity per upgrade or per roll.** Now each upgrade has one fixed rarity (Vampire Survivors style).
      Hades rolls the rarity on each offer, so the same boon can come up stronger. Which do we want?
- [ ] **Rarity weights.** Placeholder: common 1.0, rare 0.55, prototype 0.25. Should heat levels or a
      hub room raise the odds of rare cards?
- [ ] **Stat-boost sizes.** Placeholder: damage +15/30/50%, reload -15/28/40%, fire rate +10/20/30%, lens
      +10/20/30% range, move +8/16/25%, health +15/30/50%, dead eye +35/60/90% damage with a slower reload.
- [ ] **Should the game wait for the card to land?** Now it resumes the moment you pick and the cards
      finish leaving over the game (0.5 s). Hades-style would hold the pause until they're gone.

## Found with the Defender research (2026-12-15, agent/fab-research)

- [x] **Camera volumes?** Brian: yes (built as camera zones). Defender lets a level take over the camera in a box (boss arena, safe room,
      corridor) with blend in and out times. Xeno only zooms by itself (space and boss zoom). Add authored
      volumes? Suggested start: blend in 0.6 s, out 0.8 s, boss zoom 1.3, safe room 0.85 with no aim lean.
- [x] **Slow-motion death cam?** Brian: yes (built). Defender slows time on death. Suggested start: time scale 0.25 for 1.2 s,
      zoom in to 0.75 between the player and the killer, skip on any button.
- [ ] **Gamepad aim assist?** Defender added gamepad targeting logic. Xeno's stick aim has none. Add a small
      cone that bends aim toward a tagged enemy, or keep aim raw?
- [ ] **Camera zone numbers.** Placeholders: blend in 0.6 s, out 0.8 s; boss room zoom 1.3; safe room
      zoom 0.85, no aim lean, 64 degrees; corridors zoom 0.95, aim lean 0.6, 3 m lead. Should rooms
      other than corridors and safe rooms get profiles (large halls, stairs)?
- [ ] **Death cam numbers.** Placeholders: 0.25 speed for 1.2 s, push in to 0.75, half way to the
      killer. Long enough to see the monster in the player's light, or does it delay the summary too much?

## Cel-shaded lit layer and close light (Dec 15, 2026)

- [ ] **Does the close light give the player away?** Now it makes no noise and enemies don't see it. Should
      it count as a small light for enemy hearing or sight, or draw some enemies (moths to a flame)?
- [ ] **Is the close light tied to the battery?** Now it is always on. It could drain battery, dim as the
      battery runs low, or be switched off to hide.
- [ ] **Close light size.** Placeholder 2.4 m reach, 1.2 m high, flicker 0.22, a dip about once in 8 s.
- [ ] **Toon bands and outline width.** Placeholder 3 bands, 0.035 m ink on lit copies, 0.02 m on rigs.
      Two bands would be closer to the reference key art.
- [ ] **Outlines on walls?** Off now to keep rooms calm.
- [ ] **Flare-lit rooms are a bit darker** now that the avatar lamp no longer adds to them. Raise flare
      energy, or is the darker look right?
- [ ] **Hand-painted model textures and slime drips** as in the reference image, or keep flat colours?

## Found with the Meshy WARDEN-7 model (2026-12-15, agent/meshy-warden)

- [ ] **WARDEN-7's lidar puck.** The rigid model had a spinning puck on its head that spun up on a
      pulse; the Meshy model has none, so a pulse shows nothing on the body. Add a puck on a head
      `BoneAttachment3D`, ask for one in the Meshy model, or leave it?
- [ ] **Fire, reload, equip, pulse and death clips.** The model only has idle, walk and run. Today the
      weapon moves in code and the arms follow it (IK); death tips the frozen body over. Make clips in
      Meshy/Mixamo (a death fall, a hit flinch, a strafe), or keep the code-driven upper body?
- [ ] **Outfits on a textured model.** One material, so an outfit tints the whole body (mixed 45% over
      the texture) and the accent colour has nowhere to go. A mask texture for the paint, a separate
      paint mesh, or hand-made textures per outfit?
- [ ] **Strafing legs.** Walking sideways plays the forward walk (backwards plays it in reverse). Strafe
      clips, or is it fine from the top-down camera?
- [ ] **Skinned models for the other three characters**, or keep them rigid?
- [ ] **The Meshy rifle's magazine** is part of the one mesh, so the reload slides a borrowed spare in
      while the rifle's own stays put. Cut it out as its own piece in Blender?
- [ ] **The Meshy rifle is 22k triangles** against the 2,000 gear budget (LODs are on). Decimate it?
- [ ] **Finger bones for a real grip** (agent/warden-grip). The hands are now turned onto the rifle's grips, but the Meshy rig has no finger bones, so each hand is the mesh's own half-closed fist. Re-rig with finger bones (Mixamo) for a closed grip pose, or is the fist fine at play size?

- [ ] **Meshy clips through the API or the web app?** The API animates only its own rig tasks; if the
      web app's rig of WARDEN-7 is not one of them, his new clips are made in the web app and merged
      with `tools/blender/meshy_prepare.py` (docs/meshy-workflow.md). Which do we use by default?
- [ ] **The Meshy rifle file is 30,000 triangles** as `meshy_check.gd` counts it (the note above says
      22k). `meshy_prepare.py --length-m 1.0` takes it to 2,000 in a test; is that look good enough, or
      Remesh it in Meshy?
- [ ] **Weapon skins on the Meshy rifle** tint the whole rifle (45% mix over the texture), and a glowing
      skin glows all of it. A paint mask?


## Boss ammo (end-to-end playtest, Dec 15, 2026)

- [x] **How does a player restock during a boss fight?** Answered Dec 15, 2026 (Brian: "Yes add
      boss ammo", and double the starting ammo and ammo boxes): an ammo box drops near a low player
      during the fight (`data/drops.json boss_restock`). Still open below: whether the act health
      step should apply to bosses. Original question: Bosses have 900 to 1925 health (act
      `enemy_health_mult` included) against 90 starting rifle rounds and a 180 reserve cap, and
      armour cuts 70% unless exposed. The bot ran dry at 6% (Act 1) and 49% (Act 2). Options: ammo
      crates in the arena on a timer, summons that always drop ammo, a refill on entering the boss
      room, a melee or a weak infinite sidearm, or lower boss health. Should the act health step
      apply to bosses at all?

## Boss difficulty after the follow-ups (bot re-run, Dec 15, 2026)

- [ ] **Are Acts 2 to 4 bosses too hard for a fresh character?** The bot started each boss floor with
      a new character and no upgrades. Act 1: WARDEN-7 and Ines won (23 to 42 s), Okafor and
      Subject 9 died with the boss under 15%. Acts 2 to 4: every character died, with the boss at 35%
      to 100%, about 15 to 20 s into the real fight. The bot doesn't dodge, and a real run reaches
      these bosses with upgrades, so this needs a person to play it. Options: soften THE HOST, THE
      ARRAY and THE DEEP the way THE FOREMAN was; drop the act health step for bosses; a safe room
      before each boss.
- [ ] **Enemy bodies can pin the player.** In THE DEEP's corridor the bot was boxed in by the boss
      and its adds and could not move at all, even with no damage. Should the player pass through
      (or push) enemies during a dodge, or should THE DEEP's arena be wider?

## Found with the Meshy remake plan (Dec 15, 2026)

- [ ] **Lit props: keep a Meshy model's own texture?** `tools/glb_to_mesh.gd` saves prop meshes without materials, and the lit shader paints its own rust and plate, so a Meshy prop only changes shape. Keep its texture in the lit copy (closer to the model, less uniform with the walls), or stay shape-only? See `docs/meshy-remake-plan.md`.
- [ ] **Boss looks before Meshy.** The Meshy boss prompts follow the placeholder descriptions; confirm each boss's look (see "Bosses for Acts 2 to 4") before spending credits on it.

## Art direction (Dec 15, 2026, docs/art-direction.md)

- [x] **Finger bones for Ines, Okafor and Subject 9.** Brian, Dec 15: yes, fingers for the main characters (done: allowed for `char_`, sent by `meshy_api.py rig`; WARDEN-7 keeps none). The remake plan wanted fingers for their grips, but the shared rig has none and `meshy_check.gd`, `meshy_prepare.py` and the import hook refuse a rig with extra bones. Proposed default: no fingers (fists, like WARDEN-7). Fingers mean widening the shared rig in `data/meshy.json` and the checks.
- [x] **Character heights.** Brian, Dec 15: pick them; kept as proposed. Proposed: Ines 1.70 m, Okafor 1.85 m, Subject 9 1.65 m (WARDEN-7 is 2.0 m). Smaller characters are fewer pixels at play size (1 px is about 2 cm).
- [x] **Ines's orange vest vs WARDEN-7's orange.** Brian, Dec 15: ignore WARDEN-7, he's finished; her vest stays as in her prompt file. Both read hazard orange. Proposed: keep her vest to panels and straps so the white hard hat and olive overalls read first. Or change her vest to yellow-green hi-vis (close to sensor green) or another colour.
- [x] **Hub texture size.** Brian, Dec 15: 2048 (done for characters; WARDEN-7 keeps 1024). Characters are imported at 1024 px (`data/meshy.json categories.char.texture_px`); the remake plan proposed 2048 for the hub close-up. Raise it for characters only?
- [x] **Infection spreading by act.** Brian, Dec 15: no, it doesn't (removed from art-direction.md). Proposed: enemies and rooms look more taken over the deeper the act (crew remnants in Act 1, flesh and growth by Act 4). Is that the story's intent?
- [ ] **Pale growth colour.** Proposed `#b8ad9a` (dull bone-white) for the infection on enemies; not in any data file yet.
- [x] **Per-attack boss clips and character extras.** Brian, Dec 15: add them now (done: they play when the model has them; dodge has no gameplay yet; Okafor's Dead_Lying not wired). `EnemyAnimator` plays one `attack` clip for every boss attack, and `CharacterRig` plays only idle, walk and run. The prompt files list extra clips (slam, charge, lash, burrow, Scream, Beacon_Drop, Dead_Lying, strafes, flinch, dodge). Make them now and wire them later, or only make what plays today?

## 3D title scene (Dec 15, 2026, docs/title-scene.md)

- [x] **Menu font.** Dec 15 (hub/title art pass, Brian asked to match the reference): titles, headers and buttons now use our own bold condensed Xeno Block; body text keeps Xeno Sensor.
- [ ] **Title scare.** Should the hidden Drifter step into the tube light now and then, or stay as red points only?
- [ ] **Button sounds.** Which sounds for hover and select once the horror audio pack lands?
- [ ] **Meshy Agent WARDEN rig.** The Meshy desktop agent's newer WARDEN-7 (`warden-game-animated.glb`) uses a 54-bone custom rig, not the shared 24-bone Mixamo rig in `data/meshy.json`. Retarget its clips onto the shared rig, or move the game to the new rig?

## Less green around the player (Dec 15, 2026)

- [x] **Pulse wave-front ring and floor grid.** Answered Dec 15: keep both (user: "push as is"). The radar wedge, range rings and heading ring are now hidden (`data/view.json`). Still on: the glowing ring that runs out with each pulse (`fx.json wave_front`) and the faint green floor grid. Hide those too for an even darker screen, or keep them as the pulse's feedback and the sense of floor?

## Hub and title lab (Dec 15, 2026, docs/art-direction.md "Hub and title lab")

- [ ] **Body text font.** The reference's body text is a clean, plain bold sans; ours is the thin monospaced Xeno Sensor. Draw a proportional sans for body text, or keep the sensor look for small text?
- [ ] **Pod glow on the character.** The green light inside the pod tints WARDEN-7's orange. The reference keeps him orange with a green rim. Less glow (darker pod) or keep the tint?
- [ ] **One lab or two rooms.** The hub and the title now share one lab. Should the title get its own room later (the old pump hall), or stay in the lab?

## Music (Dec 15, 2026, Brian: "Start the music")

- [ ] **Mood per act.** First pass: pump halls pipes and a heartbeat, crew quarters a detuned music box and strings, survey labs hum and data blips, cavern rumble, breath and a buried choir (`docs/08-art-audio.md`, Music). Keep, or a different colour for an act?
- [ ] **Levels.** Every `data/music.json volume_db`, `crossfade_s` and `duck_db` is a first guess from measured loudness. Tune by ear on headphones and speakers.
- [ ] **After a boss.** The boss's death switches to the quiet loadout cue at once. Keep, a sting first, or silence until the loadout opens?
- [ ] **Recorded or composed music.** Keep the synthesized stems, or swap in CC0/CC-BY tracks (or a composer) later? The file names and `data/music.json` take any Ogg loop.

## Hub redesign (Dec 15, 2026)

- [ ] **Hub sounds.** The plan wants a CRT click on tab changes and hover / buy sounds; no UI sounds exist yet (same question as the title's button sounds).
- [ ] **Sliding selection bar.** Should the highlight slide between rows, or jump as it does now?
- [ ] **LOCKED badge.** The row shows LOCKED and the detail box says why; is that enough, or should the row name the requirement?
- [ ] **Confirm threshold.** Is 50 data the right point for press-twice?
- [ ] **Slime models.** Keep the placeholder puddles and drips, or make a Meshy slime set?
- [ ] **Logo drip.** The plan allowed one drip on the hub logo; none is drawn now.
- [ ] **Clean font.** The hub uses DejaVu Sans (permissive, a little wider than the mockup's face). Keep it, or pick a narrower MIT / CC0 face?
- [ ] **Mockup words.** The mockup shows ENTER on START RUN, ROTATE for A / D and the detail title STATION COMMS RELAY. The hub shows the real keys and the row names. Should rooms get longer display titles?

## Settings (Dec 15, 2026, Brian's task 1)

- [ ] **Fullscreen by default?** The game still opens windowed (`data/settings.json defaults.window_mode`). Switch to fullscreen for players?
- [ ] **Aim assist.** If yes (see the gamepad aim assist question), add a strength slider on the GAME tab.
- [ ] **Brightness range.** 50% to 150% is a first guess (`data/settings.json ranges.brightness`). Check on a real screen.

## Enemy bodies (Dec 16, 2026)

- [ ] **Body colour.** Dead bodies repaint in the same red as live enemies when a later pulse reaches them. Keep red, or give the dead their own colour (grey, dim red) so they don't read as threats?
- [ ] **Bodies and the passive sweep.** Only pulses repaint bodies now; should the short-range passive sweep show them too?

## Map memory (Dec 15, 2026, docs/06-progression.md)

Brian (Dec 15): scanned areas stay on the minimap permanently, no outline on the ground. Built that way with first-guess
answers to the rest; every number is in `data/map_memory.json` and `data/view.json memory_color`.
Dec 17: Brian asked for no faint green lines on the minimap, only the lidar scans, so `show_on_minimap` is off (rooms are
still recorded). Open: should the map keep the scanned dots themselves permanently instead?

- [ ] **What counts as scanned.** Today a room is kept when you fire a pulse while standing in it. Should rooms the pulse
      wave reaches from a doorway count too (more generous, costs a per-room hit check)?
- [ ] **Room outline or the real dots.** The map keeps the room's wall outline, not the scanned dots themselves.
      Keeping the dots would need an accumulation texture per floor. Is the outline enough?
- [ ] **Unlock.** Always on today. Should it be a hub room or perk you buy (for example comms or a "cartographer" perk)?
- [ ] **Heat.** Should a heat level turn map memory off for a harder run?
- [ ] **Look.** A solid line `line_width_m` 0.6 at `strength` 0.5 in `#1f6e3c` (palettes follow). Brighter or fainter?
- [ ] **Does memory fade.** Should a room fade from the map if you skip it for a few runs?
- [ ] **Generated floors.** Rooms are named by floor id and room node name. If floors are ever generated, rooms need a
      stable id from the generator seed.

## Hand flares (Dec 16, 2026, Brian's task list)

- [ ] **Crafting.** Design mentions making flares from scrap; there are no workbenches yet. Add crafting when workbenches exist, or keep flares as drops only?
- [ ] **Numbers.** 1 flare at run start, cap 3, drop weight 1, 8 m light for 6 s, 9 m throw: all first guesses. Tune in play.
- [ ] **Landing noise.** The landing is a 4 m noise. Keep, louder, or silent?
- [ ] **Light in flight.** `pickups.json flare.lit_in_flight` is off (lights only after landing). Try it on in play?
- [ ] **Enemy reaction to light.** Enemies don't seek or flee the flare today (see "should enemies hate or seek light?").

## Tactical gait (Dec 17, 2026)

- Keep the sprint key, or slow movement only? Should sprint cost something besides noise (stamina, no shooting)?
- Aim-slow on fire and focus beam (x0.7): keep, or only on the focus beam?
- The walk clip plays up to 1.6x its rate at the new walk speeds (some foot slide); a slower walk or a tactical walk clip from Meshy?

## Enemies faster than a sprint (Dec 17, 2026)

Since walk and sprint were halved, the Stalker (4.2 m/s), Swarm (3.6) and Mimic (2.8) outrun every character's sprint (2.3 to 2.8), and so do most bosses. Slow them to match, part way, or keep them faster? **Answered Dec 17:** Brian halved the Stalker, Mimic and the act 1, 2 and 4 bosses and slowed the Swarm by a third (see docs/decisions.md).

## Arena lock on the other bosses (Dec 17, 2026)

The foreman (Act 1) now sleeps until you enter his room, which then locks until he dies. Should the Act 2 to 4 boss floors do the same? `BossArena` works on any room and boss; only Act 1 has one so far. **Answered Dec 17:** Brian: "Just the foreman". Acts 2 to 4 stay as they are.

## WARDEN-7's Mixamo motion (Dec 17, 2026)

- [x] **Sprint clips.** Answered Dec 17 (Brian: "Find a way to fix the code so it can line up with the animations"): WARDEN-7 now walks at 2.0 m/s and sprints at 5.5 m/s, the clips' own speeds.
- [ ] **WARDEN-7's sprint vs enemies.** At 5.5 m/s he outruns every enemy's walk (fastest the Swarm, 2.4) by over 2x; only the Listener's charge (6.5) and the Stalker's lunge (11) are faster. His walk (2.0) is slower than the Stalker (2.1) and the Swarm. Scale the maps, or the enemies, to suit?
- [ ] **Ines vs WARDEN-7.** Ines walks a little faster (2.05 vs 2.0) but sprints at 2.77 m/s, half his 5.5. Give her clip-matched speeds once she has her own Mixamo clips?
- [ ] **Run forward-left foot slide.** The `run_fl` clip's planted foot slides about 0.75 m/s at any speed set for it (the other run directions 0.3 to 0.5). Live with it, mirror `run_fr` into it in the bake, or add foot locking?
- [ ] **Aim slow.** Holding fire still slows him to 0.7x, so the walk clips play at about 0.65 rate while aiming. Keep it?
- [ ] **Walking death.** `death_walk` travels 2.8 m forward with the root kept. Keep the stumble, or use a standing death while moving?
- [ ] **Death length.** The Mixamo deaths run 2.8 to 3.7 s, longer than `death_s`. Does the death screen wait for them?
- [ ] **Left forearm.** In a few frames of the walk and the stance the left forearm grazes the rifle by 1 to 3 points (the test samples every 7 frames and sees none). Retune `elbow_pole_l`?
- [ ] **Ines, Okafor, Subject 9.** They keep their Meshy clips. Bake Mixamo clips for them too once their rigs match?

## Emotes (2026-12-17)

- The six dances come from Mixamo, whose terms allow free use in games but are not MIT, CC0 or CC-BY (CLAUDE.md rule 7). Keep them, or swap for CC0 clips later?
- Emotes in the hub too, and for the other characters?

## Ines Varga's Meshy model (agent/ines-model, 2026-12-16)

- [ ] **Crouch.** Her Meshy file has a Crouch clip, but the game has no crouch. Add a crouch (sneak) state, use it for something else (the beacon pick-up?), or drop the clip?
- [ ] **Clip quality.** Walk_Back, the strafes, Stairs_Down, Hit_Flinch and Beacon_Drop are procedural bakes from her own clips. Good enough, or replace them with Meshy clips (credits) or hand-keyed ones?

## Meshy kit props (Dec 16, 2026, agent/world-art)

- [x] **Mimic and the new lockers.** *Answered Dec 18:* the Mimic is now a vending machine (see below). `kit_lockers` now draws a Meshy model (three dented lockers, shape only). The Mimic's lit look was made to match the old Blender lockers, so a lit Mimic no longer matches the lockers beside it until the Mimic is remade (in the dark the pulse still paints the same colliders). Remake the Mimic from the Meshy lockers, or keep the two apart?

## Logs on crew bodies (Dec 16, 2026, agent/world-art)

- [ ] **Log text and crew names.** The six body logs in `data/story.json` are `[PLACEHOLDER]` drafts (two each for pump workers, crew quarters residents and survey technicians, no names). The real text, and whether a body log names its owner, are still to be written.
- [ ] **How the player notices a log-carrying body.** Guessed: the log is a small case (0.3 x 0.4 x 0.25 m) lying 0.8 m off the body's side, painted in the pickup colour with the label CREW LOG when a pulse hits it, like every pickup. Should the body itself look different in the scan (a different point colour, a glint, a sound), or should it stay this quiet?
- [ ] **What it looks like and says when taken.** Guessed: the dog tags' pickup sound, no toast; the log shows up in the run summary's logs and in the hub's LOGS tab. A "log found" line on the HUD?
- [ ] **Rarity.** Chance 0.1 a body, at most one a run (`data/story.json body_logs`). With 1 to 2 bodies a floor most full runs will carry one; lower the chance, or raise the cap once there are more logs?
- [ ] **Which bodies.** Every crew body can carry one; should some be marked (a named crew member's body, a fixed body per act) instead of a roll?

## Vending machine Mimic (Dec 18, 2026, claude/project-thread-yozqg3)

- [ ] **Leg count.** The Meshy model has four legs; spiders have eight. Keep four (reads clearly from above), or remake it with more?
- [ ] **Size.** It is scaled to 1.6 m to fit the old locker collider (0.9 x 1.6 x 0.9 m); unscaled it is 1.9 m. Keep 1.6, or grow the collider?
- [ ] **Disguise footprint.** The disguise prop is 0.91 x 0.71 m inside a 0.9 m deep collider, so a pulse paints a slightly deeper box than the machine. Fit the collider to the prop?
- [ ] **Directional hits.** Flinches are not picked by the side the hit came from. Add left/right/back flinches?
- [ ] **Side-flip death chance.** `death_flip` plays on 35% of deaths. Right amount?

## Ines's motion (2026-12-18)

- [ ] **Her sprint pace.** Her sprint (2.77 m/s) is half WARDEN-7's, so her run clips are a jog with a shortened stride. Keep the jog, or raise `sprint_speed_mult` (a design change)?
- [ ] **Her walk speed.** 2.05 m/s plays the carried walk clips at 1.09 times. Tune after a look in play.
- [ ] **Re-bake from the packs.** The carried clips use WARDEN-7's speeds scaled by hip height; the Mixamo packs are not on this PC. Re-bake from them for exact foot speeds?
- [ ] **The gun's weight numbers.** Droop, lag, swing-through and recoil settle (`weapons.nail_gun.weight`) are first guesses, set by tests, not by eye. Look in play.
