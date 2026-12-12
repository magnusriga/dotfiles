#!/usr/bin/env bash

# ==========================================================
# Single entry point: sets up a new Arch Linux or Ubuntu machine.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/magnusriga/dotfiles/main/scripts/bootstrap.sh)
#
# or, from a clone: `~/dotfiles/scripts/bootstrap.sh [-u <user>]`.
#
# - Runs from anywhere: as root, as any other user, or as the target user.
#   The machine is set up for the target user (default `magnus`, `-u` to
#   change), who is created when missing. The run then continues as that user.
# - Executed, not sourced. Safe to re-run: every step is idempotent.
# - Asks for the sudo password (unless root) and, for a new user, that user's
#   password. Then needs no input. The sign-in step (`setup_signin.sh`) opens
#   by itself at the first graphical login after the reboot.
# - Required steps stop the run when they fail. Optional steps (downloads
#   from third parties) are reported at the end and do not fail the run,
#   re-run to retry them.
# ==========================================================
set -Eeuo pipefail

REPO_URL="https://github.com/magnusriga/dotfiles.git"

# Agent memory and tool trust are keyed to `/home/magnus/nfront`.
TARGET_USER="magnus"
while getopts "u:" option; do
  case "$option" in
  u) TARGET_USER="$OPTARG" ;;
  *)
    echo "Usage: $0 [-u <user>]" >&2
    exit 1
    ;;
  esac
done
[ "$(id -u "$TARGET_USER" 2>/dev/null || echo 1000)" -ne 0 ] || {
  echo "ERROR: The target user must not be root." >&2
  exit 1
}

# Only Arch Linux and Ubuntu are supported, checked before anything is changed.
os_id=$(. /etc/os-release && echo "$ID")
case "$os_id" in
arch | archarm | ubuntu) ;;
*)
  echo "ERROR: Unsupported distribution '$os_id', only Arch Linux and Ubuntu are supported." >&2
  exit 1
  ;;
esac
# Ubuntu: 26.04 is the first release whose repositories hold the desktop packages.
if [ "$os_id" = "ubuntu" ]; then
  ubuntu_version=$(. /etc/os-release && echo "$VERSION_ID")
  if dpkg --compare-versions "$ubuntu_version" lt 26.04; then
    echo "ERROR: Ubuntu $ubuntu_version is not supported, 26.04 or later is needed." >&2
    exit 1
  fi
fi

# Directory of this script when it runs from a clone, empty when piped (e.g. from `curl`).
CLONE_DIR=""
if [ -f "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/lib.sh" ]; then
  CLONE_DIR="$(cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
fi

# Run a command as root: directly when root, through `sudo` otherwise.
function as_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

# ==========================================================
# Root access: one password prompt for the whole run.
# ==========================================================
if [ "$(id -u)" -ne 0 ]; then
  command -v sudo >/dev/null || {
    echo "ERROR: sudo is missing. Run this script as root instead." >&2
    exit 1
  }
  # Nothing to ask when sudo is already passwordless (re-runs).
  sudo -n true 2>/dev/null || sudo -v
  # The first package installation can outlast sudo's timeout: keep it alive
  # until the run continues as the target user, who has passwordless sudo.
  while sudo -n true 2>/dev/null; do sleep 50; done &
  SUDO_KEEPALIVE_PID=$!
  trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT
fi

# ==========================================================
# Target user: created when missing, with a password chosen at the prompt.
# ==========================================================
if ! id "$TARGET_USER" &>/dev/null; then
  as_root useradd --create-home --shell /bin/bash "$TARGET_USER"
fi
# `P` means a usable password is set. SDDM login needs one.
if [ "$(as_root passwd --status "$TARGET_USER" | awk '{ print $2 }')" != "P" ]; then
  if [ -t 0 ]; then
    echo "Choose a password for $TARGET_USER:"
    as_root passwd "$TARGET_USER"
  else
    echo "WARNING: No terminal to ask for a password. Set one before rebooting: passwd $TARGET_USER" >&2
  fi
fi

# `sudo` and `git`, after the last question so nothing waits behind this step.
if ! command -v sudo >/dev/null || ! command -v git >/dev/null; then
  if command -v pacman >/dev/null; then
    as_root pacman -Syu --noconfirm --needed sudo git
  else
    as_root apt-get update
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y sudo git
  fi
fi

# Passwordless sudo for the target user (sudo ignores drop-in names containing a dot), drop-in validated with `visudo` before it is installed.
# Also needed at runtime: `hypr/scripts/wallpaper.sh` syncs the login wallpaper with `sudo -n`.
sudoers_tmp=$(mktemp)
printf '%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$TARGET_USER" >"$sudoers_tmp"
as_root visudo -cf "$sudoers_tmp" >/dev/null
as_root install -m 0440 -o root -g root "$sudoers_tmp" "/etc/sudoers.d/10-dotfiles-${TARGET_USER//./_}"
rm -f "$sudoers_tmp"

