#import "brand.typ": *
#import "figures.typ": arkWalk, figureWide

// Booktabs styles for the tables MyST writes with tablex: a bold header, horizontal rules only.
// Cells are ragged and unhyphenated, since a justified narrow cell stretches and splits its words.
#let tableCells(size) = cell => {
  let body = {
    set par(justify: false)
    set text(size: size, hyphenate: false)
    cell.content
  }
  (..cell, content: if cell.y == 0 { strong(body) } else { body })
}
// Only arkTablex knows the row count; a style on its own draws just the top and header rules
#let tableRules(header-rows: 1, rows: none) = line => {
  line.stroke = if line.y == 0 or line.y == rows { arkGrey + 0.75pt } else if line.y == header-rows { arkGrey + 0.5pt } else { 0pt }
  line
}
#let arkTableStyle = (map-cells: tableCells(9pt), auto-vlines: false, map-hlines: tableRules())
#let smallTableStyle = (map-cells: tableCells(7pt), auto-vlines: false, map-hlines: tableRules())

// A caption's words, flattened
#let arkCaptionText(body) = {
  if body == none {
    ""
  } else if type(body) == str {
    body
  } else if body.func() == [ ].func() {
    // A space has none of the fields read below, and without this the words run together
    " "
  } else {
    let parts = body.fields()
    if "text" in parts {
      parts.text
    } else if "children" in parts {
      parts.children.map(arkCaptionText).join("")
    } else if "body" in parts {
      arkCaptionText(parts.body)
    } else {
      // Tells apart two captions that differ only in the work they cite
      repr(body)
    }
  }
}

// The whole caption, since two tables on a page can share any opening
#let arkCaptionKey(caption) = {
  if caption == none { return "" }
  arkCaptionText(caption.body).replace(regex("\\s+"), " ").trim()
}

// The captions of the tables written in Typst, inside fullwidth or not
#let arkNativeCaptions(body) = arkWalk(body, (figure, metadata)).map(((node, _)) => {
  if node.func() == figure {
    if node.at("kind", default: table) == table { (arkCaptionKey(node.at("caption", default: none)),) } else { () }
  } else if type(node.value) == dictionary and "ark-fullwidth" in node.value {
    arkNativeCaptions(node.value.ark-fullwidth)
  } else { () }
}).flatten().filter(key => key != "")

// Hides a MyST table that has a Typst twin: README, "Tables that arrive twice". The captions are
// read before layout, since a query here costs a layout pass and long papers have none to spare.
#let arkTwinnedTables(doc) = {
  let twins = arkNativeCaptions(doc)
  if twins.len() == 0 { return doc }
  show figure.where(kind: "table"): it => if it.has("label") and arkCaptionKey(it.caption) in twins {
    // Hidden and not dropped, since references point at its label
    place(hide(it))
    counter(figure.where(kind: "table")).update(n => n - 1)
  } else { it }
  show figure.where(kind: table): it => context {
    let key = arkCaptionKey(it.caption)
    let parsed = query(selector(figure.where(kind: "table")).before(it.location()))
    if key == "" or not parsed.any(other => arkCaptionKey(other.caption) == key) { return it }
    // The kind MyST's own tables have, so the two share one count
    figure(
      it.body,
      caption: it.caption,
      kind: "table",
      supplement: it.supplement,
      alt: it.alt,
      numbering: it.numbering,
      placement: it.placement,
      scope: it.scope,
      gap: it.gap,
      outlined: it.outlined,
    )
  }
  doc
}

// Wraps MyST's tablex to count the rows, which the bottom rule needs, and to style a table MyST left unstyled.
// Bind it with `#let tablex = arkTablex.with(tablex)`: template.typ does, and each article of a multi-article export must.
#let arkTablex(base, ..args) = {
  let named = args.named()
  let cols = named.at("columns", default: auto)
  let ncols = if type(cols) == int { cols } else if type(cols) == array { cols.len() } else { none }
  // A plain cell fills one grid slot and a cellx fills its colspan times its rowspan; hlinex and vlinex count zero
  let slots = args.pos().map(item => if type(item) != dictionary { 1 } else if item.at("tablex-dict-type", default: none) == "cell" { item.at("colspan", default: 1) * item.at("rowspan", default: 1) } else { 0 }).sum(default: 0)
  let rows = if ncols != none and ncols > 0 { calc.ceil(slots / ncols) }
  let style = arkTableStyle + named
  style.insert("map-hlines", tableRules(header-rows: named.at("header-rows", default: 1), rows: rows))
  // A widened table fills the wide width, as a wide figure does: the label column keeps its width, the rest share it
  context {
    let wideStyle = style
    if figureWide.get() and type(cols) == int and cols > 1 {
      wideStyle.insert("columns", (auto,) + (1fr,) * (cols - 1))
    }
    base(..wideStyle, ..args.pos())
  }
}
