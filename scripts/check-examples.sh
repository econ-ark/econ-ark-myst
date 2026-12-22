#!/usr/bin/env bash
# Builds the examples and the sites, then reads what they produced: myst exits 0 even when typst
# fails, and an unresolved reference prints "??" with no message.
#
#   scripts/check-examples.sh              build, then check
#   scripts/check-examples.sh --self-test  seed each defect and confirm a check catches it
#
# Run the first form before the self-test, which reads its PDFs.

set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
THEME=$ROOT/theme.css
README=$ROOT/README.md
FIGURES=$ROOT/brand/ark-figures.json
PAPER=$ROOT/examples/exports/paper.pdf
MINIMAL=$ROOT/examples/_build/exports/minimal.pdf
TALL=$ROOT/examples/_build/exports/tall-table.pdf
NOTEBOOK_CYCLE='fbaf3f ed2a7b 00adef 38b449 1f476b'
PAPER_CYCLE='82a3cd 52759c 1f476b 002040'

# Text the paper must hold, each phrase from another feature of the template
ANCHORS=(
  'Buffer Stock Saving with Heterogeneous'
  'Materials'
  'BufferStockTheory'
  'BibTeX'
  'JEL codes'
  '2.1.1 Sources of the parameters'
  'inverts the first-order condition'
  'For everyone who waited'
  'All models are wrong'
  'Rita Referee'
  'Eddie Editor'
  'Proposition 1 (Concavity)'
  'Admonitions take a rule in the palette'
  'Declarations'
  'Carroll 1997; 2006'
  'Figure 1 shows it at that calibration'
  'References'
  'The Quarterly Journal of Economics 112 (1): 1'
  'zenodo.0000000'
  'Appendix A works through'
  'Appendix A Derivation'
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
  # A curly quote inside a listing would not parse when pasted
  "# the 1990's calibration"
)

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
AREA=suite # the prefix of every result line
W=$TMP     # the scratch directory of the running job
fail=0     # the failures so far

ok() { printf 'ok    %s: %s\n' "$AREA" "$*"; }
bad() {
  printf 'FAIL  %s: %s\n' "$AREA" "$*"
  fail=$((fail + 1))
}
# Passes when nothing failed since the count FAIL
clean() { if [ "$fail" = "$1" ]; then ok "$2"; fi; } # FAIL PASSED

have() { # FILE...
  local f
  for f; do [ -s "$f" ] || { bad "$f is missing or empty"; return 1; }; done
}

put() { # FILE LINE...
  mkdir -p "$(dirname "$W/$1")"
  printf '%s\n' "${@:2}" >"$W/$1"
}

# Runs COMMAND in the background with its own scratch directory, at most four at once
JOBS=()
job() { # AREA COMMAND...
  local n=${#JOBS[@]}
  while [ "$(jobs -rp | wc -l)" -ge 4 ]; do wait -n; done
  (
    AREA=$1 W=$TMP/$n fail=0
    mkdir "$W"
    shift
    "$@"
    echo "$fail" >"$TMP/$n.failures"
  ) >"$TMP/$n.out" 2>&1 &
  JOBS+=($!)
}

# Prints the output of each job in launch order, and fails if a job stopped before its count
report() {
  local n failures
  for n in "${!JOBS[@]}"; do
    wait "${JOBS[n]}" 2>/dev/null
    cat "$TMP/$n.out"
    failures=$(cat "$TMP/$n.failures" 2>/dev/null) || bad "job $n died before it finished"
    fail=$((fail + failures))
  done
}

# --- PDFs

page_count() { pdfinfo "$1" 2>/dev/null | awk '/^Pages:/ { print $2 }'; }

pages_with() { # PDF TEXT
  pdftotext -layout "$1" - 2>/dev/null | T=$2 awk 'BEGIN { RS = "\f" }
    { gsub(/[[:space:]]+/, " ") } index($0, ENVIRON["T"]) { print NR }'
}

# Prints one line per word: page xMin yMin xMax yMax word
words() {
  pdftotext -bbox "$1" - 2>/dev/null | awk -F'"' '/<page / { p++ }
    /<word / { w = $0; sub(/.*">/, "", w); sub(/<\/word>.*/, "", w); print p, $2, $4, $6, $8, w }'
}

# Prints one line per glyph run, tab-separated: font id, family, color, size, text
pdf_runs() {
  pdftohtml -xml -stdout "$1" 2>/dev/null | perl -0777 -ne '
    while (/<fontspec\b([^>]*)>/g) { my %a = $1 =~ /(\w+)="([^"]*)"/g; $font{$a{id}} = {%a}; }
    while (/<text[^>]*font="(\d+)"[^>]*>(.*?)<\/text>/gs) {
      my ($id, $text) = ($1, $2);
      $text =~ s/<[^>]+>//g;
      $text =~ tr/\t/ /;
      print join("\t", $id, $font{$id}{family}, uc $font{$id}{color}, $font{$id}{size}, $text), "\n";
    }'
}

# A --ark-* color of the light theme, followed through var()
ark_color() {
  local raw
  raw=$(sed -nE "/^:root[[:space:]]*\{/,/^\}/{s/^[[:space:]]*--ark-$1:[[:space:]]*(#[0-9a-fA-F]{3,8}|var\(--ark-[a-z0-9-]+\))[[:space:]]*;.*/\1/p;}" "$THEME" | head -1)
  case $raw in
    var*) ark_color "$(sed -E 's/var\(--ark-(.*)\)/\1/' <<<"$raw")" ;;
    *) tr 'a-f' 'A-F' <<<"$raw" ;;
  esac
}

check_text() { # TEXT PHRASE...
  local text phrase prime
  prime="[0-9]$(printf '\342\200\262')"
  text=$(tr -s '[:space:]' ' ' <<<"$1")
  shift
  [ -n "${text// /}" ] || { bad "no text was extracted"; return; }
  ! grep -qF '??' <<<"$text" || bad "unresolved reference: $(grep -oE '.{0,40}\?\?' <<<"$text" | head -1)"
  # Typst sets ' after a digit as a prime; the template restores the apostrophe
  ! grep -q "$prime" <<<"$text" || bad "prime in place of an apostrophe: $(grep -oE ".{0,40}$prime" <<<"$text" | head -1)"
  for phrase; do grep -qF -- "$phrase" <<<"$text" || bad "missing '$phrase'"; done
}

check_pdf() { # PDF PHRASE...
  local pdf=$1 was=$fail info
  shift
  have "$pdf" || return
  info=$(pdfinfo "$pdf" 2>/dev/null) || { bad "$pdf is not a readable PDF"; return; }
  ! grep -q '^CreationDate' <<<"$info" || bad "$pdf carries a creation timestamp, so no rebuild matches it"
  check_text "$(pdftotext "$pdf" - 2>/dev/null)" "$@"
  clean "$was" "$(basename "$pdf") holds its $# phrases, with no ??, prime or timestamp"
}

check_no_text() { # PDF WORD...
  local pdf=$1 was=$fail text word
  shift
  text=$(pdftotext "$pdf" - 2>/dev/null | tr -s '[:space:]' ' ')
  [ -n "${text// /}" ] || { bad "no text came out of $pdf"; return; }
  for word; do ! grep -qF -- "$word" <<<"$text" || bad "$(basename "$pdf") carries '$word', which it should not"; done
  clean "$was" "$(basename "$pdf") carries none of: $*"
}

check_pages() { # PDF FIRST same|later SECOND
  local a b
  a=$(pages_with "$1" "$2" | head -1)
  b=$(pages_with "$1" "$4" | tail -1)
  [ -n "$a" ] && [ -n "$b" ] && if [ "$3" = same ]; then [ "$a" = "$b" ]; else [ "$b" -gt "$a" ]; fi && ok "'$2' is on page $a and '$4' on page $b" ||
    bad "'$2' is on page ${a:-none} and '$4' on page ${b:-none}, not the $3 page"
}

