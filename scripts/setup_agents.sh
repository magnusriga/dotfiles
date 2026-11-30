#!/usr/bin/env bash

# ==========================================================
# AI coding agents: Claude Code and its plugins, agent tools.
# - Settings come from the repository: `stow/claude`, `stow/codex`, and the
#   seeded files in `seed/` (`setup_dotfiles.sh`).
# - `codex` is a global `bun` package (`setup_bun.sh`), `opencode` comes with the packages.
# - Sign-ins happen in `setup_signin.sh`.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# ==========================================================
# Claude Code: native installer, updates itself afterwards.
# https://code.claude.com/docs/en/setup
# ==========================================================
if ! command -v claude >/dev/null; then
  curl -fsSL https://claude.ai/install.sh | bash
fi

# User-scope plugins: every plugin enabled in `~/.claude/settings.json`.
# Enabling a plugin in the settings does not download it, `claude plugin install` does.
# https://code.claude.com/docs/en/discover-plugins
installed_plugins=$(claude plugin list --json | jq -r '.[] | select(.scope == "user") | .id')
while IFS= read -r plugin; do
  [ -n "$plugin" ] || continue
  if ! grep -qxF "$plugin" <<<"$installed_plugins"; then
    marketplaces=$(claude plugin marketplace list)
    if ! grep -qF "${plugin#*@}" <<<"$marketplaces"; then
      claude plugin marketplace add "anthropics/${plugin#*@}"
    fi
    claude plugin install "$plugin" --scope user
  fi
done < <(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$HOME/.claude/settings.json")

# ==========================================================
# `nano-pdf`: Used by agents to produce PDFs.
# ==========================================================
uv tool install --upgrade nano-pdf
