[#- macro s(value) -#]"[- value | replace("\\", "\\\\") | replace('"', '\\"') -]"[#- endmacro -#]
[#- macro field(key, value) -#][# if value #][-key-]: [-s(value)-],[# endif #][#- endmacro -#]
[#- macro terms(l) -#](id: [-s(l.id)-], name: [-s(l.name)-], url: [-s(l.url)-])[#- endmacro -#]
// s() escapes a string for Typst, field() writes a named argument that has a value, and terms()
// writes a license
#import "econ-ark.typ": *

// mystmd, through 1.15.0, writes \partial as `diff`, a math name Typst has since dropped for
// `partial`. Bound ahead of the imports, so a paper's own math macros, which MyST writes there,
// still win over these, and ahead of the content and the parts, which use them.
#let diff = sym.partial
// A TeX macro the converter cannot map passes through by name, called with its argument, or bare
// when the argument is one token: \texttt{ENGINE} arrives called, \mathord{\cdot} arrives bare.
#let texttt = math.mono
#let mathord = none
// Commands that take no argument arrive bare, so a symbol or a box binds each safely
#let coloneqq = sym.colon.eq
#let llbracket = sym.bracket.l.stroked
#let rrbracket = sym.bracket.r.stroked
#let mathstrut = box(width: 0pt, hide(sym.paren.l))

[-IMPORTS-]

// These replace the bindings of the imports above, under the names MyST looks up
#let proof = arkProof
#let noteBlock = arkAdmonitions.note
#let importantBlock = arkAdmonitions.important
#let tipBlock = arkAdmonitions.tip
#let hintBlock = arkAdmonitions.hint
#let seealsoBlock = arkAdmonitions.seealso
#let attentionBlock = arkAdmonitions.attention
#let cautionBlock = arkAdmonitions.caution
#let warningBlock = arkAdmonitions.warning
#let dangerBlock = arkAdmonitions.danger
#let errorBlock = arkAdmonitions.error
[# if IMPORTS #]
#let tablex = if tablex != none { arkTablex.with(tablex) }
#import "ark/subpar.typ" as subpar
[# endif #]

#show: template.with(
  frontmatter: (
    title: [-s(doc.title)-],
  [# if parts.abstract #]
    abstract: [
      [-parts.abstract-]
    ],
  [# endif #]
    [-field("subtitle", doc.subtitle)-]
    [-field("short-title", doc.short_title)-]
    [-field("venue", doc.venue.title)-]
  [# if doc.open_access #]
    // pubmatter shows the badge whenever the key is present, so open_access: false must leave it out
    open-access: true,
  [# endif #]
    [-field("github", doc.github)-]
  [# if doc.date #]
    date: datetime(
      year: [-doc.date.year-],
      month: [-doc.date.month-],
      day: [-doc.date.day-],
    ),
  [# endif #]
  [# if doc.keywords #]
    keywords: (
      [#- for keyword in doc.keywords -#][-s(keyword)-],[#- endfor -#]
    ),
  [# endif #]
    authors: (
  [# for author in doc.authors #]
      (
        name: [-s(author.name)-],
        [-field("family", author.nameParsed.family)-]
        [-field("given", author.nameParsed.given)-]
        [-field("particle", author.nameParsed.non_dropping_particle)-]
        [-field("suffix", author.nameParsed.suffix)-]
        [-field("orcid", author.orcid)-]
        [-field("email", author.email)-]
        [-field("note", author.note)-]
  [# if author.corresponding #]
        corresponding: [-author.corresponding.value-],
  [# endif #]
  [# if author.equal_contributor #]
        equal-contributor: [-author.equal_contributor-],
  [# endif #]
  [# if author.affiliations #]
        affiliations: ([#- for aff in author.affiliations -#]"[-aff.index-]"[#- if not loop.last -#],[#- endif -#][#- endfor -#]),
  [# endif #]
      ),
  [# endfor #]
    ),
    affiliations: (
  [# for aff in doc.affiliations #]
      (
        id: "[-aff.index-]",
  [# if aff.department and aff.name.indexOf(aff.department) == -1 #]
        name: [-s(aff.department ~ ", " ~ aff.name)-],
  [# else #]
        name: [-s(aff.name)-],
  [# endif #]
        [-field("ror", aff.ror)-]
      ),
  [# endfor #]
    ),
  [# if doc.license.content #]
    license: [-terms(doc.license.content)-],
  [# endif #]
  ),
  [-field("kind", options.kind or doc.subject)-]
  [# if parts.keypoints #]
  // as_list hands over one entry per point, whether the paper wrote a bullet list or a YAML list
  keypoints: list(
  [# for point in parts.keypoints #]
    [[-point-]],
  [# endfor #]
  ),
  [# endif #]
  [-field("doi", doc.doi)-]
  [-field("arxiv", doc.identifiers.arxiv)-]
  [-field("zenodo", doc.identifiers.zenodo)-]
  [-field("volume", doc.volume.number)-]
  [-field("issue", doc.issue.number)-]
  [-field("last-page", doc.last_page)-]
  [# if doc.tags #]
  jel: ([#- for code in doc.tags -#][-s(code)-],[#- endfor -#]),
  [# endif #]
  [# if options.linenumbers #]
  linenumbers: true,
  [# endif #]
  [-field("binder", doc.binder)-]
  [-field("binder-label", options.binder_label)-]
  [-field("figure-placement", options.figure_placement)-]
  [-field("remark", options.remark)-]
  [-field("site-url", options.site_url)-]
  [-field("twinned-tables", options.twinned_tables)-]
  [-field("wide-figures", options.wide_figures)-]
  [-field("appendix-from", options.appendix_from)-]
  [# if doc.downloads #]
  downloads: (
  [# for d in doc.downloads #]
  [# if d.url #]
    (url: [-s(d.url)-], title: [-s(d.title or d.filename or (d.url.split("/") | last))-]),
  [# endif #]
  [# endfor #]
  ),
  [# endif #]
  [# for name in ["summary", "dedication"] #]
  [# if parts[name] #]
  [-name-]: [
    [-parts[name]-]
  ],
  [# endif #]
  [# endfor #]
  [# if parts.epigraph #]
  // A last paragraph opening `--`, `---` or an em dash (code point 8212) and a space is the
  // attribution, as in MyST's blockquote transform
  [# set epiParas = parts.epigraph.trim().split("\n\n") #]
  [# set epiLast = epiParas | last | trim #]
  [# set epiDash = r/^---? /.test(epiLast) or (epiLast.charCodeAt(0) == 8212 and epiLast.charAt(1) == " ") #]
  epigraph: [
  [# if epiParas.length > 1 and epiDash #]
    #quote(block: true, attribution: [[-epiLast.slice(epiLast.indexOf(" ")).trim()-]])[
    [-epiParas.slice(0, -1).join("\n\n")-]
    ]
  [# else #]
    [-parts.epigraph-]
  [# endif #]
  ],
  [# endif #]
  [-field("source", doc.source)-]
  // MyST keeps one pool of people under doc.contributors, listing reviewers and editors as ids into it
  [# for group in [["reviewers", doc.reviewers], ["editors", doc.editors]] #]
  [# if group[1] #]
  [-group[0]-]: (
  [# for person in doc.contributors #]
  [# if group[1].includes(person.id) #]
    [-s(person.name)-],
  [# endif #]
  [# endfor #]
  ),
  [# endif #]
  [# endfor #]
  [# if doc.funding #]
  funding: (
  [# for entry in doc.funding #]
  [# if entry.statement #]
    [-s(entry.statement)-],
  [# endif #]
  [# for award in entry.awards #]
  [# if award.name and award.id #]
    [-s(award.name ~ " (" ~ award.id ~ ")")-],
  [# elif award.name or award.id #]
    [-s(award.name or award.id)-],
  [# endif #]
  [# endfor #]
  [# endfor #]
  ),
  [# endif #]
  [-field("copyright", doc.copyright)-]
  [# if doc.license.code #]
  code-license: [-terms(doc.license.code)-],
  [# endif #]
  [# if doc.numbering.heading_1.enabled === false or (doc.numbering.heading_1 === undefined and doc.numbering.all.enabled === false) #]
  heading-numbering: none,
  [# endif #]
  [# if doc.first_page #]
  page-start: [-doc.first_page-],
  [# endif #]
)

// Declarations come first, as on the site, whose theme prints them in the body
#let backMatter = [
[# for part in [["Declarations", parts.declaration], ["Acknowledgments", parts.acknowledgments], ["Data Availability", parts.data_availability]] #]
[# if part[1] #]
#heading(numbering: none)[[-part[0]-]]

[-part[1]-]
[# endif #]
[# endfor #]

[# if doc.bibtex #]
#bibliography([-s(doc.bibtex)-])
[# endif #]
]

// The back matter goes before an <appendix> marker, or at the end when there is none. A show rule,
// unlike a name, also reaches articles included in a multi-article export.
#show <appendix>: it => {
  // Reset, since the marker may be inside styled content
  set text(..arkBodyText)
  set par(..arkBodyPar)
  backMatter + it
}

[# if options.appendix_from #]
#arkMarkAppendix(arkLabelList([-s(options.appendix_from)-]).at(0, default: none))[
[# endif #]
[-CONTENT-]
[# if options.appendix_from #]
]
[# endif #]

#context if query(<appendix>).len() == 0 { backMatter }
