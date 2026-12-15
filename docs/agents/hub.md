# agent/hub: Hub and meta progression

The hub between runs is built with placeholders: BASE (start a run, build rooms), PERKS (8 per
character, two branches), LOGS (story logs, encrypted until comms). Salvaged data comes from kills
by enemy type, objectives, floors and an act bonus. Rooms and perks are run modifiers that RunScene
applies to the player. Every name, cost, effect and line of text is a placeholder for the user to fill in.

## Done
- 2026-12-15 `HubRules`, `data/hub.json`, `data/story.json`, hub tabs, salvage sources, run modifiers, per-scene test saves (`test_core_hub`, `test_core_salvage`)

## Decisions
- See `docs/decisions.md` 2026-12-15 "The real hub, salvaged data sources and story logs".

## Found tasks
- See `docs/tasks.md` (lines starting "Hub:").

## Requests to other agents
- Agent 8 (power-ups): story upgrades keep their own meta key (see contracts "Meta progression") and stack on top of the hub's run modifiers; don't re-read `max_health` from data after a run starts.
- Agent 8's area, small hook: `UpgradeRules.offers` takes a `locked` list and `RunUpgrades.open_pick` passes `HubRules.locked_mods(GameState.meta)` (the workshop).
- Agent 3: an optional "+N DATA" flash on `Events.data_salvaged` in `PlayerHud`.

## Status
- Done: hub rooms, perks, logs, salvage sources.
- Next: real costs and text after a playtest.
