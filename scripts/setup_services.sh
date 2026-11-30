#!/usr/bin/env bash

# ==========================================================
# System configuration that needs the packages to be installed:
# groups, files in `/etc`, SDDM theme, services, login shell, user units.
# sshd is set up by `setup_sshd.sh`.
# Services are enabled here, not started: they come up at the reboot that ends the
# setup (on Ubuntu, `setup_packages.sh` keeps apt from starting them at install).
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

USER_NAME=$(id -un)

# ==========================================================
# Groups.
# - `docker`: Run `docker` without `sudo`.
# - `wheel` (Arch) / `sudo` (Ubuntu): Administrators, used by polkit.
# ==========================================================
admin_group=$([ "$DISTRO" = "arch" ] && echo "wheel" || echo "sudo")
sudo usermod -aG "docker,$admin_group" "$USER_NAME"

# ==========================================================
# Files in `/etc`, installed as root-owned copies.
# ==========================================================
# Ignore the keyboard's power key.
sudo install -D -m 0644 "$DOTFILES_DIR/etc/systemd/logind.conf.d/no-poweroff-key.conf" /etc/systemd/logind.conf.d/no-poweroff-key.conf
# sshd: enabled, key-based login only unless it was already on with password login.
bash "$SCRIPTS_DIR/setup_sshd.sh"
# Kernel module needed by Talos and kind, loaded at boot.
sudo install -D -m 0644 "$DOTFILES_DIR/etc/modules-load.d/br_netfilter.conf" /etc/modules-load.d/br_netfilter.conf

# ==========================================================
# SDDM: `hyprlock` theme, mirrors the hyprlock lock screen.
# - Theme source: `usr/share/sddm/themes/hyprlock`.
# - `Backgrounds/current_wallpaper.png` is kept in sync by `hypr/scripts/wallpaper.sh`.
# - Face icons live in `/usr/share/sddm/faces`, home directories are not readable by `sddm`.
# ==========================================================
theme_src="$DOTFILES_DIR/usr/share/sddm/themes/hyprlock"
theme_dir="/usr/share/sddm/themes/hyprlock"
headshots="$DOTFILES_DIR/stow/my/.config/my/headshots"
sudo install -d "$theme_dir/Backgrounds" "$theme_dir/Assets" /usr/share/sddm/faces
sudo install -m 0644 "$theme_src/Main.qml" "$theme_src/metadata.desktop" "$theme_src/theme.conf" "$theme_dir/"
sudo install -m 0644 "$headshots/generic.jpg" "$theme_dir/Assets/avatar.jpg"
sudo install -m 0644 "$headshots/default.jpg" "/usr/share/sddm/faces/$USER_NAME.face.icon"
# Login wallpaper until the first wallpaper change syncs the current one.
if [ ! -f "$theme_dir/Backgrounds/current_wallpaper.png" ]; then
  sudo install -m 0644 "$DOTFILES_DIR/stow/my/.config/my/wallpapers/default.png" "$theme_dir/Backgrounds/current_wallpaper.png"
fi
sudo install -D -m 0644 "$DOTFILES_DIR/etc/sddm.conf.d/theme.conf" /etc/sddm.conf.d/theme.conf
# First login: preselect Hyprland and the user. `gnome-control-center` brings a
# GNOME session along, which SDDM would otherwise list first. SDDM keeps this
# file up to date itself afterwards, so it is only written when missing.
if ! sudo test -f /var/lib/sddm/state.conf; then
  printf '[Last]\nSession=/usr/share/wayland-sessions/hyprland.desktop\nUser=%s\n' "$USER_NAME" |
    sudo install -D -m 0644 /dev/stdin /var/lib/sddm/state.conf
fi

# ==========================================================
# System services.
# ==========================================================
# A static address set up through systemd-networkd would be lost in a hand-over
# to NetworkManager, so that network is left exactly as installed.
network_is_static=false
if systemctl is-enabled --quiet systemd-networkd.service 2>/dev/null &&
  sudo grep -rqsE '^\s*Address\s*=' /etc/systemd/network; then
  network_is_static=true
  warn "Static address configured through systemd-networkd: the network is left as installed, NetworkManager (and the network applet) does not manage it."
else
  sudo systemctl enable NetworkManager.service
fi
sudo systemctl enable \
  bluetooth.service \
  cups.socket \
  tuned.service \
  docker.service \
  systemd-timesyncd.service
# Display manager: `--force` replaces the `display-manager.service` link of any other one.
sudo systemctl enable --force sddm.service
# Ubuntu: display managers also check this file, and refuse to start when it names another one.
if [ "$DISTRO" = "ubuntu" ]; then
  echo "/usr/bin/sddm" | sudo tee /etc/X11/default-display-manager >/dev/null
fi
# Network: the desktop uses NetworkManager (applet, `nmtui`, bar module), as on
# every machine so far. Where the OS installer set it up, nothing below applies
# and nothing is changed. Where it set up another network manager, that one is
# handed over, so two managers never fight over the same device. Each check
# looks at the state of the machine, so a re-run finishes what a failed run left.
# - Arch, standalone iwd: NetworkManager uses iwd as its Wi-Fi backend and starts
#   it on demand, so the network the installation used keeps connecting by itself
#   (what the Arch installer's "Network Manager (iwd backend)" option sets up).
if [ "$network_is_static" != true ]; then
  if systemctl is-enabled --quiet iwd.service 2>/dev/null; then
    sudo install -D -m 0644 "$DOTFILES_DIR/etc/NetworkManager/conf.d/wifi_backend.conf" /etc/NetworkManager/conf.d/wifi_backend.conf
    sudo systemctl disable iwd.service
  fi
  # - Ubuntu, netplan giving the devices to systemd-networkd (Ubuntu Server): netplan
  #   gives them to NetworkManager instead, as Ubuntu Desktop does.
  if [ "$DISTRO" = "ubuntu" ] && ! sudo grep -rqs 'renderer: *NetworkManager' /etc/netplan /usr/lib/netplan /lib/netplan; then
    sudo install -D -m 0600 "$DOTFILES_DIR/etc/netplan/01-network-manager-all.yaml" /etc/netplan/01-network-manager-all.yaml
  fi
  # - systemd-networkd: turned off, NetworkManager connects the devices by itself.
  for unit in systemd-networkd.service systemd-networkd.socket systemd-networkd-wait-online.service; do
    if systemctl is-enabled --quiet "$unit" 2>/dev/null; then
      sudo systemctl disable "$unit"
    fi
  done
fi

# ==========================================================
# Login shell: zsh.
# ==========================================================
if [ "$(getent passwd "$USER_NAME" | cut -d: -f7)" != "/usr/bin/zsh" ]; then
  sudo chsh -s /usr/bin/zsh "$USER_NAME"
fi

# ==========================================================
# User units (linked by `stow` in `setup_dotfiles.sh`).
# - `gcr-ssh-agent.socket`: SSH keys served by gnome-keyring, unlocked at login.
# - `rclone-mount@<remote>.service`: Google Drive mounts.
# - `nfront-codex-chrome.service` is not enabled: it needs the display, so the
#   Hyprland session starts it (`hypr/hyprland.lua`).
# - `trash-empty.timer`: Daily removal of trashed files older than 30 days.
# ==========================================================
systemctl --user enable \
  gcr-ssh-agent.socket \
  rclone-mount@personal.service \
  rclone-mount@nfront-shared.service \
  trash-empty.timer
