---
name: sharpen
description: "Make a task deeper, not bigger, then rewrite the prompt. Use for /sharpen."
argument-hint: "[your rough prompt]"
disable-model-invocation: true
---

I want a deeper version of this task, not a bigger one. Before rewriting it, do four things:

1. Say what a top professional in this field would do here that I'm not asking for.
2. Name the rawest material they would start from instead of what has already been digested for me.
3. Name the specific methods and tools they would use.
4. Say what, other than you or me, would show the result is right.

Then rewrite my prompt to ask for exactly that.

Have the rewritten prompt ask the agent to prototype any choice an experiment can settle and recommend an option based on what it observed. Leave product or preference choices that no experiment can settle for me to make.

<!-- Everything above is pstack's `sharpen`, unchanged (MIT, Lauren Tan, see LICENSE.txt;
source: github.com/backnotprop/pstack skills/sharpen/SKILL.md). Everything below is a local addition. -->

## Local additions

- Don't do the task. Hand back the rewritten prompt only, in one fenced block I can copy.
- Keep the four answers short: a few lines each, one point per line.
- If the project is Xeno (its `CLAUDE.md` says so), use what this repo already has:
  - **Raw material:** the design docs in `docs/` (start at `docs/00-overview.md`), tuning in
    `data/*.json`, reference images in `docs/references/`, `docs/art-direction.md`,
    `docs/meshy-prompts/`, playtest notes in `docs/playtest-log.md` and `docs/playtest/`, and the code
    itself, over anyone's summary of them.
  - **Outside checks:** the headless suite (`tools/run_tests.ps1`, or `tools/run_tests.sh`), a test
    scene in `scenes/tests/` that extends `XenoTestScene`, a screenshot next to the matching image in
    `docs/references/`, `tools/meshy/` and `data/meshy.json` budgets for a Meshy model, a playtest bot run.
  - The rewritten prompt keeps `CLAUDE.md`'s hard rules: one system per task, numbers in `data/*.json`,
    run it before calling it done, log decisions, undecided design goes to `docs/open-questions.md`.
  - Meshy credits and pushes are mine to approve: the rewritten prompt says so where it would use them.
