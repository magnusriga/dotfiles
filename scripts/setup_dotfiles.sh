#!/usr/bin/env bash

# ==========================================================
# Home directory: directories, `stow` packages, seeded config files.
# - `stow/<package>`: Linked into `$HOME`, file by file (`--no-folding`), so
#   applications never write new files into the repository.
# - `seed/`: Copied into `$HOME` once, for config files that applications
#   rewrite themselves (agent settings, OBS, default applications).
#   Existing files are never overwritten. The one exception: web link entries in
#   `~/.config/mimeapps.list` that still name `google-chrome.desktop` move to
#   `chrome-open.desktop` (below).
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

STOW_DIR="$DOTFILES_DIR/stow"
SEED_DIR="$DOTFILES_DIR/seed"

# ==========================================================
# Directories that configs and scripts expect to exist.
# ==========================================================
mkdir -p \
  "$HOME/.local/bin" \
  "$HOME/.vim/sessions" \
  "$HOME/.cache/my/hyprland-dotfiles" \
  "$HOME/.cache/wal" \
  "$HOME/google-drive/personal" \
  "$HOME/google-drive/nfront-shared" \
  "$HOME/Videos/recordings" \
  "$BUILD_HOME"
install -d -m 700 "$HOME/.ssh" "$HOME/.gnupg"

# XDG user directories, as fixed in `stow/xdg/.config/user-dirs.dirs`.
mkdir -p "$HOME"/{Desktop,Downloads,Templates,Public,Music,Pictures,Videos}

# `~/Documents` lives in Google Drive (mounted by `rclone-mount@personal.service`).
# Only an empty directory is replaced, never one with content.
if [ ! -L "$HOME/Documents" ]; then
  if [ -d "$HOME/Documents" ]; then
    rmdir "$HOME/Documents" || die "$HOME/Documents is not empty. Move its content away, then re-run."
  fi
  ln -s "$HOME/google-drive/personal/Documents" "$HOME/Documents"
fi

# Shell history lives outside `$HOME` (`HISTFILE` in `.exports` and `.zshrc`).
sudo install -d -o "$(id -un)" -g "$(id -gn)" /commandhistory
touch /commandhistory/.shell_history /commandhistory/.zsh_history

# ==========================================================
# `stow`.
# ==========================================================
# Files that already exist and are not links into this repository (distribution
# skeleton files such as `~/.bashrc`, files written by installers) would make
# `stow` refuse to run. Move them aside first.
backup_dir="$HOME/.local/state/dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
while IFS= read -r -d '' file; do
  target="$HOME/${file#*/}"
  if [ -e "$target" ] || [ -L "$target" ]; then
    case "$(realpath -m "$target")" in
    "$STOW_DIR"/*) continue ;;
    esac
    mkdir -p "$backup_dir/$(dirname "${file#*/}")"
    mv "$target" "$backup_dir/${file#*/}"
    echo "Moved existing $target to $backup_dir."
  fi
done < <(cd "$STOW_DIR" && find . -mindepth 2 \( -type f -o -type l \) -printf '%P\0')

# Ignore list for all packages.
ln -sfn "$STOW_DIR/.stow-global-ignore" "$HOME/.stow-global-ignore"

packages=()
for package in "$STOW_DIR"/*/; do
  packages+=("$(basename "$package")")
done
stow --no-folding -d "$STOW_DIR" -t "$HOME" "${packages[@]}"

# ==========================================================
# Seeded config files.
# Paths inside the files are written for `/home/magnus`, adjusted to `$HOME`.
# ==========================================================
while IFS= read -r -d '' file; do
  target="$HOME/$file"
  # Anything already there is kept, a dangling link included.
  if [ -e "$target" ] || [ -L "$target" ]; then
    continue
  fi
  mkdir -p "$(dirname "$target")"
  case "$file" in
  *.png) cp "$SEED_DIR/$file" "$target" ;;
  *) sed "s|/home/magnus|$HOME|g" "$SEED_DIR/$file" >"$target" ;;
  esac
  echo "Seeded $target."
done < <(cd "$SEED_DIR" && find . -type f -printf '%P\0')

# ==========================================================
# Web links open in the Chrome window used last (`chrome/.local/bin/chrome-open`).
# `~/.config/mimeapps.list` is only seeded once, so on machines set up earlier its
# web types still name `google-chrome.desktop`. Those entries, and missing ones,
# move to `chrome-open.desktop`. Any other choice is kept.
# ==========================================================
mimeapps="$HOME/.config/mimeapps.list"
chrome_open_desktop="$STOW_DIR/chrome/.local/share/applications/chrome-open.desktop"
if [ -f "$mimeapps" ] && command -v google-chrome-stable >/dev/null 2>&1; then
  web_types="$(sed -n 's/^MimeType=//p' "$chrome_open_desktop")"
  updated="$(awk -v types="$web_types" '
    # Missing entries go after the last entry of the section, before its blank lines.
    function end_section(  i) {
      for (i = 1; i <= n; i++) {
        if (list[i] != "" && !(list[i] in seen)) { print list[i] "=chrome-open.desktop"; seen[list[i]] = 1 }
      }
      printf "%s", blanks; blanks = ""
    }
    BEGIN { n = split(types, list, ";"); for (i = 1; i <= n; i++) if (list[i] != "") want[list[i]] = 1 }
    /^\[/ {
      if (section == "[Default Applications]") end_section()
      section = $0; print; if (section == "[Default Applications]") found = 1; next
    }
    section == "[Default Applications]" {
      if ($0 ~ /^[ \t]*$/) { blanks = blanks $0 "\n"; next }
      printf "%s", blanks; blanks = ""
      key = $0; sub(/=.*/, "", key)
      value = $0; sub(/^[^=]*=/, "", value)
      if (key in want) {
        seen[key] = 1
        if (value == "" || value == "google-chrome.desktop" || value == "google-chrome.desktop;") {
          print key "=chrome-open.desktop"; next
        }
      }
    }
    { print }
    END {
      if (section == "[Default Applications]") end_section()
      else if (!found) { print "[Default Applications]"; end_section() }
    }
  ' "$mimeapps")"
  if [ "$updated" != "$(cat "$mimeapps")" ]; then
    # Written in place, so a link stays a link.
    printf '%s\n' "$updated" >"$mimeapps"
    echo "Web links in $mimeapps now open through chrome-open.desktop."
  fi
fi

# ==========================================================
# Convenience links for tools the distributions name differently.
# ==========================================================
# Ubuntu names `fd` and `bat` differently.
[ ! -x /usr/bin/fdfind ] || ln -sfn /usr/bin/fdfind "$HOME/.local/bin/fd"
[ ! -x /usr/bin/batcat ] || ln -sfn /usr/bin/batcat "$HOME/.local/bin/bat"
# Clipboard over SSH, see `usr/local/bin/rpbcopy`.
ln -sfn "$DOTFILES_DIR/usr/local/bin/rpbcopy" "$HOME/.local/bin/rpbcopy"
ln -sfn "$DOTFILES_DIR/usr/local/bin/rpbpaste" "$HOME/.local/bin/rpbpaste"

# Font cache, for the fonts linked or installed so far.
fc-cache -f
