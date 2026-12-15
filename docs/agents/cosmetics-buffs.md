# agent/cosmetics-buffs: Outfits, weapon skins and character buffs

The user's request (2026-12-15): the money from each run buys player outfits, weapon skins and permanent
smaller percentage-based buffs unique to each character. Salvaged data pays for all three in the hub's
OUTFITS, SKINS and BUFFS tabs. Every name, price, colour and percentage is a placeholder.

## Done
- 2026-12-15 `ShopRules` (`scripts/core/shop_rules.gd`), `data/shop.json`, `GameState.buy_outfit` /
  `buy_skin` / `buy_buff` / `equip_outfit` / `equip_skin` (saved in meta), hub tabs, `HubLookPreview`
  (turning stand-in in character select), RunScene applies buffs and the look once per run.
  Tests: `test_shop_rules`, `test_shop_hub`, `test_shop_run`.

## Decisions
- See `docs/decisions.md` 2026-12-15 "Outfits, weapon skins and character buffs in the hub shop".

## Requests to other agents
- agent/weapon-models: put body meshes in group `cosmetic_outfit` and weapon meshes in `cosmetic_weapon`
  (accent parts: meta `cosmetic_slot = "accent"`; custom shaders: `uniform vec4 cosmetic_tint : source_color`).
  See contracts "Cosmetics and buffs".
- agent/act-loadout: `ShopRules.describe_buffs(GameState.meta, character)` lists the owned buffs.

## Status
- Done. Next: real looks once models land; real prices after a playtest.
