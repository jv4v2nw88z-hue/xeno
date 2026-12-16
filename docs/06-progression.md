# Upgrades and meta progression

Within a run you build a scanner and a loadout; between runs you rebuild the base and learn the story.
Losing a run costs your build, not your progress.

## In a run

- **Scanner mods** (the main build choice): every 2 to 5 cleared floors you pick a new mod or raise one
  you hold, from 3 cards. You hold at most 5. Longer range, faster wave, quick recharge, long memory,
  wide sweep, echo (a free second pulse), ricochet (pulses bounce off walls), heatmap (dots coloured by
  enemy proximity), ghost trail (tagged enemies leave a path). Alongside them, stat boosts for the
  weapon and the body: more damage, faster reload, faster fire, a tighter lens (pulse and sweep range),
  faster movement, more health. Each upgrade has a rarity (common, rare, prototype): rarer ones are
  offered less often and are stronger or stranger. The pick is three animated cards, dealt face down
  and turned over, in the lidar HUD look. Listed in [`data/mods.json`](../data/mods.json).
- **Story upgrades:** now and then the story gives a free, permanent upgrade that doesn't count towards
  the 5. The first floor gives the auto scanner (a short, quiet scan around you every few seconds).
- **Weapons:** found in lockers and dropped by elites. Ammo is scarce and weapon-specific.
- **Arcade pickups**, in the spirit of Dead Ops power-ups but rarer: Overcharge (unlimited pulses for
  10 s), Floodlight (the whole room lit for 8 s), Decoy, Medkit, Nuke-style EMP that clears the screen.
- **Scrap:** crafted at workbenches into batteries, flares, ammo and traps.

## Between runs (the hub)

- **Base rooms** unlocked with salvaged data: workshop (new mods enter the pool), med bay (start with
  more health), comms (unlocks story logs and hints).
- **Character perks:** each character gets a small skill tree, about 8 nodes.
- **Map memory:** rooms you scanned in earlier runs show as faint outlines on later visits. The world
  remembers, and so do you.
  Built 2026-12-15 (`scripts/levels/map_memory.gd`); open choices in `open-questions.md` "Map memory".
- **Heat levels** (like Hades' Pact of Punishment): optional modifiers for harder runs and better
  rewards.
- **Shop** (the user's request, 2026-12-15): salvaged data also buys outfits for each character,
  skins for each weapon, and small permanent percentage buffs unique to each character. Names,
  prices and percentages are placeholders (`data/shop.json`).

## Open questions

- Effect sizes for every mod: placeholders in `data/mods.json`, to be playtested.
- Pickup drop rates, weapon list, crafting recipes.
- Hub upgrade costs in salvaged data; the perk trees; the list of heat levels.
