fit_ar <- function(y, config, seed) {
  set.seed(seed)
  nvar <- ncol(y); S <- config$draws*config$chains; H <- max(config$horizons)
  out <- array(NA_real_, c(nvar,H,S))
  for (j in seq_len(nvar)) {
    X <- cbind(1, head(y[,j],-1)); yy <- tail(y[,j],-1)
    b <- solve(crossprod(X), crossprod(X,yy)); res <- yy-X%*%b
    df <- length(yy)-2; ss <- sum(res^2)
    v <- ss/rchisq(S,df); L <- chol(solve(crossprod(X)))
    beta <- sweep(matrix(rnorm(S*2),S,2)%*%L * sqrt(v),2,as.numeric(b),"+")
    last <- rep(tail(y[,j],1),S)
    for(h in seq_len(H)) {last <- beta[,1]+beta[,2]*last+rnorm(S,sd=sqrt(v));out[j,h,] <- last}
  }
  ix <- unique(round(seq(1,S,length.out=min(S,config$predictive_draws))))
  list(draws = out[,config$horizons,ix,drop=FALSE], diagnostics = data.frame(variable="iid_AR_posterior",mean=NA_real_,sd=NA_real_,rhat=1,ess_bulk=S,ess_tail=S,mcse_mean=NA_real_),
       reliable=TRUE, parameters=NULL, volatility=NULL, elapsed=NA_real_, max_memory_mb=NA_real_)
}
parameter_matrix <- function(post) {
  p <- post$posterior; S <- dim(p$A)[3]
  flat <- function(z, prefix) {
    m <- t(matrix(z, ncol=S)); colnames(m) <- paste0(prefix,"[",seq_len(ncol(m)),"]");m
  }
  # B sign symmetry: diagnostics on B'B and reduced-form covariance are invariant.
  bprec <- array(NA_real_,dim(p$B))
  for(s in seq_len(S)) bprec[,,s] <- crossprod(p$B[,,s])
  out <- cbind(flat(p$A,"A"),flat(bprec,"Bprecision"))
  if(!is.null(p$rho)) {
    logv <- p$h[,dim(p$h)[2],]
    if(!post$last_draw$centred_sv) logv <- logv*p$omega
    out <- cbind(out,flat(p$rho,"rho"),flat(abs(p$omega),"abs_omega"),flat(logv,"logvar_T"))
  }
  out[, apply(out,2,sd)>1e-12,drop=FALSE]
}
fit_bsvars_reference <- function(y, config, seed, sv=TRUE, keep_volatility=FALSE) {
  tic <- proc.time()[3]; chains <- list(); preds <- list(); vols <- list(); memory <- 0
  for(ch in seq_len(config$chains)) {
    set.seed(seed+ch*1009L)
    spec <- if(sv) bsvars::specify_bsvar_sv$new(y,p=config$p,stationary=rep(TRUE,ncol(y))) else bsvars::specify_bsvar$new(y,p=config$p,stationary=rep(TRUE,ncol(y)))
    if(!is.null(config$prior_multiplier)) spec$prior$A_V_inv <- spec$prior$A_V_inv*config$prior_multiplier
    if(!is.null(config$start_multiplier)) spec$starting_values$A <- spec$starting_values$A*config$start_multiplier
    burn <- bsvars::estimate(spec,config$warmup,show_progress=FALSE)
    post <- bsvars::estimate(burn,config$draws,show_progress=FALSE)
    f <- bsvars::forecast(post,horizon=max(config$horizons))
    stopifnot(identical(as.integer(dim(f$forecasts)),c(ncol(y),max(config$horizons),config$draws)),all(is.finite(f$forecasts)))
    # Check every one-step conditional covariance and a grid of multi-step draws.
    inds <- unique(c(seq_len(config$draws),seq(1,config$draws,length.out=min(25,config$draws))))
    for(s in inds) {
      cov <- f$forecast_covariance[,,1,s]
      stopifnot(all(is.finite(cov)),max(abs(cov-t(cov)))<1e-7)
      chol(cov)
    }
    chains[[ch]] <- parameter_matrix(post)
    preds[[ch]] <- f$forecasts[,config$horizons,,drop=FALSE]
    if(sv && keep_volatility) {
      # Reduced-form marginal sd: sqrt(diag(B^-1 diag(sigma^2) B^-T)).
      ix <- unique(round(seq(1,config$draws,length.out=min(200,config$draws))))
      sdarr <- array(NA_real_,c(ncol(y),nrow(y)-config$p,length(ix)))
      for(k in seq_along(ix)) {
        s <- ix[k]; bi <- solve(post$posterior$B[,,s])
        sdarr[,,k] <- sqrt((bi^2)%*%(post$posterior$sigma[,,s]^2))
      }
      vols[[ch]] <- sdarr
    }
    memory <- max(memory,as.numeric(object.size(post$posterior))/1024^2)
    rm(post,burn,f);gc(FALSE)
  }
  # Parameter columns are deterministic except impossible constant dimensions.
  common <- Reduce(intersect,lapply(chains,colnames))
  ar <- array(NA_real_,c(config$draws,config$chains,length(common)),dimnames=list(NULL,NULL,common))
  for(ch in seq_len(config$chains)) ar[,ch,] <- chains[[ch]][,common,drop=FALSE]
  diagnostics <- as.data.frame(posterior::summarise_draws(posterior::as_draws_array(ar),"rhat","ess_bulk","ess_tail"))
  reliable <- all(is.finite(diagnostics$rhat) & diagnostics$rhat <= config$rhat_limit & diagnostics$ess_bulk >= config$ess_min & diagnostics$ess_tail >= config$ess_min)
  list(draws=abind::abind(preds,along=3),diagnostics=diagnostics,reliable=reliable,
    parameters=ar,volatility=if(length(vols)) abind::abind(vols,along=3) else NULL,
    elapsed=unname(proc.time()[3]-tic),max_memory_mb=memory)
}

