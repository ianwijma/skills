#!/bin/sh
# install-script template v2
# Canonical installer: only the CONFIG block below is project-specific. Everything outside it is identical in every
# repository (validate.sh diffs it against the template). Do not edit outside the block; change the template instead
# and bump the version marker above.
set -eu
# pipefail is not POSIX but dash 0.5.12+, bash and zsh have it. Use it where available.
# shellcheck disable=SC3040
(set -o pipefail) 2>/dev/null && set -o pipefail || true

# ==== CONFIG START (project-specific; derive every value from `gh release view --json assets`, never guess) ====
# Installs the latest released __BIN__ from GitHub Releases.
#
#   curl -fsSL https://raw.githubusercontent.com/__OWNER__/__REPO__/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/__OWNER__/__REPO__/main/install.sh | sh -s -- --version 1.2.3
#
# Environment: MYTOOL_VERSION, MYTOOL_INSTALL_DIR. Linux and macOS (x86_64, arm64). Windows: use WSL.
repo="__OWNER__/__REPO__"
bin="__BIN__"
tag_prefix="v"                 # release tags look like v1.2.3; "" when they have no prefix
sums_name="SHA256SUMS"         # the published checksum file; "" ONLY if the release really has none
version_arg="--version"        # makes the REAL binary print its version (check the binary; not always --version)
default_dir=".local/bin"       # relative to $HOME, or an absolute path
extra_tools="tar"              # tools extract_archive needs (e.g. "tar", "unzip")
bin_in_archive="$bin"          # path of the binary inside the archive
env_version="${MYTOOL_VERSION:-}"       # rename MYTOOL_ to the project's existing prefix
env_dir="${MYTOOL_INSTALL_DIR:-}"
usage_extra=""                 # extra lines for --help, one per project flag

# asset_name: the release file name for ${os}/${arch}/${version}. os is linux|darwin, arch is x86_64|aarch64.
# A platform the release does not ship must die with a clear message, not 404 later.
# Both musl and glibc builds published? Detect with `ldd --version 2>&1 | grep -qi musl` and choose.
asset_name() {
  case "${os}-${arch}" in
    linux-x86_64) printf '%s\n' "${bin}-${version}-x86_64-unknown-linux-musl.tar.gz" ;;
    linux-aarch64) printf '%s\n' "${bin}-${version}-aarch64-unknown-linux-musl.tar.gz" ;;
    darwin-x86_64) printf '%s\n' "${bin}-${version}-x86_64-apple-darwin.tar.gz" ;;
    darwin-aarch64) printf '%s\n' "${bin}-${version}-aarch64-apple-darwin.tar.gz" ;;
    *) die "${bin} ${version} has no published build for ${os}/${arch}" ;;
  esac
}

# extract_archive <archive> <dir>: unpack so that "<dir>/${bin_in_archive}" exists.
extract_archive() { tar -xzf "$1" -C "$2"; }

# extra_flag <args...>: handle a project-specific flag. On a match set extra_consumed to the number of arguments used
# (1 for a switch, 2 for a flag with a value) and return 0. Keep the project's existing flags working here.
extra_flag() { return 1; }

# custom_latest: print a version to use when none was given (e.g. a --pre lookup); fail to use the default lookup.
custom_latest() { return 1; }

# post_install: runs after a successful install (e.g. add the dir to a shell startup file, if the project did so before).
post_install() { :; }
# ==== CONFIG END ====

