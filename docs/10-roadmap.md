# Roadmap

Build the pulse first and nothing else until it is fun; every later phase only starts once the previous
gate passes. Durations are rough estimates for a part-time team.

| # | Phase | Duration | Scope | Gate |
| --- | --- | --- | --- | --- |
| 1 | **Pulse prototype** | 2–3 weeks | Grey-box room, raycast pulse, point buffer, one enemy, 200,000-point stress test | A tester says the pulse feels good with no art |
| 2 | **Vertical slice** | 4–6 weeks | One full floor, WARDEN-7, Drifter, Stalker and Mimic, the director, sensor HUD, audio | A new player clears a floor in 15 minutes without help |
| 3 | **Act 1 demo** | 8–10 weeks | Three floors and a boss, the hub, Ines unlocked, mod pool, saves and settings | Public playtest or Steam demo gets positive feedback |
| 4 | **Full content** | 4–6 months | Acts 2–4, Okafor and Subject 9, story logs, endings, heat levels | Content complete, every ending reachable |
| 5 | **Polish and launch** | about 2 months | Balance, performance, accessibility options, trailer, store page | — |

The prototype is the most important phase: if pulsing in a grey box is not tense and satisfying, no
amount of content will fix it.

## How each feature gets built with Claude Code

1. **Set up the repo once.** A Godot project in Git, with a `CLAUDE.md` that holds the design pillars,
   the working rules and folder rules (`/scenes`, `/scripts`, `/shaders`, `/data`).
2. **Keep tuning in data files.** Pulse values, enemy stats and mod effects live in JSON, so balance
   changes never touch code.
3. **One system per session.** Ask for one thing at a time ("point ring buffer", "pulse noise event",
   "Stalker AI"), with the expected behaviour and a test scene.
4. **Write a test scene for each system.** A small room that shows the feature working, so it can be
   checked in seconds.
5. **Play, then note.** Play for 10 minutes after each feature and write what felt wrong before asking
   for changes (`/playtest-notes` skill).
6. **Commit at every working step**, so a bad change can be rolled back.
7. **Art arrives late.** Grey boxes and placeholder models until the vertical slice gate; the sensor
   view hides most art anyway.

## Scope risk

Four characters, four acts and a story is a lot for two people. Fallback: ship act 1 with two
characters as a demo first.
