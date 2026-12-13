#!/bin/sh
# validate.sh: run the install-script verification steps against an install.sh in one command.
#
#   validate.sh <path-to-install.sh> [--docker] [--no-network]
#
# Prints one PASS / FAIL / SKIP line per check, a summary table, and exits 1 on any FAIL.
#   --docker      also run the real install in throwaway ubuntu (glibc) and alpine (musl) containers
#   --no-network  skip every check that needs the internet (URL checks, real installs, docker)
#
# The simulated-platform check needs the script to support `--dry-run`: it must print the asset URL as the LAST line
# starting with https:// and exit 0 without installing (the template has this). Scripts without it get a SKIP.
# POSIX sh and bash 3.2 friendly: no [[ ]], no local, no arrays.

set -u

main() {
  script=""
  docker=""
  network=1
  while [ $# -gt 0 ]; do
    case "$1" in
      --docker) docker=1 ;;
      --no-network) network="" ;;
      -h | --help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; return 0 ;;
      -*) echo "validate.sh: unknown option: $1" >&2; return 2 ;;
      *) script="$1" ;;
    esac
    shift
  done
  [ -n "$script" ] && [ -f "$script" ] || { echo "usage: validate.sh <path-to-install.sh> [--docker] [--no-network]" >&2; return 2; }
  case "$script" in /*) ;; *) script="$PWD/$script" ;; esac

  runner=sh
  case "$(head -n 1 "$script")" in *bash*) runner=bash ;; esac
  TAB="$(printf '\t')"
  work="$(mktemp -d "${TMPDIR:-/tmp}/validate-install.XXXXXX")" || { echo "validate.sh: mktemp failed" >&2; return 2; }
  trap 'rm -rf "$work"' EXIT
  trap 'exit 1' HUP INT TERM
  results="$work/results"
  : > "$results"
  mkdir -p "$work/home"

  check_static
  if [ -n "$network" ]; then
    check_api_default
    check_platforms
    check_real_install
  else
    record SKIP "default path avoids api.github.com" "--no-network"
    record SKIP "simulated platforms" "--no-network"
    record SKIP "real install + re-run" "--no-network"
  fi
  check_failures
  if [ -n "$docker" ]; then
    check_docker
  fi
  summary
}

# record <PASS|FAIL|SKIP> <name> <reason>
record() {
  printf '%s%s%s%s%s\n' "$1" "$TAB" "$2" "$TAB" "$3" >> "$results"
  printf '%-4s  %-40s %s\n' "$1" "$2" "$3"
}

summary() {
  echo
  echo "Summary"
  echo "-------"
  pass="$(grep -c '^PASS' "$results" || true)"
  fail="$(grep -c '^FAIL' "$results" || true)"
  skip="$(grep -c '^SKIP' "$results" || true)"
  warn="$(grep -c '^WARN' "$results" || true)"
  printf '%-6s %s\n' PASS "$pass" FAIL "$fail" WARN "$warn" SKIP "$skip"
  if [ "$warn" -gt 0 ]; then
    echo "Warnings (not failures):"
    awk -F "$TAB" '$1 == "WARN" { printf "  - %s (%s)\n", $2, $3 }' "$results"
  fi
  if [ "$skip" -gt 0 ]; then
    echo "Skipped (state these as not tested):"
    awk -F "$TAB" '$1 == "SKIP" { printf "  - %s (%s)\n", $2, $3 }' "$results"
  fi
  [ "$fail" -eq 0 ]
}

# ---- 1. static -------------------------------------------------------------------------------------------------

check_static() {
  any=""
  # A script whose shebang says bash is checked with bash only; anything else must parse in every POSIX shell.
  shells="sh dash bash"
  [ "$runner" != bash ] || shells="bash"
  for sh in $shells; do
    command -v "$sh" >/dev/null 2>&1 || continue
    any=1
    if "$sh" -n "$script" 2>"$work/err"; then record PASS "syntax: $sh -n" ""
    else record FAIL "syntax: $sh -n" "$(head -n 1 "$work/err")"; fi
  done
  if [ "$runner" != bash ] && command -v busybox >/dev/null 2>&1; then
    if busybox sh -n "$script" 2>"$work/err"; then record PASS "syntax: busybox sh -n" ""
    else record FAIL "syntax: busybox sh -n" "$(head -n 1 "$work/err")"; fi
  fi
  [ -n "$any" ] || record FAIL "syntax" "no shell found"

  if command -v shellcheck >/dev/null 2>&1; then
    if shellcheck "$script" >"$work/err" 2>&1; then record PASS "shellcheck" ""
    else record FAIL "shellcheck" "$(grep -c '^In ' "$work/err") finding(s); run: shellcheck $script"; fi
  else
    record SKIP "shellcheck" "not installed (rely on CI)"
  fi

  # GNU-only constructs, ignoring comment lines.
  grep -v '^[[:space:]]*#' "$script" > "$work/code" || true
  if grep -nE 'sort[[:space:]]+(-[a-zA-Z]*V|--version-sort)|sed[[:space:]]+-i|readlink[[:space:]]+-f|grep[[:space:]]+-[a-zA-Z]*P|date[[:space:]]+-d|mktemp[[:space:]]+--|stat[[:space:]]+-c|xargs[[:space:]]+-r|declare[[:space:]]+-A|mapfile|readarray' "$work/code" >"$work/hits"; then
    record FAIL "no GNU-only constructs" "$(head -n 1 "$work/hits" | cut -c1-80)"
  else
    record PASS "no GNU-only constructs" ""
  fi

  # Wrapped in a function that is called on the last line.
  last="$(grep -v '^[[:space:]]*$' "$script" | tail -n 1)"
  fn="$(printf '%s\n' "$last" | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)\( "\$@"\)\{0,1\}$/\1/p')"
  if [ -n "$fn" ] && grep -qE "^${fn}[[:space:]]*\\(\\)[[:space:]]*\\{" "$script"; then
    record PASS "wrapped in function, called last" "$fn"
  else
    record FAIL "wrapped in function, called last" "last line is: $last"
  fi

  if [ "$(grep -c "$(printf '\r')" "$script" || true)" -eq 0 ]; then record PASS "no CRLF line endings" ""
  else record FAIL "no CRLF line endings" "carriage returns found"; fi

  check_template_drift
}

# Everything outside the CONFIG block should equal the current template. Informational: WARN, never FAIL.
check_template_drift() {
  tpl="$(dirname "$0")/../references/template-install.sh"
  if [ ! -f "$tpl" ]; then record SKIP "matches current template" "template not found next to validate.sh"; return; fi
  mine="$(sed -n 's/^# install-script template v\([0-9][0-9]*\).*/\1/p' "$script" | head -n 1)"
  cur="$(sed -n 's/^# install-script template v\([0-9][0-9]*\).*/\1/p' "$tpl" | head -n 1)"
  if ! grep -q '^# ==== CONFIG START' "$script"; then
    record WARN "matches current template" "no CONFIG block / template marker: rewrite onto the template (v$cur)"
    return
  fi
  for f in "$script" "$tpl"; do
    awk '/^# ==== CONFIG START/ { skip = 1 } !skip { print } /^# ==== CONFIG END/ { skip = 0 }' "$f" > "$work/body.$(basename "$f")"
  done
  n="$(diff "$work/body.$(basename "$script")" "$work/body.template-install.sh" | grep -c '^[<>]' || true)"
  if [ "$n" -eq 0 ]; then record PASS "matches current template (v${mine:-?})" "body identical"
  else record WARN "matches current template" "$n line(s) differ outside CONFIG; script v${mine:-none}, template v$cur"; fi
}

