# Art and audio direction

The game runs in two visual layers: a green-on-black sensor view most of the time, and short bursts of
the real, lit 3D scene when there is light. Sound carries most of the fear.

## Sensor layer (default)

- Black background, faint green grid, range rings in metres and a heading marker, as in screenshot 1.
- Walls are white or pale green dots; older dots dim and shrink.
- Enemies are red, with a bracket outline and an X/Y and distance tag.
- Pickups and doors use one accent colour (amber) so they read instantly.
- Small CRT touches: scanline flicker, a slight chromatic split when hit.

## Lit layer (flares, fire, safe rooms)

- Low-poly industrial 3D: diamond plate, pipes, barrels, crates, as in screenshot 2.
- The characters always show as lit models, so the player never loses their own avatar.
- Lit moments are rare on purpose; they should feel like a relief and a risk.

## Audio

- Each pulse has a distinct sonar ping; its echo returns later from far walls.
- Enemy sounds are placed in 3D, often outside the scanned area.
- Music is a low drone that layers in percussion as the threat meter rises, and drops out before a scare.
- Silence is a tool: the drone cuts out when a Stalker is close.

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

## Readability

Enemies are marked by shape and pulse rhythm as well as colour, so the view works for colour-blind
players. Point colours are shader uniforms set from [`data/view.json`](../data/view.json), so a
colour-blind palette is a data change.

## Open questions

- Art source: custom models, asset packs, or AI-generated models cleaned up by hand
  (see [open-questions.md](open-questions.md)).
