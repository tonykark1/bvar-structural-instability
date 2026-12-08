# Stochastic Volatility, Structural Instability, and Density Forecasting in Bayesian Macroeconomic VARs

Executed R working paper | Run `full_13f8af14f25e` | 2026-11-18

## Abstract

We compare five macroeconomic forecasting procedures over 120 monthly FRED-MD forecast-origin vintages from January 2015 to December 2024. The five-variable system separates constant mean coefficients with stochastic volatility from rolling or evidence-triggered adaptation of the estimation window. Targets are monthly growth, inflation and rate changes, with a frozen October 2026 evaluation vintage and a first-observed-vintage sensitivity. Some convergence or precision checks failed. Comparisons involving the affected models are descriptive. See the model-specific hypothesis decisions.

The one-month mean standardized CRPS values are M0 0.8844, M1 0.8675, M2 0.7190, M3 0.7288, M4 0.7190. The conservative break rule selected a shorter estimation window at 0 of 120 origins. The paper reports loss effect sizes, dependent-data uncertainty and calibration without assuming that flexibility improves forecasts.

## 1. Introduction and contribution

Macroeconomic forecast errors may change because conditional means evolve, because innovation variances evolve, or because discrete volatility regimes change. These are different mechanisms. This project isolates a predictive comparison between homoskedastic and latent-SV models, then asks whether adapting the coefficient estimation sample adds value. The contribution is an auditable vintage-based experiment and a guarded interpretation, not a new estimator or causal identification of historical breaks.

## 2. Literature and methodological setting

Stock and Watson (1996) motivate studying instability in macroeconomic relations. McCracken and Ng supply the FRED-MD data infrastructure. Bayesian shrinkage helps stabilize multivariate forecasts. Kuschnig and Vashold (2021) describe a mature hierarchical VAR implementation. Gruber and Kastner's bayesianVARs implementation combines shrinkage with genuine latent stochastic volatility. Kastner and Frühwirth-Schnatter (2014) provide the SV interweaving foundation. The independently assessed bsvars package offers alternative structural-SV implementations. These methodological results do not establish which model wins in this sample.

Zeileis et al. (2002) provide mean-equation stability tools. Gneiting and Raftery (2007) motivate proper scoring rules and calibration. Dependence-aware loss comparisons follow the concerns emphasized by Diebold and Mariano (1995), with finite-sample and nested-model qualifications. Rank-normalized R-hat and effective sample sizes follow Vehtari et al. (2021). Full verified references appear below.

## 3. Econometric framework

For the ordered five-dimensional vector, the conditional-mean equation is

$$y_t=c+A_1y_{t-1}+A_2y_{t-2}+\varepsilon_t,\qquad \varepsilon_t\mid\Sigma_t\sim N(0,\Sigma_t).$$

M1 keeps covariance constant. M2 uses a constant unit-triangular contemporaneous matrix and independent latent AR(1) log variances:

$$\Sigma_t=U^{-\prime}\operatorname{diag}(e^{h_{1t}},\ldots,e^{h_{5t}})U^{-1},\quad h_{jt}=\mu_j+\phi_j(h_{j,t-1}-\mu_j)+\sigma_j\eta_{jt}.$$

M2 coefficients are constant within each fitted history. Re-estimation at new origins does not make it a TVP model. M3 fits this same SV family on the latest 180 months. M4 shortens the estimation sample only when two mean equations pass both Holm-adjusted multiplier and HC3 strucchange tests at 1%, with dates within 12 months and at least 60 post-break observations. Otherwise it reuses the identical M2 fit. This is an exploratory break-aware window rule, not a Bayesian coefficient-switching model. No discrete volatility-regime model is estimated.

M0 fits independent Bayesian AR(1) regressions under the standard reference prior p(beta,sigma-squared) proportional to 1/sigma-squared. Draws include regression and innovation uncertainty. M1-M4 use the same HMP coefficient prior, Gamma(2,2) own-lag and Gamma(2,20) cross-lag scale hyperpriors, a zero prior coefficient mean, intercept SD 10, and the same unit-triangular covariance ordering. M1 variance priors are IG(2,1). SV priors use the package's documented settings. Different covariance priors and variable-order dependence limit attribution. All scaling uses the origin's expanding training history. Posterior draws are not filtered for VAR stability.

## 4. Data and information sets

Industrial production and CPI enter as 100 times their within-vintage log difference. UNRATE, FEDFUNDS and GS10 enter as monthly percentage-point changes to avoid imposing stationary levels across persistent monetary and labor-market regimes. CPI inflation is not second-differenced. The first transformed observation is January 1990 because December 1989 is available for differencing. The original series and source snapshots are preserved. No COVID observations are winsorized in estimation.

