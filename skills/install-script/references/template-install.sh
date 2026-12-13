#!/bin/sh
# Installs the latest released __BIN__ from GitHub Releases.
#
#   curl -fsSL https://raw.githubusercontent.com/__OWNER__/__REPO__/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/__OWNER__/__REPO__/main/install.sh | sh -s -- --version 1.2.3
#
# Options                                                     Environment
#   --version X.Y.Z  install exactly this version              MYTOOL_VERSION
#   --dir PATH       install into PATH (default ~/.local/bin)  MYTOOL_INSTALL_DIR
#   --force          reinstall even when this version is already installed
#   --dry-run        print the download URL and stop
#   -h, --help       show this help
# GITHUB_TOKEN is not needed: the latest version is read from the github.com redirect, not the rate-limited API.
# Re-running the script upgrades the existing install in place (never a second copy): without --dir, a __BIN__ already
# on your PATH that this script could have installed (a regular file in a folder you can write to) is replaced where it is.
# Same version: "already up to date", nothing is downloaded. Linux and macOS (x86_64, arm64). Windows: use WSL.
#
# TEMPLATE NOTES (delete before shipping)
# - Everything marked ">>> ADAPT" depends on what the real release publishes. Check `gh release view --json assets` first.
# - The env prefix MYTOOL_ is a placeholder: rename it to the project's prefix.
# - Written for POSIX sh (dash, bash 3.2 on macOS, busybox). No bashisms: no [[ ]], no local, no arrays, no ${var,,}.

set -eu
# pipefail is not POSIX but dash 0.5.12+, bash and zsh have it. Use it where available.
# shellcheck disable=SC3040
(set -o pipefail) 2>/dev/null && set -o pipefail || true

# The whole script is one function, called on the last line: a download cut off halfway runs nothing.
main() {
  # >>> ADAPT
  repo="__OWNER__/__REPO__"
  bin="__BIN__"
  tag_prefix="v"            # release tags look like v1.2.3; use "" when they do not have the prefix
  sums_name="SHA256SUMS"    # the published checksum file; set "" ONLY if the release really has none (then say so below)
  # <<<

  version="${MYTOOL_VERSION:-}"
  dir="${MYTOOL_INSTALL_DIR:-}"
  dry_run=""
  force=""
  # >>> ADAPT: the argument that makes the REAL binary print its version (check with the downloaded binary; not always --version)
  version_arg="--version"
  # <<<
  tmp="" # global on purpose: the cleanup trap reads it when it runs

  while [ $# -gt 0 ]; do
    case "$1" in
      --version) [ $# -ge 2 ] || die "--version needs a value"; version="$2"; shift ;;
      --dir) [ $# -ge 2 ] || die "--dir needs a value"; dir="$2"; shift ;;
      --force) force=1 ;;
      --dry-run) dry_run=1 ;;
      -h | --help) usage; return 0 ;;
      *) die "unknown option: $1 (try --help)" ;;
    esac
    shift
  done

  # An explicit --dir / env always wins. Otherwise upgrade the copy already on PATH, so a re-run never makes a second one.
  if [ -z "$dir" ]; then
    dir="$(existing_install_dir)" || dir=""
  fi
  if [ -z "$dir" ]; then
    [ -n "${HOME:-}" ] || die "HOME is not set; pass --dir PATH"
    dir="$HOME/.local/bin"
  fi

  need uname
  need mktemp
  need tar # >>> ADAPT: unzip for .zip archives
  detect_platform

  if [ -z "$version" ]; then
    version="$(latest_version)" || die "could not find the latest release of ${repo} (does it have a published, non-draft, non-pre-release release?)"
  fi
  version="${version#"$tag_prefix"}"
  # Only plain version characters: the value ends up in a URL and a file name.
  case "$version" in
    [0-9]*) ;;
    *) die "not a version: ${version}" ;;
  esac
  case "$version" in
    *[!0-9A-Za-z._+-]*) die "not a version: ${version}" ;;
  esac

  asset="$(asset_name)"
  base="https://github.com/${repo}/releases/download/${tag_prefix}${version}"
  say "Installing ${bin} ${version} for ${os}/${arch}"
  if [ -n "$dry_run" ]; then
    say "${base}/${asset}"
    return 0
  fi

  # Compare with what is installed. Unreadable version (old build, binary will not run): just reinstall.
  current=""
  had_old=""
  if [ -f "$dir/$bin" ]; then
    had_old=1
    current="$(installed_version)" || current=""
  fi
  if [ -n "$current" ] && [ "$current" = "$version" ] && [ -z "$force" ]; then
    say "${bin} is already up to date (v${version}) at ${dir}/${bin}. Use --force to reinstall."
    return 0
  fi

  check_install_dir
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/${bin}-install.XXXXXX")" || die "could not create a temporary directory"
  trap cleanup EXIT
  trap 'exit 1' HUP INT TERM

  fetch "${base}/${asset}" "$tmp/$asset" || die "could not download ${base}/${asset} (is there a build of ${version} for ${os}/${arch}?)"

  if [ -n "$sums_name" ]; then
    fetch "${base}/${sums_name}" "$tmp/$sums_name" || die "could not download ${sums_name}"
    want="$(awk -v f="$asset" '{ n = $2; sub(/^\*/, "", n); if (n == f) { print $1; exit } }' "$tmp/$sums_name")"
    [ -n "$want" ] || die "${sums_name} has no entry for ${asset}"
    got="$(sha256_of "$tmp/$asset")"
    [ "$want" = "$got" ] || die "checksum mismatch for ${asset}; nothing was installed"
  else
    say "Warning: this release publishes no checksums, so the download is not verified."
  fi

  mkdir "$tmp/out"
  # >>> ADAPT: archive format and where the binary sits inside it (e.g. "$bin", "dir/$bin", or no archive at all)
  tar -xzf "$tmp/$asset" -C "$tmp/out"
  src="$tmp/out/$bin"
  # <<<
  [ -f "$src" ] || die "${asset} does not contain ${bin}"

  # Stage next to the destination (same filesystem), test it, then rename: an existing binary is replaced in one
  # step, also while it is running, and a failed install never leaves a half-written file.
  staged="$dir/.${bin}.new.$$"
  cp "$src" "$staged"
  chmod 755 "$staged"
  # macOS: files fetched with curl are not quarantined, but a browser download of this binary would be. Harmless if absent.
  if [ "$os" = darwin ]; then xattr -d com.apple.quarantine "$staged" >/dev/null 2>&1 || true; fi
  # >>> ADAPT: the flag that makes the binary print its version, and what to compare it with (or drop the check)
  if ! "$staged" "$version_arg" >/dev/null 2>&1; then
    rm -f "$staged"
    die "the downloaded ${bin} does not run on this machine; nothing was installed"
  fi
  # <<<
  # rename(2) over the old file: works while the old binary is running (never write into it in place).
  mv -f "$staged" "$dir/$bin"

  if [ -n "$current" ]; then say "${bin} upgraded v${current} -> v${version} at ${dir}/${bin}"
  elif [ -n "$had_old" ]; then say "${bin} reinstalled v${version} at ${dir}/${bin}"
  else say "${bin} installed v${version} at ${dir}/${bin}"; fi
  path_hint
}

