# Frozen before out-of-sample scores are examined. Override only via named presets.
default_config <- list(
  project = "Stochastic Volatility, Structural Instability, and Density Forecasting in Bayesian Macroeconomic VARs",
  seed = 20261113L, engine = "bayesianVARs-0.1.8-cholesky-HMP", variables = c("INDPRO", "CPIAUCSL", "UNRATE", "FEDFUNDS", "GS10"),
  sample_start = "1990-01-01", first_vintage = "2015-01", last_vintage = "2024-12",
  evaluation_vintage = "2026-10", p = 2L, horizons = c(1L, 3L, 12L),
  min_history = 180L, rolling_window = 180L, min_regime = 60L,
  break_alpha = 0.01, break_min_equations = 2L, break_trim = 0.20,
  models = c("M0", "M1", "M2", "M3", "M4"),
  warmup = 4000L, draws = 8000L, chains = 4L, workers = 3L,
  predictive_draws = 8000L, hmp_shape = 2, hmp_own_rate = 2, hmp_cross_rate = 20, sv_residual_floor = 1e-12,
  rhat_limit = 1.05, ess_min = 200, precision_tolerance = 0.05,
  instability_start = "2020-03-01", instability_end = "2021-12-01",
  bootstrap_reps = 1999L, bootstrap_block = 12L,
  optional_M5 = FALSE
)
