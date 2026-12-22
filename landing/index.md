---
title: Econ-ARK
description: A Typst template and website theme for Econ-ARK working papers and REMARKs
site:
  # Leave hide_toc unset: it empties the phone drawer.
  hide_outline: true
  hide_title_block: true
---

+++ { "kind": "centered", "class": "ark-hero col-screen" }

# One source, set twice

A working paper written in MyST becomes a Typst PDF for circulation and a website in the same
house style.

{button}`See the article theme </article/>`
{button}`Read the paper (PDF) </article/paper.pdf>`

+++ { "kind": "split-image" }

The PDF

## A paper that reproduces

![The first page of the example paper](../brand/thumbnail.png)

The template sets the front matter, the margin rail, the tables and the theorem environments. The
example is rebuilt and checked on every push.

+++ { "kind": "justified" }

## Equations in the same face as the prose

A plugin sets every equation on the site in Fira Math.

```{math}
v(m_t) = \max_{c_t} \; u(c_t) + \beta \mathbb{E}_t \left[ v(m_{t+1}) \right],
\qquad m_{t+1} = R (m_t - c_t) + y_{t+1}.
```

+++ { "class": "ark-section col-body-outset" }

## Use it

{button}`Read the guide <https://mystmd.org/guide>`

::::{grid} 1 1 3 3
:class: ark-steps

:::{card}
**Point an export at this repository**
^^^
MyST fetches the Typst template itself.
:::

:::{card}
**Add the stylesheet**
^^^
For a website, add this repository as a submodule and point your `myst.yml` at `theme.css` and the plugins.
:::

:::{card}
**Install the fonts**
^^^
`scripts/fonts.sh` fetches them for the PDF and for the site.
:::

::::

+++ { "class": "ark-section col-body-outset" }

## Where to look next

::::{grid} 1 1 2 2
:class: ark-ways

:::{card}
:link: /book/
**Book theme**
^^^
The same paper on a site with a sidebar.
:::

:::{card}
:link: https://github.com/econ-ark/econ-ark-myst#readme
**Documentation**
^^^
What each option does.
:::

::::