# The whole script is one function, called on the last line: a download cut off halfway runs nothing.
main() {
  version="$env_version"
  dir="$env_dir"
  dry_run=""
  force=""
  extra_consumed=0
  tmp="" # global on purpose: the cleanup trap reads it when it runs

  while [ $# -gt 0 ]; do
    case "$1" in
      --version) [ $# -ge 2 ] || die "--version needs a value"; version="$2"; shift ;;
      --dir) [ $# -ge 2 ] || die "--dir needs a value"; dir="$2"; shift ;;
      --force) force=1 ;;
      --dry-run) dry_run=1 ;;
      -h | --help) usage; return 0 ;;
      *)
        extra_consumed=0
        extra_flag "$@" || true
        [ "$extra_consumed" -gt 0 ] || die "unknown option: $1 (try --help)"
        shift $((extra_consumed - 1))
        ;;
    esac
    shift
  done

  # An explicit --dir / env always wins. Otherwise upgrade the copy already on PATH, so a re-run never makes a second one.
  if [ -z "$dir" ]; then
    dir="$(existing_install_dir)" || dir=""
  fi
  if [ -z "$dir" ]; then
    case "$default_dir" in
      /*) dir="$default_dir" ;;
      *) [ -n "${HOME:-}" ] || die "HOME is not set; pass --dir PATH"; dir="$HOME/$default_dir" ;;
    esac
  fi

  need uname
  need mktemp
  for t in $extra_tools; do need "$t"; done
  detect_platform

  if [ -z "$version" ]; then
    version="$(custom_latest)" || version=""
  fi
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
  extract_archive "$tmp/$asset" "$tmp/out"
  src="$tmp/out/$bin_in_archive"
  [ -f "$src" ] || die "${asset} does not contain ${bin_in_archive}"

  # Stage next to the destination (same filesystem), test it, then rename: a failed install never leaves a half-written
  # file. rename(2) over the old file also works while the old binary is running (never write into it in place).
  staged="$dir/.${bin}.new.$$"
  cp "$src" "$staged"
  chmod 755 "$staged"
  # macOS: files fetched with curl are not quarantined, but a browser download of this binary would be. Harmless if absent.
  if [ "$os" = darwin ]; then xattr -d com.apple.quarantine "$staged" >/dev/null 2>&1 || true; fi
  if ! "$staged" "$version_arg" >/dev/null 2>&1; then
    rm -f "$staged"
    die "the downloaded ${bin} does not run on this machine; nothing was installed"
  fi
  mv -f "$staged" "$dir/$bin"

  if [ -n "$current" ]; then say "${bin} upgraded v${current} -> v${version} at ${dir}/${bin}"
  elif [ -n "$had_old" ]; then say "${bin} reinstalled v${version} at ${dir}/${bin}"
  else say "${bin} installed v${version} at ${dir}/${bin}"; fi
  post_install
  path_hint
}

usage() {
  say "Usage: install.sh [--version X.Y.Z] [--dir PATH] [--force] [--dry-run]"
  say "  --version X.Y.Z  install exactly this version (default: the latest release)"
  say "  --dir PATH       install into PATH (default: where it is already installed, else ~/${default_dir})"
  say "  --force          reinstall even when this version is already installed"
  say "  --dry-run        print the download URL and stop"
  if [ -n "$usage_extra" ]; then say "$usage_extra"; fi
}

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "\`$1\` is required but was not found"; }

# $tmp is read when the trap fires, so a quote or space in the path cannot break it.
cleanup() { if [ -n "${tmp:-}" ]; then rm -rf "$tmp"; fi; }

# detect_platform: sets os (linux|darwin) and arch (x86_64|aarch64).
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
  # WSL is Linux here. Pitfalls: /mnt/c is slow and loses the exec bit (check_install_dir), and a Windows binary of the
  # same name earlier on PATH can shadow the install (path_hint).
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
installed_version() {
  out="$("$dir/$bin" "$version_arg" 2>/dev/null)" || return 1
  v="$(printf '%s\n' "$out" | sed -n 's/^[^0-9]*\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*[0-9A-Za-z.+-]*\).*/\1/p' | head -n 1)"
  [ -n "$v" ] || return 1
  printf '%s\n' "$v"
}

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
# Pre-releases need the API (rate limited: 60/hour anonymous, 403 after that). Do that in custom_latest: send
# "Authorization: Bearer $GITHUB_TOKEN" to api.github.com only, and print a rate-limit message on 403/429,
# never "no release found". Do not use `sort -V` there (BSD sort on macOS orders 1.3.0-rc.1 after 1.3.0): build a
# zero-padded key in awk (pre-release sorts before release) and use `LC_ALL=C sort`.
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

main "$@"
