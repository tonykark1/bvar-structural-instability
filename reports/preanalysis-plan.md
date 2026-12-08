# Pre-analysis specification

Frozen before inspecting forecast performance. Forecast targets are the vector of monthly industrial production log growth (100 times log difference), CPI log inflation (same units), and monthly changes in unemployment, the federal funds rate and the ten-year Treasury yield (percentage points). Differencing the rates targets changes rather than imposing stationarity of their persistent levels across monetary regimes. No annualization. CPI inflation is not differenced a second time. Original levels are preserved.

The ordered system is INDPRO, CPIAUCSL, UNRATE, FEDFUNDS, GS10. All VARs use two lags and an intercept, hierarchical shrinkage and the same recursive covariance ordering. Training begins in 1990. Forecasts use each January 2015--December 2024 FRED-MD vintage, ending at the latest contiguous complete month in that vintage. This is a **monthly-vintage pseudo-real-time** design, not an exact timestamp/release-calendar backtest. Discarding ragged-edge information is intentional. The horizon is measured from the last complete observation, not from a falsely precise publication date.

Primary outcome: mean variable-standardized marginal CRPS at horizon one, scored against the frozen October 2026 vintage. Scaling is fixed using the first estimation vintage only. Model estimation scaling is training-only at each origin. Secondary outcomes: each variable's CRPS, joint energy score in fixed standardized units, RMSE/MAE, coverage and interval score. Horizons three and twelve. First-observed subsequent-vintage targets. First observed in FRED-MD is not asserted to be the agency's first release. Final vintage is a frozen revised target, not eventual truth.

H1: M2 (constant coefficients, SV) improves CRPS over M1 (constant coefficients, homoskedastic).
H2: M3 (180-month rolling SV) or M4 (break-aware window SV) improves over M2.
H3: their incremental improvement is greater for targets March 2020--December 2021, a predeclared pandemic/disruption window.
H4: flexible adaptation worsens CRPS or coverage outside that window. Other dates are a comparison group, not proof of structural stability.

M0 is independent Bayesian AR(1) with a standard reference-prior regression posterior, including parameter and innovation uncertainty. M1--M4 use bsvars, sharing the same documented default hierarchical coefficient prior on origin-standardized observations. Model-dependent covariance priors remain a limitation.

M4 uses origin-only mean-equation stability diagnostics, requiring strong evidence in at least two equations after Holm adjustment, with at least 60 months on each side. A candidate date is estimated only within training observations. Weak or inconsistent evidence falls back to M2. Insufficient post-break history also falls back. Tests are diagnostics, not causal identification of breaks. Volatility-only synthetic checks and COVID-exclusion checks govern whether M4 is described as credible or exploratory. A volatility shock alone is never labelled a coefficient break.

Primary inference: paired monthly loss differences and circular moving-block bootstrap (12 months, 1,999 replications), with Holm correction across H1 and the two H2 comparisons. Sensitivity to block lengths 6 and 24. Dependent horizons use blocks at least as long as the horizon. Instability contrasts are exploratory with small event samples. No Gaussian or kernel approximation to forecast densities. Predictive log scores are omitted unless the actual package conditional-mixture densities can be verified.

Smoke runs are operational only. Pilot and full runs begin with 2,000 warmup and 2,000 retained draws per chain, two independent seeds. Inspect rank-normalized split R-hat, bulk/tail ESS and forecast precision. Expand representative runs if needed. Failed diagnostics invalidate confirmatory conclusions rather than being silently filtered. Main aggregate tables retain matched origins and carry reliability flags.

M5 is optional and excluded from the primary design to prioritize convergence and coefficient-instability identification. No volatility regime probabilities will be fabricated. bsvarTVPs will be assessed for a documented maintained implementation. Absence is recorded rather than substituting an unrelated model under its name.
