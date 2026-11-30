#!/usr/bin/env bash

# ==========================================================
# Ubuntu: Tools apt does not have, or only has too old, installed from their official source.
# Arch: All of these come from `pacman` or AUR.
# - Every tool resolves its latest release at run time.
# - Single binaries are installed into `/usr/local/bin`.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$DISTRO" = "ubuntu" ] || exit 0

# Architecture names, as used by the different release pages.
case "$(uname -m)" in
x86_64)
  ARCH_GNU="x86_64"
  ARCH_GO="amd64"
  ;;
aarch64 | arm64)
  ARCH_GNU="aarch64"
  ARCH_GO="arm64"
  ;;
*) die "Unsupported architecture: $(uname -m)." ;;
esac

DOWNLOADS=$(mktemp -d)
trap 'rm -rf "$DOWNLOADS"' EXIT

# Install executable `$1` as `/usr/local/bin/$2` (default: its own name).
function install_bin() {
  sudo install -m 0755 "$1" "/usr/local/bin/${2:-$(basename "$1")}"
}

# Each tool is installed on its own: one failed download does not stop the others.
# Failures are listed at the end and fail this (optional) step, a re-run retries them.
FAILED_TOOLS=()
function attempt() {
  set +e
  (
    set -e
    "install_$1"
  )
  local status=$?
  set -e
  if [ "$status" -ne 0 ]; then
    warn "Installing $1 failed."
    FAILED_TOOLS+=("$1")
  fi
}

# None of the vendor installers below may edit shell profiles, `PATH` is set in `stow/shell/.path`.

# `tectonic`.
function install_tectonic() {
  version=$(github_latest_tag tectonic-typesetting/tectonic)
  version="${version#tectonic@}"
  tectonic_libc=$([ "$ARCH_GNU" = "aarch64" ] && echo "musl" || echo "gnu")
  curl -fsSL "https://github.com/tectonic-typesetting/tectonic/releases/download/tectonic@${version}/tectonic-${version}-${ARCH_GNU}-unknown-linux-${tectonic_libc}.tar.gz" | tar xz -C "$DOWNLOADS"
  install_bin "$DOWNLOADS/tectonic"
}

# `grpcurl`.
function install_grpcurl() {
  version=$(github_latest_tag fullstorydev/grpcurl)
  grpcurl_arch=$([ "$ARCH_GO" = "amd64" ] && echo "x86_64" || echo "arm64")
  curl -fsSL "https://github.com/fullstorydev/grpcurl/releases/download/${version}/grpcurl_${version#v}_linux_${grpcurl_arch}.tar.gz" | tar xz -C "$DOWNLOADS" grpcurl
  install_bin "$DOWNLOADS/grpcurl"
}

# `kubectl`: Checksum published next to the binary.
function install_kubectl() {
  version=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
  curl -fsSL -o "$DOWNLOADS/kubectl" "https://dl.k8s.io/release/${version}/bin/linux/${ARCH_GO}/kubectl"
  echo "$(curl -fsSL "https://dl.k8s.io/release/${version}/bin/linux/${ARCH_GO}/kubectl.sha256")  $DOWNLOADS/kubectl" | sha256sum --check --status
  install_bin "$DOWNLOADS/kubectl"
}

# `helm`.
function install_helm() {
  version=$(github_latest_tag helm/helm)
  curl -fsSL "https://get.helm.sh/helm-${version}-linux-${ARCH_GO}.tar.gz" | tar xz -C "$DOWNLOADS"
  install_bin "$DOWNLOADS/linux-${ARCH_GO}/helm"
}

# `argocd`.
function install_argocd() {
  curl -fsSL -o "$DOWNLOADS/argocd" "https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-${ARCH_GO}"
  install_bin "$DOWNLOADS/argocd"
}

# `stripe`: Checksums published with the release.
function install_stripe() {
  version=$(github_latest_tag stripe/stripe-cli)
  stripe_arch=$([ "$ARCH_GO" = "amd64" ] && echo "x86_64" || echo "arm64")
  stripe_archive="stripe_${version#v}_linux_${stripe_arch}.tar.gz"
  curl -fsSL -o "$DOWNLOADS/$stripe_archive" "https://github.com/stripe/stripe-cli/releases/download/${version}/${stripe_archive}"
  curl -fsSL -o "$DOWNLOADS/stripe-checksums.txt" "https://github.com/stripe/stripe-cli/releases/download/${version}/stripe-linux-checksums.txt"
  (cd "$DOWNLOADS" && grep " ${stripe_archive}\$" stripe-checksums.txt | sha256sum --check --status)
  tar xzf "$DOWNLOADS/$stripe_archive" -C "$DOWNLOADS" stripe
  install_bin "$DOWNLOADS/stripe"
}

