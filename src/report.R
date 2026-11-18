md_table <- function(x,digits=4) paste(capture.output(knitr::kable(x,format="pipe",digits=digits,row.names=FALSE)),collapse="\n")
build_report <- function(config) {
  source("src/plotting.R")
  stopifnot(file.exists("results/full-latest.txt"))
  run_id<-readLines("results/full-latest.txt");path<-file.path("results",run_id)
  config<-readRDS(file.path(path,"config.rds"))
  scores<-read.csv(file.path(path,"scores.csv"));diagnostics<-read.csv(file.path(path,"diagnostics.csv"));logs<-read.csv(file.path(path,"logs.csv"));breaks<-read.csv(file.path(path,"break-evidence.csv"))
  meta<-jsonlite::read_json(file.path(path,"execution.json"),simplifyVector=TRUE)
  stopifnot(meta$completed==120L,nrow(logs)==120L*length(config$models),all(is.finite(scores$crps)))
  # One row per matched model-variable-origin-horizon-definition; fail if unbalanced.
  key<-with(scores,paste(vintage,variable,horizon,definition))
  stopifnot(all(table(key)==length(config$models)),!anyDuplicated(with(scores,paste(key,model))))
  summary<-aggregate_scores(scores);csv_write(summary,"results/tables/model-comparison.csv")
  joint <- read.csv(file.path(path, "joint.csv"))
  stopifnot(all(is.finite(joint$energy)))
  csv_write(aggregate(energy ~ model + horizon + definition, joint, mean),
    "results/tables/joint-energy-comparison.csv")
  inf<-compute_inference(scores,config)
  csv_write(inf$comparisons,"results/tables/paired-inference.csv");csv_write(inf$periods,"results/tables/period-contrasts.csv")
  csv_write(inf$origin_scores,"results/tables/origin-standardized-crps.csv")
  calibration <- aggregate(cbind(coverage50,coverage80,coverage95,interval_score50,interval_score80,interval_score95) ~
    model + period + variable, subset(scores, horizon == 1 & definition == "final"), mean)
  csv_write(calibration, "results/tables/calibration-by-period.csv")
  primary<-subset(inf$comparisons,horizon==1&definition=="final"&block==12)
  primary<-primary[,c("hypothesis","model","benchmark","n","difference","percent_change","ci_low","ci_high","p_boot","p_holm")]
  reliable<-aggregate(reliable~model,logs,sum);names(reliable)[2]<-"reliable_origins"
  allgood<-all(logs$reliable)
  flagged <- logs[!logs$reliable, c("vintage","model","n_estimation","seed")]
  if (nrow(flagged)) {
    bad_summary <- aggregate(cbind(rhat,ess_bulk,ess_tail) ~ vintage + model, diagnostics,
      function(x) c(max = max(x), min = min(x)))
    bad_summary <- data.frame(vintage = bad_summary$vintage, model = bad_summary$model,
      max_rhat = bad_summary$rhat[, "max"], min_bulk_ess = bad_summary$ess_bulk[, "min"],
      min_tail_ess = bad_summary$ess_tail[, "min"])
    flagged <- merge(flagged, bad_summary, by = c("vintage","model"), all.x = TRUE)
  }
  csv_write(flagged, "results/tables/flagged-origin-fits.csv")
  status <- data.frame(hypothesis = c("H1","H2","H3","H4"), assessment = "Inconclusive",
    reason = c("No reliable Holm-significant difference.", "No reliable Holm-significant incremental improvement.",
               "No reliable negative instability contrast.", "No reliable positive comparison-period loss contrast."))
  precision_pass <- c(M2 = FALSE, M3 = FALSE)
  if(file.exists("results/tables/precision-check.csv")) {
    precision <- read.csv("results/tables/precision-check.csv")
    for (model in names(precision_pass)) {
      rows <- precision[precision$model == model, ]
      precision_pass[model] <- nrow(rows) == 15L && all(rows$pass)
    }
  }
  precision_ok <- all(precision_pass)
  good_model <- setNames(reliable$reliable_origins == meta$expected, reliable$model)
  switched <- breaks$vintage[breaks$accepted]
  h1_gate <- good_model["M1"] && good_model["M2"] && precision_pass["M2"]
  h2_gate <- good_model["M2"] && good_model["M3"] && precision_ok
  h1 <- primary[primary$hypothesis == "H1", ]
  if (!h1_gate) status$reason[1] <- "A relevant SV convergence or independent-seed precision check failed."
  if (h1_gate && h1$p_holm < .05) {
    status$assessment[1] <- if(h1$difference < 0) "Supported" else "Rejected for this design"
    status$reason[1] <- "The paired difference passed the prespecified diagnostic and Holm thresholds."
  }
  if (!h2_gate) status$reason[2:4] <- "A relevant convergence or independent-seed precision check failed."
  if (h2_gate) {
    rolling <- primary[primary$model == "M3", ]
    periods <- inf$periods[inf$periods$model == "M3", ]
    if (rolling$p_holm < .05 && rolling$difference < 0) {
      status$assessment[2] <- "Supported for rolling adaptation"
      status$reason[2] <- "Rolling SV reduced loss after Holm adjustment. The mechanism remains uncertain."
    }
    if (periods$ci_high < 0) {
      status$assessment[3] <- "Exploratory support"
      status$reason[3] <- "Rolling SV had a larger advantage in the designated instability period."
    }
    if (periods$comparison_ci_low > 0) {
      status$assessment[4] <- "Exploratory support for loss"
      status$reason[4] <- "Rolling SV had higher comparison-period CRPS."
    }
  }
  status$reason[2] <- paste(status$reason[2], if (length(switched)) "Activated M4 fits were not independently reseeded." else "M4 always used the M2 fallback.")
  csv_write(status,"results/tables/hypotheses.csv")
  make_figures(config,run_id,scores,summary,inf,diagnostics,logs,breaks)
  agg<-aggregate(standardized_crps~model+horizon+definition,scores,mean)
  one<-subset(agg,horizon==1&definition=="final",select=c(model,standardized_crps))
  counts<-aggregate(vintage~model+horizon+definition,scores,function(z)length(unique(z)));names(counts)[4]<-"origins"
  breaks_n<-length(unique(breaks$vintage[breaks$accepted]))
  retry_n <- if ("retries" %in% names(logs)) sum(!logs$reused & !is.na(logs$retries) & nzchar(logs$retries)) else 0L
  synthetic <- if (file.exists("results/tables/synthetic-recovery.csv")) {
    sim <- read.csv("results/tables/synthetic-recovery.csv")
    aggregate(accepted ~ type, sim, sum)
  } else NULL
  floor_note <- NULL
  if (file.exists("results/tables/rolling-floor-sensitivity.csv")) {
    floor_table <- read.csv("results/tables/rolling-floor-sensitivity.csv")
    ff <- floor_table[floor_table$variable == "FEDFUNDS", ]
    floor_note <- sprintf(paste0("At the December 2024 vintage, the rolling model's 95%% federal funds rate-change interval ",
      "was [%.2f, %.2f] percentage points with the original floor and [%.2f, %.2f] with the larger floor. ",
      "CRPS changed from %.3f to %.3f at that origin. The sensitivity table gives all five variables. ",
      "This result shows that convergence can coexist with sensitivity to how the sampler handles very small residuals."),
      ff$base_lower95, ff$base_upper95, ff$alternate_lower95, ff$alternate_upper95, ff$base_crps, ff$alternate_crps)
  }
  pilot_id <- readLines("results/pilot-latest.txt")
  smoke_id <- readLines("results/smoke-latest.txt")
  stage_runs <- lapply(c(smoke_id, pilot_id, run_id), function(id) {
    x <- jsonlite::read_json(file.path("results",id,"execution.json"),simplifyVector=TRUE)
    data.frame(run = id, completed = x$completed, expected = x$expected, wall_seconds = x$elapsed_seconds)
  })
  quality<-if(allgood && precision_ok)"The declared aggregate numerical and precision gates passed." else "Some convergence or precision checks failed. Comparisons involving the affected models are descriptive. See the model-specific hypothesis decisions."
  paper<-c(
    paste0("# ",config$project),"",paste0("Executed R working paper | Run `",run_id,"` | ",substr(meta$finished,1,10)),"",
    "## Abstract","",
    paste0("We compare five macroeconomic forecasting procedures over 120 monthly FRED-MD forecast-origin vintages from January 2015 to December 2024. The five-variable system separates constant mean coefficients with stochastic volatility from rolling or evidence-triggered adaptation of the estimation window. Targets are monthly growth, inflation and rate changes, with a frozen October 2026 evaluation vintage and a first-observed-vintage sensitivity. ",quality),"",
    paste0("The one-month mean standardized CRPS values are ",paste(sprintf("%s %.4f",one$model,one$standardized_crps),collapse=", "),". The conservative break rule selected a shorter estimation window at ",breaks_n," of 120 origins. The paper reports loss effect sizes, dependent-data uncertainty and calibration without assuming that flexibility improves forecasts."),"",
    "## 1. Introduction and contribution","",
    "Macroeconomic forecast errors may change because conditional means evolve, because innovation variances evolve, or because discrete volatility regimes change. These are different mechanisms. This project isolates a predictive comparison between homoskedastic and latent-SV models, then asks whether adapting the coefficient estimation sample adds value. The contribution is an auditable vintage-based experiment and a guarded interpretation, not a new estimator or causal identification of historical breaks.","",
    "## 2. Literature and methodological setting","",
    "Stock and Watson (1996) motivate studying instability in macroeconomic relations. McCracken and Ng supply the FRED-MD data infrastructure. Bayesian shrinkage helps stabilize multivariate forecasts; Kuschnig and Vashold (2021) describe a mature hierarchical VAR implementation. Gruber and Kastner's bayesianVARs implementation combines shrinkage with genuine latent stochastic volatility. Kastner and Frühwirth-Schnatter (2014) provide the SV interweaving foundation. The independently assessed bsvars package offers alternative structural-SV implementations. These methodological results do not establish which model wins in this sample.","",
    "Zeileis et al. (2002) provide mean-equation stability tools. Gneiting and Raftery (2007) motivate proper scoring rules and calibration. Dependence-aware loss comparisons follow the concerns emphasized by Diebold and Mariano (1995), with finite-sample and nested-model qualifications. Rank-normalized R-hat and effective sample sizes follow Vehtari et al. (2021). Full verified references appear below.","",
    "## 3. Econometric framework","",
    "For the ordered five-dimensional vector, the conditional-mean equation is", "",
    r"($$y_t=c+A_1y_{t-1}+A_2y_{t-2}+\varepsilon_t,\qquad \varepsilon_t\mid\Sigma_t\sim N(0,\Sigma_t).$$)","",
    "M1 keeps covariance constant. M2 uses a constant unit-triangular contemporaneous matrix and independent latent AR(1) log variances:","",
    r"($$\Sigma_t=U^{-\prime}\operatorname{diag}(e^{h_{1t}},\ldots,e^{h_{5t}})U^{-1},\quad h_{jt}=\mu_j+\phi_j(h_{j,t-1}-\mu_j)+\sigma_j\eta_{jt}.$$)", "",
    "M2 coefficients are constant within each fitted history; re-estimation at new origins does not make it a TVP model. M3 fits this same SV family on the latest 180 months. M4 shortens the estimation sample only when two mean equations pass both Holm-adjusted multiplier and HC3 strucchange tests at 1%, with dates within 12 months and at least 60 post-break observations. Otherwise it reuses the identical M2 fit. This is an exploratory break-aware window rule, not a Bayesian coefficient-switching model. No discrete volatility-regime model is estimated.","",
    "M0 fits independent Bayesian AR(1) regressions under the standard reference prior p(beta,sigma-squared) proportional to 1/sigma-squared. Draws include regression and innovation uncertainty. M1-M4 use the same HMP coefficient prior, Gamma(2,2) own-lag and Gamma(2,20) cross-lag scale hyperpriors, a zero prior coefficient mean, intercept SD 10, and the same unit-triangular covariance ordering. M1 variance priors are IG(2,1); SV priors use the package's documented settings. Different covariance priors and variable-order dependence limit attribution. All scaling uses the origin's expanding training history. Posterior draws are not filtered for VAR stability.","",
    "## 4. Data and information sets","",
    "Industrial production and CPI enter as 100 times their within-vintage log difference. UNRATE, FEDFUNDS and GS10 enter as monthly percentage-point changes to avoid imposing stationary levels across persistent monetary and labor-market regimes. CPI inflation is not second-differenced. The first transformed observation is January 1990 because December 1989 is available for differencing. The original series and source snapshots are preserved; no COVID observations are winsorized in estimation.","",
    "Each forecast uses only the chosen historical FRED-MD vintage, ending at its latest contiguous complete month. Ragged-edge information is discarded. Historical transformations are recomputed within that vintage. This is a monthly-vintage pseudo-real-time design: exact publication timestamps and within-month agency release histories are not reconstructed. The forecast horizon is relative to the latest complete observation, not a claimed precise release date. Later-revised historical data are used only as evaluation targets.","",
    "The primary target is the frozen October 2026 vintage, which is not final economic truth. The secondary target is the first subsequent FRED-MD vintage in which the transformed target vector is completely observed; this is not necessarily the first agency release. Missing CPI and unemployment observations in October-November 2025 cause some twelve-month targets to be unavailable. Those targets are omitted consistently for all models, recorded below, and not imputed.","",
    md_table(unique(counts[counts$model=="M0",c("horizon","definition","origins")]),0),"",
    "## 5. Experimental design and estimands","",
    "The primary estimand is the average paired difference in one-month standardized marginal CRPS across origins and five variables. Scaling for score aggregation is fixed using the first training vintage; it cannot change ex post with COVID variability. Lower CRPS and energy scores are better. RMSE uses predictive means; MAE uses predictive medians. The energy score uses identical variable order and the same fixed scaling; its pair-distance term uses randomized disjoint predictive pairs. Forecast log scores are omitted rather than estimated by an arbitrary Gaussian or kernel approximation.","",
    "H1 compares M2 with M1. H2 compares M3 and M4 with M2. H3 asks whether the incremental advantage is greater for March 2020-December 2021 target months. H4 asks whether adaptation worsens losses/calibration outside that window. The other dates are a comparison group, not independently proven stable regimes. The design was fixed before looking at score comparisons; software, numerical-prior and draw-budget amendments are documented separately and were motivated by runtime or failed diagnostics.","",
    "## 6. Empirical results","",md_table(primary),"",
    "Differences are model minus benchmark; negative favors the model. Percent changes divide the paired mean difference by benchmark mean loss. The complete variable/horizon tables are supplied as CSV. A 95% interval containing zero indicates unresolved average loss direction, not equivalence. M4 can coincide exactly with M2 because the fallback reuses its actual draws.","",
    "![Rolling CRPS](../results/figures/06-rolling-crps.png)","","![Cumulative CRPS](../results/figures/07-cumulative-crps.png)","",
    "## 7. Inference and predetermined periods","",
    "Primary uncertainty uses a circular moving-block bootstrap with 12-month blocks and 1,999 replications. Six- and 24-month block sensitivities are supplied, with blocks never shorter than the forecast horizon. The centered bootstrap tests are two-sided, with Holm adjustment across the three primary H1/H2 comparisons. The percentile intervals are unadjusted and are not inversions of the centered tests. The hypothesis decisions use the adjusted tests and the diagnostics. HAC standard errors are also recorded. These procedures approximate uncertainty in a short sample with possible nonstationarity and nested models. Multi-step forecasts overlap, so the analysis uses dependence-aware standard errors.","",md_table(inf$periods),"",
    "Period contrasts subtract the comparison-period loss difference from the instability-period difference. Their bootstrap resamples the complete time axis and period labels together. The event window is short and selected for an economic episode, not an estimated structural regime; period analyses are exploratory. Coverage and predictive-rank plots are descriptive, without invalid iid PIT p-values.","",
    "The supplemental calibration table gives coverage and interval scores by period and variable. H4's classification uses CRPS. The coverage evidence remains descriptive.","",
    "![Calibration](../results/figures/08-calibration.png)","",
    "## 8. Numerical validation and robustness","",quality,"",md_table(reliable,0),"",
    md_table(do.call(rbind, stage_runs), 1),"",
    if (nrow(flagged)) c("The following model and origin combinations missed a convergence threshold.","",
      md_table(head(flagged,12),2),"") else NULL,
    paste0("The full execution completed ",meta$completed," of ",meta$expected," planned origins in ",round(meta$elapsed_seconds/60,2)," minutes of wall time. Each primary VAR fit uses ",config$chains," independent chains, ",config$warmup," warmup and ",config$draws," retained draws per chain. Forecast scoring uses ",config$predictive_draws," predictive draws. A fit passes only if every monitored parameter has R-hat <= ",config$rhat_limit," and bulk and tail ESS >= ",config$ess_min,". Failed fits remain flagged on the common evaluation sample; they are not silently deleted."),"",
    "Tests cover units and date alignment, missing-data handling, exact CRPS/interval examples, synthetic coefficient and volatility changes, and unchanged past forecasts after later vintages are modified. Every posterior terminal covariance is checked positive definite and all forecast draws finite. Parameter summaries include Monte Carlo SEs. Full parameter chains are saved at selected origins; all origin-level predictive draws and diagnostic summaries are checkpointed atomically.","",
    "![Convergence](../results/figures/12-convergence.png)","",
    paste0(retry_n," unique model-origin fits required an independent restart after a package coefficient-sampling error. Successful fits use the same likelihood, priors, draw budget and diagnostic criteria."),"",
    "The SV update uses a floor of 1e-12 added to squared standardized structural residuals before taking logs. This numerical approximation prevented the December 2024 rolling sampler failure in targeted checks. See the software amendments and the larger-floor posterior sensitivity. Memory figures in fit logs report posterior object size and exclude process overhead.","",
    floor_note,"",
    "Robustness artifacts include a 30-replication-per-DGP synthetic experiment, lag/threshold/minimum-regime/sample-start/pre-COVID break sensitivities, and prior/lag/seed/start-value posterior sensitivity. The pre-COVID diagnostic uses a contiguous truncated sample. The multiplier procedure is a fixed-design approximation with endogenous lags. The small simulation only describes the tested designs. Break dates are score-maximizing candidates with unquantified dating uncertainty.","",
    if (!is.null(synthetic)) c("The table reports accepted breaks out of 30 simulations per design.","",md_table(synthetic,0),"") else NULL,
    "## 9. Limitations","",
    "The five-dimensional, two-lag system is deliberately parsimonious. Rate differencing changes the forecasting target and may discard level information. Ordering and covariance priors matter. A rolling window may adapt to neglected nonlinearities or outliers as well as coefficient changes, so H2 alone cannot identify a coefficient-break mechanism. Conservative M4 tests may have low power, especially soon after a break because the minimum-regime rule deliberately delays action. Exact historical release calendars, real-time ragged-edge nowcasts, agency first releases, Markov volatility regimes and continuously time-varying coefficients are not implemented. Missing long-horizon targets and convergence limitations are explicit. No definitive real-time or causal claim follows from this experiment.","",
    "## 10. Conclusion and hypothesis decisions","",md_table(status),"",
    "Support or rejection, when available, applies only to this sample, target definition and model family. Inconclusive hypotheses are not evidence of no effect. Numerical reliability takes precedence over favorable p-values.","",
    "## 11. Reproducibility appendix","",
    "Run from the repository root with Rscript available on PATH:","",
    "```sh\nRscript setup.R\nRscript run.R data\nRscript run.R test\nRscript run.R smoke\nRscript run.R pilot\nRscript run.R full\nRscript run.R robustness\nRscript run.R precision\nRscript run.R floor_sensitivity\nRscript run.R report\n```","",
    "Run IDs bind configuration, forecasting source hashes and the frozen selected-series data. Existing origin checkpoints are reused only for an identical ID. Raw archives, input SHA-256 hashes, package versions, seeds, execution logs and completed/failed statuses accompany the release. Pinning the exact CRAN binaries/source versions in the package manifest is necessary for numerical rather than merely conceptual reproduction. See README for sequential execution and archive layout.","",
    "## References","",readLines("reports/references.md",warn=FALSE)[-1],"",
    "## Additional figures","",
    "![Raw series](../results/figures/01-raw-series.png)","","![Transformed series](../results/figures/02-transformed-series.png)","","![Revisions](../results/figures/03-data-revisions.png)","","![Latent volatility](../results/figures/04-latent-volatility.png)","","![Mean diagnostics](../results/figures/05-break-evidence.png)","","![PIT](../results/figures/09-pit.png)","","![Periods](../results/figures/10-period-comparison.png)","","![Forecast intervals](../results/figures/11-selected-forecasts.png)"
  )
  writeLines(paper,"reports/paper.md")
  markdown::mark("reports/paper.md",output="reports/paper.html",template=TRUE,options=c("toc","latex_math"))
  exec<-c("# Executive summary","",paste0("Run: ",run_id),"",quality,"",md_table(one),"",md_table(primary),"",md_table(status),"",paste0("Break-adaptive windows: ",breaks_n,"/120. Full evaluation runtime: ",round(meta$elapsed_seconds/60,2)," minutes. See paper, diagnostics and limitations before using the findings."))
  writeLines(exec,"reports/executive-summary.md")
  markdown::mark("reports/executive-summary.md",output="reports/executive-summary.html",template=TRUE)
  csv_write(data.frame(check=c("completed_origins","matched_models","finite_scores","all_mcmc_diagnostics","independent_precision"),pass=c(meta$completed==120,TRUE,TRUE,allgood,precision_ok)),"results/audit/final-validation.csv")
  invisible(run_id)
}
