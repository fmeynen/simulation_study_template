# Points the store at a fresh temporary results root for the calling test (the environment
# variable SIM_RESULTS_ROOT, so experiment scripts run with Rscript from the test use it too).
local_results_root <- function(env = parent.frame()) {
  root <- withr::local_tempdir(.local_envir = env)
  withr::local_envvar(SIM_RESULTS_ROOT = root, .local_envir = env)
  root
}
