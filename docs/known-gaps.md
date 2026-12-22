# Known gaps

`scripts/check-examples.sh` reads built files and never opens a browser. It misses the faults below.

## The version of book-theme

`landing/myst.yml` names `book-theme` without a version. MyST reuses the release it downloaded first
and does not report a newer one. Run `myst clean --templates -y` in `landing/` to get the current
release.

## Hover

The suite never computes the specificity of a nested rule. The theme's nested button hover has
(0,2,2), so a flat `a.button:hover` in `theme.css` loses to it at any load order. After an edit to a
button rule, hover each button on the landing page.

## Nodes and classes added in the browser

Hovering a link makes Remix insert `<link>` elements next to it. They are absent from the
built HTML and break `+` and `:nth-child` selectors until the page reloads. Use `~` or
`:nth-of-type`, then hover the hero buttons and the step cards.

`check_white_chrome` also misses classes that React adds later. Open the menu at phone width to
check the drawer, and scroll a long page to check the active entry of the outline.

## Cards that are links

`theme.css` excludes `.myst-card` from the link color, so a link inside a card body looks like
prose, and the suite does not report it. The suite does not check the card's border, shadow or hover
border either; look at a card on the landing page.

## Equation numbers

`theme.css` hides the numbers from Temml and leaves MyST's, so the rows of an `align` share one
number. The examples do not contain an `align`. After an edit to that rule or an update of Temml, build
a page with one and check that it prints a single number.

## Proof kinds on the site

The PDF sets six `prf:` kinds in italics, while the site sets all fifteen upright. The theme gives
every kind the same class, so a rule on `.myst-proof-body` would also italicize the other nine.
`check_proof_style` reads the PDF alone.

## Admonition colors on the site

`check_rule` reads admonition colors in the PDF alone. A kind with the wrong `--ark-admonition` in
`theme.css` passes the suite. After an edit to those rules, compare each kind with the PDF.

## Rules missing from the examples

The suite cannot test these rules. Do not delete them as unused:

- `.font-system` and `.myst-jp-*` need executed notebook output. Check them on a DemARK notebook page.
- `p[data-line-number].line::before` needs a LaTeX algorithm environment.
- `article.article pre[title]` needs a math error.
- `.sphinx-desc-signature` needs an API signature from Sphinx.
- `.myst-landing-centered-subtitle` needs a centered landing block with a subtitle.
