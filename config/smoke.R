config <- modifyList(default_config, list(stage = "smoke", warmup = 100L, draws = 100L,
  chains = 2L, selected_vintages = c("2015-01", "2017-01", "2020-04", "2021-01", "2024-12")))
