#!/usr/bin/env bash
# Fetches the fonts at pinned releases, since another release changes the line breaks.
#
#   scripts/fonts.sh install    put the faces where Typst finds them, for the PDF
#   scripts/fonts.sh webfonts   write fonts/, the web faces of theme.css

set -euo pipefail

FIRA_TAG=4.202
FIRAMATH_TAG=v0.3.4
TEMML_TAG=v0.14.1 # equals the temml version in package.json

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FONTDIR=${FONTDIR:-$HOME/.local/share/fonts}
RAW=https://raw.githubusercontent.com
TEMML=https://cdn.jsdelivr.net/npm/temml@${TEMML_TAG#v}

WEB_FACES=(
  FiraSans-Regular FiraSans-Italic FiraSans-Medium FiraSans-MediumItalic FiraSans-SemiBold
  FiraSans-Bold FiraSans-BoldItalic FiraMono-Regular FiraMono-Bold
)
# TrueType only: with both ttf and otf installed, Typst mixes the two in one PDF
FACES=("${WEB_FACES[@]}" FiraSans-SemiBoldItalic FiraMono-Medium)
# Matplotlib in a browser kernel fetches these; it cannot open a woff2
TTF_FACES=(FiraSans-Regular FiraSans-Medium)
SUBSET='U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+2000-206F,U+2074,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD'

fetch() { # URL FILE
  curl -sfL --retry 3 --retry-all-errors -o "$2" "$1" || { echo "fonts.sh: cannot download $1" >&2; exit 1; }
}

fetch_faces() { # DIRECTORY
  local members=("${FACES[@]/#/*/ttf/}")
  fetch "https://github.com/mozilla/Fira/archive/refs/tags/$FIRA_TAG.zip" "$1/fira.zip"
  unzip -qo -j "$1/fira.zip" "${members[@]/%/.ttf}" -d "$1"
  rm "$1/fira.zip"
  fetch "https://github.com/firamath/firamath/releases/download/$FIRAMATH_TAG/FiraMath-Regular.otf" \
    "$1/FiraMath-Regular.otf"
}

case "${1:-}" in
  install)
    mkdir -p "$FONTDIR"
    fetch_faces "$FONTDIR"
    if command -v fc-cache >/dev/null; then fc-cache -f >/dev/null; fi
    echo "installed Fira $FIRA_TAG and Fira Math $FIRAMATH_TAG into $FONTDIR"
    ;;
  webfonts)
    # Without brotli, fontTools imports but cannot write a woff2
    if python3 -c 'import brotli, fontTools' 2>/dev/null; then
      py=(python3)
    elif command -v uvx >/dev/null; then
      py=(uvx --quiet --from 'fonttools[woff]' python)
    else
      echo "needs fontTools with Brotli: install 'fonttools[woff]', or install uv" >&2
      exit 2
    fi
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' EXIT
    fetch_faces "$scratch"
    out=$ROOT/fonts
    mkdir -p "$out"
    rm -f "$out"/*.woff2
    # Fira's license reserves its name for unmodified files
    faces=("${WEB_FACES[@]/%/.ttf}")
    "${py[@]}" -c 'import sys
from fontTools.ttLib import TTFont
for path in sys.argv[1:]:
    f = TTFont(path)
    for n in f["name"].names:
        if n.nameID in (1, 3, 4, 6, 16):
            n.string = n.toUnicode().replace("Fira ", "Econ-ARK ").replace("Fira", "EconARK")
    f.save(path.replace("/Fira", "/EconARK"))' "${faces[@]/#/$scratch/}"
    for face in "${WEB_FACES[@]/#Fira/EconARK}"; do
      "${py[@]}" -m fontTools.subset "$scratch/$face.ttf" --output-file="$out/$face.woff2" \
        --flavor=woff2 --unicodes="$SUBSET" --layout-features=kern,liga,onum,tnum
    done
    # Recompress the whole font: a subsetter may drop the MATH table, which stretches brackets
    "${py[@]}" -c 'import sys
from fontTools.ttLib import TTFont
f = TTFont(sys.argv[1])
f.flavor = "woff2"
f.save(sys.argv[2])
if "MATH" not in TTFont(sys.argv[2]):
    sys.exit("the MATH table did not survive the conversion")' \
      "$scratch/FiraMath-Regular.otf" "$out/FiraMath-Regular.woff2"
    for face in "${TTF_FACES[@]}"; do cp "$scratch/$face.ttf" "$out/"; done
    # Chromium needs this CSS to lay out MathML, and the CSS loads the woff2
    fetch "$TEMML/dist/Temml-Local.css" "$out/temml.css"
    fetch "$TEMML/dist/Temml.woff2" "$out/Temml.woff2"
    # Each license requires its text with the font. The Temml repository lacks one at this tag.
    fetch "$RAW/mozilla/Fira/$FIRA_TAG/LICENSE" "$out/LICENSE-Fira.txt"
    fetch "$RAW/firamath/firamath/$FIRAMATH_TAG/LICENSE" "$out/LICENSE-FiraMath.txt"
    fetch "$TEMML/LICENSE" "$out/LICENSE-Temml.txt"
    echo "wrote ${#WEB_FACES[@]} subsets from Fira $FIRA_TAG, Fira Math $FIRAMATH_TAG and temml.css into fonts/"
    ;;
  *)
    sed -n '2,5p' "${BASH_SOURCE[0]}"
    exit 2
    ;;
esac
