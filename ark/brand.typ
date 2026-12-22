// image() resolves a path against this file
#let venueUrl = "https://econ-ark.org"
#let venueLogo = image("../brand/logo.png")
// The blue is the one econ-ark.org sets throughout its own stylesheet
#let arkBlue = rgb("#1f476b")
#let arkGrey = rgb("#676470")
// Rules; --ark-rule in theme.css
#let arkRule = arkGrey.lighten(40%)
// The background of a listing; --ark-tint in theme.css. The code colors clear 4.5 to 1 against it.
#let arkTint = rgb("#e8edf2")
// Unscoped code; --ark-code-ink in theme.css. Typst ignores a theme file's foreground for it.
#let arkCodeInk = rgb("#48464e")
// The four logo curves, top to bottom, converted from the logo's CMYK (README, Brand assets); for
// marks that echo the logo
#let arkCurves = (rgb("#fbaf3f"), rgb("#ed2a7b"), rgb("#00adef"), rgb("#38b449"))

// Fira Math is the math companion to Fira Sans. The fallbacks are faces Typst bundles.
#let sansFont = ("Fira Sans", "New Computer Modern")
#let serifFont = ("Fira Sans", "New Computer Modern")
#let mathFont = ("Fira Math", "New Computer Modern Math")
#let monoFont = ("Fira Mono", "DejaVu Sans Mono")

// Every label's face
#let arkLabel(body, size: 1em, fill: arkBlue) = text(
  font: sansFont,
  weight: 500,
  fill: fill,
  size: size,
  body,
)

// template.typ restores this around the back matter. weight, style and fill are Typst's defaults,
// named so the reset undoes a change to them.
#let arkBodyText = (
  font: serifFont,
  size: 11pt,
  number-type: "lining",
  weight: "regular",
  style: "normal",
  fill: black,
)
#let arkBodyPar = (justify: true, leading: 0.72em, spacing: 0.72em, first-line-indent: 1.2em)
