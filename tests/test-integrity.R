testthat::test_that("transformations preserve units, dates, and economic definitions", {
  r <- data.frame(date=seq(as.Date("1990-01-01"),by="month",length.out=200),INDPRO=100*exp(.01*(0:199)),CPIAUCSL=100*exp(.002*(0:199)),UNRATE=5+(0:199)/10,FEDFUNDS=3+(0:199)/100,GS10=4+(0:199)/50)
  z <- transform_vintage(r,default_config)
  testthat::expect_equal(z$INDPRO[-1],rep(1,199),tolerance=1e-10)
  testthat::expect_equal(z$CPIAUCSL[-1],rep(.2,199),tolerance=1e-10)
  testthat::expect_equal(z$UNRATE[-1],rep(.1,199),tolerance=1e-10)
  testthat::expect_equal(z$FEDFUNDS[-1],rep(.01,199),tolerance=1e-10)
  testthat::expect_equal(z$date,r$date)
  testthat::expect_equal(month_add(as.Date("2020-12-01"),3),as.Date("2021-03-01"))
})
testthat::test_that("scores agree with exact simple distributions", {
  testthat::expect_equal(crps_sample(c(0,2),1),.5)
  testthat::expect_equal(crps_sample(rep(1,10),3),2)
  s <- score_forecast(matrix(rep(1,100),1),3,"x")
  testthat::expect_equal(s$coverage95,0)
  testthat::expect_equal(s$interval_score80,20)
  testthat::expect_equal(s$interval_score95,80)
  testthat::expect_equal(s$width50,0)
  testthat::expect_true(s$pit>0 && s$pit<1)
})
testthat::test_that("ragged edges are trimmed and internal gaps fail loudly", {
  v <- readRDS("../data/processed/vintages-selected-series.rds")[["2015-01"]]
  info <- information_set(v,default_config)
  testthat::expect_true(max(info$date) < as.Date("2015-01-01"))
  bad <- v;bad$INDPRO[which(bad$date==as.Date("2001-01-01"))] <- NA
  testthat::expect_error(information_set(bad,default_config))
})
testthat::test_that("future vintage revisions do not alter past forecasts", {
  vv <- readRDS("../data/processed/vintages-selected-series.rds")
  conf <- modifyList(default_config,list(draws=30L,chains=2L,warmup=30L,horizons=c(1L,3L)))
  a <- information_set(vv[["2015-01"]],conf)
  yy <- scale(as.matrix(a[,conf$variables]))
  f <- fit_ar(yy,conf,91)$draws
  vv[["2026-10"]]$INDPRO <- vv[["2026-10"]]$INDPRO*100
  b <- information_set(vv[["2015-01"]],conf)
  testthat::expect_identical(a,b)
  testthat::expect_identical(f,fit_ar(scale(as.matrix(b[,conf$variables])),conf,91)$draws)
  # Genuine package SV wrapper also receives only the frozen training matrix.
  f1 <- fit_bsvar(yy,conf,1729)
  f2 <- fit_bsvar(scale(as.matrix(b[,conf$variables])),conf,1729)
  testthat::expect_identical(f1$draws,f2$draws)
  testthat::expect_true(all(is.finite(f1$draws)))
  testthat::expect_equal(dim(f1$draws),c(5L,2L,60L))
})
testthat::test_that("first observed targets use a later vintage and transformations within it", {
  vv <- readRDS("../data/processed/vintages-selected-series.rds")
  t <- target_value(vv,"2015-01",as.Date("2015-01-01"),default_config,"first_observed")
  testthat::expect_true(t$vintage>"2015-01")
  z <- transform_vintage(vv[[t$vintage]],default_config)
  testthat::expect_equal(t$y,as.numeric(z[z$date==as.Date("2015-01-01"),default_config$variables]))
  t2 <- target_value(vv,"2024-12",as.Date("2025-11-01"),default_config,"final")
  testthat::expect_true(all(is.na(t2$y)))
})
