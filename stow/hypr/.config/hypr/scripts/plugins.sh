#!/usr/bin/env bash

# Hyprland plugins, managed by `hyprpm`. Run at session start (`conf/autostart.lua`).
# - `hyprpm` builds plugins against the running Hyprland, so they can only be
#   installed from inside a session: the first login installs them.
# - HyprCapture (screenshots and screen recording): https://github.com/gfhdhytghd/HyprCapture
# - `hyprpm` installs the Hyprland headers with `sudo`, which is passwordless.
#   Its only question, whether to trust the plugin repository, is answered by `yes`.
# - The build needs the network: it waits for a connection, and a login without
#   one changes nothing, so the next login tries again.
# - A build that fails with the network up is not repeated at every login, only
#   after the next Hyprland update. To try again sooner, delete the state file.

state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/hyprpm-failed"
version=$(hyprctl version -j | jq -r '.commit')

if ! hyprpm list | grep -q "hyprcapture"; then
  if [ "$(cat "$state" 2>/dev/null)" = "$version" ]; then
    notify-send "Hyprland plugins" "HyprCapture is not installed: its build failed for this Hyprland version. Delete $state to try again."
    exit 1
  fi
  # Wait up to ten minutes for the network.
  for _ in $(seq 120); do
    curl -fsS -o /dev/null --max-time 5 https://github.com && break
    sleep 5
  done
  if ! curl -fsS -o /dev/null --max-time 5 https://github.com; then
    notify-send "Hyprland plugins" "No network: HyprCapture is installed at the next login."
    exit 1
  fi
  notify-send "Hyprland plugins" "Building HyprCapture, this takes a few minutes."
  if yes | hyprpm update && yes | hyprpm add https://github.com/gfhdhytghd/HyprCapture && hyprpm enable hyprcapture; then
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
