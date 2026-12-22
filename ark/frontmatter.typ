#import "@preview/pubmatter:0.2.2"
#import "brand.typ": *

// A "Label  content" run-in field of the front matter
#let labeledField(label, content, size: 8.5pt) = {
  arkLabel(label, size: size)
  h(0.7em)
  content
}

#let railItem(title, content) = {
  arkLabel(title)
  linebreak()
  content
}

// (label, body) groups in quarter-width columns. The four rules always print, one per logo color;
// with no groups they are the divider that ends the front matter.
#let materialsBlock(groups) = {
  set text(font: sansFont, size: 8pt)
  set par(first-line-indent: 0pt, justify: false, leading: 0.45em, spacing: 0.45em)
  if groups.len() > 0 {
    arkLabel("Materials", size: 8.5pt)
    v(5pt, weak: true)
  }
  grid(
    columns: (1fr,) * 4,
    column-gutter: 1.4em,
    row-gutter: 4pt,
    ..arkCurves.map(color => line(length: 100%, stroke: 1pt + color)),
    ..groups.map(((label, body)) => {
      text(size: 7pt, fill: arkGrey, label)
      linebreak()
      body
    }),
  )
}

#let materialNote(body) = text(size: 6.5pt, fill: arkGrey, body)

#let keyPoints(body, size: 8pt) = {
  set text(font: sansFont, size: size)
  set par(first-line-indent: 0pt, justify: false, leading: 0.5em, spacing: 0.7em)
  set list(marker: text(fill: arkBlue, sym.bullet), indent: 0pt, body-indent: 0.5em, spacing: 0.8em)
  // Title case, as myst-theme labels this part; half a point under the text, like the other labels
  arkLabel("Key Points", size: size - 0.5pt)
  v(0.6em, weak: true)
  body
}

#let present(parts, sep) = parts.filter(x => x != none).join(sep)

// An author's family name with its particle, such as "van Beethoven", or else the full name
#let familyName(a) = present((a.at("particle", default: none), a.at("family", default: a.name)), " ")

// Authors as an author-date citation names them: "Carroll", "Carroll and Lujan", "Carroll et al."
#let shortAuthors(authors) = if authors.len() > 2 { familyName(authors.first()) + " et al." } else { authors.map(familyName).join(" and ") }

#let closeSentence(s) = if s.ends-with(regex("[.?!]")) { s } else { s + "." }

// The copyright field replaces the authors as holder, or the whole line when it already contains a
// copyright sign
#let copyrightNotice(authors, year, copyright, license) = {
  let holder = if copyright != none and (copyright.contains("©") or lower(copyright).starts-with("copyright")) {
    copyright
  } else {
    present(("Copyright ©", if year != none { str(year) }, if copyright != none { copyright } else { shortAuthors(authors) }), " ")
  }
  [#closeSentence(holder) ]
  if license != none {
    // pubmatter's wording, so existing papers read the same
    let terms = (
      "CC-BY-4.0": [, which enables reusers to distribute, remix, adapt, and build upon the material in any medium or format, so long as attribution is given to the creator],
      "CC-BY-NC-4.0": [, which enables reusers to distribute, remix, adapt, and build upon the material in any medium or format for _noncommercial purposes only_, and only so long as attribution is given to the creator],
      "CC-BY-NC-SA-4.0": [, which enables reusers to distribute, remix, adapt, and build upon the material in any medium or format for noncommercial purposes only, and only so long as attribution is given to the creator. If you remix, adapt, or build upon the material, you must license the modified material under identical terms],
      "CC-BY-ND-4.0": [, which enables reusers to copy and distribute the material in any medium or format in _unadapted form only_, and only so long as attribution is given to the creator],
      "CC-BY-NC-ND-4.0": [, which enables reusers to copy and distribute the material in any medium or format in _unadapted form only_, for _noncommercial purposes only_, and only so long as attribution is given to the creator],
    )
    [This article is distributed under the terms of the #link(license.url, license.name) license#terms.at(license.id, default: none).]
  }
}

// Chicago author-date entry for the paper itself, the style of its reference list.
// Lists up to three authors; with more, the first author and "et al."
#let citation(authors, year, title, venue, volume, issue, pages) = {
  let inverted(a) = if "family" in a { present((familyName(a), a.at("given", default: none), a.at("suffix", default: none)), ", ") } else { a.name }
  let direct(a) = if "family" in a { present((present((a.at("given", default: none), familyName(a)), " "), a.at("suffix", default: none)), ", ") } else { a.name }
  let first = inverted(authors.first())
  let names = if authors.len() <= 3 {
    (first, ..authors.slice(1).map(direct)).join(", ", last: ", and ")
  } else {
    first + ", et al"
  }
  [#closeSentence(names) ]
  if year != none [#year. ]
  ["#closeSentence(title)"]
  if venue != none {
    [ #emph(venue)]
    if volume != none [ #volume]
    if issue != none [ (#issue)]
    if pages != none [: #pages]
    [.]
  }
}

// Footnote marks for an author's note. Typst's own "*" sequence runs * then a dagger, and
// pubmatter already prints a dagger against an equal contributor, so this one leaves it out.
#let authorNoteSymbol = n => ("*", "‡", "§", "¶").at(calc.rem(n - 1, 4))

// pubmatter's own title block sets the authors in "semibold", which resolves by discovery order
// when the face lacks a file for that weight
#let titleBlock(fm) = {
  pubmatter.show-title(fm)
  pubmatter.show-authors(fm, weight: 500)
  pubmatter.show-affiliations(fm)
}