# CONDITION is awk on the page, x and y, in points, where the first WORD starts
check_place() { # PDF WORD CONDITION
  local at
  at=$(words "$1" | W=$2 awk '!found && $6 == ENVIRON["W"] { found = 1; page = $1; x = $2; y = $3 }
    END { if (!found) exit 1; printf "page %d, x = %d, y = %d", page, x, y; exit !('"$3"') }') && ok "'$2' starts at $at" ||
    bad "'$2' starts at ${at:-no place} in $1, not where $3"
}

# A rule is drawn in the 20pt left of its word
check_color() { # PDF WORD COLOR left|on
  local page x y w h n
  [ -n "$3" ] || { bad "no color to look for at '$2'"; return; }
  page=
  read -r page x y w h < <(words "$1" | W=$2 awk -v where="$4" '!found && $6 == ENVIRON["W"] {
    found = 1
    s = 150 / 72
    if (where == "left") { $4 = $2; $2 -= 20; $3 -= 4; $5 += 4 }
    printf "%d %d %d %d %d\n", $1, $2 * s, $3 * s, ($4 - $2) * s, ($5 - $3) * s }')
  [ -n "$page" ] || { bad "'$2' is not in $1"; return; }
  n=$(pdftoppm -png -r 150 -f "$page" -l "$page" -x "$x" -y "$y" -W "$w" -H "$h" "$1" 2>/dev/null |
    convert png:- txt:- 2>/dev/null | grep -c "$3")
  [ "$n" -gt 0 ] && ok "$3 is at '$2', $4 ($n pixels)" ||
    bad "no $3 pixel at '$2', $4"
}

# compare prints its own errors in place of a count, so anything but 0 is a difference
same_image() {
  RAW=$(compare -metric AE "$1" "$2" null: 2>&1)
  [[ $RAW == 0 || $RAW == '0 '* ]]
}

check_same_render() { # PDF PDF
  local one=$1 two=$2 pages names dir=$W/render page was=$fail
  names="$(basename "$one") and $(basename "$two")"
  have "$one" "$two" || return
  pages=$(page_count "$one")
  [ "${pages:-0}" -gt 0 ] || { bad "$one is not a readable PDF"; return; }
  [ "$pages" = "$(page_count "$two")" ] || { bad "$names differ in length, $pages pages against $(page_count "$two")"; return; }
  ! cmp -s "$one" "$two" || { ok "$names are byte for byte the same"; return; }
  if ! diff <(pdftotext -layout "$one" -) <(pdftotext -layout "$two" -) >"$W/text.diff"; then
    bad "the text of $names differs:"
    head -20 "$W/text.diff"
    return
  fi
  rm -rf "$dir"
  mkdir "$dir"
  pdftoppm -png -r 150 "$one" "$dir/one"
  pdftoppm -png -r 150 "$two" "$dir/two"
  for page in "$dir"/one-*; do
    same_image "$page" "${page/one-/two-}" || bad "$names differ in pixels on $(basename "$page"): $RAW"
  done
  clean "$was" "$names render the same page for page"
}

# The listing prints each code color of theme.css in a mono face
check_code_palette() { # PDF
  local printed role want was=$fail
  printed=$(pdf_runs "$1" | awk -F'\t' '$2 ~ /Mono/ && $5 ~ /[^[:space:]]/ { print $3 }' | sort -u)
  [ -n "$printed" ] || { bad "no mono text in $1"; return; }
  for role in keyword comment string number ink; do
    want=$(ark_color "code-$role")
    if [ -z "$want" ]; then
      bad "theme.css declares no --ark-code-$role"
    elif ! grep -qxF -- "$want" <<<"$printed"; then
      bad "the listing prints no $role in $want, only ${printed//$'\n'/ }"
    fi
  done
  clean "$was" "the listing prints its five code colors"
}

check_code_weight() { # PDF bold|plain:TOKEN...
  local pdf=$1 was=$fail bold runs want got
  shift
  # pdftohtml names both weights FiraMono and tells them apart by the subset tag alone
  bold=$(pdffonts "$pdf" 2>/dev/null | awk '!f && $1 ~ /Mono-Bold$/ { f = 1; sub(/\+.*/, "", $1); print $1 }')
  [ -n "$bold" ] || { bad "no bold mono face in $pdf"; return; }
  runs=$(pdf_runs "$pdf" | awk -F'\t' -v bold="$bold+" '$2 ~ /Mono/ { print (index($2, bold) == 1 ? "bold" : "plain") "\t" $5 }')
  for want; do
    got=$(grep -F -- "${want#*:}" <<<"$runs" | cut -f1 | sort -u | paste -sd/)
    [ "$got" = "${want%%:*}" ] || bad "'${want#*:}' is ${got:-absent} in the listing, not ${want%%:*}"
  done
  clean "$was" "the listing weights definitions and builtins, not call sites"
}

# A plain-style statement leaves the face of its own "(Title)." run; a definition keeps it
check_proof_style() { # PDF TITLE italic|upright
  local got
  got=$(pdf_runs "$1" | awk -F'\t' -v mark="($2)." '
    !done && on && $5 ~ /[^[:space:]]/ && $4 == size { print ($1 == id ? "upright" : "italic"); done = 1 }
    !on && index($5, mark) { on = 1; id = $1; size = $4 }')
  [ "$got" = "$3" ] && ok "the $2 statement is $3" ||
    bad "the $2 statement is ${got:-absent}, not $3"
}

check_font() { # PDF FONT...
  local fonts font was=$fail
  fonts=$(pdffonts "$1" 2>/dev/null | awk 'NR > 2 { sub(/^[A-Z]*\+/, "", $1); print $1 }')
  for font in "${@:2}"; do
    grep -qxF "$font" <<<"$fonts" || bad "$1 does not embed $font, so another file served that weight"
  done
  clean "$was" "the PDF embeds ${*:2}"
}

# With no file for a weight Typst falls back; with two it takes the one it finds first
check_weight_files() { # VARIANTS "FAMILY|STYLE|WEIGHT"...
  local variants=$1 was=$fail spec family style weight n
  shift
  for spec; do
    IFS='|' read -r family style weight <<<"$spec"
    n=$(awk -v fam="$family" -v want="Style: $style, Weight: $weight," '
      /^[A-Za-z]/ { on = ($0 == fam) } on && index($0, want) { n++ } END { print n + 0 }' <<<"$variants")
    [ "$n" = 1 ] || bad "$n font files offer $family $style $weight, not one"
  done
  clean "$was" "one font file offers each of $# weights"
}

# pdftotext marks a hyphenated break with a soft hyphen. Require one, or hyphenation is off.
check_compound_breaks() { # PDF
  local text soft inside shy=$'\302\255'
  text=$(pdftotext -layout "$1" - 2>/dev/null)
  soft=$(grep -c "$shy\$" <<<"$text")
  inside=$(grep -oE "[^ ]*-[^ ]*$shy\$" <<<"$text" | paste -sd' ')
  if [ -n "$inside" ]; then
    bad "a line ends inside a hyphenated word: $inside"
  else
    [ "$soft" -gt 0 ] && ok "$soft lines end in a hyphenated break, none inside a hyphenated word" ||
      bad "no line of $1 ends in a hyphenated break"
  fi
}

# The rows from FIRST to the row of ATTR share a left edge, and ATTR ends flush right of them
check_epigraph_layout() { # PDF FIRST ATTR
  local said
  said=$(words "$1" | awk -v first="$2" -v attr="$3" '
    $6 == first { on = 1 }
    !on || last { next }
    !($3 in start) { start[$3] = $2; row[++n] = $3 }
    { end[$3] = $4 }
    $6 == attr { last = $3 }
    END {
      for (i = 1; i <= n; i++) {
        y = row[i]
        if (y == last) continue
        if (++k == 1 || start[y] < lo) lo = start[y]
        if (k == 1 || start[y] > hi) hi = start[y]
        if (end[y] > far) far = end[y]
      }
      if (k < 2 || !last) { print "no epigraph of several lines"; exit 1 }
      if (hi - lo > 0.5) { printf "the epigraph lines start from x = %d to %d\n", lo, hi; exit 1 }
      if (end[last] < far - 0.5 || start[last] < lo + 50) { print "the attribution is not flush right"; exit 1 }
      printf "%d epigraph lines share a left edge and the attribution is flush right\n", k
    }') && ok "$said" ||
    bad "$said in $1"
}

# The text is read apart from the links, so an unreadable PDF does not count as none
check_link() { # PDF WORD ADDRESS|none
  local html got
  grep -qF -- "$2" < <(pdftotext "$1" - 2>/dev/null) || { bad "'$2' is not in $1"; return; }
  html=$(pdftohtml -i -s -noframes -stdout "$1" 2>/dev/null)
  [ -n "$html" ] || { bad "pdftohtml read nothing from $1"; return; }
  # pdftohtml writes a hard space as an entity in one place and as its bytes in another
  got=$(WORD=$2 perl -0777 -ne 'while (/<a href="([^"]*)"[^>]*>(.*?)<\/a>/gs) {
    my ($href, $text) = ($1, $2);
    $text =~ s/<[^>]*>//g;
    $text =~ s/&#160;|\xc2\xa0/ /g;
    if (index($text, $ENV{WORD}) >= 0) { print $href; last; }
  }' <<<"$html")
  [ "${got:-none}" = "$3" ] && ok "'$2' links to $3" ||
    bad "'$2' links to ${got:-none}, not $3"
}

# --- Builds

check_log() { # LOG
  local was=$fail found
  have "$1" || return
  # A package's path holds colons, so the suffix is matched
  found=$(grep -aoE '─ .*\.typ:[0-9]+:[0-9]+' "$1" | grep -v '@preview/')
  [ -z "$found" ] || bad "Typst warns about files of this template: ${found//$'\n'/ }"
  found=$(grep -aF '⛔' "$1")
  [ -z "$found" ] || bad "MyST reports errors: $(head -5 <<<"$found")"
  clean "$was" "the log holds no MyST error and no Typst warning about this template"
}

check_refused() { # PDF LOG MESSAGE
  if [ -s "$1" ]; then
    bad "$(basename "$1") built, though its options cannot hold"
  else
    grep -qF -- "$3" "$2" && ok "$(basename "$1" .pdf) stops the build, saying why" ||
      bad "$1 did not build, but the log lacks '$3'"
  fi
}

check_kept() { # FILE TEXT
  have "$1" || return
  grep -qF -- "$2" "$1" && ok "$(basename "$1") still carries '$2'" ||
    bad "$(basename "$1") no longer carries '$2'"
}

# Before its imports, template.typ binds names that mystmd writes in place of TeX commands
check_converter_gaps() { # TEMPLATE PAGE
  local was=$fail names name body
  names=$(sed -n '/^\[-IMPORTS-\]/q; s/^#let \([a-z]*\) = .*/\1/p' "$1")
  body=$(grep -vE '^\s*(//|#let )' "$2" 2>/dev/null)
  [ -n "$names" ] && [ -n "$body" ] || { bad "no bindings in $1, or no page at $2"; return; }
  for name in $names; do
    grep -qw -- "$name" <<<"$body" || bad "mystmd no longer writes $name, so its binding in template.typ is dead"
  done
  clean "$was" "mystmd still writes every name template.typ binds"
}

# A raw LaTeX table with every command plugins/latex-layout.mjs strips
check_latex_layout() { # DIRECTIVE
  local was=$fail text group
  put myst.yml 'version: 1' 'project:' '  title: Fixture' '  plugins:' "    - $ROOT/plugins/latex-layout.mjs"
  put page.md --- 'title: Raw LaTeX table' 'authors:' '  - name: A Person' 'exports:' \
    '  - format: tex' '    template: null' '    output: page.tex' \
    '  - format: typst' "    template: $ROOT" '    output: page.pdf' --- '' "\`\`\`$1" \
    '\begin{table}[htbp]' '\caption{Fixture.}' '\label{tbl-fixture}' '\setlength{\tabcolsep}{4pt}' \
    '\begin{tabular}{@{}ll@{}}' '\toprule' 'Symbol & Meaning \\' '\midrule' \
    '\multicolumn{2}{@{}l}{\itshape Firstgroup} \\' '{\raggedright a\par} & Firstmeaning \\' '\addlinespace' \
    '\multicolumn{2}{@{}l}{\itshape Secondgroup} \\' 'b & Secondmeaning \\' '\bottomrule' \
    '\end{tabular}' '\end{table}' '```'
  (cd "$W" && myst build page.md --tex --typst) >"$W/log" 2>&1
  have "$W/page.tex" "$W/page.pdf" || return
  ! grep -qaF '⛔' "$W/log" || bad "MyST raised errors parsing the raw table: $(grep -aF '⛔' "$W/log" | head -3)"
  for text in '\setlength{\tabcolsep}{4pt}' '\addlinespace'; do
    grep -qF -- "$text" "$W/page.tex" || bad "the LaTeX export lost $text"
  done
  text=$(pdftotext -layout "$W/page.pdf" - 2>/dev/null)
  for group in Firstgroup Secondgroup; do
    grep -qE "^\s*$group\s*$" <<<"$text" || bad "the section row $group shares its line in the Typst PDF"
  done
  clean "$was" "a raw LaTeX table parses, keeps its commands in LaTeX and its spans in Typst"
}

# --- Generated files, configs and docs

# Other repositories load the bundle, while the site here loads the source
check_bundle() { # BUNDLE
  (cd "$ROOT" && node scripts/build-plugin.mjs "$W/fresh.mjs") >/dev/null 2>&1 || { bad "build-plugin.mjs did not run"; return; }
  cmp -s "$1" "$W/fresh.mjs" && ok "the bundle is what the plugin source produces" ||
    bad "$1 is stale: run npm run build:plugin"
}

# MyST gives a part the path of its page with a fragment, and a page may lack frontmatter
check_plugin_pages() { # PLUGIN
  local said
  put myst.yml 'version: 1' 'project:' '  title: Fixture'
  put bare.md '(sec-label)=' '# Heading' '' 'Text.'
  put page.md --- 'title: A page' --- '' 'Text.'
  if ! said=$(cd "$ROOT" && node --input-type=module -e '
    const { default: plugin } = await import(process.argv[1]);
    const run = plugin.transforms[0].plugin({}, { selectAll: () => [] });
    for (const path of process.argv.slice(2)) {
      run({ type: "root", children: [] }, { path, message: (text) => console.log(text) });
    }' "$1" "$W/page.md#parts.abstract" "$W/bare.md" 2>&1); then
    bad "node could not run $1: $said"
    return
  fi
  [ -z "$said" ] && ok "$(basename "$1") reads a part and a page with no frontmatter quietly" ||
    bad "$(basename "$1") warned on a page: $said"
}

# Runs once per job, since sampling the logo curves takes 17 seconds
generate_brand() {
  [ ! -d "$W/fresh" ] || return 0
  mkdir "$W/fresh"
  (cd "$ROOT" && uv run --no-project scripts/gen-banner.py scripts/curves-crop.svg "$W/fresh/" &&
    uv run --no-project python scripts/brand-figures.py --stdout >"$W/fresh/ark-figures.json") >/dev/null 2>&1
  if command -v rsvg-convert >/dev/null; then
    rsvg-convert "$W/fresh/favicon.svg" -o "$W/fresh/favicon.png"
  else
    inkscape "$W/fresh/favicon.svg" --export-type=png --export-filename="$W/fresh/favicon.png"
  fi >/dev/null 2>&1
}

check_brand() { # DIRECTORY
  local was=$fail file
  generate_brand
  have "$W"/fresh/{banner.svg,favicon.svg,favicon.png,ark-figures.json} || return
  for file in banner.svg favicon.svg ark-figures.json; do
    cmp -s "$1/$file" "$W/fresh/$file" || bad "$file differs from a fresh run of its generator in scripts/"
  done
  # Rasterizers agree on the pixels, never on the bytes
  same_image "$1/favicon.png" "$W/fresh/favicon.png" || bad "favicon.png is not favicon.svg: $RAW"
  clean "$was" "the brand assets are what their generators produce"
}

check_mplstyle() { # STYLE CYCLE
  local declared used stray cycle
  have "$1" || return
  declared=$(grep -oE -- '--ark-[a-z0-9-]+:[[:space:]]*#[0-9a-fA-F]{3,6}' "$THEME" | sed -E 's/.*#//; s/^(.)(.)(.)$/\1\1\2\2\3\3/' |
    tr 'A-F' 'a-f' | sort -u)
  used=$(sed 's/#.*//' "$1" | grep -oiE '\b[0-9a-f]{6}\b' | tr 'A-F' 'a-f' | sort -u)
  stray=$(comm -23 <(echo "$used") <(echo "$declared") | paste -sd' ')
  cycle=$(grep -oE "cycler\('color', \[[^]]*\]" "$1" | grep -oE '[0-9a-f]{6}' | paste -sd' ')
  if [ -n "$stray" ]; then
    bad "$1 uses colors theme.css does not declare: $stray"
  else
    [ "$cycle" = "$2" ] && ok "$(basename "$1") draws in colors theme.css declares" ||
      bad "the figure cycle of $1 is ${cycle:-none}, not $2"
  fi
}

# Measured on the page, since a wrong formula in the generator would write its own answer twice
check_widths() { # PDF FIGURES README
  local was=$fail measured key value got inches points
  have "$@" || return
  # The commonest left and right edges bound the column; a wide float starts at the leftmost word
  measured=$(words "$1" | awk '
    { l = sprintf("%.1f", $2); r = sprintf("%.1f", $4); lc[l]++; rc[r]++; if (rail == "" || l + 0 < rail) rail = l + 0 }
    END { for (v in lc) if (lc[v] > lb) { lb = lc[v]; left = v }
          for (v in rc) if (rc[v] > rb) { rb = rc[v]; right = v }
          if (NR) printf "column %.4f\nwide %.4f\n", (right - left) / 72, (right - rail) / 72 }')
  [ -n "$measured" ] || { bad "no words in $1, so no width was measured"; return; }
  while read -r key got; do
    value=$(jq -r ".widths_in.$key // empty" "$2")
    [ -n "$value" ] || { bad "$2 carries no widths_in.$key"; continue; }
    awk "BEGIN { d = $got - $value; exit !(d < 0.01 && d > -0.01) }" || bad "widths_in.$key is $value where the page measures $got"
    read -r inches points < <(awk "BEGIN { printf \"%.2f %.1f\", $value, $value * 72 }")
    grep -qF "$inches" "$3" || bad "the README does not print widths_in.$key as $inches inches"
    grep -qF "$points" "$3" || bad "the README does not print widths_in.$key as $points points"
  done <<<"$measured"
  clean "$was" "the page and the README agree on both figure widths"
}

# The README prints the L* of each line and claims 17 between neighbors
check_line_lightness() { # README FIGURES
  local was=$fail i rounded gap n=0
  have "$@" || return
  while read -r i rounded gap; do
    n=$i
    grep -qE "ark-line-$i\`[^|]*\|[^|]*\|[^0-9]*$rounded" "$1" || bad "line $i has L* $rounded, which the README does not print"
    awk "BEGIN { exit !($gap >= 17) }" || bad "lines $((i - 1)) and $i are $gap apart in L*, under 17"
  done < <(jq -r '.lines[]' "$2" | awk '
    function srgb(c) { c = strtonum("0x" c) / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ^ 2.4 }
    { y = 0.2126 * srgb(substr($0, 2, 2)) + 0.7152 * srgb(substr($0, 4, 2)) + 0.0722 * srgb(substr($0, 6, 2))
      l = y > 0.008856 ? 116 * y ^ (1 / 3) - 16 : 903.3 * y
      printf "%d %.0f %.2f\n", NR, l, (NR > 1 ? last - l : 99); last = l }')
  [ "$n" -gt 0 ] || bad "$2 lists no lines"
  clean "$was" "the $n figure lines have the L* the README prints, 17 or more apart"
}

check_temml_pin() { # FONTS PACKAGE
  local tag version
  tag=$(sed -nE 's/^TEMML_TAG=v?([^ ]+).*$/\1/p' "$1")
  version=$(jq -r '.dependencies.temml // empty' "$2" 2>/dev/null)
  [ -n "$tag" ] && [ "$tag" = "$version" ] && ok "fonts.sh and package.json both pin Temml $tag" ||
    bad "fonts.sh pins Temml '${tag:-none}' and package.json '${version:-none}'"
}

check_documented_config() { # README CONFIG
  local was=$fail block line
  block=$(awk '/^site:$/ { on = 1 } on && /^```$/ { exit } on && NF' "$1")
  [ -n "$block" ] || { bad "no site block in $1"; return; }
  while IFS= read -r line; do grep -qxF -- "$line" "$2" || bad "the README shows '$line', which $2 lacks"; done <<<"$block"
  clean "$was" "the README's site block is in myst.yml"
}

check_documented_options() { # README TEMPLATE
  local listed documented odd
  listed=$(awk '/^options:/ { on = 1; next } on && /^[a-z]/ { exit } on && /^  - id: / { print $3 }' "$2" | sort)
  documented=$(awk '/^## Options$/ { on = 1; next } on && /^## / { exit } on' "$1" | sed -nE 's/^\| `([a-z_]+)`.*/\1/p' | sort)
  [ -n "$listed" ] && [ -n "$documented" ] || { bad "no options in $2, or no option table in $1"; return; }
  odd=$(comm -3 <(echo "$listed") <(echo "$documented") | tr -d '\t' | paste -sd' ')
  [ -z "$odd" ] && ok "template.yml and the README list the same options" ||
    bad "options in template.yml or the README's table alone: $odd"
}

check_no_aliases() { # FILE...
  local hits
  have "$@" || return
  hits=$(grep -nE '"(ack|acknowledgement|acknowledgements|acknowledgment|availability|dataAvailability|data-availability|quote|plain_language_summary|plain-language-summary|plainLanguageSummary|lay_summary|lay-summary|keyPoints|key_points|key-points)"|^[[:space:]]*(author|reviewer|editor|contributor|affiliation|export|download|part|identifier|socials|image):' "$@")
  [ -z "$hits" ] && ok "the examples and configs use MyST's canonical names" ||
    bad "MyST aliases in place of canonical names: $(head -5 <<<"$hits")"
}

# grep -q exits at its first match, and pipefail reads the producer's SIGPIPE as no match
check_no_early_exit_pipes() { # SCRIPT
  local hits
  have "$1" || return
  hits=$(sed 's/#.*//' "$1" | grep -nE '(^|[^|])\| *grep +-[a-zA-Z]*q')
  [ -z "$hits" ] && ok "no pipeline ends in grep -q" ||
    bad "a pipeline ends in grep -q; use < <(...): $(head -5 <<<"$hits")"
}

check_italic_kinds() { # BLOCKS
  grep -qF '#let italicKinds = ("theorem", "lemma", "proposition", "corollary", "conjecture", "criterion")' "$1" && ok "the italic proof kinds are amsthm's plain style" ||
    bad "italicKinds in $1 is not amsthm's plain style"
}

# MyST copies only the files in template.yml, and a missing one fails only in another repository
check_template_files() { # ROOT
  local was=$fail listed needed="" next=template.typ f path odd
  listed=$(awk '/^files:/ { on = 1; next } on && /^[a-z]/ { exit } on && /^  - / { print $2 }' "$1/template.yml" | sort -u)
  [ -n "$listed" ] || { bad "no files: list in $1/template.yml"; return; }
  while [ -n "$next" ]; do
    needed=$(sort -u <<<"$needed"$'\n'"$next" | grep .)
    # An import, an image and a syntax theme each name a file relative to the one they stand in
    next=$(for f in $next; do
      while IFS= read -r path; do realpath -m --relative-to="$1" "$1/$(dirname "$f")/$path"; done < <(
        [[ $f != *.typ ]] || grep -ohE '#import "[^@"]+"|image\("[^"]+"\)|theme: "[^"]+"' "$1/$f" | sed -E 's/.*"([^"]+)".*/\1/')
    done | sort -u | comm -23 - <(echo "$needed"))
  done
  odd=$(comm -13 <(echo "$listed") <(echo "$needed") | paste -sd' ')
  [ -z "$odd" ] || bad "template.yml does not list $odd, which the template reaches"
  odd=$(comm -23 <(echo "$listed") <(echo "$needed") | paste -sd' ')
  [ -z "$odd" ] || bad "template.yml lists $odd, which the template never reaches"
  clean "$was" "template.yml lists every file the template reaches"
}

# --- Sites. Each check takes the built site and reads the sheet it serves, never the source.

site_html() { cat "$1"/index.html "$1"/*/index.html 2>/dev/null; }

# Prints one line per rule: its selectors, a tab, its body
css_rules() {
  perl -0777 -ne 's{/\*.*?\*/}{}gs;
    while (/([^{}]*)\{([^{}]*)\}/g) {
      my ($sel, $body) = ($1, $2);
      for ($sel, $body) { s/\s+/ /g; s/^ //; s/ $//; }
      print "$sel\t$body\n";
    }' "$1"
}

css_declares() { # SHEET CLASS [DECLARATION]
  grep -qP "^[^\t]*\.\Q$2\E(?![\w-])[^\t]*\t[^\t]*${3:-[a-z-]\s*:\s*[^;\s]}" < <(css_rules "$1")
}

# The page repeats every class name in the JSON of its scripts, so those go first
page_uses_class() { # PAGE CLASS
  CLS=$2 perl -0777 -ne 's{<script\b.*?</script>}{}gs; exit !/class="([^"]* )?\Q$ENV{CLS}\E( [^"]*)?"/' "$1" 2>/dev/null
}

css_tokens() { # SHEET PREFIX
  grep -ohE -- "--$2-[a-z0-9-]+[[:space:]]*:" "$1" 2>/dev/null | sed -E 's/[[:space:]]*:$//' | sort -u
}

# A leading slash is the server root, wrong under the base path of GitHub Pages
check_served_assets() { # SITE
  local was=$fail sheet url faces=0 name
  while IFS=$'\t' read -r sheet url; do
    if [[ $url == /* ]]; then
      bad "$sheet asks for $url, which 404s under a base path"
    elif [ ! -f "$(dirname "$sheet")/${url%%[?#]*}" ]; then
      bad "$sheet asks for $url, which the site does not serve"
    elif [[ $url == *EconARKSans-*.woff2 ]]; then
      faces=$((faces + 1))
    fi
  done < <(find "$1" \( -name myst-theme.css -o -path '*/fonts/*.css' \) -exec perl -ne '
    s/url\("data:[^"]*"\)|url\(data:[^)]*\)//g;
    while (/url\((["\x27]?)([^"\x27)]+)\1\)/g) { print "$ARGV\t$2\n" unless $2 =~ /^(https?:|#|%23)/; }' {} +)
  [ "$faces" -ge 4 ] || bad "the sheet names $faces Econ-ARK Sans faces the site serves, not 4"
  # Each font license requires its text with the font
  for name in FiraMath-Regular.woff2 temml.css LICENSE-{Fira,FiraMath,Temml}.txt; do
    [ -s "$1/fonts/$name" ] || bad "the site does not serve fonts/$name"
  done
  clean "$was" "the site serves every url() of its sheets, the faces, the math font and the licenses"
}

# A weight with no face of its own renders as the nearest one that has a file
check_weights_served() { # SITE
  local was=$fail tagged weight n=0
  have "$1/myst-theme.css" || return
  tagged=$(css_rules "$1/myst-theme.css" | awk -F'\t' 'match($2, /font-weight: *[0-9]+/) {
    w = substr($2, RSTART, RLENGTH); sub(/.*[: ]/, "", w); print ($1 ~ /@font-face/ ? "face" : "rule"), w }' | sort -u)
  while read -r weight; do
    n=$((n + 1))
    grep -qxF "face $weight" <<<"$tagged" || bad "the sheet asks for font-weight $weight and serves no face at it"
  done < <(sed -n 's/^rule //p' <<<"$tagged")
  [ "$n" -gt 0 ] || bad "no font-weight outside an @font-face in $1/myst-theme.css"
  clean "$was" "every weight the sheet asks for has a face"
}

check_tokens_defined() { # SITE
  local sheet=$1/myst-theme.css used missing
  used=$(grep -oE 'var\(--(ark|myst-color)-[a-z0-9-]+' "$sheet" 2>/dev/null | sed 's/^var(//' | sort -u)
  [ -n "$used" ] || { bad "$sheet reads no token, so the site is unstyled"; return; }
  missing=$(comm -23 <(echo "$used") <(css_tokens "$sheet" '(ark|myst-color)') | paste -sd' ')
  [ -z "$missing" ] && ok "the sheet declares every token it reads" ||
    bad "$sheet reads tokens it does not declare: $missing"
}

# A token with a -bg and a -text form is an admonition kind, which theme.css paints by rule.
# The 2.x themes serve _assets/root-*.css and 1.x build/_assets/app-*.css.
check_token_coverage() { # SITE
  local theme tokens kinds painted missing
  have "$1/myst-theme.css" || return
  theme=$(find "$1/_assets" "$1/build/_assets" \( -name 'root-*.css' -o -name 'app-*.css' \) 2>/dev/null | head -1)
  tokens=$(css_tokens "$theme" myst-color)
  kinds=$(comm -12 <(sed -n 's/-bg$//p' <<<"$tokens" | sort) <(sed -n 's/-text$//p' <<<"$tokens" | sort) | sed 's/--myst-color-//' | paste -sd'|')
  [ -n "$kinds" ] || { bad "no color tokens in the theme's own sheet under $1"; return; }
  painted=$(site_html "$1" | grep -oE '(bg|text|border|ring|outline|divide|placeholder|decoration|fill|stroke)-myst-[a-z0-9-]+' |
    sed -E 's/^[a-z]+-myst-//' | grep -vE "^($kinds)(-|$)" | sed 's/^/--myst-color-/' | sort -u)
  [ -n "$painted" ] || { bad "the pages under $1 paint through no token"; return; }
  missing=$(comm -23 <(echo "$painted") <(css_tokens "$1/myst-theme.css" myst-color) | paste -sd' ')
  [ -z "$missing" ] && ok "the sheet sets all $(wc -l <<<"$painted") tokens the pages paint through" ||
    bad "the sheet leaves the theme's own color on: $missing"
}


# At equal specificity, the last sheet applies
check_css_last() { # SITE
  local last
  last=$(grep -oE '<link[^>]*rel="stylesheet"[^>]*>' "$1/index.html" 2>/dev/null | grep -oE 'href="[^"]*"' | tail -1)
  [ "$last" = 'href="/myst-theme.css"' ] && ok "myst-theme.css is the last sheet the page links" ||
    bad "the last sheet the page links is ${last:-none}, so theme.css loses its ties"
}

# Without the plugin every equation comes back in KaTeX's font
check_mathml() { # SITE
  local html
  html=$(site_html "$1")
  grep -q '<math' <<<"$html" && ! grep -q 'class="katex-html"' <<<"$html" && ok "the equations are MathML" ||
    bad "no <math> under $1, or KaTeX markup on the page"
}

# The menu button opens the desktop rail's contents, which hide_toc removes at every width
check_drawer_nav() { # SITE
  local was=$fail page n=0
  for page in "$1"/index.html "$1"/*/index.html; do
    [ -f "$page" ] || continue
    n=$((n + 1))
    perl -0777 -ne 'exit !(m{myst-primary-sidebar-toc(.*?)</nav>}s && $1 =~ /<a[ >]/)' "$page" || bad "$page has no link in its contents, so the drawer is empty"
  done
  [ "$n" -gt 0 ] || bad "no page under $1"
  clean "$was" "all $n pages hold the contents the menu button opens"
}

check_home_link() { # SITE
  local link nav
  link=$(perl -0777 -ne 'print $1 if /(<a class="myst-home-link.*?<\/a>)/s' "$1/index.html" 2>/dev/null)
  nav=$(perl -0777 -ne 'print $1 if /myst-top-nav-bar(.*?)<\/nav>/s' "$1/index.html" 2>/dev/null)
  if [ -z "$link" ] || [ -z "$nav" ]; then
    bad "no myst-home-link or no myst-top-nav-bar under $1"
  elif grep -qE 'href="[a-z]+:' <<<"$link"; then
    bad "the header's logo leaves the site: $(grep -oE 'href="[^"]*"' <<<"$link" | head -1)"
  elif grep -q 'econ-ark\.org' <<<"$nav"; then
    bad "the header links econ-ark.org next to the wordmark"
  else
    grep -q 'sr-only">Made with MyST' <<<"$link" && ok "the header holds one link, to this site" ||
      bad "the header prints a name next to the wordmark"
  fi
}

# MyST wraps the mark in a <picture> only where it can write a webp
check_sidebar_footer() { # SITE
  local link
  link=$(perl -0777 -ne 'print $1 if /article footer myst-primary-sidebar-footer"(.*?)<\/a>/s' "$1/index.html" 2>/dev/null)
  if grep -q 'myst-made-with-myst' "$1/index.html" 2>/dev/null; then
    bad "the sidebar carries MyST's own badge, so primary_sidebar_footer went unread"
  else
    grep -q 'Powered by Econ-ARK' <<<"$link" && grep -q '<img' <<<"$link" && grep -q favicon <<<"$link" && ok "the sidebar footer is the Powered by Econ-ARK link with its mark" ||
      bad "the sidebar footer lacks its words or its mark: ${link:-no link}"
  fi
}

# A dropdown renders as details and every other admonition as aside
check_dropdown_tags() { # SITE
  have "$1/myst-theme.css" || return
  grep -q '<details class="myst-admonition' < <(site_html "$1") || { bad "no dropdown admonition under $1"; return; }
  ! grep -qE '(^|[ ,])aside\.myst-(admonition|proof)' "$1/myst-theme.css" && ok "admonition and proof rules reach the details form" ||
    bad "the sheet qualifies an admonition or proof with aside, which misses dropdowns"
}

# A pseudo-element draws the Summary label, which cannot inherit the size of the other two
check_fm_label_size() { # SITE
  local sizes
  have "$1/myst-theme.css" || return
  sizes=$(css_rules "$1/myst-theme.css" | awk -F'\t' '$1 ~ /myst-abstract-title|h2#summary/ && match($2, /font-size: *[^; ]+/) {
    size = substr($2, RSTART, RLENGTH); sub(/^font-size: */, "", size); if (size != "0") print size }')
  if [ "$(grep -c . <<<"$sizes")" -lt 3 ]; then
    bad "fewer than three front matter labels take a size"
  else
    sizes=$(sort -u <<<"$sizes" | paste -sd' ')
    [[ $sizes == var\(* && $sizes != *' '* ]] && ok "the front matter labels take one size, $sizes" ||
      bad "the front matter labels do not share one token: $sizes"
  fi
}

# The Elsevier template's raw LaTeX parts reach the page in a class the sheet hides
check_elsevier_parts() { # SITE
  local was=$fail part
  have "$1/site-only/index.html" "$1/myst-theme.css" || return
  for part in graphical-abstract biography; do
    page_uses_class "$1/site-only/index.html" "ark-part-$part" || bad "the site-only page has no ark-part-$part"
    css_declares "$1/myst-theme.css" "ark-part-$part" 'display:\s*none' || bad "the sheet does not hide the $part part"
  done
  clean "$was" "the sheet hides the two Elsevier parts"
}

# What theme.css hangs on in a paper's pages, and the files the paper's site must serve
check_paper_site() { # SITE
  local was=$fail html banner need
  html=$(site_html "$1")
  for need in \
    'the article class: <article[^>]*class="([^"]* )?article[ "]' \
    'the background class: class="[^"]*bg-myst-bg' \
    'the summary id: id="summary"' \
    'the anchor of the four-color rule: myst-fm-parts|id="skip-to-article"' \
    'the declaration part of two paragraphs: <div class="ark-part-declaration"><p>[^<]*</p><p>' \
    'a definition term: <dt' \
    'a quotation: <blockquote'; do
    grep -qE -- "${need#*: }" <<<"$html" || bad "the pages have lost ${need%%: *}"
  done
  for need in 'banner-*.svg' 'logo-dark-*.png' 'paper-*.pdf' favicon.ico; do
    [ -n "$(find "$1" -name "$need" -size +0)" ] || bad "the site serves no $need"
  done
  banner=$(find "$1" -name 'banner-*.svg' -exec cat {} +)
  [ -z "$banner" ] || grep -q fbaf3f <<<"$banner" || bad "the banner is not the brand's"
  [ -z "$banner" ] || grep -q 'preserveAspectRatio="none"' <<<"$banner" || bad "the banner keeps its ratio, so it letterboxes"
  clean "$was" "the pages carry the hooks of theme.css and the site serves its files"
}

# A theme without landing blocks prints "Invalid block" and exits 0
check_landing() { # SITE
  local n
  n=$(grep -o 'myst-landing-block' "$1/index.html" 2>/dev/null | wc -l)
  [ "$n" -ge 3 ] && ! grep -q 'Invalid block' "$1/index.html" && ok "the landing page renders its $n blocks" ||
    bad "$n landing blocks under $1, or one the theme rejected"
}

check_landing_classes() { # SITE
  local was=$fail class
  have "$1/myst-theme.css" || return
  for class in ark-hero ark-section ark-steps ark-ways; do
    page_uses_class "$1/index.html" "$class" || bad "the landing page does not use $class"
    css_declares "$1/myst-theme.css" "$class" || bad "the sheet does not style $class"
  done
  clean "$was" "the landing page and the sheet share all four classes"
}

# The white label needs the brand fill. The hero is excluded, since its background is already blue.
check_landing_button() { # SITE
  perl -0777 -ne 's{<script\b.*?</script>}{}gs;
    for (split /myst-landing-block/) { $found = 1 if !/ark-hero/ && /class="([^"]* )?button( [^"]*)?"/ }
    exit !$found' "$1/index.html" 2>/dev/null || { bad "no button outside the hero on the landing page"; return; }
  grep -q 'background-color: var(--myst-color-primary)' "$1/myst-theme.css" 2>/dev/null && ok "the sheet fills buttons from the brand token" ||
    bad "the sheet no longer fills .button from --myst-color-primary"
}

# --- Fixture pages

# Writes page NAME with its body from stdin and FRONT as more frontmatter
fixture() { # NAME FRONT ["FILE|option: value|..."...]
  local name=$1 front=$2 output
  shift 2
  {
    printf -- '---\ntitle: %s\nauthors:\n  - name: A Person\n%s' \
      "${TITLE:-A fixture page with a title long enough to take a second line}" "${front:+$front$'\n'}"
    echo 'exports:'
    for output in "${@:-$name.pdf}"; do
      printf '  - format: typst\n    template: %s\n    output: %s\n' "$ROOT" "${output//|/$'\n    '}"
    done
    printf -- '---\n\n'
    cat
  } >"$W/$name.md"
}

check_converged() { # LOG
  if grep -qF 'did not converge' "$1"; then bad "a fixture did not converge"; else ok "every fixture converges"; fi
}

build_fixtures() {
  put myst.yml 'version: 1' 'project:' '  title: Fixtures'
  (cd "$W" && myst build ./*.md --typst) >"$W/log" 2>&1
}

table() { # CAPTION LABEL CELL
  printf ':::{table} %s\n:label: %s\n\n| Case | A description of the case | Value |\n| ---- | ---- | ----- |\n| %s | The case | 1 |\n:::\n\n' "$@"
}
raw_table() { # CAPTION CELL [fullwidth]
  printf ':::{raw:typst}\n#%s[#figure(table(columns: 2, [Case], [Value], [%s], [1]), caption: [%s], kind: table)]\n:::\n\n' "${3:-}" "$2" "$1"
}

EPIGRAPH='Quotetext is what the epigraph says, at a length that runs well past one line of its narrow'
EPIGRAPH+=' measure, so the start of each line can be read off the page.'
INTRO=$'# Introduction\n\nIntrotext opens the body.\n'
COMPOUNDS='the policy is index-monotone in assets and state-dependent in income, and the buffer-stock'
COMPOUNDS+=' target rises with impatience-adjusted returns, so the index-monotone ordering holds for'
COMPOUNDS+=' every well-behaved calibration of the precautionary-saving model.'

write_fixtures() {
  local pair body appendix i lead='' form
  # MyST writes a link to another page as a path, and keeps a label that the PDF lacks
  fixture links '' links.pdf 'links-slash.pdf|site_url: https://example.org/' 'links-bare.pdf|site_url: https://example.org' <<'PAGE'
A link to the [supplement](supplement.md), and a reference to its table: [](#tbl-summary).
PAGE
  { printf -- '---\ntitle: The supplement\n---\n\n'; table 'A summary' tbl-summary One; } >"$W/supplement.md"

  # A generated table arrives as the float MyST parses and as its Typst twin
  pair=$(table 'The first table' tbl-one parsedone; raw_table 'The first table' twinone
    table 'The second table' tbl-two parsedtwo; raw_table 'The second table' twintwo fullwidth)
  { echo "$pair"; echo; raw_table 'A table of its own' ownrow; table 'The third table' tbl-three plainthree
    echo 'References: [](#tbl-one), [](#tbl-two), [](#tbl-three).'; } |
    fixture mixed '' mixed.pdf
  # Captions that open alike, as those of a panel A and a panel B do
  { table 'Estimated coefficients from the baseline specification, by province' tbl-one parsedone
    raw_table 'Estimated coefficients from the baseline specification, by year' strayrow; } |
    fixture notwin '' notwin.pdf

  # Enough pairs to exhaust Typst's five layout passes when one of them goes to finding the twins
  { for i in $(seq 14); do
    table "Pair $i" "tbl-pair-$i" "parsed$i"
    raw_table "Pair $i" "twin$i" fullwidth
    printf 'A line on [](#tbl-pair-%s).\n\n' "$i"
  done; } | fixture many '' many.pdf

  # The citation prints a bibliography at the foot of page one, and the parts wrap, so a style
  # that leaks from the appendix marker moves a line
  put refs.bib '@article{Fixture2026,' '  author = {A Person},' '  title = {A Work},' '  journal = {A Journal},' '  year = {2026},' '}'
  body=$(
    printf '## A section\n\n:::{figure} https://placehold.co/600x120.png\n:label: fig-wide\n:width: 100%%\nWidecaption spans the margin rail and the text column.\n:::\n\n'
    table 'Widetablecaption starts at the same edge as the figure above.' tbl-wide One
    printf '## A second section\n\nText, with a reference to [](#app-proofs) and a citation [@Fixture2026].\n\n'
    printf '+++ {"part": "%s"}\n\n%s, in a sentence that runs on far enough to wrap onto a second line of the page and be measured there.\n\n' \
      declaration 'The authors declare no competing interests' acknowledgments 'Thanks to the reader' \
      data_availability 'The data are available on request'
    printf '+++\n'
  )
  appendix=$'\n\n(app-proofs)=\n## Proof of the Proposition\n\nThe proof.'
  fixture labelled $'bibliography:\n  - refs.bib' 'labelled.pdf|wide_figures: fig-wide, tbl-wide|appendix_from: app-proofs' \
    labelled-off.pdf <<<"$body$appendix"
  fixture written $'bibliography:\n  - refs.bib' 'written.pdf|wide_figures: fig-wide, tbl-wide' \
    <<<"$body"$'\n\n:::{raw:typst}\n#metadata(none) <appendix>\n:::'"$appendix"
  fixture unknown '' 'unknown.pdf|wide_figures: fig-nowhere' <<<"$INTRO"
  fixture nested '' 'nested.pdf|appendix_from: app-nested' <<<$':::{raw:typst}\n#block[= Nested <app-nested>]\n:::'
  # A body of more nodes than the 10,000 rounds Typst allows a while loop
  { for i in $(seq 900); do printf 'Paragraph %s has _emphasis_, math $x + y$, **weight** and $z$ too.\n\n' "$i"; done
    printf '(app-long)=\n# Longproof\n\nText.\n'; } | fixture long-appendix '' 'long-appendix.pdf|appendix_from: app-long'

  fixture kp-front $'keypoints:\n  - Pointone holds the first point.\n  - Pointtwo holds the second point.' <<<"$INTRO"
  fixture kp-block '' <<<$'+++ {"part": "keypoints"}\n\n- Pointone holds the first point.\n- Pointtwo holds the second point.\n\n+++\n\n'"$INTRO"

  # MyST takes a closing Summary section as the summary part unless the frontmatter has one
  body=$INTRO$'\n# Summary\n\nSummarytext closes the paper.\n\n## Detail\n\nDetailtext sits under the summary.'
  fixture heading-moved '' <<<"$body"
  fixture heading-kept 'summary: Frontsummary comes from the frontmatter.' <<<"$body"

  local -A epigraph=([quote]="> $EPIGRAPH"$'\n>\n> -- Attribname' [plain]="$EPIGRAPH"$'\n\n--- Attribname')
  for form in quote plain; do
    fixture "epi-$form-block" '' <<<$'+++ {"part": "epigraph"}\n\n'"${epigraph[$form]}"$'\n\n+++\n\n'"$INTRO"
    fixture "epi-$form-front" $'epigraph: |\n'"$(sed 's/^/  /' <<<"${epigraph[$form]}")" <<<"$INTRO"
  done

  # TeX the converter writes as names Typst lacks. An unbound one stops the compile.
  fixture gaps '' <<'PAGE'
Derivtext $\partial v / \partial a$ inline.

$$
\frac{\partial^2 v}{\partial a^2} = 0
$$

Engtext $\texttt{ENGINE}_k$ and Ordtext $T(\mathord{\cdot}, x)$ inline.

Symtext $a \coloneqq b$ and $\llbracket x \rrbracket$ and $\mathstrut y$ inline.
PAGE

  # A longer first word moves the line breaks of each paragraph. The title, with no short_title,
  # is longer than a line of the running header.
  for i in $(seq 30); do
    lead+=x
    printf 'Lead%s %s\n\n' "$lead" "$COMPOUNDS"
  done | TITLE="Longtitle opens $(printf 'a title of many more words %.0s' {1..6})Titleend" fixture compounds ''

  fixture els-block '' <<<"$INTRO"$'\n+++ {"part": "graphical_abstract"}\n\nGraphicaltext stays out.\n\n+++ {"part": "biography"}\n\nBiotext stays out.\n\n+++'
  fixture els-front $'parts:\n  graphical_abstract: Graphicaltext stays out.\n  biography: Biotext stays out.' <<<"$INTRO"

  # More reviewers than the rail holds, which would otherwise climb over the logo
  fixture rail "$(echo 'reviewers:'; seq -f '  - name: Reviewer Number %g' 60)" <<<"$INTRO"
}

run_fixtures() {
  local form
  write_fixtures
  build_fixtures

  check_link "$W/links.pdf" supplement none
  check_link "$W/links.pdf" 'Table 1' none
  check_link "$W/links-slash.pdf" supplement https://example.org/supplement
  check_link "$W/links-slash.pdf" 'Table 1' none
  check_link "$W/links-bare.pdf" supplement https://example.org/supplement

  # A parsed copy that still counted would make the third table Table 5
  check_pdf "$W/mixed.pdf" twinone twintwo plainthree ownrow 'Table 1 The first table' 'Table 2 The second table' \
    'Table 3 The third table' 'References: Table 1, Table 2, Table 3.'
  check_no_text "$W/mixed.pdf" parsedone parsedtwo
  check_link "$W/mixed.pdf" 'Table 1' mixed.html#1
  check_pdf "$W/notwin.pdf" parsedone strayrow
  check_pdf "$W/many.pdf" 'Table 14 Pair 14' twin14 'A line on Table 14.'
  check_no_text "$W/many.pdf" parsed1 parsed14
  check_converged "$W/log"
  check_refused "$W/unknown.pdf" "$W/log" 'wide_figures names fig-nowhere'
  check_refused "$W/nested.pdf" "$W/log" 'app-nested, a heading nested inside another element'

  # The text column starts at x = 153pt and the rail at 68pt
  for form in Widecaption Widetablecaption; do
    check_place "$W/labelled.pdf" "$form" 'x < 100'
    check_place "$W/labelled-off.pdf" "$form" 'x > 100'
  done
  check_place "$W/labelled.pdf" Value 'x < 350'
  check_place "$W/labelled-off.pdf" Value 'x > 350'
  check_pdf "$W/labelled.pdf" 'Appendix A Proof of the Proposition' 'a reference to Appendix A and a citation'
  check_pdf "$W/labelled-off.pdf" '3 Proof of the Proposition' 'a reference to Proof of the Proposition and a citation'
  # Low on page one, so a marker that adds space pushes References to page two
  check_place "$W/written.pdf" References 'page == 1 && y >= 630'
  check_same_render "$W/labelled.pdf" "$W/written.pdf"
  check_pdf "$W/long-appendix.pdf" 'Appendix A Longproof'

  for form in front block; do
    check_pdf "$W/kp-$form.pdf" 'Key Points' '• Pointone holds the first point.' '• Pointtwo holds the second point.'
    check_pdf "$W/els-$form.pdf" 'Introtext opens the body.'
    check_no_text "$W/els-$form.pdf" Graphicaltext Biotext
  done
  check_pdf "$W/heading-moved.pdf" 'Summary Summarytext closes the paper. 1 Introduction' '1.1 Detail Detailtext'
  check_no_text "$W/heading-moved.pdf" '2 Summary'
  check_pdf "$W/heading-kept.pdf" 'Summary Frontsummary comes from the frontmatter.' \
    '2 Summary Summarytext closes the paper.' '2.1 Detail Detailtext'
  for form in quote-block quote-front plain-block plain-front; do
    check_pdf "$W/epi-$form.pdf" 'Quotetext is what the epigraph says' \
      "read off the page. $(printf '\342\200\224') Attribname 1 Introduction"
    check_epigraph_layout "$W/epi-$form.pdf" Quotetext Attribname
  done

  # A binding of the wrong form prints the macro's name
  check_pdf "$W/gaps.pdf" 'Derivtext 𝜕' 'Engtext 𝙴' Ordtext '(⋅,' Symtext '≔' '⟦' '⟧' 'and 𝑦 inline'
  check_no_text "$W/gaps.pdf" texttt mathord coloneqq llbracket rrbracket mathstrut
  check_converter_gaps "$ROOT/template.typ" "$W"/_build/temp/*/gaps.typ
  check_compound_breaks "$W/compounds.pdf"
  # The running header cuts the title before its last word
  check_pages "$W/compounds.pdf" 'Longtitle opens' same Titleend
  check_pages "$W/compounds.pdf" Titleend later 'Longtitle opens'
  check_place "$W/rail.pdf" Number 'x > 150'
}

# The README tells consumers to delete the copies that MyST puts next to a .typ export: a rebuild
# keeps them
run_siblings() {
  fixture page '' page.typ <<<"$INTRO"
  build_fixtures
  have "$W/page.typ" "$W/econ-ark.typ" || return
  echo '// stamped' >>"$W/econ-ark.typ"
  rm "$W/page.typ"
  build_fixtures
  have "$W/page.typ" && check_kept "$W/econ-ark.typ" '// stamped'
}

# --- Main run

# A failed build must not leave the old PDF, which every check would accept
run_build() {
  (cd "$ROOT" && rm -rf _build examples/_build && rm -f "$PAPER" && myst build --typst) >"$W/log" 2>&1
  check_log "$W/log"
}

run_paper() {
  local variants
  check_pdf "$PAPER" "${ANCHORS[@]}"
  check_pdf "$MINIMAL" 'Minimal Example'
  check_pdf "$TALL" 'Case 35' 'Text after the table'
  check_pages "$TALL" 'Case 1 A description' later 'Case 35 A description'
  check_pages "$TALL" 'Every case, one row each.' same 'Case 1 A description'
  check_place "$TALL" Widecaption 'x < 100'
  check_place "$TALL" Widetablecaption 'x < 100'
  # One admonition for each of the four colors
  check_color "$PAPER" Admonitions "$(ark_color blue)" left
  check_color "$PAPER" Green "$(ark_color curve-4)" left
  check_color "$PAPER" Orange "$(ark_color curve-1)" left
  check_color "$PAPER" Pink "$(ark_color curve-2)" left
  check_color "$PAPER" Prudence "$(ark_color rule)" left
  check_color "$PAPER" HARK.ConsumptionSaving.ConsIndShockModel "$(ark_color tint)" left
  check_color "$PAPER" Perfect "$(ark_color blue)" on
  check_color "$PAPER" '(a)' "$(ark_color blue)" on
  check_code_palette "$PAPER"
  check_code_weight "$PAPER" bold:target_wealth bold:float plain:assign_parameters plain:IndShockConsumerType plain:agent.
  check_proof_style "$PAPER" Concavity italic
  check_proof_style "$PAPER" 'Target wealth' upright
  # The suffix marks an otf; a machine with both formats renders a mixture
  check_font "$PAPER" FiraSans-Medium FiraSans-Italic FiraMath-Regular-Identity-H
  variants=$(typst fonts --variants 2>/dev/null)
  check_weight_files "$variants" 'Fira Sans|'{Normal,Italic}'|'{400,500,700} 'Fira Mono|Normal|400' 'Fira Math|Normal|400'
  git -C "$ROOT" show HEAD:examples/exports/paper.pdf >"$W/committed.pdf" 2>/dev/null
  check_same_render "$PAPER" "$W/committed.pdf"
  check_widths "$PAPER" "$FIGURES" "$README"
}

run_sources() {
  check_bundle "$ROOT/plugins/fira-math.bundle.mjs"
  check_plugin_pages "$ROOT/plugins/fira-math.mjs"
  check_plugin_pages "$ROOT/plugins/fira-math.bundle.mjs"
  check_mplstyle "$ROOT/brand/ark.mplstyle" "$NOTEBOOK_CYCLE"
  check_mplstyle "$ROOT/brand/ark-paper.mplstyle" "$PAPER_CYCLE"
  check_line_lightness "$README" "$FIGURES"
  check_template_files "$ROOT"
  check_temml_pin "$ROOT/scripts/fonts.sh" "$ROOT/package.json"
  check_documented_config "$README" "$ROOT/myst.yml"
  check_documented_options "$README" "$ROOT/template.yml"
  check_no_aliases "$ROOT/myst.yml" "$ROOT/landing/myst.yml" "$ROOT"/examples/*.md
  check_no_early_exit_pipes "${BASH_SOURCE[0]}"
  check_italic_kinds "$ROOT/ark/blocks.typ"
}

run_site() { # PROJECT PORT THEME paper|landing
  local site=$1/_build/html check
  local -a checks=(served_assets weights_served tokens_defined token_coverage css_last mathml)
  # article-theme does not draw a header or a sidebar
  [ "$3" != book-theme ] || checks+=(home_link sidebar_footer drawer_nav)
  if [ "$4" = paper ]; then
    checks+=(paper_site elsevier_parts dropdown_tags fm_label_size)
  else
    checks+=(landing landing_classes landing_button)
  fi
  # MyST keeps every sheet it ever built. A port each, since builds that start together can pick
  # the same free one.
  (cd "$1" && rm -rf _build && myst build --html --port "$2") >"$W/log" 2>&1
  have "$site/index.html" || { tail -15 "$W/log"; return; }
  for check in "${checks[@]}"; do "check_$check" "$site"; done
}

# The paper's site under the theme myst.yml does not name, built from a copy of the tree
run_other_site() { # PORT THEME
  mkdir "$W/copy"
  tar -c --exclude=_build --exclude=.git --exclude=./node_modules --exclude=./submodules -C "$ROOT" . | tar -x -C "$W/copy"
  ln -s "$ROOT/node_modules" "$W/copy/node_modules"
  sed -i -E "s/^(  template:).*/\1 $2/" "$W/copy/myst.yml"
  run_site "$W/copy" "$1" "$2" paper
}

main() {
  local theme other
  job build run_build
  job fixtures run_fixtures
  job brand check_brand "$ROOT/brand"
  job landing run_site "$ROOT/landing" 3010 book-theme landing
  # The rest reads what the first job builds, the paper's PDF that the sites serve included
  wait "${JOBS[0]}" 2>/dev/null
  # A pinned theme is the address of its archive, which holds its name
  theme=$(sed -nE '/^  template:/{s/.*(article-theme|book-theme).*/\1/p;q;}' "$ROOT/myst.yml")
  case $theme in
    article-theme) other=book-theme ;;
    book-theme) other=article-theme ;;
    *) bad "myst.yml names neither theme, so its sites went unbuilt" ;;
  esac
  if [ -n "$theme" ]; then
    job "site ($theme)" run_site "$ROOT" 3020 "$theme" paper
    job "site ($other)" run_other_site 3030 "$other"
  fi
  job paper run_paper
  job sources run_sources
  job siblings run_siblings
  job latex check_latex_layout '{latex}'
  report
}

# --- Self-test

expect() { # REGEX LABEL COMMAND...
  local want=$1 label=$2 out
  shift 2
  out=$("$@")
  grep -qE -- "$want" <<<"$out" && ok "$label" ||
    bad "$label; the check said: ${out//$'\n'/ | }"
}
caught() { expect "^FAIL.*$1" "${@:2}"; } # REGEX LABEL COMMAND...
passes() { expect '^ok' "$1" no_failure "${@:2}"; } # LABEL COMMAND...
no_failure() { # COMMAND..., its failures alone when it has any
  local out
  out=$("$@")
  grep '^FAIL' <<<"$out" || echo "$out"
}

typst_seed() { # NAME, source on stdin
  cat >"$W/$1.typ"
  typst compile "$W/$1.typ" "$W/$1.pdf" >/dev/null 2>&1
}

seed_text() {
  local good
  expect '^ok$' 'expect reports output that matches' echo ok
  expect '^FAIL' 'expect reports output that does not match' expect cannot-match unreachable echo ok
  expect '^FAIL' 'a FAIL beside an ok does not pass' passes unreachable printf 'ok\nFAIL\n'

  good=$(pdftotext "$PAPER" -)
  caught unresolved 'a literal ?? is caught' check_text "$good See Section ??."
  caught prime 'a prime after a digit is caught' check_text "$good Table 1$(printf '\342\200\262')s parameters."
  caught "missing 'Proposition 1" 'a missing anchor is caught' check_text "${good//Proposition 1 (Concavity)/}" "${ANCHORS[@]}"
  caught 'missing or empty' 'a missing PDF is caught' check_pdf "$W/gone.pdf"
  echo 'A page.' | typst_seed stamped
  caught 'creation timestamp' 'a creation timestamp is caught' check_pdf "$W/stamped.pdf" 'A page.'
  put junk.pdf 'not a pdf'
  caught 'not a readable PDF' 'a file that is not a PDF is caught' check_pdf "$W/junk.pdf"

  passes 'a word the paper does not carry reads as absent' check_no_text "$PAPER" 'no such words here'
  caught carries 'a word the paper does carry is caught' check_no_text "$PAPER" Prudence
  caught 'no text came out' 'a PDF with no text proves no absence' check_no_text "$W/junk.pdf" x

  caught 'not the later page' 'a table that stays on one page is caught' \
    check_pages "$PAPER" 'Discount factor' later 'Relative risk aversion'
  caught 'not the same page' 'an orphaned caption is caught' \
    check_pages "$TALL" 'Every case, one row each.' same 'Case 35 A description'
  caught 'page none' 'text on no page is caught' check_pages "$TALL" 'no such words' same 'nor these'

  passes 'a word inside its limits passes' check_place "$PAPER" References 'page == 3 && y >= 250'
  caught 'not where page' 'a word above its floor is caught' check_place "$PAPER" References 'page == 3 && y >= 600'
  caught 'not where x < 100' 'a figure left at text width is caught' check_place "$PAPER" Baseline 'x < 100'
  caught 'not where x > 500' 'a caption read from the wrong side is caught' check_place "$PAPER" Baseline 'x > 500'
  caught 'at no place' 'a word the PDF does not carry has no place' check_place "$PAPER" Widecaption 'x < 100'

  passes 'a link the paper carries is read back' check_link "$PAPER" arXiv:2609.00000 https://arxiv.org/abs/2609.00000
  passes 'a word under no link reads as none' check_link "$PAPER" Discount none
  passes 'a word whose link text holds a hard space is read back' check_link "$PAPER" 'Carroll 1997' paper.html#3
  caught 'links to https://arxiv' 'a word that does carry a link is caught' check_link "$PAPER" arXiv:2609.00000 none
  caught 'is not in' 'a word the paper does not carry has no link' check_link "$PAPER" 'no such words here' https://example.org/
}

seed_style() {
  local listing
  caught 'no color' 'a color check with no color is caught' check_color "$PAPER" Prudence '' left
  caught 'pixel.*left' 'a missing rule is caught' check_color "$PAPER" Discount "$(ark_color blue)" left
  caught 'pixel.*on' 'an unbranded word is caught' check_color "$PAPER" Discount "$(ark_color blue)" on
  caught 'is not in' 'a word the PDF does not carry has no color' check_color "$PAPER" Widecaption "$(ark_color blue)" on

  caught 'no mono text' 'a PDF with no listing is caught' check_code_palette "$MINIMAL"
  put undeclared.css "$(grep -v -- '--ark-code-number:' "$THEME")"
  put recolored.css "$(sed -E 's/--ark-code-number:[^;]*/--ark-code-number: #010203/' "$THEME")"
  THEME=$W/undeclared.css caught 'no --ark-code-number' 'a role theme.css stopped declaring is caught' check_code_palette "$PAPER"
  THEME=$W/recolored.css caught 'no number in #010203' 'a role the PDF prints in another color is caught' check_code_palette "$PAPER"

  caught 'no bold mono face' 'a PDF with no bold mono face is caught' check_code_weight "$MINIMAL" bold:target_wealth
  caught 'is bold' 'a definition expected plain is caught' check_code_weight "$PAPER" plain:target_wealth
  caught 'is plain' 'a call site expected bold is caught' check_code_weight "$PAPER" bold:assign_parameters
  caught 'is absent' 'a token the listing never carries is caught' check_code_weight "$PAPER" bold:no_such_function

  caught 'is italic' 'a plain-style statement read as upright is caught' check_proof_style "$PAPER" Concavity upright
  caught 'is upright' 'a definition-style statement read as italic is caught' check_proof_style "$PAPER" 'Target wealth' italic
  caught 'is absent' 'a proof title the PDF never carries is caught' check_proof_style "$PAPER" 'No Such Block' italic

  caught 'does not embed' 'a weight that resolved to another font file is caught' check_font "$PAPER" FiraSans-Black
  listing=$'\n      Style: Normal, Weight: 500, Stretch'
  passes 'one file for a weight passes' check_weight_files "Fira Sans$listing" 'Fira Sans|Normal|500'
  caught '0 font files offer Fira Math' 'a missing font family is caught' check_weight_files "Fira Sans$listing" 'Fira Math|Normal|500'
  caught '2 font files' 'two files offering one weight is caught' check_weight_files "Fira Sans$listing$listing" 'Fira Sans|Normal|500'

  epigraph_seed() { # NAME ALIGNMENT TEXT ALIGNMENT
    printf '#set page(width: 300pt, height: auto, margin: 20pt)\n#align(%s)[%s]\n\n#align(%s)[#sym.dash.em Attribname]\n' "${@:2}" | typst_seed "$1"
  }
  epigraph_seed good left "$EPIGRAPH" right
  epigraph_seed ragged right "$EPIGRAPH" right
  epigraph_seed beside left "$EPIGRAPH" left
  epigraph_seed short left Quotetext right
  passes 'an epigraph set from one left edge passes' check_epigraph_layout "$W/good.pdf" Quotetext Attribname
  caught 'lines start from' 'an epigraph with every line flush right is caught' check_epigraph_layout "$W/ragged.pdf" Quotetext Attribname
  caught 'not flush right' 'an attribution set at the left is caught' check_epigraph_layout "$W/beside.pdf" Quotetext Attribname
  caught 'no epigraph of several' 'a one-line epigraph proves nothing' check_epigraph_layout "$W/short.pdf" Quotetext Attribname

  hyphen_seed() { # NAME RULE
    printf '#set page(width: 116pt, height: auto, margin: 10pt)\n#set par(justify: true)\n%s\n%s\n' "$2" "$COMPOUNDS" | typst_seed "$1"
  }
  hyphen_seed ruled "$(grep -m1 'set text(hyphenate: false)' "$ROOT/ark/typography.typ" | sed 's/^ *show/#show/')"
  hyphen_seed bare ''
  hyphen_seed off '#set text(hyphenate: false)'
  passes 'hyphenated words that break only at their hyphens pass' check_compound_breaks "$W/ruled.pdf"
  caught 'inside a hyphenated word' 'a line ending inside a hyphenated word is caught' check_compound_breaks "$W/bare.pdf"
  caught 'no line of' 'a column with hyphenation off proves nothing' check_compound_breaks "$W/off.pdf"
}

seed_render() {
  local weight
  for weight in 400 700; do
    printf '#set text(font: "Fira Sans", weight: %s)\nSame words either way.\n' "$weight" | typst_seed "w$weight"
  done
  cp "$W/w400.pdf" "$W/other-bytes.pdf"
  echo '% a comment' >>"$W/other-bytes.pdf"
  passes 'one render in other bytes passes' check_same_render "$W/w400.pdf" "$W/other-bytes.pdf"
  caught 'differ in pixels' 'the same words at another weight are caught' check_same_render "$W/w400.pdf" "$W/w700.pdf"
  echo 'Other words.' | typst_seed other
  caught 'the text of' 'a stale tracked PDF is caught' check_same_render "$W/w400.pdf" "$W/other.pdf"
  caught 'differ in length' 'two PDFs of different lengths are caught' check_same_render "$PAPER" "$W/other.pdf"
  put junk.pdf 'not a pdf'
  : >"$W/empty.pdf"
  caught 'not a readable PDF' 'two unreadable PDFs are no match' check_same_render "$W/junk.pdf" "$W/junk.pdf"
  caught 'missing or empty' 'two empty PDFs are no match' check_same_render "$W/empty.pdf" "$W/empty.pdf"
  caught 'missing or empty' 'a render that is not there is caught' check_same_render "$PAPER" "$W/gone.pdf"
}

seed_builds() {
  local out
  put log 'warning: document did not converge within five attempts'
  caught 'did not converge' 'a layout that never settles is caught' check_converged "$W/log"
  put log 'Built many.md in 412 ms.'
  passes 'a log without the warning passes' check_converged "$W/log"
  put log 'warning: unknown variable' '  ┌─ econ-ark.typ:12:3' 'warning: no whitespace' '  ┌─ @preview/scienceicons:0.1.0/index.typ:2:20'
  caught 'econ-ark.typ:12:3' 'a build warning about this template is caught' check_log "$W/log"
  put log 'warning: no whitespace' '  ┌─ @preview/scienceicons:0.1.0/index.typ:2:20' '📖 Built econ-ark.md in 412 ms.'
  passes "a package's own warnings pass" check_log "$W/log"
  put log '⛔ errored: dropped footnote' $'truncated: \342\233'
  caught 'dropped footnote' 'an error is read out of a log holding invalid UTF-8' check_log "$W/log"
  : >"$W/log"
  caught 'missing or empty' 'an empty build log is caught' check_log "$W/log"

  put built.pdf x
  put log 'the message'
  passes 'a page the template refuses passes' check_refused "$W/gone.pdf" "$W/log" 'the message'
  caught 'cannot hold' 'a page that built past its bad option is caught' check_refused "$W/built.pdf" "$W/log" 'the message'
  caught 'log lacks' 'a build that failed for another reason is caught' check_refused "$W/gone.pdf" "$W/log" 'another message'

  passes 'a file still carrying its line passes' check_kept "$W/log" 'the message'
  caught 'no longer carries' 'a file that lost the line is caught' check_kept "$W/log" stamped
  caught 'missing or empty' 'a file that is not there proves no survival' check_kept "$W/gone" stamped

  put template.typ '#let diff = sym.partial' '#let texttt = math.mono' '' '[-IMPORTS-]'
  put page.typ '// texttt in a comment' '#let texttt = math.mono' '$diff v$'
  put both.typ '$diff v texttt(x)$'
  passes 'names the generated page writes pass' check_converter_gaps "$W/template.typ" "$W/both.typ"
  caught 'no longer writes texttt' 'a name only the template lines write is caught' check_converter_gaps "$W/template.typ" "$W/page.typ"
  caught 'no page at' 'a page that was never generated is caught' check_converter_gaps "$W/template.typ" "$W/gone.typ"

  # MyST's own raw block over the same table
  out=$(check_latex_layout '{raw} latex')
  caught 'errors parsing' 'a raw LaTeX table MyST cannot parse is caught' echo "$out"
  caught 'shares its line' 'a section row that lost its span is caught' echo "$out"
}

seed_sources() {
  local q=q
  put stale.mjs 'export default { name: "stale" };'
  caught 'is stale' 'a bundle that no longer matches the plugin source is caught' check_bundle "$W/stale.mjs"
  put quiet.mjs 'export default { transforms: [{ plugin: () => () => {} }] };'
  put warns.mjs 'export default { transforms: [{ plugin: () => (t, f) => f.message(`read ${f.path}`) }] };'
  put broken.mjs 'throw new Error("broken on load");'
  passes 'a plugin that reports nothing passes' check_plugin_pages "$W/quiet.mjs"
  caught 'warned on a page' 'a plugin that warns on a page is caught' check_plugin_pages "$W/warns.mjs"
  caught 'could not run' 'a plugin that throws as it loads is caught' check_plugin_pages "$W/broken.mjs"

  passes 'the notebook style passes unseeded' check_mplstyle "$ROOT/brand/ark.mplstyle" "$NOTEBOOK_CYCLE"
  caught 'cycle of' 'the notebook style read as the paper one is caught' check_mplstyle "$ROOT/brand/ark.mplstyle" "$PAPER_CYCLE"
  put stray.mplstyle "$(sed 's/text.color: 48464e/text.color: 112233/' "$ROOT/brand/ark.mplstyle")"
  caught 'not declare: 112233' 'a color off the palette is caught' check_mplstyle "$W/stray.mplstyle" "$NOTEBOOK_CYCLE"
  put cycle.mplstyle "$(sed "s/'1f476b'/'676470'/" "$ROOT/brand/ark.mplstyle")"
  caught 'cycle of' 'a cycle with another palette color is caught' check_mplstyle "$W/cycle.mplstyle" "$NOTEBOOK_CYCLE"
  put plain.mplstyle 'font.size: 10.0'
  caught 'is none' 'a style file with no color is caught' check_mplstyle "$W/plain.mplstyle" "$NOTEBOOK_CYCLE"

  passes 'the tracked widths are what the page measures' check_widths "$PAPER" "$FIGURES" "$README"
  put figures.json "$(jq '.widths_in.column = 5.5' "$FIGURES")"
  caught 'is 5.5 where' 'a column width the page does not measure is caught' check_widths "$PAPER" "$W/figures.json" "$README"
  put figures.json "$(jq 'del(.widths_in.wide)' "$FIGURES")"
  caught 'no widths_in.wide' 'a width the palette omits is caught' check_widths "$PAPER" "$W/figures.json" "$README"
  echo '#rect(width: 2in)' | typst_seed blank
  caught 'no words' 'a page with no text measures no width' check_widths "$W/blank.pdf" "$FIGURES" "$README"
  put README.txt "$(sed 's/5\.03/5.99/g; s/481\.2/999.9/g' "$README")"
  caught 'column as 5.03 inches' 'a README printing another inch width is caught' check_widths "$PAPER" "$FIGURES" "$W/README.txt"
  caught 'wide as 481.2 points' 'a README printing another point width is caught' check_widths "$PAPER" "$FIGURES" "$W/README.txt"

  passes 'the tracked palette holds its lines apart' check_line_lightness "$README" "$FIGURES"
  put figures.json "$(jq '.lines[1] = "#587da6"' "$FIGURES")"
  caught 'README does not print' 'a line off the lightness its table prints is caught' check_line_lightness "$README" "$W/figures.json"
  caught 'under 17' 'two lines too close to tell apart are caught' check_line_lightness "$README" "$W/figures.json"
  put figures.json "$(jq '.lines = []' "$FIGURES")"
  caught 'lists no lines' 'a palette with no lines is caught' check_line_lightness "$README" "$W/figures.json"

  caught "package.json 'none'" 'Temml pins that disagree are caught' check_temml_pin "$ROOT/scripts/fonts.sh" /dev/null
  put site.yml 'site:' '  template: book-theme'
  caught 'README shows' 'a README documenting a key the config lacks is caught' check_documented_config "$README" "$W/site.yml"
  caught 'no site block' 'a README with no site block is caught' check_documented_config /dev/null "$W/site.yml"
  put template.yml 'options:' '  - id: remark' '  - id: told_to_nobody'
  passes 'the template options and the README table agree' check_documented_options "$README" "$ROOT/template.yml"
  caught 'told_to_nobody' 'an option with no row in the README is caught' check_documented_options "$README" "$W/template.yml"
  caught 'linenumbers' 'a row for an option the template dropped is caught' check_documented_options "$README" "$W/template.yml"
  put template.yml 'options:' 'parts:' '  - id: abstract'
  caught 'no options' 'a template offering no option is caught' check_documented_options "$README" "$W/template.yml"

  put aliased.yml 'project:' '  author: A Person'
  put clean.yml 'project:' '  authors:' '    - name: A Person'
  caught 'missing or empty' 'a glob that matched no file is caught' check_no_aliases "$W"/does-not-exist-*.md
  caught 'MyST aliases' 'a MyST alias in a config is caught' check_no_aliases "$W/aliased.yml"
  passes 'a config using the canonical names passes' check_no_aliases "$W/clean.yml"

  # The flag comes from $q, since the check reads this script
  put bad.sh "if find . | grep -$q .; then :; fi"
  put good.sh '# never write | grep -q here' 'if grep -q . < <(find .); then :; fi'
  caught 'ends in grep -q' 'a pipeline ending in grep -q is caught' check_no_early_exit_pipes "$W/bad.sh"
  passes 'the fed form passes, with the shape in a comment' check_no_early_exit_pipes "$W/good.sh"
  caught 'missing or empty' 'a script the check cannot read is caught' check_no_early_exit_pipes "$W/absent.sh"

  put blocks.typ '#let italicKinds = ("theorem", "lemma")'
  caught "not amsthm's" 'an italic kind list short of the plain style is caught' check_italic_kinds "$W/blocks.typ"

  mkdir "$W/m"
  cp -r "$ROOT/ark" "$ROOT/template.typ" "$ROOT/econ-ark.typ" "$W/m/"
  put m/template.yml "$(sed 's|^  - ark/blocks.typ$|  - ark/nowhere.typ|' "$ROOT/template.yml")"
  caught 'not list ark/blocks.typ' 'a module missing from template.yml is caught' check_template_files "$W/m"
  caught 'lists ark/nowhere.typ' 'a manifest entry nothing imports is caught' check_template_files "$W/m"
}

seed_brand() {
  cp -r "$ROOT/brand" "$W/brand"
  passes 'the tracked brand assets pass unseeded' check_brand "$W/brand"
  put brand/banner.svg "$(sed 's/#1f476b/#ff0000/' "$ROOT/brand/banner.svg")"
  put brand/ark-figures.json "$(sed 's/#82a3cd/#123456/' "$FIGURES")"
  convert -size 256x256 xc:red "$W/brand/favicon.png"
  caught 'banner.svg differs' 'a stale banner.svg is caught' check_brand "$W/brand"
  caught 'ark-figures.json differs' 'a figure palette that drifted from theme.css is caught' check_brand "$W/brand"
  caught 'favicon.png is not' 'a favicon.png that is not its svg is caught' check_brand "$W/brand"
  rm "$W/brand/ark-figures.json"
  caught 'ark-figures.json differs' 'a figure palette that is not there is caught' check_brand "$W/brand"
}

page() { put index.html "$@"; }
sheet() { put myst-theme.css "$@"; }

# Checks of the served sheet, each seed written over the one before
seed_sheets() {
  local face faces name label='h2#summary::before{content:"Summary";font-size:'
  faces=$(for face in Regular Italic Medium Bold; do echo "@font-face{src:url(\"fonts/EconARKSans-$face.woff2\")}"; done)
  : >"$W/myst-theme.css"
  caught 'names 0 Econ-ARK Sans' 'a site serving no faces is caught' check_served_assets "$W"
  caught 'reads no token' 'a site serving an empty sheet is caught' check_tokens_defined "$W"
  sheet "$faces" '@import url("fonts/temml.css");' '.i{background:url("data:image/png;base64,iVBOR/w0KGgo=")}'
  caught 'does not serve' 'a sheet asking for a file the site lacks is caught' check_served_assets "$W"
  for name in EconARKSans-{Regular,Italic,Medium,Bold}.woff2 FiraMath-Regular.woff2 temml.css LICENSE-{Fira,FiraMath,Temml}.txt; do put "fonts/$name" x; done
  passes 'a sheet whose files are all served passes, data URI and all' check_served_assets "$W"
  for name in FiraMath-Regular.woff2 LICENSE-{Fira,FiraMath,Temml}.txt; do
    rm "$W/fonts/$name"
    caught "serve fonts/$name" "a site without $name is caught" check_served_assets "$W"
  done
  put banner.svg x
  sheet "$faces" '.h{background:url("/banner.svg")}'
  caught 'under a base path' 'a url() the base path would break is caught' check_served_assets "$W"

  sheet '@font-face { font-family: "Fira Sans"; font-weight: 500; }' 'h2 { font-weight: 600; }'
  caught 'font-weight 600' 'a weight with no face of its own is caught' check_weights_served "$W"
  sheet 'h2 { color: red; }'
  caught 'no font-weight' 'a sheet with no weight is caught' check_weights_served "$W"

  sheet 'a.button{background-color:var(--myst-color-primary);color:var(--ark-blue)}' '.ark-blue{color:red}'
  caught 'not declare: --ark-blue --myst-color-primary' 'tokens read but never declared are caught, beside a class named ark-blue' check_tokens_defined "$W"

  sheet '.myst-abstract-title{font-size: 0.95rem}' 'h2#summary{font-size:0}' "$label 1.05rem}" 'h2#summary > a{font-size: 1.05rem}'
  caught '0.95rem 1.05rem' 'a summary label sized apart from its neighbors is caught' check_fm_label_size "$W"
  sheet '.myst-abstract-title{font-size: 1rem}' "$label 1rem}" 'h2#summary > a{font-size: 1rem}'
  caught 'one token: 1rem' 'three copies of one number are caught' check_fm_label_size "$W"
  sheet '.myst-abstract-title{font-size: var(--l)}' "$label var(--l)}"
  caught 'fewer than three' 'a label left unsized is caught' check_fm_label_size "$W"

  # theme.css writes its rules over several lines, where the seeds above use one
  cp "$THEME" "$W/myst-theme.css"
  for name in check_weights_served check_tokens_defined check_fm_label_size; do passes "theme.css passes $name" "$name" "$W"; done
  rm "$W/myst-theme.css"
  for name in check_weights_served check_token_coverage check_dropdown_tags check_fm_label_size check_landing_classes; do
    caught 'missing or empty' "a sheet the site never served is caught by $name" "$name" "$W"
  done

  put css '.ark-hero-image{color:red}' '.ark-section{ }' '/* .ark-ways{color:red} */' '.ark-steps{color:red}'
  page '<div class="ark-steps"></div><script>{"class":"ark-hero"}</script>'
  says() { "$@" && echo yes || echo no; }
  expect '^no$' 'a renamed class does not answer for the one it replaced' says css_declares "$W/css" ark-hero
  expect '^no$' 'a rule that declares nothing does not count' says css_declares "$W/css" ark-section
  expect '^no$' 'a class left only in a comment does not count' says css_declares "$W/css" ark-ways
  expect '^yes$' 'a rule that declares a property counts' says css_declares "$W/css" ark-steps
  expect '^no$' "a class only in the page's JSON is not on the page" says page_uses_class "$W/index.html" ark-hero
  expect '^yes$' 'a class the markup writes is on the page' says page_uses_class "$W/index.html" ark-steps
}

# Checks of the built pages, each seed written over the one before
seed_pages() {
  local nav='<nav class="myst-top-nav-bar flex">' home='<a class="myst-home-link flex" href="/">' name none paper
  local fallback='<span class="text-md sr-only">Made with MyST</span></a>' gh='<a href="https://github.com/econ-ark">GitHub</a></nav>'
  local footer='<div class="article footer myst-primary-sidebar-footer"><p><a href="https://econ-ark.org">'
  local hero='<div class="myst-landing-block ark-hero"><a class="link button">x</a></div>'
  local toc='<nav class="myst-primary-sidebar-toc"><a href="/x">x</a></nav>'

  for name in check_drawer_nav check_mathml check_landing check_css_last check_home_link check_sidebar_footer check_landing_button; do
    caught '' "a site with no page is caught by $name" "$name" "$W/none"
  done

  page '<link rel="stylesheet" href="/_assets/root-A.css"/>' '<link rel="stylesheet" href="/myst-theme.css"/>'
  passes 'a page linking the sheet last passes' check_css_last "$W"
  page '<link rel="stylesheet" href="/myst-theme.css"/>' '<link rel="stylesheet" href="/_assets/root-A.css"/>'
  caught 'loses its ties' "a sheet above the theme's own is caught" check_css_last "$W"

  page '<math><mi>v</mi></math>'
  passes 'a page whose equations are MathML passes' check_mathml "$W"
  page '<math><mi>v</mi></math><span class="katex-html">v(m)</span>'
  caught 'KaTeX markup' 'an equation that stayed in KaTeX is caught' check_mathml "$W"

  page myst-landing-block myst-landing-block myst-landing-block '<p>Invalid block</p>'
  caught 'the theme rejected' 'a landing block the theme rejected is caught' check_landing "$W"

  sheet .ark-{hero,section,steps,ways}'{color:red}'
  page '<div class="ark-hero ark-section ark-steps ark-ways"></div>'
  passes 'a page and sheet that agree on the landing classes pass' check_landing_classes "$W"
  page '<div class="ark-hero ark-section ark-steps"></div>'
  caught 'page does not use ark-ways' 'a landing page that stopped using a class is caught' check_landing_classes "$W"
  sheet .ark-{hero,section,steps}'{color:red}'
  caught 'not style ark-ways' 'a sheet that dropped a landing class is caught' check_landing_classes "$W"

  sheet 'a.button{background-color: var(--myst-color-primary)}'
  page "$hero" '<div class="myst-landing-block"><a class="link button">y</a></div>'
  passes 'a button filled from the brand token passes' check_landing_button "$W"
  sheet 'a.button{background-color: #1d4ed8}'
  caught 'no longer fills' 'a button fill set to a literal is caught' check_landing_button "$W"
  page '<button class="myst-top-nav-menu-button flex">m</button>' "$hero"
  caught 'no button outside' 'a hero button and a nav control do not count' check_landing_button "$W"

  sheet ':is(aside, details).myst-admonition{border-left:2px}'
  page '<details class="myst-admonition myst-admonition-seealso">x</details>'
  passes 'a sheet reaching both admonition tags passes' check_dropdown_tags "$W"
  sheet 'aside.myst-admonition{border-left:2px}'
  caught 'with aside' 'an aside-qualified admonition rule is caught' check_dropdown_tags "$W"
  page '<aside class="myst-admonition">x</aside>'
  caught 'no dropdown' 'a site with no dropdown admonition is caught' check_dropdown_tags "$W"

  # info is a kind here, with its -bg and -text, and bg-secondary is not
  page '<div class="bg-myst-bg-secondary text-myst-text-secondary bg-myst-info-bg">x</div>'
  sheet ':root{--myst-color-bg-secondary: red; --myst-color-text-secondary: red}'
  caught 'no color tokens' 'a site serving no theme sheet is caught' check_token_coverage "$W"
  put _assets/root-seeded.css ':root{--myst-color-info: a; --myst-color-info-bg: b; --myst-color-info-text: c; --myst-color-bg-secondary: e}'
  passes 'a sheet setting every token the pages paint through passes' check_token_coverage "$W"
  sheet ':root{--myst-color-bg: red; --myst-color-text-secondary: red}'
  caught 'on: --myst-color-bg-secondary$' 'a token left to the theme is caught, with bg no stand-in' check_token_coverage "$W"
  mkdir -p "$W/build/_assets"
  mv "$W/_assets/root-seeded.css" "$W/build/_assets/app-seeded.css"
  page '<div class="bg-myst-info-bg text-gray-500">x</div>'
  caught 'through no token' 'pages painting through the kinds alone are caught, under a 1.x theme' check_token_coverage "$W"


  put other/index.html "$toc"
  page "$toc"
  passes 'pages that hold the contents pass' check_drawer_nav "$W"
  page '<nav class="myst-primary-sidebar-topnav"></nav>'
  caught 'drawer is empty' 'a page that dropped its contents is caught' check_drawer_nav "$W"
  page '<nav class="myst-primary-sidebar-toc"><span>x</span></nav><a href="/">x</a>'
  caught 'drawer is empty' 'contents without a link are caught' check_drawer_nav "$W"

  page "$nav$home$fallback$gh"
  passes 'a header whose logo points at the site home passes' check_home_link "$W"
  page "$nav<a class=\"myst-home-link flex\" href=\"https://econ-ark.org\">$fallback$gh"
  caught 'leaves the site' 'a logo_url pointing off the site is caught' check_home_link "$W"
  page "$nav$home<span class=\"text-md\">Econ-ARK</span></a>$gh"
  caught 'prints a name' 'a logo_text printing the name again is caught' check_home_link "$W"
  page "$nav$home$fallback<a href=\"https://econ-ark.org\">Econ-ARK</a>$gh"
  caught 'links econ-ark.org' 'a nav entry repeating the wordmark is caught' check_home_link "$W"

  page '<a class="myst-made-with-myst flex">Made with MyST</a>'
  caught 'own badge' 'the theme badge in the place of the part is caught' check_sidebar_footer "$W"
  page "$footer<img src=\"/favicon.png\"/> Made with MyST</a>"
  caught 'lacks its words' 'a part with the wrong words is caught' check_sidebar_footer "$W"
  page "${footer}Powered by Econ-ARK</a>"
  caught 'or its mark' 'a part that lost its mark is caught' check_sidebar_footer "$W"
  page "$footer<img src=\"/favicon.png\"/> Powered by Econ-ARK</a>"
  passes 'the mark and the words in one link pass' check_sidebar_footer "$W"
  page "$footer<picture><source/><img src=\"/favicon.png\"/></picture> Powered by Econ-ARK</a>"
  passes 'the mark inside a picture passes' check_sidebar_footer "$W"

  put site-only/index.html '<div class="ark-part-biography">x</div>'
  sheet '.ark-part-graphical-abstract { display: none; }' '.ark-part-biography { color: red; }'
  caught 'not hide the biography' 'a sheet that shows a raw LaTeX part is caught' check_elsevier_parts "$W"
  caught 'no ark-part-graphical-abstract' 'a page missing a part class is caught' check_elsevier_parts "$W"

  paper=$W/paper
  put paper/index.html '<article class="article bg-myst-bg"><dt><blockquote>' '<h2 id="summary"></h2><a id="skip-to-article"></a>' \
    '<div class="ark-part-declaration"><p>x</p><p>y</p></div>'
  for name in logo-dark-0.png paper-0.pdf favicon.ico; do put "paper/$name" x; done
  cp "$ROOT/brand/banner.svg" "$paper/banner-0.svg"
  passes 'a paper site with every hook and file passes' check_paper_site "$paper"
  sed -i 's/ preserveAspectRatio="none"//; s/fbaf3f/000000/' "$paper/banner-0.svg"
  caught letterboxes 'a banner that keeps its ratio is caught' check_paper_site "$paper"
  caught "not the brand's" 'a banner in other colors is caught' check_paper_site "$paper"
  put paper/index.html '<article class="article-grid subgrid-gap">'
  caught 'article class' 'a theme that dropped the article class is caught' check_paper_site "$paper"
  mkdir "$W/none"
  none=$(check_paper_site "$W/none")
  for name in 'article class' 'background class' 'summary id' 'four-color rule' 'declaration part' 'definition term' quotation \
    'banner-' 'logo-dark-' 'paper-' favicon; do
    caught "$name" "an empty paper site reports: $name" echo "$none"
  done
}

# Every check_ function must appear in a seed_ function. The canary's name is joined, so that this
# text does not seed it.
seed_sweep() {
  local seeds name canary=check_zz
  canary+=_unseeded
  seeds=$(for name in $(compgen -A function seed_); do declare -f "$name"; done)
  sweep() {
    for name in $(compgen -A function check_); do
      grep -qw -- "$name" <<<"$seeds" || bad "$name has no seeded failure"
    done
  }
  eval "$canary() { :; }"
  caught "$canary" 'the sweep reports a check that nothing seeds' sweep
  unset -f "$canary"
  sweep
}

self_test() {
  local file group
  for file in "$PAPER" "$MINIMAL" "$TALL"; do
    [ -s "$file" ] || { echo "the self-test needs $file: run scripts/check-examples.sh first"; exit 2; }
  done
  for group in brand builds sources style text render sheets pages sweep; do job self-test "seed_$group"; done
  report
}

for tool in myst typst node uv jq perl pdftotext pdfinfo pdffonts pdftoppm pdftohtml convert compare; do
  command -v "$tool" >/dev/null || { echo "missing required tool: $tool"; exit 2; }
done
if [ "${1:-}" = --self-test ]; then self_test; else main; fi
exit $((fail > 0))
