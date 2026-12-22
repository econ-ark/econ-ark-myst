// The two figure widths in points, which scripts/brand-figures.py queries
#import "../ark/layout.typ": *

#set page(paper: paperSize, margin: (left: marginLeft, right: marginRight))

#context [
  #metadata((
    column: textColumn().to-absolute().pt(),
    wide: (textColumn() * wideWidth).to-absolute().pt(),
  )) <ark-widths>
]