# `crictl`: Checksum published next to the archive.
function install_crictl() {
  version=$(github_latest_tag kubernetes-sigs/cri-tools)
  crictl_archive="crictl-${version}-linux-${ARCH_GO}.tar.gz"
  curl -fsSL -o "$DOWNLOADS/$crictl_archive" "https://github.com/kubernetes-sigs/cri-tools/releases/download/${version}/${crictl_archive}"
  echo "$(curl -fsSL "https://github.com/kubernetes-sigs/cri-tools/releases/download/${version}/${crictl_archive}.sha256" | awk '{ print $1 }')  $DOWNLOADS/$crictl_archive" | sha256sum --check --status
  tar xzf "$DOWNLOADS/$crictl_archive" -C "$DOWNLOADS" crictl
  install_bin "$DOWNLOADS/crictl"
}

# `tflint`: Terraform linter.
function install_tflint() {
  curl -fsSL -o "$DOWNLOADS/tflint.zip" "https://github.com/terraform-linters/tflint/releases/latest/download/tflint_linux_${ARCH_GO}.zip"
  unzip -q "$DOWNLOADS/tflint.zip" -d "$DOWNLOADS"
  install_bin "$DOWNLOADS/tflint"
}

# `infracost`: Cloud cost estimates for Terraform.
function install_infracost() {
  curl -fsSL "https://github.com/infracost/infracost/releases/latest/download/infracost-linux-${ARCH_GO}.tar.gz" | tar xz -C "$DOWNLOADS"
  install_bin "$DOWNLOADS/infracost-linux-${ARCH_GO}" infracost
}

# `aws`: AWS CLI v2, signature verified with the AWS CLI team's public key.
# Not Ubuntu's `awscli` package: `aws login` and `aws configure agent-toolkit` need a newer release.
# https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html
function install_aws() {
  cat >"$DOWNLOADS/aws-cli.asc" <<'EOF'
-----BEGIN PGP PUBLIC KEY BLOCK-----

mQINBF2Cr7UBEADJZHcgusOJl7ENSyumXh85z0TRV0xJorM2B/JL0kHOyigQluUG
ZMLhENaG0bYatdrKP+3H91lvK050pXwnO/R7fB/FSTouki4ciIx5OuLlnJZIxSzx
PqGl0mkxImLNbGWoi6Lto0LYxqHN2iQtzlwTVmq9733zd3XfcXrZ3+LblHAgEt5G
TfNxEKJ8soPLyWmwDH6HWCnjZ/aIQRBTIQ05uVeEoYxSh6wOai7ss/KveoSNBbYz
gbdzoqI2Y8cgH2nbfgp3DSasaLZEdCSsIsK1u05CinE7k2qZ7KgKAUIcT/cR/grk
C6VwsnDU0OUCideXcQ8WeHutqvgZH1JgKDbznoIzeQHJD238GEu+eKhRHcz8/jeG
94zkcgJOz3KbZGYMiTh277Fvj9zzvZsbMBCedV1BTg3TqgvdX4bdkhf5cH+7NtWO
lrFj6UwAsGukBTAOxC0l/dnSmZhJ7Z1KmEWilro/gOrjtOxqRQutlIqG22TaqoPG
fYVN+en3Zwbt97kcgZDwqbuykNt64oZWc4XKCa3mprEGC3IbJTBFqglXmZ7l9ywG
EEUJYOlb2XrSuPWml39beWdKM8kzr1OjnlOm6+lpTRCBfo0wa9F8YZRhHPAkwKkX
XDeOGpWRj4ohOx0d2GWkyV5xyN14p2tQOCdOODmz80yUTgRpPVQUtOEhXQARAQAB
tCFBV1MgQ0xJIFRlYW0gPGF3cy1jbGlAYW1hem9uLmNvbT6JAlQEEwEIAD4CGwMF
CwkIBwIGFQoJCAsCBBYCAwECHgECF4AWIQT7Xbd/1cEYuAURraimMQrMRnJHXAUC
akV0ygUJDqP4lQAKCRCmMQrMRnJHXFHjD/9eyZLYcKuQOlLvtqSDtUBiEZf6ZZjM
i3ygYH8rJNtuToUH+HvSpe819urJCquXhDrlK6N+aqW0hCLtNABJG/vsafIgvIYJ
hSGgpgtNnQyMV1jViRWqPjbouw8OkYKBThUfT1i2Y+wn58ifs6ODBCmTexWtXspA
Si+Gt49xDOW0APmbOPnI+a4HJW6tVEo6MWS0WjzpiBayR3d1A4pt4YrPfSdDgpLo
h2SLQqlRqvvVZJaWBjhkErNFpfsBA06sDcPEOb0G8LBUbR4WOcdvhe5LubJbZuxC
AG9kNPCVeQP1ixwjgjXKysaxeQ6rv0VzIQgRp6tLVLWhy6AKDNvLjFSsmXZ1Wl08
Y/RlOHXlzLuQMRE6sR1wOdRxc9TsrNWTGiBK65cvSWOy03JeBkQQ8pesqltiyxI9
U21kkgiXtTSKNGfKK8pO27D81YANhRqPK7iTp6kuFiY2WtOg90KTMNlIT+Ff85Y2
b1rHj6Z0SrCkJujhWk3IBPic/wJgz01LEc/OAdUPlby90RJZcIBhSlWhT7mXnXIO
c0HWlNQrns2s3CTyYwZSiSlYe9ApeLwhjDo8NhbFuCAy61l6O5UsR4AfZxx/rGKv
2wFb1/RN/P4gNe6vmxZAPjR0AQcwD3tc2McimOLr/22kmPz8IH3I0X7WoSFr0Biz
E91G7bb0hOb/cA==
=knv7
-----END PGP PUBLIC KEY BLOCK-----
EOF
  aws_gnupg_home=$(mktemp -d -p "$DOWNLOADS")
  gpg --homedir "$aws_gnupg_home" --batch --quiet --import "$DOWNLOADS/aws-cli.asc"
  curl -fsSL -o "$DOWNLOADS/awscliv2.zip" "https://awscli.amazonaws.com/awscli-exe-linux-${ARCH_GNU}.zip"
  curl -fsSL -o "$DOWNLOADS/awscliv2.zip.sig" "https://awscli.amazonaws.com/awscli-exe-linux-${ARCH_GNU}.zip.sig"
  gpg --homedir "$aws_gnupg_home" --batch --quiet --verify "$DOWNLOADS/awscliv2.zip.sig" "$DOWNLOADS/awscliv2.zip"
  unzip -q "$DOWNLOADS/awscliv2.zip" -d "$DOWNLOADS"
  sudo "$DOWNLOADS/aws/install" --update
}

