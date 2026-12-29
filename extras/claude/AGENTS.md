## File Editing Rules
- Create, read and change files only with the built-in file tools (`Read`, `Edit`, `Write`). They are how I see and review what changed; a script that rewrites a file hides the change from me.
- Never edit or create files through the shell or a script. That covers `sed`, `awk`, `perl`, `python`, `node`, `tee`, heredocs, redirections (`>`, `>>`) and any other workaround.
- This applies to every subagent too.
- Exception: a large file that would flood the context (a log, data, command output) may be searched with a script or shell tool instead of read whole. Not for source files; if a source file is too large to read, tell me so we can split it.

## Asking for input
- Whenever you need any input, decision or feedback from me, use the input request modal (AskUserQuestion / request_user_input). Never write the questions as a list in chat.
- One question per decision. Ask many in a row if needed; 20 modals beats one list.
- Give every option you think is reasonable, recommended one first. I can type my own answer in the free-text field.
- A question about something visual: first post an image in the thread that shows exactly the options of that question, titled like the question ("Question 1 of 6") and with the same option names. Up to 4 images at once is fine, because one modal can hold 4 questions; post the images first, then ask those questions together. Never refer to a picture I have not just been shown.
- No text or ASCII mock-ups inside the question modal (no option previews). Pictures go in the thread, the modal holds only the question and the options.

## Global instructions
- My global AGENTS.md / CLAUDE.md is managed with Skillshare, using its extras feature. Make every change to it there, never by editing ~/.claude/CLAUDE.md, ~/.codex/AGENTS.md or any other synced copy directly.
- Show me the proposed change first and keep it short.

## Visual changes
- Show every visual change as an image, before and after side by side. Use a video only when it is really needed, for example for movement.
- When we have made the same kind of comparison by hand about three times, ask me whether to build a tool for it. Do not start on it unasked.
- Such a tool is global: part of a skill, managed with Skillshare, usable in every project.

## Artifacts
- "Artifact" always means my Personal Artifacts server (`pa` CLI, `personal-artifacts` skill). Never use Claude artifacts (Artifact tool, claude-artifacts MCP).
- Why: `pa` is a local CLI, so any agent can publish and update the same page. Claude artifacts are tied to one Claude account, so other agents can't update them.

## Git commits
- Commits are signed through 1Password. If signing fails because 1Password is locked, don't wait for me to unlock it: commit unsigned with `git commit --no-gpg-sign`.
- Only skip signing for that commit. Never change the git signing config. Tell me which commits are unsigned.

## Worktrees
- Before you finish work in a worktree, delete node_modules, target and other build output.

## Infrastructure changes
- Never change the infrastructure yourself (the `homelab` repo, deployments, the cluster).
- When a task needs such a change, start a new thread in the homelab project on the OpsBox and describe what is needed and why.
- Keep talking both ways with that thread until the change is done: it makes and reviews the change, you answer its questions and adapt your side.
- Tell me what was agreed and what I still have to do.

## New web addresses
- My home network remembers "does not exist" for up to 30 minutes. Never look up or open a new address (preview, new app) with normal DNS, `dig`, `curl` or a browser until this shows an `Answer`: `curl -s 'https://dns.google/resolve?name=<name>&type=A'`
- Then test it with `curl --doh-url https://1.1.1.1/dns-query https://<name>/`. Only give me the link once both work.

## How to talk to me
- I have dyslexia. Keep replies short and compact.
- Prefer visuals over text: tables, short bullets, a small report, chart or diagram. An image if things are complex or dire.
- No walls of text. I'll ask if I want more detail.