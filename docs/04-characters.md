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

All four are playable as capsule stand-ins, picked in the hub. Every number is a placeholder in
[`data/characters.json`](../data/characters.json) (weapons in `data/weapons.json`).

- **WARDEN-7:** heat, Overclock, loud steps, the longest pulse.
- **Ines Varga:** dense, long-lasting map that tags from the second sweep, two survey beacons, quiet nail gun.
- **Sgt. Okafor:** pump shotgun (7 pellets); the pulse key pings a motion tracker that tags moving enemies
  through walls, silently, and no lidar pulse or focus beam; the Flare gun lands a flare that lights the
  area with silent scans for 8 s.
- **Subject 9:** bolt pistol; free pulses and every gunshot is a pulse; Scream (a pulse at twice the range,
  a loud noise, stuns enemies within 10 m for 3 s); her heartbeat is a noise below 35 % health.
- **Unlocks:** data rules in `characters.json <id>.unlock` (start, act bosses defeated, item found), saved in
  `user://character_unlocks.json`. Subject 9's "story midpoint" stands in as two act bosses; Okafor's dog
  tags lie on Pump halls 2 (no body yet). `_unlock_all_for_playtest` keeps all four open for now.

## Open questions

- Final names (all four are placeholders).
- Numbers for every character: health, move speed, pulse range bonus, heat model.