Each forecast uses only the chosen historical FRED-MD vintage, ending at its latest contiguous complete month. Ragged-edge information is discarded. Historical transformations are recomputed within that vintage. This is a monthly-vintage pseudo-real-time design: exact publication timestamps and within-month agency release histories are not reconstructed. The forecast horizon is relative to the latest complete observation, not a claimed precise release date. Later-revised historical data are used only as evaluation targets.

The primary target is the frozen October 2026 vintage, which is not final economic truth. The secondary target is the first subsequent FRED-MD vintage in which the transformed target vector is completely observed. This is not necessarily the first agency release. Missing CPI and unemployment observations in October-November 2025 cause some twelve-month targets to be unavailable. Those targets are omitted consistently for all models, recorded below, and not imputed.



| horizon|definition     | origins|
|-------:|:--------------|-------:|
|       1|final          |     120|
|       3|final          |     120|
|      12|final          |     118|
|       1|first_observed |     120|
|       3|first_observed |     120|
|      12|first_observed |     118|

## 5. Experimental design and estimands

The primary estimand is the average paired difference in one-month standardized marginal CRPS across origins and five variables. Scaling for score aggregation is fixed using the first training vintage. It cannot change ex post with COVID variability. Lower CRPS and energy scores are better. RMSE uses predictive means. MAE uses predictive medians. The energy score uses identical variable order and the same fixed scaling. Its pair-distance term uses randomized disjoint predictive pairs. Forecast log scores are omitted rather than estimated by an arbitrary Gaussian or kernel approximation.

H1 compares M2 with M1. H2 compares M3 and M4 with M2. H3 asks whether the incremental advantage is greater for March 2020-December 2021 target months. H4 asks whether adaptation worsens losses/calibration outside that window. The other dates are a comparison group, not independently proven stable regimes. The design was fixed before looking at score comparisons. Software, numerical-prior and draw-budget amendments are documented separately and were motivated by runtime or failed diagnostics.

## 6. Empirical results



|hypothesis |model |benchmark |   n| difference| percent_change|  ci_low| ci_high| p_boot| p_holm|
|:----------|:-----|:---------|---:|----------:|--------------:|-------:|-------:|------:|------:|
|H1         |M2    |M1        | 120|    -0.1486|       -17.1254| -0.3401| -0.0329|  0.056|  0.168|
|H2_rolling |M3    |M2        | 120|     0.0099|         1.3715| -0.0076|  0.0289|  0.287|  0.574|
|H2_break   |M4    |M2        | 120|     0.0000|         0.0000|  0.0000|  0.0000|  1.000|  1.000|

Differences are model minus benchmark. Negative favors the model. Percent changes divide the paired mean difference by benchmark mean loss. The complete variable/horizon tables are supplied as CSV. A 95% interval containing zero indicates unresolved average loss direction, not equivalence. M4 can coincide exactly with M2 because the fallback reuses its actual draws.

![Rolling CRPS](../results/figures/06-rolling-crps.png)

![Cumulative CRPS](../results/figures/07-cumulative-crps.png)

## 7. Inference and predetermined periods

Primary uncertainty uses a circular moving-block bootstrap with 12-month blocks and 1,999 replications. Six- and 24-month block sensitivities are supplied, with blocks never shorter than the forecast horizon. The centered bootstrap tests are two-sided, with Holm adjustment across the three primary H1/H2 comparisons. The percentile intervals are unadjusted and are not inversions of the centered tests. The hypothesis decisions use the adjusted tests and the diagnostics. HAC standard errors are also recorded. These procedures approximate uncertainty in a short sample with possible nonstationarity and nested models. Multi-step forecasts overlap, so the analysis uses dependence-aware standard errors.



|model |benchmark | instability_difference| comparison_difference| instability_n| comparison_n| contrast|  ci_low| ci_high| comparison_ci_low| comparison_ci_high| valid_bootstrap|
|:-----|:---------|----------------------:|---------------------:|-------------:|------------:|--------:|-------:|-------:|-----------------:|------------------:|---------------:|
|M2    |M1        |                -0.5647|               -0.0552|            22|           98|  -0.5095| -1.6904|  0.0778|           -0.1007|            -0.0132|            1927|
|M3    |M2        |                -0.0190|                0.0163|            22|           98|  -0.0353| -0.1063|  0.0627|           -0.0010|             0.0349|            1927|
|M4    |M2        |                 0.0000|                0.0000|            22|           98|   0.0000|  0.0000|  0.0000|            0.0000|             0.0000|            1927|

Period contrasts subtract the comparison-period loss difference from the instability-period difference. Their bootstrap resamples the complete time axis and period labels together. The event window is short and selected for an economic episode, not an estimated structural regime. Period analyses are exploratory. Coverage and predictive-rank plots are descriptive, without invalid iid PIT p-values.

