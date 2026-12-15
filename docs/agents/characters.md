# Characters agent

Branch `agent/characters`. Task: the last two playable characters from `docs/04-characters.md`, Sgt. Okafor
and Subject 9, with their unlock rules (the user's request: placeholders everywhere, for a playtest).
State: built and tested. Every name, number and line is a placeholder.

## Done

- 2026-12-15 Sgt. Okafor (`characters.json okafor`): pump shotgun (`weapons.json pump_shotgun`, pellets in
  `Gun`); `MotionTracker` (`scripts/player/motion_tracker.gd`) in place of the lidar; Flare gun
  (`scripts/player/flare.gd`, `Abilities`). Test: `test_player_okafor` (27 checks).
- 2026-12-15 Subject 9 (`characters.json subject_9`): bolt pistol; `Echolocation`
  (`scripts/player/echolocation.gd`); Scream (`Abilities`, `Enemy.on_stun`); `Heartbeat`
  (`scripts/player/heartbeat.gd`). Test: `test_player_subject_9` (25 checks).
- 2026-12-15 Unlocks: `CharacterUnlocks`, `CharacterUnlockTracker` (`scripts/progression/`), keepsake
  pickup `okafor_dog_tags`, hub skips locked characters, HUD shows the tracker. Test:
  `test_character_unlocks`. `_unlock_all_for_playtest` is on.

## Next

- Playtest both kits; answer the questions in `docs/open-questions.md` ("Found with Sgt. Okafor and Subject 9").
- Sounds for the new hooks (audio agent); Okafor's body and a hub line for locked characters (hub agent).
