# Art and audio direction

The game runs in two visual layers: a green-on-black sensor view most of the time, and short bursts of
the real, lit 3D scene when there is light. Sound carries most of the fear.

## Sensor layer (default)

- Black background, faint green grid, range rings in metres and a heading marker, as in screenshot 1. Range rings, heading marker and the radar wedge are hidden since Dec 15, 2026 (Brian: less clutter, more horror); `data/view.json` flags bring them back.
- Walls are white or pale green dots; older dots dim and shrink.
- Enemies are red, with a bracket outline and an X/Y and distance tag.
- Pickups and doors use one accent colour (amber) so they read instantly.
- Small CRT touches: scanline flicker, a slight chromatic split when hit.

## Lit layer (flares, fire, safe rooms)

- Low-poly industrial 3D: diamond plate, pipes, barrels, crates, as in screenshot 2.
- The characters always show as lit models, so the player never loses their own avatar.
- Lit moments are rare on purpose; they should feel like a relief and a risk.

## Cel-shaded lit layer (art style, Dec 15, 2026)

Brian's direction: everything that is lit is drawn **cel-shaded**, like an inked horror comic, while
the lidar look stays exactly as it is. The style reference is the hub key art Brian shared
(`hub-reference.png`, kept outside the repo in the project folder): an illustrated, grungy,
rusted station, green "Matrix" code rain and CRT green on black, slime dripping off steel frames, and
the orange WARDEN-7 robot drawn with heavy black ink lines, flat shading in two or three tones and a
hard green rim from the tube light behind it.

**How the two looks share the screen.** Dark is still the default, and in the dark the world is only
the point cloud: dots, the grid, red tags. Nothing about the points, their colours or their shaders
changes. The cel look appears only where there is real light, and only inside its reach:

- flares, the Floodlight power-up, the safe room and gunfire (the lit moments above);
- the player's own close light (below);
- the playable characters, who are always lit by their own lamp.

Inside a light, models (characters, enemies, bosses, props, walls) are drawn with:

- **Banded light.** Three flat bands (lit, mid, shadow) instead of smooth shading; the light's falloff
  steps too, so a pool of light ends in rings, not a gradient. The step between bands is a little soft.
- **Ink outlines.** A black line around characters, enemies, bosses and props (inverted hull). Walls and
  floors get none, so the room reads as a backdrop. Outlines stop at the light's edge with the model.
- **Hard rim.** A thin green-white rim on edges turned away from the camera, the tube-light edge in the
  reference. Wet flesh also gets a small hard highlight; metal, walls and floors don't.
- **Grungy hand-drawn paint.** Ink hatching in the mid tones, speckles and scratches in the paint, rust
  streaks and grime (from the earlier lit look), so surfaces look drawn rather than rendered.
