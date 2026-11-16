# Points the store at a fresh temporary root for the calling test: stored results under it
# (SIM_RESULTS_ROOT) and generated data under <root>/data (SIM_DATA_ROOT). Environment variables,
# so experiment scripts run with Rscript from the test use them too.
local_results_root <- function(env = parent.frame()) {
  root <- withr::local_tempdir(.local_envir = env)
  withr::local_envvar(SIM_RESULTS_ROOT = root, SIM_DATA_ROOT = file.path(root, "data"), .local_envir = env)
  root
}
