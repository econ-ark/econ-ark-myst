#import "brand.typ": *
#import "blocks.typ": appendixNumber, appendixOf

// Rules for text in footnotes go here, before the title block: a footnote picks up only rules set before it
#let arkTypography(heading-numbering, site-url, doc) = {
  // A theme file colors a listing's tokens because show rules do not apply to them
  set raw(theme: "../brand/code.tmTheme")
  // Typst reads ' after a digit as a prime, so "Table 1's" would print one. A state exempts code,
  // whose quotes a reader pastes, since a show rule cannot see its surroundings.
  let inCode = state("ark-code", false)
  let asCode(it) = { inCode.update(true); it; inCode.update(false) }
  show raw.where(block: true): it => {
    set text(font: monoFont, size: 8pt)
    asCode(it)
  }
  // The empty box after _ and . lets a long name wrap without changing copied text
  show raw.where(block: false): it => {
    set text(font: monoFont)
    show regex("[_.]"): s => [#s#box()]
    asCode(it)
  }
  show regex("\d's\b"): it => context if inCode.get() { it } else { it.text.slice(0, -2) + sym.quote.r.single + "s" }
  // A compound breaks only at its own hyphen. The match runs space to space, since a run boundary
  // inside a word, as in econ-ark.org, costs the kerning there.
  show regex("\S*[\p{L}\d]-[\p{L}\d]\S*"): set text(hyphenate: false)

  // Links out of the document are blue and internal ones black. MyST writes a cross-reference as a
  // link, never as a ref, so the appendix lettering is here as well as in the ref rule.
  show link: it => if type(it.dest) == str {
    if not it.dest.starts-with("/") {
      text(fill: arkBlue, it)
    } else if site-url == none {
      // Another page of the project, by a path no PDF can follow
      it.body
    } else {
      text(fill: arkBlue, link(site-url.trim("/", at: end) + it.dest, it.body))
    }
  } else {
    context {
      let targets = query(it.dest)
      if targets.len() == 0 {
        // The label is on a page outside the export, and a link to it stops the build
        it.body
      } else {
        let appendix = appendixOf(targets.first())
        // The replacement matches this rule again, and the comparison stops that second pass
        let lettered = [Appendix #appendix]
        if appendix == none or it.body == lettered { it } else { link(it.dest, lettered) }
      }
    }
  }
  show cite: set text(fill: arkBlue)
  show ref: it => context {
    let appendix = appendixOf(it.element)
    if appendix == none { it } else { link(it.target)[Appendix #appendix] }
  }

  // 11pt keeps the measure under 80 characters
  set text(..arkBodyText)
  set par(..arkBodyPar)
  show math.equation: set text(font: mathFont)
  set math.equation(numbering: "(1)")
  show math.equation.where(block: true): set block(spacing: 1.1em)
  set footnote.entry(separator: line(length: 25%, stroke: 0.5pt + arkGrey))
  show footnote.entry: set text(size: 8.5pt)

  set enum(indent: 1.2em, body-indent: 0.6em)
  set list(indent: 1.2em, body-indent: 0.6em)

  // Replacing the item drops the block Typst wraps it in, and this restores it
  show terms.item: it => block(above: 0.7em, below: 0.7em, {
    set par(first-line-indent: 0pt)
    arkLabel(it.term)
    h(0.7em)
    it.description
  })

  show quote.where(block: true): it => block(
    width: 100%,
    inset: (left: 0.9em),
    stroke: (left: 2pt + arkRule),
    {
      it.body
      if it.attribution != none {
        parbreak()
        text(font: sansFont, size: 9pt, fill: arkGrey, [#sym.dash.em #it.attribution])
      }
    },
  )

  set heading(numbering: heading-numbering)
  show heading: it => {
    let number = if it.numbering != none {
      context {
        let appendix = appendixNumber(it.location())
        let shown = if appendix == none { counter(heading).display(it.numbering) } else if it.level == 1 { [Appendix #appendix] } else { appendix }
        text(fill: arkGrey, weight: "regular", shown)
      }
      h(0.6em)
    }
    set par(first-line-indent: 0pt, justify: false)
    let (above, below, face) = if it.level == 1 {
      (1.8em, 0.9em, (font: sansFont, size: 13pt, weight: 500, fill: arkBlue))
    } else if it.level == 2 {
      (1.4em, 0.7em, (font: sansFont, size: 11pt, weight: 500))
    } else {
      (1.2em, 0.6em, (style: "italic"))
    }
    set text(..face)
    block(above: above, below: below, sticky: true, number + it.body)
  }

  doc
}
