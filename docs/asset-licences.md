# Asset licences

Every third-party asset, plugin, font and sound in the repo. Add a row **before** committing the asset.
Only MIT, CC0 or CC-BY are allowed (see `CLAUDE.md`). For CC-BY, put the required credit text in the
"Credit" column; it goes in the game's credits.

| Asset | Path in repo | Source | Licence | Link | Credit | Added |
| --- | --- | --- | --- | --- | --- | --- |
| Placeholder SFX: pulse ping, pulse echo, gunshot, Drifter moan, Drifter death, Drifter attack, player hurt, medkit pickup, battery pickup, reload, dry fire, ammo pickup, power-up pickups, EMP, decoy ping | `assets/audio/sfx/*.wav` | Synthesized for this project by `tools/gen_sfx.py` (no samples or third-party material) | CC0 (our own work) | — | None needed | 2026-12-14 |
| Placeholder SFX: Overclock, WARDEN-7 footstep, Drifter footstep, dodge | `assets/audio/sfx/overclock.wav`, `footstep_warden.wav`, `footstep_drifter.wav`, `dodge.wav` | Synthesized for this project by `tools/gen_sfx.py` (no samples or third-party material) | CC0 (our own work) | - | None needed | 2026-12-14 |
| Placeholder SFX: nail gun, light footstep, survey beacon ping | `assets/audio/sfx/nail_gun.wav`, `footstep_light.wav`, `beacon_ping.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed | 2026-12-14 |
| Placeholder music loops: drone, percussion 1, percussion 2 | `assets/audio/music/music_drone.wav`, `music_perc_1.wav`, `music_perc_2.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed | 2026-12-14 |
| Placeholder SFX: enemy voices (Stalker, Mimic, Listener, Swarm: moan, attack, death; Mimic reveal) | `assets/audio/sfx/stalker_*.wav`, `mimic_*.wav`, `listener_*.wav`, `swarm_*.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed | 2026-12-14 |
| Placeholder SFX: Ines Varga's dodge and hurt, survey beacon drop and pick-up | `assets/audio/sfx/dodge_light.wav`, `player_hurt_light.wav`, `beacon_drop.wav`, `beacon_pickup.wav` | Synthesized for this project by `tools/gen_sfx.py` | CC0 (our own work) | - | None needed | 2026-12-14 |
| Horror sound pass: scan ping and echo, wet footsteps (`footstep_*_1..4`), enemy moans, distant groans (`groan_1..6`), drips (`drip_1..4`), room tone, deeper drone; every other placeholder darkened | `assets/audio/sfx/*.wav`, `assets/audio/ambience/room_tone.wav`, `assets/audio/music/*.wav` | Synthesized for this project by `tools/gen_horror_sfx.py` (no samples or third-party material) | CC0 (our own work) | - | None needed | 2026-12-15 |
