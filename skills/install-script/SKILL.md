---
name: install-script
description: >-
  Create, audit, harden, fix or upgrade an install.sh ("curl | sh" installer) for a project that ships binaries through GitHub Releases. Use when the user mentions an install script, install.sh, curl-pipe-sh installer, GitHub releases installer, or an installer that breaks on macOS, Linux, WSL or hits GitHub rate limits.
---
# install-script

Goal of every script: install the **latest released version** from the repo's GitHub Releases, on macOS and Linux (arm64 + x86_64), and Windows via WSL.

Running the script again must **upgrade the existing install in place, never create a second copy** (checklist row 13).

Scripts must look the same in every repo. `references/template-install.sh` is the **canonical script**: all project-specific values live in its one `CONFIG START/END` block (repo, binary, asset mapping, archive format, checksum file, `version_arg`, default dir, env names, hooks `extra_flag` / `custom_latest` / `post_install`). Everything outside that block stays byte-identical to the template.

Input: a repo (local path or GitHub URL). `install.sh` is in the repo root unless the user names a subdirectory. No file means create from the template. An existing file means: audit it against the checklist, then **rewrite it onto the template**, carrying over its public interface (flags, env vars, default dir, messages users may depend on) so existing install commands keep working.

## Steps

1. **Inspect the real releases first. Never guess asset names.**
   `gh release list --repo O/R` then `gh release view <tag> --repo O/R --json assets,isPrerelease --jq '.assets[].name'`.
   Derive: OS/arch to asset mapping, archive format (tar.gz/zip/raw), where the binary sits in the archive, checksum file name and line format, tag prefix (`v`), musl vs glibc.
2. **Zero releases: stop.** Write nothing. Tell the user a release is needed first.
3. **Platform gaps.** For each of linux/darwin x x86_64/arm64 with no asset: the script must die with a clear message for that platform (`asset_name` default branch), and you report the gap. If Windows assets exist, mention once that a native `install.ps1` is possible (out of scope unless asked).
4. **Write.** Copy the template, fill only the CONFIG block (placeholders `__OWNER__/__REPO__/__BIN__`, `MYTOOL_`). Re-implement the project's old flags in `extra_flag`, `custom_latest`, `post_install`; do not edit the body. A needed change to the body is a template change: edit the template, bump the marker `# install-script template vN` (any change to the body), and say so.
   **Outdated script** (marker older than the template, or none): re-fill the current template from the old CONFIG values; validate.sh's template check shows the drift.
5. **Verify** (below), then **report**, listing anything dropped or changed in behaviour versus the old script.

## Hardening checklist (tick each, before and after)

| # | Check | Notes |
|---|---|---|
| 1 | POSIX sh, or bash 3.2 safe | macOS has bash 3.2: no `declare -A`, `${x,,}`, `mapfile`, `&>>`; `${arr[@]}` empty + `set -u` needs `${arr[@]+"${arr[@]}"}` |
| 2 | `set -eu`, pipefail where available | `(set -o pipefail) 2>/dev/null && set -o pipefail` |
| 3 | Whole script in a function, called on the last line | truncated `curl \| sh` runs nothing |
| 4 | curl `--fail --location --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3` | wget fallback (`--https-only`) |
| 5 | uname mapping | x86_64/amd64, arm64/aarch64; Rosetta (`sysctl -n sysctl.proc_translated` = 1 means arm64); musl vs glibc if both shipped; unknown OS/arch dies clearly |
| 6 | Checksum verified when published | `sha256sum`, else `shasum -a 256`, else `openssl dgst -sha256`; strip `*` in `name` column; mismatch installs nothing |
| 7 | `mktemp -d` with explicit template + cleanup trap | `trap 'rm -rf "$tmp"' EXIT` with global `$tmp`; never bake the path into the trap string (an apostrophe in the dir broke this); BSD `mktemp -d` ignores `$TMPDIR` without a template |
| 8 | Quote every expansion | test paths with a space and an apostrophe |
| 9 | No GNU-only tools | `sort -V` (BSD orders 1.3.0-rc.1 after 1.3.0: sort on a zero-padded awk key with `LC_ALL=C sort`), `sed -i`, `readlink -f`, `grep -P`, `date -d`, `mktemp --tmpdir`, `cp --`, `stat -c` |
| 10 | Atomic install | `cp` to `$dir/.bin.new.$$` on the same filesystem, smoke-test it, `mv -f` |
| 11 | No forced sudo | default `~/.local/bin`, override by `--dir` and env; PATH hint (or opt-out rc edit); warn when another copy shadows it |
| 12 | Pinned version | `--version` and env; validate the characters (it goes in a URL) |
| 13 | **Re-run upgrades the existing install, never a second copy** | no `--dir`/env: reuse the folder of the `$bin` already on PATH (regular file, writable dir, not Homebrew/apt/symlink); explicit dir wins. Compare installed vs target version (derive the real version command from the binary): same prints "already up to date (vX)" and exits 0 without downloading, `--force` reinstalls, different prints "upgraded vX -> vY", fresh "installed vY", unreadable version just reinstalls. Replace via `mv` over the old file, so it works while running |
| 14 | macOS Gatekeeper | `xattr -d com.apple.quarantine` best effort; note unsigned/notarized binaries can still be blocked if downloaded by a browser |
| 15 | Clear errors, non-zero exit | name the platform, the URL, the next step |
| 16 | **No API rate-limit dependence on the default path** | see below |
| 17 | Help text, `--dry-run` | dry-run prints the URL; it makes step "simulated platforms" cheap |

