#!/usr/bin/env bash

# Hyprland plugins, managed by `hyprpm`. Run at session start (`conf/autostart.lua`).
# - `hyprpm` builds plugins against the running Hyprland, so they can only be
#   built from inside a session: the first login installs them, and the first
#   login after a Hyprland update rebuilds them.
# - `hyprpm` records the ABI hash its plugins are built for in `state.toml`, only
#   once every plugin is built, and loads none while it differs from Hyprland's.
# - HyprCapture (screenshots and screen recording): https://github.com/gfhdhytghd/HyprCapture
# - `hyprpm` installs the Hyprland headers with `sudo`, which is passwordless.
#   Its only question, whether to trust the plugin repository, is answered by `yes`.
# - The build needs the network: it waits for a connection, and a login without
#   one changes nothing, so the next login tries again.
# - A build that fails with the network up is not repeated at every login, only
#   after the next Hyprland update. To try again sooner, delete `$state`.
# - The build is limited to 4 CPU threads: a laptop without a battery can lose
#   power under full load, and an interrupted build starts over at every login.

state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/hyprpm-failed"
version=$(hyprctl version -j | jq -r '.abiHash')
plugins=$(hyprpm list)

if [[ "$plugins" != *hyprcapture* || "$plugins" == *"failed to build"* ]] ||
  ! grep -qwF "$version" "/var/cache/hyprpm/$(id -un)/state.toml"; then
  if [ "$(cat "$state" 2>/dev/null)" = "$version" ]; then
    notify-send "Hyprland plugins" "HyprCapture is not available: its build failed for this Hyprland version. Delete $state to try again."
    exit 1
  fi
  # Wait up to ten minutes for the network.
  for _ in $(seq 120); do
    curl -fsS -o /dev/null --max-time 5 https://github.com && break
    sleep 5
  done
  if ! curl -fsS -o /dev/null --max-time 5 https://github.com; then
    notify-send "Hyprland plugins" "No network: HyprCapture is built at the next login."
    exit 1
  fi
  notify-send "Hyprland plugins" "Building HyprCapture, this takes a few minutes."
  # Limit this script, and with it every build process it starts.
  taskset -cp 0-3 "$$" >/dev/null
  # `--force` also retries a failed first install, which `update` takes for up to date.
  if yes | hyprpm update --force &&
    { [[ "$plugins" == *hyprcapture* ]] || yes | hyprpm add https://github.com/gfhdhytghd/HyprCapture; } &&
    hyprpm enable hyprcapture; then
    rm -f "$state"
  else
    mkdir -p "$(dirname "$state")"
    echo "$version" >"$state"
    notify-send -u critical "Hyprland plugins" "Building HyprCapture failed. It is tried again after the next Hyprland update."
    exit 1
  fi
fi

# Load enabled plugins into the running compositor (`enable` only marks state on disk).
hyprpm reload -n
