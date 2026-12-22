---
title: Tall Table Example
authors:
  - name: Solo Author
date: 2026-01-05
exports:
  - id: econ-ark-tall-table
    format: typst
    template: ..
    output: _build/exports/tall-table.pdf
---

# Section

% The space starts the caption low on the page, as the orphan check needs.

:::{raw:typst}
#v(13.3cm)
:::

:::{table} Every case, one row each.
:label: tbl-cases
| Case | Description | Value |
|------|-------------|-------|
| Case 1 | A description<br>on two lines | 3 |
| Case 2 | A description<br>on two lines | 6 |
| Case 3 | A description<br>on two lines | 9 |
| Case 4 | A description<br>on two lines | 12 |
| Case 5 | A description<br>on two lines | 15 |
| Case 6 | A description<br>on two lines | 18 |
| Case 7 | A description<br>on two lines | 21 |
| Case 8 | A description<br>on two lines | 24 |
| Case 9 | A description<br>on two lines | 27 |
| Case 10 | A description<br>on two lines | 30 |
| Case 11 | A description<br>on two lines | 33 |
| Case 12 | A description<br>on two lines | 36 |
| Case 13 | A description<br>on two lines | 39 |
| Case 14 | A description<br>on two lines | 42 |
| Case 15 | A description<br>on two lines | 45 |
| Case 16 | A description<br>on two lines | 48 |
| Case 17 | A description<br>on two lines | 51 |
| Case 18 | A description<br>on two lines | 54 |
| Case 19 | A description<br>on two lines | 57 |
| Case 20 | A description<br>on two lines | 60 |
| Case 21 | A description<br>on two lines | 63 |
| Case 22 | A description<br>on two lines | 66 |
| Case 23 | A description<br>on two lines | 69 |
| Case 24 | A description<br>on two lines | 72 |
| Case 25 | A description<br>on two lines | 75 |
| Case 26 | A description<br>on two lines | 78 |
| Case 27 | A description<br>on two lines | 81 |
| Case 28 | A description<br>on two lines | 84 |
| Case 29 | A description<br>on two lines | 87 |
| Case 30 | A description<br>on two lines | 90 |
| Case 31 | A description<br>on two lines | 93 |
| Case 32 | A description<br>on two lines | 96 |
| Case 33 | A description<br>on two lines | 99 |
| Case 34 | A description<br>on two lines | 102 |
| Case 35 | A description<br>on two lines | 105 |
:::

Text after the table.

:::{raw:typst}
#widenNextFigure()
:::

:::{figure} ../brand/logo.png
:label: fig-wide
:width: 100%

Widecaption spans the rail.
:::

:::{raw:typst}
#widenNextFigure()
:::

:::{table} Widetablecaption spans the rail.
:label: tbl-wide
| Case | A | B | C |
|------|---|---|---|
| First | 1 | 2 | 3 |
:::
