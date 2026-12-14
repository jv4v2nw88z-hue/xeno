---
name: playtest-notes
description: Turn rough Xeno playtest notes into a docs/playtest-log.md entry and propose up to 5 concrete, ranked changes. Use when the user pastes notes from playing a build, or says "here's what felt wrong".
---

# Playtest notes

1. **Collect the facts.** From the notes and the repo, fill in:
   - date (today), build (`git rev-parse --short HEAD`), scene played, who played and whether they had
     seen the game before, session length. Ask only for what is missing and cannot be guessed; leave
     "unknown" otherwise.
2. **Sort the notes** into "what felt good" and "what felt wrong". Keep the player's words where they
   are vivid; tidy the rest. Don't add opinions that are not in the notes.
3. **Propose up to 5 changes, ranked** by how much they serve the current phase gate in
   `docs/10-roadmap.md` (phase 1: "a tester says the pulse feels good with no art"). Each change:
   - one sentence on what to change,
   - whether it is a **tune** (a `data/*.json` value: name the key, old → new) or a **system** change
     (new or changed code),
   - which note it answers.
   Prefer tunes over new systems. Never propose more than 5.
4. **Write the entry** at the top of `docs/playtest-log.md` (below the template), following the
   template's fields.
5. **Commit** `docs(playtest): <date> <short title>`. Do not apply the changes; list them and ask which
   to do next. Tunes go through `/tune`, systems through `/new-system`.
