# Enemies and the AI director

There are fewer enemies than in Dead Ops Arcade, but each is a threat, and each one tests a different
part of the scanner. A director, not fixed waves, decides when they come.

## Enemies

| Enemy | Behaviour | What it tests |
| --- | --- | --- |
| **Drifter** | Slow, shambling, comes in groups of 3–6; goes to the last pulse it heard | Basic pulse-then-move habit |
| **Stalker** | Fast, hunts alone, freezes when a pulse touches it | Whether you pulse again or run |
| **Mimic** | Shows up as wall dots until it moves | Trusting the map |
| **Sponge** | Absorbs pulses and stays hidden; only light or the focus beam shows it | Using flares and fire |
| **Listener** | Blind and deaf to everything but pulses; charges the source | Choosing silence over sight |
| **Swarm** | Small, many, fragile; pours in when the threat meter peaks | The arcade crowd-clearing moments |
| **Act boss** | One per act, in a lit arena with its own scan gimmick | A Dead Ops-style boss fight |

Enemy numbers live in [`data/enemies.json`](../data/enemies.json).

## The director

The director tracks noise, time on a floor and player health. It sends Drifters to noise early, adds
Stalkers as time passes, and calls a Swarm surge when the threat meter peaks. After a surge it forces a
quiet stretch. The pattern is tension, peak, then relief, rather than nonstop waves.

## Horror tools

- Sounds placed off-screen.
- Fake blips on the radar at high threat.
- Lights that flicker off.
- Doors that were open on the last scan and are now shut.

## Open questions

- Threat meter maths: what raises it, how fast, and the surge threshold.
- Health, speed and damage for every enemy (the prototype Drifter uses placeholder values).
