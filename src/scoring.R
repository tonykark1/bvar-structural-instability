crps_sample <- function(x,y) {
  x <- sort(x); S <- length(x)
  mean(abs(x-y))-sum((2*seq_len(S)-S-1)*x)/(S*S)
}
energy_sample <- function(x,y) {
  # Exact first term; independent disjoint-pair Monte Carlo for the second.
  # Pair across independent chains, after permutation to reduce serial dependence.
  S <- nrow(x); a <- seq_len(floor(S/2)); b <- a+floor(S/2)
  mean(sqrt(rowSums(sweep(x,2,y,"-")^2)))-0.5*mean(sqrt(rowSums((x[a,,drop=FALSE]-x[b,,drop=FALSE])^2)))
}
score_forecast <- function(draws,y,variables) {
  stopifnot(dim(draws)[1]==length(variables),all(is.finite(draws)),all(is.finite(y)))
  do.call(rbind,lapply(seq_along(variables),function(j) {
    x <- draws[j,]; q <- quantile(x,c(.025,.10,.25,.75,.90,.975),names=FALSE)
    row <- data.frame(variable=variables[j],target=y[j],mean=mean(x),median=median(x),
      squared_error=(mean(x)-y[j])^2,absolute_error=abs(median(x)-y[j]),crps=crps_sample(x,y[j]),
      pit=(sum(x<y[j])+0.5*sum(x==y[j])+0.5)/(length(x)+1))
    for(k in seq_along(c(.5,.8,.95))) {
      level <- c(.5,.8,.95)[k]; alpha <- 1-level
      low <- q[4-k]; high <- q[3+k]; suffix <- c("50","80","95")[k]
      row[[paste0("lower",suffix)]] <- low;row[[paste0("upper",suffix)]] <- high
      row[[paste0("coverage",suffix)]] <- as.numeric(y[j]>=low && y[j]<=high)
      row[[paste0("width",suffix)]] <- high-low
      row[[paste0("interval_score",suffix)]] <- high-low+2/alpha*(low-y[j])*(y[j]<low)+2/alpha*(y[j]-high)*(y[j]>high)
    };row
  }))
}
