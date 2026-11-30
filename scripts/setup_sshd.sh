#!/usr/bin/env bash

# ==========================================================
# sshd: enabled, key-based login only.
#
#   setup_sshd.sh              Called by `setup_services.sh`.
#   setup_sshd.sh --key-only   Turn password login off now (asked by `setup_signin.sh`).
#
# Nobody can be locked out, by construction:
# - sshd not running and not enabled yet: nobody is connected through it, so
#   it is turned on with password login off from the start.
# - sshd already on with password or keyboard-interactive login (OS installer, or you turned it on to
#   set the machine up remotely): left exactly as it is. Password login is only
#   turned off by `--key-only`, which the sign-in step runs after asking, once
#   a key of another machine is authorised.
# Keys come from the GitHub account: the sign-in step copies them into
# `~/.ssh/authorized_keys`.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

DROP_IN="/etc/ssh/sshd_config.d/00-dotfiles.conf"

# Arch: `sshd.service`. Ubuntu: socket activation, `ssh.socket` starts `ssh.service`.
if [ "$DISTRO" = "arch" ]; then
  SSH_UNITS=(sshd.service)
else
  SSH_UNITS=(ssh.socket ssh.service)
fi

function sshd_is_on() {
  local unit
  for unit in "${SSH_UNITS[@]}"; do
    if systemctl is-enabled --quiet "$unit" 2>/dev/null || systemctl is-active --quiet "$unit" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

# Host keys are otherwise only generated when sshd first starts, and `sshd -t` needs them.
sudo ssh-keygen -A

# Effective settings, whatever file they come from: is any login without a key possible?
sshd_settings=$(sshd_effective_settings)
password_login=no
if grep -qiE '^(passwordauthentication|kbdinteractiveauthentication) yes$' <<<"$sshd_settings"; then
  password_login=yes
fi

if [ "${1:-}" = "--key-only" ] || [ -f "$DROP_IN" ] || [ "$password_login" != "yes" ] || ! sshd_is_on; then
  # Validated together with the current configuration before it is installed.
  candidate=$(mktemp)
  cat "$DOTFILES_DIR/etc/ssh/sshd_config.d/00-dotfiles.conf" /etc/ssh/sshd_config >"$candidate"
  sudo sshd -t -f "$candidate"
  rm -f "$candidate"
  sudo install -D -m 0644 "$DOTFILES_DIR/etc/ssh/sshd_config.d/00-dotfiles.conf" "$DROP_IN"
else
  warn "sshd was already on with password or keyboard-interactive login. It is left that way, the sign-in step offers to turn that off."
fi

sudo systemctl enable "${SSH_UNITS[0]}"
# Apply a changed configuration to a running sshd. Existing connections stay open.
if systemd_running && systemctl is-active --quiet "${SSH_UNITS[-1]}"; then
  sudo systemctl reload "${SSH_UNITS[-1]}"
fi