# Primary sampler: maintained CRAN implementation of Cholesky-SV, using stochvol
# interweaving and efficient equation-by-equation coefficient updates.
fit_bsvar <- function(y, config, seed, sv=TRUE, keep_volatility=FALSE) {
  tic<-proc.time()[3];chains<-preds<-vols<-list();memory<-0
  for(ch in seq_len(config$chains)) {
    set.seed(seed+ch*1009L)
    hyper_rate<-if(is.null(config$prior_multiplier))1 else config$prior_multiplier
    phi<-bayesianVARs::specify_prior_phi(data=y,lags=config$p,prior="HMP",priormean=0,
      HMP_lambda1=c(config$hmp_shape,config$hmp_own_rate*hyper_rate),HMP_lambda2=c(config$hmp_shape,config$hmp_cross_rate*hyper_rate))
    sig<-bayesianVARs::specify_prior_sigma(data=y,type="cholesky",cholesky_U_prior="normal",
      cholesky_normal_sds=1,cholesky_heteroscedastic=sv,
      cholesky_priorhomoscedastic=matrix(rep(c(2,1),each=ncol(y)),ncol(y),2),
      expert_sv_offset=config$sv_residual_floor,quiet=TRUE)
    start_mult<-if(is.null(config$start_multiplier))1 else config$start_multiplier
    start<-list(PHI=matrix(rnorm((ncol(y)*config$p+1L)*ncol(y),sd=.05*start_mult),ncol(y)*config$p+1L,ncol(y)))
    post<-bayesianVARs::bvar(y,lags=config$p,draws=config$draws,burnin=config$warmup,
      prior_phi=phi,prior_sigma=sig,sv_keep=if(keep_volatility)"all" else "last",quiet=TRUE,startvals=start)
    # Explicitly avoid undocumented posterior truncation: include unstable draws.
    f<-predict(post,ahead=config$horizons,each=1L,stable=FALSE,simulate_predictive=TRUE,LPL=FALSE)
    draws<-aperm(f$predictions,c(2,1,3))
    stopifnot(identical(as.integer(dim(draws)),c(ncol(y),length(config$horizons),config$draws)),all(is.finite(draws)))
    covs<-vcov(post,t=dim(post$logvar)[1])
    stopifnot(all(is.finite(covs)))
    for(s in seq_len(config$draws)) chol(covs[1,,,s])
    flat<-function(z,prefix){m<-t(matrix(unclass(z),ncol=config$draws));colnames(m)<-paste0(prefix,"[",seq_len(ncol(m)),"]");m}
    pars<-cbind(flat(post$PHI,"A"),flat(post$U,"U"),flat(post$phi_hyperparameter,"shrinkage"),flat(post$logvar[dim(post$logvar)[1],,,drop=FALSE],"logvar_T"))
    if(sv)pars<-cbind(pars,flat(post$sv_para,"SV"))
    chains[[ch]]<-pars
    pred_ix<-unique(round(seq(1,config$draws,length.out=min(config$draws,ceiling(config$predictive_draws/config$chains)))))
    preds[[ch]]<-draws[,,pred_ix,drop=FALSE]
    if(sv && keep_volatility) {
      ix<-unique(round(seq(1,config$draws,length.out=min(200,config$draws))))
      small<-post;small$PHI<-post$PHI[,,ix,drop=FALSE];small$U<-post$U[,ix,drop=FALSE];small$logvar<-post$logvar[,,ix,drop=FALSE]
      covhist<-vcov(small)
      arr<-array(NA_real_,c(ncol(y),nrow(y)-config$p,length(ix)))
      for(j in seq_len(ncol(y)))arr[j,,]<-sqrt(covhist[,j,j,])
      vols[[ch]]<-arr
    }
    memory<-max(memory,as.numeric(object.size(post))/1024^2)
    rm(post,f,covs);gc(FALSE)
  }
  ar<-array(NA_real_,c(config$draws,config$chains,ncol(chains[[1]])),dimnames=list(NULL,NULL,colnames(chains[[1]])))
  for(ch in seq_len(config$chains))ar[,ch,]<-chains[[ch]]
  diagnostics<-as.data.frame(posterior::summarise_draws(posterior::as_draws_array(ar),"mean","sd","rhat","ess_bulk","ess_tail","mcse_mean"))
  reliable<-all(is.finite(diagnostics$rhat)&diagnostics$rhat<=config$rhat_limit&diagnostics$ess_bulk>=config$ess_min&diagnostics$ess_tail>=config$ess_min)
  list(draws=abind::abind(preds,along=3),diagnostics=diagnostics,reliable=reliable,parameters=ar,
    volatility=if(length(vols))abind::abind(vols,along=3)else NULL,elapsed=unname(proc.time()[3]-tic),max_memory_mb=memory)
}
