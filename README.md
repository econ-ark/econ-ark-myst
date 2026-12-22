# Econ-ARK MyST Template

A Typst PDF template and a site stylesheet for Econ-ARK working papers, REMARKs and technical reports written in [MyST](https://mystmd.org).

![](brand/thumbnail.png)

Add an export to the article's frontmatter and run `myst build --typst`:

```yaml
exports:
  - format: typst
    template: https://github.com/econ-ark/econ-ark-myst.git
    output: exports/paper.pdf
    kind: Working paper
```

`examples/paper.md` uses most of the features below. MyST downloads the template once and never updates it, even with `--force`. Run `myst clean --templates -y` to get the current version.

## Requirements

- Typst 0.13 or newer.
- Fira Sans, Fira Mono and Fira Math. Run `scripts/fonts.sh install` from a clone of this repository. Without them the paper builds in New Computer Modern, and another release, or a second copy of Fira Sans in `otf`, breaks lines differently.

## Frontmatter

`title` and `authors` are required. The site header comes from `myst.yml` alone, so write the fields of the first group there, under `project:`; the PDF gets them too. Written in the paper, they leave the site's header blank without a warning.

```yaml
# myst.yml, under project:
date: 2026-09-16                  # the build date when unset
subject: Working paper            # or REMARK; the `kind` option overrides it
doi: 10.5281/zenodo.0000000       # doi, arxiv or zenodo adds "Cite as" to the margin
arxiv: https://arxiv.org/abs/2609.00000
zenodo: https://zenodo.org/records/0000000
venue:
  title: Econ-ARK Working Papers
volume:
  number: 1                       # for the PDF
  title: '1'                      # for the site
issue:
  number: 3
  title: '3'
first_page: 1
last_page: 3
open_access: true
license:
  content: CC-BY-4.0
  code: MIT
copyright: Econ-ARK               # in place of the authors' names
funding:                          # a list: mystmd 1.15.0 stops on a single object
  - statement: Support from the Example Foundation is gratefully acknowledged
    awards:
      - id: G-2026-00001
        name: Computational Economics Grant
reviewers:                        # MyST drops a `contributors` list
  - name: Rita Referee
editors:
  - name: Eddie Editor
github: https://github.com/econ-ark/LiqConstr
source: https://github.com/econ-ark/LiqConstr   # replaces github in the materials block
binder: https://econ-ark.org/materials/LiqConstr?dashboard
```

```yaml
# paper.md
title: Buffer Stock Saving with Heterogeneous Agents
subtitle: An example              # repeat it in myst.yml to show it on the site
short_title: Buffer Stock Saving  # running header
authors:
  - name:                         # an object only for a suffix; otherwise a string
      given: Jane
      family: Economist
      suffix: Jr.
    email: jane@example.org
    orcid: 0000-0002-7859-8394
    corresponding: true
    equal_contributor: true
    note: Also a visiting scholar at Econ-ARK.   # PDF only
    affiliations:
      - institution: Johns Hopkins University
        department: Department of Economics
        ror: 00za53h95
keywords: [consumption, precautionary saving]
tags: [D14, E21]                  # JEL codes
downloads:                        # web addresses only; a .bib goes to "Cite as"
  - title: Slides
    url: https://econ-ark.github.io/LiqConstr/LiqConstr-Slides.pdf
numbering:
  headings: false                 # the only numbering key the PDF uses
bibliography: [references.bib]
```

## Options

These go in the export block.

| Option | Description |
|--------|-------------|
| `kind` | Label in the margin, such as `Working paper` |
| `linenumbers` | `true` numbers the lines of the main text |
| `remark` | Name of the paper's REMARK on econ-ark.org, such as `LiqConstr` |
| `binder_label` | Label over the `binder` link, in place of "Run online" |
| `site_url` | Address of the project's site. Links to the project's other pages go there; otherwise they print as text, as references to labels on those pages always do |
| `figure_placement` | `none` (the default) keeps figures and tables where they are written, `auto`, `top` or `bottom` floats them |
| `wide_figures` | Labels of the figures and tables to widen over the margin rail, separated by commas |
| `twinned_tables` | `all`, or the labels of tables that have a Typst twin; see "Tables that arrive twice" |
| `appendix_from` | Label of the first appendix heading; see "Appendices" |

## Figures and tables

To float a single figure or table, put `#placeNextFigure("top")` in a raw Typst block just before it; it takes the values of `figure_placement`. `#widenNextFigure()` widens one the same way:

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

Widen a figure only from page two on, since page one's rail holds the logo and notes. Draw a plot at its printed width to keep its font sizes:

| Width | Points | Inches |
|-------|--------|--------|
| Text column | 361.8 | 5.03 |
| Wide, over the margin rail | 481.2 | 6.68 |

For a table that needs its own column widths, write it in Typst. `fullwidth` floats it over the rail; `fullwidth(float: false)` keeps it in place.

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

Refer to it as {raw:typst}`@tbl-wide`; a plain `@tbl-wide` fails the build.

### Tables that arrive twice

A generated fragment with both a LaTeX float and a Typst twin prints twice in the PDF. `twinned_tables` hides the LaTeX copy. `all` hides every table MyST parses, so list labels when only some have a twin. Put the label on the LaTeX copy, and the twin after it with the same caption.

### Raw LaTeX tables

In a ```` ```{raw} latex ```` table, MyST reports an error for each `\setlength`, `\addlinespace` or `\raggedright`, and an `\addlinespace` before a `\multicolumn` shifts the cells after it. Write ```` ```{latex} ```` instead, from `plugins/latex-layout.mjs`, which leaves the LaTeX export unchanged.

## Parts

Write a part as a `+++ {"part": "abstract"}` block or a frontmatter key.

| Part | In the PDF |
|------|------------|
| `abstract`, `summary` | Under the title |
| `keypoints` | In the margin, or under the abstract when they do not fit. A list of three or four points, at most 25 words each |
| `dedication` | Before the first heading |
| `epigraph` | After the dedication. A blockquote whose last line is `-- Name` |
| `declaration`, `acknowledgments`, `data_availability` | Unnumbered sections, in this order, before the references |
| `graphical_abstract`, `biography` | Omitted; they hold raw LaTeX for [elsarticle-myst](https://github.com/econ-ark/elsarticle-myst), which takes the same parts |

The build does not fail when text is lost or moved:

- Write a bare `+++` after the last part in a file, or every footnote in the paper disappears.
- A part missing from this table is dropped when it is written in the frontmatter.
- MyST turns a section headed Abstract, Summary, Keypoints, Dedication, Epigraph, Declaration or Acknowledgments into that part, so a closing "Summary" prints under the abstract. Retitle the section to keep it in place.

## Appendices

Write `(app-proofs)=` above the first appendix heading and set `appendix_from: app-proofs`. Top-level sections from there on are lettered, and the back matter and references print before them. To start the appendices on a new page, leave the option out and write this before the heading:

```text
:::{raw:typst}
#metadata("appendix") <appendix>
#pagebreak()
:::
```

`@app-proofs` prints "Appendix A" in the PDF and the section's title on the site, so word the sentence for both.

## Several articles in one PDF

Write one article that pulls in the others with MyST's `include` directive, and list the pages in the project's `toc`. An export with `articles:` loses the template's table and theorem styles, ignores each page's frontmatter, and prints figure numbers that disagree with the references to them.

## Unconverted math commands

MyST exits 0 without writing a PDF when an equation has a command that it cannot convert to Typst. Measured with mystmd 1.15.0 and Typst 0.15.1:

| Command | Write instead |
|---------|---------------|
| `\bm{x}` | `\boldsymbol{x}` |
| `\textbf{abc}`, `\textsf{abc}` | `\mathbf{\mathrm{abc}}`, `\mathsf{\mathrm{abc}}` |
| `\textup{abc}`, `\mathtt{abc}` | `\mathrm{abc}`, `\texttt{abc}` |
| `\textit{abc}`, `\mathit{abc}`, `\emph{abc}` | `abc` |
| `\mspace{3mu}` | `\,`, `\:`, `\;`, `\quad` or `\qquad` |
| `\phantom`, `\vphantom`, `\hphantom` | `\mathstrut`, for height alone |
| `\mathbin`, `\mathrel`, `\mathpunct`, `\mathinner`, `\mathopen`, `\mathclose` | The argument alone |
| `\displaystyle`, `\scriptstyle` | Leave it out |
| A `math:` macro with a parameter | The expression written out |

These print wrong: `\!` draws the next symbol over the one before, and `\mathbf{abc}` or `\mathsf{abc}` is italic without an inner `\mathrm`.

## The site

`theme.css` gives article-theme or book-theme the look of the PDF. Add this repository as a submodule, run its `scripts/fonts.sh webfonts`, and prefix the paths below with the submodule's folder. MyST does not accept a URL for `style`, `logo` or `favicon`.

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

```yaml
project:
  plugins:
    - plugins/fira-math.bundle.mjs
    - plugins/part-wrapper.mjs
    - plugins/latex-layout.mjs
  static_files:
    - fonts
  banner: brand/banner.svg
  thumbnail: preview.png          # the preview of a shared link, about 1200x630
  downloads:                      # article-theme ignores the paper's own list
    - file: exports/paper.pdf     # your own PDF
      title: Latest version
  parts:                          # book-theme's sidebar credit
    primary_sidebar_footer: brand/powered-by.md
```

[DemARK](https://github.com/econ-ark/DemARK) uses the theme this way:

| Landing | Dark | A notebook page |
| --- | --- | --- |
| ![](docs/screenshots/demark-landing.png) | ![](docs/screenshots/demark-landing-dark.png) | ![](docs/screenshots/demark-notebook.png) |

### Equations on the site

MyST's KaTeX draws equations in its own serif faces, whatever the stylesheet says. `plugins/fira-math.bundle.mjs` sets them in Fira Math instead. An equation it cannot parse stays in KaTeX. Write `\hat` over a single symbol, since `\widehat` overstretches.

### The parts the site has no slot for

Without `plugins/part-wrapper.mjs`, a declaration, dedication or epigraph shows on the site as an unmarked paragraph, and `graphical_abstract` and `biography` show their LaTeX source.

## Brand assets

`brand/` holds the logo, the favicon and the banner. The palette is in `theme.css` and `ark/brand.typ`.

### Figures drawn in a notebook

Use `brand/ark.mplstyle` for a figure on the site and `brand/ark-paper.mplstyle` for one in a paper, then run the notebook again. The path is relative to the notebook:

```python
plt.style.use("../econ-ark-myst/brand/ark-paper.mplstyle")
```

The paper style cycles through four blues, light to dark. Do not add black, which reads the same as the darkest.

| Line | Hex | L\* |
|------|-----|-----|
| `--ark-line-1` | `#82a3cd` | 66 |
| `--ark-line-2` | `#52759c` | 48 |
| `--ark-line-3` | `#1f476b` | 29 |
| `--ark-line-4` | `#002040` | 12 |
| `--ark-datum` | `#c3bfcd` | 78, for a reference path |

`brand/ark-figures.json` has the same colors by name and the two printed widths, for a script to load.

## Known limitations

| Symptom | Workaround |
|---------|------------|
| An `aside`, `glossary`, `mermaid`, `dropdown` or `{kbd}` is missing from the PDF, with only an `Unhandled Typst conversion` message | Write the passage as text or in a `raw:typst` block |
| `{term}` fails the export with `unclosed label` | Write the term as text |
| `[Section %s](#label)` prints "Section ??" ([mystmd#3035](https://github.com/jupyter-book/mystmd/pull/3035)) | Use `@label`, which prints the section's title |
| A title in the references reads "Stock Prices, News, In Markets" | Put the word in braces in the `.bib` file, as in `{in}` |
| A long table without a caption prints `state("tablex_...") did not converge` | Ignore it; the table is correct |
| An export to `.typ` stops with `unexpected argument` after a template update | Delete `econ-ark.typ`, `ark/` and `brand/` next to the export, then build again |

## Maintaining the template

`scripts/check-examples.sh` rebuilds the examples and sites and checks what they contain, since `myst build` exits 0 on many failures; `--self-test` checks the checks. `docs/known-gaps.md` lists what the suite misses. After an edit, regenerate the derived files:

- `plugins/fira-math.mjs`: `npm install`, then `npm run build:plugin`
- a color in `theme.css` or a margin in `ark/layout.typ`: `scripts/brand-figures.py`
- the template or `examples/paper.md`: `myst build --typst`, then commit `examples/exports/paper.pdf`

## License

MIT; adapted from [curvenote-templates/openrxivlabs](https://github.com/curvenote-templates/openrxivlabs). See [LICENSE](LICENSE). The notices of the packages in `plugins/fira-math.bundle.mjs` are at its top, and `scripts/fonts.sh webfonts` puts the font licenses in `fonts/`.
