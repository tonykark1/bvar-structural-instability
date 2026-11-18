run_floor_sensitivity <- function(config) {
  vintage <- "2024-12"
  pilot <- readLines("results/pilot-latest.txt")
  checkpoint <- readRDS(file.path("results/checkpoints", paste0(pilot, "_", vintage, ".rds")))
  vintages <- readRDS("data/processed/vintages-selected-series.rds")
  info <- information_set(vintages[[vintage]], config)
  values <- as.matrix(info[, config$variables])
  standardized <- sweep(sweep(values, 2, checkpoint$center), 2, checkpoint$scale, "/")
  window <- tail(standardized, config$rolling_window)
  seed <- checkpoint$logs$seed[checkpoint$logs$model == "M3"]
  fit <- fit_with_retry(window, modifyList(config, list(sv_residual_floor = 1e-8)), seed,
    sv = TRUE, keep_volatility = FALSE)
  target <- target_value(vintages, vintage, month_add(checkpoint$origin, 1L), config)$y
  columns <- lapply(seq_along(config$variables), function(j) {
    base <- checkpoint$forecasts$M3[j, 1, ]
    alt <- fit$draws[j, 1, ] * checkpoint$scale[j] + checkpoint$center[j]
    data.frame(variable = config$variables[j], origin_vintage = vintage, target = target[j],
      base_lower95 = unname(quantile(base, .025)), base_upper95 = unname(quantile(base, .975)),
      alternate_lower95 = unname(quantile(alt, .025)), alternate_upper95 = unname(quantile(alt, .975)),
      base_crps = crps_sample(base, target[j]), alternate_crps = crps_sample(alt, target[j]),
      base_reliable = checkpoint$logs$reliable[checkpoint$logs$model == "M3"],
      alternate_reliable = fit$reliable, alternate_seed = fit$seed)
  })
  csv_write(do.call(rbind, columns), "results/tables/rolling-floor-sensitivity.csv")
}
