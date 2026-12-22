#import "brand.typ": *
#import "layout.typ": *

// Labels from an option, which MyST passes as a string and never a list: separated by commas or
// spaces, with or without the # a cross-reference uses
#let arkLabelList(value) = if value == none {
  ()
} else {
  value.split(regex("[,\\s]+")).map(part => part.trim("#")).filter(part => part != "")
}

// The elements of the given kinds at the top level of the body, in reading order, each with its
// path: the containers around it and its index in each
#let arkWalk(body, kinds) = {
  let sequence = ([a] + [b]).func()
  // An explicit stack: MyST's show rule before each figure nests the rest of the page one level
  // deeper, and recursion that deep passes Typst's limit on nested calls
  let stack = ((body, ()),)
  let found = ()
  while stack.len() > 0 {
    let (node, path) = stack.pop()
    if node.func() in kinds {
      found.push((node, path))
    } else if node.func() == sequence {
      // Reversed, for reading order. Only nodes that can lead to a match are pushed, since Typst
      // stops a while loop at 10,000 rounds.
      for (i, kid) in node.children.enumerate().rev() {
        if kid.func() in (..kinds, sequence) or kid.has("styles") { stack.push((kid, path + ((node, i),))) }
      }
    } else if node.has("child") and node.has("styles") {
      stack.push((node.child, path + ((node, none),)))
    }
  }
  found
}

#let numberLabel(it) = arkLabel[#it.supplement #it.counter.display(it.numbering)]

#let leftCaption(it) = context {
  set text(font: sansFont, size: 8.5pt)
  set align(left)
  set par(justify: false, first-line-indent: 0pt)
  // Fira Mono and Fira Sans share an x-height, so inline code takes the caption's own size
  show raw.where(block: false): set text(size: 1em)
  numberLabel(it)
  h(6pt)
  it.body
}

// Figures and fullwidth wrappers enclosing a point: figure_placement floats only outermost figures
#let figureDepth = state("ark-figure-depth", 0)
#let nested(it) = { figureDepth.update(d => d + 1); it; figureDepth.update(d => d - 1) }

// Placement for the next figure only, set in a raw Typst block just before it
#let nextFigurePlacement = state("ark-next-figure-placement", none)
#let placeNextFigure(placement) = {
  assert(placement in ("top", "bottom", "auto", "none"), message: "placeNextFigure takes \"top\", \"bottom\", \"auto\" or \"none\"")
  nextFigurePlacement.update(placement)
}
// Whether the figure being laid out is wide
#let figureWide = state("ark-figure-wide", false)

// Wide figure over the margin rail and text column. With float: false it is set in the text flow,
// where page one's margin notes would collide with it. arkTwinnedTables reads the metadata.
#let fullwidth(it, float: true) = metadata((ark-fullwidth: it)) + context {
  if not float {
    align(right, box(width: wideWidth, nested(it)))
  } else if here().page() == 1 {
    // A top float lands above the title; both branches float, so the anchor never moves and layout converges
    place(bottom, float: true, nested(it))
  } else {
    // A float wider than the column is centered on it, so wideShift aligns it with the rail
    place(auto, dx: wideShift, float: true, box(width: wideWidth, nested(it)))
  }
}
