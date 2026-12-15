# scripts/enemies/

Enemy behaviour: the `Enemy` base class (`enemy.gd`) with its `EnemyNavigator`, `EnemyVoice` and
`PackTactics` (flank, cut off, weave, spacing in a crowd) components, one script per type (Drifter, Stalker, Mimic, Listener, Swarm, Sponge), and `PulseTag` (red tags,
full-body shells, disguised mode). The AI director is in `scripts/director/`.
