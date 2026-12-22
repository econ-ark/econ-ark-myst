// Shadows the module MyST calls as `subpar.grid`, so a subfigure's (a) label matches the caption
// above it. Typst refuses `dict.key(..)`, so this has to be a module, which only a file makes. The
// version is pinned here because MyST imports subpar only for a document with a subfigure.
#import "brand.typ": arkLabel
#import "@preview/subpar:0.2.2"

#let grid = subpar.grid.with(show-sub-caption: (num, it) => {
  arkLabel(num)
  h(0.4em)
  it.body
})
