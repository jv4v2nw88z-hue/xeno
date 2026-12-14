---
name: tune
description: Change Xeno tuning values (pulse, enemies, characters, mods, view) in data/*.json only, and log design changes. Use when asked to make something faster, slower, longer, louder, brighter, or to try a different number.
---

# Tune

Tuning lives in `data/*.json`. This skill never edits scripts, scenes or shaders.

1. **Find the key.** Search `data/` for it. Design values are documented in
   `docs/03-lidar-system.md` (pulse), `docs/04-characters.md`, `docs/05-enemies-director.md`,
   `docs/06-progression.md` and `docs/08-art-audio.md`.
   - If no key exists for what is asked, stop and say so: adding a key needs code that reads it, which
     is a `/new-system` job, not tuning.
2. **Change only the value.** Keep the JSON valid (check with `python -c "import json; json.load(open('data/pulse.json'))"`).
3. **Decide whether it is a design change.**
   - A *design change* moves a value that appears in a design doc table (for example pulse range
     30 m, cooldown 3 s), or changes how the game feels in a way a playtester would notice.
   - An *engineering change* moves a prototype knob (ray budgets, point size) or a value listed under
     `_placeholder`.
4. **For a design change**, add an entry to `docs/decisions.md`:
   ```
   ## YYYY-MM-DD: <setting> <old> → <new>
   - **Why:** <playtest note or reason>
   - **Alternatives:** <other values considered>
   ```
   and update the value in the design doc's table so docs and data agree.
5. **Run headless** (`.\tools\run_tests.ps1`) to make sure nothing that reads the value broke.
6. **Commit:** `tune(<file>): <key> <old> → <new>`.
