---
name: new-system
description: Build one new Xeno game system end to end (plan against docs, implement, test scene, headless run, tasks update, commit). Use when asked to add a system or feature such as "point ring buffer", "pulse noise event" or "Stalker AI".
---

# New system

Build exactly one system per run of this skill. If the request covers several systems, do the first
and add the rest to `docs/tasks.md`.

1. **Plan against the docs.**
   - Read `CLAUDE.md`, the relevant design doc in `docs/` (03 for scanning, 04 characters, 05 enemies,
     06 progression), `docs/tasks.md` and `docs/decisions.md`.
   - Write a short plan in your reply: what the system does, the design rule it serves, and what is
     out of scope. If the docs leave a design question open, pick a placeholder, mark it as such, and
     add the question to `docs/open-questions.md`.
2. **List the files it touches** before editing: new scripts, scenes, shaders, `data/*.json` keys.
3. **Build it.**
   - Typed GDScript, Godot 4 APIs only (see the hard rules in `CLAUDE.md`).
   - Every tuning number goes into `data/*.json` and is read with `Data.num()` / `Data.integer()` /
     `Data.text()` / `Data.color()` / `Data.floats()`.
   - Cross-system signals go through `Events` (`scripts/core/event_bus.gd`).
   - No per-point GDScript loops every frame.
4. **Make a test scene** `scenes/tests/test_<system>.tscn` with a script that extends
   `XenoTestScene` (`scripts/tests/xeno_test_scene.gd`):
   - Played with F6 it shows the system working on its own (say which keys to press in a comment at the
     top of the script).
   - Headless, `run_checks()` drives it and calls `check(condition, message)`.
5. **Run headless** and fix every error and warning:
   ```powershell
   .\tools\run_tests.ps1
   ```
   or one scene: `godot --headless --path . --fixed-fps 60 --quit-after 3600 res://scenes/tests/test_<system>.tscn`.
6. **Update `docs/tasks.md`:** tick what landed, add anything newly found.
   Log choices in `docs/decisions.md` (date, decision, why, alternatives).
7. **Commit** with `feat(<area>): <what>` and the co-author line. Never commit a failing run.
   Never push.
8. **Report:** what was built, how to test it (scene, keys), what didn't work, what's next.
