#!/usr/bin/env bash

# ==========================================================
# Ubuntu: Tools apt does not have, built with `cargo`.
# Arch: All of these come from `pacman` or AUR.
# `cargo install` skips crates that are already at their latest version.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$DISTRO" = "ubuntu" ] || exit 0

cargo install --locked ast-grep jless ripdrag viu vtracer

# `yazi`: File manager, `yazi-build` builds and installs `yazi` and `ya`.
# https://yazi-rs.github.io/docs/installation#crates
cargo install yazi-build
