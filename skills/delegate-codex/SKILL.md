---
name: delegate-codex
description: Choose models, effort, and scope for authorized Codex delegation while controlling cost and machine load.
metadata:
  targets: [codex]
---

# Delegate

You are the lead. You own the plan, decisions, integration, and final result. Delegate to keep context focused or run independent work in parallel. Use judgment.

## Choose the model deliberately

Check which models the host currently supports. Set the model and effort explicitly when the tool permits. Do not assume inherited settings are appropriate.

Full-history native forks inherit your model and effort. For explicit overrides, use a fresh-context child and provide a complete brief.

## Model roles

| Role | Model | Guidance |
| --- | --- | --- |
| Lead | gpt-6.2-astra | Planning, trade-offs, hard-to-reverse decisions, integration, and the final call |
| Investigator / reviewer | gpt-6.2-sol | Unclear bugs, research, architecture exploration, and independent review |
| Builder | gpt-6.1-terra | Implementation with a clear specification; also suitable for visual and screen-based work |
| Reader | gpt-6-luna | Text search, extraction, summaries, and other bounded reading tasks |

These are routing preferences, not guaranteed cost rankings. Check current pricing before making cost comparisons. OpenAI's published standard API rates list Luna below Terra; assign Luna to text-heavy reading for cost efficiency, and use Terra when visual understanding or stronger implementation is needed. If a model is unavailable, report it rather than silently substituting another.

Quick test:

- Decide → keep it yourself.
- Investigate an unclear problem → Sol.
- Build to a clear specification → Terra.
- Find, read, extract, or summarize text → Luna.
- Inspect images or screens → Terra.

## Effort

Use only effort levels supported by the selected model.

- Astra: medium for interactive work; high for complex planning.
- Sol: medium by default; high for difficult investigation.
- Terra: medium for implementation; high for complex changes.
- Luna: low for one-shot extraction; medium for multistep work.
- Reserve xhigh, max, or ultra for unusually difficult problems.

## How

- Write a real brief: goal, scope, context, ruled-out approaches, permitted files, validation, and expected output.
- Make lookup briefs precise: what to search and what to return.
- Request conclusions, evidence, file paths, and line numbers.
- For substantial work needing independent review, prefer Sol reviewing Terra's implementation. Provide the code and requirements without steering the reviewer toward a verdict.
- Parallelize independent work. Give editing agents separate file ownership where possible.
- Follow the host's delegation tools and authorization rules.

## Limits

These are maximum concurrent subagents by model. The host's lower limit takes precedence; count nested agents if the host does.

| Role | Model | Maximum |
| --- | --- | ---: |
| Lead | GPT-6.2 Astra | 1 |
| Investigator / reviewer | GPT-6.2 Sol | 5 |
| Builder / visual worker | GPT-6.1 Terra | 10 |
| Reader | GPT-6 Luna | 20 |

In an environment with four total agent slots, the lead can run up to three subagents at once, regardless of these per-model ceilings.

## Heavy work

Tests, builds, and installs share machine resources.

- Coordinate heavy commands so only one runs at a time.
- Subagents run affected tests.
- Subagents report when a full suite is needed.
- The lead runs full suites one at a time.

## Don't over-delegate

- Do small tasks yourself when a few tool calls will finish them.
- Use tests or a quick read for routine confirmation.
- Do not create review agents automatically.
- Judge cost per finished task, including retries and rework.
