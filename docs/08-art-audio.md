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

## Readability

Enemies are marked by shape and pulse rhythm as well as colour, so the view works for colour-blind
players. Point colours are shader uniforms set from [`data/view.json`](../data/view.json), so a
colour-blind palette is a data change.

## Open questions

- Art source: custom models, asset packs, or AI-generated models cleaned up by hand
  (see [open-questions.md](open-questions.md)).