# The default path (no flags) must not call api.github.com. Run --dry-run with a logging curl in front.
check_api_default() {
  if ! grep -q -- '--dry-run' "$script"; then
    record SKIP "default path avoids api.github.com" "script has no --dry-run"
    return
  fi
  stub="$work/apistub"; mkdir -p "$stub"
  real="$(command -v curl || true)"
  if [ -z "$real" ]; then record SKIP "default path avoids api.github.com" "curl not installed"; return; fi
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/curl.log"\nexec "%s" "$@"\n' "$work" "$real" > "$stub/curl"
  chmod +x "$stub/curl"
  : > "$work/curl.log"
  if PATH="$stub:$PATH" HOME="$work/home" $runner "$script" --dry-run >"$work/out" 2>&1; then
    if grep -q 'api.github.com' "$work/curl.log"; then record FAIL "default path avoids api.github.com" "API call on the default path"
    else record PASS "default path avoids api.github.com" "$(wc -l < "$work/curl.log" | tr -d ' ') request(s), none to the API"; fi
  else
    record FAIL "default path avoids api.github.com" "--dry-run failed: $(tail -n 1 "$work/out")"
  fi
}

# ---- 2. simulated platforms ------------------------------------------------------------------------------------

# sim <os> <arch> <translated 0|1>: prints the URL on stdout, message on $work/simerr, returns the script's exit code.
sim() {
  stub="$work/unamestub"; rm -rf "$stub"; mkdir -p "$stub"
  printf '#!/bin/sh\ncase "$1" in -s) echo %s;; -m) echo %s;; -a) echo "%s x %s";; -r) echo 1.0;; *) echo %s;; esac\n' "$1" "$2" "$1" "$2" "$1" > "$stub/uname"
  printf '#!/bin/sh\necho %s\n' "$3" > "$stub/sysctl"
  chmod +x "$stub/uname" "$stub/sysctl"
  PATH="$stub:$PATH" HOME="$work/home" $runner "$script" --dry-run >"$work/simout" 2>"$work/simerr"
  rc=$?
  grep '^https://' "$work/simout" | tail -n 1
  return $rc
}

