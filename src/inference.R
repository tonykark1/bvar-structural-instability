block_indices <- function(n,block,B,seed) {
  set.seed(seed)
  replicate(B,{
    starts<-sample.int(n,ceiling(n/block),replace=TRUE)
    ((as.vector(outer(seq_len(block)-1L,starts-1L,"+")) %% n)+1L)[seq_len(n)]
  })
}
paired_inference <- function(d,block=12L,B=1999L,seed=1L) {
  stopifnot(all(is.finite(d)),length(d)>block)
  ind<-block_indices(length(d),block,B,seed)
  boot<-colMeans(matrix(d[ind],nrow=length(d)))
  ci<-quantile(boot,c(.025,.975),names=FALSE)
  fit<-lm(d~1)
  se<-sqrt(sandwich::NeweyWest(fit,lag=block-1L,prewhite=FALSE,adjust=TRUE)[1,1])
  data.frame(n=length(d),difference=mean(d),ci_low=ci[1],ci_high=ci[2],
    p_boot=(1+sum(abs(boot-mean(d))>=abs(mean(d))))/(B+1),hac_se=se,block=block)
}
aggregate_scores <- function(scores) {
  metrics<-c("squared_error","absolute_error","crps","standardized_crps","coverage50","coverage80","coverage95","width50","width80","width95","interval_score50","interval_score80","interval_score95")
  out<-aggregate(scores[,metrics],scores[,c("model","variable","horizon","definition")],mean)
  out$rmse<-sqrt(out$squared_error);out$mae<-out$absolute_error
  counts<-aggregate(scores$crps,scores[,c("model","variable","horizon","definition")],length);names(counts)[5]<-"n"
  merge(out,counts)
}
compute_inference <- function(scores,config) {
  a<-aggregate(standardized_crps~vintage+model+horizon+definition+period,scores,mean)
  pairs<-list(c("M2","M1","H1"),c("M3","M2","H2_rolling"),c("M4","M2","H2_break"))
  out<-list();periods<-list()
  for(def in unique(a$definition))for(h in config$horizons) for(pair in pairs) {
    x<-a[a$model==pair[1]&a$horizon==h&a$definition==def,]
    y<-a[a$model==pair[2]&a$horizon==h&a$definition==def,]
    z<-merge(x,y,by=c("vintage","horizon","definition","period"),suffixes=c("_a","_b"));z<-z[order(z$vintage),]
    d<-z$standardized_crps_a-z$standardized_crps_b
    for(block in unique(pmax(c(6L,12L,24L),h))) {
      row<-paired_inference(d,block,config$bootstrap_reps,config$seed)
      row$model<-pair[1];row$benchmark<-pair[2];row$hypothesis<-pair[3];row$horizon<-h;row$definition<-def
      row$percent_change<-100*mean(d)/mean(z$standardized_crps_b)
      out[[length(out)+1]]<-row
    }
    if(h==1L && def=="final") {
      ind<-block_indices(length(d),12L,config$bootstrap_reps,config$seed)
      label<-z$period=="instability"
      contrast<-mean(d[label])-mean(d[!label])
      event_boot<-apply(ind,2,function(ix)if(any(label[ix]))mean(d[ix][label[ix]])else NA_real_)
      stable_boot<-apply(ind,2,function(ix)if(any(!label[ix]))mean(d[ix][!label[ix]])else NA_real_)
      boots<-event_boot-stable_boot
      ci<-quantile(boots,c(.025,.975),na.rm=TRUE,names=FALSE)
      periods[[length(periods)+1]]<-data.frame(model=pair[1],benchmark=pair[2],instability_difference=mean(d[label]),comparison_difference=mean(d[!label]),
        instability_n=sum(label),comparison_n=sum(!label),contrast=contrast,ci_low=ci[1],ci_high=ci[2],
        comparison_ci_low=quantile(stable_boot,.025,na.rm=TRUE),comparison_ci_high=quantile(stable_boot,.975,na.rm=TRUE),valid_bootstrap=sum(is.finite(boots)))
    }
  }
  out<-do.call(rbind,out);out$p_holm<-NA_real_
  for(key in unique(paste(out$horizon,out$definition,out$block))) {
    ix<-which(paste(out$horizon,out$definition,out$block)==key);out$p_holm[ix]<-p.adjust(out$p_boot[ix],"holm")
  }
  list(comparisons=out,periods=do.call(rbind,periods),origin_scores=a)
}
