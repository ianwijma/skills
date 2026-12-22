---
name: smoker-cook-plan
description: Build a phone-friendly cook-plan page for Ian's Weber Searwood XL 600 pellet grill. Use for "smoke plan", "smoker plan", "cook plan", "BBQ plan", "smoke X", "smoking", "rotisserie", "spit roast", "Searwood", "when do I put it on", and for brisket, ribs, wings, pork, lamb or chicken on the grill.
---

# Smoker cook plan page

One published page: a timeline of change points, each triggered by a temperature. Times are estimates.
Inputs on the page: grill-on time or eat time only. Neither the page nor `cook.js` does any maths. You decide every stage's length in minutes (e.g. smoke 60) and its target temp, and write them in as fixed numbers. Meat and weight are plain text in the header (`meat: "Pork leg · 7.5 kg"`).
Files next to this SKILL.md: `engine/` (shell, css, js, hero.jpg; never cook content) and `example.cook.js` (every field).
Repo: `/home/ian/personal-assistant` (call it the repo).

## 1. Intake
- Ian gives the meat and the weight (use the weight he states, e.g. 7.5 kg; do not round it up). Both go into `cook.js` as the `meat` text. Ask only if missing.
- Stage lengths: judge each one for this cut, weight, shape and grill temp from your own knowledge or web research. No formula; cooks differ. The review step checks them.
- Stationary cook: also ask probes. 4 MEATER (recommended) / 2 Searwood / both (6).
- Rotisserie: always MEATER. Wired probes tangle.
- Rotisserie roast: keep the roll thin. Split a big rolled joint (e.g. a 7.5 kg leg) into 2 rolls; a thick roll dries the outside before the centre is done.
- Drip trays under the spit block heat to the skin. Plan the crackle with trays small or moved out.
- Pick defaults for everything else. No more questions.

## 2. Gear and history
- Run `/home/ian/personal-assistant/scripts/find.sh`.
- Read `inventory/` in the repo: Searwood XL 600, Weber rotisserie AU 3400292 (~9 kg max), MEATER Pro XL x4, 2 Searwood probes.
- Reuse earlier `research/` files and `notes/*-plan-page.md`.
- Read `notes/cook-log.md`: what went wrong on past cooks. Apply its lessons.

## 3. Research
- Write `/home/ian/personal-assistant/research/YYYY-MM-DD-<cook>-searwood.md`.
- Content: stages with their minutes for this cook, probe temps, food safety, sources.

## 4. Build the page
- Folder: `/home/ian/personal-assistant/data/<cook>-plan/<YYYY-MM>/`.
- Copy engine text files with Read, then Write.
- `hero.jpg` is binary: use `cp`.
- Write `cook.js` from `example.cook.js`.
- Review screenshots go to the session scratchpad, never into the page folder (`pa` uploads the whole folder).
- Never edit engine files in a page folder. Improve the skill's `engine/` instead.

## 5. Text rules (apply before review)
- °C first, then °F. Clock 24 h `HH:MM`. Durations "X h Y min".
- Timeline = change points and decisions only: grill on, meat on, setting changes, probe triggers, pull, rest, eat.
- No obvious checks (pellets, motor, spin, probes work, re-check settings).
- Less is more: one line per action, reason on the same line, no filler, under ~900 words.
- Temperature first, time second. Time means nothing if the temperature is wrong.
  - Every step names its trigger temp: core (probe), grill/ambient, or a clear surface sign (skin crackled all over).
  - Clock times are estimates only: show them as "~HH:MM" and say "move on at X°C, not at the clock".
  - Clock decides only the smoke stage end and the minimum rest; even those carry a temp guard (e.g. core under 45°C at check → turn up).
  - Add a "running slow / running fast" line: what to change if a temp target arrives late or early.
- SmokeBoost ~80°C max. Keep it short on big roasts: centre passes 60°C within ~4 h (danger zone 5–60°C).
- Rolled, stuffed or minced: 70°C held 2 min, or 75°C.
- Main grate for the whole cook.
- Emoji on every timeline step and section.
- Short sentences, active voice, digits.
- Settings at top: plan from grill-on or eat time only. Meat and weight show as plain text in the hero header, not in the settings box.
  - URL params, full names: `planFrom`, `grillOnTime`, `eatTime`. Also saved in `pa.data`.
  - "Copy share link" button.
- Design is fixed (warm barn/wood, smoke hero). Do not redesign.

## 6. Review
Two independent read-only reviewers, in parallel.
Each writes findings to a scratchpad file.
Each covers: facts and food safety, °C/°F maths, contradictions, the text rules, readability. Top to bottom. Flag any step that moves on by clock without a temp trigger or guard.
- GPT Sol: t3 `delegate_task` tool (call `orchestrator_capabilities` first). providerInstanceId `codex`, model `gpt-6.2-sol`, reasoningEffort `high`, role `review`.
- Claude Opus: the `reviewer` agent, model opus.

## 7. Decide and ask
- Apply clear fixes.
- Anything that changes the cook (safety vs juiciness, stage length, temps) or is unsure: ask Ian with AskUserQuestion.
- One question per decision. Recommended option first.
- Explain plainly if he asks why. Apply the answers.

## 8. Publish and save
- Use the `personal-artifacts` skill / `pa` CLI. Never Claude artifacts.
- Set `shareBase` to `https://<server>/page/<slug>`. Republish.
- Show Ian a 390 px screenshot of the page top.
- Write `/home/ian/personal-assistant/notes/<cook>-plan-page.md` with the slug.
- Run `/home/ian/personal-assistant/scripts/save.sh "<message>"`.

## cook.js reference
Full example: `example.cook.js` next to this file.
- `meat` (text with weight), `hint`, `defaults`, `stages`, `examples` (pure times), `prep`, `setup`, `tips`, `rule`.
- Stage: `id`, `name`, `emoji`, then `at` or `after` + `add` (fixed minutes). Never clock times.
  - Flags: `grill`, `probe`, `same`, `watch`, `serve: true`.
- Tokens, in any text field: `{dur:id}` stage length (e.g. `{dur:serve}`), `{until:id}` time from grill-on.
- Probes: `probes: { shape, onSpit?, hint, points }`, 1–6 points.
  - Shapes: `roll`, `slab`, `bird`, `pieces`.
  - Point: `{ type: "meater"|"searwood", label, at: 0..1, angle }`. Max 4 meater, 2 searwood.
