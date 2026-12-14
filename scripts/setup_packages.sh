#!/usr/bin/env bash

# ==========================================================
# Packages from the distribution's repositories, plus the few vendor
# repositories needed for tools the distribution does not package.
# - Hardware-specific packages (CPU microcode, GPU drivers, kernel headers)
#   are selected by detection, never by vendor name.
# - Ubuntu: Tools apt does not have are installed by `setup_packages_cargo.sh`
#   and `setup_packages_manual.sh`.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# ==========================================================
# Hardware detection.
# ==========================================================
# CPU vendor: `AuthenticAMD` | `GenuineIntel`.
CPU_VENDOR=$(awk -F': ' '/^vendor_id/ { print $2; exit }' /proc/cpuinfo)

# PCI vendor IDs of all display controllers (PCI class 0x03): `0x1002` AMD, `0x8086` Intel.
GPU_VENDORS=""
for device in /sys/bus/pci/devices/*; do
  [ -r "$device/class" ] || continue
  case "$(<"$device/class")" in
  0x03*) GPU_VENDORS+=" $(<"$device/vendor")" ;;
  esac
done
echo "CPU vendor: ${CPU_VENDOR:-unknown}. GPU vendors:${GPU_VENDORS:- none}."
# NVIDIA (`0x10de`) is not supported: without an AMD or Intel GPU next to it,
# the desktop falls back to software rendering.
case "$GPU_VENDORS" in *0x10de*) warn "NVIDIA GPU found: its driver is NOT installed by this setup. Install it by hand (Arch: nvidia-open, Ubuntu: ubuntu-drivers)." ;; esac

# ==========================================================
# Packages with identical names on Arch and Ubuntu.
# ==========================================================
COMMON_PACKAGES=(
  # Base tools.
  autoconf bash bison ca-certificates cmake coreutils curl file gawk git gnupg make man-db pkgconf sudo texinfo
  rsync stow tree unzip wget zip 7zip cabextract trash-cli xclip btrfs-progs
  # Shells and terminal tools.
  zsh zsh-autosuggestions zsh-syntax-highlighting fish tmux vim
  bat fastfetch fzf glow jq lazygit lynx ripgrep zoxide starship eza neovim
  btop htop lsof net-tools nmap socat strace sysstat
  # Battery and power diagnostics: power draw, Wi-Fi power save, NVMe power states.
  powertop iw nvme-cli
  shellcheck inotify-tools
  # Media, documents, graphics.
  ffmpeg imagemagick chafa potrace inkscape gimp evince gnuplot
  # Cloud and infrastructure.
  terraform vault fuse3 tailscale
  # Desktop base: audio, network, bluetooth, power profiles, printing.
  pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber
  bluez blueman
  tuned tuned-ppd
  # Firmware updates from LVFS (`fwupdmgr get-updates`).
  fwupd
  cups
  linux-firmware
  # Desktop: Hyprland session and its helpers.
  sddm hyprland hyprpaper hypridle hyprlock hyprpicker xdg-desktop-portal-hyprland hyprpolkitagent
  waybar wofi kitty ghostty nautilus
  brightnessctl playerctl pavucontrol pasystray
  grim slurp wl-clipboard cliphist
  nwg-look nwg-displays
  # Remote desktop (`usr/local/bin/vnc`): `wayvnc` serves this desktop, the viewer
  # `gvncviewer` is in the lists below (Arch: part of `gtk-vnc`).
  wayvnc
  gnome-control-center gnome-calculator gnome-calendar loupe
  qalculate-gtk file-roller tumbler
  papirus-icon-theme breeze qt6ct
  xdg-user-dirs flatpak
  # Desktop: media applications.
  mpv celluloid vlc kdenlive obs-studio v4l2loopback-dkms
  # Development libraries used by source builds and editors.
  blueprint-compiler gettext tk luarocks
)

if [ "$DISTRO" = "arch" ]; then
  # ==========================================================
  # Arch Linux.
  # ==========================================================

  HARDWARE_PACKAGES=()

  # CPU microcode.
  case "$CPU_VENDOR" in
  AuthenticAMD) HARDWARE_PACKAGES+=(amd-ucode) ;;
  GenuineIntel) HARDWARE_PACKAGES+=(intel-ucode) ;;
  esac

  # GPU: Vulkan, VA-API and OpenCL drivers. OpenGL and AMD VA-API are part of `mesa`.
  case "$GPU_VENDORS" in *0x1002*) HARDWARE_PACKAGES+=(vulkan-radeon opencl-mesa) ;; esac
  # Intel VA-API: `intel-media-driver` for Broadwell and newer, `libva-intel-driver` for older GPUs.
  case "$GPU_VENDORS" in *0x8086*) HARDWARE_PACKAGES+=(vulkan-intel intel-media-driver libva-intel-driver intel-compute-runtime) ;; esac
  # No AMD or Intel GPU (virtual machine, other vendor): software Vulkan.
  case "$GPU_VENDORS" in *0x1002* | *0x8086*) ;; *) HARDWARE_PACKAGES+=(vulkan-swrast) ;; esac

  # Kernel headers for every installed kernel, needed by DKMS modules (`v4l2loopback-dkms`).
  # Every kernel package owns one `/usr/lib/modules/<version>/vmlinuz`.
  for vmlinuz in /usr/lib/modules/*/vmlinuz; do
    [ -f "$vmlinuz" ] || continue
    HARDWARE_PACKAGES+=("$(pacman -Qqo "$vmlinuz")-headers")
  done

  # Packages an OS installer profile or an earlier setup may have put in that
  # conflict with or are superseded by the ones below. `pacman --noconfirm`
  # answers "no" to replacing them, so they go first: `<installed>=<replaced by>`.
  # - `woff2-font-awesome`: GTK (Pango, HarfBuzz) cannot read WOFF2 fonts, so
  #   waybar drew Font Awesome 5+ icons as missing glyphs.
  # - `gnome-keyring`: Its daemon aborts when many clients open sessions at once
  #   (parallel Codex runs), and comes back locked, which shows as an unlock
  #   prompt. `seahorse` depends on it, `oo7-cli` lists and edits items instead.
  for conflict in power-profiles-daemon=tuned-ppd jack2=pipewire-jack pulseaudio=pipewire-pulse \
    pulseaudio-bluetooth=pipewire-pulse rust=rustup gnu-netcat=openbsd-netcat jre-openjdk=jdk-openjdk \
    woff2-font-awesome=otf-font-awesome seahorse=oo7 gnome-keyring=oo7; do
    # `pacman -Q` also answers for a package that only provides the name.
    if [ "$(pacman -Qq "${conflict%%=*}" 2>/dev/null)" = "${conflict%%=*}" ]; then
      echo "Removing ${conflict%%=*}, replaced by ${conflict#*=}."
      sudo pacman -Rdd --noconfirm "${conflict%%=*}"
    fi
  done

  # `gcr-4` provides the SSH agent, `gcr` the prompt in which it saves a key
  # passphrase in the keyring (`gnome-keyring` used to pull it in).
  sudo pacman -Syu --noconfirm --needed \
    "${COMMON_PACKAGES[@]}" \
    "${HARDWARE_PACKAGES[@]}" \
    base-devel postgresql-libs \
    jsoncpp jsoncpp-doc \
    ninja qt6-base qt6-5compat alsa-lib \
    jless git-delta \
    nodejs npm pnpm bun \
    typescript typescript-language-server lua-language-server \
    go rustup \
    uv \
    resvg viu ast-grep tree-sitter-cli \
    yazi \
    zig \
    tectonic \
    aws-cli-v2 \
    kubectl helm argocd kind crictl talosctl \
    hcloud \
    tflint \
    rclone \
    curl-impersonate \
    zsh-completions zsh-doc \
    libxkbcommon-x11 wayland waypipe \
    gtk-vnc \
    libreoffice-fresh \
    ctags \
    openssh \
    inetutils iproute2 iputils bind doggo openbsd-netcat \
    otf-font-awesome \
    ttf-jetbrains-mono-nerd ttf-cascadia-code-nerd ttf-nerd-fonts-symbols \
    ttf-fira-sans ttf-fira-code ttf-firacode-nerd ttf-dejavu \
    noto-fonts noto-fonts-emoji noto-fonts-cjk noto-fonts-extra \
    inter-font ttf-lato \
    networkmanager network-manager-applet nm-connection-editor \
    bluez-utils \
    cups-filters \
    sof-firmware alsa-utils \
    hyprpm hyprsunset \
    nwg-dock-hyprland \
    swaync \
    matugen \
    firefox chromium \
    qt6-svg qt6-declarative \
    qt5-wayland qt6-wayland \
    qt6-virtualkeyboard qt6-multimedia-ffmpeg \
    layer-shell-qt nlohmann-json cpio vulkan-headers \
    gpu-screen-recorder \
    python-openai-whisper \
    oo7 gcr-4 gcr \
    gvfs \
    figlet gum \
    xdg-desktop-portal-gtk \
    vlc-plugin-ffmpeg \
    bigsh0t kimageformats qt6-imageformats \
    noise-suppression-for-voice python-srt_equalizer python-vosk \
    obs-studio-plugin-browser \
    spotify-launcher \
    docker docker-buildx docker-compose \
    github-cli \
    fd \
    poppler poppler-data \
    ueberzugpp \
    graphite graphite-docs \
    harfbuzz harfbuzz-utils \
    dav1d dav1d-doc \
    rrdtool \
    valkey \
    freeglut \
    libnotify \
    opengl-man-pages \
    gdk-pixbuf2 jdk-openjdk \
    libwmf libopenraw libavif libheif libjxl librsvg webp-pixbuf-loader \
    python-setuptools python-keyring python-pyxdg python python-pip python-pipx \
    python-fonttools \
    python-gobject \
    lua \
    gtk4 gtk4-layer-shell libadwaita \
    libjpeg-turbo libpng zlib \
    libvdpau-va-gl \
    fftw-openmpi libusb libdecor \
    mesa libnss_nis libxss libxtst \
    xorg-xauth xorg-server-xvfb \
    libxcb \
    libevent ncurses \
    zram-generator

  # Rust toolchain, managed by `rustup` (also used by AUR builds).
  rustup default stable
