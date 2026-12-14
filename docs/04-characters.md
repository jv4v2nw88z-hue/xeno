# Playable characters

Each of the four characters sees the dark a different way, so picking one changes how you scout, fight
and hide. The robot from screenshot 2 is the starter. The names are placeholders.

| Character | Role | How they scan | Starting weapon | Ability | Weakness |
| --- | --- | --- | --- | --- | --- |
| **WARDEN-7** (the robot) | Tank, starter | Built-in lidar with the longest pulse range; runs on heat, not battery | Assault rifle | **Overclock:** three pulses in a row at no heat cost, once per room | Slow and loud: every footstep makes noise; overheating shuts the scanner off for 5 s |
| **Ines Varga**, survey engineer | Scout, map control | Handheld lidar that paints the densest, longest-lasting map | Nail gun (quiet) | **Survey beacon:** drop a device that pulses on its own and draws enemies to it | Lowest health; her pulse never tags enemies until the second sweep |
| **Sgt. Okafor**, security officer | Hunter | Motion tracker in place of lidar: silent, shows only things that move | Pump shotgun | **Flare gun:** lights a large area with real light for 8 s | Blind to still enemies and to walls beyond passive sweep range |
| **Subject 9**, test subject | Wild card, story lead | Echolocation: every gunshot and shout is a free pulse | Improvised bolt pistol | **Scream:** a huge pulse that stuns nearby enemies | Enemies can hear her heartbeat when her health is low |

## Unlocks

- **WARDEN-7:** at the start.
- **Ines Varga:** after the first act boss.
- **Sgt. Okafor:** by finding his body and dog tags in a run.
- **Subject 9:** through the story's midpoint.

Each has a short personal story arc told through hub conversations.

## In the prototype

Only a capsule stand-in for WARDEN-7 exists. It uses the shared pulse values from `data/pulse.json`
and battery, not heat. Per-character numbers live in [`data/characters.json`](../data/characters.json).

## Open questions

- Final names (all four are placeholders).
- Numbers for every character: health, move speed, pulse range bonus, heat model.
