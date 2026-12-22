// Typst re-exports the names of a glob-imported module, so template.typ imports this file alone
#import "@preview/pubmatter:0.2.2"
#import "ark/brand.typ": *
#import "ark/layout.typ": *
#import "ark/figures.typ": *
#import "ark/tables.typ": *
#import "ark/frontmatter.typ": *
#import "ark/blocks.typ": *
#import "ark/typography.typ": *
#import "ark/floats.typ": *

// MyST's imports overwrite this in a document that has a table
#let tablex = none

// template.yml describes the options and the fields
#let template(
  frontmatter: (),
  heading-numbering: "1.1.1",
  kind: none,
  jel: (),
  linenumbers: false,
  binder: none,
  page-start: none,
  last-page: none,
  keypoints: none,
  // Kept out of frontmatter, so the page header does not repeat it
  doi: none,
  arxiv: none,
  zenodo: none,
  volume: none,
  issue: none,
  summary: none,
  dedication: none,
  epigraph: none,
  reviewers: (),
  editors: (),
  source: none,
  funding: (),
  copyright: none,
  code-license: none,
  remark: none,
  binder-label: "Run online",
  figure-placement: "none",
  site-url: none,
  twinned-tables: none,
  wide-figures: none,
  appendix-from: none,
  downloads: (),
  body
) = {
  let fm = pubmatter.load(frontmatter)
  // pubmatter.load drops a document-level github
  let github = frontmatter.at("github", default: none)

  // No creation timestamp, so rebuilding an unchanged paper gives identical bytes
  set document(title: fm.title, author: fm.authors.map(author => author.name), date: none)
  if page-start != none { counter(page).update(page-start) }
  state("THEME").update((color: arkBlue, font: sansFont))
  let runningText = (font: sansFont, size: 8pt, fill: arkGrey)
  set page(
    paper: paperSize,
    margin: (left: marginLeft, right: marginRight, top: marginTop, bottom: marginBottom),
    header: {
      set text(..runningText)
      // A title that wraps here prints over the body, so it is cut to one line
      context {
        let title = fm.at("short-title", default: fm.title)
        let room = textColumn() - measure(fm.citation).width - 4em.to-absolute()
        let words = title.split(" ")
        while words.len() > 1 and measure(words.join(" ") + sym.dots.h).width > room { let _ = words.pop() }
        let shown = if measure(title).width > room { words.join(" ") + sym.dots.h } else { title }
        pubmatter.show-page-header((..fm, short-title: shown))
      }
    },
    footer: block(
      width: 100%,
      stroke: (top: 0.5pt + arkRule),
      inset: (top: 8pt, right: 2pt),
      context [
        #set text(..runningText)
        #if "venue" in fm [#fm.venue#if volume != none [ #volume]#if issue != none [ (#issue)]]
        #h(1fr)
        #counter(page).display()
      ]
    ),
  )

  // Before the title block, whose author notes take only the rules set before them
  show: arkTypography.with(heading-numbering, site-url)

  place(top, dx: railOffset, box(width: railWidth, link(venueUrl, venueLogo)))

  {
    set par(first-line-indent: 0pt, justify: false)
    let fm-title = fm
    // An author's note hangs off that author's name
    fm-title.authors = fm.authors.map(a => if "note" in a {
      a + (name: [#a.name#footnote(numbering: authorNoteSymbol, a.note)])
    } else { a })
    titleBlock(fm-title)
  }
  counter(footnote).update(0)

  let corresponding = pubmatter.get-corresponding-author(fm)
  // Only web addresses print; a download that points to one of the project's own exports resolves on the MyST site alone
  let webDownloads = downloads.filter(d => d.url.starts-with(regex("https?://")))
  let bibtex = webDownloads.find(d => d.url.ends-with(".bib"))
  let formats = webDownloads.filter(d => not d.url.ends-with(".bib"))
  // source and github often name the same thing, so one column prints source, or else github
  let repoUrl = if source != none { source } else { github }
  // At most four, one per logo color
  let materials = (
    if repoUrl != none {
      // Boxed parts make the slash the preferred break and leave copied text unchanged; a part too
      // long for its column still breaks at its hyphens
      let repo = repoUrl.replace(regex("^https?://(www\.)?github\.com/"), "").trim("/")
      let broken = repo.split("/").map(part => box(part)).intersperse("/").join()
      ("Code", [#link(repoUrl, broken)#if code-license != none [ \ #materialNote[#link(code-license.url, code-license.id) license]]])
    },
    if binder != none {
      (binder-label, [#link(binder)[Launch] \ #materialNote[Starts in a few minutes]])
    },
    if remark != none {
      ("REMARK", [#link("https://econ-ark.org/materials/" + remark, remark) \ #materialNote[on econ-ark.org]])
    },
    if formats.len() > 0 {
      ("Download", formats.map(d => link(d.url, d.title)).join(linebreak()))
    },
  ).filter(x => x != none)

  // The DOI follows the citation as a URL, as Chicago style asks; the others follow as short links
  let versions = (
    if doi != none { link("https://doi.org/" + doi.replace(regex("^https?://(dx\.)?doi\.org/"), "")) },
    if arxiv != none { link(arxiv, "arXiv:" + arxiv.replace(regex("^https?://(www\.)?arxiv\.org/(abs|pdf)/|\.pdf$"), "")) },
    if zenodo != none { link(zenodo, "Zenodo archive") },
    if bibtex != none { link(bibtex.url, "BibTeX") },
  ).filter(x => x != none)
  let pages = if page-start != none and last-page != none { str(page-start) + "-" + str(last-page) }
  let year = if type(fm.date) == datetime { fm.date.year() }

  let railHead = (
    // Shown once the paper has a persistent identifier, which marks it as ready to cite
    if versions.len() > 0 {
      railItem("Cite as", {
        citation(frontmatter.authors, year, frontmatter.title, frontmatter.at("venue", default: none), volume, issue, pages)
        // On a new line, a long URL breaks once
        for version in versions {
          linebreak()
          version
        }
      })
    },
    if corresponding != none and "email" in corresponding {
      railItem("Correspondence", [#corresponding.name\ #link("mailto:" + corresponding.email, corresponding.email)])
    },
  )

  // Moves under the abstract when it does not fit the rail: (label, rail form, run-in form)
  let fundingText = funding.filter(f => f != "").map(closeSentence).join(" ")
  let railExtra = (
    ..(("Reviewers", reviewers), ("Editors", editors)).map(((label, names)) => {
      if names.len() > 0 { (label, names.join(linebreak()), names.join(", ")) }
    }),
    if fundingText != none { ("Funding", fundingText, fundingText) },
  ).filter(x => x != none)

  let railNotice = {
    let license = frontmatter.at("license", default: none)
    let notice = {
      // Repeats the rail's setting: without it the line spacing is the 7.5pt text's
      set par(justify: false)
      set text(size: 6.5pt, fill: arkGrey)
      copyrightNotice(frontmatter.authors, year, copyright, license)
    }
    if license != none {
      railItem([License #h(1fr) #pubmatter.show-license-badge(color: arkGrey, fm)], notice)
    } else if copyright != none {
      railItem("Copyright", notice)
    }
  }

  // Margin rail, bottom: what kind of paper this is, then the information a reader acts on
  let railBottomWith(extras) = {
    // Rail size set here so line spacing scales with the small type
    set text(font: sansFont, size: 7.5pt)
    set par(first-line-indent: 0pt, justify: false, leading: 0.5em, spacing: 0.6em)
    if kind != none {
      arkLabel(kind, size: 11pt)
      parbreak()
    }
    // MyST fills a missing date with the build date
    if type(fm.date) == datetime {
      text(fill: arkGrey, fm.date.display("[month repr:long] [day padding:none], [year]"))
    }
    v(1.6em)
    grid(
      columns: 1,
      row-gutter: 1.6em,
      ..(
        ..railHead,
        ..extras.map(((label, railBody, _)) => railItem(label, railBody)),
        railNotice,
      ).filter(x => x != none)
    )
  }

  context {
    let height(it) = measure(block(width: textColumn() * railWidth, it)).height
    let keyPointsTop = height(venueLogo) + 2.4em.to-absolute()
    let railRoom = textHeight() - keyPointsTop - 1em.to-absolute() - 10pt
    // The 0.9 allows for the footnotes, which railRoom omits and place(bottom) lands above, 43pt up
    // for two. Without it a 573pt rail in 576pt printed over the logo.
    let railWithExtra = railBottomWith(railExtra)
    let railExtraFits = height(railWithExtra) <= railRoom * 0.9
    let railBottom = if railExtraFits { railWithExtra } else { railBottomWith(()) }
    // Key points print under the logo unless they would run into the bottom of the rail
    let railKeyPoints = keypoints != none and keyPointsTop + height(keyPoints(keypoints)) + 3em.to-absolute() + height(railBottom) + 10pt <= textHeight()

    place(left + bottom, dx: railOffset, dy: -10pt, box(width: railWidth, railBottom))
    if railKeyPoints {
      place(top, dx: railOffset, dy: keyPointsTop, box(width: railWidth, keyPoints(keypoints)))
    }

    block(above: 1.4em, below: 2em, inset: (x: 1.5em), {
      set par(first-line-indent: 0pt)
      set text(size: 10pt)
      if "abstracts" in fm {
        for abs in fm.abstracts {
          labeledField(abs.title, abs.content, size: 9.5pt)
          parbreak()
        }
      }
      // theme.css changes the site's hardcoded "Plain Language Summary" to this label
      if summary != none {
        v(0.5em)
        labeledField("Summary", summary, size: 9.5pt)
        parbreak()
      }
      set text(size: 9pt)
      set par(justify: false, spacing: 0.65em)
      if "keywords" in fm and fm.keywords.len() > 0 {
        v(0.5em)
        labeledField("Keywords", fm.keywords.join(", "))
        parbreak()
      }
      if jel.len() > 0 {
        labeledField("JEL codes", jel.join(", "))
      }
      if not railExtraFits {
        for (label, _, runIn) in railExtra {
          parbreak()
          labeledField(label, runIn)
        }
      }
      if keypoints != none and not railKeyPoints {
        v(1.1em, weak: true)
        keyPoints(keypoints, size: 9pt)
      }
      v(if materials.len() > 0 { 1.3em } else { 1.8em }, weak: true)
      materialsBlock(materials)
    })
  }

  if dedication != none {
    align(center, text(style: "italic", dedication))
    v(0.9em)
  }
  if epigraph != none {
    // At the right, as wide as its longest line up to 72%, its lines from one left edge. A quote's
    // attribution would follow that alignment, so this rule sets it upright at the right.
    let quotation = {
      set par(justify: false)
      set text(size: 9pt, style: "italic")
      show quote.where(block: true): it => {
        block(it.body)
        if it.attribution != none {
          align(right, text(style: "normal")[#sym.dash.em #it.attribution])
        }
      }
      epigraph
    }
    layout(size => align(right, block(
      width: calc.min(measure(quotation).width, size.width * 0.72),
      align(left, quotation),
    )))
    v(0.9em)
  }

  // After the front matter, which prints without line numbers
  set par.line(numbering: if linenumbers { n => text(font: sansFont, size: 7pt, fill: arkGrey, str(n)) })

  let wideLabels = arkLabelList(wide-figures)
  let twinnedSpec = arkTwinnedSpec(twinned-tables)
  let appendixLabels = arkLabelList(appendix-from)

  show: arkFloats.with(figure-placement, wideLabels)
  // Last, so it reaches a twinned table before the rules above wrap it
  show: arkTwinnedTables.with(twinnedSpec)

  set bibliography(title: [References], style: "chicago-author-date")
  show bibliography: (it) => {
    set text(9.5pt)
    set par(first-line-indent: 0pt, justify: false)
    set block(spacing: 0.7em)
    // Typst's title casing capitalizes a small word after a comma: "Money, Credit, And Banking".
    // In, To and An can be given names, so they stay as set.
    show regex(", (And|Or|Nor|But|Of|The|For) "): m => lower(m.text)
    it
  }

  body

  // A label that points at nothing, or at the wrong kind of thing, would otherwise pass silently
  context {
    let wrong = ()
    let isFigure(el) = el.func() == figure
    for (option, labels, wanted, fits) in (
      ("twinned_tables", twinnedSpec, "table", el => isFigure(el) and el.kind == "table"),
      ("wide_figures", wideLabels, "figure", isFigure),
      ("appendix_from", appendixLabels, "heading", el => el.func() == heading),
    ) {
      // twinned_tables is auto for "all" and none when unset
      if type(labels) != array { continue }
      for name in labels {
        let found = query(label(name))
        if found.len() == 0 {
          wrong.push(option + " names " + name + ", which this document carries no label for")
        } else if not found.any(fits) {
          wrong.push(option + " names " + name + ", which is a label on no " + wanted)
        }
      }
    }
    if appendixLabels.len() > 1 {
      wrong.push("appendix_from names " + str(appendixLabels.len()) + " labels, and one heading opens the appendices")
    }
    // arkMarkAppendix does not reach a heading nested in another element
    if (
      appendixLabels.len() == 1
        and query(<appendix>).len() == 0
        and query(label(appendixLabels.at(0))).any(el => el.func() == heading)
    ) {
      wrong.push("appendix_from names " + appendixLabels.at(0) + ", a heading nested inside another element, where no marker can be put in front of it")
    }
    // A hidden table whose twin never came is lost, and the next Typst table takes its number
    let hidden = arkTwinsHidden.final().first()
    let taken = arkTwinsTaken.final().first()
    if hidden != taken {
      wrong.push("twinned_tables hid " + str(hidden) + " tables against " + str(taken) + " Typst twins standing in for them: each hidden table needs its twin next, under the same caption")
    }
    // The join of an empty array is none, and assert does not accept none as a message
    if wrong.len() > 0 { assert(false, message: wrong.join("; ")) }
  }
}
