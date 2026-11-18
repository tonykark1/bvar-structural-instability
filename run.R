local({
  args <- commandArgs(trailingOnly = TRUE)
  stage <- if (length(args)) args[1] else "smoke"
  stages <- c("data", "test", "smoke", "pilot", "full", "robustness",
              "precision", "floor_sensitivity", "report")
  if (!stage %in% stages) {
    stop("Choose a stage: ", paste(stages, collapse = ", "))
  }
  source("src/bootstrap.R")
  source("config/default.R")
  for (module in c("data", "breaks", "models", "scoring", "evaluate")) {
    source(file.path("src", paste0(module, ".R")))
  }
  if (stage == "data") {
    fetch_data()
    frozen <- read.csv("data/frozen-sha256.csv", stringsAsFactors = FALSE)
    actual <- vapply(frozen$file, sha_file, "")
    if (!identical(unname(actual), frozen$sha256)) {
      stop("FRED-MD source content changed. Restore the frozen snapshot or use the supplied processed bundle.")
    }
    invisible(prepare_data(default_config))
    source("src/data_audit.R")
    audit_targets(default_config)
  }
  if (stage == "test") testthat::test_dir("tests", stop_on_failure = TRUE)
  if (stage %in% c("smoke", "pilot", "full")) {
    source(file.path("config", paste0(stage, ".R")))
    run_evaluation(config)
  }
  if (stage %in% c("robustness", "precision")) {
    source("src/robustness.R")
    if (stage == "robustness") run_robustness(default_config)
    if (stage == "precision") run_precision(default_config)
  }
  if (stage == "floor_sensitivity") {
    source("src/floor_sensitivity.R")
    run_floor_sensitivity(default_config)
  }
  if (stage == "report") {
    source("src/inference.R")
    source("src/report.R")
    build_report(default_config)
  }
})
