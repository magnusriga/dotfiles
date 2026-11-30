#!/usr/bin/env bash

# Opens the sign-in step of the dotfiles setup in a terminal at login
# (`conf/autostart.lua`), until it has completed once.
# `setup_signin.sh` writes the marker when nothing is left to sign in to.

marker="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/signin-done"
[ ! -e "$marker" ] || exit 0

# This file is a link into the repository: `<repo>/stow/hypr/.config/hypr/scripts/signin.sh`.
repo=$(realpath "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../../../../..")
exec ghostty --title="Sign-ins" --wait-after-command=true -e "$repo/scripts/setup_signin.sh"
