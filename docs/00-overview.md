# Xeno: overview

_Working title: Xeno. Lidar roguelike shooter._ Design by Brian Tomlinson, Dec 14, 2026.

## Pitch

A top-down roguelike shooter set in total darkness: you see the world only as a lidar point cloud, and
every scan pulse that shows you the enemies also tells them where you are. It plays with Dead Ops
Arcade's camera and twin-stick controls, but at survival-horror pace, with a story told across runs.

## The two reference screenshots

The original design doc was built around two reference screenshots. The images are not in the repo;
this is what they set.

- **The sensor view (screenshot 1).** A dark green grid, range rings marked in metres, a heading label
  ("0° FRONT"), white point-cloud walls and red contact blips with X/Y and distance readouts. This
  becomes the game's default view and HUD language.
- **The play view (screenshot 2).** A steep top-down camera, an armoured robot with orange lights and a
  rifle, diamond-plate floors, barrels and crates. This is what the world looks like when it is lit,
  briefly, by a flare, muzzle flash or a lit safe room.

Since Dec 15, 2026 everything that is lit is drawn **cel-shaded** (banded light, ink outlines, a hard
green rim, grungy hand-drawn paint), after Brian's illustrated hub key art; the lidar point cloud in the
dark is unchanged. See [08-art-audio.md](08-art-audio.md), "Cel-shaded lit layer".

## Design pillars

1. **You only see what you scan.** Dark is the default. The lidar is your eyes, your weapon and your biggest risk.
2. **Arcade hands, survival pace.** Twin-stick controls and Dead Ops-style power-up pickups, but fewer, deadlier enemies, and ammo and battery that run short.
3. **Every run tells part of the story.** Logs, bodies and scanned rooms reveal what happened, a piece at a time.
4. **Four ways to see.** Each playable character scans differently, so each changes how a run plays, not just the numbers.

## Design docs

| Doc | Contents |
| --- | --- |
| [01-references.md](01-references.md) | Reference games and what to take from each |
| [02-core-loop.md](02-core-loop.md) | Run structure, floors and acts, pacing |
| [03-lidar-system.md](03-lidar-system.md) | Passive sweep, pulse, focus beam, the horror rules, tuning |
| [04-characters.md](04-characters.md) | The four playable characters |
| [05-enemies-director.md](05-enemies-director.md) | Enemies, the AI director, horror tools |
| [06-progression.md](06-progression.md) | In-run build and between-run meta progression |
| [07-story-world.md](07-story-world.md) | Kestrel Station, the four acts, endings |
| [08-art-audio.md](08-art-audio.md) | Sensor layer, cel-shaded lit layer, the player's close light, audio |
| [art-direction.md](art-direction.md) | Style guide for every model: palette, silhouettes, budgets, base Meshy prompt; prompts per model in [meshy-prompts/](meshy-prompts/README.md) |
| [09-tech.md](09-tech.md) | Engine choice, lidar rendering, performance target |
| [10-roadmap.md](10-roadmap.md) | The five phases and their gates |
| [11-asset-pipeline.md](11-asset-pipeline.md) | Asset sources, Blender, export rules |

## Working docs

| Doc | Contents |
| --- | --- |
| [tasks.md](tasks.md) | Checklist for the current phase |
| [decisions.md](decisions.md) | Decision log |
| [open-questions.md](open-questions.md) | Open design decisions |
| [playtest-log.md](playtest-log.md) | Playtest notes |
| [asset-licences.md](asset-licences.md) | Third-party assets and their licences |
