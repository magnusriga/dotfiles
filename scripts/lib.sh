#!/usr/bin/env bash

# ==========================================================
# Shared setup for every script in this directory.
# - Each `setup_*.sh` script starts by sourcing this file, so every step
#   also works when run on its own, e.g. `bash scripts/setup_fonts.sh`.
# - Fail-fast: any failing command stops the script, the `ERR` trap names
#   the file and line.
# ==========================================================
set -Eeuo pipefail
trap 'echo "ERROR: ${BASH_SOURCE[0]##*/} line $LINENO: \`$BASH_COMMAND\` exited with $?." >&2' ERR

# shellcheck disable=SC2034 # Used by the scripts that source this file.
SCRIPTS_DIR="$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck disable=SC2034
DOTFILES_DIR="$(dirname "$SCRIPTS_DIR")"

# ==========================================================
# Distribution: `arch` or `ubuntu`.
# ==========================================================
DISTRO="$(. /etc/os-release && echo "$ID")"
case "$DISTRO" in
arch | archarm) DISTRO="arch" ;;
ubuntu) ;;
*)
  echo "ERROR: Unsupported distribution '$DISTRO', only Arch Linux and Ubuntu are supported." >&2
  exit 1
  ;;
esac

# ==========================================================
# Paths shared by the scripts.
# ==========================================================
# Downloads and source builds.
# shellcheck disable=SC2034
BUILD_HOME="$HOME/build"
# `bun` global packages and, on Ubuntu, `bun` itself.
export BUN_INSTALL="$HOME/.bun"
# `nvm`, Ubuntu only.
export NVM_DIR="$HOME/.nvm"

# User manager socket, for `systemctl --user` when the script runs outside a
# login session (`bootstrap.sh` switches user with `sudo`).
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

# Tools installed for the user during the run.
export PATH="$HOME/.local/bin:$BUN_INSTALL/bin:$HOME/.cargo/bin:$HOME/go/bin:$PATH"
# Ubuntu: `node`, `npm` and global npm packages of the newest `nvm` node, which
# `setup_nvm.sh` makes nvm's default. Sorted by version, not by name.
if [ -d "$NVM_DIR/versions/node" ]; then
  NVM_NODE_BIN=$(find "$NVM_DIR/versions/node" -mindepth 2 -maxdepth 2 -name bin | sort -V | tail -n 1)
  [ -z "$NVM_NODE_BIN" ] || export PATH="$NVM_NODE_BIN:$PATH"
fi

# ==========================================================
# Helpers.
# ==========================================================
function log() {
  printf '\n==> %s\n' "$*"
}

function warn() {
  printf 'WARNING: %s\n' "$*" >&2
}

function die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

# True when systemd is the running init, i.e. units can be started.
function systemd_running() {
  [ -d /run/systemd/system ]
}

# Print the effective sshd settings (`sshd -T`).
# sshd needs its privilege separation directory for that. On Ubuntu only
# `ssh.service` creates it, and with socket activation that service has not
# run until the first connection, so it is created here when missing.
function sshd_effective_settings() {
  sudo mkdir -p /run/sshd
  sudo sshd -T
}

# Resolve latest release tag of GitHub repository `owner/repo`.
# - Follows the `releases/latest` redirect instead of calling `api.github.com`,
#   which is rate limited (60 unauthenticated requests per hour).
# - Prints tag exactly as GitHub names it (e.g. `v1.2.3`, `tectonic@0.17.0`).
function github_latest_tag() {
  local url
  url=$(curl -fsSIL -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest")
  case "$url" in
  */releases/tag/*) echo "${url##*/releases/tag/}" ;;
  *)
    echo "ERROR: No release tag found for $1." >&2
    return 1
    ;;
  esac
}

# Clone git repository, or update existing clone.
# - `$1`: Repository URL.
# - `$2`: Target directory.
# - `$3`: Optional git ref (tag) to check out, otherwise latest default branch.
function clone_or_update_repo() {
  local url="$1" dir="$2" ref="${3:-}"
  if [ -d "$dir/.git" ]; then
    # `--force`: Moving tags (e.g. `latest`) are updated instead of rejected.
    git -C "$dir" fetch --quiet --tags --force --prune origin
  else
    [ ! -e "$dir" ] || die "$dir exists and is not a git checkout of $url. Move it away, then re-run."
    git clone --quiet "$url" "$dir"
  fi
  if [ -n "$ref" ]; then
    git -C "$dir" checkout --quiet "$ref"
  else
    git -C "$dir" remote set-head origin --auto >/dev/null
    git -C "$dir" checkout --quiet "$(git -C "$dir" rev-parse --abbrev-ref origin/HEAD | sed 's|^origin/||')"
    git -C "$dir" pull --quiet --ff-only
  fi
}