usage() {
  cat <<'EOF'
Usage: install.sh [--version X.Y.Z] [--dir PATH] [--force] [--dry-run]
  --version X.Y.Z  install exactly this version (default: the latest release)
  --dir PATH       install into PATH (default: where it is already installed, else ~/.local/bin)
  --force          reinstall even when this version is already installed
  --dry-run        print the download URL and stop
EOF
}

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "\`$1\` is required but was not found"; }

# Single quotes: $tmp is read when the trap fires, so a quote or space in the path cannot break it.
cleanup() { if [ -n "${tmp:-}" ]; then rm -rf "$tmp"; fi; }

# detect_platform: sets os (linux|darwin) and arch (x86_64|aarch64). Names must match the release assets (see asset_name).
detect_platform() {
  case "$(uname -s)" in
    Linux) os=linux ;;
    Darwin) os=darwin ;;
    MINGW* | MSYS* | CYGWIN*) die "native Windows is not supported. Run this inside WSL: https://learn.microsoft.com/windows/wsl/install" ;;
    *) die "unsupported system: $(uname -s). Supported: Linux and macOS (Windows: WSL)." ;;
  esac
  case "$(uname -m)" in
    x86_64 | amd64) arch=x86_64 ;;
    arm64 | aarch64) arch=aarch64 ;;
    *) die "unsupported processor: $(uname -m). Supported: x86_64 and arm64." ;;
  esac
  # An Intel shell running under Rosetta 2 on an Apple silicon Mac reports x86_64. Install the native build.
  if [ "$os" = darwin ] && [ "$arch" = x86_64 ]; then
    if [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)" = 1 ]; then arch=aarch64; fi
  fi
  # WSL is Linux for this script. Two pitfalls: files under /mnt/c are slow and lose the executable bit (see check_install_dir),
  # and a Windows binary of the same name earlier on PATH can shadow the install (see path_hint).
}

# asset_name: the release file name for ${os}/${arch}/${version}. >>> ADAPT: copy the real names from `gh release view`.
# Never guess. A platform the release does not ship must die with a clear message, not 404 later.
# If both musl and glibc builds are published, pick musl for static-everywhere, or detect with
#   ldd --version 2>&1 | grep -qi musl   (Alpine) and choose accordingly.
asset_name() {
  case "${os}-${arch}" in
    linux-x86_64) printf '%s\n' "${bin}-${version}-x86_64-unknown-linux-musl.tar.gz" ;;
    linux-aarch64) printf '%s\n' "${bin}-${version}-aarch64-unknown-linux-musl.tar.gz" ;;
    darwin-x86_64) printf '%s\n' "${bin}-${version}-x86_64-apple-darwin.tar.gz" ;;
    darwin-aarch64) printf '%s\n' "${bin}-${version}-aarch64-apple-darwin.tar.gz" ;;
    *) die "${bin} ${version} has no published build for ${os}/${arch}" ;;
  esac
}