### Latest version without the API
`GET api.github.com/repos/O/R/releases/latest` returns 403 after 60 anonymous requests/hour per IP, and scripts misreported that as "no release". Resolve the default via the redirect instead:
`curl -fsSIL -o /dev/null -w '%{url_effective}' https://github.com/O/R/releases/latest` ends in `/releases/tag/<tag>`. Landing on `/releases` means no full release.
Pre-releases need the API: send `Authorization: Bearer $GITHUB_TOKEN` when set (to api.github.com only), and on 403/429 print a rate-limit message that names `GITHUB_TOKEN` and `--version`. Never say "no release" for a 403.

### WSL notes
WSL is Linux to the script. Pitfalls: installing onto `/mnt/c/...` (slow, no exec bit; warn), Windows `.exe` earlier on PATH shadowing the install (`command -v` check), CRLF line endings in the script (`set -eu\r` fails with "Illegal option -"; check `.gitattributes` has `*.sh text eol=lf`), and `uname -s` is Linux (git-bash/MSYS/Cygwin report MINGW*/MSYS*/CYGWIN*: die and point to WSL).

## Verification (before saying done)

Run `sh <skill-dir>/scripts/validate.sh <install.sh>` (add `--docker` on Linux when docker works; `--no-network` offline). One PASS/FAIL/WARN/SKIP line per check, exit 1 on any FAIL; fix until none. A WARN on "matches current template" means the body drifted from the template: restore it (or report why). It covers syntax in every shell, shellcheck, GNU-only constructs, function wrapper, CRLF, no API call on the default path, simulated platforms (HTTP 200 per asset, Rosetta), real install into a path with a space and an apostrophe, re-run says up to date with one binary, `--force`, re-run without `--dir` finds the existing copy, pinned older release then plain re-run upgrades, no leftovers, failure paths, and ubuntu/alpine containers.

**Required convention:** every script this skill writes supports `--dry-run`: print the asset URL as the last line starting with `https://`, exit 0, install nothing (the template does). Without it validate.sh SKIPs the platform checks.

Then:
- CI: suggest a job on `ubuntu-latest`, `ubuntu-24.04-arm`, `macos-13` (Intel), `macos-latest` (arm) that runs `sh install.sh --dir "$RUNNER_TEMP/bin"` and `"$RUNNER_TEMP/bin/<bin>" --version`. Add it when the repo has `.github/workflows/`; otherwise offer it. Do not open PRs or push unless asked.

State plainly what was not tested: the SKIP lines, plus what validate.sh cannot cover (real macOS, bash 3.2, WSL, wget-only, checksum mismatch, rate-limit and `GITHUB_TOKEN` paths).

## Report format

| Check | Before | After |
|---|---|---|
| (the 17 rows, or just the ones that changed) | fail/ok | ok |

Then: **Tested** (list), **Not tested** (list), **Platform gaps** (if any), **Decisions needed** (if any). Keep it short.
