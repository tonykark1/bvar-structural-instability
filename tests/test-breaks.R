simulate_system <- function(type,seed,n=300L) {
  set.seed(seed); y<-matrix(0,n,5,dimnames=list(NULL,default_config$variables))
  for(t in 2:n) {
    phi <- if(type=="coefficient" && t>150) -.7 else .7
    sig <- if(type=="volatility" && t>150) 3 else 1
    y[t,] <- phi*y[t-1,]+rnorm(5,sd=sig)
  }; y
}
testthat::test_that("mean diagnostic recovers strong breaks but distinguishes a volatility shift", {
  cfg <- modifyList(default_config,list(p=1L,min_regime=50L,break_alpha=.05))
  dates<-seq(as.Date("1990-01-01"),by="month",length.out=300)
  cb<-detect_break(simulate_system("coefficient",44),dates,cfg,111,reps=299)
  vb<-detect_break(simulate_system("volatility",44),dates,cfg,111,reps=299)
  testthat::expect_true(cb$accepted)
  testthat::expect_lt(abs(cb$start-151),20)
  testthat::expect_false(vb$accepted)
  testthat::expect_equal(vb$start,1L)
})
