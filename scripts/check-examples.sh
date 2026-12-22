#!/usr/bin/env bash
# Build the examples and check what they PRODUCED, not only that the build exited 0.
#
#   scripts/check-examples.sh              build, then check the exported PDFs
#   scripts/check-examples.sh --self-test  seed each defect and confirm it is caught
#
# myst exits 0 even when typst fails and no PDF is written, and an unresolved
# cross-reference prints a literal "??" that no compiler log reports. So every
# check below reads the exported PDF text.

set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
EXAMPLES="$ROOT/examples"
PAPER="$EXAMPLES/exports/paper.pdf"
MINIMAL="$EXAMPLES/_build/exports/minimal.pdf"
TALL="$EXAMPLES/_build/exports/tall-table.pdf"

# Text the full example must contain; each is produced by a different template feature.
ANCHORS=(
  'Buffer Stock Saving with Heterogeneous'
  'Materials'
  'BufferStockTheory'
  'BibTeX'
  'JEL codes'
  '2.1.1 Sources of the parameters'
  # A part written last with nothing closing it costs the paper its footnotes, and MyST says so in
  # a line the Typst warning check never reads. These are the parts and people that go with it.
  'inverts the first-order condition'
  'For everyone who waited'
  'All models are wrong'
  'Rita Referee'
  'Eddie Editor'
  'Proposition 1 (Concavity)'
  'Admonitions take a rule in the palette'
  'Declarations'
  'Carroll 1997'
  # A grouped citation, which Chicago collapses to one author, and a reference to a figure, the one
  # target kind the ?? check never had an instance of
  'Carroll 1997; 2006'
  'Figure 1 shows it at that calibration'
  'References'
  'The Quarterly Journal of Economics 112 (1): 1'
  'zenodo.0000000'
  # A plain MyST cross-reference, lettered by the link rule rather than by a raw typst block, so
  # this line also proves the site gets a readable reference instead of an empty span
  'Appendix A works through'
  'Appendix A Derivation'
  # Title case in both media: myst-theme labels the part this way on the site
  'Key Points'
  'Data Availability'
  'Cite as'
  'Working paper'
  'arXiv:2609.00000'
  'Summary'
  'MIT license'
  'Econ-ARK Working Papers 1 (3)'
  'Department of Economics, Johns Hopkins'
  'Computational Economics Grant (G-2026-00001)'
  "1990$(printf '\342\200\231')s"
  # The same digit and apostrophe inside a listing, where the curly quote belongs to prose alone:
  # a reader pastes code out of a PDF, and a rewritten quote is source that will not parse
  "# the 1990's calibration"
)

PRIME=$(printf '\342\200\262')
# theme.css's :root is the palette's one authored home, and ark/brand.typ carries the same values
# for the PDF, one of them computed rather than written. Reading the expected colour from the
# stylesheet ties the halves. Only :root is read, so html.dark's nine cannot answer for the light.
ark_colour() {
  local raw
  raw=$(sed -nE "/^:root[[:space:]]*\{/,/^\}/{s/^[[:space:]]*--ark-$1:[[:space:]]*(#[0-9a-fA-F]{3,8}|var\(--ark-[a-z0-9-]+\))[[:space:]]*;.*/\1/p;}" \
    "$ROOT/theme.css" | head -1)
  # A token may name another rather than a hex, as --ark-code-keyword names --ark-blue
  case "$raw" in
    var*) ark_colour "$(sed -E 's/var\(--ark-(.*)\)/\1/' <<<"$raw")" ;;
    *) printf '%s\n' "$raw" | tr 'a-f' 'A-F' ;;
  esac
}
ARK_BLUE=$(ark_colour blue)

# Rasterising a page costs about a quarter second and seven colour checks land on two pages, so the
# renders are kept. The key carries the file's size and mtime, so a rebuilt PDF misses rather than
# serving the image of the file it replaced.
RASTER_CACHE=$(mktemp -d)
# Sampling the logo curves costs about seventeen seconds an asset, and the self-test runs the brand
# check four times over seeded copies. The generator reads one tracked input, so its pair of svgs is
# the same every call: built once here and compared against, the way the rasters above are kept.
BRAND_CACHE=$(mktemp -d)
trap 'rm -rf "$RASTER_CACHE" "$BRAND_CACHE"' EXIT

raster_page() {
  local pdf=$1 page=$2 key png
  key=$(stat -c '%s-%Y' "$pdf" 2>/dev/null)-$(printf '%s' "$pdf" | md5sum | cut -c1-8)-$page
  png="$RASTER_CACHE/$key.png"
  [ -f "$png" ] || pdftoppm -png -r 150 -f "$page" -l "$page" -singlefile "$pdf" "${png%.png}" 2>/dev/null
  printf '%s\n' "$png"
}

fail=0
# Pixels differing between two images, in AE_COUNT, with what compare said in AE_RAW. compare prints
# its own failures on stdout in place of a count, and a count read from one of those is empty rather
# than a number, which every caller would otherwise read as a clean match. Non-zero exit says so.
ae_pixels() {
  AE_RAW=$(compare -metric AE "$1" "$2" null: 2>&1)
  AE_COUNT=${AE_RAW%%[!0-9]*}
  [ -n "$AE_COUNT" ]
}

