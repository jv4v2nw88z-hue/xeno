# Playtest log

One entry per session, newest first. Use the `/playtest-notes` skill to turn rough notes into an entry.

## Template

### YYYY-MM-DD: short title

- **Build / commit:** `abc1234`
- **Scene:** `scenes/tests/...`
- **Who played:** name, and whether they had seen the game before
- **Session length:** minutes
- **What felt good:**
  -
- **What felt wrong:**
  -
- **Changes to try** (ranked, at most 5):
  1.

## Entries

### 2026-12-15: end-to-end bot playtest

- **Build / commit:** `0df67ac` plus fixes `a026250`, `d3c899f`, `7aaada3`, `df980bc`
- **Scene:** `tools/playtest/e2e_bot.tscn` (title to hub to every floor to ending)
- **Who played:** the end-to-end bot (not a person); full report in `docs/playtest/report-2026-12-15.md`
- **Session length:** about 2.5 hours of game time over 11 sessions, all four characters
- **What felt good:**
  - Every screen works with keys only; save at the loadout and resume keeps upgrades and health
  - All 13 floors, 4 acts, an ending and the summary play through with no crash or softlock
- **What felt wrong:**
  - Bosses outlast the ammo: the bot ran dry at 6% (Act 1) and 49% (Act 2) with nothing to pick up
  - THE FOREMAN killed 3 of 4 fresh characters in under 45 s
  - The debug overlay and a black band at doorways spoiled the look (both fixed)
- **Changes to try** (ranked, at most 5):
  1. A way to restock ammo on boss floors
  2. Softer first boss phase or a safe room before the boss
  3. Show when a boss is exposed
  4. A scarier low-ammo warning
  5. Count Okafor's tracker pings in the summary
