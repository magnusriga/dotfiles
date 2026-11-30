#!/usr/bin/env bash

# ==========================================================
# Ubuntu: `node` and `npm` through `nvm`, plus `pnpm`.
# Arch: `nodejs`, `npm` and `pnpm` come from `pacman`.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$DISTRO" = "ubuntu" ] || exit 0

# Latest nvm release, installed or updated in place.
# `PROFILE=/dev/null`: skip profile edits, `.shrc` already loads nvm.
nvm_version=$(github_latest_tag nvm-sh/nvm)
curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_version}/install.sh" | PROFILE=/dev/null bash

# `nvm` is a shell function that does not support `errexit` or `nounset`.
set +eu
. "$NVM_DIR/nvm.sh"
nvm install node && nvm alias default node && nvm use default && nvm install-latest-npm
nvm_status=$?
set -eu
[ "$nvm_status" -eq 0 ] || die "nvm could not install node."

npm install -g pnpm@latest
