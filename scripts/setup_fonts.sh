#!/usr/bin/env bash

# ==========================================================
# Fonts no package provides, installed for all users in `/usr/local/share/fonts`.
# - From packages (`setup_packages.sh`): Nerd Fonts (Arch), Font Awesome (Arch),
#   Inter, Lato, Noto, Fira.
# - Each font set is downloaded completely before it replaces the installed
#   one, so a failed download never leaves a half-installed set.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

FONTS_DIR="/usr/local/share/fonts"
DOWNLOADS=$(mktemp -d)
trap 'rm -rf "$DOWNLOADS"' EXIT

# Replace font set `$FONTS_DIR/$1` with the downloaded directory `$2`.
function install_font_set() {
  sudo rm -rf "${FONTS_DIR:?}/$1"
  sudo install -d "$FONTS_DIR/$1"
  sudo cp -r "$2"/. "$FONTS_DIR/$1/"
  sudo chmod -R a+rX "$FONTS_DIR/$1"
}

# ==========================================================
# Nerd Fonts, latest release.
# Arch: `pacman` (`ttf-jetbrains-mono-nerd`, `ttf-nerd-fonts-symbols`).
# ==========================================================
if [ "$DISTRO" = "ubuntu" ]; then
  mkdir "$DOWNLOADS/NerdFonts"
  for font in JetBrainsMono NerdFontsSymbolsOnly; do
    curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$font.tar.xz" | tar xJ -C "$DOWNLOADS/NerdFonts"
  done
  install_font_set NerdFonts "$DOWNLOADS/NerdFonts"
fi