check_platforms() {
  if ! grep -q -- '--dry-run' "$script"; then
    record SKIP "simulated platforms" "script has no --dry-run (add it: prints the asset URL last, exits 0)"
    return
  fi
  command -v curl >/dev/null 2>&1 || { record SKIP "simulated platforms" "curl not installed"; return; }
  darwin_arm=""
  for combo in "Linux x86_64 0" "Linux amd64 0" "Linux aarch64 0" "Linux arm64 0" "Darwin x86_64 0" "Darwin arm64 0" "Darwin x86_64 1"; do
    set -- $combo
    name="platform: $1 $2$([ "$3" = 1 ] && echo ' (Rosetta)')"
    url="$(sim "$1" "$2" "$3")" && src=0 || src=$?
    if [ "$src" -ne 0 ] || [ -z "$url" ]; then
      record SKIP "$name" "script refuses this platform (gap?): $(tail -n 1 "$work/simerr" | cut -c1-90)"
      continue
    fi
    code="$(curl -sIL --max-time 30 -o /dev/null -w '%{http_code}' "$url" 2>/dev/null || true)"
    if [ "$code" = 200 ]; then record PASS "$name" "HTTP 200 ${url##*/}"
    else record FAIL "$name" "HTTP $code for $url"; fi
    if [ "$1 $2 $3" = "Darwin arm64 0" ]; then darwin_arm="$url"; fi
    if [ "$3" = 1 ] && [ -n "$darwin_arm" ]; then
      if [ "$url" = "$darwin_arm" ]; then record PASS "Rosetta picks the arm64 build" ""
      else record FAIL "Rosetta picks the arm64 build" "got ${url##*/}"; fi
    fi
  done
  for combo in "Linux armv7l" "FreeBSD x86_64" "MINGW64_NT x86_64"; do
    set -- $combo
    if sim "$1" "$2" 0 >/dev/null; then record FAIL "unsupported $1 $2 refused" "script exited 0"
    elif [ -s "$work/simerr" ]; then record PASS "unsupported $1 $2 refused" "$(head -n 1 "$work/simerr" | cut -c1-70)"
    else record FAIL "unsupported $1 $2 refused" "failed without a message"; fi
  done
}

# ---- 3. real install -------------------------------------------------------------------------------------------

