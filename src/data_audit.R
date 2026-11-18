audit_targets <- function(config) {
  vintages <- readRDS("data/processed/vintages-selected-series.rds")
  origins <- names(vintages)[names(vintages) >= config$first_vintage & names(vintages) <= config$last_vintage]
  rows <- list()
  for (vintage in origins) {
    training <- information_set(vintages[[vintage]], config)
    cutoff <- max(training$date)
    vintage_month <- as.Date(paste0(vintage, "-01"))
    stopifnot(cutoff < vintage_month)
    raw <- vintages[[vintage]]
    last_by_series <- vapply(config$variables, function(name) {
      as.character(max(raw$date[is.finite(raw[[name]])]))
    }, "")
    for (h in config$horizons) {
      target_date <- month_add(cutoff, h)
      final <- target_value(vintages, vintage, target_date, config, "final")
      early <- target_value(vintages, vintage, target_date, config, "first_observed")
      for (j in seq_along(config$variables)) {
        rows[[length(rows) + 1L]] <- data.frame(
          vintage = vintage, training_end = cutoff, variable = config$variables[j],
          last_raw_observation = last_by_series[j], horizon = h, target_date = target_date,
          first_observed_vintage = early$vintage, first_observed_value = early$y[j],
          final_vintage = final$vintage, matched_final_value = final$y[j], revision = final$y[j] - early$y[j])
      }
    }
  }
  csv_write(do.call(rbind, rows), "data/forecast-target-audit.csv")
}
