# Claude Guidelines for dotfiles repository

## Commands

- **Run setup**: `~/dotfiles/scripts/bootstrap.sh [-u <user>]` (executed, not sourced; idempotent; creates the target user, default `magnus`, and continues as that user)
- **Run one step**: `bash ~/dotfiles/scripts/setup_<step>.sh`
- **Sign-ins only**: `~/dotfiles/scripts/setup_signin.sh`
- **Lint**: `shellcheck -x scripts/*.sh`

## Rules

- This repository is public: never add tokens, keys, private hostnames or IPs, customer names, `rclone.conf`, kubeconfigs or agent memory.
- Fixes go into the scripts: one entry point, idempotent, works on Arch and Ubuntu.
- Official repositories first (`pacman`, `apt`), AUR or a vendor installer only when no package exists. No pinned versions.
- Never hard-code a hardware vendor, username or home path: detect, or use `$HOME`.
- Files in `/etc` are installed as root-owned copies (`setup_services.sh`), never as links into this repository.
- `stow/` files are live on this machine through symlinks: validate before saving (`Hyprland --verify-config -c <copy>`, `sshd -t`, `zsh -n`).
- `seed/` files are copied once and never overwritten: for config that applications rewrite themselves.

## Style Guidelines

- **Shebang**: `#!/usr/bin/env bash`
- **Start of every script**: `. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"` (sets `set -Eeuo pipefail`, `DISTRO`, `DOTFILES_DIR`, helpers)
- **Indentation**: 2 spaces
- **Comments**: `#`, block comments with `# ==========` headers
- **Conditionals**: `if [ -f "./file.sh" ]; then` style with spaces
- **Functions**: `function name() { ... }`
- **Variables**: uppercase for constants, lowercase for local variables
- **Quoting**: always quote variable references
- **Pipelines**: `pipefail` is on, so never pipe into `grep -q`: capture the output first