- **Palette.** Rusted greys and browns for the station, hazard orange and yellow for the crew, dark wet
  reds and browns for flesh (enemies keep about a third of their model's own paint), warm sodium light
  from flares and the player, green-white for rims and the sensor. The screen grade (vignette, grain,
  scanlines) sits on top of both looks.

The character models use the engine's own toon shading (two tones, a rim and the same ink outline),
so outfits and weapon skins keep working; the lit copies use the three-band shader. All numbers are in
[`data/fx.json`](../data/fx.json) `toon`, and `toon.enabled` false brings back the smooth look.

Later passes (see [open-questions.md](open-questions.md)): hand-painted textures for the models
themselves, a screen-space ink line instead of hulls (no gaps at hard corners), and drips of slime on
props as in the reference.

## The player's close light

A small, warm, flickering pool of light follows the player: about 2.4 m across from a light 1.2 m above
their feet ([`data/fx.json`](../data/fx.json) `lit.player`). It shows the floor at their feet and
anything within arm's reach as a lit, cel-shaded model, so a monster that gets this close is finally
seen as it is, not as dots. It flickers like a weak bulb and dips now and then. It goes out when the
player dies. It makes no noise and enemies don't react to it (open question).

## Menu style: grungy horror with code rain (Dec 15, 2026)

Brian's reference: [references/hub-reference.jpg](references/hub-reference.jpg) (the hub). Menus look
like a derelict control room taken over by something alive, seen through old green terminals:

- **Panels** sit in rusted, riveted steel frames ([`data/ui.json`](../data/ui.json) `grunge.frame`). Tab
  bars and hint strips use a slimmer plate (`grunge.plate`). Since the hub redesign (Dec 15, 2026) the hub
  panels carry no slime: the slime lives in the 3D lab instead (puddles on the floor and drips down the
  walls, [`data/lab.json`](../data/lab.json) `slime`), and the title logo keeps its drips. The hub v2 look
  ([references/hub-reference-v2.jpg](references/hub-reference-v2.jpg)) uses a clean sans (DejaVu Sans) for
  every word but the XENO logo, thin bordered cards for rows, chips and the heat, line icons, and key caps.
- **The main action** (START RUN, RESUME) is a lit slime-green plate with leaning yellow and black hazard
  stripes at each end; other choices are hazard plates.
- **Code rain**: columns of falling green glyphs behind every menu, faint, brightest at their heads
  (`grunge.code_rain`).
- **The room**: title and hub stand in a dark derelict room (rusted walls, pipes, sagging cables and old
  CRT monitors that flicker, `grunge.room`).
- **The XENO logo** glitches: a soft green glow, two offset ghost copies, scan rows and now and then a
  horizontal tear ([`data/title.json`](../data/title.json) `logo`).
- **The hub's character** stands in a glass capsule: a see-through tube with a green rim, falling code on
  the glass, a rising scan line, hazard-striped steel base and lid and a green glow, wearing the equipped
  outfit and weapon skin ([`data/shop.json`](../data/shop.json) `preview.capsule`).
- **The hub** is one terminal panel on the left (4 tabs: BASE, UPGRADES, LOCKER, LOGS; a list in two
  columns, name and cost; a detail box under it), a dock under it with the heat row and START RUN, the
  character plate under the pod and one hint strip at the bottom that names each key for the device you
  last used. Costs are amber, what you can't afford red, owned and locked rows dim, and a small amber dot
  marks a tab with something new. Opening the hub flickers the panels on like old monitors; switching
  tabs flickers the list. On LOCKER the camera eases a little toward the pod so you see what you try on
  ([`data/hub.json`](../data/hub.json) `ui`, [`data/ui.json`](../data/ui.json) `terminal`).
- **The in-run HUD** only gets the rusted plates on its readouts; it stays small and outlined so it reads
  over the point cloud.

Everything is drawn by our own shaders (`shaders/ui_*.gdshader`), no images. Colours come from the theme,
so the colour-blind palettes recolour the rust, slime and code too. The menu shots beside the reference
are in [references/](references/).

## Audio

- Each pulse has a distinct sonar ping; its echo returns later from far walls.
- Enemy sounds are placed in 3D, often outside the scanned area.
- Music is a low drone that layers in percussion as the threat meter rises, and drops out before a scare.
- Silence is a tool: the drone cuts out when a Stalker is close.

## Music (2026-12-15, Brian: "Start the music")

- **One cue at a time, kept across scenes.** The `Music` autoload plays a looping cue and crossfades
  to the next (`data/music.json crossfade_s`, or a cue's own `fade_in_s`). Cues: title, hub, one per
  act (`act_1`..`act_4`), one per boss (`boss_1`..`boss_4`), loadout (after a boss and between acts),
  ending (last boss down or a cleared run) and run over (death).
- **The threat layers stay.** A run cue has three stems in step: bed, tension, danger. The player's
  `MusicDirector` sets their gains from the threat, a surge, a close Stalker, a scare and death, as
  before; the bed is the drone.
- **Room for the scan.** Every stem has a notch around the ping (about 185 Hz) and nothing under
  28 Hz, and each pulse or tracker ping ducks the music by `duck_db`.
- **Mood per act** (first pass, all synthesized by `tools/gen_music.py`): pump halls is pipes,
  pumps and a heartbeat, then toms; crew quarters is a detuned music box over a low hum, with
  strings when it gets bad; survey labs is instrument hum and data blips, then an arpeggio and
  glitches; the cavern is rock rumble, breathing and a buried choir, with slow drums that turn to
  pounding. Boss cues drive harder in their act's key (drone, ostinato, drums, then stabs). Title
  is a cold swelling cluster with distant bells; the hub is the lab at rest; the loadout is a
  breather; the ending is two chords with bells and a far choir; run over is a drone and four slow
  falling notes.
- Every loop is seamless (checked on the decoded file: `tools/gen_music.py --check`).

## Horror sound pass (2026-12-15, the user's direction)

The user asked for an eerie, deep sound: "deep dark tones in a wet and empty dark room with slight
echoes". How it is built:

- **The room:** every bus carries a reverb (`data/audio.json bus_effects`, put on the buses by
  `RoomAcoustics`): a large, dark concrete hall with a short pre-delay echo. Enemies and ambience are
  wetter than the player's own sounds; the SFX and Enemies buses also roll off the high end.
- **The scan:** a deep sonar pulse (about 185 Hz over a 38-70 Hz sub thump, was 1,480 Hz) that
  echoes back four times, darker each time, over a long tail. Wall echoes are low and smeared.
- **Footsteps:** boots on a wet concrete floor (heel, grit, a splash of bubbles), four variations a
  character, never the same twice running. The Drifter drags through standing water.
- **The halls (`AmbientDread`):** a looping room tone (distant pump rumble, mains hum, a pipe
  groaning), drips in 3D around the player, and now and then a long, low groan in 3D: often from
  roughly where a real enemy is (offset a few metres, so you can't pin it down), otherwise from out
  in the dark. More often at high threat. None of it is a noise enemies hear.
- **Everything else** (gun, pickups, enemy cries, abilities, music percussion) is pitched down and
  darkened from its old version; the drone is now E1 (41 Hz).
- All synthesized (`tools/gen_horror_sfx.py`). Free sound libraries were not reachable from the
  build machine; a CC0 or CC-BY sound can replace any file by keeping its name.

## Kill and gun sounds (2026-12-17, Brian: "more like a horror game", 3 per enemy)

- **Kills:** every enemy type dies with one of three cries of its own
  (`assets/audio/sfx/death/<type>_1..3.wav`, listed in `data/audio.json death_cries`), picked at
  random and never the same twice running (`SoundSet`, shared by every enemy of a type). Each is a
  wet, choking death: a voiced shriek or gurgle shaped by vowel resonances, a growl, flesh and bone
  layers, and a body landing. The Drifter chokes and gurgles; the Sponge is a bloated wet rupture;
  the Stalker shrieks and clicks; the Mimic's human voice breaks into something else; the Listener
  rattles and screeches; a Swarm member pops like a sac. The four bosses get long, layered deaths
  (THE FOREMAN groans through metal, THE HOST is a choir of voices dying out, THE ARRAY is
  electrical and mechanical failure, THE DEEP a sub-bass roar sinking away).
- **Guns:** each character's gun fires one of three shots of its own
  (`assets/audio/sfx/weapons/<weapon>_1..3.wav`, `data/weapons.json sounds`) at its own level
  (`sound_volume_db`): WARDEN-7's assault rifle a sharp, tight crack; Ines's nail gun a pneumatic
  thunk and hiss; Okafor's pump shotgun a heavy boom with the pump rack; Subject 9's bolt pistol a
  hard, punchy snap.
- Short tails only: the room reverb comes from the buses. Made by `tools/gen_combat_sfx.py`, which
  checks that the three of a set differ, that no two types sound alike, and that loudness and
  peaks stay even (`--preview DIR` writes listening reels). Any file can be swapped for a CC0 or
  CC-BY sound by keeping its name.

## Readability

Enemies are marked by shape and pulse rhythm as well as colour, so the view works for colour-blind
players. Point colours are shader uniforms set from [`data/view.json`](../data/view.json), so a
colour-blind palette is a data change.

## Open questions

- Art source: custom models, asset packs, or AI-generated models cleaned up by hand
  (see [open-questions.md](open-questions.md)).
- Whether the close light should give the player away (see [open-questions.md](open-questions.md)).