ok()  { printf 'ok    %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
# Empty rather than zero when the file is not a PDF, so a caller's loop runs no iterations
page_count() { pdfinfo "$1" 2>/dev/null | awk '/^Pages:/ {print $2}'; }

# Pixels differing between two PDFs page for page, in RENDER_PIXELS, over RENDER_PAGES pages, with
# any reason there was no comparison in RENDER_RAW. The count is checked before the walk: it is
# empty on a file pdfinfo cannot read, and a walk over no pages counts no differing pixels.
render_pixel_diff() {
  local prefix=$1 one=$2 two=$3 dpi=$4 scratch p
  RENDER_PIXELS=0
  RENDER_RAW=
  RENDER_PAGES=$(page_count "$one")
  case $RENDER_PAGES in
    '' | *[!0-9]* | 0)
      RENDER_RAW="pdfinfo read no pages from $(basename "$one"), so nothing was compared"
      return 1
      ;;
  esac
  scratch=$(mktemp -d)
  pdftoppm -png -r "$dpi" "$one" "$scratch/$prefix-one" 2>/dev/null
  pdftoppm -png -r "$dpi" "$two" "$scratch/$prefix-two" 2>/dev/null
  # pdftoppm pads a page number to the width of the last one, so a paper reaching ten pages writes
  # one-01.png rather than one-1.png
  for ((p = 1; p <= RENDER_PAGES; p++)); do
    if ! ae_pixels \
      "$(printf '%s/%s-one-%0*d.png' "$scratch" "$prefix" "${#RENDER_PAGES}" "$p")" \
      "$(printf '%s/%s-two-%0*d.png' "$scratch" "$prefix" "${#RENDER_PAGES}" "$p")"; then
      rm -rf "$scratch"
      RENDER_RAW="page $p could not be compared: $AE_RAW"
      return 1
    fi
    RENDER_PIXELS=$((RENDER_PIXELS + AE_COUNT))
  done
  rm -rf "$scratch"
}

check_text() {
  local name=$1 text=$2 a
  shift 2
  if [ -z "$text" ]; then
    bad "$name: no text extracted"
    return
  fi
  if grep -q '??' <<<"$text"; then
    bad "$name: unresolved reference: $(grep -m1 '??' <<<"$text")"
  else
    ok "$name: no unresolved references"
  fi
  # Typst sets ' after a digit as a prime (U+2032); the template restores the apostrophe
  if grep -q "[0-9]$PRIME" <<<"$text"; then
    bad "$name: prime instead of apostrophe: $(grep -m1 "[0-9]$PRIME" <<<"$text")"
  else
    ok "$name: no prime after a digit"
  fi
  # Anchors are matched against the text with its whitespace collapsed, since grep works a line at
  # a time and a phrase that wraps would otherwise read as missing. Whether a phrase is in the PDF
  # is the question; where the line happens to break is not, and an edit anywhere above can move it.
  local flat
  flat=$(tr '\n' ' ' <<<"$text" | tr -s '[:space:]' ' ')
  for a in "$@"; do
    if grep -qF -- "$a" <<<"$flat"; then ok "$name: contains '$a'"; else bad "$name: missing '$a'"; fi
  done
}

check_pdf() {
  local name=$1 pdf=$2
  shift 2
  if [ ! -s "$pdf" ]; then
    bad "$name: $pdf was not written"
    return
  fi
  local info
  check_text "$name" "$(pdftotext "$pdf" - 2>/dev/null)" "$@"
  # A file that is not a PDF at all clears the size test above and gives pdfinfo nothing, which the
  # bare grep read as the absence of a timestamp. check_text fails beside it, so the run still goes
  # red, but this line was printing ok about a file it had not read.
  if ! info=$(pdfinfo "$pdf" 2>/dev/null); then
    bad "$name: $pdf is not a readable PDF, so the timestamp check proved nothing"
  elif grep -q '^CreationDate' <<<"$info"; then
    bad "$name: PDF carries a creation timestamp, so rebuilds will not be byte-identical"
  else
    ok "$name: no creation timestamp"
  fi
}

# One line per page, as "<page> <text>", with the page's whitespace collapsed so it stays one line.
# The checks below differ only in what they do with each page, so the walk lives here.
page_lines() {
  local pdf=$1 pages p
  pages=$(page_count "$pdf")
  for ((p = 1; p <= ${pages:-0}; p++)); do
    printf '%d %s\n' "$p" "$(pdftotext -layout -f "$p" -l "$p" "$pdf" - 2>/dev/null | tr -s '[:space:]' ' ')"
  done
}

# A table taller than a page must break: its first and last rows land on different pages.
# An unbreakable one overflows the foot, where rows still extract as text, so a search misses it.
check_breaks() {
  local name=$1 pdf=$2 first=$3 last=$4 p text pfirst="" plast=""
  while read -r p text; do
    grep -qF -- "$first" <<<"$text" && [ -z "$pfirst" ] && pfirst=$p
    grep -qF -- "$last" <<<"$text" && plast=$p
  done < <(page_lines "$pdf")
  if [ -n "$pfirst" ] && [ -n "$plast" ] && [ "$plast" -gt "$pfirst" ]; then
    ok "$name: table breaks from page $pfirst to page $plast"
  else
    bad "$name: '$first' and '$last' are not on successive pages (pages ${pfirst:-none} and ${plast:-none}), so the table did not break"
  fi
}

# A caption above a table that breaks must stay on the page where the table's first row is
check_same_page() {
  local name=$1 pdf=$2 caption=$3 row=$4 p text pcap="" prow=""
  while read -r p text; do
    [ -z "$pcap" ] && grep -qF -- "$caption" <<<"$text" && pcap=$p
    [ -z "$prow" ] && grep -qF -- "$row" <<<"$text" && prow=$p
  done < <(page_lines "$pdf")
  if [ -n "$pcap" ] && [ "$pcap" = "$prow" ]; then
    ok "$name: caption and first row share page $pcap"
  else
    bad "$name: caption on page ${pcap:-none} but first row on page ${prow:-none}, so the caption is orphaned"
  fi
}

# Typst warns about this template's own files and about the packages it imports alike, and the
# packages are noisy: scienceicons alone warns once per icon. Only a warning that names a file of
# this repository is ours to fix, so those fail the run and the rest are counted.
check_warnings() {
  local name=$1 log=$2 locations ours theirs
  # A missing or empty log otherwise reads exactly like a clean build, and an empty one is what a
  # build that died before writing leaves. -a keeps the lines readable if the log ever goes binary,
  # where grep reports "Binary file matches" instead of them.
  if [ ! -s "$log" ]; then
    bad "$name: the build log is missing or empty, so this check proved nothing"
    return
  fi
  # A warning names its file on the line below it, as "┌─ path.typ:line:column"; a package path
  # carries its own colons, so match the file suffix rather than splitting on them. awk counts
  # them, because NF skips the blank line a here-string adds and grep -vc would count it.
  locations=$(grep -aoE '─ .*\.typ:[0-9]+:[0-9]+' "$log")
  read -r ours theirs < <(awk 'NF { if (index($0, "@preview/")) t++; else o++ }
    END { print o + 0, t + 0 }' <<<"$locations")
  if [ "${ours:-0}" -eq 0 ]; then
    ok "$name: the build warns about no file of this template ($theirs from imported packages)"
  else
    bad "$name: $ours build warnings name files of this template:"
    grep -v '@preview/' <<<"$locations" | head -10
  fi
}

# MyST reports its own troubles on lines of its own, which the check above never reads: that one
# looks for Typst compiler warnings and nothing else. A dropped footnote left the PDF missing text
# and said so only here, so the log is the cheaper of the two places to catch it.
check_myst_errors() {
  local name=$1 log=$2 errors
  if [ ! -s "$log" ]; then
    bad "$name: the build log is missing or empty, so this check proved nothing"
    return
  fi
  # -a so a log holding one truncated emoji still yields the matching lines themselves rather than
  # "Binary file matches", which would count as one error and print nothing useful.
  errors=$(grep -aF '⛔' "$log")
  if [ -z "$errors" ]; then
    ok "$name: MyST reports no errors of its own"
  else
    bad "$name: MyST reported $(wc -l <<<"$errors") errors of its own:"
    head -5 <<<"$errors"
  fi
}

# Colour is what these two read, and pdftotext reads none of it. Both find a word, rasterise its
# page and count pixels of an exact hex: check_rule in the band beside the word, where the template
# draws a rule, and check_ink over the word itself, where the branding is the ink.
check_swatch() {
  local name=$1 pdf=$2 word=$3 colour=$4 mode=$5 hit page x0 y0 w h n
  # The colour arrives from ark_colour, which comes back empty for a token theme.css no longer
  # declares, and the pixel count below greps for it: an empty needle matches every line
  if [ -z "$colour" ]; then
    bad "$name: no colour to check '$word' against, so this check proved nothing"
    return
  fi
  hit=$(pdftotext -bbox "$pdf" - 2>/dev/null | awk -v w=">$word</word>" '
    /<page / { p++ }
    index($0, w) { print p, $0; exit }')
  if [ -z "$hit" ]; then
    bad "$name: '$word' is not in the PDF, so its colour cannot be checked"
    return
  fi
  page=${hit%% *}
  # 150 dpi over the PDF's 72pt. Beside: a 20pt band left of the word, a little taller than its line
  read -r x0 y0 w h < <(sed -E 's/.*xMin="([0-9.]+)" yMin="([0-9.]+)" xMax="([0-9.]+)" yMax="([0-9.]+)".*/\1 \2 \3 \4/' <<<"$hit" |
    awk -v mode="$mode" '{
      s = 150 / 72
      if (mode == "beside") { printf "%d %d %d %d\n", ($1 - 20) * s, ($2 - 4) * s, 20 * s, ($4 - $2 + 8) * s }
      else { printf "%d %d %d %d\n", $1 * s, $2 * s, ($3 - $1) * s, ($4 - $2) * s }
    }')
  n=$(convert "$(raster_page "$pdf" "$page")" -crop "${w}x${h}+${x0}+${y0}" +repage txt: 2>/dev/null | grep -c "${colour#\#}")
  if [ "${n:-0}" -gt 0 ]; then
    if [ "$mode" = beside ]; then
      ok "$name: '$word' carries a $colour rule ($n pixels)"
    else
      ok "$name: '$word' is set in $colour ($n pixels)"
    fi
  elif [ "$mode" = beside ]; then
    bad "$name: no $colour pixel beside '$word', so the rule is missing or off palette"
  else
    bad "$name: '$word' carries no $colour pixel, so it is unbranded or off palette"
  fi
}

check_rule() { check_swatch "$1" "$2" "$3" "$4" beside; }

# Anti-aliasing softens a glyph's edges, so one pixel of the exact hex is enough
check_ink() { check_swatch "$1" "$2" "$3" "$4" self; }

# fonts.sh fetches Temml's stylesheet from a release tag and package.json pins the library the
# plugin bundles. They render the same markup, so a build where they disagree styles MathML with
# a sheet from one version and lays it out with another.
check_temml_pin() {
  local name=$1 script=$2 pkg=$3 tag version
  tag=$(sed -nE 's/^TEMML_TAG=v?(.+)$/\1/p' "$script")
  version=$(jq -r '.dependencies.temml // empty' "$pkg" 2>/dev/null)
  if [ -n "$tag" ] && [ "$tag" = "$version" ]; then
    ok "$name: fonts.sh and package.json both pin Temml $tag"
  else
    bad "$name: fonts.sh pins Temml '${tag:-none}' and package.json '${version:-none}'"
  fi
}

# check_brand_json below regenerates the file and diffs it against itself, so a wrong formula in
# scripts/widths.typ would be written twice and match. This measures the same two widths off a
# built page, where the layout has been applied and no part of the generator can answer.
check_measured_width() {
  local name=$1 pdf=$2 json=$3 measured column wide want
  require_file "$name" "$pdf" "the page the widths are read off" || return
  require_file "$name" "$json" "the figure palette a consumer reads" || return
  # The flush right edge of justified text and the column's left edge are each the commonest of
  # their kind; the rail is the leftmost thing on the page, and a wide float starts at it
  measured=$(pdftotext -bbox "$pdf" - 2>/dev/null |
    sed -nE 's/.*xMin="([0-9.]+)" yMin="[0-9.]+" xMax="([0-9.]+)".*/\1 \2/p' |
    awk '{ l = sprintf("%.1f", $1); r = sprintf("%.1f", $2); lc[l]++; rc[r]++
           if (rail == "" || l + 0 < rail + 0) rail = l }
         END { for (v in lc) if (lc[v] > lb) { lb = lc[v]; left = v }
               for (v in rc) if (rc[v] > rb) { rb = rc[v]; right = v }
               if (left == "" || right == "" || right + 0 <= left + 0) exit 1
               printf "%.4f %.4f\n", (right - left) / 72, (right - rail) / 72 }')
  if [ -z "$measured" ]; then
    bad "$name: no text boxes came back from $(basename "$pdf"), so no width was measured"
    return
  fi
  column=${measured% *}
  wide=${measured#* }
  for want in column wide; do
    local got expected
    got=$([ "$want" = column ] && printf '%s' "$column" || printf '%s' "$wide")
    expected=$(jq -r --arg k "$want" '.widths_in[$k] // empty' "$json")
    if [ -z "$expected" ]; then
      bad "$name: $(basename "$json") carries no widths_in.$want to measure against"
    elif awk -v a="$got" -v b="$expected" 'BEGIN { exit (a - b < 0.01 && b - a < 0.01) ? 0 : 1 }'; then
      ok "$name: widths_in.$want is the ${expected}in the page measures"
    else
      bad "$name: widths_in.$want says ${expected}in where $(basename "$pdf") measures ${got}in"
    fi
  done
}

# brand/ark-figures.json carries the palette by name for a repository that draws figures, and it is
# generated. Regenerating it here is what keeps a token renamed in theme.css, or a margin changed in
# ark/layout.typ, from leaving a stale copy in the file a consumer reads.
check_brand_json() {
  local name=$1 file=$2 fresh
  require_file "$name" "$file" "the figure palette a consumer reads" || return
  # The generator reads tracked inputs only, so its output is the same every call. Three calls run
  # per suite, each paying for uv and typst to start, and the run is kept the way the rasters are.
  fresh="$BRAND_CACHE/ark-figures.json"
  if [ ! -s "$fresh" ] &&
    ! (cd "$ROOT" && uv run --no-project python scripts/brand-figures.py --stdout) >"$fresh" 2>/dev/null; then
    bad "$name: the generator did not run, so the committed $(basename "$file") went unchecked"
    rm -f "$fresh"
    return
  fi
  if [ ! -s "$fresh" ]; then
    bad "$name: the generator wrote nothing, so $(basename "$file") was compared against an empty file"
  elif cmp -s "$file" "$fresh"; then
    ok "$name: $(basename "$file") is what theme.css and the layout produce"
  else
    bad "$name: $(basename "$file") differs from a fresh run of scripts/brand-figures.py"
    diff "$file" "$fresh" | head -6
  fi
}

# The README prints an L* for each line and claims 17 between neighbours, which is what holds four
# thin lines apart in grey. Both are computed here from the generated palette, so a hex edited in
# theme.css fails against the table rather than quietly making two of the lines read as one.
check_line_lightness() {
  local name=$1 readme=$2 json=$3 report
  require_file "$name" "$readme" "the README the lightnesses are printed in" || return
  require_file "$name" "$json" "the figure palette a consumer reads" || return
  report=$(jq -r '.lines[]' "$json" | awk '
    function srgb(c) { c = c / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ^ 2.4 }
    function lstar(hex,   r, g, b, y) {
      r = srgb(strtonum("0x" substr(hex, 2, 2))); g = srgb(strtonum("0x" substr(hex, 4, 2)))
      b = srgb(strtonum("0x" substr(hex, 6, 2))); y = 0.2126 * r + 0.7152 * g + 0.0722 * b
      return y > 0.008856 ? 116 * (y ^ (1 / 3)) - 16 : 903.3 * y
    }
    { n++; v[n] = lstar($0) }
    END { for (i = 1; i <= n; i++) printf "%d %.0f %.2f\n", i, v[i], (i > 1 ? v[i - 1] - v[i] : 99) }')
  if [ -z "$report" ]; then
    bad "$name: $(basename "$json") gave no lines, so no lightness was computed"
    return
  fi
  while read -r i rounded gap; do
    if ! grep -qE "ark-line-$i\`[^|]*\|[^|]*\|[^0-9]*$rounded" "$readme"; then
      bad "$name: line $i measures L* $rounded, which the README's table does not print"
    elif awk -v g="$gap" 'BEGIN { exit (g >= 17) ? 0 : 1 }'; then
      if [ "$i" = 1 ]; then
        ok "$name: line 1 is L* $rounded, the lightest of the four"
      else
        ok "$name: line $i is L* $rounded, $gap under the line above it"
      fi
    else
      bad "$name: lines $((i - 1)) and $i are $gap apart in L*, under the 17 the README claims"
    fi
  done <<<"$report"
}

# The README prints the two widths four times over, in prose, in a table of points and inches, and
# in a figsize a reader pastes. brand/ark-figures.json is the generated one, so these are read back
# from it: a margin moved in ark/layout.typ leaves the README saying what the layout stopped doing.
check_documented_widths() {
  local name=$1 readme=$2 json=$3 key value inches points
  require_file "$name" "$readme" "the README the widths are printed in" || return
  require_file "$name" "$json" "the figure palette a consumer reads" || return
  for key in column wide; do
    value=$(jq -r --arg k "$key" '.widths_in[$k] // empty' "$json")
    if [ -z "$value" ]; then
      bad "$name: $(basename "$json") carries no widths_in.$key for the README to agree with"
      continue
    fi
    inches=$(awk -v v="$value" 'BEGIN { printf "%.2f", v }')
    points=$(awk -v v="$value" 'BEGIN { printf "%.1f", v * 72 }')
    if ! grep -qF "$inches" "$readme"; then
      bad "$name: widths_in.$key is ${value}in and the README prints no ${inches}"
    elif ! grep -qF "$points" "$readme"; then
      bad "$name: widths_in.$key is ${points}pt and the README prints no $points"
    else
      ok "$name: the README prints widths_in.$key as $points points and $inches inches"
    fi
  done
}

# The README shows the site block a consumer should write, and this repository's myst.yml is that
# block. Two copies of one thing drift, and the copy a reader trusts is the one in the README.
check_documented_config() {
  local name=$1 readme=$2 config=$3 line missing=0 checked=0
  while IFS= read -r line; do
    [ -n "${line// /}" ] || continue
    checked=$((checked + 1))
    grep -qxF "$line" "$config" || { bad "$name: README shows '$line', which $config does not"; missing=1; }
  done < <(awk '/^site:$/ { on = 1 } on && /^```$/ { exit } on' "$readme")
  if [ "$missing" -eq 0 ] && [ "$checked" -gt 0 ]; then
    ok "$name: every line of the README's site block is in myst.yml ($checked lines)"
  elif [ "$checked" -eq 0 ]; then
    bad "$name: found no site block in $readme, so this check proved nothing"
  fi
}

# An option reaches a consumer through template.yml, which MyST validates the export block against,
# and through the README, which is where the consumer reads what it does. An option in one and not
# the other is either a setting nobody is told about or a row describing a setting MyST refuses.
check_documented_options() {
  local name=$1 readme=$2 config=$3 id listed documented missing=0
  listed=$(awk '/^options:/ { on = 1; next } on && /^[a-z]/ { exit } on && /^  - id: / { print $3 }' "$config")
  documented=$(awk '/^## Options$/ { on = 1; next } on && /^## / { exit } on' "$readme" |
    sed -nE 's/^\| `([a-z_]+)`.*/\1/p')
  if [ -z "$listed" ] || [ -z "$documented" ]; then
    bad "$name: ${config##*/} lists $(grep -c . <<<"$listed") options and the README's table $(grep -c . <<<"$documented") rows, so this check proved nothing"
    return
  fi
  for id in $listed; do
    grep -qxF "$id" <<<"$documented" || { bad "$name: ${config##*/} offers '$id', which the README's option table does not"; missing=1; }
  done
  for id in $documented; do
    grep -qxF "$id" <<<"$listed" || { bad "$name: the README's option table shows '$id', which ${config##*/} does not offer"; missing=1; }
  done
  if [ "$missing" -eq 0 ]; then
    ok "$name: every template option has a README row and every row an option ($(grep -c . <<<"$listed") options)"
  fi
}

# `grep -q` leaves on its first match, so a producer still writing takes SIGPIPE, and under the
# pipefail this script sets that fails the whole pipeline: a condition reads as a class nothing
# styles or a face the PDF never embedded. No shellcheck release reports it, 0.11.0 included.
check_no_early_exit_pipes() {
  local name=$1 script=$2 hits
  require_file "$name" "$script" "the pipeline shapes" || return
  # Comments come off first: this check's own explanation names the shape it forbids
  hits=$(sed 's/#.*//' "$script" | grep -nE '\| *grep +-[a-zA-Z]*q')
  if [ -z "$hits" ]; then
    ok "$name: no check ends a pipeline in grep -q, where pipefail would read SIGPIPE as absence"
  else
    bad "$name: a pipeline ends in grep -q; feed it with < <(...) instead:"
    head -5 <<<"$hits"
  fi
}

# MyST accepts a pile of aliases for its part and frontmatter names, and a file mixing them with
# the canonical names reads as though the two named different things. The examples and the configs
# keep to what PAGE_KNOWN_PARTS and the frontmatter schema call them.
check_no_aliases() {
  local name=$1 hits f missing=""
  shift
  # An unmatched examples/*.md reaches grep as the literal glob: grep exits 2, the output is empty,
  # and the ok branch below reported that the examples name everything correctly. Reorganising
  # examples/ is all it took, so the paths are checked before they are read.
  for f in "$@"; do [ -f "$f" ] || missing="$missing $f"; done
  if [ "$#" -eq 0 ] || [ -n "$missing" ]; then
    bad "$name: no file at:${missing:- (no paths given)}, so the alias check read nothing"
    return
  fi
  hits=$(grep -nE '"(ack|acknowledgement|acknowledgements|acknowledgment|availability|dataAvailability|data-availability|quote|plain_language_summary|plain-language-summary|plainLanguageSummary|lay_summary|lay-summary|keyPoints|key_points|key-points)"|^[[:space:]]*(author|reviewer|editor|contributor|affiliation|export|download|part|identifier|socials|image):' "$@")
  if [ -z "$hits" ]; then
    ok "$name: the examples and configs name every part and field as MyST does"
  else
    bad "$name: MyST aliases used where the canonical name belongs:"
    head -5 <<<"$hits"
  fi
}

# Italic leaves no trace in a PDF's text layer, so the list itself is what gets read. These are the
# kinds amsthm sets in its plain style that MyST also has a directive for; every other kind it
# knows belongs to the upright definition or remark styles.
check_italic_kinds() {
  local name=$1 file=$2 want='("theorem", "lemma", "proposition", "corollary", "conjecture", "criterion")'
  if grep -qF "#let italicKinds = $want" "$file"; then
    ok "$name: the italic proof kinds are amsthm's plain style"
  else
    bad "$name: italicKinds is not amsthm's plain style; found $(grep -F '#let italicKinds' "$file" | head -1)"
  fi
}

# The list above is intent; this is what a reader gets. A plain-style statement takes a face of its
# own, so the words after its "(Title)." carry a font id the run itself does not, at the same size;
# a definition-style one carries the same id. pdftohtml reports only the opaque subset tag.

# pdftohtml -xml is the one view of a PDF that pairs a glyph run with the face and the colour it was
# drawn in, which three checks below read different columns of. One parser, so a quirk of that XML
# is answered once: a run per line, as font id, family, colour, size and text with its tags off.
pdf_runs() {
  pdftohtml -xml -stdout "$1" 2>/dev/null | python3 -c '
import re, sys
x = sys.stdin.read()
# Attributes by name rather than in the order pdftohtml happens to write them
spec = {}
for tag in re.finditer(r"<fontspec\b([^>]*)>", x):
    a = dict(re.findall(r"(\w+)=\"([^\"]*)\"", tag.group(1)))
    spec[a.get("id", "")] = a
for m in re.finditer(r"<text[^>]*font=\"(\d+)\"[^>]*>(.*?)</text>", x, re.S):
    a = spec.get(m.group(1), {})
    # A run holds <b> and <i> tags around its text, and a tab would split a field
    text = re.sub(r"<[^>]+>", "", m.group(2)).replace("\t", " ")
    print("\t".join([m.group(1), a.get("family", ""), a.get("color", "").upper(),
                     a.get("size", ""), text]))
'
}

# brand/ark.mplstyle holds the palette a third time, for the figures a notebook draws, where neither
# CSS nor Typst reaches. Nothing renders matplotlib here, so the tie is to the hexes theme.css
# authors: a colour in the style file that no --ark-* token declares is one that drifted.
check_mplstyle() {
  local name=$1 style=$2 wanted=$3 declared used stray cycle
  require_file "$name" "$style" "the figure palette" || return
  # Bare six-digit hexes, as a style file writes them, against the tokens with the # stripped and
  # any three-digit form expanded, which is how --ark-ink is written
  declared=$(grep -oE -- '--ark-[a-z0-9-]+:[[:space:]]*#[0-9a-fA-F]{3,6}' "$ROOT/theme.css" |
    grep -oE '#[0-9a-fA-F]{3,6}$' | tr -d '#' | tr 'A-F' 'a-f' |
    awk '{ print (length($0) == 3 ? substr($0,1,1) substr($0,1,1) substr($0,2,1) substr($0,2,1) substr($0,3,1) substr($0,3,1) : $0) }' |
    sort -u)
  used=$(sed 's/#.*//' "$style" | grep -oiE '\b[0-9a-f]{6}\b' | tr 'A-F' 'a-f' | sort -u)
  if [ -z "$used" ]; then
    bad "$name: no colour in $style, so the figure palette went unchecked"
    return
  fi
  stray=$(comm -23 <(echo "$used") <(echo "$declared") | tr '\n' ' ')
  cycle=$(grep -oE "cycler\('color', \[[^]]*\]" "$style" | grep -oE "[0-9a-f]{6}" | tr '\n' ' ')
  if [ -n "${stray// /}" ]; then
    bad "$name: $style paints with colours theme.css never declares: $stray"
  elif [ "$cycle" != "$wanted " ]; then
    bad "$name: the figure cycle is ${cycle:-none}, where this style is drawn in $wanted"
  else
    ok "$name: every colour a figure is drawn in is one theme.css declares ($(wc -l <<<"$used"))"
  fi
}

# Typst highlights a listing from its own theme unless given one, and brand/code.tmTheme is that
# theme. Its four foregrounds are authored in theme.css, so this reads them from there and asserts
# the PDF prints each in a mono face; an unexercised role would otherwise go unnoticed.
check_code_palette() {
  local name=$1 pdf=$2 role want printed missing=0
  printed=$(pdf_runs "$pdf" |
    awk -F'\t' '$2 ~ /Mono/ && $5 ~ /[^[:space:]]/ { print $3 }' | sort -u | tr '\n' ' ')
  if [ -z "${printed// /}" ]; then
    bad "$name: no mono text in the PDF, so the code palette went unchecked"
    return
  fi
  for role in keyword comment string number ink; do
    want=$(ark_colour "code-$role")
    if [ -z "$want" ]; then
      bad "$name: theme.css declares no --ark-code-$role, so the PDF has nothing to match"
      missing=1
    elif ! grep -qw -- "$want" <<<"$printed"; then
      bad "$name: no $role in the PDF at $want, which theme.css sets; it printed $printed"
      missing=1
    fi
  done
  [ "$missing" -eq 0 ] &&
    ok "$name: the listing prints its five code colours"
}

# Which tokens take the weight, not merely that a bold face got embedded. highlight.js scopes a
# name only where it is defined and leaves a call site unscoped, while Typst's grammar scopes the
# call site too, so the PDF can carry weight the site cannot; see docs/known-gaps.md.
check_code_weight() {
  local name=$1 pdf=$2 verdict bold
  shift 2
  # pdftohtml reports both weights as family "FiraMono" and tells them apart only by the subset tag
  # it prefixes, so the tag of the bold face is what a run has to be matched against. One subset per
  # face is the assumption: a PDF splitting the bold mono over two would read the second as plain.
  bold=$(pdffonts "$pdf" 2>/dev/null | awk '$1 ~ /Mono-Bold$/ { sub(/\+.*/, "", $1); print $1; exit }')
  if [ -z "$bold" ]; then
    bad "$name: no bold mono face in the PDF, so a definition name carries no weight"
    return
  fi
  # An unscoped token shares a run with its neighbours, so a run is searched rather than matched
  verdict=$(pdf_runs "$pdf" | awk -F'\t' -v bold="$bold+" -v wants="$*" '
    $2 ~ /Mono/ { weight[++n] = (index($2, bold) == 1 ? "bold" : "plain"); text[n] = $5 }
    END {
      count = split(wants, want, " ")
      for (i = 1; i <= count; i++) {
        at = index(want[i], ":")
        kind = substr(want[i], 1, at - 1)
        token = substr(want[i], at + 1)
        got = ""
        for (r = 1; r <= n; r++) {
          if (index(text[r], token) && index(got, weight[r]) == 0) {
            got = got (got ? "/" : "") weight[r]
          }
        }
        if (got == "") print "absent", kind, token
        else if (got != kind) print got, kind, token
      }
    }')
  if [ -n "$verdict" ]; then
    bad "$name: the listing gives the wrong weight to a token, want kind and got:"
    head -5 <<<"$verdict"
  else
    ok "$name: weight falls on the definitions and the builtins, the tokens the site can mark too ($#)"
  fi
}

check_proof_style() {
  local name=$1 pdf=$2 title=$3 want=$4 verdict
  # The face of the statement against the face of its own title run, at the same size: a plain-style
  # kind switches to the italic and a definition-style kind stays in the body face
  verdict=$(pdf_runs "$pdf" | awk -F'\t' -v mark="($title)." '
    { fid[++n] = $1; size[n] = $4; text[n] = $5 }
    END {
      for (i = 1; i <= n; i++) {
        if (!index(text[i], mark)) continue
        for (j = i + 1; j <= n; j++) {
          if (text[j] ~ /[^[:space:]]/ && size[j] == size[i]) {
            print (fid[j] == fid[i] ? "same" : "differs")
            exit
          }
        }
        print "nothing follows"
        exit
      }
      print "absent"
    }')
  case "$verdict:$want" in
    differs:italic) ok "$name: the $title statement is set in a face of its own, as a plain-style kind is" ;;
    same:upright) ok "$name: the $title statement is set in the body face, as a definition-style kind is" ;;
    absent:*) bad "$name: no '($title).' run in the PDF, so its proof style went unchecked" ;;
    *) bad "$name: the $title statement came out $verdict where $want was expected" ;;
  esac
}

# Before asking which file serves a weight, ask whether the family is there at all. A missing one
# is not a tie: Typst falls back to a bundled face, and the text rewraps.
check_family() {
  local name=$1 listing=$2 family=$3
  if grep -qxF "$family" <<<"$listing"; then
    ok "$name: Typst finds $family"
  else
    bad "$name: Typst does not find $family, so the build falls back to a bundled face"
  fi
}

# Counting family names proves nothing: a machine carrying the whole Fira family reports one name
# over twenty files. What decides a build is how many files offer the weight being asked for, since
# two offering the same one leaves the choice to whichever the machine reached first.
check_weight_files() {
  local name=$1 variants=$2 family=$3 style=$4 weight=$5 n
  n=$(awk -v fam="$family" -v want="Style: $style, Weight: $weight," '
    /^[A-Za-z]/ { infam = ($0 == fam) }
    infam && index($0, want) { n++ }
    END { print n + 0 }' <<<"$variants")
  if [ "$n" -eq 1 ]; then
    ok "$name: one file offers $family $style $weight"
  else
    bad "$name: $n files offer $family $style $weight, so the build picks by discovery order"
  fi
}

# A weight that no installed file carries sits between two that do, and Typst breaks that tie by
# the order it found the files in, which is the filesystem's. Reading the embedded fonts catches
# that re-resolution, which otherwise surfaces as an unexplained text diff.
check_font() {
  local name=$1 pdf=$2 font=$3
  # Fed rather than piped, as everywhere `grep -q` ends a pipeline here: it leaves on its first
  # match, and under pipefail a producer still writing then fails the whole condition
  if grep -qx "$font" < <(pdffonts "$pdf" 2>/dev/null | awk 'NR>2 { print $1 }' | sed 's/^[A-Z]*+//'); then
    ok "$name: the PDF embeds $font"
  else
    bad "$name: $font is not embedded in the PDF, so a weight resolved to another file"
  fi
}

# The tracked PDF must be what the current sources produce, and what it produces is pages, so the
# pages are what gets compared. Text alone misses a weight or a colour that changed; bytes alone
# over-reach, since a subset tag and an XMP instance id can differ between two identical renders.
check_tracked() {
  local name=$1 fresh=$2 committed=$3
  # Every comparison below reports a match on two absent files: they extract the same empty text,
  # cmp calls two empty ones identical, and a page walk over no pages counts no differing pixels.
  # A git show that wrote nothing is how $committed arrives empty.
  if [ ! -s "$fresh" ] || [ ! -s "$committed" ]; then
    bad "$name: $fresh or $committed is missing or empty, so the tracked PDF went unchecked"
    return
  fi
  if ! diff <(pdftotext -layout "$committed" - 2>/dev/null) <(pdftotext -layout "$fresh" - 2>/dev/null) >/dev/null; then
    bad "$name: the tracked PDF's text differs from the fresh build; commit the rebuilt file:"
    diff <(pdftotext -layout "$committed" - 2>/dev/null) <(pdftotext -layout "$fresh" - 2>/dev/null) | head -20
    return
  fi
  if cmp -s "$committed" "$fresh"; then
    ok "$name: the tracked PDF is byte for byte what the sources produce"
    return
  fi
  # The finer pixels of the two callers: this one guards the artifact a clone gets without building
  if ! render_pixel_diff tracked "$fresh" "$committed" 150; then
    bad "$name: the tracked PDF is unchecked, $RENDER_RAW"
    return
  fi
  if [ "$RENDER_PIXELS" -eq 0 ]; then
    ok "$name: the tracked PDF renders identically to the fresh build ($RENDER_PAGES pages, bytes differ)"
  else
    bad "$name: the tracked PDF renders differently from the fresh build ($RENDER_PIXELS pixels); commit the rebuilt file"
  fi
}

# The bundle is what another repository loads over the network, and the site here builds from the
# source file instead, so the bundle can fall behind without anything failing. Every dependency it
# inlines is pinned exactly, which is what lets this compare bytes.
check_bundle() {
  local name=$1 bundle=$2 fresh
  fresh=$(mktemp)
  if ! (cd "$ROOT" && npx --no-install esbuild plugins/fira-math.mjs --bundle --format=esm \
    --platform=node --outfile="$fresh" --allow-overwrite) >/dev/null 2>&1; then
    bad "$name: esbuild did not run, so the published bundle went unchecked"
    rm -f "$fresh"
    return
  fi
  if cmp -s "$bundle" "$fresh"; then
    ok "$name: the committed bundle is what the plugin source produces"
  else
    bad "$name: $bundle differs from a fresh build, so the published plugin is stale"
  fi
  rm -f "$fresh"
}

# The fira-math plugin reads a page's own macros from its source file. A part's tree holds the
# page's path with a fragment, paper.md#parts.abstract, and a page may open with no frontmatter at
# all. Neither may cost a warning, which a paper with several parts prints once per part.
check_plugin_pages() {
  local name=$1 plugin=$2 dir said
  dir=$(mktemp -d)
  printf 'version: 1\nproject:\n  title: Fixture\n' >"$dir/myst.yml"
  printf '(sec-label)=\n# Heading\n\nText.\n' >"$dir/bare.md"
  printf -- '---\ntitle: A page\n---\n\nText.\n' >"$dir/page.md"
  said=$(cd "$ROOT" && node --input-type=module -e '
    const { default: plugin } = await import(process.argv[1]);
    const run = plugin.transforms[0].plugin({}, { selectAll: () => [] });
    const said = [];
    for (const path of process.argv.slice(2)) {
      run({ type: "root", children: [] }, { path, message: (text) => said.push(text) });
    }
    console.log(said.join(" | "));
  ' "$plugin" "$dir/page.md#parts.abstract" "$dir/bare.md" 2>&1)
  local status=$?
  rm -rf "$dir"
  if [ "$status" -ne 0 ]; then
    bad "$name: node could not run $(basename "$plugin"), so its page handling went unchecked: $said"
  elif [ -n "$said" ]; then
    bad "$name: $(basename "$plugin") warned on a part's page or a page with no frontmatter: $said"
  else
    ok "$name: $(basename "$plugin") reads a part's page and a page with no frontmatter quietly"
  fi
}

# A raw LaTeX table with every command plugins/latex-layout.mjs strips, under FENCE (`{latex}`,
# or `{raw} latex` as the self-test's seed): no MyST error, the commands kept in the LaTeX export,
# and each section row alone on its line in the Typst PDF (README, "Raw LaTeX tables").
check_latex_layout() {
  local name=$1 fence=$2 dir errors text
  dir=$(mktemp -d)
  printf 'version: 1\nproject:\n  title: Fixture\n  plugins:\n    - %s\n' \
    "$ROOT/plugins/latex-layout.mjs" >"$dir/myst.yml"
  {
    printf -- '---\ntitle: Raw LaTeX table\nauthors:\n  - name: A Person\nexports:\n'
    printf '  - format: tex\n    template: null\n    output: page.tex\n'
    printf '  - format: typst\n    template: %s\n    output: page.pdf\n---\n\n' "$ROOT"
    printf '```%s\n' "$fence"
    printf '%s\n' '\begin{table}[htbp]' '\caption{Fixture.}' '\label{tbl-fixture}' \
      '\setlength{\tabcolsep}{4pt}' '\begin{tabular}{@{}ll@{}}' '\toprule' 'Symbol & Meaning \\' \
      '\midrule' '\multicolumn{2}{@{}l}{\itshape Firstgroup} \\' \
      '{\raggedright a\par} & Firstmeaning \\' '\addlinespace' \
      '\multicolumn{2}{@{}l}{\itshape Secondgroup} \\' 'b & Secondmeaning \\' '\bottomrule' \
      '\end{tabular}' '\end{table}' '```'
  } >"$dir/page.md"
  (cd "$dir" && myst build page.md --tex --typst) >"$dir/build.log" 2>&1
  if require_file "$name" "$dir/page.tex" "the LaTeX export of the raw table" &&
    require_file "$name" "$dir/page.pdf" "the Typst export of the raw table"; then
    errors=$(grep -acF '⛔' "$dir/build.log")
    if [ "$errors" -eq 0 ]; then
      ok "$name: MyST parses the raw table's layout commands without an error"
    else
      bad "$name: MyST raised $errors errors parsing the raw table:"
      grep -aF '⛔' "$dir/build.log" | head -3
    fi
    if grep -qF '\setlength{\tabcolsep}{4pt}' "$dir/page.tex" &&
      grep -qF '\addlinespace' "$dir/page.tex"; then
      ok "$name: the LaTeX export keeps the raw table's layout commands as written"
    else
      bad "$name: the LaTeX export lost \\setlength or \\addlinespace from the raw table"
    fi
    text=$(pdftotext -layout "$dir/page.pdf" - 2>/dev/null)
    if grep -qE '^\s*Firstgroup\s*$' <<<"$text" && grep -qE '^\s*Secondgroup\s*$' <<<"$text"; then
      ok "$name: each section row of the raw table spans both columns in the Typst PDF"
    else
      bad "$name: a section row of the raw table shares its line in the Typst PDF:"
      grep -E 'group' <<<"$text" | head -2
    fi
  fi
  rm -rf "$dir"
}

# No build step runs scripts/gen-banner.py, so an edit to it or to scripts/curves-crop.svg leaves
# banner.svg, favicon.svg and the favicon.png rasterised from it standing, with every other check
# here still passing. The svgs compare as bytes; the png as pixels, which every rasteriser agrees on.

# Fills BRAND_CACHE with the svgs the tracked curves produce, on the first call that needs them.
brand_reference() {
  [ -s "$BRAND_CACHE/banner.svg" ] && [ -s "$BRAND_CACHE/favicon.svg" ] && return 0
  # gen-banner.py declares its own dependencies inline, so uv resolves them and this names none
  command -v uv >/dev/null 2>&1 || return 1
  (cd "$ROOT" && uv run --no-project scripts/gen-banner.py scripts/curves-crop.svg \
    "$BRAND_CACHE/") >/dev/null 2>&1 || return 1
  [ -s "$BRAND_CACHE/banner.svg" ] && [ -s "$BRAND_CACHE/favicon.svg" ]
}

check_brand() {
  local name=$1 dir=$2 scratch asset comparable
  if ! brand_reference; then
    bad "$name: gen-banner.py did not run, so the generated assets went unchecked"
    return
  fi
  scratch=$(mktemp -d)
  for asset in banner favicon; do
    if cmp -s "$dir/$asset.svg" "$BRAND_CACHE/$asset.svg"; then
      ok "$name: the tracked $asset.svg is what the curves and the generator produce"
    else
      bad "$name: $asset.svg differs from a fresh run of gen-banner.py; commit the regenerated file"
    fi
  done
  if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert "$dir/favicon.svg" -o "$scratch/favicon.png" 2>/dev/null
  elif command -v inkscape >/dev/null 2>&1; then
    inkscape "$dir/favicon.svg" --export-type=png \
      --export-filename="$scratch/favicon.png" >/dev/null 2>&1
  else
    bad "$name: no rsvg-convert or inkscape, so favicon.png went unchecked against its svg"
    rm -rf "$scratch"
    return
  fi
  if [ ! -s "$scratch/favicon.png" ]; then
    bad "$name: rasterising favicon.svg wrote nothing, so favicon.png went unchecked"
    rm -rf "$scratch"
    return
  fi
  # Two images of different sizes reach ae_pixels as an unparseable count rather than a difference
  ae_pixels "$dir/favicon.png" "$scratch/favicon.png"
  comparable=$?
  rm -rf "$scratch"
  if [ "$comparable" -ne 0 ]; then
    bad "$name: favicon.png could not be compared with its svg, so it is unchecked: $AE_RAW"
  elif [ "$AE_COUNT" -eq 0 ]; then
    ok "$name: the tracked favicon.png renders identically to favicon.svg"
  else
    bad "$name: favicon.png differs from favicon.svg by $AE_COUNT pixels; re-export it"
  fi
}

# Nothing in a build here reads template.yml's files: list, so a module this repository imports but
# never lists builds clean from the working tree and fails only in a consumer's checkout, where MyST
# copies what the list names and nothing else. This walks the imports out from the entry instead.
check_template_files() {
  local name=$1 root=$2 listed dep abs f missing=0 extra
  local -a queue=(template.typ)
  local seen="" needed=""
  listed=$(awk '/^files:/ { on = 1; next } on && /^[a-z]/ { exit } on && /^  - / { print $2 }' \
    "$root/template.yml")
  if [ -z "$listed" ]; then
    bad "$name: found no files: list in template.yml, so this check proved nothing"
    return
  fi
  while [ ${#queue[@]} -gt 0 ]; do
    f=${queue[0]}
    queue=("${queue[@]:1}")
    case " $seen " in *" $f "*) continue ;; esac
    seen="$seen $f"
    needed="$needed$f"$'\n'
    while IFS= read -r dep; do
      [ -n "$dep" ] || continue
      # Each path is written relative to the file that names it, which is how it resolves in the
      # build directory too, so -m resolves it back to a repository-relative name here
      abs=$(realpath -m --relative-to="$root" "$root/$(dirname "$f")/$dep")
      needed="$needed$abs"$'\n'
      case "$abs" in *.typ) queue+=("$abs") ;; esac
    # Three ways a typst file names another: an import, an image, and the syntax theme a raw block
    # is highlighted from. A fourth would go unlisted here and unnoticed until a consumer's build.
    # Each match holds one quoted path, which the sed then takes out of whichever form it came in.
    done < <(grep -ohE '#import "[^@"]+"|image\("[^"]+"\)|theme: "[^"]+"' "$root/$f" 2>/dev/null |
      sed -E 's/.*"([^"]+)".*/\1/')
  done
  while IFS= read -r dep; do
    [ -n "$dep" ] || continue
    grep -qxF "$dep" <<<"$listed" || { bad "$name: template.yml does not list $dep, which the template imports"; missing=1; }
  done < <(sort -u <<<"$needed")
  extra=$(comm -23 <(sort -u <<<"$listed") <(sort -u <<<"$needed") | tr '\n' ' ')
  if [ "$missing" -eq 0 ] && [ -n "${extra// /}" ]; then
    bad "$name: template.yml lists what the template never reaches: $extra"
  elif [ "$missing" -eq 0 ]; then
    ok "$name: template.yml lists every file the template imports ($(sort -u <<<"$needed" | grep -c .))"
  fi
}

# grep exits 2 on a file that is not there, which every caller reads as no match and so as good
# news. The checks below take a SERVED stylesheet, which a build that rendered its pages can still
# fail to copy, so each one asks before reading.
require_file() {
  local name=$1 path=$2 what=$3
  [ -s "$path" ] && return 0
  bad "$name: $path is missing or empty, so $what went unchecked"
  return 1
}

# One walk of a stylesheet, comments stripped and a rule per line as its selector list, a tab, and
# its body. The checks that read rules take a column each, so neither carries a tokenizer of its
# own. Newlines inside either half collapse to spaces, since a line here is one rule.
css_rules() {
  perl -0777 -ne 's{/\*.*?\*/}{}gs;
    while (/([^{}]*)\{([^{}]*)\}/g) {
      my ($sel, $body) = ($1, $2);
      for ($sel, $body) { s/\s+/ /g; s/^ //; s/ $//; }
      print "$sel\t$body\n";
    }' "$1"
}

# A class is styled only when its own block declares something (the third argument, or anything)
# and its name ends where the selector does: `.ark-hero-image`, an empty `.ark-section { }` and a
# name in a comment each passed once. Fed, never piped: pipefail reads grep -q's SIGPIPE as absent.
css_declares() {
  grep -qP "^[^\t]*\.\Q$2\E(?![\w-])[^\t]*\t[^\t]*${3:-[a-z-]\s*:\s*[^;\s]}" < <(css_rules "$1")
}

# The page carries a JSON copy of its own config, which repeats every class name, so a class the
# markup stopped writing is still in the file. Drop the scripts, then match the whole token inside
# a class attribute rather than anywhere on the line.
page_uses_class() {
  local html=$1 cls=$2
  CLS=$cls perl -0777 -ne 'my $c = $ENV{CLS};
    s{<script\b.*?</script>}{}gs;
    exit !/class="([^"]* )?\Q$c\E( [^"]*)?"/' "$html" 2>/dev/null
}

# A leading slash means the site root, not the stylesheet's directory. Skipping that branch left
# --ark-hero-image: url("/banner.svg") unchecked on a landing that never served the file, so both
# readers of a url() resolve it here rather than each keeping a copy of the rule.
resolve_css_url() {
  local dir=$1 sheet=$2 url=$3 target
  case "$url" in
    /*) target="$dir/${url#/}" ;;
    *) target="$(dirname "$sheet")/$url" ;;
  esac
  printf '%s\n' "${target%%[?#]*}"
}

# A stylesheet naming a file the site does not serve fails silently: the browser drops that face
# and paints the next one down. Temml's own sheet asks for a script-capital woff2 by name, which is
# how this repository shipped a dangling reference until a consumer building from it noticed.
check_css_urls() {
  local name=$1 dir=$2 sheet url target missing=0 seen=0
  while IFS= read -r sheet; do
    while IFS= read -r url; do
      [ -n "$url" ] || continue
      # A fragment is an id in the same document, and %23 is how one reads inside a data URI
      case "$url" in data:*|http:*|https:*|'#'*|%23*) continue ;; esac
      seen=$((seen + 1))
      target=$(resolve_css_url "$dir" "$sheet" "$url")
      [ -f "$target" ] || { bad "$name: $sheet asks for $url, which the site does not serve"; missing=1; }
      # A data URI carries its own url() inside it, so drop those before looking for real ones
    done < <(sed -E 's/url\("data:[^"]*"\)//g; s/url\(data:[^)]*\)//g' "$sheet" |
      sed -nE "s/.*url\((['\"]?)([^'\")]+)\1\).*/\2/p")
  done < <(find "$dir" -name 'myst-theme.css' -o -path '*/fonts/*.css' 2>/dev/null)
  if [ "$missing" -eq 0 ] && [ "$seen" -gt 0 ]; then
    ok "$name: every url() in the served stylesheets resolves ($seen references)"
  elif [ "$seen" -eq 0 ]; then
    bad "$name: no url() found in any stylesheet under $dir, so this check proved nothing"
  fi
}

# The check above resolves against the build root, where a leading slash and a relative path are the
# same file. A consumer on GitHub Pages serves under /<repo>/, where the slash means the server root
# instead and the asset 404s: that is what left DemARK's hero flat while every check here passed.
check_css_root_urls() {
  local name=$1 dir=$2 sheet rooted="" seen=0
  while IFS= read -r sheet; do
    [ -n "$sheet" ] || continue
    seen=$((seen + 1))
    rooted="$rooted$(sed -E 's/url\("data:[^"]*"\)//g; s/url\(data:[^)]*\)//g' "$sheet" |
      sed -nE "s@.*url\((['\"]?)(/[^'\")]+)\1\).*@\2@p")"
  done < <(find "$dir" -name 'myst-theme.css' -o -path '*/fonts/*.css' 2>/dev/null)
  if [ "$seen" -eq 0 ]; then
    bad "$name: no stylesheet under $dir to read, so this check proved nothing"
  elif [ -n "$rooted" ]; then
    bad "$name: served CSS points at the server root, which 404s under a base path: $(tr '\n' ' ' <<<"$rooted")"
  else
    ok "$name: every url() in the served stylesheets is relative, so a base path still resolves them"
  fi
}

# On a phone the menu button opens the primary sidebar, and that drawer is the same element as the
# desktop rail: `hide_toc` takes it out of the page at every width, so a landing that sets it opens
# the drawer on nothing. Hiding the rail is a stylesheet job, which is what this asserts is left to.
check_drawer_nav() {
  local name=$1 dir=$2 page rc missing="" linkless="" seen=0
  for page in "$dir"/index.html "$dir"/*/index.html; do
    [ -f "$page" ] || continue
    seen=$((seen + 1))
    perl -0777 -ne 'm{myst-primary-sidebar-toc(.*?)</nav>}s or exit 1; exit($1 =~ /<a[ >]/ ? 0 : 2)' "$page"
    rc=$?
    case $rc in
      1) missing="$missing $(basename "$(dirname "$page")")" ;;
      2) linkless="$linkless $(basename "$(dirname "$page")")" ;;
    esac
  done
  if [ "$seen" -eq 0 ]; then
    bad "$name: no built page under $dir, so this check proved nothing"
  elif [ -n "$missing" ]; then
    bad "$name: these pages ship no contents, so the menu button opens an empty drawer:$missing"
  elif [ -n "$linkless" ]; then
    bad "$name: the contents on these pages hold no link, so the drawer opens on nothing:$linkless"
  else
    ok "$name: every page ships the contents the menu button opens ($seen of them)"
  fi
}

# The landing branding is opt-in by class, which is why it needs its own check: the stylesheet can
# define .ark-hero and the page can stop asking for it, or the reverse, and every other check here
# still passes. Both ends of each class are asserted.
check_landing_classes() {
  local name=$1 dir=$2 css=$3 cls missing_html="" missing_css=""
  require_file "$name" "$css" "the landing classes" || return
  for cls in ark-hero ark-section ark-steps ark-ways; do
    page_uses_class "$dir/index.html" "$cls" || missing_html="$missing_html $cls"
    css_declares "$css" "$cls" || missing_css="$missing_css $cls"
  done
  if [ -z "$missing_html" ] && [ -z "$missing_css" ]; then
    ok "$name: the page and the stylesheet agree on all four landing classes"
  else
    bad "$name: absent from the page:${missing_html:- none}; absent from $css:${missing_css:- none}"
  fi
}

# A dropdown admonition or proof renders as `details`, every other one as `aside` (myst-theme,
# admonitions.tsx and proof.tsx). A selector qualified by the tag therefore brands nine kinds and
# silently misses the tenth, which is what theme.css did until 2026-09-19.
check_dropdown_tags() {
  local name=$1 dir=$2 css=$3 html
  html=$(cat "$dir"/index.html "$dir"/*/index.html 2>/dev/null)
  if ! grep -q '<details class="myst-admonition' <<<"$html"; then
    bad "$name: no dropdown admonition in the built pages, so the tag split goes untested"
    return
  fi
  require_file "$name" "$css" "the admonition tag split" || return
  if grep -qE '(^|[ ,])aside\.myst-(admonition|proof)' "$css"; then
    bad "$name: $css qualifies an admonition or proof with aside, which misses every dropdown"
  else
    ok "$name: admonition and proof rules reach both the aside and the details form"
  fi
}

# myst-theme 1.4.0 paints its chrome through --myst-color-* tokens, where 1.3.1 wrote Tailwind
# classes, so this census is over tokens. The kinds are left out, painted by per-kind rules that
# check_rule reads off the PDF alone; the site side of those goes unread, see docs/known-gaps.md.
check_token_coverage() {
  local name=$1 dir=$2 css=$3 painted declared missing kinds theme
  # The kinds are read out of the theme's own stylesheet rather than listed here, a kind being a
  # token carrying both a -bg and a -text beside it, so a tenth one upstream needs no edit
  # The 2.x themes serve it as _assets/root-*.css, and 1.x as build/_assets/app-*.css
  theme=$(find "$dir/_assets" "$dir/build/_assets" \( -name 'root-*.css' -o -name 'app-*.css' \) \
    2>/dev/null | head -1)
  kinds=$(grep -oE -- '--myst-color-[a-z0-9-]+[[:space:]]*:' "$theme" 2>/dev/null |
    sed -E 's/--myst-color-//; s/[[:space:]]*:$//' | sort -u |
    awk '{ seen[$0] = 1; order[NR] = $0 }
      END {
        for (i = 1; i <= NR; i++) {
          k = order[i]
          if (seen[k "-bg"] && seen[k "-text"]) out = out (out ? "|" : "") k
        }
        print out
      }')
  if [ -z "$kinds" ]; then
    bad "$name: no token family in the theme's own stylesheet under $dir, so the kinds it paints by rule are unknown"
    return
  fi
  # The theme names a class for its utility and its token, so bg-myst-bg-secondary paints through
  # --myst-color-bg-secondary; stripping the utility off the front leaves the token to look up
  painted=$(grep -ohE \
    '(bg|text|border|ring|outline|divide|placeholder|decoration|fill|stroke)-myst-[a-z0-9-]+' \
    "$dir"/index.html "$dir"/*/index.html 2>/dev/null |
    sed -E 's/^[a-z]+-myst-//' | grep -vE "^($kinds)(-|$)" | sort -u)
  if [ -z "$painted" ]; then
    bad "$name: the built pages paint through no --myst-color- token, so this check proved nothing"
    return
  fi
  require_file "$name" "$css" "the token overrides" || return
  declared=$(grep -oE -- '--myst-color-[a-z0-9-]+[[:space:]]*:' "$css" |
    sed -E 's/--myst-color-//; s/[[:space:]]*:$//' | sort -u)
  missing=$(comm -23 <(echo "$painted") <(echo "$declared") | tr '\n' ' ')
  if [ -n "${missing// /}" ]; then
    bad "$name: $css leaves the theme's own colour on: $missing"
  else
    ok "$name: every token the pages paint through is declared here ($(wc -l <<<"$painted") of them)"
  fi
}

# The theme paints some chrome with a bg-white utility rather than a token, where check_token_coverage
# is blind by construction: a white header bar and a white contents box passed a green suite. Every
# myst- element wearing one has to be named in theme.css, the only way this sheet reaches it.
check_white_chrome() {
  local name=$1 dir=$2 css=$3 wearing missing
  require_file "$name" "$css" "the chrome overrides" || return
  wearing=$(grep -ohE 'class="[^"]*\bbg-white(/[0-9]+)?\b[^"]*"' \
    "$dir"/index.html "$dir"/*/index.html 2>/dev/null |
    grep -oE 'myst-[a-z0-9-]+' | sort -u)
  # book-theme 1.4 moved these to myst-bg-translucent over --myst-color-bg, so a site on it has
  # none of them and the rules in theme.css are cover for a consumer whose cache holds 1.3
  if [ -z "$wearing" ]; then
    ok "$name: the theme paints no myst- chrome with a bg-white utility, so none is left white"
    return
  fi
  missing=$(while read -r class; do
    grep -qF ".$class" "$css" || echo "$class"
  done <<<"$wearing" | tr '\n' ' ')
  if [ -n "${missing// /}" ]; then
    bad "$name: these paint white and $css never names them: $missing"
  else
    ok "$name: every chrome surface the theme paints white is repainted here ($(wc -l <<<"$wearing") of them)"
  fi
}

# styles/button.css sets the label white over --myst-color-primary, so the fill has to keep coming
# from that token. The landing page carries a button outside the hero for this: one inside would sit
# on the banner field, where a theme colour reaching the fill would read as deliberate.
check_landing_button() {
  local name=$1 dir=$2
  # Split on the block wrapper and require a button in a block that is not the hero: the old guard
  # took any class holding the letters, which the two hero buttons and the nav's own
  # myst-top-nav-menu-button each satisfied. The page's JSON blob repeats every class, so it goes.
  if ! perl -0777 -ne '
      s{<script\b.*?</script>}{}gs;
      for my $block (split /myst-landing-block/) {
        next if $block =~ /ark-hero/;
        $found = 1 if $block =~ /class="([^"]* )?button( [^"]*)?"/;
      }
      exit !$found;
    ' "$dir/index.html" 2>/dev/null; then
    bad "$name: the landing page renders no button outside the hero, so the fill rule goes untested"
    return
  fi
  # The served stylesheet, never the source: a build that failed to copy theme.css would pass a
  # source read. This reaches the base fill alone; hover resolves against the theme's nested `&`,
  # which no read of the files can settle, so that state is checked by hand. See docs/known-gaps.
  if grep -q 'background-color: var(--myst-color-primary)' "$dir/myst-theme.css" 2>/dev/null; then
    ok "$name: the served stylesheet still fills .button from the brand token"
  else
    bad "$name: $dir/myst-theme.css no longer fills .button from --myst-color-primary"
  fi
}

# A block whose kind no renderer claims still builds: the theme prints its own "Invalid block"
# panel into the page and exits 0. article-theme claims none of these kinds at all, so a landing
# page built under the wrong theme comes out as plain headings and paragraphs.
check_landing() {
  local name=$1 dir=$2 blocks
  blocks=$(grep -o 'myst-landing-block' "$dir/index.html" 2>/dev/null | wc -l)
  if [ "$blocks" -ge 3 ] && ! grep -q 'Invalid block' "$dir/index.html" 2>/dev/null; then
    ok "$name: the landing page renders $blocks blocks, none of them invalid"
  else
    bad "$name: $blocks landing blocks under $dir, or one the theme rejected"
  fi
}

# The paper site and the landing site assert these two identically, so they share one definition.
# The `--` and the leading dashes are load bearing: a looser 'ark-blue' also matches a class name
# carrying the words, which passes a site whose palette never arrived.
check_theme_css_served() {
  local name=$1 dir=$2
  # The fixed name every page links, never build/theme-<hash>.css: mystmd re-emits each hash it has
  # ever built there, so five of the six under landing are stale and a find picks among them.
  if grep -q -- '--ark-blue' "$dir/myst-theme.css" 2>/dev/null; then
    ok "$name: the site serves theme.css"
  else
    bad "$name: $dir/myst-theme.css carries no palette, so the site is unstyled"
  fi
}

# theme.css carries no @layer and every override in it lands at the specificity it is overriding,
# so each one wins on source order alone. Move the injection point above the theme's own bundle and
# the whole palette goes inert with no rule here failing.
check_css_last() {
  local name=$1 dir=$2 last
  last=$(grep -oE '<link[^>]*rel="stylesheet"[^>]*>' "$dir/index.html" 2>/dev/null |
    grep -oE 'href="[^"]*"' | tail -1)
  if [ "$last" = 'href="/myst-theme.css"' ]; then
    ok "$name: /myst-theme.css is the last stylesheet the page links"
  else
    bad "$name: the last stylesheet the page links is ${last:-none}, so theme.css no longer wins ties on order"
  fi
}

# A token this stylesheet reads and never declares falls back to the theme's own colour, which is a
# quiet way to lose the palette: gut the :root block and the button fill goes back to the theme's
# blue under a white label, with every other rule here still passing.
check_tokens_defined() {
  local name=$1 sheet=$2 used declared missing
  used=$(grep -oE 'var\(--myst-color-[a-z-]+' "$sheet" 2>/dev/null | sed 's/^var(//' | sort -u)
  if [ -z "$used" ]; then
    bad "$name: $sheet reads no --myst-color- token, so this check proved nothing"
    return
  fi
  declared=$(grep -oE -- '--myst-color-[a-z-]+[[:space:]]*:' "$sheet" | sed 's/[[:space:]]*:$//' | sort -u)
  missing=$(comm -23 <(echo "$used") <(echo "$declared") | tr '\n' ' ')
  if [ -n "${missing// /}" ]; then
    bad "$name: $sheet reads tokens nothing in it declares: $missing"
  else
    ok "$name: every --myst-color- token the stylesheet reads is declared in it ($(wc -l <<<"$used"))"
  fi
}

# Abstract, Key Points and Summary stack as one row of blue labels, but the summary's is drawn by a
# pseudo-element, which cannot inherit a size from the heading it stands in for. Authored twice, it
# drifted 1.6px from its two neighbours, so the size has to reach all three from one place.
check_fm_label_size() {
  local name=$1 sheet=$2 sizes rules
  require_file "$name" "$sheet" "the front matter label size" || return
  rules=$(css_rules "$sheet" 2>/dev/null |
    awk -F'\t' '$1 ~ /myst-abstract-title|h2#summary/ && match($2, /font-size: *[^;]+/) {
      size = substr($2, RSTART, RLENGTH)
      sub(/^font-size: */, "", size)
      sub(/ +$/, "", size)
      print size
    }' | grep -v '^0$')
  sizes=$(sort -u <<<"$rules" | grep . )
  if [ "$(grep -c . <<<"$rules")" -lt 3 ]; then
    bad "$name: fewer than three front matter labels take a size in $sheet, so one of them is unset"
  elif [ "$(wc -l <<<"$sizes")" -ne 1 ]; then
    bad "$name: the front matter labels are sized from $(wc -l <<<"$sizes") values: $(tr '\n' ' ' <<<"$sizes")"
  elif [[ $sizes != var\(* ]]; then
    bad "$name: the front matter labels each name the literal $sizes, so one can be changed alone"
  else
    ok "$name: Abstract, Key Points and Summary take one label size, from $sizes"
  fi
}

# The faces are built rather than tracked, so a site can be published complete in every other way
# and still fall back to the system sans, which no page of it would report

# A weight with no @font-face of its own resolves to the nearest one that has a file, so the sheet
# can ask for 600 and a reader see 700 with nothing said. Counting faces never catches that: it
# reads what the sheet serves, never what it asks for.
check_weights_served() {
  local name=$1 sheet=$2 defined requested w missing=0
  require_file "$name" "$sheet" "the weights the sheet asks for" || return
  # One pass, reading the value after the property rather than every digit on the line, which took
  # the 2 out of an h2 selector, and numeric weights only, since the sheet writes no `bold`. The
  # weight goes into a variable: a gsub over $0 left the /}/ test on stripped digits, never closing.
  local tagged
  tagged=$(awk '/@font-face/ { f = 1 }
    /font-weight:[[:space:]]*[0-9]/ {
      w = $0; sub(/.*font-weight:[[:space:]]*/, "", w); sub(/[^0-9].*/, "", w)
      print (f ? "def" : "req"), w
    }
    /}/ { f = 0 }' "$sheet" | sort -u)
  defined=$(sed -n 's/^def //p' <<<"$tagged")
  requested=$(sed -n 's/^req //p' <<<"$tagged")
  if [ -z "$requested" ]; then
    bad "$name: found no font-weight outside an @font-face, so this check proved nothing"
    return
  fi
  for w in $requested; do
    grep -qxF "$w" <<<"$defined" ||
      { bad "$name: the sheet asks for font-weight $w and serves no face at it, so a reader gets the nearest weight that has a file"; missing=1; }
  done
  [ "$missing" -eq 0 ] &&
    ok "$name: every weight the sheet asks for has a face it serves ($(grep -c . <<<"$requested"))"
}

check_faces_served() {
  local name=$1 dir=$2 sheet="$2/myst-theme.css" url n=0
  # Only a face the served sheet names, at a path the site serves, reaches a reader. Counting woff2
  # anywhere under the build counted the template's own cache copies too, so a landing serving none
  # of them to its pages still cleared four.
  while IFS= read -r url; do
    [ -f "$(resolve_css_url "$dir" "$sheet" "$url")" ] && n=$((n + 1))
  done < <(sed -nE "s@.*url\((['\"]?)([^'\")]*FiraSans-[^'\")]*\.woff2)\1\).*@\2@p" "$sheet" 2>/dev/null |
    sort -u)
  if [ "$n" -ge 4 ]; then
    ok "$name: the served stylesheet names $n Fira Sans faces the site serves"
  else
    bad "$name: $sheet names only $n served FiraSans woff2, so readers get the system sans"
  fi
}

# The plugin is the only thing putting MathML on the page. Were it to stop loading the build would
# still succeed and every equation would come back in KaTeX's Computer Modern, which is legible
# enough that nothing else here would notice. Both sites carry equations, so both are read.
check_mathml() {
  local name=$1 dir=$2 html
  html=$(cat "$dir"/index.html "$dir"/*/index.html 2>/dev/null)
  if grep -q '<math' <<<"$html" && ! grep -q 'class="katex-html"' <<<"$html"; then
    ok "$name: the equations reach the page as MathML, which is what can take Fira Math"
  else
    bad "$name: no <math> under $dir, or KaTeX markup still present, so equations are not in Fira Math"
  fi
}

# The Elsevier template's two raw LaTeX parts, as examples/site-only.md carries them. Each has to
# reach the page in the class part-wrapper writes, and the served sheet has to hide it, or a paper
# written for both shows raw LaTeX as body text.
check_elsevier_parts() {
  local name=$1 dir=$2 page="$2/site-only/index.html" cls
  require_file "$name" "$page" "the Elsevier parts" || return
  for cls in graphical-abstract biography; do
    if page_uses_class "$page" "ark-part-$cls"; then
      ok "$name: the $cls part reaches the page as ark-part-$cls"
    else
      bad "$name: no ark-part-$cls on the site-only page, so theme.css cannot reach that part"
    fi
    if css_declares "$dir/myst-theme.css" "ark-part-$cls" 'display:\s*none'; then
      ok "$name: the served sheet hides the $cls part"
    else
      bad "$name: the served sheet does not hide the $cls part, so its raw LaTeX shows as text"
    fi
  done
}

# The site half is an artifact too: the stylesheet and the banner must reach the built site, and
# the two themes must keep writing the classes the stylesheet reaches the paper through. A theme
# that renamed them would serve the stylesheet and ignore it.
check_site() {
  local name=$1 dir=$2 banner html
  check_theme_css_served "$name" "$dir"
  banner=$(find "$dir" -name 'banner-*.svg' 2>/dev/null | head -1)
  if [ -n "$banner" ] && grep -q 'fbaf3f' "$banner"; then
    ok "$name: the site serves banner.svg"
  else
    bad "$name: no banner-*.svg under $dir, so the paper has no banner"
  fi
  # Both banner rules in theme.css stretch the artwork to its box, which only reaches the corners
  # while the file declines to preserve its ratio. Restore the default and the fan quietly
  # letterboxes into a strip instead, which no colour or geometry check here would notice.
  if [ -n "$banner" ] && grep -q 'preserveAspectRatio="none"' "$banner"; then
    ok "$name: the banner still stretches to its box"
  else
    bad "$name: the served banner preserves its ratio, so the fan will letterbox rather than fill"
  fi
  # The night lockup is a separate file, so a site can serve the day one and still go dark-blind
  if [ -n "$(find "$dir" -name 'logo-dark-*.png' 2>/dev/null)" ]; then
    ok "$name: the site serves the night logo"
  else
    bad "$name: no logo-dark-*.png under $dir, so the wordmark vanishes at night"
  fi
  if [ -s "$dir/favicon.ico" ]; then
    ok "$name: the site serves the favicon"
  else
    bad "$name: no favicon.ico under $dir, so the tab carries MyST's own mark"
  fi
  html=$(cat "$dir"/index.html "$dir"/*/index.html 2>/dev/null)
  # The class list must hold "article" as a whole token, which "article-grid" alone does not give
  if grep -qE 'class="([^"]* )?article( [^"]*)?"' < <(grep -oE '<article[^>]*>' <<<"$html"); then
    ok "$name: the paper carries the class the stylesheet styles"
  else
    bad "$name: no <article class=\"... article ...\"> under $dir, so every article.article rule is inert"
  fi
  check_faces_served "$name" "$dir"
  check_weights_served "$name" "$dir/myst-theme.css"
  # Fira Math and Temml's stylesheet travel together: the font is what a browser lays the symbols
  # out from, the stylesheet is what draws the parts of MathML that Chromium leaves undrawn
  if [ -n "$(find "$dir" -name 'FiraMath-Regular*.woff2' 2>/dev/null)" ] &&
    [ -n "$(find "$dir" -name 'temml*.css' 2>/dev/null)" ]; then
    ok "$name: the site serves the math face and the stylesheet that completes it"
  else
    bad "$name: no FiraMath woff2 or no temml css under $dir, so equations fall back to a system math font"
  fi
  check_mathml "$name" "$dir"
  # article-theme takes its downloads from the project, not from the paper's frontmatter, so a
  # paper that lists them still reaches a reader with no way to the PDF unless the project does too
  if [ -n "$(find "$dir" -name 'paper-*.pdf' 2>/dev/null)" ]; then
    ok "$name: the site serves the paper as a download"
  else
    bad "$name: no paper-*.pdf under $dir, so a reader of the site cannot reach the PDF"
  fi
  # The softer page reaches every surface through one token, the theme deriving its translucent
  # header and outline panel from the same one. Two ends, reported apart: a theme that stopped
  # reading the token, and a sheet that stopped setting it, are different repairs.
  if ! grep -qE 'class="[^"]*bg-myst-bg' <<<"$html"; then
    bad "$name: no bg-myst-bg class under $dir, so the token the page is softened through is unread"
  elif ! grep -q -- '--myst-color-bg:' "$dir/myst-theme.css" 2>/dev/null; then
    bad "$name: the sheet served under $dir sets no --myst-color-bg, so the theme's whites stand"
  else
    ok "$name: the page and its derived surfaces are painted through --myst-color-bg"
  fi
  # theme.css relabels the summary part by hanging on an id the theme writes. A rename upstream
  # would leave the rule inert and the site back to "Plain Language Summary", with nothing said.
  if grep -q 'id="summary"' <<<"$html"; then
    ok "$name: the summary part still carries the id theme.css relabels it through"
  else
    bad "$name: no id=\"summary\" under $dir, so the site says Plain Language Summary again"
  fi
  # theme.css labels the declaration part through the class plugins/part-wrapper.mjs writes, the
  # part having no backmatter slot of its own. A plugin that stopped loading would drop the label
  # silently, and the paragraph would read as the last paragraph of the paper.
  if grep -q 'ark-part-declaration' <<<"$html"; then
    ok "$name: the declaration part still carries the class theme.css labels it through"
  else
    bad "$name: no ark-part-declaration under $dir, so the declarations show unlabelled"
  fi
  # The label and the body share one grid, and every paragraph of the part is a child of it. When
  # they were flex items instead, a second paragraph became a second column touching the first, and
  # each column read correctly alone, which hid it. The example keeps two so the shape ships.
  if grep -qP '<div class="ark-part-declaration"><p>[^<]*</p><p>' <<<"$html"; then
    ok "$name: the declaration part still carries the two paragraphs its layout is sized for"
  else
    bad "$name: the declaration part under $dir holds one paragraph, so the multi-paragraph layout is untested"
  fi
  check_elsevier_parts "$name" "$dir"
  # A definition list and a quotation are styled off the bare element, so the rules go inert the
  # moment the theme wraps either in something else, and the site drifts from the PDF unannounced
  if grep -q '<dt' <<<"$html" && grep -q '<blockquote' <<<"$html"; then
    ok "$name: the term and the quotation still reach the page as the elements theme.css styles"
  else
    bad "$name: no bare <dt> or <blockquote> under $dir, so those rules are inert and the site drifts from the PDF"
  fi
  check_css_urls "$name" "$dir"
  check_css_root_urls "$name" "$dir"
  if grep -qE 'myst-fm-parts|id="skip-to-article"' <<<"$html"; then
    ok "$name: the front matter carries the anchor the four-colour rule hangs on"
  else
    bad "$name: neither myst-fm-parts nor skip-to-article under $dir, so the four-colour rule is missing"
  fi
}

# The header holds one link and it stays on this site. logo_url sends the whole lockup off site,
# logo_text prints the name beside a wordmark that already carries it, and a nav entry naming
# Econ-ARK is the third copy of it; the fallback wording is the span theme.css hides.
check_home_link() {
  local name=$1 dir=$2 link nav
  link=$(perl -0777 -ne 'print $1 if /(<a class="myst-home-link.*?<\/a>)/s' "$dir/index.html" 2>/dev/null)
  nav=$(perl -0777 -ne 'print $1 if /myst-top-nav-bar(.*?)<\/nav>/s' "$dir/index.html" 2>/dev/null)
  if [ -z "$link" ] || [ -z "$nav" ]; then
    bad "$name: no myst-home-link or no myst-top-nav-bar under $dir, so the header goes unread"
  elif grep -qE 'href="[a-z]+:' <<<"$link"; then
    bad "$name: the header's logo leaves the site, $(grep -oE 'href="[^"]*"' <<<"$link" | head -1)"
  elif grep -q 'econ-ark\.org' <<<"$nav"; then
    bad "$name: the header links econ-ark.org again beside a wordmark that already says it"
  elif ! grep -q 'sr-only">Made with MyST' <<<"$link"; then
    bad "$name: the theme's fallback wording is not the span theme.css hides, so the header carries it"
  else
    ok "$name: the header holds one link, to this site, with no second name beside the wordmark"
  fi
}

# book-theme prints its own badge in the sidebar unless the site supplies a primary_sidebar_footer
# part, and no option hides it. What theme.css sizes is a link holding the favicon and the words,
# so each of those three is read here; the landing suppresses the footer and is not checked.
check_sidebar_footer() {
  local name=$1 dir=$2 lockup
  lockup=$(perl -0777 -ne 'print $1 if /article footer myst-primary-sidebar-footer"(.*?)<\/a>/s' \
    "$dir/index.html" 2>/dev/null)
  if grep -q 'myst-made-with-myst' "$dir/index.html" 2>/dev/null; then
    bad "$name: the sidebar carries MyST's own badge, so the primary_sidebar_footer part went unread"
  elif [ -z "$lockup" ]; then
    bad "$name: no myst-primary-sidebar-footer link under $dir, so its five rules paint nothing"
  elif ! grep -q 'Powered by Econ-ARK' <<<"$lockup"; then
    bad "$name: the sidebar footer link is not the Powered by Econ-ARK lockup"
  # The mark, however MyST wrapped it: a runner that can write a webp gets a <picture> with a
  # <source> beside the img and one that cannot gets the img alone, which is why theme.css sizes
  # both and why asserting the picture here failed on CI against a lockup that was correct.
  elif ! grep -q '<img' <<<"$lockup" || ! grep -q 'favicon' <<<"$lockup"; then
    bad "$name: the lockup carries no favicon image, which is the mark theme.css sizes"
  else
    ok "$name: the sidebar footer is the Powered by Econ-ARK lockup, mark and words in one link"
  fi
}

# Where a word starts, against a limit, from either side. A word the PDF does not carry reports
# that rather than an edge it failed, which the shared x = none message used to hide. check_rule
# and check_ink split the same way over check_swatch.
check_side_of() {
  local name=$1 pdf=$2 word=$3 limit=$4 side=$5 x
  x=$(pdftotext -bbox "$pdf" - 2>/dev/null | grep -m1 -F -- ">$word</word>" | sed -E 's/.*xMin="([0-9.]+)".*/\1/')
  if [ -z "$x" ]; then
    bad "$name: '$word' is not in $(basename "$pdf"), so where it starts cannot be read"
  elif [ "$side" = left ] && awk -v x="$x" -v l="$limit" 'BEGIN { exit !(x < l) }'; then
    ok "$name: '$word' starts at x = ${x%%.*}pt, over the margin rail"
  elif [ "$side" = right ] && awk -v x="$x" -v l="$limit" 'BEGIN { exit !(x > l) }'; then
    ok "$name: '$word' starts at x = ${x%%.*}pt, in the text column"
  elif [ "$side" = left ]; then
    bad "$name: '$word' starts at x = ${x%%.*}pt, not left of ${limit}pt, so the figure was not widened"
  else
    bad "$name: '$word' starts at x = ${x%%.*}pt, not right of ${limit}pt, so it is over the rail"
  fi
}

# A widened figure's caption starts over the margin rail, left of the text column at x = 153pt
check_left_of() { check_side_of "$1" "$2" "$3" "$4" left; }

# The other side of it: a figure at column width starts where the text does, right of the rail
check_right_of() { check_side_of "$1" "$2" "$3" "$4" right; }

# No line may end inside a word joined by a hyphen, as index-monot- does. pdftotext marks a break
# Typst hyphenated with a soft hyphen, so such a line ends in a token holding a hyphen and a soft
# hyphen. At least one ordinary break has to be there too, or hyphenation was simply switched off.
check_compound_breaks() {
  local name=$1 pdf=$2 text soft inside shy=$'\302\255'
  text=$(pdftotext -layout "$pdf" - 2>/dev/null)
  soft=$(grep -c "$shy\$" <<<"$text")
  inside=$(grep -P "\S*-\S*$shy\$" <<<"$text" | tr -s ' ' | sed 's/^ //' | head -3)
  if [ -z "$text" ]; then
    bad "$name: no text came out of $(basename "$pdf"), so its line breaks went unread"
  elif [ -n "$inside" ]; then
    bad "$name: a line ends inside a hyphenated word: ${inside//$'\n'/ | }"
  elif [ "$soft" -eq 0 ]; then
    bad "$name: no line of $(basename "$pdf") ends in a hyphenated break, so hyphenation is off"
  else
    ok "$name: $soft lines end in a hyphenated break and none inside a hyphenated word"
  fi
}

# Each name template.typ binds ahead of its imports replaces a TeX command mystmd's converter
# writes through by name. The generated page has to still write it outside the template's own lines,
# or a release now maps that command and its binding is dead.
check_converter_gaps() {
  local name=$1 template=$2 typ=$3 body bindings binding
  bindings=$(sed -n '/^\[-IMPORTS-\]/q; s/^#let \([a-z]*\) = .*/\1/p' "$template")
  body=$(grep -vE '^\s*(//|#let )' "$typ" 2>/dev/null)
  if [ -z "$bindings" ] || [ -z "$body" ]; then
    bad "$name: no bindings in $(basename "$template") or no generated $(basename "$typ") to read them in"
    return
  fi
  for binding in $bindings; do
    if grep -qw -- "$binding" <<<"$body"; then
      ok "$name: mystmd still writes $binding, which template.typ binds"
    else
      bad "$name: mystmd no longer writes $binding, so its binding in template.typ is dead"
    fi
  done
}

# An epigraph's lines, from the row holding FIRST to the row holding the attribution ATTR, read off
# pdftotext -bbox. Every quotation row starts at one x, ragged at the right, and the attribution
# ends at least as far right as any of them while starting well right of where they start.
check_epigraph_layout() {
  local name=$1 pdf=$2 first=$3 attr=$4 verdict
  verdict=$(pdftotext -bbox "$pdf" - 2>/dev/null | awk -v first="$first" -v attr="$attr" -v pdf="$(basename "$pdf")" '
    function field(key) {
      match($0, key "=\"[0-9.]+\"")
      return substr($0, RSTART + length(key) + 2, RLENGTH - length(key) - 3)
    }
    /<word / {
      w = $0; sub(/.*">/, "", w); sub(/<\/word>.*/, "", w)
      if (w == first) on = 1
      if (!on) next
      y = field("yMin")
      if (!(y in start)) { start[y] = field("xMin") + 0; order[++n] = y }
      end[y] = field("xMax") + 0
      if (w == attr) { last = y; exit }
    }
    END {
      for (i = 1; i <= n; i++) {
        y = order[i]
        if (y == last) { a0 = start[y]; a1 = end[y]; continue }
        if (++k == 1 || start[y] < lo) lo = start[y]
        if (k == 1 || start[y] > hi) hi = start[y]
        if (end[y] > far) far = end[y]
      }
      if (k < 2 || last == "") printf "FAIL no multi-line epigraph from %s to its attribution in %s, so its layout went unread\n", first, pdf
      else if (hi - lo > 0.5) printf "FAIL the epigraph lines start from x = %.1f to %.1fpt, so they are not set from one left edge\n", lo, hi
      else if (a1 < far - 0.5 || a0 < lo + 50) printf "FAIL the attribution runs from x = %.1f to %.1fpt, not flush right of lines ending by %.1fpt\n", a0, a1, far
      else printf "ok %d epigraph lines start at x = %.1fpt and the attribution ends at %.1fpt\n", k, lo, a1
    }')
  case $verdict in
    ok*) ok "$name: ${verdict#ok }" ;;
    *) bad "$name: ${verdict#FAIL }" ;;
  esac
}

# A fixture built to test a page break has to keep landing on one. This reads how far down its page
# a word sits, so an edit that moves the word clear of the foot fails here, where otherwise the
# comparison it feeds would go on passing with the case it was built for no longer in it.
check_low_on_page() {
  local name=$1 pdf=$2 word=$3 page=$4 floor=$5 y
  require_file "$name" "$pdf" "the page the word is read off" || return
  y=$(pdftotext -bbox -f "$page" -l "$page" "$pdf" - 2>/dev/null |
    sed -nE "s/.*yMin=\"([0-9.]+)\"[^>]*>$word<.*/\1/p" | head -1)
  if [ -z "$y" ]; then
    bad "$name: page $page of $(basename "$pdf") carries no $word"
  elif awk -v y="$y" -v f="$floor" 'BEGIN { exit (y >= f) ? 0 : 1 }'; then
    ok "$name: $word sits at y=$y on page $page, under the $floor the fixture needs"
  else
    bad "$name: $word sits at y=$y on page $page, above the $floor the fixture needs it under"
  fi
}

# Two PDFs that have to render alike, page for page. An option that stands in for something a page
# can write by hand is only as good as the page it produces, and the two came apart once: the back
# matter shown at a marker inside a heading took the heading's styles and printed bold.
check_same_render() {
  local name=$1 one=$2 two=$3
  require_file "$name" "$one" "the pair of renders" || return
  require_file "$name" "$two" "the pair of renders" || return
  if [ "$one" = "$two" ]; then
    ok "$name: $(basename "$one") renders the same as itself"
    return
  fi
  if [ "$(page_count "$one")" != "$(page_count "$two")" ]; then
    bad "$name: $(basename "$one") has $(page_count "$one") pages against $(basename "$two")'s $(page_count "$two")"
    return
  fi
  # The cheaper pixels of the two callers: a weight or an indent that changed shows at this size,
  # and the self-test runs this four times over seeded copies
  if ! render_pixel_diff same "$one" "$two" 110; then
    bad "$name: the two renders are unchecked, $RENDER_RAW"
    return
  fi
  if [ "$RENDER_PIXELS" -eq 0 ]; then
    ok "$name: $(basename "$one") and $(basename "$two") render the same page for page"
  else
    bad "$name: $(basename "$one") and $(basename "$two") differ by $RENDER_PIXELS pixels"
  fi
}

# The rail is placed from the foot of the page, so a rail too tall for its column grows up over the
# logo. Build a paper with more reviewers than it can hold and read where their names land: in the
# text column means the template moved them out, in the rail means they are sitting on the mark.
check_rail_overflow() {
  local name=$1 scratch x
  scratch=$(mktemp -d)
  {
    echo '---'
    echo 'title: Rail overflow'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'reviewers:'
    # Enough names to pass the column on their own: this paper carries none of the citation,
    # correspondence, funding or licence blocks that fill a real one
    for i in $(seq 1 60); do echo "  - name: Reviewer Number $i"; done
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: rail.pdf'
    echo '---'
    echo
    echo '# Body'
    echo
    echo 'Text.'
  } >"$scratch/rail.md"
  (cd "$scratch" && myst build rail.md --typst) >/dev/null 2>&1
  if [ ! -s "$scratch/rail.pdf" ]; then
    bad "$name: the overflow paper did not build, so the rail guard went unchecked"
    rm -rf "$scratch"
    return
  fi
  x=$(pdftotext -bbox "$scratch/rail.pdf" - 2>/dev/null | grep -m1 -F '>Number</word>' |
    sed -E 's/.*xMin="([0-9.]+)".*/\1/')
  if [ -n "$x" ] && awk -v x="$x" 'BEGIN { exit !(x > 150) }'; then
    ok "$name: a rail it cannot hold moves the reviewers into the text column (x = ${x%%.*}pt)"
  else
    bad "$name: reviewers stayed in the rail at x = ${x:-none}pt, so the rail is over the logo"
  fi
  rm -rf "$scratch"
}

# Where a word leads, or none when it prints as plain text. pdftohtml gives a link annotation back
# as an anchor around the words it covers, and the words are on the page whether or not one is a
# link, so a PDF that never built fails here rather than reading as text that carries no link.
check_link() {
  local name=$1 pdf=$2 word=$3 want=$4 got
  if ! grep -qF -- "$word" < <(pdftotext "$pdf" - 2>/dev/null); then
    bad "$name: '$word' is not in $(basename "$pdf"), so what it links to cannot be read"
    return
  fi
  # The anchors come out of a different tool than the text above, so a pdftohtml that produced
  # nothing would read as a word carrying no link, which is what half these calls assert
  local html
  html=$(pdftohtml -i -s -noframes -stdout "$pdf" 2>/dev/null)
  if [ -z "$html" ]; then
    bad "$name: pdftohtml read nothing out of $(basename "$pdf"), so no link can be shown absent"
    return
  fi
  # perl picks the anchor out rather than a grep down the pipe, which would leave on its first
  # match and take its producer down with it under this script's pipefail
  got=$(printf '%s' "$html" |
    WORD="$word" perl -0777 -ne 'while (/<a href="([^"]*)"[^>]*>(.*?)<\/a>/gs) {
      my ($href, $text) = ($1, $2);
      $text =~ s/<[^>]*>//g;
      # A cross-reference reads "Table~1", and pdftohtml writes that space out as an entity in one
      # place and as the bytes of U+00A0 in another, where pdftotext gives a plain space for both
      $text =~ s/&#160;|\xc2\xa0/ /g;
      next unless index($text, $ENV{WORD}) >= 0;
      print $href;
      last;
    }')
  if [ "${got:-none}" = "$want" ] && [ "$want" = none ]; then
    ok "$name: '$word' prints as text, under no link"
  elif [ "${got:-none}" = "$want" ]; then
    ok "$name: '$word' links to $want"
  else
    bad "$name: '$word' links to ${got:-none}, not $want"
  fi
}

# The project file each fixture below needs, which is a title and nothing else
fixture_project() {
  printf 'version: 1\nproject:\n  title: %s\n' "$2" >"$1/myst.yml"
}

# A word the PDF must not carry. Text has to come out of the file first: one that never built
# carries no word at all, which would read here as the word being gone.
check_no_text() {
  local name=$1 pdf=$2 word=$3 text
  text=$(pdftotext "$pdf" - 2>/dev/null | tr '\n' ' ' | tr -s '[:space:]' ' ')
  if [ -z "${text// /}" ]; then
    bad "$name: no text came out of $(basename "$pdf"), so '$word' cannot be shown absent"
  elif grep -qF -- "$word" <<<"$text"; then
    bad "$name: $(basename "$pdf") carries '$word', which it should not"
  else
    ok "$name: '$word' is nowhere in $(basename "$pdf")"
  fi
}

# A file that still carries a line it was given, which is how the copies beside a .typ export are
# read below. A file that went missing fails here rather than reading as a line that survived.
check_kept() {
  local name=$1 file=$2 text=$3
  if [ ! -s "$file" ]; then
    bad "$name: $(basename "$file") is not there, so nothing shows whether '$text' survived"
  elif grep -qF -- "$text" "$file"; then
    ok "$name: $(basename "$file") still carries '$text'"
  else
    bad "$name: $(basename "$file") no longer carries '$text'"
  fi
}

# An export whose output ends in .typ has the template's own files written beside it, once. The
# README tells a consumer to delete them after a theme update, since a fresh article calling a copy
# that old stops typst. Stamp the copy and build again: the stamp surviving is that behaviour.
typ_export_siblings() {
  local name=$1 dir=$2
  fixture_project "$dir" "Typst source export"
  {
    echo '---'
    echo 'title: A page exported as Typst source'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: page.typ'
    echo '---'
    echo
    echo '## A section'
    echo
    echo 'Text.'
  } >"$dir/page.md"
  (cd "$dir" && myst build page.md --typst) >/dev/null 2>&1
  require_file "$name" "$dir/page.typ" "the source export itself" || return 1
  require_file "$name" "$dir/econ-ark.typ" "what MyST leaves beside a source export" || return 1
  printf '\n// stamped by the check suite\n' >>"$dir/econ-ark.typ"
  # The rebuild is the whole point, so a second build that died has to say so rather than leave
  # the caller to skip the check in silence
  if ! (cd "$dir" && myst build page.md --typst) >/dev/null 2>&1; then
    bad "$name: the rebuild of the .typ export failed, so what it did to the copies went unread"
    return 1
  fi
}

# A page of a project exported on its own, which is where MyST writes a link to another page as a
# path and a reference to that page's table as a label no PDF holds. Built twice, since the
# template answers a page link one way with site_url set and another without it.
site_link_pages() {
  local name=$1 dir=$2
  fixture_project "$dir" "Site links"
  {
    echo '---'
    echo 'title: The exported page'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: page.pdf'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: page-site.pdf'
    # The trailing slash is the case the template has to drop: the path MyST writes carries its own
    echo '    site_url: https://example.org/'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: page-bare.pdf'
    # The same address without that slash, which has to give the same link
    echo '    site_url: https://example.org'
    echo '---'
    echo
    echo '# Body'
    echo
    echo 'A link to the [supplement](supplement.md), which no export reaches.'
    echo
    echo 'A reference to its table: [](#tbl-summary).'
  } >"$dir/page.md"
  {
    echo '---'
    echo 'title: The supplement'
    echo '---'
    echo
    echo '# Tables'
    echo
    echo ':::{table} A summary'
    echo ':label: tbl-summary'
    echo
    echo '| Case | Value |'
    echo '| ---- | ----- |'
    echo '| One  | 1     |'
    echo ':::'
  } >"$dir/supplement.md"
  (cd "$dir" && myst build page.md --typst) >/dev/null 2>&1
  # Before the template answered them, the page link printed as a dead path and the label stopped
  # the Typst build, so an absent PDF is the failure this pair is built to catch
  require_file "$name" "$dir/page.pdf" "the page links a PDF cannot follow" || return 1
  require_file "$name" "$dir/page-site.pdf" "the same links under site_url" || return 1
  require_file "$name" "$dir/page-bare.pdf" "site_url written without a trailing slash" || return 1
}

# A table written as a code-generated fragment arrives twice, as the LaTeX float MyST parses and as
# the fragment's Typst twin. A MyST table directive writes the same element as the parsed float, so
# a directive and a raw twin beside it are the pair the template sees. Each cell names its copy.
twinned_table_pages() {
  local name=$1 dir=$2 pair
  fixture_project "$dir" "Twinned tables"
  pair=$(
    printf ':::{table} The first table\n:label: tbl-one\n\n| Case | Value |\n| ---- | ----- |\n| parsedone | 1 |\n:::\n\n'
    printf ':::{raw:typst}\n#figure(table(columns: 2, [Case], [Value], [twinone], [1]), caption: [The first table], kind: table)\n:::\n\n'
    printf ':::{table} The second table\n:label: tbl-two\n\n| Case | Value |\n| ---- | ----- |\n| parsedtwo | 2 |\n:::\n\n'
    printf ':::{raw:typst}\n#figure(table(columns: 2, [Case], [Value], [twintwo], [2]), caption: [The second table], kind: table)\n:::\n'
  )
  # The labels named one by one, beside a third table that has no twin and must print as MyST laid
  # it out. The second export leaves the option unset, where both copies of a pair print.
  {
    echo '---'
    echo 'title: Two twinned tables and a third on its own'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: mixed.pdf'
    echo '    twinned_tables: tbl-one, tbl-two'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: mixed-off.pdf'
    echo '---'
    echo
    echo '# Body'
    echo
    echo "$pair"
    echo
    # A table written in raw Typst for its own sake, which no fragment twins. Folding it into the
    # parsed tables' sequence would push the third table below to Table 4, which the anchors catch.
    printf ':::{raw:typst}\n#figure(table(columns: 2, [Case], [Value], [ownrow], [9]), caption: [A table of its own])\n:::\n\n'
    printf ':::{table} The third table\n:label: tbl-three\n\n| Case | Value |\n| ---- | ----- |\n| plainthree | 3 |\n:::\n'
    echo
    echo 'References: [](#tbl-one), [](#tbl-two), [](#tbl-three).'
  } >"$dir/mixed.md"
  # Every table twinned, which is what the all form claims
  {
    echo '---'
    echo 'title: Every table twinned'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: pairs.pdf'
    echo '    twinned_tables: all'
    echo '---'
    echo
    echo '# Body'
    echo
    echo "$pair"
    echo
    echo 'References: [](#tbl-one), [](#tbl-two).'
  } >"$dir/pairs.md"
  # A named table whose twin was never written, beside a Typst table of its own whose caption opens
  # the same way, as a panel B does. Pairing the two would print both as Table 1, one of them the
  # target of the reference, so the captions have to match whole rather than at the front.
  {
    echo '---'
    echo 'title: A named table with no twin'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: notwin.pdf'
    echo '    twinned_tables: tbl-one'
    echo '---'
    echo
    echo '# Body'
    echo
    printf ':::{table} Estimated coefficients from the baseline specification, by province\n:label: tbl-one\n\n| Case | Value |\n| ---- | ----- |\n| parsedone | 1 |\n:::\n\n'
    printf ':::{raw:typst}\n#figure(table(columns: 2, [Case], [Value], [strayrow], [9]), caption: [Estimated coefficients from the baseline specification, by year])\n:::\n'
  } >"$dir/notwin.md"
  # A page whose "all" is untrue: one labelled table, no twin. Hiding it would take the table out
  # of the PDF with nothing said, so the template counts the two and refuses the build.
  {
    echo '---'
    echo 'title: An all that is not true'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: unmatched.pdf'
    echo '    twinned_tables: all'
    echo '---'
    echo
    echo '# Body'
    echo
    printf ':::{table} The only table\n:label: tbl-alone\n\n| Case | Value |\n| ---- | ----- |\n| alonecell | 1 |\n:::\n'
  } >"$dir/unmatched.md"
  (cd "$dir" && myst build mixed.md pairs.md unmatched.md notwin.md --typst) >/dev/null 2>&1
  require_file "$name" "$dir/mixed.pdf" "the labels form of the option" || return 1
  require_file "$name" "$dir/mixed-off.pdf" "the export that names no twins" || return 1
  require_file "$name" "$dir/pairs.pdf" "the all form of the option" || return 1
  if [ -s "$dir/unmatched.pdf" ]; then
    bad "$name: a page whose all form has one table and no twin still built, so the table is gone"
  else
    ok "$name: all with a table that has no twin stops the build rather than hiding the table"
  fi
  if [ -s "$dir/notwin.pdf" ]; then
    bad "$name: a named table whose twin was never written still built, so another table took its number"
  else
    ok "$name: a named table with no twin stops the build rather than lending its number on"
  fi
}

# The two options a page gives as labels: the figure that spans the rail and the heading the
# appendices start at. Exported twice, since each is read off the difference the option makes, and
# a third page names a label nothing carries, which the template refuses to build.
label_option_pages() {
  local name=$1 dir=$2 body appendix
  fixture_project "$dir" "Label options"
  body=$(
    printf '## A section\n\n'
    printf ':::{figure} https://placehold.co/600x120.png\n:label: fig-wide\n:width: 100%%\nWidecaption spans the margin rail and the text column.\n:::\n\n'
    # A table named by the same option, which also has to share the wider measure between its columns
    printf ':::{table} Widetablecaption starts at the same edge as the figure above.\n:label: tbl-wide\n\n'
    printf '| Case | A description of the case | Value |\n| ---- | ---- | ---- |\n| One | The first case | 1 |\n:::\n\n'
    # The citation is what makes MyST print a bibliography, which lands its References at the foot
    # of page one: the one place a marker put inside the heading once broke the page differently
    printf '## A second section\n\nText, with a reference to [](#app-proofs) and a citation [@Fixture2026].\n\n'
    # All three parts template.typ loops over, each set at the marker, so a fixture short of one
    # leaves that much of the setting unread. Long enough to wrap, since the bold heading-sized
    # setting is read off where the lines break.
    printf '+++ {"part": "declaration"}\n\nThe authors state their competing interests here, at a length that wraps onto a second line so the setting can be read off the page.\n\n'
    printf '+++ {"part": "acknowledgments"}\n\nThanks to the reader, in a paragraph long enough to wrap onto a second line so that its setting can be read off the page as well.\n\n'
    printf '+++ {"part": "data_availability"}\n\nThe data are available on request, in a sentence that runs on far enough to wrap onto a second line and be measured.\n\n'
    printf '+++\n\n'
  )
  appendix=$(printf '(app-proofs)=\n## Proof of the Proposition\n\nThe proof.\n')
  printf '@article{Fixture2026,\n  author = {A Person},\n  title = {A Work},\n  journal = {A Journal},\n  year = {2026},\n}\n' >"$dir/refs.bib"
  {
    echo '---'
    echo 'title: A wide figure and an appendix, both named by label'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'bibliography:'
    echo '  - refs.bib'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: labelled.pdf'
    echo '    wide_figures: fig-wide, tbl-wide'
    echo '    appendix_from: app-proofs'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: labelled-off.pdf'
    echo '---'
    echo
    echo "$body"
    echo "$appendix"
  } >"$dir/labelled.md"
  # The same page with the marker written into the body, which is what the option stands in for.
  # Both are rendered and compared, so an option that letters the headings while setting the back
  # matter differently fails here rather than in a consumer's PDF.
  {
    echo '---'
    echo 'title: A wide figure and an appendix, both named by label'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'bibliography:'
    echo '  - refs.bib'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: written.pdf'
    echo '    wide_figures: fig-wide, tbl-wide'
    echo '---'
    echo
    echo "$body"
    printf ':::{raw:typst}\n#metadata(none) <appendix>\n:::\n\n'
    echo "$appendix"
  } >"$dir/written.md"
  {
    echo '---'
    echo 'title: An option naming a label this page does not carry'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: unknown.pdf'
    echo '    wide_figures: fig-nowhere'
    echo '---'
    echo
    echo '## A section'
    echo
    echo 'Text.'
  } >"$dir/unknown.md"
  # A heading the label check finds, but inside a block, where the marker cannot be put beside it
  {
    echo '---'
    echo 'title: An appendix heading nested inside a block'
    echo 'authors:'
    echo '  - name: A Person'
    echo 'exports:'
    echo '  - format: typst'
    echo "    template: $ROOT"
    echo '    output: nested.pdf'
    echo '    appendix_from: app-nested'
    echo '---'
    echo
    echo '## A section'
    echo
    printf ':::{raw:typst}\n#block[= Nested <app-nested>]\n:::\n'
  } >"$dir/nested.md"
  (cd "$dir" && myst build labelled.md written.md unknown.md nested.md --typst) >"$dir/build.log" 2>&1
  require_file "$name" "$dir/labelled.pdf" "the wide figure and the lettered appendix" || return 1
  require_file "$name" "$dir/labelled-off.pdf" "the same page with neither option" || return 1
  require_file "$name" "$dir/written.pdf" "the page writing the marker itself" || return 1
  # The figure stays narrow and the appendices go unlettered when a label names nothing, and both
  # failures are silent, so the template stops the build instead
  if [ -s "$dir/unknown.pdf" ]; then
    bad "$name: a page naming a label nothing carries still built, so the option fails silently"
  else
    ok "$name: a label nothing carries stops the build rather than passing as a figure left narrow"
  fi
  # Read for its message too, since a build that failed for any other reason leaves no PDF either
  if [ -s "$dir/nested.pdf" ]; then
    bad "$name: an appendix heading inside a block still built, with the appendices unlettered"
  elif grep -qF 'app-nested, a heading nested inside another element' "$dir/build.log"; then
    ok "$name: an appendix heading the marker cannot stand beside stops the build, saying why"
  else
    bad "$name: the nested appendix heading stopped the build, but not with the template's message"
  fi
}

# One page of a fixture project, exported to PAGE.pdf through this template. FRONT holds any
# frontmatter lines beyond the title and the author, and the body comes from stdin.
fixture_page() {
  local dir=$1 page=$2 front=$3 option=${4:-}
  {
    printf -- '---\ntitle: Fixture page %s\nauthors:\n  - name: A Person\n' "$page"
    [ -n "$front" ] && printf '%s\n' "$front"
    printf 'exports:\n  - format: typst\n    template: %s\n    output: %s.pdf\n%s---\n\n' "$ROOT" "$page" \
      "${option:+    $option$'\n'}"
    cat
  } >"$dir/$page.md"
}

# Builds every page of a fixture project in one MyST run, since each run pays MyST's startup
build_fixture_pages() {
  (cd "$1" && myst build ./*.md --typst) >/dev/null 2>&1
}

# Requires the PDF of every page it is given, so a page that never built fails here and its checks
# are skipped
require_pages() {
  local name=$1 dir=$2 page
  shift 2
  for page in "$@"; do
    require_file "$name" "$dir/$page.pdf" "the $page page" || return 1
  done
}

# An epigraph long enough to take three lines of the narrow measure, so where each line starts can
# be read. The fixture pages and the self-test seeds set the same sentence.
EPIGRAPH_TEXT='Quotetext is what the epigraph says, at a length that runs well past one line of its'
EPIGRAPH_TEXT+=' narrow measure, so the start of each line can be read off the page.'

# Writes the standalone fixture pages into one project, which one run builds. The main run reads
# them group by group, each group named by the prefix its pages share.
fixture_pages() {
  local dir=$1 intro=$'# Introduction\n\nIntrotext opens the body.\n' body form para lead='' i
  fixture_project "$dir" "Fixture pages"

  # kp-: key points as a YAML list in the frontmatter and as a bullet list in a keypoints block.
  # The elsarticle template reads the same part, so a paper exported to both writes it once.
  printf '# Body\n\nText.\n' | fixture_page "$dir" kp-yaml \
    $'keypoints:\n  - Yamlpointone holds the first point.\n  - Yamlpointtwo holds the second point.'
  printf '+++ {"part": "keypoints"}\n\n- %s\n- %s\n\n+++\n\n# Body\n\nText.\n' \
    'Blockpointone holds the first point.' 'Blockpointtwo holds the second point.' |
    fixture_page "$dir" kp-block ''

  # heading-: with no summary given otherwise, MyST takes a closing "# Summary" section as the
  # summary part and leaves its subsection numbered under the section before. A frontmatter
  # summary keeps the section in the body. README, Parts.
  body=$(printf '%s\n# Summary\n\n%s\n\n## Detail\n\n%s' "$intro" \
    'Summarytext closes the paper.' 'Detailtext sits under the summary.')
  fixture_page "$dir" heading-moved '' <<<"$body"
  fixture_page "$dir" heading-kept 'summary: Frontsummary comes from the frontmatter.' <<<"$body"

  # epi-: an epigraph with its attribution, in a block and in the frontmatter, as a blockquote
  # ending `-- Name` and as plain paragraphs ending `--- Name`. Both PDFs set the name apart either
  # way. The site parses it out of the blockquote alone. README, Parts.
  local -A epigraph=([quote]="> $EPIGRAPH_TEXT"$'\n>\n> -- Attribname'
    [plain]="$EPIGRAPH_TEXT"$'\n\n--- Attribname')
  for form in quote plain; do
    printf '+++ {"part": "epigraph"}\n\n%s\n\n+++\n\n%s' "${epigraph[$form]}" "$intro" |
      fixture_page "$dir" "epi-$form-block" ''
    fixture_page "$dir" "epi-$form-front" \
      "epigraph: |"$'\n'"$(sed 's/^/  /' <<<"${epigraph[$form]}")" <<<"$intro"
  done

  # gaps: TeX that mystmd's converter writes as names Typst lacks, \partial as `diff`, \texttt
  # called by name, \mathord bare. Without the bindings in template.typ the compile stops, and MyST
  # exits 0 without writing a PDF. A binding of the wrong form prints the macro's name instead.
  {
    printf '# Body\n\nDerivtext $\\partial v / \\partial a$ inline.\n\n'
    printf '$$\n\\frac{\\partial^2 v}{\\partial a^2} = 0\n$$\n\n'
    printf 'Engtext $\\texttt{ENGINE}_k$ and Ordtext $T(\\mathord{\\cdot}, x)$ inline.\n\n'
    printf 'Symtext $a \\coloneqq b$ and $\\llbracket x \\rrbracket$ and $\\mathstrut y$ inline.\n'
  } | fixture_page "$dir" gaps ''

  # compounds: thirty paragraphs dense with hyphenated words, each led by a longer stand-in word
  # so its breaks fall somewhere new. Under Typst's own hyphenation one breaks as state-depen-.
  para='the policy is index-monotone in assets and state-dependent in income, and the buffer-stock'
  para+=' target rises with impatience-adjusted returns, so the index-monotone ordering holds for'
  para+=' every well-behaved calibration of the precautionary-saving model.'
  for i in $(seq 1 30); do
    lead+=x
    printf 'Lead%s %s\n\n' "$lead" "$para"
  done | fixture_page "$dir" compounds ''

  # long-appendix: a body of more nodes than the 10,000 rounds Typst allows a while loop
  {
    printf '# Body\n\n'
    for i in $(seq 1 900); do
      printf 'Paragraph %s has _emphasis_, math $x + y$, **weight** and $z$ too.\n\n' "$i"
    done
    printf '(app-long)=\n# Longproof\n\nText.\n'
  } | fixture_page "$dir" long-appendix '' 'appendix_from: app-long'

  # els-: the Elsevier template's two raw LaTeX parts, as blocks and in the frontmatter. Neither
  # reaches the PDF, body included, while the body around them still does.
  printf '%s\n+++ {"part": "graphical_abstract"}\n\n%s\n\n+++ {"part": "biography"}\n\n%s\n\n+++\n' \
    "$intro" 'Graphicaltext stays out.' 'Biotext stays out.' | fixture_page "$dir" els-blocks ''
  fixture_page "$dir" els-front \
    $'parts:\n  graphical_abstract: Graphicaltext stays out.\n  biography: Biotext stays out.' \
    <<<"$intro"
}

# A self-test seed set by Typst directly, so no template stands between the defect and the check:
# the source arrives on stdin, and DIR/NAME.pdf is written only when it compiles
typst_seed() {
  cat >"$1/$2.typ"
  typst compile "$1/$2.typ" "$1/$2.pdf" >/dev/null 2>&1
}

# One case per line: run the check, require its output to match, and let the label say what that
# proves. A miss now prints what the check said instead, which the four-line form it replaces
# threw away. Cases needing several patterns at once stay written out below.
expect() {
  local want=$1 label=$2 out
  shift 2
  out=$("$@")
  if grep -qE -- "$want" <<<"$out"; then
    ok "self-test: $label"
  else
    bad "self-test: $label; the check said: ${out//$'\n'/ | }"
  fi
}

self_test() {
  local good seeded out fixture
  # $TALL seeds four of the tests below, three of which assert a FAILURE, so an absent fixture used
  # to satisfy the very tests meant to prove those checks have power. Both fixtures are required.
  for fixture in "$PAPER" "$TALL"; do
    [ -s "$fixture" ] || { echo "self-test needs a built $fixture"; exit 2; }
  done
  good=$(pdftotext "$PAPER" - 2>/dev/null)
  [ -n "$good" ] || { echo "self-test needs text in $PAPER"; exit 2; }

  # Every case below runs through expect, so an expect that stopped comparing would pass all of
  # them in silence. These two run it against output whose verdict is known, one each way.
  expect '^ok$' 'expect reports output that matches' echo ok
  if grep -q 'FAIL' <<<"$(expect 'cannot-match-this' 'unreachable' echo ok)"; then
    ok "self-test: expect reports output that does not match"
  else
    bad "self-test: expect passed a miss, so every case below proves nothing"
  fi

  seeded="$good"$'\n''See Section ??.'
  expect 'FAIL.*unresolved' 'a literal ?? is caught' check_text seeded "$seeded" "${ANCHORS[@]}"
  seeded="$good"$'\n'"Table 1${PRIME}s parameters."
  expect 'FAIL.*prime' 'a prime after a digit is caught' check_text seeded "$seeded" "${ANCHORS[@]}"
  seeded=${good//Proposition 1 (Concavity)/}
  expect "FAIL.*missing 'Proposition 1" 'a missing anchor is caught' \
    check_text seeded "$seeded" "${ANCHORS[@]}"

  # The minimal example carries no listing, so a check that read its own absence as agreement would
  # pass here. It has to report that it saw nothing instead, and the same goes for the bold face.
  expect 'FAIL.*no mono text' 'a PDF with no listing reports the palette unchecked' \
    check_code_palette seeded "$MINIMAL"
  expect 'FAIL.*no bold mono face' 'a PDF with no bold mono face is caught' \
    check_code_weight seeded "$MINIMAL" bold:target_wealth

  # The other two ways the palette goes wrong, both reached through theme.css: ark_colour reads the
  # tokens from $ROOT, so a scratch root carrying a doctored copy is what seeds them.
  local cp cpwrong
  cp=$(mktemp -d)
  cpwrong=$(mktemp -d)
  grep -v -- '--ark-code-number:' "$ROOT/theme.css" >"$cp/theme.css"
  sed -E 's/--ark-code-number:[^;]*/--ark-code-number: #010203/' "$ROOT/theme.css" >"$cpwrong/theme.css"
  # expect calls this through "$@", which shellcheck's reachability pass cannot follow
  # shellcheck disable=SC2317,SC2329
  palette_under_root() { ROOT=$1 check_code_palette seeded "$PAPER"; }
  expect 'FAIL.*no --ark-code-number' 'a role theme.css stopped declaring is caught' \
    palette_under_root "$cp"
  expect 'FAIL.*no number in the PDF' 'a role the PDF prints in another colour is caught' \
    palette_under_root "$cpwrong"
  rm -rf "$cp" "$cpwrong"

  # The tint the listing sits on, which moved out of check_code_palette to a pixel read: an empty
  # colour would have grepped for nothing and matched every line of the crop
  expect 'FAIL.*proved nothing' 'a rule check with no colour to look for is caught' \
    check_rule seeded "$PAPER" 'Prudence' ""
  expect 'FAIL.*pixel beside' 'the tint is not beside a word of the prose' \
    check_rule seeded "$PAPER" 'Prudence' "$(ark_colour tint)"

  # The weight check judged against each way it can be wrong: a definition read as plain, a call
  # site read as bold, and a token the listing never carries, which an absence-blind check passes
  expect 'FAIL.*wrong weight' 'a definition expected plain is caught' \
    check_code_weight seeded "$PAPER" plain:target_wealth
  expect 'FAIL.*wrong weight' 'a call site expected bold is caught' \
    check_code_weight seeded "$PAPER" bold:assign_parameters
  expect 'FAIL.*wrong weight' 'a token the listing never carries is caught' \
    check_code_weight seeded "$PAPER" bold:no_such_function

  # The two proof styles judged against each other's expectation, which is the pair the check has
  # to tell apart, and a title the PDF does not carry at all
  expect 'FAIL.*came out differs where upright' 'a plain-style statement read as upright is caught' \
    check_proof_style seeded "$PAPER" Concavity upright
  expect 'FAIL.*came out same where italic' 'a definition-style statement read as italic is caught' \
    check_proof_style seeded "$PAPER" 'Target wealth' italic
  expect 'FAIL.*went unchecked' 'a proof title the PDF never carries is caught' \
    check_proof_style seeded "$PAPER" 'No Such Block' italic

  # The calibration table fits one page and the figure caption sits in the text column, so the
  # full example is itself the seed for these two
  expect 'FAIL.*did not break' 'a table that stays on one page is caught' \
    check_breaks seeded "$PAPER" 'Discount factor' 'Relative risk aversion'
  expect 'FAIL.*not widened' 'a figure left at text width is caught' \
    check_left_of seeded "$PAPER" 'Baseline' 100
  # The same word read the other way: in the text column, which is where the paper's figures are
  expect '^ok' 'a figure at text width reads as in the column' check_right_of seeded "$PAPER" 'Baseline' 100
  expect 'FAIL.*over the rail' 'a caption read from the wrong side is caught' \
    check_right_of seeded "$PAPER" 'Baseline' 500
  # A word the paper does not carry used to read as an x of none, which both sides reported as an
  # edge the word failed rather than a word that is not there
  expect 'FAIL.*is not in' 'a word the PDF does not carry is caught by the side check' \
    check_left_of seeded "$PAPER" 'Widecaption' 100
  expect 'FAIL.*not written' 'a missing PDF is caught' \
    check_pdf seeded "$EXAMPLES/exports/does-not-exist.pdf"
  # The tall table's caption and its last row are pages apart, so they must read as orphaned
  expect 'FAIL.*orphaned' 'an orphaned caption is caught' \
    check_same_page seeded "$TALL" 'Every case, one row each.' 'Case 35 A description'

  # The epigraph layout: lines from one left edge with the attribution flush right pass, and each
  # way of getting it wrong is caught, from a PDF Typst sets directly so no template stands between
  local epi quote=$EPIGRAPH_TEXT
  epi=$(mktemp -d)
  epigraph_seed() {
    printf '#set page(width: 300pt, height: auto, margin: 20pt)\n#align(%s)[%s]\n\n#align(%s)[#sym.dash.em Attribname]\n' \
      "$2" "$3" "$4" | typst_seed "$epi" "$1"
  }
  if epigraph_seed good left "$quote" right && epigraph_seed ragged right "$quote" right &&
    epigraph_seed beside left "$quote" left && epigraph_seed short left Quotetext right; then
    expect '^ok.*epigraph lines start at' 'an epigraph set from one left edge passes' \
      check_epigraph_layout seeded "$epi/good.pdf" Quotetext Attribname
    expect 'FAIL.*not set from one left edge' 'an epigraph with every line flush right is caught' \
      check_epigraph_layout seeded "$epi/ragged.pdf" Quotetext Attribname
    expect 'FAIL.*not flush right' 'an attribution set at the left with the text is caught' \
      check_epigraph_layout seeded "$epi/beside.pdf" Quotetext Attribname
    expect 'FAIL.*no multi-line epigraph' 'a one-line epigraph proves nothing about its lines' \
      check_epigraph_layout seeded "$epi/short.pdf" Quotetext Attribname
  else
    bad "self-test: could not compile the epigraph layouts that seed the check"
  fi
  rm -rf "$epi"

  # Hyphenated words in a narrow justified column, set three ways from Typst directly: with the
  # template's rule, read from ark/typography.typ, without it, where one breaks inside, and with
  # hyphenation off altogether
  local hy hyw para='The policy is index-monotone in assets and state-dependent in income, and the'
  para+=' buffer-stock target rises with impatience-adjusted returns, so the index-monotone ordering'
  para+=' and the state-dependent bounds hold for every well-behaved calibration of the model.'
  hy=$(mktemp -d)
  hyphen_seed() {
    printf '#set page(width: 116pt, height: auto, margin: 10pt)\n#set par(justify: true)\n%s\n%s\n' \
      "$2" "$para" | typst_seed "$hy" "$1"
  }
  hyw=$(grep -m1 'set text(hyphenate: false)' "$ROOT/ark/typography.typ" | sed 's/^ *show/#show/')
  if [ -z "$hyw" ]; then
    bad "self-test: no hyphenation rule in ark/typography.typ to seed the check with"
  elif hyphen_seed ruled "$hyw" && hyphen_seed bare '' &&
    hyphen_seed off '#set text(hyphenate: false)'; then
    expect '^ok.*none inside' 'hyphenated words that break only at their hyphens pass' \
      check_compound_breaks seeded "$hy/ruled.pdf"
    expect 'FAIL.*inside a hyphenated word' 'a line ending inside a hyphenated word is caught' \
      check_compound_breaks seeded "$hy/bare.pdf"
    expect 'FAIL.*hyphenation is off' 'a column with hyphenation off proves nothing' \
      check_compound_breaks seeded "$hy/off.pdf"
  else
    bad "self-test: could not compile the hyphenated columns that seed the check"
  fi
  rm -rf "$hy"

  # The plugin check over three stand-in plugins: one that reports nothing, one that warns on every
  # page it is given, and one that throws as it loads, which would otherwise read as no warning
  local pp
  pp=$(mktemp -d)
  printf 'export default { transforms: [{ plugin: () => () => {} }] };\n' >"$pp/quiet.mjs"
  printf 'export default { transforms: [{ plugin: () => (t, f) => f.message(`read ${f.path}`) }] };\n' \
    >"$pp/warns.mjs"
  printf 'throw new Error("broken on load");\n' >"$pp/broken.mjs"
  expect '^ok' 'a plugin that reports nothing passes' check_plugin_pages seeded "$pp/quiet.mjs"
  expect 'FAIL.*warned on a part' 'a plugin that warns on a page is caught' \
    check_plugin_pages seeded "$pp/warns.mjs"
  expect 'FAIL.*could not run' 'a plugin that throws as it loads is caught' \
    check_plugin_pages seeded "$pp/broken.mjs"
  rm -rf "$pp"
  # MyST's own raw block over the same table: the parse errors and the lost span are both caught
  expect 'FAIL.*errors parsing' 'a raw LaTeX table MyST cannot parse is caught' \
    check_latex_layout seeded '{raw} latex'
  expect 'FAIL.*shares its line' 'a section row that lost its span is caught' \
    check_latex_layout seeded '{raw} latex'

  # The converter check over a template binding two names, one of which the page writes only in
  # the template's own comment and binding, and a path with no generated page at it
  local cg
  cg=$(mktemp -d)
  printf '#let diff = sym.partial\n#let texttt = math.mono\n\n[-IMPORTS-]\n' >"$cg/template.typ"
  printf '// texttt in a comment\n#let texttt = math.mono\n$diff v$\n' >"$cg/page.typ"
  expect '^ok.*still writes diff' 'a name the generated page writes passes' \
    check_converter_gaps seeded "$cg/template.typ" "$cg/page.typ"
  expect 'FAIL.*no longer writes texttt' 'a name only the template lines write is caught' \
    check_converter_gaps seeded "$cg/template.typ" "$cg/page.typ"
  expect 'FAIL.*no generated' 'a page that was never generated is caught' \
    check_converter_gaps seeded "$cg/template.typ" "$cg/gone.typ"
  rm -rf "$cg"

  # Typst stamps a creation date unless the template clears it, so a plain compile seeds the defect
  local scratch
  scratch=$(mktemp -d)
  if printf 'A page.\n' | typst_seed "$scratch" stamped; then
    expect 'FAIL.*creation timestamp' 'a creation timestamp is caught' \
      check_pdf seeded "$scratch/stamped.pdf" 'A page.'
  else
    bad "self-test: could not compile a timestamped PDF to seed the check"
  fi
  printf 'not a pdf at all\n' >"$scratch/notapdf.pdf"
  expect 'FAIL.*not a readable PDF' 'a file that is not a PDF is caught by the timestamp check too' \
    check_pdf seeded "$scratch/notapdf.pdf"
  rm -rf "$scratch"

  # Two different PDFs stand in for a tracked file left behind by its sources. The empty pair below
  # is the no-evidence case: both extract the same empty text and cmp calls them identical.
  expect 'FAIL.*text differs' 'a stale tracked PDF is caught' check_tracked seeded "$PAPER" "$TALL"
  local empties
  empties=$(mktemp -d)
  : >"$empties/a.pdf"
  : >"$empties/b.pdf"
  expect 'FAIL.*went unchecked' 'two empty PDFs do not pass for a tracked file matching its sources' \
    check_tracked seeded "$empties/a.pdf" "$empties/b.pdf"
  expect 'FAIL.*went unchecked' 'two absent PDFs do not pass for a tracked file matching its sources' \
    check_tracked seeded "$empties/gone.pdf" "$empties/also-gone.pdf"
  rm -rf "$empties"

  # The same words at another weight: the text check reads them as equal, so only the pages differ
  local weights
  weights=$(mktemp -d)
  if printf '#set text(font: "Fira Sans", weight: 500)\nSame words either way.\n' |
    typst_seed "$weights" light &&
    printf '#set text(font: "Fira Sans", weight: 700)\nSame words either way.\n' |
    typst_seed "$weights" heavy; then
    expect 'FAIL.*renders differently' 'a PDF whose text matches but whose pages differ is caught' \
      check_tracked seeded "$weights/heavy.pdf" "$weights/light.pdf"
  else
    bad "self-test: could not compile the two weights that seed the render check"
  fi
  rm -rf "$weights"

  # The exact shape of the bug this repository shipped: a stylesheet naming a font beside it that
  # the site never serves. Temml's sheet does this, which is why fonts.sh now fetches both.
  local cssdir
  cssdir=$(mktemp -d)
  printf '@font-face { src: url("Temml.woff2") format("woff2"); }\n' >"$cssdir/myst-theme.css"
  expect 'FAIL.*does not serve' 'a stylesheet asking for a file the site lacks is caught' \
    check_css_urls seeded "$cssdir"
  : >"$cssdir/Temml.woff2"
  expect 'ok.*resolves' 'a stylesheet whose files are all served passes' \
    check_css_urls seeded "$cssdir"
  # The root-relative branch, which this check used to skip outright
  printf '@font-face { src: url("Temml.woff2") format("woff2"); }\n.h{background:url("/banner.svg")}\n' >"$cssdir/myst-theme.css"
  expect 'FAIL.*asks for /banner.svg' 'a root-relative url() the site lacks is caught' \
    check_css_urls seeded "$cssdir"
  : >"$cssdir/banner.svg"
  expect 'ok.*resolves \(2 references\)' 'a root-relative url() the site serves passes, and is counted' \
    check_css_urls seeded "$cssdir"
  # check_css_root_urls, against the file the one above happily passes: both urls resolve here, and
  # the leading slash is still what 404s once a consumer serves the site under /<repo>/
  expect 'FAIL.*points at the server root' 'a url() the base path would break is caught' \
    check_css_root_urls seeded "$cssdir"
  printf '@font-face { src: url("Temml.woff2") format("woff2"); }\n.h{background:url("banner.svg")}\n' >"$cssdir/myst-theme.css"
  expect 'ok.*is relative' 'the same stylesheet written relatively passes' \
    check_css_root_urls seeded "$cssdir"
  # A data URI carries slashes of its own inside base64, which must not read as a root path
  printf '.i{background:url("data:image/png;base64,iVBOR/w0KGgo=")}\n' >"$cssdir/myst-theme.css"
  expect 'ok.*is relative' 'a data URI is not mistaken for a root path' \
    check_css_root_urls seeded "$cssdir"
  rm "$cssdir/myst-theme.css"
  expect 'FAIL.*proved nothing' 'a directory with no stylesheet to read is caught' \
    check_css_root_urls seeded "$cssdir"
  rm -rf "$cssdir"

  expect "FAIL.*package.json 'none'" 'Temml pins that disagree are caught' \
    check_temml_pin seeded "$ROOT/scripts/fonts.sh" /dev/null

  # A landing page built under a theme that claims none of the block kinds, which is what
  # article-theme does: the blocks come out as ordinary headings with no wrapper at all
  local land
  land=$(mktemp -d)
  printf '<div class="myst-landing-block">one</div>\n<p>Invalid block</p>\n' >"$land/index.html"
  expect 'FAIL.*landing blocks under' 'a landing page whose blocks the theme rejected is caught' \
    check_landing seeded "$land"
  rm -rf "$land"

  # Both predicates are shared, so the shapes they reject are seeded once here rather than once per
  # caller. Each is a way a rule goes inert while its name stays in the file, and on the page side
  # a class the markup dropped that the JSON config blob still carries.
  local pred
  pred=$(mktemp -d)
  # expect calls these through "$@", which shellcheck's reachability pass cannot follow
  # shellcheck disable=SC2317,SC2329
  declares_says() { css_declares "$1" "$2" && echo yes || echo no; }
  # shellcheck disable=SC2317,SC2329
  uses_says() { page_uses_class "$1" "$2" && echo yes || echo no; }
  printf '.ark-hero-image{color:red}\n.ark-section{ }\n/* .ark-ways */\n.ark-steps{color:red}\n' >"$pred/css"
  printf '<div class="ark-steps"></div><script>{"class":"ark-hero"}</script>\n' >"$pred/index.html"
  expect '^no$' 'a renamed class does not answer for the one it replaced' \
    declares_says "$pred/css" ark-hero
  expect '^no$' 'a rule that declares nothing does not count as styled' \
    declares_says "$pred/css" ark-section
  expect '^no$' 'a class left only in a comment does not count as styled' \
    declares_says "$pred/css" ark-ways
  expect '^yes$' 'a rule that does declare a property counts as styled' \
    declares_says "$pred/css" ark-steps
  expect '^no$' "a class only in the page's JSON blob is not on the page" \
    uses_says "$pred/index.html" ark-hero
  expect '^yes$' 'a class the markup writes is on the page' uses_says "$pred/index.html" ark-steps
  rm -rf "$pred"

  # That both predicates are wired into the check, one end each, plus the pair agreeing
  local lc lcss
  lc=$(mktemp -d)
  lcss="$lc/theme.css"
  printf '.ark-hero{color:red}\n.ark-section{color:red}\n.ark-steps{color:red}\n.ark-ways{color:red}\n' >"$lcss"
  printf '<div class="ark-hero ark-section ark-steps ark-ways"></div>\n' >"$lc/index.html"
  expect '^ok' 'a page and stylesheet that agree on the landing classes pass' \
    check_landing_classes seeded "$lc" "$lcss"
  printf '<div class="ark-hero ark-section ark-steps"></div>\n' >"$lc/index.html"
  expect 'FAIL.*absent from the page: ark-ways' 'a landing page that stopped asking for a class is caught' \
    check_landing_classes seeded "$lc" "$lcss"
  printf '.ark-hero{color:red}\n.ark-section{color:red}\n.ark-steps{color:red}\n' >"$lcss"
  printf '<div class="ark-hero ark-section ark-steps ark-ways"></div>\n' >"$lc/index.html"
  expect "FAIL.*absent from $lcss: ark-ways" 'a stylesheet that dropped a landing class is caught' \
    check_landing_classes seeded "$lc" "$lcss"
  rm -rf "$lc"

  # Both halves of check_dropdown_tags: the aside-qualified selector that caused the bug, and the
  # missing dropdown in the example that would have hidden it.
  local dt
  dt=$(mktemp -d)
  printf '<details class="myst-admonition myst-admonition-seealso">x</details>\n' >"$dt/index.html"
  printf ':is(aside, details).myst-admonition{border-left:2px}\n' >"$dt/ok.css"
  printf 'aside.myst-admonition{border-left:2px}\n' >"$dt/bad.css"
  expect '^ok' 'a stylesheet reaching both admonition tags passes' \
    check_dropdown_tags seeded "$dt" "$dt/ok.css"
  expect 'FAIL.*qualifies an admonition' 'an aside-qualified admonition rule is caught' \
    check_dropdown_tags seeded "$dt" "$dt/bad.css"
  printf '<aside class="myst-admonition">x</aside>\n' >"$dt/index.html"
  expect 'FAIL.*no dropdown admonition' 'an example carrying no dropdown admonition is caught' \
    check_dropdown_tags seeded "$dt" "$dt/ok.css"
  rm -rf "$dt"

  # check_token_coverage, including the boundary that keeps bg and bg-secondary distinct tokens and
  # the exclusion that leaves a kind to its own rules. The theme sheet below is what names the
  # kinds, info being one here because it carries a -bg and a -text, where bg-secondary does not.
  local bc
  bc=$(mktemp -d)
  mkdir -p "$bc/_assets"
  printf '%s\n' ':root{--myst-color-info: a; --myst-color-info-bg: b; --myst-color-info-text: c;' \
    '--myst-color-bg: d; --myst-color-bg-secondary: e; --myst-color-text-secondary: f}' \
    >"$bc/_assets/root-seeded.css"
  printf '%s\n' '<div class="bg-myst-bg-secondary text-myst-text-secondary bg-myst-info-bg">x</div>' \
    >"$bc/index.html"
  printf '%s\n' ':root{--myst-color-bg-secondary: red; --myst-color-text-secondary: red}' >"$bc/ok.css"
  printf '%s\n' ':root{--myst-color-bg-secondary: red}' >"$bc/bad.css"
  printf '%s\n' ':root{--myst-color-bg: red; --myst-color-text-secondary: red}' >"$bc/prefix.css"
  expect '^ok' 'a sheet declaring every token the pages paint through passes' \
    check_token_coverage seeded "$bc" "$bc/ok.css"
  expect 'FAIL.*text-secondary' 'a token left to the theme is caught' \
    check_token_coverage seeded "$bc" "$bc/bad.css"
  expect 'FAIL.*bg-secondary' 'the bg token does not stand in for bg-secondary' \
    check_token_coverage seeded "$bc" "$bc/prefix.css"
  expect 'FAIL.*is missing or empty' 'a census against a stylesheet that was never served is caught' \
    check_token_coverage seeded "$bc" "$bc/never-copied.css"
  # check_drawer_nav, against the shape the landing shipped: a page whose contents nav left the DOM
  # under hide_toc, one whose nav is there and empty, and the page beside it that carries links.
  dn=$(mktemp -d)
  mkdir -p "$dn/fishertwoperiod"
  printf '%s\n' '<nav class="myst-primary-sidebar-toc"><a href="/x">x</a></nav>' >"$dn/index.html"
  cp "$dn/index.html" "$dn/fishertwoperiod/index.html"
  expect '^ok.*2 of them' 'pages that ship the contents the drawer opens pass' \
    check_drawer_nav seeded "$dn"
  printf '%s\n' '<nav class="myst-primary-sidebar-topnav"></nav>' >"$dn/index.html"
  expect 'FAIL.*empty drawer' 'a landing that dropped its contents is caught' \
    check_drawer_nav seeded "$dn"
  printf '%s\n' '<nav class="myst-primary-sidebar-toc"><span>x</span></nav>' >"$dn/index.html"
  expect 'FAIL.*hold no link' 'contents rendered without a link is caught' \
    check_drawer_nav seeded "$dn"
  rm -r "$dn/index.html" "$dn/fishertwoperiod"
  expect 'FAIL.*proved nothing' 'a directory holding no built page is caught' \
    check_drawer_nav seeded "$dn"
  rm -rf "$dn"

  # With no theme sheet to read the kinds out of, every kind token would read as one this sheet
  # owes, so the census has to say it could not be taken rather than demand nine more tokens
  rm -r "$bc/_assets"
  expect 'FAIL.*no token family' 'a site serving no theme stylesheet is caught' \
    check_token_coverage seeded "$bc" "$bc/ok.css"
  printf '%s\n' ':root{--myst-color-info: a; --myst-color-info-bg: b; --myst-color-info-text: c}' \
    >"$bc/theme-again.css"
  mkdir -p "$bc/build/_assets"
  cp "$bc/theme-again.css" "$bc/build/_assets/app-seeded.css"
  printf '%s\n' '<div class="bg-myst-info-bg text-gray-500">x</div>' >"$bc/index.html"
  expect 'FAIL.*proved nothing' 'pages painting through the kinds alone are caught' \
    check_token_coverage seeded "$bc" "$bc/ok.css"
  rm -rf "$bc"

  # check_white_chrome, against a sheet that names both white surfaces, one that forgets the
  # outline, a page where nothing wears the utility, and the alpha form bg-white/95 on its own
  local wc
  wc=$(mktemp -d)
  printf '%s\n' '<div class="myst-top-nav bg-white/80">a</div>' \
    '<nav class="myst-outline bg-white/95">b</nav>' >"$wc/index.html"
  printf '%s\n' 'html:not(.dark) .myst-top-nav{background:red}' \
    'html:not(.dark) .myst-outline{background:red}' >"$wc/ok.css"
  printf '%s\n' 'html:not(.dark) .myst-top-nav{background:red}' >"$wc/bad.css"
  expect '^ok' 'a sheet repainting every white surface passes' \
    check_white_chrome seeded "$wc" "$wc/ok.css"
  expect 'FAIL.*myst-outline' 'a white surface the sheet never names is caught' \
    check_white_chrome seeded "$wc" "$wc/bad.css"
  expect 'FAIL.*is missing or empty' 'a white census against a stylesheet never served is caught' \
    check_white_chrome seeded "$wc" "$wc/never-copied.css"
  # A site on book-theme 1.4 wears none of them, which passes on the stated ground that there is
  # nothing white to repaint. The message has to say so, or the pass reads as coverage it is not.
  printf '%s\n' '<div class="myst-top-nav bg-myst-bg">a</div>' >"$wc/index.html"
  expect 'ok.*paints no myst- chrome' 'a site whose theme writes the token instead passes, saying so' \
    check_white_chrome seeded "$wc" "$wc/ok.css"
  rm -rf "$wc"

  # check_landing_button: the fill leaving the token, and the fixture guard behind it. A hero-only
  # page and the theme's own nav control, whose class merely ends in the word, are one case each.
  local lb
  lb=$(mktemp -d)
  printf '<a class="link button" href="/x">x</a>\n' >"$lb/index.html"
  printf 'a.button{background-color: var(--myst-color-primary)}\n' >"$lb/myst-theme.css"
  expect '^ok' 'a button filled from the brand token passes' check_landing_button seeded "$lb"
  printf 'a.button{background-color: #1d4ed8}\n' >"$lb/myst-theme.css"
  expect 'FAIL.*no longer fills' 'a button fill hard-coded to a literal is caught' \
    check_landing_button seeded "$lb"
  rm -f "$lb/myst-theme.css"
  expect 'FAIL.*no longer fills' 'a site that never served the stylesheet is caught' \
    check_landing_button seeded "$lb"
  printf 'a.button{background-color: var(--myst-color-primary)}\n' >"$lb/myst-theme.css"
  printf '<div class="myst-landing-block ark-hero"><a class="link button">x</a></div>\n%s\n' \
    '<button class="myst-top-nav-menu-button flex h-10">m</button>' >"$lb/index.html"
  expect 'FAIL.*no button outside the hero' 'a hero button and a nav control are not the fixture' \
    check_landing_button seeded "$lb"
  printf '<div class="myst-landing-block ark-hero"><a class="link button">x</a></div>\n%s\n' \
    '<div class="myst-landing-block ark-section"><a class="link whitespace-nowrap button">y</a></div>' >"$lb/index.html"
  expect '^ok' 'a button in a block that is not the hero is the fixture' \
    check_landing_button seeded "$lb"
  rm -rf "$lb"

  # check_home_link, against each way the header regains a second name or an off-site link. The
  # last case is the one that motivated the check: three labels reading Econ-ARK in one header.
  local hl navopen='<nav class="myst-top-nav-bar flex">' gh='<a href="https://github.com/econ-ark/econ-ark-myst">GitHub</a></nav>'
  local fallback='<span class="text-md sr-only">Made with MyST</span></a>'
  hl=$(mktemp -d)
  printf '%s%s%s%s\n' "$navopen" '<a class="myst-home-link flex" href="/"><img alt="Econ-ARK"/>' \
    "$fallback" "$gh" >"$hl/index.html"
  expect '^ok' 'a header whose logo points at the site home passes' check_home_link seeded "$hl"
  printf '%s%s%s%s\n' "$navopen" \
    '<a class="myst-home-link flex" href="https://econ-ark.org"><img alt="Econ-ARK"/>' \
    "$fallback" "$gh" >"$hl/index.html"
  expect 'FAIL.*leaves the site' 'a logo_url pointing off the site is caught' check_home_link seeded "$hl"
  printf '%s%s%s%s\n' "$navopen" '<a class="myst-home-link flex" href="/"><img alt="Econ-ARK"/>' \
    '<span class="text-md sm:text-xl">Econ-ARK</span></a>' "$gh" >"$hl/index.html"
  expect 'FAIL.*not the span theme.css hides' 'a logo_text printing the name again is caught' \
    check_home_link seeded "$hl"
  printf '%s%s%s%s%s\n' "$navopen" '<a class="myst-home-link flex" href="/"><img alt="Econ-ARK"/>' \
    "$fallback" '<a href="https://econ-ark.org">Econ-ARK</a>' "$gh" >"$hl/index.html"
  expect 'FAIL.*links econ-ark.org again' 'a nav entry repeating the wordmark is caught' \
    check_home_link seeded "$hl"
  printf '%s%s\n' "$navopen" "$gh" >"$hl/index.html"
  expect 'FAIL.*goes unread' 'a header with no home link at all is caught' check_home_link seeded "$hl"
  rm -rf "$hl"

  # check_sidebar_footer: the badge coming back, and each half of the lockup that replaces it going
  # missing. A part rendering with the wrong mark or words leaves all five rules live.
  local sf part='<div class="article footer myst-primary-sidebar-footer"><p>'
  sf=$(mktemp -d)
  printf '%s\n' '<a class="myst-made-with-myst flex"><span>Made with MyST</span></a>' >"$sf/index.html"
  expect 'FAIL.*own badge' 'the theme badge standing where the part should be is caught' \
    check_sidebar_footer seeded "$sf"
  printf '%s\n' '<div class="myst-primary-sidebar-nav">x</div>' >"$sf/index.html"
  expect 'FAIL.*paint nothing' 'a sidebar carrying neither badge nor part is caught' \
    check_sidebar_footer seeded "$sf"
  printf '%s%s\n' "$part" '<a href="https://econ-ark.org"><picture><img src="/favicon.png"/></picture> Made with MyST</a>' \
    >"$sf/index.html"
  expect 'FAIL.*not the Powered by' 'a part supplying the wrong words is caught' \
    check_sidebar_footer seeded "$sf"
  printf '%s%s\n' "$part" '<a href="https://econ-ark.org">Powered by Econ-ARK</a>' >"$sf/index.html"
  expect 'FAIL.*no favicon image' 'a lockup that lost its mark is caught' \
    check_sidebar_footer seeded "$sf"
  printf '%s%s\n' "$part" '<a href="https://econ-ark.org"><picture><img src="/favicon.png"/></picture> Powered by Econ-ARK</a>' \
    >"$sf/index.html"
  expect '^ok' 'the mark and the words in one link pass' check_sidebar_footer seeded "$sf"
  # The form a runner that cannot write a webp leaves, which theme.css sizes through its own img
  # selector and which this check read as a lockup with no mark at all until CI said so
  printf '%s%s\n' "$part" '<a href="https://econ-ark.org"><img src="/favicon.png"/> Powered by Econ-ARK</a>' \
    >"$sf/index.html"
  expect '^ok' 'the mark outside a picture passes, as the stylesheet takes either' \
    check_sidebar_footer seeded "$sf"
  rm -rf "$sf"

  # check_fm_label_size, including the drift it was written for: the two sizes the summary's label
  # carried while its neighbours carried one. A literal repeated three times passes the first test.
  local fl
  fl=$(mktemp -d)
  printf '%s\n%s\n%s\n%s\n' 'article.article .myst-abstract-title{font-size: 0.95rem}' \
    'article.article h2#summary{font-size:0}' \
    'article.article h2#summary::before{content:"Summary";font-size: 1.05rem}' \
    'article.article h2#summary > a{font-size: 1.05rem}' >"$fl/two.css"
  expect 'FAIL.*from 2 values' 'a summary label sized apart from its neighbours is caught' \
    check_fm_label_size seeded "$fl/two.css"
  printf '%s\n%s\n%s\n' 'article.article .myst-abstract-title{font-size: 0.95rem}' \
    'article.article h2#summary::before{font-size: 0.95rem}' \
    'article.article h2#summary > a{font-size: 0.95rem}' >"$fl/literal.css"
  expect 'FAIL.*name the literal' 'three copies of one number are still three copies' \
    check_fm_label_size seeded "$fl/literal.css"
  printf '%s\n%s\n' 'article.article .myst-abstract-title{font-size: var(--ark-fm-label)}' \
    'article.article h2#summary::before{font-size: var(--ark-fm-label)}' >"$fl/few.css"
  expect 'FAIL.*fewer than three' 'a label left unsized, such as the summary anchor, is caught' \
    check_fm_label_size seeded "$fl/few.css"
  printf '%s\n%s\n%s\n%s\n' 'article.article .myst-abstract-title{font-size: var(--ark-fm-label)}' \
    'article.article h2#summary{font-size:0}' \
    'article.article h2#summary::before{content:"Summary";font-size: var(--ark-fm-label)}' \
    'article.article h2#summary > a{font-size: var(--ark-fm-label)}' >"$fl/one.css"
  expect '^ok' 'one token reaching all three labels passes' check_fm_label_size seeded "$fl/one.css"
  # css_rules collapses a rule written over several lines, which is how theme.css writes every one
  # of them, so the one-line fixtures above would pass a walker that only ever saw one line
  printf '.myst-abstract-title {\n  font-family: var(--ark-sans);\n  font-size: var(--ark-fm-label);\n}\n%s\n%s\n' \
    'h2#summary::before {'$'\n''  content: "Summary";'$'\n''  font-size: var(--ark-fm-label);'$'\n''}' \
    'h2#summary > a {'$'\n''  font-size: var(--ark-fm-label);'$'\n''}' >"$fl/multiline.css"
  expect '^ok' 'a rule written over several lines is read as one' \
    check_fm_label_size seeded "$fl/multiline.css"
  rm -f "$fl/multiline.css"
  expect 'FAIL.*is missing or empty' 'a stylesheet the build never served is caught' \
    check_fm_label_size seeded "$fl/multiline.css"
  rm -rf "$fl"

  # The two checks three call sites now share, including the looser match the landing copy had
  local sv
  sv=$(mktemp -d)
  mkdir -p "$sv/build"
  expect 'FAIL.*carries no palette' 'a site serving no stylesheet is caught' \
    check_theme_css_served seeded "$sv"
  printf '.ark-blue{color:red}%*s\n' 1200 '' >"$sv/myst-theme.css"
  expect 'FAIL.*carries no palette' 'a class named ark-blue does not pass for the palette' \
    check_theme_css_served seeded "$sv"
  # A stale hash under build/ answering for the served file, which this check did until 2026-09-19.
  # The pass below holds that hash in place, so it fails if the read moves anywhere else.
  printf ':root{--ark-blue:#123}%*s\n' 1200 '' >"$sv/build/theme-abc.css"
  expect 'FAIL.*carries no palette' 'a stale hashed stylesheet does not answer for the served one' \
    check_theme_css_served seeded "$sv"
  printf ':root{--ark-blue:#0a7}%*s\n' 1200 '' >"$sv/myst-theme.css"
  expect 'ok.*serves theme.css' 'a served stylesheet carrying the palette passes beside a stale hash' \
    check_theme_css_served seeded "$sv"

  # Faces counted three ways that must not count: none at all, four sitting in a build cache no
  # stylesheet names, and four named at a path the site does not serve.
  mkdir -p "$sv/build/cache" "$sv/fonts"
  local face
  expect 'FAIL.*names only 0' 'a site serving no faces is caught' check_faces_served seeded "$sv"

  # A weight the sheet asks for with no face of its own, which renders as the nearest one that has
  # a file. The real sheet passes between the two, so the seed is what fails rather than the check.
  local weights
  weights=$(mktemp -d)
  printf '@font-face { font-family: "Fira Sans"; font-weight: 500; }\nh2 { font-weight: 600; }\n' \
    >"$weights/asks.css"
  expect 'FAIL.*asks for font-weight 600' 'a weight with no face of its own is caught' \
    check_weights_served seeded "$weights/asks.css"
  expect 'ok.*has a face it serves' 'the served sheet asks for nothing it lacks' \
    check_weights_served seeded "$ROOT/theme.css"
  printf 'h2 { color: red; }\n' >"$weights/none.css"
  expect 'FAIL.*proved nothing' 'a sheet with no weight at all reports that' \
    check_weights_served seeded "$weights/none.css"
  rm -rf "$weights"
  for face in Regular Italic Medium Bold; do : >"$sv/build/cache/FiraSans-$face.woff2"; done
  expect 'FAIL.*names only 0' 'faces the served stylesheet never names do not count as served' \
    check_faces_served seeded "$sv"
  { printf ':root{--ark-blue:#0a7}\n'
    for face in Regular Italic Medium Bold; do
      printf '@font-face{src:url("fonts/FiraSans-%s.woff2") format("woff2")}\n' "$face"
    done; } >"$sv/myst-theme.css"
  expect 'FAIL.*names only 0' 'faces named at a path the site lacks do not count as served' \
    check_faces_served seeded "$sv"
  for face in Regular Italic Medium Bold; do : >"$sv/fonts/FiraSans-$face.woff2"; done
  expect 'ok.*names 4 Fira Sans faces' 'four faces named and served pass' \
    check_faces_served seeded "$sv"
  rm -rf "$sv"

  # check_css_last: theme.css beats the theme's bundle on source order alone, so the order is the
  # assertion. A page linking it anywhere but last has every override in it inert.
  local ord
  ord=$(mktemp -d)
  printf '%s\n%s\n' '<link rel="stylesheet" href="/_assets/root-A.css"/>' \
    '<link rel="stylesheet" href="/myst-theme.css"/>' >"$ord/index.html"
  expect 'ok.*is the last stylesheet' 'a page linking the stylesheet last passes' \
    check_css_last seeded "$ord"
  printf '%s\n%s\n' '<link rel="stylesheet" href="/myst-theme.css"/>' \
    '<link rel="stylesheet" href="/_assets/root-A.css"/>' >"$ord/index.html"
  expect 'FAIL.*no longer wins ties on order' "a stylesheet injected above the theme's bundle is caught" \
    check_css_last seeded "$ord"
  rm -rf "$ord"

  # check_tokens_defined: the bundled theme declares none of these, so a usage the stylesheet does
  # not also declare resolves to nothing, and the property it sets simply does not apply.
  local tok
  tok=$(mktemp)
  printf ':root{--myst-color-primary:#1f476b}\na.button{background-color:var(--myst-color-primary)}\n' >"$tok"
  expect 'ok.*is declared in it' 'a stylesheet declaring every token it reads passes' \
    check_tokens_defined seeded "$tok"
  printf 'a.button{background-color:var(--myst-color-primary)}\n' >"$tok"
  expect 'FAIL.*reads tokens nothing in it declares' 'a token read but never declared is caught' \
    check_tokens_defined seeded "$tok"
  printf 'a.button{background-color:#1f476b}\n' >"$tok"
  expect 'FAIL.*proved nothing' 'a stylesheet reading no token at all is caught' \
    check_tokens_defined seeded "$tok"
  rm -f "$tok"

  # check_no_aliases reads paths a glob produced, and an unmatched glob reaches it as its own text
  local al
  al=$(mktemp -d)
  printf 'project:\n  author: A Person\n' >"$al/aliased.yml"
  printf 'project:\n  authors:\n    - name: A Person\n' >"$al/clean.yml"
  expect 'FAIL.*so the alias check read nothing' 'a glob that matched no file is caught' \
    check_no_aliases seeded "$al"/does-not-exist-*.md
  expect 'FAIL.*aliases used' 'a MyST alias in a config is caught' \
    check_no_aliases seeded "$al/aliased.yml"
  expect '^ok' 'a config using the canonical names passes' check_no_aliases seeded "$al/clean.yml"
  rm -rf "$al"

  # A script carrying the shape, one carrying the repair, and one naming it in a comment. The flag
  # letter is assembled rather than written, so the seeded file holds the shape while this line
  # does not: a fixture holding it verbatim is a hit against the script under test.
  local ep q=q
  ep=$(mktemp -d)
  printf '%s\n' "if find . -name x | grep -$q .; then :; fi" >"$ep/bad.sh"
  printf '%s\n' 'if grep -q . < <(find . -name x); then :; fi' >"$ep/good.sh"
  printf '%s\n' '# never write | grep -q here' 'if grep -q . < <(cat x); then :; fi' >"$ep/commented.sh"
  expect 'FAIL.*ends in grep -q' 'a pipeline ending in grep -q is caught' \
    check_no_early_exit_pipes seeded "$ep/bad.sh"
  expect '^ok' 'the fed form passes' check_no_early_exit_pipes seeded "$ep/good.sh"
  expect '^ok' 'the shape named in a comment is not the shape itself' \
    check_no_early_exit_pipes seeded "$ep/commented.sh"
  expect 'FAIL.*is missing or empty' 'a script the check cannot read is caught' \
    check_no_early_exit_pipes seeded "$ep/absent.sh"
  rm -rf "$ep"

  # The README documenting a key the config no longer carries, which is how these two drift
  local conf
  conf=$(mktemp)
  printf 'site:\n  template: book-theme\n' >"$conf"
  expect 'FAIL.*README shows' 'a README documenting a key the config lacks is caught' \
    check_documented_config seeded "$ROOT/README.md" "$conf"

  # The option table and template.yml, each in turn holding what the other does not, then a
  # template.yml offering nothing, which would let both directions pass over an empty list
  printf 'options:\n  - id: kind\n  - id: told_to_nobody\n' >"$conf"
  expect 'FAIL.*told_to_nobody' 'an option with no row in the README is caught' \
    check_documented_options seeded "$ROOT/README.md" "$conf"
  expect 'FAIL.*README.*shows .linenumbers' 'a row for an option the template dropped is caught' \
    check_documented_options seeded "$ROOT/README.md" "$conf"
  printf 'options:\nparts:\n  - id: abstract\n' >"$conf"
  expect 'FAIL.*proved nothing' 'a template offering no option at all reports that' \
    check_documented_options seeded "$ROOT/README.md" "$conf"
  expect '^ok' 'the template options and the README table agree' \
    check_documented_options seeded "$ROOT/README.md" "$ROOT/template.yml"
  rm -f "$conf"

  # A machine that never had Fira Math installed, then a font directory holding one release twice,
  # which is what a mixed ttf and otf install looks like. Fira has no Black, so that weight stands
  # for any that resolved to a file the template lacks.
  expect 'FAIL.*does not find Fira Math' 'a missing font family is caught' \
    check_family seeded "$(printf 'Fira Sans\nFira Mono\nDejaVu Sans Mono\n')" "Fira Math"
  expect 'FAIL.*2 files offer' 'two files offering one weight is caught' check_weight_files seeded \
    "$(printf 'Fira Sans\n  |- /a/FiraSans-Medium.ttf\n      Style: Normal, Weight: 500, Stretch: 100%%\n  |- /b/FiraSans-Medium.otf\n      Style: Normal, Weight: 500, Stretch: 100%%\n')" \
    "Fira Sans" Normal 500
  expect 'FAIL.*not embedded' 'a weight that resolved to another font file is caught' \
    check_font seeded "$PAPER" FiraSans-Black

  # A log carrying a warning about a file of this template, beside the packages' own noise
  local log
  log=$(mktemp)
  printf 'warning: unknown variable\n  ┌─ econ-ark.typ:12:3\nwarning: no whitespace\n  ┌─ @preview/scienceicons:0.1.0/index.typ:2:20\n' >"$log"
  expect 'FAIL.*name files of this template' 'a build warning about this template is caught' \
    check_warnings seeded "$log"
  printf 'warning: no whitespace\n  ┌─ @preview/scienceicons:0.1.0/index.typ:2:20\n' >"$log"
  expect 'ok.*imported packages' "a package's own warnings pass" check_warnings seeded "$log"
  # Real progress output, never an empty file: a build writing nothing is broken, and the guard
  # below says so rather than counting zero warnings on it.
  printf '📖 Built econ-ark.md in 412 ms.\n🖨 Exported paper.pdf in 1.2 s.\n' >"$log"
  expect 'ok.*\(0 from imported packages\)' 'a build with no warnings passes and counts none' \
    check_warnings seeded "$log"
  # An empty log is what a build that died before writing leaves, and both log checks have to say so
  : >"$log"
  expect 'FAIL.*proved nothing' 'an empty build log is caught by the warning check' \
    check_warnings seeded "$log"
  expect 'FAIL.*proved nothing' 'an empty build log is caught by the error check' \
    check_myst_errors seeded "$log"
  printf '\342\233\224 errored: dropped footnote\ntruncated: \342\233\n' >"$log"
  expect 'FAIL.*reported 1 errors' 'an error line is still read out of a log holding invalid UTF-8' \
    check_myst_errors seeded "$log"
  rm -f "$log"

  # A word in the table carries no rule beside it, and a word in the body carries the body's ink
  expect 'FAIL.*off palette' 'a missing rule is caught' check_rule seeded "$PAPER" 'Discount' "$ARK_BLUE"
  expect 'FAIL.*unbranded' 'an unbranded word is caught' check_ink seeded "$PAPER" 'Discount' "$ARK_BLUE"

  # The paper carries an arXiv identifier under a link and a discount factor under none, which is
  # every way check_link can answer: the address read back, no address, and the word absent
  expect '^ok' 'a link the paper carries is read back' \
    check_link seeded "$PAPER" 'arXiv:2609.00000' https://arxiv.org/abs/2609.00000
  expect '^ok' 'a word under no link reads as none' check_link seeded "$PAPER" 'Discount' none
  # A citation link, whose anchor text carries the space of "Carroll~1997" as an entity where
  # pdftotext gives a plain space. The twinned-table pages carry the same space as its bytes.
  expect '^ok' 'a word whose link text holds a hard space is read back' \
    check_link seeded "$PAPER" 'Carroll 1997' paper.html#4
  expect 'FAIL.*links to https://arxiv' 'a word that does carry a link is caught' \
    check_link seeded "$PAPER" 'arXiv:2609.00000' none
  expect 'FAIL.*is not in' 'a word the paper does not carry is caught' \
    check_link seeded "$PAPER" 'no such words here' https://example.org/

  # The bug this check is for, at its smallest: same words, same length, one weight apart. The
  # page-count and missing-file cases below are other branches and leave this one unproven.
  local leak
  leak=$(mktemp -d)
  if printf '#set text(font: "Fira Sans", weight: 400)\nBack matter set as running text.\n' |
    typst_seed "$leak" body &&
    printf '#set text(font: "Fira Sans", weight: 700)\nBack matter set as running text.\n' |
    typst_seed "$leak" bold; then
    expect 'FAIL.*differ by' 'a style leak of one page, same text and length, is caught' \
      check_same_render seeded "$leak/body.pdf" "$leak/bold.pdf"
    # Two paths holding the same render, which is the passing case that walks the pages. The
    # identity case below returns before rasterising, so it leaves that walk unproven.
    cp "$leak/body.pdf" "$leak/copy.pdf"
    expect '^ok.*page for page' 'two paths holding one render pass the page walk' \
      check_same_render seeded "$leak/body.pdf" "$leak/copy.pdf"
  else
    bad "self-test: could not compile the pair that seeds the style leak"
  fi
  # Two files pdfinfo cannot read: the page walk would otherwise run no iterations and count no
  # differing pixels, reporting a match having compared nothing
  printf 'not a pdf\n' >"$leak/junk-a.pdf"
  cp "$leak/junk-a.pdf" "$leak/junk-b.pdf"
  expect 'FAIL.*nothing was compared' 'two unreadable PDFs do not pass for a matching pair' \
    check_same_render seeded "$leak/junk-a.pdf" "$leak/junk-b.pdf"
  rm -rf "$leak"

  expect '^ok' 'a PDF renders the same as itself' check_same_render seeded "$PAPER" "$PAPER"

  # check_low_on_page, against the example paper, whose References sit 301pt down page four: under
  # a floor above that, over one below it, and a word the page does not carry at all
  expect '^ok.*under the 250' 'a word under its floor passes' \
    check_low_on_page seeded "$PAPER" References 4 250
  expect 'FAIL.*above the 400' 'a word that sits over its floor is caught' \
    check_low_on_page seeded "$PAPER" References 4 400
  expect 'FAIL.*carries no References' 'a word missing from the page is caught' \
    check_low_on_page seeded "$PAPER" References 1 250
  expect 'FAIL.*pages against' 'two PDFs of different lengths are caught' \
    check_same_render seeded "$PAPER" "$TALL"
  expect 'FAIL.*is missing or empty' 'a render that is not there is caught' \
    check_same_render seeded "$PAPER" "$EXAMPLES/exports/does-not-exist.pdf"

  # A file read for a line it was given: there, gone, and a file that is not there at all
  local kept
  kept=$(mktemp)
  printf 'a line\nstamped by the check suite\n' >"$kept"
  expect '^ok' 'a file still carrying its line passes' check_kept seeded "$kept" 'stamped by the check suite'
  printf 'a line\n' >"$kept"
  expect 'FAIL.*no longer carries' 'a file that lost the line is caught' \
    check_kept seeded "$kept" 'stamped by the check suite'
  rm -f "$kept"
  expect 'FAIL.*is not there' 'a file that is not there proves no survival' \
    check_kept seeded "$kept" 'stamped by the check suite'

  # The absence check, which a file carrying no text at all would otherwise pass on nothing
  expect '^ok' 'a word the paper does not carry reads as absent' \
    check_no_text seeded "$PAPER" 'no such words here'
  expect 'FAIL.*carries' 'a word the paper does carry is caught' check_no_text seeded "$PAPER" Prudence
  expect 'FAIL.*no text came out' 'a PDF with no text in it proves no absence' \
    check_no_text seeded "$(mktemp)" 'no such words here'

  # check_site is a composite, so its empty-directory case has to report every assertion in it.
  # One missing line here means one assertion that passes on a site serving nothing.
  local want wants=(unstyled 'no banner' 'rule is inert' 'four-colour rule is missing'
    'vanishes at night' "MyST's own mark" 'no bg-myst-bg class' 'cannot reach the PDF'
    'system sans' 'system math font' 'Plain Language Summary again' 'Elsevier parts went unchecked')
  out=$(check_site seeded "$(mktemp -d)")
  for want in "${wants[@]}"; do
    grep -q "FAIL.*$want" <<<"$out" ||
      bad "self-test: a site serving nothing did not report '$want'"
  done
  ok "self-test: a site serving no stylesheet, banner, logo or class reports all ${#wants[@]}"

  # The Elsevier parts on a page with every class, under a sheet with none of the rules,
  # then under one hiding a single part: each rule missing is reported on its own
  local ep
  ep=$(mktemp -d)
  mkdir -p "$ep/site-only"
  printf '<div class="ark-part-%s">x</div>\n' graphical-abstract biography \
    >"$ep/site-only/index.html"
  printf 'p { color: red; }\n' >"$ep/myst-theme.css"
  for want in graphical-abstract biography; do
    expect "FAIL.*not hide the $want" "a sheet with no part rules reports the $want rule missing" \
      check_elsevier_parts seeded "$ep"
  done
  printf '.ark-part-biography { display: none; }\n' >"$ep/myst-theme.css"
  expect '^ok.*hides the biography' 'a sheet hiding one part passes that part' \
    check_elsevier_parts seeded "$ep"
  printf '<div class="ark-part-graphical-abstract">x</div>\n' >"$ep/site-only/index.html"
  expect 'FAIL.*no ark-part-biography' 'a page missing a part class is caught' \
    check_elsevier_parts seeded "$ep"
  rm -rf "$ep"

  # The banner present and carrying the palette, which every other banner check accepts, with only
  # the ratio wrong: the regression a regenerated file reintroduces without moving a coordinate.
  local ratiodir
  ratiodir=$(mktemp -d)
  sed 's/ preserveAspectRatio="none"//' "$ROOT/brand/banner.svg" >"$ratiodir/banner-seeded.svg"
  expect 'FAIL.*letterbox rather than fill' 'a banner that preserves its ratio is caught' \
    check_site seeded "$ratiodir"
  rm -rf "$ratiodir"

  # A bundle left behind by an edit to the plugin source, which is the way this one goes wrong
  local stale
  stale=$(mktemp)
  printf 'export default { name: "stale" };\n' >"$stale"
  expect 'FAIL.*is stale' 'a bundle that no longer matches the plugin source is caught' \
    check_bundle seeded "$stale"
  rm -f "$stale"

  # The two ways the brand assets rot: an svg left behind by an edit to the curves or the generator,
  # and a favicon.png that stopped being the raster of the svg beside it. The unseeded tree passes,
  # which is what proves the two failures below come from the seed rather than the check.
  local brand
  brand=$(mktemp -d)
  cp "$ROOT/brand/banner.svg" "$ROOT/brand/favicon.svg" "$ROOT/brand/favicon.png" "$brand/"
  expect 'ok.*renders identically to favicon.svg' 'the tracked brand assets pass unseeded' \
    check_brand seeded "$brand"
  sed 's/#1f476b/#ff0000/' "$ROOT/brand/banner.svg" >"$brand/banner.svg"
  expect 'FAIL.*banner.svg differs from a fresh run' 'a stale banner.svg is caught' \
    check_brand seeded "$brand"
  cp "$ROOT/brand/banner.svg" "$brand/banner.svg"
  convert -size 256x256 xc:red "$brand/favicon.png"
  expect 'FAIL.*favicon.png differs from favicon.svg' 'a favicon.png that is not its svg is caught' \
    check_brand seeded "$brand"
  rm -rf "$brand"

  # check_mplstyle, against a colour the palette never declares, a cycle that stops being the four
  # curves and the blue, and a style file carrying no colour at all
  local mpl
  mpl=$(mktemp -d)
  local notebook paper
  notebook='fbaf3f ed2a7b 00adef 38b449 1f476b'
  paper='82a3cd 52759c 1f476b 002040'
  expect '^ok' 'the tracked figure palette passes unseeded' \
    check_mplstyle seeded "$ROOT/brand/ark.mplstyle" "$notebook"
  expect '^ok' 'the paper figure palette passes unseeded' \
    check_mplstyle seeded "$ROOT/brand/ark-paper.mplstyle" "$paper"
  sed 's/text.color: 48464e/text.color: 112233/' "$ROOT/brand/ark.mplstyle" >"$mpl/stray.mplstyle"
  expect 'FAIL.*never declares: 112233' 'a colour off the palette is caught' \
    check_mplstyle seeded "$mpl/stray.mplstyle" "$notebook"
  # The swap is to another palette colour, so the stray test above passes it through and the order
  # is what fails: a cycle of five declared colours in the wrong order is the way this goes wrong
  sed "s/'1f476b'/'676470'/" "$ROOT/brand/ark.mplstyle" >"$mpl/cycle.mplstyle"
  expect 'FAIL.*the figure cycle is' 'a cycle that swaps the blue for the house grey is caught' \
    check_mplstyle seeded "$mpl/cycle.mplstyle" "$notebook"
  # Each style read against the other's cycle, which is how a paper figure ends up in the bright set
  expect 'FAIL.*the figure cycle is' 'the notebook style read as the paper one is caught' \
    check_mplstyle seeded "$ROOT/brand/ark.mplstyle" "$paper"
  printf 'font.size: 10.0\n' >"$mpl/nocolour.mplstyle"
  expect 'FAIL.*no colour in' 'a style file with no colour at all is caught' \
    check_mplstyle seeded "$mpl/nocolour.mplstyle" "$notebook"

  # check_brand_json, against a file that drifted from theme.css and one that is not there
  local figjson
  figjson=$(mktemp)
  sed 's/#82a3cd/#123456/' "$ROOT/brand/ark-figures.json" >"$figjson"
  expect 'FAIL.*differs from a fresh run' 'a figure palette that drifted from theme.css is caught' \
    check_brand_json seeded "$figjson"
  rm -f "$figjson"
  expect 'FAIL.*is missing or empty' 'a figure palette that is not there is caught' \
    check_brand_json seeded "$EXAMPLES/exports/no-such-figures.json"
  expect '^ok' 'the tracked figure palette is what the generator produces' \
    check_brand_json seeded "$ROOT/brand/ark-figures.json"

  # check_measured_width, against the widths a wrong formula upstream would write. The drift case
  # above cannot be seeded this way: a regenerated copy carries the same wrong number.
  figjson=$(mktemp)
  jq '.widths_in.column = 5.5' "$ROOT/brand/ark-figures.json" >"$figjson"
  expect 'FAIL.*says 5.5in where' 'a column width the page does not measure is caught' \
    check_measured_width seeded "$PAPER" "$figjson"
  jq 'del(.widths_in.wide)' "$ROOT/brand/ark-figures.json" >"$figjson"
  expect 'FAIL.*carries no widths_in.wide' 'a width the palette omits is caught' \
    check_measured_width seeded "$PAPER" "$figjson"
  rm -f "$figjson"
  # A page carrying no words at all, which would leave the measurement with nothing to average
  local blank
  blank=$(mktemp -d)
  if printf '#set page(width: 8.5in, height: 11in)\n#rect(width: 2in, height: 1in)\n' |
    typst_seed "$blank" blank; then
    expect 'FAIL.*no text boxes came back' 'a page with no text measures no width' \
      check_measured_width seeded "$blank/blank.pdf" "$ROOT/brand/ark-figures.json"
  else
    bad "self-test: could not compile the wordless page that seeds the width check"
  fi
  rm -rf "$blank"
  expect '^ok.*widths_in.column' 'the tracked widths are what a built page measures' \
    check_measured_width seeded "$PAPER" "$ROOT/brand/ark-figures.json"

  # check_line_lightness, against a line moved off the L* its table prints and one moved close
  # enough to the line above to read as the same line at 1.5pt
  local readme
  figjson=$(mktemp)
  readme=$(mktemp)
  jq '.lines[1] = "#6f8fba"' "$ROOT/brand/ark-figures.json" >"$figjson"
  expect 'FAIL.*which the README' 'a line off the lightness its table prints is caught' \
    check_line_lightness seeded "$ROOT/README.md" "$figjson"
  jq '.lines[1] = "#587da6"' "$ROOT/brand/ark-figures.json" >"$figjson"
  sed 's/| `--ark-line-2` | `#52759c` | 48 |/| `--ark-line-2` | `#587da6` | 51 |/' "$ROOT/README.md" >"$readme"
  expect 'FAIL.*under the 17' 'two lines too close to tell apart are caught' \
    check_line_lightness seeded "$readme" "$figjson"
  jq '.lines = []' "$ROOT/brand/ark-figures.json" >"$figjson"
  expect 'FAIL.*gave no lines' 'a palette with no lines measures no lightness' \
    check_line_lightness seeded "$ROOT/README.md" "$figjson"
  expect '^ok.*lightest of the four' 'the tracked palette holds its lines apart' \
    check_line_lightness seeded "$ROOT/README.md" "$ROOT/brand/ark-figures.json"

  # check_documented_widths, against a README left behind by a margin that moved
  sed 's/5\.03/5.99/g' "$ROOT/README.md" >"$readme"
  expect 'FAIL.*README prints no 5.03' 'a README printing another inch width is caught' \
    check_documented_widths seeded "$readme" "$ROOT/brand/ark-figures.json"
  sed 's/361\.8/999.9/g' "$ROOT/README.md" >"$readme"
  expect 'FAIL.*README prints no 361.8' 'a README printing another point width is caught' \
    check_documented_widths seeded "$readme" "$ROOT/brand/ark-figures.json"
  expect '^ok.*361.8 points' 'the README prints the widths the layout produces' \
    check_documented_widths seeded "$ROOT/README.md" "$ROOT/brand/ark-figures.json"
  rm -f "$figjson" "$readme"
  rm -rf "$mpl"

  # The two ways the manifest and the imports part: a module the template reaches that the list
  # never names, which builds here and fails in a consumer's checkout, and a name the list carries
  # that nothing imports. The unseeded copy between them shows the seeds are what fail.
  local manifestdir
  manifestdir=$(mktemp -d)
  mkdir -p "$manifestdir/ark" "$manifestdir/brand"
  cp "$ROOT/template.typ" "$ROOT/econ-ark.typ" "$manifestdir/"
  cp "$ROOT"/ark/*.typ "$manifestdir/ark/"
  cp "$ROOT/brand/logo.png" "$manifestdir/brand/"
  grep -v '^  - ark/blocks.typ$' "$ROOT/template.yml" >"$manifestdir/template.yml"
  expect 'FAIL.*does not list ark/blocks.typ' 'a module missing from template.yml is caught' \
    check_template_files seeded "$manifestdir"
  cp "$ROOT/template.yml" "$manifestdir/template.yml"
  expect 'ok.*lists every file' 'the tracked manifest passes unseeded' \
    check_template_files seeded "$manifestdir"
  sed 's|^  - brand/logo.png$|  - ark/nowhere.typ\n  - brand/logo.png|' "$ROOT/template.yml" \
    >"$manifestdir/template.yml"
  expect 'FAIL.*never reaches' 'a manifest entry nothing imports is caught' \
    check_template_files seeded "$manifestdir"
  rm -rf "$manifestdir"

  # Equations that came out of KaTeX after all, then a theme that renamed the article class while
  # still serving the stylesheet, which is why that match has to be an exact token
  local sites
  sites=$(mktemp -d)
  mkdir -p "$sites/katex" "$sites/renamed"
  printf '<article class="article"><span class="katex"><span class="katex-html">v(m)</span></span></article>\n' \
    >"$sites/katex/index.html"
  expect 'FAIL.*not in Fira Math' 'a site whose equations stayed in KaTeX is caught' \
    check_site seeded "$sites/katex"
  # The same three cases against the extracted check, which both sites now call: KaTeX markup left
  # behind, a page carrying no equation at all, and the MathML that proves the plugin ran.
  expect 'FAIL.*not in Fira Math' 'KaTeX markup is caught by the math check itself' \
    check_mathml seeded "$sites/katex"
  printf '<article class="article">no equation here</article>\n' >"$sites/katex/index.html"
  expect 'FAIL.*no <math>' 'a page carrying no equation at all is caught' \
    check_mathml seeded "$sites/katex"
  printf '<article class="article"><math><mi>v</mi></math></article>\n' >"$sites/katex/index.html"
  expect 'ok.*reach the page as MathML' 'a page whose equations are MathML passes' \
    check_mathml seeded "$sites/katex"
  printf '<article class="article-grid subgrid-gap">no article token</article>\n' >"$sites/renamed/index.html"
  cp "$ROOT/theme.css" "$sites/renamed/theme-0.css"
  cp "$ROOT/brand/banner.svg" "$sites/renamed/banner-0.svg"
  expect 'FAIL.*rule is inert' 'a theme that dropped the article class is caught' \
    check_site seeded "$sites/renamed"
  rm -rf "$sites"

  # A kind list short of amsthm's plain style, which is what a hand edit to the template leaves
  local ik
  ik=$(mktemp)
  printf '#let italicKinds = ("theorem", "lemma")\n' >"$ik"
  expect "FAIL.*not amsthm's plain style" "an italic kind list short of amsthm's plain style is caught" \
    check_italic_kinds seeded "$ik"
  printf '#let italicKinds = ("theorem", "lemma", "proposition", "corollary", "conjecture", "criterion")\n' >"$ik"
  expect '^ok' 'the amsthm plain-style kind list passes' check_italic_kinds seeded "$ik"
  rm -f "$ik"

  # A check shipped with no fixture proves nothing, which is how every silent pass here arrived.
  # This reads the text of this function, so a check named nowhere above fails the run.
  local seeded_here canary
  seeded_here=$(declare -f self_test)
  sweep_fixtures() {
    local fn
    for fn in $(declare -F | sed -n 's/^declare -f \(check_[a-z_]*\)$/\1/p'); do
      # Written exemptions, never omissions: check_swatch runs through check_rule and check_ink,
      # check_side_of through check_left_of and check_right_of, and check_rail_overflow builds its
      # own paper here, so seeding it would take a second template that keeps the reviewers in.
      case $fn in check_swatch | check_side_of | check_rail_overflow) continue ;; esac
      grep -q "(^|[^a-z_])$fn([^a-z_]|$)" -E <<<"$seeded_here" ||
        bad "self-test: $fn has no fixture here, so nothing shows it can fail"
    done
  }
  sweep_fixtures
  # The sweep can quietly stop matching, which would leave it one more check reporting ok off
  # evidence it never read. The canary's name is assembled so the text above cannot seed it.
  canary=check_zz
  canary="${canary}_unseeded"
  eval "$canary() { :; }"
  if grep -q "FAIL.*$canary has no fixture" <<<"$(sweep_fixtures)"; then
    ok "self-test: the fixture sweep reports a check that nothing here seeds"
  else
    bad "self-test: the fixture sweep passed a check it was never given a fixture for"
  fi
  unset -f "$canary" sweep_fixtures
}

# python3 and perl are as load bearing as the PDF tools: a missing interpreter would leave pdf_runs
# and css_rules emitting nothing, which reads downstream as an artifact carrying nothing. The
# searches are grep's, since a runner carrying every tool above still had no rg.
for tool in myst pdftotext pdfinfo pdffonts pdftoppm pdftohtml convert python3 perl; do
  command -v "$tool" >/dev/null || { echo "missing required tool: $tool"; exit 2; }
done

if [ "${1:-}" = "--self-test" ]; then
  self_test
else
  buildlog=$(mktemp)
  # $PAPER is tracked and outside both cleaned directories, and myst exits 0 when typst writes
  # nothing. Removing it first makes a dead build read as absent rather than as last run's file,
  # which every check below would pass against. MINIMAL and TALL get this from examples/_build.
  (cd "$ROOT" && rm -rf _build examples/_build && rm -f "$PAPER" && myst build --typst) >"$buildlog" 2>&1
  check_warnings build "$buildlog"
  check_myst_errors build "$buildlog"
  rm -f "$buildlog"
  check_pdf paper "$PAPER" "${ANCHORS[@]}"
  check_pdf minimal "$MINIMAL" 'Minimal Example'
  check_pdf tall-table "$TALL" 'Case 35' 'Text after the table'
  check_breaks tall-table "$TALL" 'Case 1 A description' 'Case 35 A description'
  check_same_page tall-table "$TALL" 'Every case, one row each.' 'Case 1 A description'
  # The ten admonition kinds take four colours, so the example carries one of each and each is read
  # off the page. A kind whose rule went the wrong colour is invisible to every other check here.
  check_rule paper "$PAPER" 'Admonitions' "$ARK_BLUE"
  check_rule paper "$PAPER" 'Green' "$(ark_colour curve-4)"
  check_rule paper "$PAPER" 'Orange' "$(ark_colour curve-1)"
  check_rule paper "$PAPER" 'Pink' "$(ark_colour curve-2)"
  # Three elements MyST styles for itself, each branded through its own seam: a show rule for the
  # definition term, a wrapped subpar.grid for the panel label, and a left rule for the quotation
  check_ink paper "$PAPER" 'Perfect' "$ARK_BLUE"
  check_ink paper "$PAPER" '(a)' "$ARK_BLUE"
  check_rule paper "$PAPER" 'Prudence' "$(ark_colour rule)"
  check_left_of tall-table "$TALL" 'Widecaption' 100
  check_left_of tall-table "$TALL" 'Widetablecaption' 100
  committed=$(mktemp)
  git -C "$ROOT" show HEAD:examples/exports/paper.pdf >"$committed" 2>/dev/null
  check_tracked paper "$PAPER" "$committed"
  rm -f "$committed"
  # The suffix names the embedding, which follows the file format: the release's ttf gives a bare
  # name and its otf an Identity-H one. A machine holding both formats builds from a mixture, and
  # the mixture renders differently from either, which is how these three came to disagree once.
  check_font paper "$PAPER" FiraSans-Medium
  check_font paper "$PAPER" FiraSans-Italic
  # The weights the template asks for, each of which must come from exactly one file
  variants=$(typst fonts --variants 2>/dev/null)
  families=$(typst fonts 2>/dev/null)
  for family in "Fira Sans" "Fira Mono" "Fira Math"; do
    check_family fonts "$families" "$family"
  done
  for weight in 400 500 700; do
    check_weight_files fonts "$variants" "Fira Sans" Normal "$weight"
    check_weight_files fonts "$variants" "Fira Sans" Italic "$weight"
  done
  check_weight_files fonts "$variants" "Fira Mono" Normal 400
  check_weight_files fonts "$variants" "Fira Math" Normal 400
  check_font paper "$PAPER" FiraMath-Regular-Identity-H
  check_bundle plugin "$ROOT/plugins/fira-math.bundle.mjs"
  check_plugin_pages plugin "$ROOT/plugins/fira-math.mjs"
  check_plugin_pages plugin "$ROOT/plugins/fira-math.bundle.mjs"
  check_latex_layout plugin '{latex}'
  check_brand brand "$ROOT/brand"
  check_mplstyle brand "$ROOT/brand/ark.mplstyle" 'fbaf3f ed2a7b 00adef 38b449 1f476b'
  check_mplstyle brand "$ROOT/brand/ark-paper.mplstyle" '82a3cd 52759c 1f476b 002040'
  check_brand_json brand "$ROOT/brand/ark-figures.json"
  check_measured_width brand "$PAPER" "$ROOT/brand/ark-figures.json"
  check_line_lightness brand "$ROOT/README.md" "$ROOT/brand/ark-figures.json"
  check_documented_widths brand "$ROOT/README.md" "$ROOT/brand/ark-figures.json"
  check_template_files manifest "$ROOT"
  check_temml_pin pins "$ROOT/scripts/fonts.sh" "$ROOT/package.json"
  check_documented_config docs "$ROOT/README.md" "$ROOT/myst.yml"
  check_documented_options docs "$ROOT/README.md" "$ROOT/template.yml"
  check_no_aliases docs "$ROOT/myst.yml" "$ROOT/landing/myst.yml" "$ROOT"/examples/*.md
  check_no_early_exit_pipes suite "$ROOT/scripts/check-examples.sh"
  check_italic_kinds docs "$ROOT/ark/blocks.typ"
  check_code_palette paper "$PAPER"
  # The surface a listing sits on, read off the page rather than out of ark/brand.typ: arkTint and
  # --ark-tint are one colour authored twice, and only the pixels say whether the two agree
  check_rule paper "$PAPER" 'HARK.ConsumptionSaving.ConsIndShockModel' "$(ark_colour tint)"
  check_code_weight paper "$PAPER" bold:target_wealth bold:float \
    plain:assign_parameters plain:IndShockConsumerType plain:agent.
  check_proof_style paper "$PAPER" Concavity italic
  check_proof_style paper "$PAPER" 'Target wealth' upright
  check_rail_overflow rail
  # The links a page carries to the rest of its project: to another page, which goes to the site
  # when site_url names one and prints as text when it does not, and to a label on that page,
  # which prints as text either way because MyST never says which page holds it
  sitelinks=$(mktemp -d)
  if site_link_pages site-links "$sitelinks"; then
    check_link site-links "$sitelinks/page.pdf" supplement none
    check_link site-links "$sitelinks/page.pdf" 'Table 1' none
    check_link site-links "$sitelinks/page-site.pdf" supplement https://example.org/supplement
    check_link site-links "$sitelinks/page-site.pdf" 'Table 1' none
    # The address written without its trailing slash reaches the same page
    check_link site-links "$sitelinks/page-bare.pdf" supplement https://example.org/supplement
  fi
  rm -rf "$sitelinks"
  # The two forms of twinned_tables and the export that sets neither. The numbers in the captions
  # are what the counter give-back buys: without it the parsed copies count too, and the third
  # table reads Table 5 while MyST's own references still say Table 3.
  twins=$(mktemp -d)
  if twinned_table_pages twinned "$twins"; then
    check_pdf twinned "$twins/mixed.pdf" twinone twintwo plainthree ownrow \
      'Table 1 The first table' 'Table 2 The second table' 'Table 3 The third table' \
      'References: Table 1, Table 2, Table 3.'
    check_no_text twinned "$twins/mixed.pdf" parsedone
    check_no_text twinned "$twins/mixed.pdf" parsedtwo
    # pdftohtml names an internal destination after the file and the page, so this is a reference
    # landing on page one: the parsed copy is hidden rather than dropped and its label still resolves
    check_link twinned "$twins/mixed.pdf" 'Table 1' mixed.html#1
    # With the option unset both copies of a pair print, which is every export that came before it
    check_pdf twinned-off "$twins/mixed-off.pdf" parsedone twinone parsedtwo twintwo
    check_pdf twinned-all "$twins/pairs.pdf" twinone twintwo \
      'Table 1 The first table' 'Table 2 The second table' 'References: Table 1, Table 2.'
    check_no_text twinned-all "$twins/pairs.pdf" parsedone
    check_no_text twinned-all "$twins/pairs.pdf" parsedtwo
  fi
  rm -rf "$twins"
  # The same page with the two label options and without them: the figure crosses onto the rail
  # and the last section is lettered, or the figure stays in the column and the section is numbered
  labelled=$(mktemp -d)
  if label_option_pages labelled "$labelled"; then
    check_left_of labelled "$labelled/labelled.pdf" Widecaption 100
    check_right_of labelled "$labelled/labelled-off.pdf" Widecaption 100
    # A table named by the option widens the same way, columns and all: its caption starts at the
    # figure's edge, and the last column heading lands where widenNextFigure puts it
    check_left_of labelled "$labelled/labelled.pdf" Widetablecaption 100
    check_right_of labelled "$labelled/labelled-off.pdf" Widetablecaption 100
    check_left_of labelled "$labelled/labelled.pdf" Value 350
    check_right_of labelled-off "$labelled/labelled-off.pdf" Value 350
    check_pdf labelled "$labelled/labelled.pdf" 'Appendix A Proof of the Proposition' \
      'a reference to Appendix A and a citation'
    check_pdf labelled-off "$labelled/labelled-off.pdf" '3 Proof of the Proposition' \
      'a reference to Proof of the Proposition and a citation'
    # appendix_from replaces a marker written into the body, so the two render alike. The
    # option once set the back matter bold, and once pushed References off the foot of a page the
    # written marker kept them on, which is where this fixture holds them, 645pt down page one.
    check_low_on_page labelled "$labelled/written.pdf" References 1 630
    check_same_render labelled "$labelled/labelled.pdf" "$labelled/written.pdf"
  fi
  rm -rf "$labelled"
  # A bullet before each point, whichever form the paper wrote them in. Before keypoints took
  # as_list, the YAML form came out as bare paragraphs with no bullet.
  pages=$(mktemp -d)
  fixture_pages "$pages"
  build_fixture_pages "$pages"
  if require_pages keypoints "$pages" kp-yaml kp-block; then
    check_pdf keypoints-yaml "$pages/kp-yaml.pdf" 'Key Points' \
      '• Yamlpointone holds the first point.' '• Yamlpointtwo holds the second point.'
    check_pdf keypoints-block "$pages/kp-block.pdf" 'Key Points' \
      '• Blockpointone holds the first point.' '• Blockpointtwo holds the second point.'
  fi
  if require_pages long-appendix "$pages" long-appendix; then
    check_pdf long-appendix "$pages/long-appendix.pdf" 'Appendix A Longproof'
  fi
  # The closing Summary section moves into the front matter ahead of the first heading, while its
  # subsection is numbered under Introduction. Given a summary in the frontmatter, it is numbered 2.
  if require_pages part-heading "$pages" heading-moved heading-kept; then
    check_pdf part-heading-moved "$pages/heading-moved.pdf" \
      'Summary Summarytext closes the paper. 1 Introduction' '1.1 Detail Detailtext'
    check_no_text part-heading-moved "$pages/heading-moved.pdf" '2 Summary'
    check_pdf part-heading-kept "$pages/heading-kept.pdf" \
      'Summary Frontsummary comes from the frontmatter.' '2 Summary Summarytext closes the paper.' \
      '2.1 Detail Detailtext'
  fi
  # Nothing of the two raw LaTeX parts reaches the PDF in either form, while the body does
  if require_pages elsevier-parts "$pages" els-blocks els-front; then
    for page in blocks front; do
      check_pdf "elsevier-parts-$page" "$pages/els-$page.pdf" 'Introtext opens the body.'
      for word in Graphicaltext Biotext; do
        check_no_text "elsevier-parts-$page" "$pages/els-$page.pdf" "$word"
      done
    done
  fi
  # The attribution comes out apart from the quotation, an em dash before the name, ahead of the
  # body; the quotation's lines share one left edge and the attribution ends at the right
  epi_pages=(epi-quote-block epi-quote-front epi-plain-block epi-plain-front)
  if require_pages epigraph "$pages" "${epi_pages[@]}"; then
    for page in "${epi_pages[@]}"; do
      check_pdf "$page" "$pages/$page.pdf" 'Quotetext is what the epigraph says' \
        "read off the page. $(printf '\342\200\224') Attribname 1 Introduction"
      check_epigraph_layout "$page" "$pages/$page.pdf" Quotetext Attribname
    done
  fi
  # The page compiles: the partial sign in math italic, ENGINE in monospace, the dot in its argument
  # place, the colon-equals, both stroked brackets, an invisible strut beside its y, and no macro's
  # name in the text
  if require_pages converter-gaps "$pages" gaps; then
    check_pdf converter-gaps "$pages/gaps.pdf" "Derivtext $(printf '\360\235\234\225')" \
      "Engtext $(printf '\360\235\231\264')" "Ordtext" "($(printf '\342\213\205')," \
      "Symtext" "$(printf '\342\211\224')" "$(printf '\342\237\246')" "$(printf '\342\237\247')" \
      "and $(printf '\360\235\221\246') inline"
    for word in texttt mathord coloneqq llbracket rrbracket mathstrut; do
      check_no_text converter-gaps "$pages/gaps.pdf" "$word"
    done
    check_converter_gaps converter-gaps "$ROOT/template.typ" "$pages"/_build/temp/*/gaps.typ
  fi
  if require_pages compounds "$pages" compounds; then
    check_compound_breaks compounds "$pages/compounds.pdf"
  fi
  rm -rf "$pages"
  # The copies beside a .typ export, which a rebuild leaves as it found them. The README turns that
  # into an instruction, so a MyST release that starts refreshing them has to fail here.
  siblings=$(mktemp -d)
  if typ_export_siblings siblings "$siblings"; then
    check_kept siblings "$siblings/econ-ark.typ" 'stamped by the check suite'
  fi
  rm -rf "$siblings"
  (cd "$ROOT" && myst build --html) >/dev/null 2>&1
  # A theme pinned to a release is written as the address of its archive, which contains its name
  primarytheme=$(awk '/^  template:/ { gsub(/["'\'']/, "", $2); print $2; exit }' "$ROOT/myst.yml" |
    sed -E 's#^https://github\.com/myst-templates/([a-z-]+)/.*#\1#')
  primary="site ($primarytheme)"
  check_site "$primary" "$ROOT/_build/html"
  # article-theme draws no header and no sidebar: its whole chrome is one theme button, so the logo
  # options and the nav reach a reader only under book-theme, and only there can they be read back
  if [ "$primarytheme" = book-theme ]; then
    check_home_link "$primary" "$ROOT/_build/html"
    check_sidebar_footer "$primary" "$ROOT/_build/html"
    check_drawer_nav "$primary" "$ROOT/_build/html"
  elif [ "$primarytheme" != article-theme ]; then
    bad "$primary: myst.yml names neither theme, so the header and sidebar went unread"
  fi
  check_css_last "$primary" "$ROOT/_build/html"
  # The served copy rather than $ROOT/theme.css throughout: a build that failed to copy the
  # stylesheet leaves the source read passing about a site that carries none of it.
  check_tokens_defined "$primary" "$ROOT/_build/html/myst-theme.css"
  check_fm_label_size "$primary" "$ROOT/_build/html/myst-theme.css"
  check_token_coverage "$primary" "$ROOT/_build/html" "$ROOT/_build/html/myst-theme.css"
  check_white_chrome "$primary" "$ROOT/_build/html" "$ROOT/_build/html/myst-theme.css"
  check_dropdown_tags "$primary" "$ROOT/_build/html" "$ROOT/_build/html/myst-theme.css"
  # The stylesheet claims to dress either theme, so build the other one from a copy of the tree
  other=$(mktemp -d)
  # node_modules is linked rather than copied: the plugin has to resolve from the copy or its
  # equations come back as KaTeX, but copying it spends a tenth of a second on every run
  tar -c --exclude=_build --exclude=.git --exclude=./node_modules -C "$ROOT" . | tar -x -C "$other"
  ln -s "$ROOT/node_modules" "$other/node_modules"
  # sed -i exits 0 on no match, so "not article-theme" used to mean book-theme even when myst.yml
  # quoted the value or named neither, and the run then built one theme twice under the other's
  # heading. Take the counterpart of the value already read, then confirm the copy carries it.
  case "$primarytheme" in
    article-theme) othername=book-theme ;;
    book-theme) othername=article-theme ;;
    *) othername="" ;;
  esac
  [ -n "$othername" ] && sed -i -E "s/^(  template:).*/\1 $othername/" "$other/myst.yml"
  if [ -z "$othername" ] || ! grep -qx "  template: $othername" "$other/myst.yml"; then
    bad "site (other theme): $other/myst.yml does not name the second theme, so it went unbuilt"
  else
    (cd "$other" && myst build --html) >/dev/null 2>&1
    check_site "site ($othername)" "$other/_build/html"
    if [ "$othername" = book-theme ]; then
      check_home_link "site ($othername)" "$other/_build/html"
      check_sidebar_footer "site ($othername)" "$other/_build/html"
      check_drawer_nav "site ($othername)" "$other/_build/html"
    fi
    check_css_last "site ($othername)" "$other/_build/html"
    check_dropdown_tags "site ($othername)" "$other/_build/html" "$other/_build/html/myst-theme.css"
    check_token_coverage "site ($othername)" "$other/_build/html" "$other/_build/html/myst-theme.css"
    check_white_chrome "site ($othername)" "$other/_build/html" "$other/_build/html/myst-theme.css"
  fi
  rm -rf "$other"
  # The landing page carries no paper, so check_site's banner, equation and download checks do not
  # apply to it. What it shares with the two demos is the stylesheet, the faces and the palette.
  # _build goes first: site/public keeps every theme-<hash>.css it has built and re-emits them all.
  rm -rf "$ROOT/landing/_build"
  (cd "$ROOT/landing" && myst build --html) >/dev/null 2>&1
  landdir="$ROOT/landing/_build/html"
  check_landing landing "$landdir"
  check_home_link landing "$landdir"
  check_landing_button landing "$landdir"
  # The landing loads the plugin too, and now carries the equations that prove it ran
  check_mathml landing "$landdir"
  check_css_last landing "$landdir"
  check_tokens_defined landing "$landdir/myst-theme.css"
  check_token_coverage landing "$landdir" "$landdir/myst-theme.css"
  check_white_chrome landing "$landdir" "$landdir/myst-theme.css"
  check_landing_classes landing "$landdir" "$landdir/myst-theme.css"
  # The one that found this: a landing is exactly the page tempted to drop its contents
  check_drawer_nav landing "$landdir"
  check_css_urls landing "$landdir"
  check_css_root_urls landing "$landdir"
  check_faces_served landing "$landdir"
  check_weights_served landing "$landdir/myst-theme.css"
  check_theme_css_served landing "$landdir"
fi

exit $fail