# `uv`: Python package manager.
function install_uv() {
  curl -fsSL https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
}

# `bun`: JavaScript runtime, installed into `$BUN_INSTALL/bin`. Re-running upgrades it.
# `SHELL=/bin/sh`: The installer only appends to the profile of the shells it knows
# (bash, zsh, fish), and those profiles are links into this repository.
function install_bun() {
  curl -fsSL https://bun.sh/install | SHELL=/bin/sh bash
}

# `rclone`: Cloud storage (apt version is too old for the mount options in use).
# Installer exits with 3 when the latest version is already installed.
function install_rclone() {
  curl -fsSL https://rclone.org/install.sh | sudo bash || [ $? -eq 3 ]
}

# `talosctl`: Talos Linux CLI.
function install_talosctl() {
  curl -fsSL https://talos.dev/install | sh
}

# `opencode`: AI coding agent.
function install_opencode() {
  curl -fsSL https://opencode.ai/install | bash -s -- --no-modify-path
}

# `hcloud-upload-image`: Upload custom images to Hetzner Cloud.
function install_hcloud_upload_image() {
  go install github.com/apricote/hcloud-upload-image@latest
}

# ==========================================================
# zsh completions the Ubuntu packages do not ship (`fpath` set in `.zshrc`).
# ==========================================================
function install_zsh_completions() {
  sudo mkdir -p /usr/local/share/zsh/site-functions
  kind completion zsh | sudo tee /usr/local/share/zsh/site-functions/_kind >/dev/null
  clone_or_update_repo https://github.com/eza-community/eza.git "$HOME/.local/share/eza/eza"
  clone_or_update_repo https://github.com/zsh-users/zsh-completions "$HOME/.local/share/zsh/zsh-completions"
  for cmd in trash-empty trash-list trash-restore trash-put trash; do
    "$cmd" --print-completion zsh | sudo tee /usr/local/share/zsh/site-functions/_"$cmd" >/dev/null
  done
}

for tool in tectonic grpcurl kubectl helm argocd stripe crictl tflint infracost aws uv bun rclone talosctl opencode hcloud_upload_image zsh_completions; do
  attempt "$tool"
done

[ "${#FAILED_TOOLS[@]}" -eq 0 ] || die "Tools that could not be installed: ${FAILED_TOOLS[*]}."
