#!/usr/bin/env bash

# ==========================================================
# Global `bun` packages and Playwright browsers.
# `bun` itself: Arch `pacman`, Ubuntu official installer (`setup_packages_manual.sh`).
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# `@latest`: Re-runs upgrade every package to its latest version.
bun add -g \
  contentful-cli@latest \
  neonctl@latest \
  @mistweaverco/kulala-ls@latest \
  node-gyp@latest node-gyp-build@latest \
  yarn@latest \
  mcp-hub@latest \
  @mermaid-js/mermaid-cli@latest \
  @openai/codex@latest \
  @playwright/test@latest \
  lighthouse@latest

# TypeScript language server, used by editors and Claude Code's `typescript-lsp` plugin (Arch: `pacman`).
if [ "$DISTRO" = "ubuntu" ]; then
  bun add -g typescript@latest typescript-language-server@latest
fi

# Allow the install scripts of the global packages.
bun pm -g trust --all || true

# Playwright browsers.
# - Arch is not supported by Playwright's dependency installer, and WebKit needs
#   Ubuntu library versions: https://github.com/microsoft/playwright/issues/8100
if [ "$DISTRO" = "arch" ]; then
  bunx playwright install chromium firefox
else
  bunx playwright install --with-deps
fi
