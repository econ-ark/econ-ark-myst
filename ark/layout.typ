// Page geometry, which every placed or measured box reads. The rail and the figure widths in the
// README are measured on this paper size.
#let paperSize = "us-letter"
#let marginLeft = 25%
#let marginRight = 1.35in
#let marginTop = 1in
#let marginBottom = 1in
#let textColumn() = page.width - page.width * marginLeft - marginRight
#let textHeight() = page.height - marginTop - marginBottom

#let railWidth = 27%

// A wide figure overhangs the text column by the rail's offset; wideShift recenters a float on it
#let railOverhang = 33%
#let wideWidth = 100% + railOverhang
#let wideShift = -railOverhang / 2
#let railOffset = -railOverhang

#let figureSpacing = 1.4em
