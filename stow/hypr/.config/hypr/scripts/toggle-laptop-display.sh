#!/usr/bin/env bash

# Toggle the laptop's internal display (first `eDP-*` output).

MONITORS=$(hyprctl monitors all -j)
LAPTOP=$(jq -r '[.[] | select(.name | startswith("eDP"))][0].name // empty' <<<"$MONITORS")

if [ -z "$LAPTOP" ]; then
  notify-send "Display" "No laptop display found" -u critical
  exit 1
fi

# Scale of the display while it is on, kept for when it is enabled again.
SCALE_FILE="${XDG_RUNTIME_DIR:-/tmp}/hypr-laptop-display-scale"

# Get number of active monitors
MONITOR_COUNT=$(jq '[.[] | select(.disabled == false)] | length' <<<"$MONITORS")

# Get laptop monitor status
LAPTOP_DISABLED=$(jq --arg name "$LAPTOP" '.[] | select(.name == $name) | .disabled' <<<"$MONITORS")

if [ "$LAPTOP_DISABLED" = "true" ]; then
  # Enable laptop display if it's disabled, at the scale it had ("auto" when unknown).
  SCALE=$(cat "$SCALE_FILE" 2>/dev/null)
  if [ -n "$SCALE" ]; then
    hyprctl eval "hl.monitor({ output = \"$LAPTOP\", mode = \"preferred\", position = \"auto\", scale = $SCALE })"
  else
    hyprctl eval "hl.monitor({ output = \"$LAPTOP\", mode = \"preferred\", position = \"auto\", scale = \"auto\" })"
  fi
  notify-send "Display" "Laptop display enabled"
elif [ "$MONITOR_COUNT" -gt 1 ]; then
  # Only disable if there are other monitors active
  jq --arg name "$LAPTOP" '.[] | select(.name == $name) | .scale' <<<"$MONITORS" >"$SCALE_FILE"
  hyprctl eval "hl.monitor({ output = \"$LAPTOP\", disabled = true })"
  notify-send "Display" "Laptop display disabled"
else
  notify-send "Display" "Cannot disable only active monitor" -u critical
fi
