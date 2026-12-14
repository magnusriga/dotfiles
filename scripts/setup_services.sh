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
# Laptop power, applied right away where udev runs, otherwise at the next boot.
# - Battery charge limit: on every machine, it only acts where the battery supports one.
# - Runtime power management for idle network controllers: only on machines with a
#   laptop battery. Some network chips stop noticing a plugged-in cable while powered
#   down, a risk that buys a desktop nothing.
sudo install -D -m 0644 "$DOTFILES_DIR/etc/udev/rules.d/90-dotfiles-battery-charge-limit.rules" /etc/udev/rules.d/90-dotfiles-battery-charge-limit.rules
has_system_battery=false
for supply in /sys/class/power_supply/*; do
  # Peripheral batteries (mouse, headset) report the scope "Device".
  if [ "$(cat "$supply/type" 2>/dev/null)" = "Battery" ] && [ "$(cat "$supply/scope" 2>/dev/null)" != "Device" ]; then
    has_system_battery=true
    break
  fi
done
if [ "$has_system_battery" = true ]; then
  sudo install -D -m 0644 "$DOTFILES_DIR/etc/udev/rules.d/90-dotfiles-pci-runtime-pm.rules" /etc/udev/rules.d/90-dotfiles-pci-runtime-pm.rules
else
  sudo rm -f /etc/udev/rules.d/90-dotfiles-pci-runtime-pm.rules
fi
# udev does not run in containers (read-only `/sys`), even where systemd does.
if systemd_running && systemctl is-active --quiet systemd-udevd.service; then
  sudo udevadm control --reload
  sudo udevadm trigger --action=change --subsystem-match=power_supply
  sudo udevadm trigger --action=change --subsystem-match=pci --attr-match=class='0x02*'
fi

# Swap on zram, the first swap tier on every machine, with the Arch Wiki's
# setup: zram-generator with its defaults (half the RAM, at most 4 GiB,
# priority 100) and zswap off, as zswap in front of zram keeps zram from being
# used. Both take effect at the next boot. https://wiki.archlinux.org/title/Zram
# A different zram configuration is replaced, and shown in the output first.
zram_config=/etc/systemd/zram-generator.conf
if [ -f "$zram_config" ] && ! cmp -s "$DOTFILES_DIR/etc/systemd/zram-generator.conf" "$zram_config"; then
  echo "Replacing $zram_config with the zram-generator defaults. It was:"
  sed 's/^/  /' "$zram_config"
fi
sudo install -D -m 0644 "$DOTFILES_DIR/etc/systemd/zram-generator.conf" "$zram_config"
# zswap: turned off at every boot through its sysfs setting, and right away
# where it is on (Zswap#Toggling zswap). Containers share the host's kernel.
sudo install -D -m 0644 "$DOTFILES_DIR/etc/tmpfiles.d/zswap.conf" /etc/tmpfiles.d/zswap.conf
if [ "$(cat /sys/module/zswap/parameters/enabled 2>/dev/null)" = "Y" ] &&
  ! { command -v systemd-detect-virt >/dev/null && systemd-detect-virt --quiet --container; }; then
  sudo systemd-tmpfiles --create /etc/tmpfiles.d/zswap.conf
fi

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
  tailscaled.service \
  docker.service \
  fwupd-refresh.timer \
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
# - `gcr-ssh-agent.socket`: SSH keys, their passphrases come from the keyring.
# - `rclone-mount@<remote>.service`: Google Drive mounts.
# - `nfront-codex-chrome.service` is not enabled: it needs the display, so
#   `~/.codex/bin/ensure-nfront-codex-chrome` starts it when agents need it.
# - `wayvnc.socket` (remote desktop) is not enabled: `vnc <host>` on the other
#   machine starts it over SSH when it connects (`usr/local/bin/vnc`).
# - `trash-empty.timer`: Daily removal of trashed files older than 30 days.
# ==========================================================
# Keyring on Arch: `oo7-daemon`, unlocked with the login password by `pam_oo7`.
# - `/etc/pam.d/sddm` as packaged names `pam_gnome_keyring`, which is not
#   installed: without this change nothing unlocks the keyring at login and the
#   first program to use it shows an unlock prompt.
# - `/etc/pam.d/passwd`: `pam_oo7` in its password stack re-encrypts the keyring
#   when `passwd` changes the login password. Without it the keyring keeps the
#   old password and no longer unlocks at login.
# - `oo7` ships no D-Bus activation file, so the service is enabled here.
# - Without `oo7` (Ubuntu) gnome-keyring stays, with the PAM lines as packaged.
if [ -e /usr/lib/security/pam_oo7.so ]; then
  sudo sed -i -E \
    -e 's|^(-?auth\s+optional\s+)pam_gnome_keyring\.so.*$|\1pam_oo7.so|' \
    -e 's|^(-?password\s+optional\s+)pam_gnome_keyring\.so.*$|\1pam_oo7.so|' \
    -e 's|^(-?session\s+optional\s+)pam_gnome_keyring\.so.*$|\1pam_oo7.so auto_start|' \
    /etc/pam.d/sddm
  # After the `password include system-auth` line, which sets the old and new password.
  if ! grep -q 'pam_oo7\.so' /etc/pam.d/passwd; then
    printf -- '-password\toptional\tpam_oo7.so\n' | sudo tee -a /etc/pam.d/passwd >/dev/null
  fi
  systemctl --user enable oo7-daemon.service
fi

systemctl --user enable \
  gcr-ssh-agent.socket \
  rclone-mount@personal.service \
  rclone-mount@nfront-shared.service \
  trash-empty.timer