The supplemental calibration table gives coverage and interval scores by period and variable. H4's classification uses CRPS. The coverage evidence remains descriptive.

![Calibration](../results/figures/08-calibration.png)

## 8. Numerical validation and robustness

Some convergence or precision checks failed. Comparisons involving the affected models are descriptive. See the model-specific hypothesis decisions.



|model | reliable_origins|
|:-----|----------------:|
|M0    |              120|
|M1    |              120|
|M2    |              120|
|M3    |              118|
|M4    |              120|



|run                | completed| expected| wall_seconds|
|:------------------|---------:|--------:|------------:|
|smoke_89170c7110f2 |         5|        5|          9.2|
|pilot_ad18cc489950 |         5|        5|         87.6|
|full_13f8af14f25e  |       120|      120|       1180.1|

The following model and origin combinations missed a convergence threshold.



|vintage |model | n_estimation|     seed| max_rhat| min_bulk_ess| min_tail_ess|
|:-------|:-----|------------:|--------:|--------:|------------:|------------:|
|2024-01 |M3    |          180| 20503514|     1.52|         7.32|        38.48|
|2024-10 |M3    |          180| 20503523|     1.05|       187.32|       302.55|

The full execution completed 120 of 120 planned origins in 19.67 minutes of wall time. Each primary VAR fit uses 4 independent chains, 4000 warmup and 8000 retained draws per chain. Forecast scoring uses 8000 predictive draws. A fit passes only if every monitored parameter has R-hat <= 1.05 and bulk and tail ESS >= 200. Failed fits remain flagged on the common evaluation sample. They are not silently deleted.

Tests cover units and date alignment, missing-data handling, exact CRPS/interval examples, synthetic coefficient and volatility changes, and unchanged past forecasts after later vintages are modified. Every posterior terminal covariance is checked positive definite and all forecast draws finite. Parameter summaries include Monte Carlo SEs. Full parameter chains are saved at selected origins. All origin-level predictive draws and diagnostic summaries are checkpointed atomically.

![Convergence](../results/figures/12-convergence.png)

0 unique model-origin fits required an independent restart after a package coefficient-sampling error. Successful fits use the same likelihood, priors, draw budget and diagnostic criteria.

The SV update uses a floor of 1e-12 added to squared standardized structural residuals before taking logs. This numerical approximation prevented the December 2024 rolling sampler failure in targeted checks. See the software amendments and the larger-floor posterior sensitivity. Memory figures in fit logs report posterior object size and exclude process overhead.

At the December 2024 vintage, the rolling model's 95% federal funds rate-change interval was [-9.95, 11.71] percentage points with the original floor and [-3.11, 3.16] with the larger floor. CRPS changed from 0.240 to 0.132 at that origin. The sensitivity table gives all five variables. This result shows that convergence can coexist with sensitivity to how the sampler handles very small residuals.

Robustness artifacts include a 30-replication-per-DGP synthetic experiment, lag/threshold/minimum-regime/sample-start/pre-COVID break sensitivities, and prior/lag/seed/start-value posterior sensitivity. The pre-COVID diagnostic uses a contiguous truncated sample. The multiplier procedure is a fixed-design approximation with endogenous lags. The small simulation only describes the tested designs. Break dates are score-maximizing candidates with unquantified dating uncertainty.

The table reports accepted breaks out of 30 simulations per design.



|type        | accepted|
|:-----------|--------:|
|coefficient |       14|
|stable      |        0|
|volatility  |        0|

## 9. Limitations

The five-dimensional, two-lag system is deliberately parsimonious. Rate differencing changes the forecasting target and may discard level information. Ordering and covariance priors matter. A rolling window may adapt to neglected nonlinearities or outliers as well as coefficient changes, so H2 alone cannot identify a coefficient-break mechanism. Conservative M4 tests may have low power, especially soon after a break because the minimum-regime rule deliberately delays action. Exact historical release calendars, real-time ragged-edge nowcasts, agency first releases, Markov volatility regimes and continuously time-varying coefficients are not implemented. Missing long-horizon targets and convergence limitations are explicit. No definitive real-time or causal claim follows from this experiment.

## 10. Conclusion and hypothesis decisions



|hypothesis |assessment   |reason                                                                                             |
|:----------|:------------|:--------------------------------------------------------------------------------------------------|
|H1         |Inconclusive |A relevant SV convergence or independent-seed precision check failed.                              |
|H2         |Inconclusive |A relevant convergence or independent-seed precision check failed. M4 always used the M2 fallback. |
|H3         |Inconclusive |A relevant convergence or independent-seed precision check failed.                                 |
|H4         |Inconclusive |A relevant convergence or independent-seed precision check failed.                                 |