# User manager of the target user, so its units can be enabled without a login
# session (`XDG_RUNTIME_DIR` is set in `lib.sh`). Lingering also keeps the
# Google Drive mounts and the agents' services independent of the desktop session.
if [ -d /run/systemd/system ]; then
  as_root loginctl enable-linger "$TARGET_USER"
  as_root systemctl start "user@$(id -u "$TARGET_USER").service"
fi

# ==========================================================
# Continue as the target user, from the clone in that user's home.
# ==========================================================
TARGET_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
if [ "$(id -un)" != "$TARGET_USER" ] || [ "$CLONE_DIR" != "$(realpath -m "$TARGET_HOME/dotfiles")" ]; then
  # Home directories are private: only root can look inside another user's.
  if ! as_root test -d "$TARGET_HOME/dotfiles"; then
    if [ -n "$CLONE_DIR" ]; then
      as_root cp -a "$CLONE_DIR" "$TARGET_HOME/dotfiles"
      as_root chown -R "$TARGET_USER": "$TARGET_HOME/dotfiles"
    else
      sudo -H -u "$TARGET_USER" git clone "$REPO_URL" "$TARGET_HOME/dotfiles"
    fi
  elif [ -z "$CLONE_DIR" ]; then
    # Over HTTPS whatever `origin` is (the sign-in step switches it to SSH), so
    # nothing is asked. A clone with its own changes is used as it is.
    sudo -H -u "$TARGET_USER" env GIT_TERMINAL_PROMPT=0 git -C "$TARGET_HOME/dotfiles" pull --ff-only "$REPO_URL" main ||
      echo "NOTE: $TARGET_HOME/dotfiles could not be updated (local changes?), it is used as it is."
  elif [ "$CLONE_DIR" != "$(as_root realpath -m "$TARGET_HOME/dotfiles")" ]; then
    echo "NOTE: $TARGET_HOME/dotfiles already exists and is the copy that runs, not $CLONE_DIR."
  fi
  # A clone that was cut off (power loss, kill) has no scripts: say so plainly.
  as_root test -f "$TARGET_HOME/dotfiles/scripts/bootstrap.sh" || {
    echo "ERROR: $TARGET_HOME/dotfiles is incomplete. Remove that directory and run this command again." >&2
    exit 1
  }
  cd /
  [ -z "${SUDO_KEEPALIVE_PID:-}" ] || kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
  exec sudo -H -u "$TARGET_USER" bash "$TARGET_HOME/dotfiles/scripts/bootstrap.sh" -u "$TARGET_USER"
fi

. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# ==========================================================
# Step runner.
# Each step is its own script, run in a child process.
# ==========================================================
FAILED_OPTIONAL_STEPS=()

function required_step() {
  log "[required] $1"
  bash "$SCRIPTS_DIR/$1" || die "Step $1 failed, see the error above. Fix it and re-run $0."
}

function optional_step() {
  log "[optional] $1"
  bash "$SCRIPTS_DIR/$1" || {
    warn "Step $1 failed, continuing."
    FAILED_OPTIONAL_STEPS+=("$1")
  }
}

# ==========================================================
# Steps, in order.
# ==========================================================
# Locale, timezone, keymap.
required_step setup_system.sh
# Official repositories, including hardware-specific packages.
required_step setup_packages.sh
# Software the official repositories do not have. Each script skips itself
# on the distribution it does not apply to.
optional_step setup_packages_chatgpt.sh # Arch: OpenAI's repository.
optional_step setup_packages_aur.sh     # Arch: AUR.
optional_step setup_packages_cargo.sh  # Ubuntu: `cargo`.
optional_step setup_packages_manual.sh # Ubuntu: vendor releases and installers.
optional_step setup_nvm.sh             # Ubuntu: `node` through `nvm`.
# Directories, `stow`, seeded config files.
required_step setup_dotfiles.sh
# Groups, system config, services, sshd, login shell, user units.
required_step setup_services.sh
# User-level tools and assets.
optional_step setup_bun.sh
optional_step setup_agents.sh
optional_step setup_plugins.sh
optional_step setup_fonts.sh
# Swap file as overflow behind zram. Last, so its free-space check sees the
# disk with everything above installed.
required_step setup_swap.sh

# ==========================================================
# Summary.
# ==========================================================
if [ "${#FAILED_OPTIONAL_STEPS[@]}" -gt 0 ]; then
  log "Setup complete. Optional steps with something left: ${FAILED_OPTIONAL_STEPS[*]}."
  echo "Their messages are above, usually a third-party download or package that is broken upstream."
  echo "Re-run $0 any time to retry them."
else
  log "Setup complete."
fi

# The sign-in step belongs in the desktop session after the reboot: it needs a
# browser, the keyring, the SSH agent and group `docker`.
if [ "$DISTRO" = "arch" ]; then
  log "Next: reboot and log in as $TARGET_USER. A terminal opens with the sign-in step."
  echo "(If it does not, run: $SCRIPTS_DIR/setup_signin.sh)"
else
  log "Next: reboot, log in as $TARGET_USER and run the sign-in step: $SCRIPTS_DIR/setup_signin.sh"
fi