# existing_install_dir: prints the folder of a ${bin} already on PATH that this installer could have put there: a regular
# file (not a symlink: Homebrew and friends link), in a folder we can write to, outside package-manager locations.
# Prints nothing and fails otherwise, so the default dir is used.
existing_install_dir() {
  found="$(command -v "$bin" 2>/dev/null)" || return 1
  case "$found" in
    /*) ;;
    *) return 1 ;;
  esac
  case "$found" in
    /usr/bin/* | /bin/* | /usr/sbin/* | /sbin/* | /opt/homebrew/* | /home/linuxbrew/* | /snap/* | /nix/* | /mnt/* | */Cellar/*) return 1 ;;
  esac
  [ -f "$found" ] && [ ! -L "$found" ] || return 1
  edir="${found%/*}"
  [ -n "$edir" ] && [ -w "$edir" ] || return 1
  printf '%s\n' "$edir"
}

# installed_version: the version the installed binary reports, e.g. "0.1.1"; fails when it cannot be read.
# >>> ADAPT: the sed picks the first x.y.z in the output. If the real output differs (JSON, date-based versions), change it.
installed_version() {
  out="$("$dir/$bin" "$version_arg" 2>/dev/null)" || return 1
  v="$(printf '%s\n' "$out" | sed -n 's/^[^0-9]*\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*[0-9A-Za-z.+-]*\).*/\1/p' | head -n 1)"
  [ -n "$v" ] || return 1
  printf '%s\n' "$v"
}
# <<<

check_install_dir() {
  case "$dir" in
    /mnt/[a-z]/*) say "Warning: ${dir} is on a Windows drive (WSL). Linux binaries there can be slow or lose their executable bit. Prefer a path under your Linux home." ;;
  esac
  mkdir -p "$dir" 2>/dev/null || die "cannot create ${dir}. Pass --dir PATH to a folder you can write to."
  [ -w "$dir" ] || die "${dir} is not writable. Pass --dir PATH to a folder you can write to (no sudo needed for ~/.local/bin)."
}

path_hint() {
  case ":${PATH:-}:" in
    *":${dir}:"*) ;;
    *) say "${dir} is not on your PATH. Add this to your shell startup file:  export PATH=\"${dir}:\$PATH\"" ;;
  esac
  # command -v can return a different copy first (an older install, or a Windows .exe via WSL's PATH).
  found="$(command -v "$bin" 2>/dev/null || true)"
  if [ -n "$found" ] && [ "$found" != "$dir/$bin" ]; then
    say "Note: your shell currently finds ${found} first, not the one just installed."
  fi
}

# fetch <url> <file>: https only, TLS 1.2+, retries. curl first, wget as fallback.
fetch() {
  if command -v curl >/dev/null 2>&1; then
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --tlsv1.2 \
      --retry 3 --retry-delay 1 --output "$2" "$1"
  elif command -v wget >/dev/null 2>&1; then
    wget --quiet --https-only --tries=3 --output-document="$2" "$1"
  else
    die "curl or wget is required"
  fi
}

# latest_version: newest full release, read from the github.com /releases/latest redirect (no API, no rate limit).
# It lands on .../releases/tag/<tag>; with no full release it lands on .../releases and we fail.
# Pre-releases need the API (rate limited: 60/hour anonymous, 403 after that). If you add --pre, send
# "Authorization: Bearer $GITHUB_TOKEN" to api.github.com only, and print a rate-limit message on 403/429,
# never "no release found".
latest_version() {
  url="https://github.com/${repo}/releases/latest"
  if command -v curl >/dev/null 2>&1; then
    final="$(curl --fail --silent --show-error --location --head --proto '=https' --proto-redir '=https' --tlsv1.2 \
      --retry 3 --retry-delay 1 --output /dev/null --write-out '%{url_effective}' "$url")" || return 1
  elif command -v wget >/dev/null 2>&1; then
    final="$(wget --spider --server-response --max-redirect=0 --https-only "$url" 2>&1 | sed -n 's/^ *[Ll]ocation: *//p' | head -n 1 | tr -d '\r')" || true
  else
    die "curl or wget is required"
  fi
  case "$final" in
    */releases/tag/*) tag="${final##*/releases/tag/}" ;;
    *) return 1 ;;
  esac
  [ -n "$tag" ] || return 1
  printf '%s\n' "${tag#"$tag_prefix"}"
}

# sha256_of <file>: sha256sum on Linux, shasum on macOS, openssl as a last resort.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{ print $1 }'
  elif command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{ print $1 }'
  elif command -v openssl >/dev/null 2>&1; then openssl dgst -sha256 -r "$1" | awk '{ print $1 }'
  else die "sha256sum, shasum or openssl is required to verify the download"; fi
}

# If you add a version sort (e.g. to pick the highest pre-release), do NOT use `sort -V`: BSD sort on macOS orders
# 1.3.0-rc.1 after 1.3.0. Build a zero-padded key in awk (pre-release sorts before release) and use `LC_ALL=C sort`.

main "$@"
