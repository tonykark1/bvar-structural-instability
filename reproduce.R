script <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
invoke <- function(args) {
  rc <- system2(script, args)
  if (rc != 0L) quit(status = rc)
}
invoke("setup.R")
for (stage in c("data", "test", "smoke", "pilot", "full", "robustness", "precision", "floor_sensitivity", "report")) {
  invoke(c("run.R", stage))
}
