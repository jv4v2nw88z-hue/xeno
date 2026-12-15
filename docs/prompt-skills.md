# Prompt skills: /sharpen, /reframe, /in-your-own-words (from pstack)

Three slash commands that make a rough prompt better **before** you send it. They don't do the work;
they hand back a better prompt.

## What pstack is

- **pstack** is a free skill pack by Lauren Tan ("poteto", React core team, Cursor). About 40 skills
  and 24 principle skills for careful agent work.
- Source: https://github.com/cursor/plugins/tree/main/pstack (mirror: https://github.com/backnotprop/pstack).
- Licence: MIT. Logged in `docs/asset-licences.md`; each copied skill carries its `LICENSE.txt`.
- `sharpen` and `reframe` are two of its skills. They work alone (they don't call other pstack skills).

## What's in this repo

| Command | What it does | Use it when |
| --- | --- | --- |
| `/sharpen <prompt>` | Says what a top pro would do that you didn't ask for, the raw material, the methods, and an outside check, then rewrites your prompt to ask for that. | You know what you want, but the prompt is thin. |
| `/reframe <idea>` | Lists the 2-3 problems your words could mean, teaches 8-12 expert terms (with checked links), borrows from 2-3 neighbouring fields, then rewrites your idea in those words. | You can't name what you want ("make it feel scarier"). |
| `/in-your-own-words` | Plays back your goal and the problem in five lines, then waits. | Start of a big task, to catch a wrong read before tokens are spent. |

- Files: `.claude/skills/sharpen/`, `.claude/skills/reframe/`, `.claude/skills/in-your-own-words/`.
- The upstream text is kept word for word. A **Local additions** section under it adds: don't do the
  task, keep it short, and (in Xeno only) where the raw material and the checks live, and the
  `CLAUDE.md` hard rules.
- All three only run when you type them (`disable-model-invocation: true`), so they never fire by themselves.

## How to use them

1. Rough idea you can't name: `/reframe <idea>`.
2. Take its rewritten description (or your own clear prompt): `/sharpen <prompt>`.
3. Copy the rewritten prompt from the code block. Edit it if you like, then send it in a fresh message.
4. Big job: send it with `/in-your-own-words` first, or after, to check the agent read it right.

Costs: `/sharpen` is cheap. `/reframe` opens every link it cites, so it reads several web pages.

## Examples with real Xeno asks

What each returns, roughly. The exact output depends on the repo state.

### Art direction: `/sharpen`

```
/sharpen make the hub look more like the reference image
```

- **Pro would add:** a value and colour study against `docs/references/hub-reference.jpg` (ink line
  weight, how dark the darks are, where the one bright accent sits) before touching scenes.
- **Raw material:** the reference itself and a fresh screenshot of the hub, not the earlier summary of
  the look; `docs/art-direction.md` for the palette.
- **Methods:** side-by-side and greyscale comparison, squint test, one change per pass.
- **Outside check:** the screenshot next to the reference at the same size and crop.
- **Rewritten prompt** asks for: the comparison first, a short list of the 3 biggest gaps, fix those
  only, a before/after pair, numbers in `data/*.json`, tests run, and two looks prototyped side by side
  where the reference is unclear, with a pick.

### Meshy modelling: `/sharpen`

```
/sharpen make Ines in Meshy
```

- **Pro would add:** a turnaround concept and a silhouette check at game camera height before
  spending credits; plan the rig (finger bones, Mixamo-style) and clips up front.
- **Raw material:** `docs/meshy-prompts/ines-varga.md`, `docs/04-characters.md`, `docs/art-direction.md`,
  height 1.70 m from the open-question answer.
- **Methods:** image-to-3D from one clean front concept, remesh to the `data/meshy.json` budget,
  `meshy-import` skill to bring it in.
- **Outside check:** `tools/meshy/` budget and rig checks, the test suite, a top-down screenshot
  beside WARDEN-7 for scale.
- **Rewritten prompt** asks for that order, says credits wait for your yes, and leaves the look calls
  (vest colour, hair) to you.

### Gameplay: `/reframe`, then `/sharpen`

```
/reframe the lidar should feel scarier and more risky to use
```

- **Could mean:** (1) the player can't read the risk of a pulse; (2) the risk is clear but the
  payoff isn't worth it; (3) the scare comes too seldom to build dread. It picks one and says why.
- **Terms** like risk telegraphing, information asymmetry, tension and release pacing, each with a
  link it opened.
- **Neighbouring fields:** stealth games' noise rings, submarine sonar (active vs passive), horror
  pacing directors. Each with where the analogy breaks.
- **Rewritten description** you then pass to `/sharpen`, which turns it into a prompt with a
  prototype of two pulse-risk options and a bot playtest to compare them.

## The full pstack (optional, your PC)

The three skills above are enough to start. The whole pack adds `/pstack:poteto-mode` (22 playbooks
for bug fixes, features, perf), `/pstack:how`, `/pstack:why`, `/pstack:interrogate` and more.

- Install in Claude Code (you run these; nothing was installed for you):
  ```
  /plugin marketplace add cursor/plugins
  /plugin install pstack@cursor-plugins
  ```
  Then `/pstack:setup-pstack` once to pick models.
- Its commands are named `/pstack:<name>`, so they don't clash with this repo's `/sharpen`.
- Heads-up on cost: `poteto-mode` sends work to Opus at xhigh effort and some skills run several
  agents at once. It burns tokens fast. Try it on one task before making it a habit.

## Use them in every project (optional)

The repo copies work in any Claude Code session opened in `Documents\xeno`. To have them in every
project, copy the folders to your user skills folder (PowerShell, from the repo root):

```powershell
New-Item -ItemType Directory -Force "$HOME\.claude\skills" | Out-Null
Copy-Item -Recurse -Force .claude\skills\sharpen, .claude\skills\reframe, .claude\skills\in-your-own-words "$HOME\.claude\skills\"
```

The Xeno notes in them only apply when the project's `CLAUDE.md` says it is Xeno, so the copies are
safe elsewhere. Restart Claude Code (or open a new session) to pick them up.
