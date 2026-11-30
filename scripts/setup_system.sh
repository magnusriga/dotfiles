#!/usr/bin/env bash

# ==========================================================
# System base, needed before packages are installed:
# locale, timezone, console keymap.
# Passwordless sudo is set up by `bootstrap.sh`.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# ==========================================================
# Locale: en_US.UTF-8.
# ==========================================================
if [ "$DISTRO" = "arch" ]; then
  sudo sed -i 's/^#\s*\(en_US\.UTF-8 UTF-8\)/\1/' /etc/locale.gen
  sudo locale-gen
  echo 'LANG=en_US.UTF-8' | sudo tee /etc/locale.conf >/dev/null
else
  sudo apt-get update
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y locales tzdata
  sudo locale-gen en_US.UTF-8
  sudo update-locale LANG=en_US.UTF-8
fi

# ==========================================================
# Timezone: Europe/Oslo.
# ==========================================================
sudo ln -sf /usr/share/zoneinfo/Europe/Oslo /etc/localtime

# ==========================================================
# Console keymap: us.
# Keyboard layout of the desktop is set in `hypr/conf/keyboard.lua`.
# ==========================================================
if [ "$DISTRO" = "arch" ]; then
  if grep -qs '^KEYMAP=' /etc/vconsole.conf; then
    sudo sed -i 's/^KEYMAP=.*/KEYMAP=us/' /etc/vconsole.conf
  else
    echo 'KEYMAP=us' | sudo tee -a /etc/vconsole.conf >/dev/null
  fi
elif [ -f /etc/default/keyboard ]; then
  sudo sed -i 's/^XKBLAYOUT=.*/XKBLAYOUT="us"/' /etc/default/keyboard
fi
