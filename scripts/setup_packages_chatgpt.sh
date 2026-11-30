#!/usr/bin/env bash

# ==========================================================
# Arch: ChatGPT desktop app (Codex), from OpenAI's own pacman repository.
# Optional step: when OpenAI's host is unreachable the rest of the setup goes on.
# Once the repository is in `pacman.conf`, every later `pacman -Sy` also needs that host.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$DISTRO" = "arch" ] || exit 0

# Repository `[openai-chatgpt]`.
# - Signing key is verified against the fingerprint OpenAI's own Arch install
#   script checks. App documentation:
#   https://learn.chatgpt.com/docs/linux/linux-app
# - Repository is added to `pacman.conf` only once its key is trusted, as an
#   untrusted repository would make every `pacman` sync fail.
if ! grep -q '^\[openai-chatgpt\]' /etc/pacman.conf; then
  key_fingerprint="3BFA0E4AE8B8CC16A2D9BA684A3B4A566C4660E4"
  key_file=$(mktemp)
  gnupg_home=$(mktemp -d)
  curl --proto '=https' --tlsv1.2 -fsSL -o "$key_file" "https://persistent.oaistatic.com/codex-app-prod/linux/repository-signing-key.gpg"
  fingerprint=$(gpg --homedir "$gnupg_home" --batch --show-keys --with-colons "$key_file" | awk -F: '$1 == "fpr" { print $10; exit }')
  [ "$fingerprint" = "$key_fingerprint" ] || die "OpenAI repository signing key has an unexpected fingerprint: $fingerprint."
  sudo pacman-key --add "$key_file"
  sudo pacman-key --lsign-key "$key_fingerprint"
  rm -rf "$key_file" "$gnupg_home"
  # shellcheck disable=SC2016 # `$arch` is expanded by pacman.
  printf '\n[openai-chatgpt]\nSigLevel = Required DatabaseRequired TrustedOnly\nServer = https://persistent.oaistatic.com/codex-app-prod/linux/arch/$arch\n' |
    sudo tee -a /etc/pacman.conf >/dev/null
fi

sudo pacman -Syu --noconfirm --needed chatgpt-bin
