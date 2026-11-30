#!/usr/bin/env bash

# ==========================================================
# Plugins and themes that tools load from git checkouts:
# tmux, eza, delta, yazi.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# ==========================================================
# tmux: plugin manager and plugins, loaded from `.tmux.conf`.
# `catppuccin/tmux` recommends its latest release tag.
# ==========================================================
tmux_plugins="$HOME/.config/tmux/plugins"
clone_or_update_repo https://github.com/tmux-plugins/tpm "$tmux_plugins/tpm"
clone_or_update_repo https://github.com/catppuccin/tmux.git "$tmux_plugins/catppuccin/tmux" "$(github_latest_tag catppuccin/tmux)"
clone_or_update_repo https://github.com/tmux-plugins/tmux-battery "$tmux_plugins/tmux-battery"
clone_or_update_repo https://github.com/tmux-plugins/tmux-cpu "$tmux_plugins/tmux-cpu"

# ==========================================================
# eza: community themes, kept as reference next to the theme from `stow/eza`.
# ==========================================================
clone_or_update_repo https://github.com/eza-community/eza-themes.git "$HOME/.local/share/eza/eza-themes"

# ==========================================================
# delta: `themes.gitconfig`, included from `.gitconfig`.
# ==========================================================
clone_or_update_repo https://github.com/dandavison/delta.git "$HOME/.config/delta"

# ==========================================================
# yazi: plugins.
# Plugins `arrow`, `folder-rules` and `system-clipboard` come from `stow/yazi`.
# ==========================================================
yazi_plugins="$HOME/.config/yazi/plugins"
clone_or_update_repo https://github.com/sharklasers996/eza-preview.yazi "$yazi_plugins/eza-preview.yazi"
clone_or_update_repo https://github.com/boydaihungst/restore.yazi "$yazi_plugins/restore.yazi"

YAZI_PACKAGES=(
  yazi-rs/plugins:full-border
  dedukun/relative-motions
  Reledia/glow
  yazi-rs/plugins:jump-to-char
  dedukun/bookmarks
  yazi-rs/plugins:chmod
  Lil-Dank/lazygit
  yazi-rs/plugins:smart-filter
  yazi-rs/plugins:smart-paste
  yazi-rs/plugins:git
  Rolv-Apneseth/starship
  yazi-rs/plugins:diff
  yazi-rs/plugins:toggle-pane
)
installed_packages=$(ya pkg list)
for package in "${YAZI_PACKAGES[@]}"; do
  if ! grep -qF "$package " <<<"$installed_packages"; then
    ya pkg add "$package"
  fi
done
ya pkg upgrade