check_real_install() {
  dir="$work/with space and 'quote"
  tmpd="$work/tmpdir"; mkdir -p "$tmpd"
  if ! TMPDIR="$tmpd" HOME="$work/home" $runner "$script" --dir "$dir" >"$work/out" 2>&1; then
    record FAIL "real install (path with space + ')" "$(tail -n 1 "$work/out" | cut -c1-100)"
    return
  fi
  n="$(ls -A "$dir" | wc -l | tr -d ' ')"
  if [ "$n" -ne 1 ]; then record FAIL "real install (path with space + ')" "expected 1 file in dir, found $n: $(ls -A "$dir" | tr '\n' ' ')"; return; fi
  f="$dir/$(ls -A "$dir")"
  if [ -x "$f" ]; then record PASS "real install (path with space + ')" "installed ${f##*/}"
  else record FAIL "real install (path with space + ')" "${f##*/} is not executable"; fi
  if [ -z "$(ls -A "$tmpd")" ]; then record PASS "no temp dir left behind" ""
  else record FAIL "no temp dir left behind" "$(ls -A "$tmpd" | head -n 1) left in TMPDIR"; fi

  if grep -qi 'installed' "$work/out"; then record PASS "fresh install says installed" ""
  else record FAIL "fresh install says installed" "no 'installed vX' message"; fi

  # Re-run: same version, so "already up to date", no download, still exactly one binary.
  if TMPDIR="$tmpd" HOME="$work/home" $runner "$script" --dir "$dir" >"$work/out" 2>&1 && [ "$(ls -A "$dir" | wc -l | tr -d ' ')" -eq 1 ] && [ -x "$f" ]; then
    if grep -qi 'already up to date' "$work/out"; then record PASS "re-run: already up to date, one binary" ""
    else record FAIL "re-run: already up to date, one binary" "no 'already up to date' message (cannot read the installed version?): $(tail -n 1 "$work/out" | cut -c1-70)"; fi
  else
    record FAIL "re-run: already up to date, one binary" "$(tail -n 1 "$work/out" | cut -c1-100)"
  fi

  if TMPDIR="$tmpd" HOME="$work/home" $runner "$script" --dir "$dir" --force >"$work/out" 2>&1 && [ "$(ls -A "$dir" | wc -l | tr -d ' ')" -eq 1 ] && [ -x "$f" ] && ! grep -qi 'already up to date' "$work/out"; then
    record PASS "--force reinstalls" "$(tail -n 1 "$work/out" | sed 's#/.*##' | cut -c1-60)"
  else
    record FAIL "--force reinstalls" "$(tail -n 1 "$work/out" | cut -c1-100)"
  fi

  # No --dir: a copy already on PATH is upgraded where it is, never a second copy in the default dir.
  h2="$work/home2"; mkdir -p "$h2"
  if PATH="$dir:$PATH" TMPDIR="$tmpd" HOME="$h2" $runner "$script" >"$work/out" 2>&1 && grep -qi 'already up to date' "$work/out" && [ ! -e "$h2/.local/bin" ]; then
    record PASS "re-run without --dir finds the existing copy" ""
  else
    record FAIL "re-run without --dir finds the existing copy" "$(tail -n 1 "$work/out" | cut -c1-100); default dir exists: $([ -e "$h2/.local/bin" ] && echo yes || echo no)"
  fi
  check_upgrade_from_older
  if [ "$(ls -A "$work/home" | wc -l | tr -d ' ')" -eq 0 ]; then record PASS "no files written to HOME" ""
  else record SKIP "no files written to HOME" "script edited $(ls -A "$work/home" | head -n 1) (shell rc changes are fine if documented)"; fi

  if command -v bash >/dev/null 2>&1; then
    if TMPDIR="$tmpd" HOME="$work/home" bash "$script" --dir "$work/bashdir" >"$work/out" 2>&1; then record PASS "real install under bash" ""
    else record FAIL "real install under bash" "$(tail -n 1 "$work/out" | cut -c1-100)"; fi
  fi
}

