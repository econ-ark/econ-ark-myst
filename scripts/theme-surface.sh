#!/usr/bin/env bash
# Counts what myst-theme exposes to a stylesheet and how much of it theme.css brands.
# Run it after a theme update.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${1:-${MYST_THEME_SRC:-}}"

if [ -z "$SRC" ] || [ ! -d "$SRC/packages" ] || [ ! -d "$SRC/themes" ] ||
  [ ! -f "$SRC/styles/theme-colors.css" ]; then
  cat >&2 <<USAGE
usage: $(basename "$0") <path to a myst-theme checkout>, or set MYST_THEME_SRC
get one with: git clone https://github.com/jupyter-book/myst-theme
USAGE
  exit 2
fi

emitted=$(rg -o 'myst-[a-z0-9-]+' "$SRC/packages" "$SRC/themes" \
  --glob '*.tsx' --glob '*.ts' --no-filename | sort -u)
ours=$(rg -o 'myst-[a-z0-9-]+' "$ROOT/theme.css" | sort -u)

printf 'custom properties  %s\n' "$(rg -o -- '--myst-color-[a-z-]+' "$SRC/styles/theme-colors.css" | sort -u | wc -l)"
printf 'classes emitted    %s\n' "$(wc -l <<<"$emitted")"
printf 'classes branded    %s\n\n' "$(wc -l <<<"$ours")"

printf '%-16s %8s %8s\n' FAMILY EMITTED BRANDED
sed -E 's/myst-([a-z0-9]+).*/\1/' <<<"$emitted" | sort -u | while read -r f; do
  e=$(grep -c "^myst-$f" <<<"$emitted" || true)
  o=$(grep -c "^myst-$f" <<<"$ours" || true)
  # An if, since a false && as the last status ends the loop under set -e
  if [ "$e" -ge 4 ]; then printf '%-16s %8s %8s\n' "$f" "$e" "$o"; fi
done

# The theme interpolates the admonition kinds, and --myst-color-* are properties
printf '\nstyled here, absent from the theme source (empty is the healthy answer):\n'
comm -23 <(echo "$ours") <(echo "$emitted") |
  grep -v -e '^myst-admonition-' -e '^myst-color-' -e '^myst-fm-$' | sed 's/^/  /' || true

printf '\n--myst-color- in the built theme (0 means the variables are inert):\n'
for css in "$ROOT"/*/_build/templates/site/myst/*/renderer/client/_assets/root-*.css; do
  [ -f "$css" ] || continue
  theme=${css#*/templates/site/myst/}
  printf '  %-30s %s\n' "${theme%%/*}" "$(rg -c -- '--myst-color-' "$css" || echo 0)"
done
