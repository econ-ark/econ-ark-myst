# Econ-ARK MyST Template

A Typst PDF template for Econ-ARK working papers, REMARKs and technical reports, for use with [MyST](https://mystmd.org).

In your `myst.yml` or article frontmatter add:

```yaml
exports:
  - id: pdf
    format: typst
    template: https://github.com/econ-ark/econ-ark-myst.git
    article: paper.md
    output: exports/paper.pdf
    kind: Working paper
```

Then run `myst build --typst`.

MyST clones the template from that URL once and keeps the clone under `_build/templates/typst`. It reuses that copy on every later build without asking the URL what it holds now. A paper therefore goes on building against the version it first downloaded. When this template changes, run:

```sh
myst clean --templates -y
```

`main` is the only published version of this template. Every consumer builds against whatever it
holds now. The clone under `_build/templates/typst` only caches that state. Refreshing it is how a
paper stays current, and leaving it alone freezes the paper on the day it first built.

A build against a stale clone exits 0 and writes a well-formed PDF, typeset from whatever the old copy said. The PDF also comes out identical to the last one, which reads as a build that did nothing, and the natural response to that is to run it again. `--force` rebuilds the paper without refreshing the clone, so it leaves the export where it was.

Two ways to see which version of the template produced a file. `pdffonts` on the export lists the faces it embedded. Reading the downloaded copy says it outright, before you have any theory about the cause:

```sh
grep '#let serifFont' _build/templates/typst/*/*/ark/palette.typ
```

## Requirements

- Typst 0.13 or newer (tested with 0.13.1 and 0.15.1). Typst 0.12 fails inside the `pubmatter` package.
- Fonts, which this repository fetches rather than tracks. `scripts/fonts.sh` names the releases and is the only file that does, so the PDF and the site are set from one pinned source:

  ```sh
  scripts/fonts.sh install     # Fira Sans, Fira Mono and Fira Math, where Typst will find them
  npm install                  # only for the site, see Equations on the site below
  scripts/fonts.sh webfonts    # fonts/, the faces theme.css serves to a browser
  ```

  To build a paper, an author needs only `install`. `webfonts` matters to anyone publishing a site with `theme.css`; it subsets with fontTools, which it takes from the environment or, failing that, fetches through `uv`. CI and the Pages deploy run the same script. A release change therefore moves every path at once.

  One family sets the whole paper: Fira Sans for text and apparatus, Fira Mono for code, and Fira Math, its OpenType math companion, for everything between dollars. Another release of either renders the same words to different line breaks, so a paper built against one stops matching its own tracked PDF. Without any of them the template still compiles with fonts bundled in the Typst binary, falling back to New Computer Modern for the text, DejaVu Sans Mono for code and New Computer Modern Math for equations. Typst's bundled faces are serif apart from the mono, so a paper built without Fira comes out in a serif.
- Ask only for a weight that has a file. Fira Sans carries 400, 500, 600 and 700, and the template stays on those. Take one format and keep to it. The release carries the same faces as `ttf` and as `otf`, this repository builds from the `ttf`, and a machine holding both renders whichever it reaches first. A weight with no file of its own sits midway between two that have one. The order the machine happened to find those two in then decides which it uses.

## Brand assets

Two sources set the palette. econ-ark.org uses `#1f476b` throughout its own stylesheet, which the template takes for headings, labels and rules. The four logo curves are authored in CMYK inside the Econ-ARK logo EPS: 0/35/85/0 orange, 0/95/20/0 pink, 75/0/100/0 green, 100/0/0/0 cyan. `ark/palette.typ` and `theme.css` carry that set converted to RGB. Read them from the EPS if you ever need them again, because the site's stylesheet holds none of the four and its raster logo rounds them.

Econ-ARK draws its logo in two lockups.

The horizontal logo sets the wordmark on a single line at 4:1, with the curves tucked between "Econ" and "ARK". It survives wherever height is short, which is why the site header and the landing header both take it, and why `brand/logo.png` is that lockup.

Its partially stacked companion runs 2:1, curves sweeping well above the wordmark, wanting vertical room to work: covers, posters, slides, heroes. Getting a stacked asset here means rendering one from the EPS.

The margin rail of the PDF takes the horizontal lockup too. That is the one place the stacked one would suit. `econ-ark.typ` measures the key points from the foot of the logo, so a lockup twice as tall would push them out of the margin more often than happens now.

A site built from here carries one OpenGraph tag, `og:title`, which leaves a shared link with a bare preview. Setting `thumbnail` in `myst.yml` adds `og:image`. A paper wanting a preview card should point it at a raster around 1200x630. MyST writes that image as both a png and a webp and puts the webp in the tag, which X reads and some other unfurlers refuse. The `social` key is carried into the page data and article-theme draws nothing from it, so a Twitter handle set there reaches no reader.

Code on a site built from here is read, never run. MyST spells in-page execution `thebe`, which `jupyter` is an alias for, and it wants a kernel to reach, a Binder or a JupyterHub. This template configures none, and offers `binder` instead, which is a link that sends the reader to run the notebook elsewhere. A repository wanting live cells sets `thebe` under its own project.

### Figures drawn in a notebook

`theme.css` cannot reach a plot. It sets the prose, the code listings and the site chrome, and a
figure beside them arrives in matplotlib's defaults, its series in the Tableau cycle on an opaque
white rectangle over the page's `#f5f7f9`. `brand/ark.mplstyle` sets the five palette colours as the
cycle, Fira Sans as the label face, `--ark-code-ink` as the text colour, and a transparent figure
face for the page to show through.

```python
import matplotlib.pyplot as plt

plt.style.use("../econ-ark-myst/brand/ark.mplstyle")
```

matplotlib resolves that path against the kernel's working directory, which under Jupyter is the
notebook's own directory. The `../` above is for a notebook one level down from the repository root,
where the theme sits as a submodule.

A figure only changes when its notebook is executed again. MyST renders the outputs stored in the
`.ipynb`, so adding the line to a notebook whose plots were committed by an earlier run changes
nothing a reader sees until someone reruns it.

Every colour in the file is authored in `theme.css`, and `check_mplstyle` compares the two. A token
renamed there fails the suite while this file still holds the old hex.

A paper prints a figure at 5.03 or 6.68 inches, where 10pt labels and 1.8pt lines
print heavy, so `brand/ark-paper.mplstyle` sets the same palette at the printed size: 6.5pt labels,
1.5pt lines, 300 dpi. Its cycle is Econ-ARK blue at four lightnesses rather than the four logo
curves, since a paper draws two to four series in one family and reads them by lightness:

```python
plt.style.use("../econ-ark-myst/brand/ark-paper.mplstyle")
```

| Line | Hex | L\* |
|------|-----|-----|
| `--ark-line-1` | `#82a3cd` | 66 |
| `--ark-line-2` | `#52759c` | 48 |
| `--ark-line-3` | `#1f476b` | 29, which is `--ark-blue` itself |
| `--ark-line-4` | `#002040` | 12 |
| `--ark-datum` | `#c3bfcd` | 78, for a reference path under the four |

Adjacent lines sit 17 L\* apart or more, which holds them apart at 1.5pt in grey as well as in
colour. Pure black beside `--ark-line-4` is the pair that fails: 12 apart, so the two read as one.

A repository that draws its own figures reads `brand/ark-figures.json`, which spares it a second
copy of the hexes in a module of its own. The file gives each colour a name for what a figure uses
it for, then the line ramp and the logo curves in order, then the two printed widths in inches:

```python
tokens = json.loads((here / "econ-ark-myst/brand/ark-figures.json").read_text())
fig, ax = plt.subplots(figsize=(tokens["widths_in"]["column"], 2.2))
ax.axhline(1.0, color=tokens["colors"]["datum"], ls=(0, (4, 2)))
```

`scripts/brand-figures.py` writes that file from `theme.css` and from the page geometry in
`ark/layout.typ`, and `check_brand_json` regenerates it during the suite and fails on any
difference, so the file a consumer reads cannot drift from the stylesheet the PDF takes.

## Frontmatter

| Field | Where it appears | When unset |
|-------|------------------|------------|
| `title` | Title block, plus the running header when `short_title` is unset | Required |
| `subtitle` | Grey line under the title | Omitted |
| `authors` | Title block and "Cite as" entry | Required; MyST reports an error but still builds |
| author `orcid`, `email` | Linked icons after the name | Omitted |
| author `corresponding`, `email` | "Correspondence" in the margin, naming the first author with `corresponding: true`, or else the first with an email | Omitted when no author has an email |
| author `equal_contributor` | Dagger after the name, explained under the affiliations | Omitted |
| author `note` | Footnote on that author's name, marked `*`, then `‡`, `§`, `¶`. The dagger is skipped, since it already marks an equal contributor | Omitted |
| `affiliations`, affiliation `ror`, `department` | Numbered list under the authors, with a linked ROR icon. A `department` goes before the institution, as in "Department of Economics, Johns Hopkins University" | Omitted |
| `short_title` | Running header from page two | The title |
| `venue.title` | Footer and "Cite as" entry | Page number only |
| `open_access` | "Open Access" badge at the top of page one when `true` | Omitted |
| `subject` | Margin, as the kind of paper, for example `Working paper` or `REMARK` | Omitted |
| `date` | Margin, plus the year in the "Cite as" entry | The build date, so set it for a PDF that rebuilds identically |
| `keywords` | Under the abstract | Omitted |
| `tags` | JEL codes under the keywords. The [Econometric Society template](https://github.com/alanlujan91/econsoc_template) reads the same field, so one manuscript builds with both | Omitted |
| `doi`, `arxiv`, `zenodo` | "Cite as" block in the margin, described below | No "Cite as" block |
| `volume`, `issue`, `last_page` | Added to the "Cite as" entry. The volume and issue also follow the venue in the footer, as in "Econ-ARK Working Papers 1 (3)" | The site reads `volume.title` where the PDF reads `volume.number`, so write both; a volume given only as a number leaves "Volume" standing in the header with nothing after it |
| `license` | Margin, with a Creative Commons badge and a copyright line. With `license: {content: CC-BY-4.0, code: MIT}`, the code license shows under the code link in the materials block | Omitted |
| `copyright` | Replaces the author names in the margin's copyright line. Text that already carries "©" or starts with "Copyright" is printed as written | "Copyright © year" and the authors' family names |
| `funding` | Each statement, then each award as "name (id)", in the margin rail under the correspondence. Write `funding` as a list, because mystmd, through 1.15.0, stops with `funding?.forEach is not a function` on a single funding object | Omitted |
| `numbering` | `headings: false` removes the section numbers, including the appendix letters. That is the only key of the object the PDF reads: the `figure`, `table` and `equation` sub-keys, and per-level `heading_2` and below, reach a MyST site and leave the PDF numbering it in the template's own scheme | Sections are numbered |
| `binder`, `github`, `downloads`, `source` | Materials block under the abstract, described below | With none of these and no `remark` option, the four-colour rule alone ends the front matter |
| `reviewers`, `editors` | Margin, under the funding. MyST holds one pool of people and gives these as references into it, which the template resolves back to names | Omitted |
| `description` | Nothing | The page's meta description and its `og:description`, which is what a shared link quotes |
| `first_page` | Starting page number, also the first page in the "Cite as" entry | Pages start at 1 |
| `bibliography` | References, in Chicago author-date style, after the declarations | No references section |

These are all the fields the template reads. It ignores the fields that serve a website or a build, such as `description` and `thumbnail`, along with author `url`, `roles` and contact details, and affiliation addresses.

The "Cite as" block appears once the paper has a `doi`, `arxiv` or `zenodo` link, since a draft without a persistent identifier changes under its readers. It gives a Chicago author-date entry, the style of the reference list, followed by the DOI as a URL, the arXiv identifier and a link to the Zenodo archive. The entry lists up to three authors and shortens more to the first author and "et al." MyST reads a suffix such as "Jr." as part of the family name. To cite such a name correctly, give the author's `name` as an object with `given`, `family` and `suffix`.

Under the abstract, a materials block lists what exists for the paper beyond the PDF, in four columns under rules in the four colours of the Econ-ARK logo. All four rules print however many columns a paper fills. Four is the limit, one slot per logo colour, and a paper that somehow reaches five fails its build, and the message gives the count. A paper with no materials keeps the rules without the heading, as the line between its front matter and its text. Columns keep this order:

| Column | Source |
|--------|--------|
| Code | `source` if set, otherwise `github`, shown as `owner/repo` with the code license under it. The two name the same thing often enough to share a slot, and `source` wins it |
| Run online, or the `binder_label` option | `binder`, with a note that it starts in a few minutes |
| REMARK | The `remark` option, with a note that the slug leads to econ-ark.org |
| Download | Each entry of `downloads` with a web address, by its `title`. Give the artifact its own name there, as in "Latest PDF", "Slides", "BibTeX". The column already says Download, so a title repeating that word is redundant. A qualifier such as "Latest" is a claim about the address beside it, so it holds exactly as long as that address tracks a branch, and goes stale the moment an entry is pinned to a tag or a version. Archiving the paper does not break it: a branch-tracking link inside a frozen record still resolves to what the branch holds, which is the same promise the concept DOI in "Cite as" makes. MyST announces a pdf download as "Download as pdf" ahead of the title, so a title ending in PDF repeats the word for a screen reader. An entry whose address ends in `.bib` goes to "Cite as" as a BibTeX link instead. See The site for the second list a site needs |

```yaml
binder: https://econ-ark.org/materials/LiqConstr?dashboard
downloads:
  - title: Slides
    url: https://econ-ark.github.io/LiqConstr/LiqConstr-Slides.pdf
  - title: BibTeX
    url: https://econ-ark.github.io/LiqConstr/LiqConstr-Self.bib
exports:
  - format: typst
    remark: LiqConstr
    binder_label: Dashboard
```

A link to this same PDF at its permanent address tells a reader holding an old copy where the current one lives. Title it "Latest version", since a bare "PDF" reads as the file already open. The PDF leaves out a `downloads` entry that points to one of the project's exports by `id`, because such an entry has no web address until the MyST site is published.

## Options

| Option | Description |
|--------|-------------|
| `kind` | Label in the margin, overriding `subject` for this export |
| `linenumbers` | Number the lines of the main text, for review drafts |
| `remark` | Name of the paper's REMARK on econ-ark.org, such as `LiqConstr`, linked in the materials block |
| `binder_label` | Label over the `binder` link in the materials block, such as `Dashboard`. Defaults to "Run online" |
| `site_url` | Where the MyST site is served, such as `https://econ-ark.org`. Sends the links a page carries to the project's other pages there, described under "Links to the rest of the project" below |
| `twinned_tables` | Tables whose Typst twin is the copy to print, `all` or a list of labels, described under "Tables that arrive twice" below |
| `wide_figures` | Labels of the figures that span the margin rail as well as the text column, described under "Wide figures" below |
| `appendix_from` | Label of the heading the appendices start at, described under "Appendices" below |
| `figure_placement` | Where figures and tables go, described under "Figure placement" below. `none`, the default, keeps each where it is written. `auto`, `top` or `bottom` floats them |

## Figure placement

By default a figure or table stays where it is written. When the rest of the page is too short for it, it moves whole to the next page and leaves white space behind. A table taller than a page breaks across pages, and starts on a new page when its caption, header and first rows would not fit at the foot of the current one.

Floating a figure only when the rest of the page is too short for it, as LaTeX's `[h]` does, is left out on purpose. A choice made from the space left on a page moves the text above the figure. In a test with eight figures, Typst's layout failed to settle and printed wrong figure numbers.

With `figure_placement: auto` in the export block, a figure or table that fits on a page floats to the top or bottom of a page, as LaTeX floats do, and the text fills the space it would have left. `top` and `bottom` choose one end. Page one takes floats only at the bottom, below the title. A table taller than a page, a panel inside a figure with several panels, and a `fullwidth` figure never float on their own.

The option sets the placement for every figure in the export. MyST's `figure` and `table` directives do not carry a placement of their own, so to place one figure differently, call `placeNextFigure` in a raw Typst block just before it, like LaTeX's `[t]` or `[b]` on a single figure:

```text
:::{raw:typst}
#placeNextFigure("top")
:::

:::{figure} results.png
:label: fig-results

Results.
:::
```

`placeNextFigure` takes `"top"`, `"bottom"`, `"auto"` or `"none"` and applies to the next figure or table only. The MyST site ignores the raw block and shows the figure as written.

## Wide figures

A figure with several panels in a row can take the width of the margin rail as well as the text column. List its label under `wide_figures` in the export block, separated by commas or spaces where a page has several:

```yaml
exports:
  - format: typst
    wide_figures: fig-panels, fig-mechanism
```

A label nothing in the document carries stops the build, since a figure left at column width is a change nobody would see reported.

A table takes the same option, under its own label, and its columns share the wider measure as they do under the other form, `widenNextFigure` in a raw Typst block just before the figure or table.

```text
:::{raw:typst}
#widenNextFigure()
:::

:::{figure} three-panels.png
:label: fig-panels
:width: 100%

Three panels in one row.
:::
```

The figure keeps its MyST label, so `@fig-panels` refers to it as usual, and its caption runs the full wide width. Give the image `:width: 100%`; a narrower image is centered in the wide space. A widened MyST table also fills the wide width. Its first column keeps the width of its labels. The other columns share the rest. A wide figure, a widened MyST table and a raw Typst table in `fullwidth` all start their captions at the same left edge. On US letter paper the widths are:

| Width | Points | Inches |
|-------|--------|--------|
| Text column | 361.8 | 5.03 |
| Wide, over the margin rail | 481.2 | 6.68 |

Size a plot to the printed width, for example `figsize=(6.68, h)` in matplotlib for a wide figure, to print its fonts at their set size. A wide figure stays where it is written unless `figure_placement` or `placeNextFigure` floats it. Running head, footer and page numbers keep the text column's width. On page one the rail holds the logo and notes, so widen a figure only from page two on. A wide figure that floats from page one is placed at the foot of the page at column width.

## Parts

| Part | In the PDF | On a MyST site with article-theme |
|------|------------|-----------------------------------|
| `abstract` | Run-in abstract under the title | Above the page |
| `summary` | Run-in "Summary" after the abstract | Above the page, where `theme.css` relabels the theme's "Plain Language Summary" to "Summary" |
| `keypoints` | Three or four short bullet points, at most 25 words each, in the margin under the logo. When the margin cannot hold them above its lower notes, they move under the abstract. Write them as a bullet list in a keypoints block or as a YAML list in the frontmatter, the form the elsarticle template also reads | Above the page, as "Key Points" |
| `dedication` | Centred and italic after the front matter, before the first heading | Centred and italic, in the same place |
| `epigraph` | Set in from the right after the dedication, smaller than the text, its lines starting from one left edge with the attribution upright at the right. Write it as a blockquote whose last line is `-- Name`, in a block or in the frontmatter: that sets the name apart as the attribution here, on the site and in the Elsevier template. A last plain paragraph opening `---` works in both PDFs, while the site prints its dashes as written | Set in from the right, in the same place |
| `declaration` | First unnumbered section of the back matter. One block for competing interests, generative AI use and whatever else the paper states | Where the block is written, above the back matter, under a "Declarations" heading |
| `acknowledgments` | Unnumbered section after the declarations | Below the page |
| `data_availability` | Unnumbered section after the acknowledgments | Below the page |
| `graphical_abstract`, `biography` | Omitted. The Elsevier template takes each as raw LaTeX, which Typst cannot set | Hidden |

Every part the Elsevier template ([elsarticle-myst](https://github.com/econ-ark/elsarticle-myst)) accepts is listed above, so a paper exported to both puts none of them into this PDF's body. Everything else that template prints comes from MyST's own parts and keys. Its highlights are `keypoints`. Its title note is `funding`, which this template sets in the margin rail.

Five of those site behaviours are not the theme's. `declaration`, `dedication` and `epigraph` reach a page as bare paragraphs, and the two raw LaTeX parts as their source text. What marks or hides each is `plugins/part-wrapper.mjs` with `theme.css`, described under The parts the site has no slot for. A site built without that plugin shows all five as body text.

A part the template does not list stays in the text of the PDF as an unlabeled paragraph when it is written as a block, and is dropped from the PDF when it is written in the frontmatter.

MyST can also turn a heading named like a listed part into that part. When a paper gives a part neither in the frontmatter nor as a block, MyST looks for a heading with the part's name, in any case, and takes the paragraphs straight after it as the part, up to the first thing that is not a paragraph. A closing `# Summary` therefore leaves the body and prints as the run-in summary under the abstract, while a `## Detail` below it is numbered under the section before. Headings reading Abstract, Summary, Keypoints, Dedication, Epigraph, Declaration or Acknowledgments move this way. Data Availability and the plural Declarations do not. To keep such a section in the body, give the part in the frontmatter or retitle the heading. `check-examples.sh` builds both cases, so a MyST release that changes this fails the run.

The last part in a file needs a bare `+++` closing it. A part written at the end with nothing following costs the paper every footnote in the body: the marks and the notes both vanish from the PDF, the text around them closes up as though they were never written, and the only sign is one line, `Unknown footnote identifier`, in a build that still exits 0. `examples/paper.md` ends with that closing `+++` for this reason, and `check_myst_errors` in the check script fails the run on any such line.

The back matter, these three sections and then the references, goes before the `<appendix>` marker, or at the end of the paper when there is no marker. MyST removes a part from the text of a PDF wherever it is written, and reads `parts:` in the project frontmatter for a site alone, never for a PDF export.

## Where the values come from

When you export one page, its frontmatter replaces the project's field by field, and any field the page leaves out comes from the project. An export with `articles:` works differently. MyST ignores the frontmatter of every page, including the page that holds the export block, and takes each field from the project. A field written in the export block replaces the project's value for that export only. This holds for every field in the table above, `keywords`, `date`, `github` and `subject` included. Options such as `kind` go only in the export block.

Parts behave differently. In an `articles:` export MyST collects each part from every article, so the acknowledgments can live in the supplement and the declaration in the paper. When two articles give the same part, the first article's wins and MyST reports an error saying which one it ignored.

### Bibliographic fields belong in `myst.yml`

A MyST site builds its header from the project alone. Write a `doi`, `date`, `venue` or `volume` in the paper's own frontmatter and it reaches the PDF while the header stays blank, with nothing reported. `examples/paper.md` keeps none of them for that reason. They live in `myst.yml`, where MyST hands each one down to the paper as well. One copy serves both the PDF and the header. The arrangement covers `date`, `subject`, `doi`, `arxiv`, `zenodo`, `binder`, `open_access`, `venue`, `volume`, `issue`, `first_page`, `last_page`, `license`, `copyright` and `funding`.

One key reaches neither half. MyST keeps `contributors` as a pool it fills from `reviewers` and `editors`. A `contributors` list an author writes is dropped on the way through, in `myst.yml` and in the paper alike. Name those people under `reviewers` or `editors` instead.

MyST reads a second group from the project and the page separately. A project value stays where it is written, which is why a paper that wants its `subtitle` in both places writes it in both places. That group is `title`, `subtitle`, `short_title`, `downloads`, `tags` and `description`.

The theme takes a volume from `volume.title`. One given only as `number` comes out as "Volume" followed by nothing, which is why `myst.yml` sets both. The PDF prints a per-author `note`; a site drops it, including from the panel behind an author's name.

## Theorems and proofs

MyST `prf:` directives (`prf:theorem`, `prf:proposition`, `prf:lemma`, `prf:definition`, `prf:assumption`, `prf:proof` and the rest) are set in the flow of the text: a bold label and number, the optional title in parentheses, then the statement. MyST offers fifteen kinds and the template carries all of them, splitting them the way `amsthm` does. Its plain style is italic, which takes `theorem`, `proposition`, `lemma`, `corollary`, `conjecture` and `criterion`. Its definition and remark styles are upright, which takes `definition`, `assumption`, `axiom`, `property`, `example`, `algorithm`, `observation` and `remark`. A proof ends with a square. Each kind is numbered separately, and `@label` gives "Proposition 1".

## Admonitions

A MyST admonition (`note`, `warning`, `tip` and the rest) stands against a rule in the palette, with its label in the same colour. MyST's own filled box is replaced. Its ten kinds take four colours. Econ-ARK blue carries `note` and `important`, and three logo curves carry the rest: green for `tip`, `hint` and `seealso`, orange for `attention`, `caution` and `warning`, pink for `danger` and `error`. A MyST site gets the same treatment from `theme.css`.

## Definition lists, quotations and subfigures

A definition list (`Term`, then `: definition` on the next line) runs its term into the definition, set in the sans at Econ-ARK blue, the same label the margin uses for "Keywords" and "Cite as". Block quotations stand against a 2pt rule in grey, quieter than an admonition. Several images in one figure become panels side by side through `subpar`, with `(a)` and `(b)` in the blue of the caption above them. Write `(name)=` on the line before a panel's image, so `@name` points at that panel. `theme.css` carries all three to a site.

## Tables

Tables take captions above them, set their cells unjustified, unhyphenated and at 9pt, and draw a heavy rule above the header and below the last row, with a light rule under the header. A table MyST parses from markdown or from a raw LaTeX `tabular` gets one automatic width per column, which crowds a table with many columns into the text column. For such a table, write a native Typst table in a `:::{raw:typst}` block, where you can set column widths, and pass the figure to `fullwidth`:

```text
:::{raw:typst}
#fullwidth[#figure(
  table(
    columns: (8em, ..range(10).map(_ => 1fr)),
    stroke: none,
    [Case], ..range(10).map(i => [#i]),
  ),
  caption: [Results for all ten cases.],
) <tbl-wide>]
:::
```

MyST does not know labels defined inside raw Typst, and `@tbl-wide` in the text fails the build with "the document does not contain a bibliography". Refer to the table with the inline role {raw:typst}`@tbl-wide` instead.

`fullwidth` spans the margin rail and the text column and floats the figure to the top or bottom of the page. On page one the margin holds the logo and notes, so a figure anchored there floats to the bottom of the page at column width. A float can land above an in-flow table that the text introduces earlier.

`fullwidth(float: false, ...)` keeps the figure in the text flow, directly after the sentence that introduces it, as LaTeX `[h]` does. It keeps the default placement described under Figure placement. Use it from page two on, because on page one the wide figure would run over the margin notes.

### Tables that arrive twice

A table a script writes can be a fragment carrying both a LaTeX float and a Typst twin. MyST parses the float, which is what the site renders and what a cross-reference resolves to, and exports it as `figure(kind: "table")` next to the twin's `figure(kind: table)`. Because both print, the table appears twice in the PDF.

The export block's `twinned_tables` says which parsed copies have a twin. Set it to `all` when every table on the page comes from such a fragment:

```yaml
exports:
  - format: typst
    twinned_tables: all
```

Write the labels instead, separated by commas or spaces, when the page also carries a table MyST lays out. With `all` set, that table is hidden along with the rest, since `all` claims every parsed table has a twin:

```yaml
    twinned_tables: tbl-inventory, tbl-published-numbers
```

The parsed copy stays in the document, hidden, so a cross-reference to its label still resolves and still points at the page holding it. It gives its number back and the twin takes that number, which leaves one sequence numbering every table in the order MyST numbered them. The twin is given the kind MyST's own tables carry, so it also takes their styling: the caption above, cells at 9pt, and vertical rules dropped unless the twin draws them with an explicit stroke.

Keep the label on the parsed copy, which the site renders and which `all` reads to tell a parsed copy from a twin.

Each twin has to follow its parsed copy and carry the same caption, which a fragment written by a script already does. That caption is what pairs the two. A Typst table written for its own sake therefore keeps its own numbering. Where a named table's twin never arrived, the build stops, since that table would otherwise lend its number to whatever came next.

### Raw LaTeX tables

A ```` ```{raw} latex ```` block goes into a LaTeX export as written, and MyST also parses it into the table the site renders and the Typst export prints. Its parser knows no command that only sets spacing or alignment. Each `\setlength`, `\addlinespace` or `\raggedright` in the body stops it with an `Unhandled TEX conversion` error, one per use, on every build. An `\addlinespace` before a `\multicolumn` also costs that cell its span, so a section row of a two-column table arrives as one cell and the rows after it shift a column in the Typst PDF.

`plugins/latex-layout.mjs` adds a `latex` directive that writes the body into the LaTeX export unchanged and hands the parser a copy without those commands:

````text
```{latex}
\begin{table}[htbp]
\caption{Notation.}
\label{tab:notation}
\setlength{\tabcolsep}{4pt}
\begin{tabular}{@{}ll@{}}
\toprule
Symbol & Meaning \\
\midrule
\multicolumn{2}{@{}l}{\itshape Section 2} \\
$\beta$ & Discount factor \\
\addlinespace
\multicolumn{2}{@{}l}{\itshape Section 3} \\
$\chi_1$ & Adjustment-cost scale \\
\bottomrule
\end{tabular}
\end{table}
```
````

The copy drops `\setlength`, `\addlinespace`, `\raggedright` and `\par`, and turns `{\itshape ...}` and `{\bfseries ...}` into `\textit` and `\textbf`, which the parser reads. Anything else passes through, so a command the list does not cover still raises its own error. Load it like the other plugins:

```yaml
project:
  plugins:
    - plugins/latex-layout.mjs
```

## Appendices

Label the heading the appendices open at and name that label in the export block:

```text
(app-proofs)=
# Proofs
```

```yaml
exports:
  - format: typst
    appendix_from: app-proofs
```

The build stops when the label reaches no heading, since appendices left numbered as sections are a change nobody would see reported. It stops too when the heading is nested in another element, such as a `#block` in a `{raw:typst}` block, where the marker cannot go beside it.

The other form writes the marker in the body, which is what `appendix_from` puts there:

```text
:::{raw:typst}
#metadata("appendix") <appendix>
:::

(app-proofs)=
# Proofs
```

After the marker, top-level sections read "Appendix A", "Appendix B" and their subsections "A.1", "A.2". Each top-level section is its own lettered appendix, so for a single appendix with numbered parts, write the parts as subsections of one top-level section. An unnumbered heading, such as a supplement title, leaves the lettering unchanged. The acknowledgments, declarations and references move to just before the marker, the usual order in economics papers. Add `#pagebreak()` inside the marker block to start the appendices on a new page. The marker also works inside an article of a multi-article export. There MyST turns each article's title into a top-level heading and moves its sections down a level. The marker then letters the next article's title rather than the sections that follow it. List each article with `level: 0` and `title: null` to keep its sections at their own level, so that "Appendix A" goes to the first `#` section after the marker.

To keep an appendix in its own file, pull it in after the marker with the `include` directive and list the pages in the project `toc`. Without a `toc` the included file is also a page of its own, and MyST warns about duplicate identifiers.

`@app-proofs` prints "Appendix A" in the PDF and the section title on the site. MyST writes a cross-reference as a link carrying the target's title rather than as a Typst reference. The template letters that link in a `show link` rule. Write the sentence to read with either form, the way "@app-proofs works through the algebra" does. A `{raw:typst}` reference also letters the PDF, but the site drops the whole block and renders a sentence with nothing in front of it. Equations, figures and tables keep one numbering sequence through the appendices, because MyST writes their reference numbers into the text before Typst lays out the page.

The template defines no `appendix` part, so write appendices in the body.

## Unconverted math commands

MyST hands each equation to a converter that writes it as Typst. A TeX command outside its list passes through by name, and Typst stops on an unknown name. MyST still exits 0, and no PDF is written. `template.typ` binds the names that need it: `\partial`, `\texttt`, `\mathord`, `\coloneqq`, `\llbracket`, `\rrbracket` and `\mathstrut` all reach the PDF as written. For the commands below, write the form in the last column, which converts and prints as TeX would. Measured with mystmd 1.15.0 and Typst 0.15.1.

| Command | In the PDF | Write instead |
|---------|------------|---------------|
| `\bm{x}` | No PDF | `\boldsymbol{x}` |
| `\textbf{abc}` | No PDF | `\mathbf{\mathrm{abc}}` |
| `\mathbf{abc}`, `\mathsf{abc}` | Bold or sans, but italic where TeX sets them upright | `\mathbf{\mathrm{abc}}`, `\mathsf{\mathrm{abc}}` |
| `\textsf{abc}` | No PDF | `\mathsf{\mathrm{abc}}` |
| `\textup{abc}`, `\mathtt{abc}` | No PDF | `\mathrm{abc}`, `\texttt{abc}` |
| `\textit{abc}`, `\mathit{abc}`, `\emph{abc}` | No PDF | `abc`, which math sets in italic |
| `\displaystyle`, `\scriptstyle` | No PDF | Leave it out |
| `\mathbin`, `\mathrel`, `\mathpunct`, `\mathinner`, `\mathopen`, `\mathclose` | No PDF | The argument alone, without the spacing its class would give |
| `\mspace{3mu}` | No PDF | `\,`, `\:`, `\;`, `\quad` or `\qquad` |
| `\phantom`, `\vphantom`, `\hphantom` | No PDF | `\mathstrut` for a strut of a parenthesis's height; nothing else converts |
| `\!` | A space of minus 1em, six times TeX's, which draws the next symbol over the one before | Leave it out |

A macro defined under `math:` in the frontmatter does not help with these. Each definition becomes a Typst binding, in which a parameter `#1` comes out as `# 1`, which Typst cannot parse, and a body using a command above fails as the command does. Only a macro with no parameter whose body converts reaches the PDF.

## Links to the rest of the project

Exporting one page of a project leaves the project's other pages outside the PDF, and MyST goes on writing the links that reach them. A link to another page becomes a path, `#link("/reproduction")`. It resolves on the site and nowhere else. A reference to a label on one of those pages fares worse. The label is in no PDF, and Typst stops the build over it with `error: label <tbl-summary> does not exist in the document`.

The template prints both as the text MyST wrote, so the sentence reads and the build finishes. With `site_url` in the export block, a link to another page goes to that page on the site instead:

```yaml
exports:
  - format: typst
    site_url: https://econ-ark.org
```

A trailing slash there is dropped, since the path MyST writes carries its own. A reference to a label keeps printing as its text either way: MyST writes the label and the number it resolved, never which page holds the label, so the template has no address to send it to. A page that knows where its own supplement is served can send those references there itself, in a raw Typst block whose rule runs before the template's:

```text
:::{raw:typst}
#show link: it => context if type(it.dest) == label and query(it.dest).len() == 0 {
  link("https://econ-ark.org/supplement#" + str(it.dest), it.body)
} else { it }
:::
```

## Several articles in one PDF

An export with `articles:` renders each article as a separate Typst file, which cannot see the names the template defines. In every article of such an export, MyST tables fall back to its default style (the template still removes their vertical rules and sets their size), `prf:` blocks float to the top of the page in tinted boxes, and `fullwidth` is undefined. To keep the template's styling, write one article that pulls the others in with the `include` directive:

````text
```{include} supplement.md
```
````

If you keep `articles:`, MyST restarts figure and table numbers in each article while the PDF numbers them continuously, so references and captions disagree. Set `numbering: {figure: {continue: true}, table: {continue: true}}` in the frontmatter of every article after the first.

Every article of an `articles:` export, the first included, is a separate file that sees an empty `tableStyle`. Its tables come out with a rule between every row and no bold header, since only the booktabs rules and the header depend on that style. To restore them, start each article that has a table with a block that rebinds MyST's table function for the rest of the file:

```text
:::{raw:typst}
#import "econ-ark.typ": arkTablex
#let tablex = arkTablex.with(tablex)
:::
```

For 7pt tables, also import `smallTableStyle` and add `#let tableStyle = smallTableStyle`. Rebinding `tableStyle` to `arkTableStyle` alone, the earlier recipe, sets the header and cells but leaves the table without its bottom rule.

The running header of an `articles:` export takes the `short_title` of the project. To use a different one, set `short_title` in the export block.

## The site

`theme.css` gives a MyST site the look of the PDF: the same palette and typefaces, section headings in Econ-ARK blue, captions and tables in the sans, code on the pale blue the PDF uses, and the four logo curves as the rule that closes the front matter. Point a site at it under either theme:

```yaml
site:
  # This is article-theme 1.4.1. The name "article-theme" resolves to 2.1.1, which cannot build a
  # static site: its renderer stops at "/objects.inv: 404". Go back to the name once a release
  # includes jupyter-book/myst-theme#1030.
  template: https://github.com/myst-templates/article-theme/archive/4acce1eba558b301c2aadca99a7804aa6e294e1e.zip
  options:
    logo: brand/logo.png
    logo_dark: brand/logo-dark.png
    logo_alt: Econ-ARK
    favicon: brand/favicon.png
    style: theme.css
```

`logo.png` is the wide website lockup, and `logo-dark.png` is the same lockup with a white wordmark, which the themes swap in at night. `favicon.png` is the four curves alone on the brand blue, because the wordmark is illegible at 16 pixels. The block above is this repository's own, where the three live under `brand/`. Paths are relative to the `myst.yml` that holds them, so a site that copies the files beside its own `myst.yml` drops the prefix.

Two options are deliberately absent. `logo_text` prints a name beside the logo, which the wordmark already carries. `logo_url` gives the logo an address of its own. Left unset, it reaches the site's own home page under whatever prefix the site is served from. A link to econ-ark.org belongs in the sidebar footer below, or in `nav`. Put it in all three places and a reader counts three links to one destination.

The credit at the foot of book-theme's sidebar is a part rather than an option. A site that supplies none of its own gets the theme's "Made with MyST" lockup. `brand/powered-by.md` is the Econ-ARK one. It lives here so that every site wanting the credit points at one file:

```yaml
project:
  parts:
    primary_sidebar_footer: brand/powered-by.md
```

A part may also be a URL, so a site without this repository beside it reads the same file from `https://raw.githubusercontent.com/econ-ark/econ-ark-myst/main/brand/powered-by.md`. Only book-theme draws a sidebar for the credit to appear in. article-theme gives a reader one theme button and no other chrome.

article-theme draws its downloads panel from the project, not from the paper whose page it is showing, so a paper that lists `downloads` in its own frontmatter still reaches the site with no link to its PDF. Name them under `project:` as well, with `file:` rather than `url:`, and the site copies each one in and links it:

```yaml
project:
  downloads:
    - file: examples/exports/paper.pdf
      title: Latest version
    - file: examples/paper.bib
      title: BibTeX
```

The paper's own `downloads` still feed the PDF's materials block, where every entry has to be a web address. Both lists coexist, absolute URLs in the paper for print and files in the project for the site.

### Equations on the site

MyST renders math with KaTeX, which paints glyphs from its own Computer Modern faces at positions it has already computed. No stylesheet can put another typeface under that. The equations on a MyST site therefore arrive in a serif whatever the prose around them is set in. On a paper set in Fira that mismatch is hard to miss.

`plugins/fira-math.mjs` re-renders each equation with [Temml](https://temml.org), which is KaTeX's parser with the HTML half removed and the MathML half repaired. What it emits is MathML Core, which a browser lays out itself from whatever font it is given, so the equations can take Fira Math along with everything else. Name it under the project and it runs:

```yaml
project:
  plugins:
    - plugins/fira-math.mjs
```

Another repository does not need any of this checked out. `plugins/fira-math.bundle.mjs` is the same transform with Temml and its other dependency compiled in, so it loads from a URL with nothing installed:

```yaml
project:
  plugins:
    - https://raw.githubusercontent.com/econ-ark/econ-ark-myst/main/plugins/fira-math.bundle.mjs
```

The bundle exists because MyST writes a fetched plugin into `_build/cache/`, where a bare `import temml` has no `node_modules` to resolve against. The build then reports `ERR_MODULE_NOT_FOUND` and every equation reverts to KaTeX. `npm run build:plugin` regenerates the bundle from the source file. The versions it inlines are pinned exactly, which is what lets a check rebuild the bundle and compare bytes. A bundle left behind by an edit to the source fails the run.

Three things have to be in place, and `scripts/fonts.sh webfonts` puts two of them there:

- `npm install`, for Temml itself. Building the site *here* needs it. A repository that loads the bundle skips this step.
- `fonts/FiraMath-Regular.woff2`, which unlike the text faces is served whole. Its OpenType MATH table is what stretches a bracket around a sum. A subsetter asked for a range of characters is under no obligation to carry that table through.
- `fonts/temml.css`, which `theme.css` imports first. Chromium implements none of the older MathML presentation attributes, so Temml writes CSS classes for what it cannot express and supplies the rules that read them. Without the import an `\underline` loses its rule and a `\widehat` its hat.

An equation Temml cannot parse keeps the KaTeX it already had, so the failure is one equation in the wrong typeface rather than a broken page. Macros are passed through from both places they can be written, `project.math` in `myst.yml` and a `math:` block in a page's own frontmatter, the page's winning where a name appears in both. Neither reaches a transform through the node. The plugin reads them from the two files instead.

Two things still differ from the PDF. A binary operator inside a subscript, as in `m_{t+1}`, keeps its full spacing, because MathML Core does not tighten operator spacing at script level the way TeX does. The other is `\widehat` over a single symbol, which overstretches, where `\hat` is the right markup and sets correctly.

### The parts the site has no slot for

MyST knows seven parts. The site theme reserves backmatter slots for two of them, acknowledgments and data availability. Every other part renders as a bare paragraph where the author wrote it, with no heading and nothing in the DOM to hang one on, so a `declaration` part arrives indistinguishable from the last paragraph of the paper. Reaching it by position would mean labelling whatever preceded the backmatter, which in a paper that does not declare anything is the closing paragraph of the body.

`plugins/part-wrapper.mjs` wraps such a part in a class instead, and `theme.css` marks it through that class. Declarations take a heading laid out to match the backmatter rows beside them, and the Elsevier template's two raw LaTeX parts are hidden, as the PDF leaves them out:

```yaml
project:
  plugins:
    - plugins/part-wrapper.mjs
```

The transform is plain JavaScript, so a repository loading it over the network takes the source file as it stands, where `fira-math` has to be bundled first:

```yaml
project:
  plugins:
    - https://raw.githubusercontent.com/econ-ark/econ-ark-myst/main/plugins/part-wrapper.mjs
```

It writes a `div`. A heading node would reach the Typst export as well, where it can only come out numbered, beside the unnumbered one `template.typ` already writes; Typst renders a `div` as its children alone, so the PDF is untouched. The heading text therefore lives in two places, `theme.css` for the site and `template.typ` for the PDF, and a check fails if the class the stylesheet hangs on stops being written.

Declarations print first in the PDF, ahead of acknowledgments and data availability, to match the one order the site can produce. A part with no slot renders in the body, above the backmatter block that holds the two parts that have one.

### The landing page

`landing/` is a second MyST project holding the page at the root of the published site, with the two theme demos under `/article` and `/book`. It takes its stylesheet, logos, fonts and math plugin from one level up, so the whole site is dressed from the same `theme.css`.

It runs on book-theme because that is the only theme carrying the landing-page block renderers, which come from `@myst-theme/landing-pages`. Blocks are plain MyST, with no plugin or directive:

````markdown
+++ { "kind": "split-image" }

An eyebrow line

## A heading

![alt text](../brand/thumbnail.png)

Body text.
````

The kinds are `centered`, `split-image`, `justified` and `logo-cloud`. Everything up to the first heading becomes the eyebrow and the title. The rest is the body, where `split-image` needs an image and `logo-cloud` needs a grid. Lacking one, the theme prints an "Invalid block" panel into the page and still exits 0, which is what `check_landing` watches for. `theme.css` puts the blocks in the house palette, since they arrive carrying Tailwind colours of their own.

Two things to know when linking between the three sites. MyST joins `BASE_URL` to a link by concatenation, so write `/article/` rather than `article/` or `./article/`. The `nav` list rejects a root-absolute path outright, which leaves cross-site links to the page itself.

### Using this template from another repository

The PDF side works over the network. Point an export at this repository's URL and MyST clones it:

```yaml
exports:
  - format: typst
    template: https://github.com/econ-ark/econ-ark-myst.git
```

An export whose `output` ends in `.typ` writes the template's own files beside it, `econ-ark.typ`, `ark/` and `brand/`, and MyST writes them once. A later build regenerates the article's `.typ` from the template it fetched and leaves those siblings at the version that first wrote them; `myst clean --templates` empties the template cache and leaves them too. After the theme gains an option, the fresh article calls the old module and typst stops:

```text
error: unexpected argument: wide-figures
```

Delete the copies beside the export and build again. MyST builds a PDF export in a temporary directory that carries the fetched template with it, so that form never hits this.

The site side does need copying. Every site option that gives a file path, `style`, `logo`, `logo_dark` and `favicon`, is resolved against the local directory, and a URL there fails with `ENOENT`. A site that wants this look copies the files it needs into its own repository:

| Copy | To get |
|------|--------|
| `theme.css` | Palette, typefaces, tables, admonitions, the four-curve rule and the Econ-ARK mark over the title, which is the whole look in one file. The mark is embedded in it, so nothing else has to come with it |
| `logo.png`, `logo-dark.png` | The lockup in the site header, day and night |
| `favicon.png` | The browser tab |
| `banner.svg` | The default banner behind an article-theme title card |
| `ark.mplstyle` | The palette in a figure a notebook draws, once that notebook runs again |
| `ark-paper.mplstyle` | The same palette at the size a paper prints, with the line ramp as the cycle |
| `ark-figures.json` | The colours by name and the two printed widths, for a repository drawing its own figures |

`theme.css` alone is enough for the typography and the palette. Three of the rest are the site chrome, `banner.svg` a default for a paper, `ark.mplstyle` the figures. To refresh them later:

```sh
curl -sLO "https://raw.githubusercontent.com/econ-ark/econ-ark-myst/main/theme.css"
for f in logo.png logo-dark.png favicon.png banner.svg ark.mplstyle ark-paper.mplstyle ark-figures.json; do
  curl -sLO "https://raw.githubusercontent.com/econ-ark/econ-ark-myst/main/brand/$f"
done
```

`banner.svg` is a default banner for a paper that wants one: the brand blue behind four consumption functions that rise towards their asymptotes, in the colours and the order of the logo curves, each carrying the kink the logo draws. article-theme lays its title card over the middle of a banner. Below it the curves run out, off the right edge where the field is open. Set it for every page under `project:`, or for one page in its own frontmatter:

```yaml
project:
  banner: banner.svg
```

book-theme shows `logo.png` in the site's navigation, where article-theme leaves that place empty beside a paper. `theme.css` carries its own copy of the mark and sets it over the title, in a black wordmark. At night both marks rest on a white plate.

The stylesheet serves the fonts itself. `fonts/` holds Fira Sans and Fira Mono subset to Latin as woff2, about 125KB for the seven faces, and `theme.css` declares an `@font-face` for each. A site copies them over by naming the directory under the project's `static_files`, which is what this repository's own `myst.yml` does:

```yaml
project:
  static_files:
    - fonts
```

A site that skips them still reads correctly, since the stack falls back to the system sans, but it will not be set in the faces the PDF uses.

The site's navigation, sidebar and search keep the theme's own typeface, which the theme sizes its columns for.

## Known limitations

| Symptom | Cause | Workaround |
|---------|-------|------------|
| An `aside`, a `glossary`, a `mermaid` diagram, a `dropdown` or a `{kbd}` role is absent from the PDF, though the site shows it | MyST converts none of these to Typst. It says so, once each, as `Unhandled Typst conversion for node of "..."`, and exports the rest of the paper | Keep them out of a paper meant for print, or write the passage in a `raw:typst` block. `check_myst_errors` fails a run that logs one |
| A paper using the `{term}` role fails its Typst export with `unclosed label` | The generated Typst carries the term into a label verbatim. A term of more than one word puts a space inside `<...>`, which Typst cannot parse | Write the glossary entry as ordinary text, since `glossary` reaches no PDF either |
| `[Section %s](#label)` prints "Section ??" | MyST resolves `%s` to nothing for headings in a single-article export, even with `numbering: headings: true` ([mystmd#3035](https://github.com/jupyter-book/mystmd/pull/3035)) | Refer to sections by name with `@label` or `[](#label)`, which print the section title |
| A table that breaks across pages has no rule at the foot of each page before the last | The table package MyST uses draws rules only at fixed rows | The header, with its rules, repeats on each page, and the last page ends with the bottom rule |
| The same sources give a PDF whose lines break differently on another machine | The requested font weight falls midway between the two nearest installed files, and Typst breaks that tie by the order it found them in, which is the filesystem's. A family with Medium and Bold but no SemiBold puts a request for semibold exactly between them | Ask for a weight a file actually carries, as the template now does with 500. `pdffonts` on both PDFs lists the file each one embedded |
| A paper built against this template's URL shows none of a change that is on main | MyST keeps its clone of the template under `_build/templates/typst` and reuses it without re-fetching. The build takes the copy downloaded first. Its export comes out identical to the last one, which reads as a build that did nothing. `--force` rebuilds the paper without refreshing the clone | `myst clean --templates -y`, then build. `pdffonts` on the export lists the faces, which tells you which version of the template produced it |
| A bibliography title reads "Stock Prices, News, In Markets" | Typst's title casing capitalizes a small word after a comma. The template lowercases And, Or, Nor, But, Of, The and For there, and leaves In, To and An, which can be first names | Write the word in braces in the `.bib` file, as in `{in}` |
| A long table without a caption prints `state("tablex_tablex_header_pages__...") did not converge` | The table package MyST uses repeats the header on each page and needs more layout passes than Typst allows | Ignore the warning, because the table still breaks across pages with its header repeated |
| A short table or figure leaves white space at the foot of a page | A table or figure that fits on one page moves whole to the next page. One taller than a page breaks across pages | Move the paragraph that introduces it, or split the table |

## Example

`examples/paper.md` exercises every field above, `examples/minimal.md` uses as few as possible, and `examples/tall-table.md` holds a table taller than a page. The project's `myst.yml` is at the root of the repository, beside the template it exports with. Run the build there. Its output, `examples/exports/paper.pdf`, is tracked. The PDF does not carry a creation timestamp, so rebuilding an unchanged example on the same machine leaves it byte-identical. Across machines the checks compare the rendered pages, since a font subset tag and an XMP instance id can differ between two builds that draw the same thing.

```bash
myst build --typst
```

![](brand/thumbnail.png)

## The site half, in use

[DemARK](https://github.com/econ-ark/DemARK) takes this theme as a submodule. Its landing uses the
hero, the section headings and the step cards, and its notebook pages the book-theme chrome.

| Landing | Dark | A notebook page |
| --- | --- | --- |
| ![](docs/screenshots/demark-landing.png) | ![](docs/screenshots/demark-landing-dark.png) | ![](docs/screenshots/demark-notebook.png) |

## Checks

`scripts/check-examples.sh` rebuilds the examples and reads what they produced. It fails when a PDF was not written, when a literal `??` marks an unresolved reference, when text from a template feature is missing, when the PDF carries a creation timestamp, when the tall table stays on one page and runs off its foot, when a caption is orphaned from its table, when the tracked PDF's text or rendered pages no longer match what the sources produce, when a font weight resolved to a file the template did not ask for, when more than one installed file offers a weight the template uses, when either theme's site is missing the stylesheet, the banner, a logo, the favicon, the paper as a download, or the classes the stylesheet reaches the paper through, when an admonition's rule is off the palette, when a definition term or a subfigure label comes out unbranded, and when Typst warns about a file of this template rather than an imported package. `myst build` exits 0 in all of these cases. `--self-test` seeds each defect and confirms the check catches it. CI runs both on every push with the same Typst, mystmd and fonts used for the tracked PDF.

## License

MIT; adapted from [curvenote-templates/openrxivlabs](https://github.com/curvenote-templates/openrxivlabs). See [LICENSE](LICENSE).
