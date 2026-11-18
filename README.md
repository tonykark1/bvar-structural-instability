# Stochastic Volatility, Structural Instability, and Density Forecasting in Bayesian Macroeconomic VARs

This R project evaluates five density forecasting procedures on 120 monthly FRED-MD vintages from January 2015 through December 2024. It compares constant covariance, latent stochastic volatility, a rolling window, and a window selected by a conservative mean-instability rule. It uses a monthly-vintage pseudo-real-time design with a separate frozen revised evaluation sample.

Start with the [working paper](reports/paper.md), [executive summary](reports/executive-summary.md), and [technical appendix](reports/technical-appendix.md). The rendered HTML is in `reports/paper.html` and embeds the figures. The [pre-analysis plan](reports/preanalysis-plan.md) and its numbered amendments record design choices and the motivation for software and simulation changes. [The GitHub release](https://github.com/tonykark1/bvar-structural-instability/releases/tag/research-2026-11) carries the larger executed forecast checkpoints.

## Reproduce

Install R 4.6.x and run from the repository root. On Windows, put R's `bin` directory on PATH or invoke Rscript by absolute path.

```sh
Rscript reproduce.R
```

For independently restartable stages:

```sh
Rscript setup.R
Rscript run.R data
Rscript run.R test
Rscript run.R smoke
Rscript run.R pilot
Rscript run.R full
Rscript run.R robustness
Rscript run.R precision
Rscript run.R floor_sensitivity
Rscript run.R report
```

The data stage downloads exact named source snapshots from the St. Louis Fed. Compare their SHA-256 digests against `data/frozen-sha256.csv`. The repository includes the selected-series snapshot bundle used in computation. To rerun offline after installing dependencies, skip the data stage and keep this bundle in place. The original full source archive and evaluation CSV are preserved locally under `data/raw/`. The release checkpoints go in `results/checkpoints/`. Package versions and platform details are recorded in `results/audit/`. Set `BVAR_WORKERS=1` for a machine that cannot open local worker sockets, or select a smaller worker count for limited hardware. Worker count does not change the simulation seeds or checkpoint identity.

`data/forecast-target-audit.csv` records the last available raw month for each series, the common training cutoff, matched target vintages, and revisions. The archives on the release preserve the repository-relative checkpoint paths. Extract them at the repository root to inspect or reuse the saved draws.

| Model | Mean and covariance |
| --- | --- |
| M0 | Independent Bayesian AR(1) regressions |
| M1 | Expanding shrinkage BVAR with constant covariance |
| M2 | Expanding shrinkage BVAR with Cholesky stochastic volatility |
| M3 | Same family as M2, using only the latest 180 months |
| M4 | Same family as M2, using a post-break window if the training-only screen passes. Otherwise uses the M2 draws. |

Forecast loss, interval coverage, PIT, and joint energy scores are derived directly from predictive simulations. Primary inference compares paired losses with a moving-block bootstrap. The paper records realized target counts, posterior convergence, independent-seed precision and hypothesis decisions. Frequency of numerical retries and model-level convergence flags are available in the run logs. Optional Markov-switching volatility is outside the implemented hierarchy.
