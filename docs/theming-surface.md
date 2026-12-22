# Theme colors, classes and parts

`scripts/theme-surface.sh` counts the color properties and `myst-*` classes of
[myst-theme](https://github.com/jupyter-book/myst-theme). It also counts the classes styled by
`theme.css`. Run it after a theme update:

```bash
git clone https://github.com/jupyter-book/myst-theme /tmp/myst-theme
scripts/theme-surface.sh /tmp/myst-theme
```

Try the three routes below in order.

## 1. Color properties

Set a `--myst-color-*` property from the theme's `styles/theme-colors.css`. It recolors everything
that uses it, search and navigation included. The built 1.3.1 themes lack these properties although
their source at that version has them, so check the built stylesheet before you trust a version.

## 2. Classes

Style a `myst-*` class. In the script's output, `to` and `ext` are parts of export format names, and
`admonition` shows more classes styled than emitted because the theme builds the kind names at
runtime.

Never qualify an admonition or proof class with `aside`: one with `:class: dropdown` renders as
`details`. Use `:is(aside, details)`, which `scripts/check-examples.sh` enforces.

## 3. Options and parts

Each theme lists its options and parts in `template.yml`. Only book-theme has parts, which
replace whole regions of the page. Its options cannot hide the "Made with MyST" badge; the
`primary_sidebar_footer` part replaces it.