Support or rejection, when available, applies only to this sample, target definition and model family. Inconclusive hypotheses are not evidence of no effect. Numerical reliability takes precedence over favorable p-values.

## 11. Reproducibility appendix

Run from the repository root with Rscript available on PATH:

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

Run IDs bind configuration, forecasting source hashes and the frozen selected-series data. Existing origin checkpoints are reused only for an identical ID. Raw archives, input SHA-256 hashes, package versions, seeds, execution logs and completed/failed statuses accompany the release. Pinning the exact CRAN binaries/source versions in the package manifest is necessary for numerical rather than merely conceptual reproduction. See README for sequential execution and archive layout.

## References


1. McCracken, M. W., and Ng, S. (2016). FRED-MD: A Monthly Database for Macroeconomic Research. *Journal of Business & Economic Statistics*, 34(4), 574-589. [St. Louis Fed working-paper version](https://doi.org/10.20955/wp.2015.012). [Data and historical vintages](https://www.stlouisfed.org/research/economists/mccracken/fred-databases).
2. Stock, J. H., and Watson, M. W. (1996). Evidence on Structural Instability in Macroeconomic Time Series Relations. *Journal of Business & Economic Statistics*, 14, 11-30. [Author-hosted paper](https://www.princeton.edu/~mwatson/papers/Stock_Watson_JBES_1996.pdf).
3. Kuschnig, N., and Vashold, L. (2021). BVAR: Bayesian Vector Autoregressions with Hierarchical Prior Selection in R. *Journal of Statistical Software*, 100(14), 1-27. <https://doi.org/10.18637/jss.v100.i14>.
4. Lütkepohl, H., Shang, F., Uzeda, L., and Woźniak, T. (2025). Partial identification of structural vector autoregressions with non-centred stochastic volatility. *Journal of Econometrics*, article 106107. <https://doi.org/10.1016/j.jeconom.2025.106107>. Publication metadata follows the current bsvars documentation.
5. Kastner, G., and Frühwirth-Schnatter, S. (2014). Ancillarity-Sufficiency Interweaving Strategy (ASIS) for Boosting MCMC Estimation of Stochastic Volatility Models. *Computational Statistics & Data Analysis*, 76, 408-423. <https://doi.org/10.1016/j.csda.2013.01.002>.
6. Zeileis, A., Leisch, F., Hornik, K., and Kleiber, C. (2002). strucchange: An R Package for Testing for Structural Change in Linear Regression Models. *Journal of Statistical Software*, 7(2), 1-38. <https://doi.org/10.18637/jss.v007.i02>.
7. Gneiting, T., and Raftery, A. E. (2007). Strictly Proper Scoring Rules, Prediction, and Estimation. *Journal of the American Statistical Association*, 102(477), 359-378. <https://doi.org/10.1198/016214506000001437>.
8. Diebold, F. X., and Mariano, R. S. (1995). Comparing Predictive Accuracy. *Journal of Business & Economic Statistics*, 13(3), 253-263. <https://doi.org/10.1080/07350015.1995.10524599>.
9. Vehtari, A., Gelman, A., Simpson, D., Carpenter, B., and Bürkner, P.-C. (2021). Rank-normalization, folding, and localization: An improved R-hat for assessing convergence of MCMC. *Bayesian Analysis*, 16(2), 667-718. [Author manuscript](https://arxiv.org/abs/1903.08008).
10. Woźniak, T. (2025). Fast and Efficient Bayesian Analysis of Structural Vector Autoregressions Using the R Package bsvars. [Author manuscript](https://arxiv.org/abs/2410.15090). Software release used: bsvars 4.0.
11. Gruber, L., and Kastner, G. (2025). [International Journal of Forecasting article on shrinkage priors for Bayesian VARs](https://doi.org/10.1016/j.ijforecast.2025.02.001). [Accompanying R package reference manual](https://cran.r-project.org/web/packages/bayesianVARs/refman/bayesianVARs.html). The main analysis uses bayesianVARs 0.1.8.

Links and package signatures were checked before estimation. These are methodological references. None is cited as evidence for this project's empirical results.

## Additional figures

![Raw series](../results/figures/01-raw-series.png)

![Transformed series](../results/figures/02-transformed-series.png)

![Revisions](../results/figures/03-data-revisions.png)

![Latent volatility](../results/figures/04-latent-volatility.png)

![Mean diagnostics](../results/figures/05-break-evidence.png)

![PIT](../results/figures/09-pit.png)

![Periods](../results/figures/10-period-comparison.png)

![Forecast intervals](../results/figures/11-selected-forecasts.png)
