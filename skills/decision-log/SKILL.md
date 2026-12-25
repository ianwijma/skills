---
name: decision-log
description: How to collect, ask, confirm and record questions and decisions in a project. Use for any project work in a repo when a design or user choice comes up, when you need to ask the user something, or before building on an earlier decision.
---
# Questions and decisions

For project work in a repo. Skip the files for small one-off threads.

## Files

- `docs/open-questions.md` and `docs/decisions.md`. If the repo keeps these elsewhere or in another layout, use what is there.
- Open questions has two sections:
  - **Open**: questions you cannot answer yourself. Number and question.
  - **To be confirmed**: number, question, your proposed decision, one line of reasoning.

## Order

1. **Collect.** Add every new question to **Open**.
2. **Answer.** Try to decide each one. If you can, move it to **To be confirmed**. A proposal is not a decision; nobody builds on it yet.
3. **Confirm.** When the list is complete, ask in the question modal, one question per item, as one batch. For **To be confirmed** items, your proposal is the first option.
   - Number against the full total of both sections: start the question text with "Question 2 of 9:" and use a header like `Q 2/9`. The total is fixed before the first question and runs on across modals.
   - Say which kind it is, for example "Question 2 of 9 (confirm):".
4. **Record.** Move each answer to the decisions file (`#`, decision, where it is written into) and remove it from the open-questions file. The decisions file is append only.
5. **Process.** Update the docs the decision touches (plan, spec, architecture, README) and note the paths under "written into". Skip if there are none.

## Rules

- Nothing is decided until the user confirms it.
- Only the main session asks the user. Subagents stop and report `QUESTION:`.
- Ask open design and user choices in one batch at the start. Meanwhile continue on the recommended default; rework only if the user picks differently.
- A database or storage schema is always a question. Propose it, check design fit and migration cost, and build only after confirmation.
- Search the decisions file for a topic; do not read it whole. Name its path in every subagent brief.
