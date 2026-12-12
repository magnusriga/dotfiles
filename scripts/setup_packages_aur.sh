#!/usr/bin/env bash

# ==========================================================
# Arch User Repository (AUR), for software the official repositories do not have.
# - `yay` is built once with `makepkg`, then installs everything else.
# - One package per `yay` call, so one broken AUR package cannot take the
#   others down. Failures are listed at the end and fail the step.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$DISTRO" = "arch" ] || exit 0

# `makepkg` configuration (`~/.config/pacman/makepkg.conf`), before the full `stow` in `setup_dotfiles.sh`.
stow --no-folding -d "$DOTFILES_DIR/stow" -t "$HOME" pacman
mkdir -p "$BUILD_HOME"/{repositories,packages,sources,srcpackages,makepkglogs}

# ==========================================================
# `yay`.
# ==========================================================
if ! command -v yay >/dev/null; then
  clone_or_update_repo https://aur.archlinux.org/yay.git "$BUILD_HOME/repositories/yay"
  (cd "$BUILD_HOME/repositories/yay" && makepkg -si --noconfirm --needed)
fi

# Never ask to clean or show diffs, remove build files afterwards.
# `-Y` only saves the settings: without an operation yay runs a full upgrade.
yay -Y --save --answerclean None --answerdiff None --cleanafter

# ==========================================================
# AUR packages.
# ==========================================================
AUR_PACKAGES=(
  # Desktop.
  google-chrome
  catppuccin-gtk-theme-mocha
  hyprshade
  wlogout
  waypaper
  python-screeninfo
  xdg-desktop-portal-termfilechooser-hunkyburrito-git
  zoom
  teams-for-linux
  # Development.
  doppler-cli-bin
  infisical-bin
  hcp-bin
  infracost-bin
  stripe-cli-bin
  grpcurl-bin
  hcloud-upload-image-bin
  ripdrag
  vtracer
)

failed=()
for package in "${AUR_PACKAGES[@]}"; do
  yay -S --noconfirm --needed "$package" || failed+=("$package")
done

[ "${#failed[@]}" -eq 0 ] || die "AUR packages that failed to build or install: ${failed[*]}."
