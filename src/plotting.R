plot_theme <- function() ggplot2::theme_minimal(base_size=11)+ggplot2::theme(panel.grid.minor=ggplot2::element_blank(),legend.position="bottom",plot.title=ggplot2::element_text(face="bold"),plot.caption=ggplot2::element_text(hjust=0,size=8),strip.text=ggplot2::element_text(face="bold"))
palette <- c(M0="#7b8794",M1="#b45309",M2="#2563a6",M3="#0c8b72",M4="#9b4a9f")
save_plot <- function(p,name,width=10,height=6) {
  ggplot2::ggsave(paste0("results/figures/",name,".png"),p,width=width,height=height,dpi=180,bg="white")
  ggplot2::ggsave(paste0("results/figures/",name,".pdf"),p,width=width,height=height,device="pdf")
}
long_series <- function(x,variables)do.call(rbind,lapply(variables,function(v)data.frame(date=x$date,variable=v,value=x[[v]])))
make_figures <- function(config,run_id,scores,summary,inf,diagnostics,logs,breaks) {
  library(ggplot2)
  vv<-readRDS("data/processed/vintages-selected-series.rds")
  raw<-vv[[config$evaluation_vintage]];raw<-raw[raw$date>=as.Date(config$sample_start),]
  p<-ggplot(long_series(raw,config$variables),aes(date,value))+geom_line(color="#2563a6",linewidth=.35,na.rm=TRUE)+facet_wrap(~variable,scales="free_y",ncol=2)+labs(title="Macroeconomic levels",subtitle="Frozen October 2026 FRED-MD vintage",x=NULL,y="Original published units",caption="INDPRO and CPI are index levels; unemployment and interest rates are percent. Gaps are retained.")+plot_theme()
  save_plot(p,"01-raw-series",height=8)
  z<-transform_vintage(raw,config)
  p<-ggplot(long_series(z,config$variables),aes(date,value))+geom_hline(yintercept=0,color="grey75")+geom_line(color="#2563a6",linewidth=.35,na.rm=TRUE)+facet_wrap(~variable,scales="free_y",ncol=2)+labs(title="Forecast variables and units",x=NULL,y="Monthly change",caption="INDPRO and CPI: 100 x log difference (%). Other series: percentage-point difference. No winsorization.")+plot_theme()
  save_plot(p,"02-transformed-series",height=8)
  early<-transform_vintage(vv[[config$first_vintage]],config);late<-transform_vintage(vv[[config$evaluation_vintage]],config)
  rev<-merge(early,late,by="date",suffixes=c("_early","_late"))
  revlong<-do.call(rbind,lapply(config$variables,function(v)data.frame(date=rev$date,variable=v,value=rev[[paste0(v,"_late")]]-rev[[paste0(v,"_early")]])))
  csv_write(revlong,"results/tables/data-revisions.csv")
  p<-ggplot(revlong,aes(date,value))+geom_hline(yintercept=0,color="grey70")+geom_line(color="#b45309",linewidth=.35)+facet_wrap(~variable,scales="free_y",ncol=2)+labs(title="Revisions to transformed historical observations",subtitle="October 2026 minus January 2015 vintage",x=NULL,y="Revision in forecast units",caption="Within-vintage transformations avoid confusing index rebasing with growth revisions.")+plot_theme()
  save_plot(p,"03-data-revisions",height=8)
  files<-list.files("results/checkpoints",paste0("^",run_id,".*2024-12.*rds$"),full.names=TRUE)
  if(length(files)) {
    o<-readRDS(files[1]);a<-o$volatility$M2
    if(!is.null(a)) {
      rows<-list()
      for(j in seq_along(config$variables)) {
        q<-t(apply(a[j,,],1,quantile,probs=c(.1,.5,.9))) * o$scale[j]
        rows[[j]]<-data.frame(date=tail(o$dates,nrow(q)),variable=config$variables[j],low=q[,1],median=q[,2],high=q[,3])
      }
      vol<-do.call(rbind,rows);csv_write(vol,"results/tables/latent-volatility.csv")
      p<-ggplot(vol,aes(date,median))+geom_ribbon(aes(ymin=low,ymax=high),fill="#2563a6",alpha=.17)+geom_line(color="#2563a6",linewidth=.4)+facet_wrap(~variable,scales="free_y",ncol=2)+labs(title="Latent conditional standard deviations",subtitle="M2 posterior through the December 2024 vintage",x=NULL,y="Forecast units",caption="Median and 80% posterior interval. Smoothed training-sample estimates are retrospective, not real-time regime labels.")+plot_theme()
      save_plot(p,"04-latent-volatility",height=8)
    }
  }
  breaks$date<-as.Date(paste0(breaks$vintage,"-01"))
  p<-ggplot(breaks,aes(date,p_holm,color=variable))+geom_line(linewidth=.45)+geom_hline(yintercept=config$break_alpha,linetype=2)+labs(title="Training-only mean instability diagnostics",x=NULL,y="Holm-adjusted multiplier p-value",caption="Candidate dates are uncertain; a break requires concordant evidence in two equations and a second strucchange check.")+plot_theme()
  save_plot(p,"05-break-evidence")
  a<-inf$origin_scores;a<-a[a$horizon==1&a$definition=="final",];a$date<-as.Date(paste0(a$vintage,"-01"));a<-a[order(a$model,a$date),]
  a$rolling<-ave(a$standardized_crps,a$model,FUN=function(x)as.numeric(stats::filter(x,rep(1/12,12),sides=1)))
  p<-ggplot(a,aes(date,rolling,color=model))+geom_line(linewidth=.6,na.rm=TRUE)+scale_color_manual(values=palette)+labs(title="Twelve-month rolling density forecast loss",x=NULL,y="Mean standardized CRPS",caption="One-month horizon, revised target. Lower is better. M4 overlaps M2 whenever the fallback rule applies.")+plot_theme()
  save_plot(p,"06-rolling-crps")
  base<-a[a$model=="M1",c("vintage","standardized_crps")];names(base)[2]<-"benchmark"
  cu<-merge(a,base,by="vintage");cu<-cu[order(cu$model,cu$date),];cu$cumulative<-ave(cu$standardized_crps-cu$benchmark,cu$model,FUN=cumsum)
  p<-ggplot(cu,aes(date,cumulative,color=model))+geom_hline(yintercept=0,color="grey60")+geom_line(linewidth=.6)+scale_color_manual(values=palette)+labs(title="Cumulative density loss relative to M1",x=NULL,y="Cumulative standardized CRPS difference",caption="Negative values favor the indicated model. Curves describe observed losses, not proof of structural mechanisms.")+plot_theme()
  save_plot(p,"07-cumulative-crps")
  ss<-summary[summary$horizon==1&summary$definition=="final",]
  cal<-do.call(rbind,lapply(c(50,80,95),function(k)data.frame(model=ss$model,variable=ss$variable,nominal=k/100,observed=ss[[paste0("coverage",k)]])))
  p<-ggplot(cal,aes(nominal,observed,color=model))+geom_abline(slope=1,intercept=0,linetype=2,color="grey60")+geom_line()+geom_point(size=1.7)+facet_wrap(~variable,ncol=3)+scale_color_manual(values=palette)+scale_x_continuous(breaks=c(.5,.8,.95),limits=c(.45,1))+scale_y_continuous(limits=c(0,1))+labs(title="Predictive interval calibration",x="Nominal coverage",y="Observed coverage",caption="One-month horizon; intervals use predictive quantiles. Coverage uncertainty is not shown by connecting lines.")+plot_theme()
  save_plot(p,"08-calibration",height=7)
  one<-scores[scores$horizon==1&scores$definition=="final",]
  p<-ggplot(one,aes(pit,fill=model))+geom_histogram(breaks=seq(0,1,.1),color="white",linewidth=.15)+facet_grid(model~variable)+scale_fill_manual(values=palette,guide="none")+labs(title="Predictive rank histograms",x="Monte Carlo PIT",y="Count",caption="Empirical predictive ranks include a finite-draw correction. This is a diagnostic, not an iid uniformity test.")+plot_theme()
  save_plot(p,"09-pit",height=9)
  reg<-aggregate(standardized_crps~model+period,one,mean)
  p<-ggplot(reg,aes(model,standardized_crps,fill=model))+geom_col(width=.65)+facet_wrap(~period,scales="free_y")+scale_fill_manual(values=palette,guide="none")+labs(title="Forecast loss in predetermined periods",x=NULL,y="Mean standardized CRPS",caption="Instability window: March 2020--December 2021 target months. Comparison dates are not certified structurally stable.")+plot_theme()
  save_plot(p,"10-period-comparison")
  # Distribution shape is shown via empirical quantiles, never an ad-hoc density estimator.
  fan<-one[one$vintage %in% c("2020-04","2021-01","2024-12"),]
  p<-ggplot(fan,aes(model,median,color=model))+geom_linerange(aes(ymin=lower95,ymax=upper95),linewidth=.5)+geom_linerange(aes(ymin=lower50,ymax=upper50),linewidth=2)+geom_point(size=1.5)+geom_point(aes(y=target),shape=4,color="black",size=2)+facet_grid(variable~vintage,scales="free_y")+scale_color_manual(values=palette,guide="none")+labs(title="Forecast distributions at selected origins",x=NULL,y="Forecast units",caption="Thin/thick intervals: 95%/50%; point: predictive median; cross: realized revised target.")+plot_theme()
  save_plot(p,"11-selected-forecasts",height=10)
  dg<-aggregate(cbind(rhat,ess_bulk,ess_tail)~vintage+model,diagnostics,function(x)if(all(is.na(x)))NA_real_ else max(x,na.rm=TRUE))
  dmin<-aggregate(ess_bulk~vintage+model,diagnostics,min);dg$min_ess<-dmin$ess_bulk[match(paste(dg$vintage,dg$model),paste(dmin$vintage,dmin$model))]
  dg$date<-as.Date(paste0(dg$vintage,"-01"))
  p<-ggplot(dg[dg$model!="M0",],aes(date,rhat,color=model))+geom_hline(yintercept=config$rhat_limit,linetype=2)+geom_point(size=1)+scale_color_manual(values=palette)+labs(title="Maximum rank-normalized R-hat by origin",x=NULL,y="Maximum R-hat across monitored parameters",caption="Threshold 1.05. Reliability also requires bulk and tail ESS >= 200 for every monitored parameter.")+plot_theme()
  save_plot(p,"12-convergence")
  if(file.exists("results/tables/posterior-sensitivity.csv")) {
    se<-read.csv("results/tables/posterior-sensitivity.csv")
    p<-ggplot(se,aes(setting,forecast_mean,color=variable,group=variable))+geom_point()+facet_wrap(~variable,scales="free_y")+theme(axis.text.x=element_text(angle=35,hjust=1))+labs(title="Posterior forecast sensitivity",subtitle="December 2019 vintage; standardized forecast means",x=NULL,y="Predictive mean",caption="Independent seed, lag order, shrinkage prior and coefficient starting values vary separately.")+plot_theme()+theme(axis.text.x=element_text(angle=35,hjust=1),legend.position="none")
    save_plot(p,"13-sensitivity",height=7)
  }
}
