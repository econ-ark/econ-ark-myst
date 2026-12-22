#import "brand.typ": *
#import "figures.typ": numberLabel

// The kinds of amsthm's plain style that MyST supports; every other kind is upright
#let italicKinds = ("theorem", "lemma", "proposition", "corollary", "conjecture", "criterion")

#let arkAdmonition(body, heading: none, color: arkBlue) = block(
  width: 100%,
  above: 1.2em,
  below: 1.2em,
  stroke: (left: 2pt + color),
  inset: (left: 9pt, top: 5pt, bottom: 5pt),
  {
    set par(first-line-indent: 0pt)
    if heading != none {
      block(below: 0.5em, arkLabel(heading, size: 9pt, fill: color))
    }
    body
  },
)

// Blue for the neutral kinds, green for the helpful, orange for the wary and pink for the severe
#let arkAdmonitions = (
  note: arkAdmonition.with(heading: [Note], color: arkBlue),
  important: arkAdmonition.with(heading: [Important], color: arkBlue),
  tip: arkAdmonition.with(heading: [Tip], color: arkCurves.at(3)),
  hint: arkAdmonition.with(heading: [Hint], color: arkCurves.at(3)),
  seealso: arkAdmonition.with(heading: [See Also], color: arkCurves.at(3)),
  attention: arkAdmonition.with(heading: [Attention], color: arkCurves.at(0)),
  caution: arkAdmonition.with(heading: [Caution], color: arkCurves.at(0)),
  warning: arkAdmonition.with(heading: [Warning], color: arkCurves.at(0)),
  danger: arkAdmonition.with(heading: [Danger], color: arkCurves.at(1)),
  error: arkAdmonition.with(heading: [Error], color: arkCurves.at(1)),
)

// Replaces MyST's proof(), which floats a tinted box to the top of the page. color and float are
// that function's arguments, accepted and ignored.
#let arkProof(body, heading: [], kind: "proof", supplement: "Proof", labelName: none, color: none, float: false) = {
  let note = if heading != [] { [ (#heading)] }
  if kind == "proof" {
    block(above: 1em, below: 1.2em, width: 100%, {
      set par(first-line-indent: 0pt)
      // The fixed gap separates the square from the last word when the line is full
      [#emph(supplement)#note. #body#h(0.8em)#h(1fr)$square$]
    })
    return
  }
  let statement = if kind in italicKinds { emph(body) } else { body }
  [#show figure.where(kind: kind): it => block(above: 1.2em, below: 1.2em, width: 100%, {
      set align(left)
      set par(first-line-indent: 0pt)
      [#numberLabel(it)#note. #it.body]
    })
    #figure(kind: kind, supplement: supplement, numbering: "1", outlined: false, statement)#if labelName != none { label(labelName) }]
}

// Puts an <appendix> marker in front of the heading labeled labelName. As its sibling, it lets the
// back matter break across pages as at a written marker.
#let arkMarkAppendix(labelName, body) = {
  if labelName == none { return body }
  let target = label(labelName)
  let sequence = ([a] + [b]).func()
  // An explicit stack: MyST's show rule before each figure nests the rest of the page one level
  // deeper, and recursion that deep passes Typst's limit on nested calls
  let stack = ((body, ()),)
  let found = none
  while stack.len() > 0 and found == none {
    let (node, path) = stack.pop()
    if node.func() == heading and node.at("label", default: none) == target {
      found = (node, path)
    } else if node.func() == sequence {
      // Reversed, for reading order. Only nodes that can contain the heading are pushed, since
      // Typst stops a while loop at 10,000 rounds.
      for (i, kid) in node.children.enumerate().rev() {
        if kid.func() in (heading, sequence) or kid.has("styles") { stack.push((kid, path + ((node, i),))) }
      }
    } else if node.has("child") and node.has("styles") {
      stack.push((node.child, path + ((node, none),)))
    }
  }
  if found == none { return body }
  let (head, path) = found
  let out = [#metadata(none)#label("appendix")] + head
  // Rebuilt from the heading outward, each styled level with its styles
  for (container, i) in path.rev() {
    out = if i == none {
      container.func()(out, container.styles)
    } else {
      let kids = container.children
      (..kids.slice(0, i), out, ..kids.slice(i + 1)).join()
    }
  }
  out
}

// "A" or "B.2" for the heading at loc, counted from the <appendix> marker, or none before it; call
// inside context
#let appendixNumber(loc) = {
  let markers = query(selector(<appendix>).before(loc))
  let base = if markers.len() > 0 { counter(heading).at(markers.last().location()).at(0, default: 0) }
  if base == none { return none }
  let nums = counter(heading).at(loc)
  let first = nums.at(0) - base
  if first < 1 { return none }
  (numbering("A", first), ..nums.slice(1).map(str)).join(".")
}

// The same for the target of a reference, or none unless that is a numbered heading
#let appendixOf(el) = if el != none and el.func() == heading and el.numbering != none { appendixNumber(el.location()) }
