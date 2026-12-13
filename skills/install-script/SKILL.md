---
name: install-script
description: >-
  Create, audit, harden, fix or upgrade an install.sh ("curl | sh" installer) for a project that ships binaries through GitHub Releases. Use when the user mentions an install script, install.sh, curl-pipe-sh installer, GitHub releases installer, or an installer that breaks on macOS, Linux, WSL or hits GitHub rate limits.
---
# install-script

Goal of every script: install the **latest released version** from the repo's GitHub Releases, on macOS and Linux (arm64 + x86_64), and Windows via WSL. Running it again **upgrades the existing install in place, never a second copy** (row 13).

## Finish in one go

Do not stop to ask. Take the default for every choice and list the choices taken in the report. Defaults, so nothing is "decision needed":
- rewrite onto the template, keep the public interface (flags, env vars, default dir, messages);
- add the CI `install` job, add `.gitattributes` (`*.sh text eol=lf`) when missing;
- update every doc/source place that prints or mentions the install command (grep README, docs, source for `install.sh`, `| bash`, `| sh`, in-app update hints) so they match the script;
- apply small adjacent fixes instead of listing them as open points.

Finish the delivery too: commit on a branch, open the PR (base = the repo's default branch, or the branch/PR the user names), wait for the PR's CI `install` job and fix failures until green, or until a failure is clearly outside the script. Report the final CI state per runner.

Only what you truly cannot do goes on one **Needs you** line (publishing a missing GitHub release, testing on real WSL). Template gaps found on the way are reported as **Skill feedback** so the skill gets improved, not worked around silently.

## The template

`references/template-install.sh` is the **canonical script**. All project-specific values live in its one `CONFIG START/END` block (repo, binary, asset mapping, archive format, checksum file, `version_arg`, `identity_pattern`, default dir, env names, `allow_pre`, `modify_path`, hooks `extra_flag` / `post_install`). Everything outside that block stays byte-identical. Body change needed = template change: edit the template, bump `# install-script template vN` (bump on any body change), report it as skill feedback. Outdated script (older or no marker): re-fill the current template from its old CONFIG values.

## Steps

Input: a repo (path or URL); `install.sh` in the root unless told otherwise. No file: create. File: audit, then rewrite onto the template.

1. **Inspect the real releases. Never guess asset names.** `gh release list --repo O/R`, `gh release view <tag> --repo O/R --json assets --jq '.assets[].name'`. Derive OS/arch mapping, archive format, binary path inside, checksum file and format, tag prefix, musl vs glibc. Run the real binary for its version output (`version_arg`, `identity_pattern`).
2. **Zero releases: stop**, write nothing, tell the user a release is needed first. Also report git tags that have no GitHub release (`git ls-remote --tags` vs `gh release list`).
3. **Platform gaps:** a missing linux/darwin x x86_64/arm64 asset makes the script die clearly for it (`asset_name`); report the gap. Windows assets exist: mention once that `install.ps1` is possible.
4. **Write** the CONFIG block only; carry old flags over via `allow_pre`, `modify_path`, `extra_flag`, `post_install`. List anything dropped or changed in behaviour.
5. **Repo hygiene:** `.gitattributes`, doc and source references, CI job (below).
6. **Verify**, **deliver the PR**, **report**.

## Hardening checklist (the template passes all; tick each, before and after)

| # | Check | Notes |
|---|---|---|
| 1 | POSIX sh / bash 3.2 safe | no `declare -A`, `${x,,}`, `mapfile`; empty array + `set -u` |
| 2 | `set -eu`, pipefail where available | |
| 3 | Whole script in a function, called last | truncated `curl \| sh` runs nothing |
| 4 | curl `--fail --location --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3`, wget fallback | |
| 5 | uname mapping | amd64/aarch64 aliases, Rosetta, musl vs glibc, unknown OS/arch dies clearly |
| 6 | Checksum verified when published | sha256sum / shasum -a 256 / openssl; mismatch installs nothing |
| 7 | `mktemp -d` with template + trap reading `$tmp` | never bake the path into the trap (apostrophe) |
| 8 | Quote everything | test a path with space + apostrophe |
| 9 | No GNU-only tools | `sort -V`, `sed -i`, `readlink -f`, `grep -P`, `date -d`, `stat -c`; `grep -q` in a pipe under pipefail (SC2337) |
| 10 | Atomic install | stage in the target dir, smoke-test, `mv -f` (works while running) |
| 11 | No forced sudo | `~/.local/bin`, `--dir`/env, PATH hint or rc edit with `--no-modify-path` |
| 12 | Pinned version | `--version`/env, characters validated |
| 13 | **Re-run upgrades in place, never a second copy** | no `--dir`: reuse the PATH copy **only if proven ours** (install receipt + optional `identity_pattern`; regular file, writable, not a symlink), else default dir plus a warning about the other binary (danobi/prr vs ianwijma/prr). Same version: "already up to date (vX)", no download, `--force` gives "reinstalled vX"; different: "upgraded vX -> vY"; fresh: "installed vY" |
| 14 | macOS Gatekeeper | quarantine xattr removal, best effort |
| 15 | Clear errors, non-zero exit | platform, URL, next step |
| 16 | **No API on the default path** | latest via the `/releases/latest` redirect. `--pre` needs the API: `GITHUB_TOKEN` to api.github.com only; 403/429 or failure stops non-zero naming `GITHUB_TOKEN` and `--version`; **never installs stable instead** |
| 17 | `--help`, `--dry-run` | dry-run prints the asset URL as the last `https://` line (validate.sh needs it) |
| 18 | **Every env var may be unset** | `${HOME:-}`, `${SHELL:-}`, `${PATH:-}`, `${TMPDIR:-/tmp}`; missing HOME gives a clear error. `env -i` check in validate.sh |
| 19 | Downloaded binary reports the target version | when readable; mismatch fails, nothing replaced |

Notes: WSL is Linux to the script. Pitfalls: `/mnt/c` install dirs (warned), Windows `.exe` earlier on PATH (hint), CRLF (`.gitattributes`), git-bash/MSYS dies pointing to WSL.

## Verification

Run `sh <skill-dir>/scripts/validate.sh <install.sh>` (`--docker` on Linux when docker works; `--no-network` offline). One PASS/FAIL/WARN/SKIP line per check, exit 1 on FAIL; fix until none. WARN on "matches current template" = body drifted: restore it. It covers syntax in every shell, shellcheck (local or docker image), GNU-only constructs, wrapper, CRLF, `.gitattributes`, no API on default path, simulated platforms (HTTP 200, Rosetta), real install in a path with space + apostrophe, re-run up to date, `--force`, existing copy found, foreign same-named binary left alone, pinned older release then upgrade, `--pre` rate limit, `env -i`, failure paths, ubuntu/alpine containers.

**CI job** (add when the repo has `.github/workflows/`): matrix `ubuntu-latest`, `ubuntu-24.04-arm`, `macos-15-intel` (Intel), `macos-latest` (arm). `macos-13` is retired. Steps: `sh install.sh --dir "$RUNNER_TEMP/bin" --no-modify-path`, run `"$RUNNER_TEMP/bin/<bin>" --version`, second run must print `already up to date`. Re-check labels against the GitHub-hosted runners docs when unsure.

State plainly what was not tested: the SKIP lines, plus what validate.sh cannot cover (real macOS until CI runs, bash 3.2, WSL, wget-only, checksum mismatch, version mismatch, live rate limit).

## Report

| Check | Before | After |
|---|---|---|
| (rows that changed) | fail/ok | ok |

Then: **Choices taken**, **Dropped/changed behaviour**, **Tested**, **Not tested**, **CI per runner**, **Platform gaps**, **Needs you** (one line), **Skill feedback**.
