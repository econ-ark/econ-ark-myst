---
title: Buffer Stock Saving with Heterogeneous Agents
subtitle: An example of the Econ-ARK MyST template
short_title: Buffer Stock Saving
downloads:
  - title: Latest PDF
    url: https://github.com/econ-ark/econ-ark-myst/blob/main/examples/exports/paper.pdf
  - title: BibTeX
    url: https://github.com/econ-ark/econ-ark-myst/blob/main/examples/paper.bib
keywords:
  - consumption
  - precautionary saving
  - heterogeneous agents
tags:
  - C63
  - D14
  - E21
exports:
  - id: econ-ark-pdf
    format: typst
    template: ..
    output: exports/paper.pdf
    remark: BufferStockTheory
---

+++ {"part": "abstract"}

We solve a buffer stock saving model with the endogenous grid method.

+++ {"part": "summary"}

Households save more when their income is uncertain.

+++ {"part": "keypoints"}

- A buffer of wealth protects households against bad income draws.
- The endogenous grid method solves the model without root finding.
- Patience, returns and risk set the size of the buffer.

+++ {"part": "dedication"}

For everyone who waited for the solver to converge.

+++ {"part": "epigraph"}

> All models are wrong, but some are useful.
>
> -- George Box

+++ {"part": "acknowledgments"}

We thank the Econ-ARK community for comments.

+++ {"part": "data_availability"}

The code is in the repository linked under the abstract.

+++

# Introduction

The endogenous grid method [@Carroll2006] replaces root finding with an inversion of the Euler equation.[^egm] Households hold a buffer of wealth against bad income draws [@Carroll1997; @Carroll2006].

[^egm]: The method inverts the first-order condition on a grid of end-of-period assets.

# Model

The consumer maximizes expected discounted utility subject to the budget constraint

```{math}
:label: eq-bellman
v(m_t) = \max_{c_t} \; u(c_t) + \beta \mathbb{E}_t \left[ v(m_{t+1}) \right],
\qquad m_{t+1} = R (m_t - c_t) + y_{t+1}.
```

@eq-bellman implies the Euler equation $u'(c_t) = \beta R \, \mathbb{E}_t[u'(c_{t+1})]$.

## Calibration

:::{table} Baseline calibration.
:label: tbl-calibration

| Parameter | Description            | Value |
|-----------|------------------------|-------|
| $\beta$   | Discount factor        | 0.96  |
| $R$       | Gross interest factor  | 1.03  |
| $\rho$    | Relative risk aversion | 2.00  |
:::

### Sources of the parameters

The discount factor follows @Carroll1997.

# Results

@tbl-calibration lists the 1990's parameters. @prop-concave describes the solution, and @fig-solution shows it at that calibration.

:::{prf:proposition} Concavity
:label: prop-concave
If income risk is present, the consumption function is strictly concave. Its slope falls toward the perfect foresight marginal propensity to consume as wealth grows.
:::

:::{prf:proof}
See @Carroll1997.
:::

:::{prf:definition} Target wealth
:label: def-target
The level at which a household expects its wealth to stay.
:::

:::{note}
Admonitions take a rule in the palette.
:::

:::{tip}
Green carries this kind.
:::

:::{warning}
Orange carries this kind.
:::

:::{danger}
Pink carries this kind.
:::

:::{seealso} A kind that folds away
:class: dropdown
The site renders this one as `details`.
:::

:::{exercise} An exercise
:label: ex-one
Solve the model without income risk.
:::

::::{tab-set}
:::{tab-item} First
The first panel.
:::
:::{tab-item} Second
The second panel.
:::
::::


:::{figure}
:label: fig-solution

(fig-policy)=
![The consumption function](../brand/logo.png)

(fig-value)=
![The value function](../brand/logo.png)

Solution at the calibration of @tbl-calibration.
:::

Perfect foresight
: The model without income risk.

> Prudence and impatience together pin down a target level of wealth.

```python
from HARK.ConsumptionSaving.ConsIndShockModel import IndShockConsumerType

agent = IndShockConsumerType(name="baseline")  # the 1990's calibration
agent.assign_parameters(DiscFac=0.96, CRRA=2.0)
agent.solve()

def target_wealth(agent):
    return float(agent.solution[0].mNrmStE)
```

@app-euler works through the algebra.

:::{raw:typst}
#metadata("appendix") <appendix>
:::

(app-euler)=
# Derivation of the Euler equation

The first-order condition for $c_t$ in @eq-bellman and the envelope condition $v'(m_t) = u'(c_t)$ give the Euler equation.

+++ {"part": "declaration"}

The authors report no competing interests.

The code, documentation and article were developed with the help of Claude Code.

+++
