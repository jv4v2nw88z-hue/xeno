---
name: reframe
description: "Teach the expert words for what the operator is building, borrow words from neighboring fields that solved the same problem, then rewrite their description with them. Use for /reframe."
argument-hint: "[what you're trying to build, in your own words]"
disable-model-invocation: true
---

Teach the operator the expert words for what they are building. Start from their own files, code and description, not a summary.

If their description could name more than one problem, first list the two or three problems it could be, each with the one term that names it and the sign that would tell it apart from the others. Then teach the words for the most likely one and say why you picked it.

1. Give 8 to 12 terms, ranked by how much each would change what gets built. For each, give the word and its meaning in one plain sentence, the part of their description it names, one real project, paper or system that uses it that way, with a link, and what it lets them ask an agent for.
2. Pick 2 or 3 neighboring fields that solved the same shape of problem under other names. For each, say what carries over, where the analogy breaks, and which terms come back.
3. Name what they didn't mention but should care about.
4. Rewrite their description with the new words.

Open every link and confirm it uses the term that way. Cut any citation you can't confirm. No padding.

<!-- Everything above is pstack's `reframe`, unchanged (MIT, Lauren Tan, see LICENSE.txt;
source: github.com/backnotprop/pstack skills/reframe/SKILL.md). Everything below is a local addition. -->

## Local additions

- Don't build anything. End with the rewritten description in one fenced block I can copy, or feed
  straight into `/sharpen`.
- Keep each term to one line where you can.
- If the project is Xeno (its `CLAUDE.md` says so):
  - Start from `docs/` (begin at `docs/00-overview.md` and the design doc for the area), the scripts
    and `data/*.json` for that system, and `docs/references/` for anything visual.
  - Check `docs/decisions.md` and `docs/open-questions.md` first. If a term names something the docs
    already call by another name, say so and keep the docs' name in the rewrite.
  - Don't edit design docs. A new term worth adopting goes in the report as a suggestion.