else
  # ==========================================================
  # Ubuntu.
  # ==========================================================
  # Services are not started while packages are installed (Debian's standard
  # `policy-rc.d` switch): they come up at the reboot that ends the setup, as on
  # Arch. A NetworkManager started in the middle of the run could take the Wi-Fi
  # from the network client the installer set up, and sshd would listen at once.
  # The file carries a marker: one left behind by a run that was killed is
  # recognised as ours and removed again, a file of someone else is left alone.
  if [ ! -e /usr/sbin/policy-rc.d ] || grep -qs '^# dotfiles bootstrap$' /usr/sbin/policy-rc.d; then
    printf '#!/bin/sh\n# dotfiles bootstrap\nexit 101\n' | sudo install -m 0755 /dev/stdin /usr/sbin/policy-rc.d
    trap 'sudo rm -f /usr/sbin/policy-rc.d' EXIT
  fi

  # Never open configuration dialogs (`sudo` does not pass the caller's environment on).
  function apt_get() {
    sudo DEBIAN_FRONTEND=noninteractive apt-get "$@"
  }

  apt_get update
  apt_get upgrade -y
  apt_get install -y gnupg wget curl ca-certificates

  # Vendor repositories, for tools Ubuntu does not package.
  sudo install -m 0755 -d /etc/apt/keyrings
  arch=$(dpkg --print-architecture)
  codename=$(. /etc/os-release && echo "$VERSION_CODENAME")

  # HashiCorp: `terraform`, `vault`, `hcp`.
  curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /etc/apt/keyrings/hashicorp.gpg
  echo "deb [arch=$arch signed-by=/etc/apt/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $codename main" |
    sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null

  # Docker Engine: https://docs.docker.com/engine/install/ubuntu/
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  echo "deb [arch=$arch signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $codename stable" |
    sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

  # Tailscale stable repository for the installed Ubuntu release.
  curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$codename.noarmor.gpg" |
    sudo install -m 0644 /dev/stdin /usr/share/keyrings/tailscale-archive-keyring.gpg
  curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$codename.tailscale-keyring.list" |
    sudo install -m 0644 /dev/stdin /etc/apt/sources.list.d/tailscale.list

  # Doppler CLI.
  curl -fsSL 'https://packages.doppler.com/public/cli/gpg.DE2A7741A397C129.key' | sudo gpg --dearmor --yes -o /etc/apt/keyrings/doppler.gpg
  echo "deb [signed-by=/etc/apt/keyrings/doppler.gpg] https://packages.doppler.com/public/cli/deb/debian any-version main" |
    sudo tee /etc/apt/sources.list.d/doppler-cli.list >/dev/null

  # Infisical CLI.
  curl -1sLf 'https://artifacts-cli.infisical.com/setup.deb.sh' | sudo bash

  # Google Chrome.
  curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | sudo gpg --dearmor --yes -o /etc/apt/keyrings/google-chrome.gpg
  echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main" |
    sudo tee /etc/apt/sources.list.d/google-chrome.list >/dev/null

  apt_get update

  # `openssh-server` is configured for password login when it is installed and
  # listens from the next boot. Where it is not installed yet nobody can be
  # connected through it, so the key-only configuration goes in first (see `setup_sshd.sh`).
  if [ "$(dpkg-query -W -f='${db:Status-Status}' openssh-server 2>/dev/null)" != "installed" ]; then
    sudo install -D -m 0644 "$DOTFILES_DIR/etc/ssh/sshd_config.d/00-dotfiles.conf" /etc/ssh/sshd_config.d/00-dotfiles.conf
  fi

  HARDWARE_PACKAGES=()

  # CPU microcode.
  case "$CPU_VENDOR" in
  AuthenticAMD) HARDWARE_PACKAGES+=(amd64-microcode) ;;
  GenuineIntel) HARDWARE_PACKAGES+=(intel-microcode) ;;
  esac

  # GPU: `mesa-vulkan-drivers` holds the Vulkan drivers of every vendor.
  HARDWARE_PACKAGES+=(mesa-vulkan-drivers)
  case "$GPU_VENDORS" in *0x1002*) HARDWARE_PACKAGES+=(mesa-opencl-icd) ;; esac
  case "$GPU_VENDORS" in *0x8086*) HARDWARE_PACKAGES+=(intel-media-va-driver i965-va-driver intel-opencl-icd) ;; esac

  # Kernel headers for every installed kernel (any flavour, HWE included),
  # needed by DKMS modules (`v4l2loopback-dkms`).
  for modules in /lib/modules/*/; do
    # No kernel installed (container): the pattern stays unexpanded.
    [ -d "$modules" ] || continue
    headers="linux-headers-$(basename "$modules")"
    if apt-cache show "$headers" &>/dev/null; then
      HARDWARE_PACKAGES+=("$headers")
    fi
  done

  # Google Chrome is only published for amd64.
  [ "$arch" != "amd64" ] || HARDWARE_PACKAGES+=(google-chrome-stable)

  apt_get install -y \
    "${COMMON_PACKAGES[@]}" \
    "${HARDWARE_PACKAGES[@]}" \
    build-essential libpq-dev \
    infisical hcp doppler \
    golang-go rustup \
    libjsoncpp-dev \
    ninja-build qt6-base-dev libasound2-dev \
    git-delta \
    gnome-keyring seahorse \
    gh \
    hcloud-cli kind resvg \
    tree-sitter-cli \
    libxkbcommon-x11-0 libwayland-client0 waypipe \
    gvncviewer \
    libreoffice \
    universal-ctags \
    openssh-client openssh-server systemd-timesyncd \
    hostname iproute2 iputils-ping bind9-dnsutils netcat-openbsd \
    fonts-jetbrains-mono fonts-noto-color-emoji fonts-font-awesome fonts-inter fonts-lato \
    network-manager network-manager-applet \
    sway-notification-center \
    wlogout \
    python3-screeninfo \
    docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
    fd-find \
    poppler-utils poppler-data \
    libharfbuzz-bin \
    redis-tools \
    libnotify-bin \
    default-jre \
    python3 python3-pip pipx python3-setuptools python3-keyring python3-xdg python3-fonttools \
    lua5.4 \
    libgtk-4-dev libgtk4-layer-shell-dev libadwaita-1-dev libxml2-utils \
    libxcb1-dev libxcb-render0-dev libxcb-shape0-dev libxcb-xfixes0-dev \
    xauth xvfb \
    systemd-zram-generator

  apt_get autoremove -y

  # Rust toolchain, managed by `rustup` (used by `setup_packages_cargo.sh`).
  rustup default stable
fi
