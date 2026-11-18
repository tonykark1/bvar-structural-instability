synthetic_dgp <- function(type,seed,n=300L) {
  set.seed(seed);y<-matrix(0,n,5,dimnames=list(NULL,default_config$variables))
  for(t in 2:n) {
    phi<-if(type=="coefficient"&&t>150)-.7 else .7
    sd<-if(type=="volatility"&&t>150)3 else 1
    y[t,]<-phi*y[t-1,]+rnorm(5,sd=sd)
  };y
}
run_robustness <- function(config) {
  vv<-readRDS("data/processed/vintages-selected-series.rds")
  rows<-list()
  dates<-seq(as.Date("1990-01-01"),by="month",length.out=300)
  for(type in c("stable","coefficient","volatility"))for(rep in 1:30) {
    cfg<-modifyList(config,list(p=1L,min_regime=60L))
    b<-detect_break(synthetic_dgp(type,config$seed+rep),dates,cfg,config$seed+1000L+rep,reps=999L)
    rows[[length(rows)+1]]<-data.frame(type=type,replicate=rep,accepted=b$accepted,start=b$start,true_start=if(type=="coefficient")151L else NA_integer_)
  }
  csv_write(do.call(rbind,rows),"results/tables/synthetic-recovery.csv")
  grid<-expand.grid(p=c(1L,2L,3L),alpha=c(.01,.05),min_regime=c(48L,60L,84L),sample_start=c("1990-01-01","2000-01-01"),exclude_covid=c(FALSE,TRUE),stringsAsFactors=FALSE)
  # Pre-COVID sensitivity retains a contiguous training history.
  rows<-list()
  for(i in seq_len(nrow(grid))) {
    cfg<-modifyList(config,list(p=as.integer(grid$p[i]),break_alpha=grid$alpha[i],min_regime=as.integer(grid$min_regime[i]),sample_start=grid$sample_start[i]))
    info<-information_set(vv[["2024-12"]],cfg)
    y<-scale(as.matrix(info[,config$variables]))
    if(grid$exclude_covid[i]) {
      # Use pre-COVID history only: a sample-end sensitivity with no interpolation.
      keep<-info$date<as.Date("2020-03-01");y<-y[keep,,drop=FALSE];info<-info[keep,]
    }
    b<-detect_break(y,info$date,cfg,config$seed,reps=999L)
    rows[[i]]<-cbind(grid[i,],accepted=b$accepted,start_date=as.character(info$date[b$start]),min_adjusted_p=min(b$evidence$p_holm))
  }
  csv_write(do.call(rbind,rows),"results/tables/break-robustness.csv")
  # Independent-seed and specification sensitivity on representative pre-COVID origin.
  info<-information_set(vv[["2019-12"]],config);y<-scale(as.matrix(info[,config$variables]))
  settings<-list(baseline=list(),independent_seed=list(seed=config$seed+789L),lag1=list(p=1L),lag3=list(p=3L),tighter_prior=list(prior_multiplier=2),diffuse_prior=list(prior_multiplier=.5),different_start=list(start_multiplier=.5),larger_residual_floor=list(sv_residual_floor=1e-8))
  sens<-list();summ<-list()
  for(name in names(settings)) {
    cfg<-modifyList(config,settings[[name]])
    f<-fit_with_retry(y,cfg,cfg$seed,sv=TRUE,keep_volatility=FALSE)
    sens[[name]]<-f
    for(j in seq_len(ncol(y)))summ[[length(summ)+1]]<-data.frame(setting=name,variable=colnames(y)[j],forecast_mean=mean(f$draws[j,1,]),forecast_sd=sd(f$draws[j,1,]),max_rhat=max(f$diagnostics$rhat),min_ess=min(f$diagnostics$ess_bulk),reliable=f$reliable)
  }
  saveRDS(sens,"results/posteriors/sensitivity.rds")
  csv_write(do.call(rbind,summ),"results/tables/posterior-sensitivity.csv")
}

run_precision <- function(config, stage = "pilot") {
  run_id <- readLines(paste0("results/", stage, "-latest.txt"))
  vv <- readRDS("data/processed/vintages-selected-series.rds")
  path_out <- "results/tables/precision-check.csv"
  prior <- if (file.exists(path_out)) read.csv(path_out) else NULL
  prior <- if (is.null(prior)) NULL else prior[prior$run_id == run_id, ]
  rows <- if (is.null(prior)) list() else split(prior, seq_len(nrow(prior)))
  for (vintage in c("2019-12", "2020-04", "2024-12")) {
    path <- file.path("results/checkpoints", paste0(run_id, "_", vintage, ".rds"))
    if (!file.exists(path)) stop("Missing representative checkpoint: ", path)
    base <- readRDS(path)
    info <- information_set(vv[[vintage]], config)
    y <- sweep(sweep(as.matrix(info[, config$variables]), 2, base$center), 2, base$scale, "/")
    for (model in c("M2", "M3")) {
      if (!is.null(prior)) {
        completed <- prior[prior$vintage == vintage & prior$model == model, ]
        if (nrow(completed) == length(config$variables) &&
            setequal(completed$variable, config$variables)) next
      }
      yy <- if (model == "M3") tail(y, config$rolling_window) else y
      seed <- base$logs$seed[base$logs$model == model] + 777777L
      refit <- fit_with_retry(yy, config, seed, sv = TRUE, keep_volatility = FALSE)
      for (j in seq_along(config$variables)) {
        original <- (base$forecasts[[model]][j, 1, ] - base$center[j]) / base$scale[j]
        repeated <- refit$draws[j, 1, ]
        scale <- sd(original)
        central <- abs(mean(original) - mean(repeated)) / scale
        tails <- max(abs(quantile(original, c(.05, .95)) - quantile(repeated, c(.05, .95)))) / scale
        rows[[length(rows) + 1L]] <- data.frame(run_id = run_id, vintage = vintage, model = model,
          variable = config$variables[j], mean_sd_difference = central, maximum_quantile_sd_difference = tails,
          base_reliable = base$logs$reliable[base$logs$model == model], refit_reliable = refit$reliable,
          independent_seed = refit$seed, pass = base$logs$reliable[base$logs$model == model] &&
            refit$reliable && central <= config$precision_tolerance && tails <= 2 * config$precision_tolerance)
      }
      csv_write(do.call(rbind, rows), path_out)
    }
  }
  stopifnot(length(rows) == 30L)
  invisible(do.call(rbind, rows))
}