# ==========================================================
# Font Awesome 7 (Free, Brands), latest 7.x release, as OTF.
# - waybar's `style.css` names the families "Font Awesome 7 Free" and
#   "Font Awesome 7 Brands". Ubuntu's `fonts-font-awesome` is version 4.7
#   ("FontAwesome"), without the icons added since 5.0 (robot, fan, ...).
# - OTF, because GTK (Pango, HarfBuzz) cannot read the WOFF2 files.
# Arch: `pacman` (`otf-font-awesome`).
# ==========================================================
if [ "$DISTRO" = "ubuntu" ]; then
  fa_url=$(curl -fsSL "https://api.github.com/repos/FortAwesome/Font-Awesome/releases?per_page=100" |
    python3 -c 'import json, sys
for release in json.load(sys.stdin):
    if release["tag_name"].startswith("7.") and not release["prerelease"]:
        print(next(a["browser_download_url"] for a in release["assets"] if a["name"].endswith("-desktop.zip")))
        break')
  [ -n "$fa_url" ] || die "No Font Awesome 7 release found."
  curl -fsSL -o "$DOWNLOADS/fontawesome.zip" "$fa_url"
  mkdir "$DOWNLOADS/FontAwesome"
  unzip -q -j -d "$DOWNLOADS/FontAwesome" "$DOWNLOADS/fontawesome.zip" '*/otfs/*.otf'
  install_font_set FontAwesome "$DOWNLOADS/FontAwesome"
fi

# ==========================================================
# Design fonts: sans-serifs and display faces used in product, UI and deck design.
# ==========================================================
design="$DOWNLOADS/Design"
mkdir "$design"

# Geist (vercel/geist-font): static TTFs.
for weight in Thin UltraLight Light Regular Medium SemiBold Bold Black UltraBlack; do
  curl -fsSL -o "$design/Geist-${weight}.ttf" \
    "https://github.com/vercel/geist-font/raw/main/packages/next/dist/fonts/geist-sans/Geist-${weight}.ttf"
done

# Google Fonts (github.com/google/fonts): `<file name>=<path in repository>`.
GOOGLE_FONTS=(
  "CalSans.ttf=ofl/calsans/CalSans%5BGEOM%2CSHRP%2CYTAS%2Copsz%2Cwght%5D.ttf"
  "DMSans.ttf=ofl/dmsans/DMSans%5Bopsz%2Cwght%5D.ttf"
  "Manrope.ttf=ofl/manrope/Manrope%5Bwght%5D.ttf"
  "PlusJakartaSans.ttf=ofl/plusjakartasans/PlusJakartaSans%5Bwght%5D.ttf"
  "Outfit.ttf=ofl/outfit/Outfit%5Bwght%5D.ttf"
  "Onest.ttf=ofl/onest/Onest%5Bwght%5D.ttf"
  "LibreCaslonDisplay-Regular.ttf=ofl/librecaslondisplay/LibreCaslonDisplay-Regular.ttf"
)
for font in "${GOOGLE_FONTS[@]}"; do
  curl -fsSL -o "$design/${font%%=*}" "https://raw.githubusercontent.com/google/fonts/main/${font#*=}"
done

# Fontshare (Satoshi, General Sans): TTFs listed in the CSS API.
# Fontshare ships some weights with a broken name table (family name "false"),
# repaired with `fonttools` (`python-fonttools` / `python3-fonttools`).
function download_fontshare_font() {
  local slug="$1" family="$2" weights="$3"
  local css weight url
  css=$(curl -fsSL -H "User-Agent: Mozilla/5.0" "https://api.fontshare.com/v2/css?f%5B%5D=${slug}@${weights// /,}&display=swap")
  for weight in $weights; do
    url=$(awk -v w="$weight" '
      /^@font-face/ { block = "" }
      { block = block "\n" $0 }
      /font-weight:/ {
        if (block ~ ("font-weight: *" w)) {
          match(block, /\/\/cdn\.fontshare\.com\/[^'\'']+\.ttf/)
          if (RSTART) print substr(block, RSTART, RLENGTH)
        }
      }
    ' <<<"$css" | head -1)
    [ -n "$url" ] || die "Fontshare has no $family weight $weight."
    curl -fsSL -o "$design/${family// /}-${weight}.ttf" "https:${url}"
    python3 - "$design/${family// /}-${weight}.ttf" "$family" "$weight" <<'PY'
import sys
from fontTools.ttLib import TTFont

path, family, weight = sys.argv[1], sys.argv[2], sys.argv[3]
subfamilies = {"400": "Regular", "500": "Medium", "600": "SemiBold", "700": "Bold", "800": "ExtraBold", "900": "Black"}
subfamily = subfamilies.get(weight, weight)
values = {1: family, 2: subfamily, 4: f"{family} {subfamily}", 6: f"{family.replace(' ', '')}-{subfamily}"}
font = TTFont(path)
for name in font["name"].names:
    if name.nameID in values:
        value = values[name.nameID]
        name.string = value.encode("utf-16-be") if name.platformID == 3 else value.encode("latin-1")
font.save(path)
PY
  done
}
download_fontshare_font "satoshi" "Satoshi" "400 500 700 900"
download_fontshare_font "general-sans" "General Sans" "400 500 600 700"

install_font_set Design "$design"

# ==========================================================
# Microsoft fonts (Calibri, Cambria, Consolas, ...), extracted from the
# PowerPoint Viewer installer. Checksum pins the exact installer.
# ==========================================================
PPVIEWER_URL="https://archive.org/download/PowerPointViewer_201801/PowerPointViewer.exe"
PPVIEWER_SHA256="249473568eba7a1e4f95498acba594e0f42e6581add4dead70c1dfb908a09423"
if [ ! -d "$FONTS_DIR/ppviewer" ]; then
  curl -fsSL -o "$DOWNLOADS/PowerPointViewer.exe" "$PPVIEWER_URL"
  echo "$PPVIEWER_SHA256  $DOWNLOADS/PowerPointViewer.exe" | sha256sum --check --status
  cabextract -q -d "$DOWNLOADS" -F ppviewer.cab "$DOWNLOADS/PowerPointViewer.exe"
  mkdir "$DOWNLOADS/ppviewer"
  cabextract -q -d "$DOWNLOADS/ppviewer" -F '*.TTC' -F '*.TTF' "$DOWNLOADS/ppviewer.cab"
  install_font_set ppviewer "$DOWNLOADS/ppviewer"
fi

fc-cache -f
