testthat::test_that("block resampling retains contiguous circular blocks", {
  source("../src/inference.R", local = TRUE)
  idx <- block_indices(n = 25L, block = 6L, B = 10L, seed = 7L)
  testthat::expect_equal(dim(idx), c(25L, 10L))
  testthat::expect_true(all(idx >= 1 & idx <= 25))
  for (block in 0:3) {
    start <- block * 6L + 1L
    testthat::expect_true(all(apply(idx[start:(start + 5L), ], 2, diff) %% 25 == 1L))
  }
})

testthat::test_that("identical fallback forecasts yield a zero loss difference", {
  source("../src/inference.R", local = TRUE)
  result <- paired_inference(rep(0, 120L), B = 99L)
  testthat::expect_equal(as.numeric(result[1, c("difference", "ci_low", "ci_high", "hac_se")]), rep(0, 4L))
  testthat::expect_equal(result$p_boot, 1)
})
