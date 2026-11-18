lag_design <- function(y, p) {
  e <- embed(y, p + 1L)
  list(Y = e[, seq_len(ncol(y)), drop = FALSE], X = cbind(1, e[, -(seq_len(ncol(y))), drop = FALSE]))
}
# Fixed-design multiplier approximation for mean-score instability. This is an
# exploratory safeguard, not an exact finite-sample test for endogenous VAR lags.
wild_score_test <- function(X, e, candidates, multipliers) {
  u <- X * as.numeric(e)
  denom <- sqrt(colSums(u^2))
  denom[denom < 1e-10] <- Inf
  u <- sweep(u, 2, denom, "/")
  n <- nrow(X)
  weight <- sqrt((candidates/n)*(1-candidates/n))
  observed <- apply(u, 2, cumsum)[candidates, , drop = FALSE]
  observed <- observed - outer(candidates/n, colSums(u))
  observed <- sweep(observed, 1, weight, "/")
  obs <- max(abs(observed))
  # Loop over regressors; all bootstrap replications are vectorized.
  sim <- rep(0, ncol(multipliers))
  for (j in seq_len(ncol(u))) {
    z <- u[, j] * multipliers
    cum <- apply(z, 2, cumsum)[candidates, , drop = FALSE] - outer(candidates/n, colSums(z))
    sim <- pmax(sim, apply(abs(sweep(cum, 1, weight, "/")), 2, max))
  }
  list(p = (1 + sum(sim >= obs))/(length(sim) + 1), statistic = obs,
       candidate = candidates[which.max(apply(abs(observed), 1, max))])
}
detect_break <- function(y, dates, config, seed, reps = 999L) {
  d <- lag_design(y, config$p); n <- nrow(d$Y)
  candidates <- seq(max(config$min_regime, ceiling(n*config$break_trim)), min(n-config$min_regime, floor(n*(1-config$break_trim))))
  if (length(candidates) < 2L) return(list(start = 1L, evidence = data.frame(), accepted = FALSE, reason = "insufficient_history"))
  set.seed(seed)
  mult <- matrix(sample(c(-1,1), n*reps, replace = TRUE), n, reps)
  evidence <- do.call(rbind, lapply(seq_len(ncol(y)), function(j) {
    frame <- data.frame(y = d$Y[,j], d$X[,-1,drop=FALSE]); names(frame)[-1] <- paste0("x", seq_len(ncol(d$X)-1))
    fit <- lm(y ~ ., frame)
    wt <- wild_score_test(d$X, residuals(fit), candidates, mult)
    # A documented strucchange mean-equation fluctuation test, using HC3 covariance.
    sc <- tryCatch({
      g <- strucchange::gefp(y ~ ., data = frame, fit = lm, vcov = function(z, ...) sandwich::vcovHC(z, type = "HC3"))
      as.numeric(strucchange::sctest(g, functional = strucchange::supLM(from = config$break_trim))$p.value)
    }, error = function(e) NA_real_)
    data.frame(variable = colnames(y)[j], p_wild = wt$p, p_strucchange = sc,
      statistic = wt$statistic, index = wt$candidate + config$p,
      candidate_date = dates[wt$candidate + config$p])
  }))
  evidence$p_holm <- p.adjust(evidence$p_wild, "holm")
  evidence$p_sc_holm <- p.adjust(evidence$p_strucchange, "holm")
  supported <- which(evidence$p_holm <= config$break_alpha & evidence$p_sc_holm <= config$break_alpha)
  accepted <- length(supported) >= config$break_min_equations
  # Require dates within one year; no cherry-picking an isolated equation.
  if (accepted) accepted <- diff(range(evidence$index[supported])) <= 12
  start <- if (accepted) as.integer(round(median(evidence$index[supported]))) + 1L else 1L
  if (nrow(y)-start+1L < config$min_regime) {accepted <- FALSE; start <- 1L}
  list(start = start, evidence = evidence, accepted = accepted,
       reason = if (accepted) "concordant_mean_evidence" else "weak_or_inconsistent_mean_evidence")
}
