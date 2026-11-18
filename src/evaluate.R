fit_with_retry <- function(y, config, seed, sv, keep_volatility) {
  failures <- character()
  for (attempt in 0:5) {
    attempt_seed <- seed + attempt * 1000000L
    outcome <- tryCatch(fit_bsvar(y, config, attempt_seed, sv, keep_volatility),
      error = identity)
    if (!inherits(outcome, "error")) {
      outcome$seed <- attempt_seed
      outcome$retries <- paste(failures, collapse = " | ")
      return(outcome)
    }
    msg <- conditionMessage(outcome)
    if (!grepl("Couldn.t sample PHI", msg)) stop(outcome)
    failures <- c(failures, paste(attempt_seed, msg))
  }
  stop("Exhausted independent numerical retries: ", paste(failures, collapse = " | "))
}
run_origin <- function(vintage, config, vintages, score_scale, run_id) {
  tic <- proc.time()[3]
  path <- file.path("results/checkpoints",paste0(run_id,"_",vintage,".rds"))
  if(file.exists(path)) return(readRDS(path))
  seed <- config$seed + as.integer(gsub("-","",vintage))
  info <- information_set(vintages[[vintage]],config)
  y <- as.matrix(info[,config$variables]); center <- colMeans(y); scale <- apply(y,2,sd)
  stopifnot(all(is.finite(y)),all(scale>0))
  z <- sweep(sweep(y,2,center,"-"),2,scale,"/")
  br <- detect_break(z, info$date,config,seed+17L,reps=if(config$stage=="smoke") 99L else 999L)
  fitted <- list(); forecasts <- list(); scores <- list(); joint <- list(); diagnostics <- list(); logs <- list()
  for(m in config$models) {
    start <- switch(m,M3=max(1,nrow(y)-config$rolling_window+1L),M4=br$start,1L)
    yy <- z[start:nrow(z),,drop=FALSE]
    if(m=="M4" && start==1L) {
      fit <- fitted$M2
      reused <- TRUE
    } else {
      reused <- FALSE
      fit <- tryCatch(if(m=="M0") fit_ar(yy,config,seed) else fit_with_retry(yy,config,seed+match(m,config$models)*10000L,sv=m!="M1",keep_volatility=vintage %in% c("2020-04","2021-01","2024-12")),error=function(e)stop(vintage," ",m,": ",conditionMessage(e)))
    }
    fitted[[m]] <- fit
    d <- fit$draws
    for(j in seq_len(ncol(y))) d[j,,] <- d[j,,]*scale[j]+center[j]
    forecasts[[m]] <- d
    diagnostic <- fit$diagnostics;diagnostic$model <- m;diagnostic$vintage <- vintage
    diagnostics[[m]] <- diagnostic
    logs[[m]] <- data.frame(vintage=vintage,model=m,n_estimation=nrow(yy),start=as.character(info$date[start]),end=as.character(tail(info$date,1)),
      reused=reused,reliable=fit$reliable,elapsed=if(reused)0 else fit$elapsed,posterior_memory_mb=fit$max_memory_mb,
      seed=if(is.null(fit$seed))seed else fit$seed,retries=if(is.null(fit$retries))"" else fit$retries)
    for(hi in seq_along(config$horizons)) for(def in c("final","first_observed")) {
      h <- config$horizons[hi]; target_date <- month_add(tail(info$date,1),h)
      target <- target_value(vintages,vintage,target_date,config,def)
      if(any(!is.finite(target$y))) next
      ds <- matrix(d[,hi,],nrow=length(config$variables))
      sc <- score_forecast(ds,target$y,config$variables)
      sc$vintage <- vintage;sc$origin <- as.character(tail(info$date,1));sc$target_date <- as.character(target_date)
      sc$model <- m;sc$horizon <- h;sc$definition <- def;sc$target_vintage <- target$vintage;sc$reliable <- fit$reliable
      sc$standardized_crps <- sc$crps/score_scale[sc$variable]
      sc$period <- ifelse(target_date >= as.Date(config$instability_start) && target_date <= as.Date(config$instability_end),"instability","comparison")
      key <- paste(m,h,def,sep="_");scores[[key]] <- sc
      set.seed(seed+hi)
      half <- ncol(ds) %/% 2L
      perm <- c(seq_len(half), half + sample.int(half))
      es <- energy_sample(sweep(t(ds[,perm]),2,score_scale,"/"),target$y/score_scale)
      joint[[key]] <- data.frame(vintage=vintage,model=m,horizon=h,definition=def,energy=es,reliable=fit$reliable)
    }
  }
  # Keep parameter draws and selected latent-volatility summaries locally.
  parameters <- if(vintage %in% c("2015-01","2019-12","2020-04","2021-01","2024-12")) lapply(fitted,function(f)f$parameters) else NULL
  vols <- lapply(fitted,function(f)f$volatility)
  out <- list(vintage=vintage,run_id=run_id,origin=tail(info$date,1),dates=info$date,
    data_hash=hash_object(y),config_hash=hash_object(config),scale=scale,center=center,
    forecasts=forecasts,parameters=parameters,volatility=vols,breaks=br,
    scores=do.call(rbind,scores),joint=do.call(rbind,joint),diagnostics=do.call(rbind,diagnostics),logs=do.call(rbind,logs),elapsed=unname(proc.time()[3]-tic))
  atomic_rds(out,path)
  cat(format(Sys.time()),vintage,"completed",round(out$elapsed,1),"seconds\n")
  out
}
run_evaluation <- function(config) {
  workers <- as.integer(Sys.getenv("BVAR_WORKERS", config$workers))
  stopifnot(is.finite(workers), workers >= 1L)
  vintages <- readRDS("data/processed/vintages-selected-series.rds")
  origins <- names(vintages)[names(vintages)>=config$first_vintage & names(vintages)<=config$last_vintage]
  if(!is.null(config$selected_vintages)) origins <- intersect(origins,config$selected_vintages)
  expected <- if(is.null(config$selected_vintages)) 120L else length(config$selected_vintages)
  stopifnot(length(origins)==expected)
  scale <- apply(information_set(vintages[[config$first_vintage]],config)[,config$variables],2,sd)
  code_files <- paste0("src/",c("bootstrap","data","breaks","models","scoring","evaluate"),".R")
  code_hash <- hash_object(vapply(code_files,sha_file,""))
  run_id <- paste(config$stage,substr(hash_object(list(config,code_hash,sha_file("data/processed/vintages-selected-series.rds"))),1,12),sep="_")
  path <- file.path("results",run_id);dir.create(path,showWarnings=FALSE)
  saveRDS(config,file.path(path,"config.rds"));jsonlite::write_json(config,file.path(path,"config.json"),auto_unbox=TRUE,pretty=TRUE)
  writeLines(capture.output(sessionInfo()),file.path(path,"session-info.txt"))
  cat("RUN",run_id,"ORIGINS",length(origins),"WORKERS",workers,"\n")
  tic <- Sys.time()
  # Workers write immutable per-origin checkpoints; the parent only receives paths.
  runner <- function(v) {
    tryCatch({o<-run_origin(v,config,vintages,scale,run_id);list(vintage=v,ok=TRUE,path=file.path("results/checkpoints",paste0(run_id,"_",v,".rds")))},
      error=function(e)list(vintage=v,ok=FALSE,error=conditionMessage(e)))
  }
  if(workers>1L) {
    cl <- parallel::makePSOCKcluster(workers,outfile=file.path(path,"workers.log"))
    on.exit(parallel::stopCluster(cl),add=TRUE)
    parallel::clusterExport(cl,c("config","vintages","scale","run_id"),envir=environment())
    parallel::clusterCall(cl,function(root){setwd(root);source("src/bootstrap.R");for(f in c("data","breaks","models","scoring","evaluate"))source(paste0("src/",f,".R"));NULL},getwd())
    status <- parallel::parLapplyLB(cl,origins,runner)
  } else status <- lapply(origins,runner)
  saveRDS(status,file.path(path,"status.rds"))
  good <- vapply(status,function(x)isTRUE(x$ok),logical(1))
  jsonlite::write_json(list(run_id=run_id,expected=length(origins),completed=sum(good),failures=status[!good],
    started=as.character(tic),finished=as.character(Sys.time()),elapsed_seconds=as.numeric(difftime(Sys.time(),tic,units="secs")),code_hash=code_hash),file.path(path,"execution.json"),pretty=TRUE,auto_unbox=TRUE)
  all <- lapply(status[good],function(s)readRDS(s$path)[c("scores","joint","diagnostics","logs","breaks","vintage")])
  for(name in c("scores","joint","diagnostics","logs")) csv_write(do.call(rbind,lapply(all,`[[`,name)),file.path(path,paste0(name,".csv")))
  evidence <- do.call(rbind,lapply(all,function(o){b<-o$breaks$evidence;b$vintage<-o$vintage;b$accepted<-o$breaks$accepted;b$start_index<-o$breaks$start;b}))
  csv_write(evidence,file.path(path,"break-evidence.csv"))
  writeLines(run_id,paste0("results/",config$stage,"-latest.txt"))
  if(!all(good)) {print(status[!good]);stop("Some origins failed; see execution.json")}
  invisible(run_id)
}