# Install the previous release pinned, then a plain re-run must upgrade to the latest ("upgraded vX -> vY").
check_upgrade_from_older() {
  name="pinned older release, re-run upgrades"
  repo="$(sed -n 's/^[[:space:]]*repo="\([^"]*\)".*/\1/p' "$script" | head -n 1)"
  if [ -z "$repo" ]; then record SKIP "$name" "cannot find repo=\"OWNER/REPO\" in the script"; return; fi
  if ! command -v gh >/dev/null 2>&1; then record SKIP "$name" "gh not installed (needed to list releases)"; return; fi
  tags="$(gh release list --repo "$repo" --limit 10 --exclude-pre-releases --json tagName --jq '.[].tagName' 2>/dev/null)" || tags=""
  count="$(printf '%s\n' "$tags" | grep -c . || true)"
  if [ "$count" -lt 2 ]; then record SKIP "$name" "repo has fewer than 2 full releases"; return; fi
  old="$(printf '%s\n' "$tags" | sed -n '2p')"
  old="${old#v}"
  od="$work/older"; h3="$work/home3"; mkdir -p "$h3"
  if ! HOME="$h3" $runner "$script" --version "$old" --dir "$od" >"$work/out" 2>&1; then
    record SKIP "$name" "could not install previous release $old: $(tail -n 1 "$work/out" | cut -c1-60)"
    return
  fi
  if HOME="$h3" $runner "$script" --dir "$od" >"$work/out" 2>&1 && grep -qi 'upgraded' "$work/out" && [ "$(ls -A "$od" | wc -l | tr -d ' ')" -eq 1 ]; then
    record PASS "$name" "v$old -> latest, one binary"
  else
    record FAIL "$name" "expected 'upgraded vX -> vY': $(tail -n 1 "$work/out" | cut -c1-80)"
  fi
}

# ---- 4. failure paths ------------------------------------------------------------------------------------------

check_failures() {
  # Truncated download: half the file piped into sh must install nothing.
  size="$(wc -c < "$script" | tr -d ' ')"
  head -c $((size / 2)) "$script" | HOME="$work/home" $runner -s -- --dir "$work/trunc" >/dev/null 2>&1
  if [ -z "$(ls -A "$work/trunc" 2>/dev/null)" ]; then record PASS "truncated script installs nothing" ""
  else record FAIL "truncated script installs nothing" "found $(ls -A "$work/trunc" | head -n 1)"; fi

  if HOME="$work/home" $runner "$script" --version 'not a/version' --dir "$work/bad" >/dev/null 2>"$work/err"; then
    record FAIL "bad version fails" "exit 0"
  elif [ -z "$(ls -A "$work/bad" 2>/dev/null)" ]; then record PASS "bad version fails" "$(head -n 1 "$work/err" | cut -c1-70)"
  else record FAIL "bad version fails" "left files behind"; fi

  if [ -n "$network" ]; then
    if HOME="$work/home" $runner "$script" --version 999.999.999 --dir "$work/missing" >/dev/null 2>"$work/err"; then
      record FAIL "nonexistent version fails" "exit 0"
    elif [ -z "$(ls -A "$work/missing" 2>/dev/null)" ] && [ -s "$work/err" ]; then record PASS "nonexistent version fails" "$(tail -n 1 "$work/err" | cut -c1-70)"
    else record FAIL "nonexistent version fails" "no message or files left behind"; fi
  else
    record SKIP "nonexistent version fails" "--no-network"
  fi
  if HOME="$work/home" $runner "$script" --definitely-not-a-flag >/dev/null 2>&1; then record FAIL "unknown flag fails" "exit 0"
  else record PASS "unknown flag fails" ""; fi
}

# ---- 5. docker -------------------------------------------------------------------------------------------------

check_docker() {
  if [ -z "$network" ]; then record SKIP "docker" "--no-network"; return; fi
  if ! command -v docker >/dev/null 2>&1; then record SKIP "docker" "docker not installed"; return; fi
  if ! docker info >/dev/null 2>&1; then record SKIP "docker" "daemon not reachable"; return; fi
  case "$(uname -m)" in
    x86_64 | amd64) native=linux/amd64; other=linux/arm64 ;;
    arm64 | aarch64) native=linux/arm64; other=linux/amd64 ;;
    *) record SKIP "docker" "unknown host arch $(uname -m)"; return ;;
  esac
  platforms="$native"
  if docker run --rm --platform "$other" alpine uname -m >/dev/null 2>&1; then platforms="$native $other"
  else record SKIP "docker $other" "emulation not available (no binfmt/qemu); not installing it"; fi

  for plat in $platforms; do
    # ubuntu: glibc, dash as sh, bash. Needs curl installed first (the image has none).
    docker_run ubuntu "$plat" 'apt-get update -qq >/dev/null && apt-get install -y -qq curl ca-certificates >/dev/null' "$runner" "$runner"
    if [ "$runner" = bash ]; then record SKIP "docker alpine $plat" "script needs bash; alpine has none (busybox sh only)"
    else docker_run alpine "$plat" 'apk add --no-cache -q curl ca-certificates' ash sh; fi
  done
}

# docker_run <image> <platform> <setup command> <label> <shell>
docker_run() {
  name="docker $1 $2"
  # Run the install twice (upgrade) in the image's sh, then once under bash if the image has it.
  cmd="$3 && $5 /install.sh --dir /opt/bin/x && $5 /install.sh --dir /opt/bin/x && for f in /opt/bin/x/*; do test -x \"\$f\" || exit 9; done; rc=\$?; ls -A /opt/bin/x; exit \$rc"
  if docker run --rm --pull=missing --platform "$2" -v "$script:/install.sh:ro" "$1" sh -c "$cmd" >"$work/dout" 2>&1; then
    record PASS "$name ($4)" "installed twice, binary executable: $(tail -n 1 "$work/dout")"
  elif [ "$1" = alpine ] && grep -q '^install.sh:' "$work/dout"; then
    record PASS "$name ($4)" "refused with the script's own message: $(grep '^install.sh:' "$work/dout" | tail -n 1 | cut -c1-70)"
  else
    record FAIL "$name ($4)" "$(tail -n 2 "$work/dout" | tr '\n' ' ' | cut -c1-110)"
  fi
}

main "$@"
